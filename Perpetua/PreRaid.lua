-- Gear lists: players with a list in PreRaidData.lua (generated, pre-raid BiS per spec, a Realistic and a full
-- Pre-Raid BiS list each) see in an item's tooltip whose lists it's on and where, and a Need/Greed roll frame for one gets a gold line under the item name.
-- Everyone else sees nothing new (players are matched by first name, any of their characters).
--
-- Blizzard's roll frames (GroupLootFrame1-4) only get a font string of ours on top, set from OnShow post-hooks:
-- nothing of theirs is moved or replaced.
local _, ns = ...
local try = ns.try

local GOLD = "d4af37"
local DIAMOND = "|TInterface\\AddOns\\Perpetua\\Media\\diamond:11:11:0:0:32:32:0:32:0:32:212:175:55|t"

local me -- { first = "Name", class = "PALADIN" }, or false when this player has no list
local function self()
  if me == nil then
    local first = UnitName("player")
    local _, class = UnitClass("player")
    me = false
    for _, l in ipairs(ns.PRERAID and ns.PRERAID.lists or {}) do
      for _, n in ipairs(l.names) do
        if n == first then me = { first = first, class = class } end
      end
    end
  end
  return me
end

local function mine(l)
  local m = self()
  if not m or m.class ~= l.class then return false end
  for _, n in ipairs(l.names) do if n == m.first then return true end end
  return false
end

-- Where an item (by link) is on the lists: { { list, slot, r, rr, of, rb, ob, mine }, ... }, the player's own first.
-- rr/of = its rank and the slot's picks on the Realistic list, rb/ob on the Pre-Raid BiS list (either may be nil);
-- r = the better of the two.
-- A random-suffix item counts only as the suffix on the list ("of the Tiger", not "of the Owl").
function ns.preRaidFor(link)
  local id = ns.itemIdFrom(link)
  local entries = id and ns.PRERAID and ns.PRERAID.items[id]
  if not entries or not self() or ns.locked() then return nil end
  local name
  local out = {}
  for _, e in ipairs(entries) do
    local ok = true
    if e.name then
      -- The link carries the full name, suffix included, even before the item is cached.
      name = name or link:match("|h%[(.-)%]|h") or try(C_Item and C_Item.GetItemInfo or GetItemInfo, link)
      ok = name == e.name
    end
    -- A member with two specs: only the spec they're playing counts.
    if (e.alt or false) ~= ns.gearAlt(e.l) then ok = false end
    if ok then
      local l = ns.PRERAID.lists[e.l]
      -- has: they've ticked it on the gear page (their own or as last heard from the group).
      local ticks = ns.PRERAID.slots and ns.gearTicks(e.l)
      out[#out + 1] = { list = l, spec = ns.gearSpec(e.l), slot = e.slot, r = math.min(e.r or 99, e.b or 99), rr = e.r, of = e.of, rb = e.b, ob = e.ob,
        mine = mine(l), has = ticks and ticks.got[e.slot .. ":" .. id] and true or false }
    end
  end
  if #out == 0 then return nil end
  table.sort(out, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    return a.r < b.r
  end)
  return out
end

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13|t"
-- "Head  #1 of 4", or with both lists "Head  #1 · BiS #2" (Realistic first).
local function rankText(x)
  if x.rr and x.rb then
    return x.slot .. "  #" .. x.rr .. (x.rr == x.rb and " both lists" or (" · BiS #" .. x.rb))
  elseif x.rr then return x.slot .. "  #" .. x.rr .. " of " .. x.of
  else return x.slot .. "  BiS #" .. x.rb .. " of " .. x.ob end
end
local function who(x)
  local name = x.mine and "You" or ("|cff" .. ns.classColor(x.list.class) .. x.list.who .. "|r")
  return x.has and (name .. " " .. CHECK) or name
end

-- ---------- tooltips ----------
local function onItemTooltip(tip)
  if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
  local _, link = try(tip.GetItem, tip)
  local found = link and ns.preRaidFor(link)
  if not found then return end
  tip:AddLine(" ")
  tip:AddLine(DIAMOND .. " |cff" .. GOLD .. "On pre-raid BiS list|r")
  for _, x in ipairs(found) do
    tip:AddDoubleLine("   " .. who(x) .. " |cffa3acc9(" .. x.spec .. ")|r",
      x.has and (x.mine and "you have it" or "has it") or rankText(x), 1, 1, 1,
      x.has and 0.56 or x.r == 1 and 0.83 or 0.94, x.has and 0.82 or x.r == 1 and 0.69 or 0.9, x.has and 0.54 or x.r == 1 and 0.22 or 0.78)
  end
  tip:Show() -- resize to the new lines
end

local function hookTooltips()
  local hooked = false
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tip) pcall(onItemTooltip, tip) end)
  end
  if not hooked then
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tip then tip:HookScript("OnTooltipSetItem", function(t) pcall(onItemTooltip, t) end) end
    end
  end
end

-- ---------- roll frames ----------
-- "Your pre-raid BiS · Main Hand #1" in gold, or who else it's for ("BiS: Name #2, Name #1") in grey, in the
-- empty strip between the item name and the timer bar.
local function rollText(found)
  if found[1].mine and not found[1].has then
    return DIAMOND .. " |cff" .. GOLD .. "Your pre-raid BiS · #" .. found[1].r .. " " .. found[1].slot .. "|r"
  end
  local parts = {}
  for i, x in ipairs(found) do
    if i <= 3 then parts[#parts + 1] = who(x) .. " #" .. x.r end
  end
  return DIAMOND .. " |cffa3acc9BiS:|r " .. table.concat(parts, ", ")
end

local function updateRoll(frame)
  local link = frame.rollID and try(GetLootRollItemLink, frame.rollID)
  local found = link and ns.preRaidFor(link)
  if not found then
    if frame.perpetuaBiS then frame.perpetuaBiS:Hide() end
    return
  end
  local fs = frame.perpetuaBiS
  if not fs then
    fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", frame.Name or frame, frame.Name and "BOTTOMLEFT" or "TOPLEFT", 0, frame.Name and 1 or -46)
    fs:SetWidth(175)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    frame.perpetuaBiS = fs
  end
  fs:SetText(rollText(found))
  fs:Show()
end

local function hookRolls()
  for i = 1, 4 do
    local f = _G["GroupLootFrame" .. i]
    if f and f.HookScript then
      f:HookScript("OnShow", function(frame) pcall(updateRoll, frame) end)
      f:HookScript("OnHide", function(frame) if frame.perpetuaBiS then frame.perpetuaBiS:Hide() end end)
    end
  end
end

-- ---------- ticks: who has what (the gear page, PreRaidUI.lua) ----------
-- Each player ticks their own list; the ticks go to the others with the list in a guild addon line and are kept in
-- PerpetuaDB.gearTicks = { [who] = { t = when it last changed, got = { ["Slot:id"] = true }, off = {...} } }, so
-- everyone sees everyone's, also of those offline (anyone with the list passes on what they have).
-- On the wire a list's ticks are bits over its picks in order, six to a character:
--   G <version> <list> <t> <bits>      one list's ticks
--   GA <version> <t1,t2,...>           "what I have": the others answer with the lists they have newer
-- Lines for other lists versions (a different addon release) are ignored. Only players with a list are listened to.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function picksOf(li) -- { { slot, p = { id }, key }, ... } over both of the member's lists, in sync order
  local out = {}
  for _, key in ipairs(ns.PRERAID.sync and ns.PRERAID.sync[li] or {}) do
    local slot, id = key:match("^(.+):(%d+)$")
    out[#out + 1] = { slot = slot, p = { id = tonumber(id) }, key = key }
  end
  return out
end

local function store()
  PerpetuaDB.gearTicks = type(PerpetuaDB.gearTicks) == "table" and PerpetuaDB.gearTicks or {}
  return PerpetuaDB.gearTicks
end
function ns.gearTicks(li)
  local l = ns.PRERAID.lists[li]
  local db = store()
  local rec = db[l.who]
  if type(rec) ~= "table" or type(rec.got) ~= "table" then rec = { t = 0, got = {} }; db[l.who] = rec end
  return rec
end

-- A member may have a second spec (l.alt, its picks in altSlots / altBisSlots). Which one they play now is a tick of
-- its own, "@alt:1", so it's saved and shared with the rest of their ticks.
local ALT = "@alt:1"
function ns.gearAlt(li)
  return ns.PRERAID.lists[li].alt and ns.gearTicks(li).got[ALT] and true or false
end
function ns.gearSpec(li, alt)
  local l = ns.PRERAID.lists[li]
  if alt == nil then alt = ns.gearAlt(li) end
  return alt and l.alt or l.spec
end
function ns.setGearAlt(on) ns.setGearTick(ALT, on) end

local function encode(li)
  local got, out, bits, n = ns.gearTicks(li).got, {}, 0, 0
  for _, x in ipairs(picksOf(li)) do
    bits = bits * 2 + (got[x.key] and 1 or 0); n = n + 1
    if n == 6 then out[#out + 1] = B64:sub(bits + 1, bits + 1); bits, n = 0, 0 end
  end
  if n > 0 then bits = bits * 2 ^ (6 - n); out[#out + 1] = B64:sub(bits + 1, bits + 1) end
  return table.concat(out)
end

local function decode(li, s)
  local got, picks = {}, picksOf(li)
  for c = 1, #s do
    local v = (B64:find(s:sub(c, c), 1, true) or 1) - 1
    for b = 5, 0, -1 do
      local x = picks[(c - 1) * 6 + (6 - b)]
      local on = math.floor(v / 2 ^ b) % 2 == 1
      if x and on then got[x.key] = true end
    end
  end
  return got
end

-- The list this player ticks (first name on it and the same class), or nil: everyone else on a list only looks.
function ns.gearOwnList()
  local m = self()
  if not m then return nil end
  for i, l in ipairs(ns.PRERAID.lists) do if mine(l) then return i end end
end
function ns.gearListsVisible() return self() and not ns.locked() and true or false end

local function sendList(li)
  local rec = ns.gearTicks(li)
  if (rec.t or 0) > 0 then ns.sendLine({ "G", ns.PRERAID.version, li, rec.t, encode(li) }) end
end
local function sendAsk()
  local ts = {}
  for i in ipairs(ns.PRERAID.lists) do ts[i] = ns.gearTicks(i).t or 0 end
  ns.sendLine({ "GA", ns.PRERAID.version, table.concat(ts, ",") })
end

local sendTimer
local function changed()
  ns.fire()
  if sendTimer then sendTimer:Cancel() end
  sendTimer = C_Timer.NewTimer(2, function() sendTimer = nil; local li = ns.gearOwnList(); if li then sendList(li) end end)
end

-- Tick or untick one of your own picks. An untick sticks: the bag scan won't tick it again.
function ns.setGearTick(key, on)
  local li = ns.gearOwnList()
  if not li then return end
  local rec = ns.gearTicks(li)
  rec.got[key] = on and true or nil
  rec.off = type(rec.off) == "table" and rec.off or {}
  rec.off[key] = not on and true or nil
  rec.t = math.max(time(), (rec.t or 0) + 1)
  changed()
end

-- What's on you, in your bags and (while it's open) the bank ticks itself.
local function scanOwned(bank)
  local li = ns.gearOwnList()
  if not li then return end
  local byId = {}
  for _, x in ipairs(picksOf(li)) do
    byId[x.p.id] = byId[x.p.id] or {}
    table.insert(byId[x.p.id], x)
  end
  local rec = ns.gearTicks(li)
  local off = type(rec.off) == "table" and rec.off or {}
  local any = false
  local function saw(link)
    local id = ns.itemIdFrom(link)
    for _, x in ipairs(id and byId[id] or {}) do
      local e = ns.PRERAID.items[id]
      local wanted = true
      for _, it in ipairs(e or {}) do -- a random-suffix pick counts only with its suffix
        if it.l == li and it.slot == x.slot and it.name then wanted = link:match("|h%[(.-)%]|h") == it.name end
      end
      if wanted and not rec.got[x.key] and not off[x.key] then rec.got[x.key] = true; any = true end
    end
  end
  for slot = 1, 19 do
    local link = try(GetInventoryItemLink, "player", slot)
    if type(link) == "string" then saw(link) end
  end
  local C = C_Container
  local numSlots = C and C.GetContainerNumSlots or GetContainerNumSlots
  local linkAt = C and C.GetContainerItemLink or GetContainerItemLink
  local bags = { 0, 1, 2, 3, 4 }
  if bank then for b = -1, 11 do if b == -1 or b >= 5 then bags[#bags + 1] = b end end end
  for _, bag in ipairs(bags) do
    for s = 1, (try(numSlots, bag) or 0) do
      local link = try(linkAt, bag, s)
      if type(link) == "string" then saw(link) end
    end
  end
  if any then rec.t = math.max(time(), (rec.t or 0) + 1); changed() end
end

local lastAsk = 0
function ns.onGearMessage(f, from)
  if not (ns.PRERAID and ns.PRERAID.slots) or f[2] ~= ns.PRERAID.version or not self() then return end
  -- Only players with a list are heard.
  local first = (from or ""):match("^(%S+)")
  local known = false
  for _, l in ipairs(ns.PRERAID.lists) do for _, n in ipairs(l.names) do if n == first then known = true end end end
  if not known then return end
  if f[1] == "G" then
    local li, t, bits = tonumber(f[3]), tonumber(f[4]), f[5]
    if not (li and ns.PRERAID.lists[li] and t and bits and bits:match("^[%w%+/]*$")) then return end
    local rec = ns.gearTicks(li)
    if t <= (rec.t or 0) then return end
    rec.t, rec.got = t, decode(li, bits)
    ns.fire()
  elseif f[1] == "GA" then
    local theirs, behind = {}, false
    for v in (f[3] or ""):gmatch("[^,]+") do theirs[#theirs + 1] = tonumber(v) or 0 end
    local newer = {}
    for i in ipairs(ns.PRERAID.lists) do
      local t = ns.gearTicks(i).t or 0
      if t > (theirs[i] or 0) then newer[#newer + 1] = i elseif (theirs[i] or 0) > t then behind = true end
    end
    -- A short random wait: when several of us have the same news, it's not all sent at once.
    if #newer > 0 then
      C_Timer.After(1 + math.random() * 4, function()
        for _, i in ipairs(newer) do sendList(i) end
      end)
    end
    if behind and GetTime() - lastAsk > 60 then lastAsk = GetTime(); C_Timer.After(2 + math.random() * 4, sendAsk) end
  end
end

local bagTimer
local function scanSoon(bank)
  if bagTimer then bagTimer:Cancel() end
  bagTimer = C_Timer.NewTimer(2, function() bagTimer = nil; pcall(scanOwned, bank) end)
end
local bankOpen = false

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
  if not ns.PRERAID then return end
  if event == "PLAYER_LOGIN" then
    pcall(hookTooltips)
    pcall(hookRolls)
    if not ns.PRERAID.slots or not self() then return end
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
    -- After the guild's name is known (Comm.lua drops lines until then) and the login rush.
    C_Timer.After(15, function() pcall(scanOwned); lastAsk = GetTime(); sendAsk() end)
  elseif event == "BANKFRAME_OPENED" then bankOpen = true; scanSoon(true)
  elseif event == "BANKFRAME_CLOSED" then bankOpen = false
  else scanSoon(bankOpen) end
end)

ns.preRaidForTest = { tooltip = onItemTooltip, rollText = rollText, updateRoll = updateRoll, reset = function() me = nil end,
  encode = encode, decode = decode, scan = function(bank) scanOwned(bank) end, picks = picksOf, ask = sendAsk }
