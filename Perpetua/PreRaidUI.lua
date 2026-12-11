-- The Pre-raid page: for players with a gear list (PreRaidData.lua) only. Two views:
--   Gear      one member's list at a time, slot by slot, best first. You tick your own picks (they also tick
--             themselves from your gear, bags and bank); the others' ticks come over guild sync (PreRaid.lua).
--   Dungeons  the dungeons ranked by how much of what's still needed they drop per hour, like the farm plan page,
--             and under them what drops where for whom.
-- A pick counts as needed until it or something above it in its slot is ticked (two for rings and trinkets).
-- Each member has two lists, Realistic and Pre-Raid BiS (the switch at the bottom right, kept in PerpetuaDB.gearKind);
-- both views follow it. A tick is on the item, so it counts on both lists.
-- A member with a second spec has a spec switch beside it: the member sets which one they play (shared, so everyone's
-- tooltips, rolls and dungeon values follow it); for anyone else it only looks at the other list.
local _, ns = ...
local safe, try, T = ns.safe, ns.try, ns.T

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:15|t"
local BOX = "|TInterface\\Buttons\\UI-CheckBox-Up:18:18|t"
local W = { 1, .6, .35, .2, .15, .1, .08, .06 } -- worth of a slot's pick by rank, as on the farm plan page

local pr = { view = "gear" }
local KINDS = { real = "Realistic", bis = "Pre-Raid BiS" }
local function kind() return PerpetuaDB and PerpetuaDB.gearKind == "bis" and "bis" or "real" end
local function slotsOf(li, alt) -- alt: the second spec's list (default: the spec the member plays)
  local P = ns.PRERAID
  if alt == nil then alt = ns.gearAlt(li) end
  if alt then return ((kind() == "bis" and P.altBisSlots or P.altSlots) or {})[li] or {} end
  return ((kind() == "bis" and P.bisSlots or P.slots) or {})[li] or {}
end

local function color(hex, s) return "|cff" .. hex .. s .. "|r" end
local function who(l) return color(ns.classColor(l.class), safe(l.who)) end

-- Every pick of list li with where it stands: { slot, p, key, r, owned, needed, covered, first }.
local function standing(li, alt)
  local got, out = ns.gearTicks(li).got, {}
  for _, s in ipairs(slotsOf(li, alt)) do
    local cap = (s[1] == "Finger" or s[1] == "Trinket") and 2 or 1
    local above = 0
    for r, p in ipairs(s[2]) do
      local key = s[1] .. ":" .. p.id
      local owned = got[key] and true or false
      local needed = not owned and above < cap
      out[#out + 1] = { slot = s[1], p = p, key = key, r = r, owned = owned, needed = needed, covered = not owned and not needed,
        first = r == 1, cap = cap }
      if owned then above = above + 1 end
    end
  end
  return out
end

-- Slots done (enough ticked in them) out of all slots.
local function progress(li, alt)
  local done, total, count = 0, 0, {}
  for _, x in ipairs(standing(li, alt)) do
    if x.first then total = total + 1; count[x.slot] = 0 end
    if x.owned then count[x.slot] = count[x.slot] + 1; if count[x.slot] == x.cap then done = done + 1 end end
  end
  return done, total
end

local function rate(dr) return dr[3] or (dr[2] == "Trash drop" and 2 or 12) end

-- Dungeons by value per hour: { d, name, min, ev, hr, quests, cnt = { [li] = n }, list = { { x, li, dr | quest } } }.
local function dungeons()
  local byD = {}
  local function mk(d)
    if not byD[d] then
      local info = ns.PRERAID.dungeons[d] or {}
      byD[d] = { d = d, name = info.name or d, min = info.min or 45, ev = 0, quests = 0, items = 0, cnt = {}, list = {} }
    end
    return byD[d]
  end
  for li in ipairs(ns.PRERAID.lists) do
    for _, x in ipairs(standing(li)) do
      if x.needed then
        local per = {}
        for _, dr in ipairs(x.p.dr or {}) do
          per[dr[1]] = per[dr[1]] or {}
          table.insert(per[dr[1]], dr)
        end
        for d, drs in pairs(per) do
          local t, chance = mk(d), 0
          for _, dr in ipairs(drs) do chance = chance + rate(dr) end
          t.ev = t.ev + (W[x.r] or .05) * math.min(.9, chance / 100)
          t.cnt[li] = (t.cnt[li] or 0) + 1
          t.items = t.items + 1
          for _, dr in ipairs(drs) do t.list[#t.list + 1] = { x = x, li = li, dr = dr } end
        end
        for _, qd in ipairs(x.p.qs or {}) do
          local t = mk(qd[2])
          t.quests = t.quests + 1
          t.list[#t.list + 1] = { x = x, li = li, quest = qd[1] }
        end
      end
    end
  end
  local out = {}
  for _, t in pairs(byD) do t.hr = t.ev / t.min * 60; out[#out + 1] = t end
  table.sort(out, function(a, b)
    if a.hr ~= b.hr then return a.hr > b.hr end
    return a.name < b.name
  end)
  return out
end

local function itemTip(row, x, own)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. x.p.id)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(x.p.t .. ": " .. x.p.src, T.C.pale[1], T.C.pale[2], T.C.pale[3], true)
  if own then
    GameTooltip:AddLine(x.owned and "Click to untick it." or "Click when you have it. Items on you, in your bags or bank tick themselves.",
      T.C.gold[1], T.C.gold[2], T.C.gold[3], true)
  end
  GameTooltip:Show()
end

-- ---------- build ----------

function ns.buildPreRaid(page)
  local lists = ns.PRERAID and ns.PRERAID.lists or {}
  pr.members = {}
  for i, l in ipairs(lists) do
    local b = T.button(page, l.who, 98, function() pr.list = i; pr.view = "gear"; ns.refreshUI(true) end, "seg")
    b:SetPoint("TOPLEFT", 2 + (i - 1) * (98 + T.segGap()), 0)
    local c = ns.classColor(l.class)
    local strip = T.fill(b, "OVERLAY", { tonumber(c:sub(1, 2), 16) / 255, tonumber(c:sub(3, 4), 16) / 255, tonumber(c:sub(5, 6), 16) / 255 }, 1)
    strip:SetHeight(2); strip:SetPoint("BOTTOMLEFT", 1, 1); strip:SetPoint("BOTTOMRIGHT", -1, 1)
    b:HookScript("OnEnter", function(self)
      local done, total = progress(i)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(l.who .. " · " .. ns.gearSpec(i), T.C.gold[1], T.C.gold[2], T.C.gold[3])
      GameTooltip:AddLine(done .. " of " .. total .. " slots done", 1, 1, 1)
      local t = ns.gearTicks(i).t or 0
      GameTooltip:AddLine(t > 0 and ("Last ticked " .. date("%b %d %H:%M", t)) or "Nothing ticked yet", 0.64, 0.67, 0.79)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    pr.members[i] = b
  end
  pr.gearB = T.button(page, "Gear", 96, function() pr.view = "gear"; ns.refreshUI(true) end, "seg")
  pr.dungB = T.button(page, "Dungeons", 96, function() pr.view = "dungeons"; ns.refreshUI(true) end, "seg")
  pr.dungB:SetPoint("TOPRIGHT", -26, 0)
  pr.gearB:SetPoint("RIGHT", pr.dungB, "LEFT", -T.segGap(), 0)

  -- Which list: Realistic or Pre-Raid BiS, a small pair at the bottom right.
  pr.kindB = {}
  local prev
  for _, k in ipairs({ "bis", "real" }) do
    local b = T.button(page, KINDS[k], k == "bis" and 104 or 86, function() PerpetuaDB.gearKind = k; ns.refreshUI(true) end, "seg")
    b:SetHeight(20)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -T.segGap(), 0) else b:SetPoint("BOTTOMRIGHT", -26, -2) end
    b:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(KINDS[k], T.C.gold[1], T.C.gold[2], T.C.gold[3])
      GameTooltip:AddLine(k == "bis" and "The best pre-raid gear, Reals and reputation included." or "What a normal group can get: the guide's realistic picks.", 1, 1, 1, true)
      GameTooltip:AddLine("Ticks count on both lists.", 0.64, 0.67, 0.79, true)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    pr.kindB[k], prev = b, b
  end
  -- The spec switch, left of it: shown for a list with a second spec (renderPreRaid).
  pr.specB = {}
  local beside = prev
  for _, side in ipairs({ "alt", "main" }) do
    local b = T.button(page, "", 86, function()
      local li, alt = pr.specList, side == "alt"
      if not li then return end
      if li == ns.gearOwnList() then
        pr.peek = nil
        if alt ~= ns.gearAlt(li) then ns.setGearAlt(alt) end
      else
        pr.peek = { li = li, alt = alt }
      end
      ns.refreshUI(true)
    end, "seg")
    b:SetHeight(20)
    b:SetPoint("RIGHT", beside, "LEFT", side == "alt" and -16 or -T.segGap(), 0)
    b:HookScript("OnEnter", function(self)
      local li = pr.specList
      local l = li and ns.PRERAID.lists[li]
      if not l then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(ns.gearSpec(li, side == "alt"), T.C.gold[1], T.C.gold[2], T.C.gold[3])
      if li == ns.gearOwnList() then
        GameTooltip:AddLine("The spec you're gearing: your tooltips, rolls and dungeon values follow it, for the group too. Ticks count for both.", 1, 1, 1, true)
      else
        GameTooltip:AddLine(l.who .. " is gearing " .. ns.gearSpec(li) .. ". This only changes the list you're looking at.", 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    pr.specB[side], beside = b, b
  end
  pr.kindEnd = prev
  pr.note = T.text(page, "muted")
  pr.note:SetJustifyH("LEFT"); pr.note:SetWordWrap(false)

  pr.gearArea = CreateFrame("Frame", nil, page)
  pr.gearArea:SetPoint("TOPLEFT", 0, -38); pr.gearArea:SetPoint("BOTTOMRIGHT", 0, 24)
  pr.gear = ns.List(pr.gearArea, { { "Slot", 66 }, { "", 20, "CENTER" }, { "Item", 250 }, { "Where", 350 } })

  pr.dungArea = CreateFrame("Frame", nil, page)
  pr.dungArea:SetPoint("TOPLEFT", 0, -38); pr.dungArea:SetPoint("BOTTOMRIGHT", 0, 24)
  local top = CreateFrame("Frame", nil, pr.dungArea)
  top:SetPoint("TOPLEFT"); top:SetPoint("RIGHT"); top:SetHeight(24 + 26 * 7)
  pr.dung = ns.List(top, { { "Dungeon", 190 }, { "Still needed by", 300 }, { "Quests", 50, "RIGHT" }, { "Run", 44, "RIGHT" }, { "Value / hr", 70, "RIGHT" } })
  local bottom = CreateFrame("Frame", nil, pr.dungArea)
  bottom:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -14); bottom:SetPoint("BOTTOMRIGHT")
  pr.drops = ns.List(bottom, { { "Boss", 180 }, { "Item", 240 }, { "For", 100 }, { "#", 30, "RIGHT" }, { "Drop", 70, "RIGHT" } })
end

-- ---------- render ----------

local function renderGear()
  local li = pr.list
  local own = li == ns.gearOwnList()
  local alt = pr.viewAlt
  local rows = {}
  for _, x in ipairs(standing(li, alt)) do
    local name = T.itemIcon(x.p.id) .. color(x.covered and "7a8298" or (ns.QUALITY[x.p.q or 3] or "0070dd"), safe(x.p.n))
    local tick = x.owned and READY or (own and not x.covered and BOX or "")
    local where = color(x.covered and "7a8298" or T.HEX.gold, x.p.t) .. "  " .. color(T.HEX.muted, safe(x.p.src))
    rows[#rows + 1] = {
      cells = { x.first and color(T.HEX.pale, x.slot) or "", tick, name, where },
      -- Owned shows as the tick alone (it was also a highlighted, outlined row: three marks for one fact).
      onEnter = function(row) itemTip(row, x, own) end,
      onClick = own and function()
        if IsModifiedClick and IsModifiedClick("CHATLINK") then
          local _, link = try(C_Item and C_Item.GetItemInfo or GetItemInfo, x.p.id)
          if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
          return
        end
        ns.setGearTick(x.key, not x.owned)
      end or nil,
    }
  end
  pr.gear:SetRows(rows)
  local done, total = progress(li, alt)
  local l = ns.PRERAID.lists[li]
  ns.setStats({ { done .. "/" .. total, "slots done" } })
  pr.note:SetText(own and "Your " .. (ns.PRERAID.lists[li].alt and ns.gearSpec(li, alt) .. " " or "") .. KINDS[kind()] .. " list: click an item when you have it. Gear on you, in bags or bank ticks itself."
    or (who(l) .. color(T.HEX.muted, "'s " .. ns.gearSpec(li, alt) .. " " .. KINDS[kind()] .. " list: their ticks, as last heard from the group.")))
end

local function renderDungeons()
  local list = dungeons()
  local found = false
  for _, t in ipairs(list) do if t.d == pr.dungeon then found = true end end
  if not found then pr.dungeon = list[1] and list[1].d end
  local rows, sel = {}, nil
  for _, t in ipairs(list) do
    local parts = {}
    for li, l in ipairs(ns.PRERAID.lists) do
      if t.cnt[li] then parts[#parts + 1] = who(l) .. " " .. color(T.HEX.text, t.cnt[li]) end
    end
    if t.d == pr.dungeon then sel = t end
    rows[#rows + 1] = {
      cells = { color(T.HEX.pale, safe(t.name)), table.concat(parts, "  "), t.quests > 0 and t.quests or color("7a8298", "—"),
        color(T.HEX.muted, t.min .. "m"), t.hr > 0 and color(T.HEX.gold, string.format("%.2f", t.hr)) or color("7a8298", "—") },
      selected = t.d == pr.dungeon,
      onClick = function() pr.dungeon = t.d; ns.refreshUI(true) end,
      onEnter = function(row)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(t.name, T.C.gold[1], T.C.gold[2], T.C.gold[3])
        GameTooltip:AddLine(t.items .. " needed item" .. (t.items == 1 and "" or "s") .. " drop here" .. (t.quests > 0 and (", " .. t.quests .. " from quests") or "") .. ".", 1, 1, 1, true)
        GameTooltip:AddLine("Value / hr: the needed drops you can expect per hour of runs (a #1 pick counts in full, lower picks less), for a " .. t.min .. "-minute clear.", 0.64, 0.67, 0.79, true)
        GameTooltip:Show()
      end,
    }
  end
  pr.dung:SetRows(rows)

  local drops = {}
  for _, e in ipairs(sel and sel.list or {}) do drops[#drops + 1] = e end
  table.sort(drops, function(a, b)
    local ba, bb = a.dr and a.dr[2] or ("~" .. a.quest), b.dr and b.dr[2] or ("~" .. b.quest)
    if ba ~= bb then return ba < bb end
    return (a.dr and rate(a.dr) or 0) > (b.dr and rate(b.dr) or 0)
  end)
  local rows2 = {}
  for _, e in ipairs(drops) do
    local l = ns.PRERAID.lists[e.li]
    local boss = e.dr and (safe(e.dr[2]) .. (e.dr[4] and color(T.HEX.muted, " (summon)") or "")) or color(T.HEX.gold, "Quest: ") .. safe(e.quest)
    local drop = e.dr and (e.dr[3] and string.format("%.1f%%", e.dr[3]) or color(T.HEX.muted, "est " .. rate(e.dr) .. "%")) or color("7a8298", "—")
    rows2[#rows2 + 1] = {
      cells = { boss, T.itemIcon(e.x.p.id) .. color(ns.QUALITY[e.x.p.q or 3] or "0070dd", safe(e.x.p.n)), who(l), color(T.HEX.muted, "#" .. e.x.r), drop },
      bar = nil,
      onEnter = function(row) itemTip(row, e.x, false) end,
    }
  end
  pr.drops:SetRows(rows2)
  local open = 0
  for li in ipairs(ns.PRERAID.lists) do for _, x in ipairs(standing(li)) do if x.needed then open = open + 1 end end end
  ns.setStats({ { #list, "dungeons" }, { open, "picks still needed" } })
  pr.note:SetText(color(T.HEX.muted, "Ranked for the " .. KINDS[kind()] .. " lists. Click a dungeon for its drops; unknown drop rates count as 12% (\"est\")."))
end

function ns.renderPreRaid()
  if not (ns.PRERAID and ns.PRERAID.slots) then return end
  pr.list = pr.list or ns.gearOwnList() or 1
  for i, b in ipairs(pr.members) do b:SetSelected(pr.view == "gear" and i == pr.list) end
  pr.gearB:SetSelected(pr.view == "gear"); pr.dungB:SetSelected(pr.view == "dungeons")
  for k, b in pairs(pr.kindB) do b:SetSelected(k == kind()) end
  -- The spec switch: on a list with a second spec, and on Dungeons for the member it belongs to.
  local own = ns.gearOwnList()
  local li = pr.view == "gear" and pr.list or own
  local l = li and ns.PRERAID.lists[li]
  pr.specList = l and l.alt and li or nil
  if pr.peek and (pr.view ~= "gear" or pr.peek.li ~= pr.list or pr.list == own) then pr.peek = nil end
  pr.viewAlt = nil
  if pr.specList then
    pr.viewAlt = ns.gearAlt(li)
    if pr.peek then pr.viewAlt = pr.peek.alt end
    pr.specB.main:SetLabel(l.spec); pr.specB.alt:SetLabel(l.alt)
    pr.specB.main:SetSelected(not pr.viewAlt); pr.specB.alt:SetSelected(pr.viewAlt)
  end
  for _, b in pairs(pr.specB) do b:SetShown(pr.specList ~= nil) end
  pr.note:ClearAllPoints()
  pr.note:SetPoint("BOTTOMLEFT", 2, 0); pr.note:SetPoint("RIGHT", pr.specList and pr.specB.main or pr.kindEnd, "LEFT", -10, 0)
  pr.gearArea:SetShown(pr.view == "gear"); pr.dungArea:SetShown(pr.view == "dungeons")
  if pr.view == "gear" then renderGear() else renderDungeons() end
end

ns.preRaidUIForTest = { pr = pr, standing = standing, dungeons = dungeons, progress = progress, kind = kind }
