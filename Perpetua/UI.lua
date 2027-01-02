-- The Perpetua window (/perpetua): Guild, Character, Attunements, Professions and Export tabs, all read from
-- what guild sync has collected (ns.players()). Styled after the site by Theme.lua; the only Blizzard
-- templates used are the scroll frame and the checkbox.
local _, ns = ...
local safe, try, T = ns.safe, ns.try, ns.T

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:15|t"
local NOT_READY = "|cff7a8298—|r"
local MEDIA_DOT = "Interface\\AddOns\\Perpetua\\Media\\dot"
local ROW_H = 20 -- the game's list rows (Who, Communities) are about this tall

local main, tabs, pages, current = nil, {}, {}, nil
ns.selected = nil -- name shown in the Character tab

local function color(hex, s) return "|cff" .. hex .. s .. "|r" end
local function classed(name, classFile) return color(ns.classColor(classFile), safe(name)) end

-- All players this guild has heard from, merged with the guild roster when asked (members without the addon).
local function everyone(includeRoster)
  local list, byName = {}, {}
  for name, rec in pairs(ns.players()) do
    if type(rec) == "table" then
      local row = { name = name, rec = rec, profile = rec.profile, class = rec.class, level = ns.levelOf(name, rec.level) }
      list[#list + 1] = row
      byName[name] = row
    end
  end
  if includeRoster and GetNumGuildMembers then
    for i = 1, (try(GetNumGuildMembers) or 0) do
      local full, _, _, level, _, _, _, _, online, _, classFile = try(GetGuildRosterInfo, i)
      local name = ns.playerKey(full)
      if name and not byName[name] then
        list[#list + 1] = { name = name, class = classFile, level = level, online = online, noAddon = true }
      end
    end
  end
  return list
end

-- ---------- list widget ----------
-- cols = { { title, width, justify, pill = true, font = "num" } }; rows = { { cells = {...}, onClick = fn,
-- onEnter = fn, bar = { r, g, b } (a class-colour bar at the row's left edge), selected = true } }. A pill column's
-- cell is { text, gold } and draws as an outlined tag. font picks the cells' font (T.fonts; "small" if none):
-- "num" for columns of numbers, so they line up. from = n shows the row's nth cell (a narrower list over the same
-- rows). L:SetSort(i, desc) marks the column showing cell i, the one the list is sorted by.

local function List(parent, cols, onSort)
  local L = { rows = {}, cols = cols }
  -- The list sits in an inset well, like the game's lists.
  local well = CreateFrame("Frame", nil, parent)
  well:SetPoint("TOPLEFT", -2, 2); well:SetPoint("BOTTOMRIGHT", 2, -2)
  T.inset(well)
  L.well = well
  local header = CreateFrame("Frame", nil, parent)
  header:SetPoint("TOPLEFT", 0, 0)
  header:SetPoint("TOPRIGHT", -26, 0)
  header:SetHeight(22)
  -- Column headers like the game's (WhoFrameColumnHeader): a dark bar, lit along the top, a black seam between columns.
  local hbg = T.gradient(header, "BACKGROUND", "VERTICAL", { 0.13, 0.12, 0.10 }, 1, { 0.23, 0.21, 0.18 }, 1); hbg:SetAllPoints()
  local hshine = T.fill(header, "BORDER", { 1, 0.92, 0.78 }, 0.12); hshine:SetHeight(1); hshine:SetPoint("TOPLEFT"); hshine:SetPoint("TOPRIGHT")
  local x = 12
  for i, c in ipairs(cols) do
    local h = CreateFrame("Button", nil, header)
    h:SetPoint("LEFT", x, 0)
    h:SetSize(c[2], 22)
    local fs = T.text(h, "label", c[3])
    fs:SetAllPoints()
    fs:SetText(c[1])
    h.label = fs
    local seam = T.fill(header, "ARTWORK", { 0, 0, 0 }, 1); seam:SetWidth(1); seam:SetPoint("TOP", h, "TOPRIGHT", 4, 0); seam:SetPoint("BOTTOM", h, "BOTTOMRIGHT", 4, 0)
    -- The sorted column: a small gold arrow beside its title, on the side the text sits.
    h.mark = h:CreateFontString(nil, "OVERLAY"); h.mark:SetFontObject(T.fonts.label); h.mark:SetText("v"); h.mark:Hide()
    h.mark:SetPoint(c[3] == "RIGHT" and "RIGHT" or "LEFT", h, c[3] == "RIGHT" and "LEFT" or "LEFT", c[3] == "RIGHT" and -2 or ((fs.GetStringWidth and fs:GetStringWidth() or 30) + 4), 0)
    if onSort then
      h:SetScript("OnClick", function() onSort(i) end)
      h:SetScript("OnEnter", function() fs:SetTextColor(T.C.pale[1], T.C.pale[2], T.C.pale[3]) end)
      h:SetScript("OnLeave", function() local k = L.sorted == (c.from or i) and T.C.pale or T.C.gold; fs:SetTextColor(k[1], k[2], k[3]) end)
    end
    c.header = h
    x = x + c[2] + 8
  end
  L.header = header
  function L:SetSort(i, desc)
    L.sorted = i
    for j, c in ipairs(cols) do
      local on = (c.from or j) == i
      local k = on and T.C.pale or T.C.gold
      c.header.label:SetTextColor(k[1], k[2], k[3])
      c.header.mark:SetText(desc and "v" or "^")
      c.header.mark:SetShown(on)
    end
  end

  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 0, -24)
  scroll:SetPoint("BOTTOMRIGHT", -26, 0)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(x, 1)
  scroll:SetScrollChild(child)
  L.child, L.scroll = child, scroll

  -- Only the rows that fit on screen exist (plus one); scrolling moves them and fills them with the rows now in
  -- view. A guild of 500 costs ~20 frames and ~20 rows of text per redraw instead of 500.
  local function row(i)
    if L.rows[i] then return L.rows[i] end
    local r = CreateFrame("Button", nil, child)
    r:SetHeight(ROW_H)
    r:SetPoint("RIGHT", child, "RIGHT")
    -- Every other row a breath lighter, so the eye can follow a row across; a soft gold wash on hover.
    r.zebra = T.fill(r, "BACKGROUND", T.C.text, 0.025); r.zebra:SetAllPoints()
    local hl = T.fill(r, "HIGHLIGHT", T.C.sel, 0.18)
    hl:SetAllPoints()
    r.bar = T.fill(r, "ARTWORK", { 1, 1, 1 }, 1)
    r.bar:SetPoint("TOPLEFT", 0, -1); r.bar:SetPoint("BOTTOMLEFT", 0, 1); r.bar:SetWidth(3)
    -- Selected: the quest log's blue bar, lit along its top and bottom edges.
    r.selFill = T.gradient(r, "BACKGROUND", "HORIZONTAL", T.C.sel, 0.40, T.C.sel, 0.16)
    r.selFill:SetAllPoints()
    local e1 = T.fill(r, "BORDER", { 0.59, 0.75, 1 }, 0.35); e1:SetHeight(1); e1:SetPoint("TOPLEFT"); e1:SetPoint("TOPRIGHT")
    local e2 = T.fill(r, "BORDER", { 0.59, 0.75, 1 }, 0.35); e2:SetHeight(1); e2:SetPoint("BOTTOMLEFT"); e2:SetPoint("BOTTOMRIGHT")
    r.selEdge = { SetShown = function(_, on) e1:SetShown(on); e2:SetShown(on) end }
    r.cells, r.pills = {}, {}
    local cx = 12
    for c, col in ipairs(cols) do
      local fs = T.text(r, col.font or "small", col[3])
      fs:SetPoint("LEFT", cx, 0)
      fs:SetWidth(col[2])
      r.cells[c] = fs
      if col.pill then
        local pill = T.pill(r, col[2])
        pill:SetPoint("LEFT", cx, 0)
        r.pills[c] = pill
      end
      cx = cx + col[2] + 8
    end
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button) if self.data and self.data.onClick then self.data.onClick(self.data, button, self) end end)
    r:SetScript("OnEnter", function(self)
      if not self.data then return end
      if self.data.onEnter then self.data.onEnter(self, self.data) end
      -- Anything cut short with "…" is in the tooltip in full, so no text is ever out of reach.
      local cut = {}
      for c, fs in ipairs(self.cells) do
        if fs:IsShown() and fs.IsTruncated and fs:IsTruncated() and (fs:GetText() or "") ~= "" then cut[#cut + 1] = c end
      end
      if #cut == 0 then return end
      if not (GameTooltip:IsShown() and GameTooltip:GetOwner() == self) then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      else
        GameTooltip:AddLine(" ")
      end
      for _, c in ipairs(cut) do
        local title = cols[c][1] ~= "" and cols[c][1] or nil
        if title then GameTooltip:AddLine(title, T.C.gold[1], T.C.gold[2], T.C.gold[3]) end
        GameTooltip:AddLine(self.cells[c]:GetText(), 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    L.rows[i] = r
    return r
  end

  local function fill(r, d, index)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_H)
    r:SetPoint("RIGHT", child, "RIGHT")
    if r.data == d and r.index == index then r:Show() return end -- already showing this row
    r.data, r.index = d, index
    for c = 1, #cols do
      local v = d.cells[cols[c].from or c]
      if r.pills[c] then
        r.cells[c]:SetText("")
        r.pills[c]:SetShown(type(v) == "table" and v[1] ~= nil and v[1] ~= "")
        if type(v) == "table" then r.pills[c]:Set(v[1], v[2]) end
      else
        r.cells[c]:SetText(v or "")
      end
    end
    r.bar:SetShown(d.bar ~= nil)
    if d.bar then r.bar:SetVertexColor(d.bar[1], d.bar[2], d.bar[3], 1) end
    r.zebra:SetShown(index % 2 == 0)
    r.selFill:SetShown(d.selected and true or false)
    r.selEdge:SetShown(d.selected and true or false)
    r:Show()
  end

  -- Rows in view for the current scroll position.
  local function layout()
    local data = L.data or {}
    local height = scroll:GetHeight() or 0
    if height <= 0 then height = 600 end
    local first = math.max(1, math.floor((scroll:GetVerticalScroll() or 0) / ROW_H) + 1)
    local count = math.ceil(height / ROW_H) + 1
    local used = 0
    for index = first, math.min(#data, first + count - 1) do
      used = used + 1
      fill(row(used), data[index], index)
    end
    for i = used + 1, #L.rows do L.rows[i]:Hide(); L.rows[i].data = nil; L.rows[i].index = nil end
  end
  scroll:HookScript("OnVerticalScroll", layout)
  scroll:HookScript("OnSizeChanged", layout)
  -- Whole rows only: the visible area ends on a row's edge, so the last row isn't cut in half.
  local function snap()
    local h = parent:GetHeight() or 0
    if h <= 24 then return end
    scroll:SetPoint("BOTTOMRIGHT", -26, (h - 24) % ROW_H)
  end
  parent:HookScript("OnSizeChanged", snap)
  snap()

  -- An empty list says so, in a line (L:SetEmpty(text) before SetRows), over a faint crest.
  local empty = CreateFrame("Frame", nil, parent)
  empty:SetPoint("TOPLEFT", 0, -24); empty:SetPoint("BOTTOMRIGHT", -26, 0)
  empty.crest = empty:CreateTexture(nil, "ARTWORK"); empty.crest:SetTexture(T.CREST); empty.crest:SetSize(64, 64)
  empty.crest:SetPoint("TOP", 0, -70); empty.crest:SetAlpha(0.12)
  empty.text = T.text(empty, "muted", "CENTER"); empty.text:SetPoint("TOP", empty.crest, "BOTTOM", 0, -12)
  empty.text:SetWidth(420); empty.text:SetWordWrap(true)
  empty:Hide()
  function L:SetEmpty(text) L.emptyText = text end

  function L:SetRows(data)
    child:SetWidth(math.max(scroll:GetWidth() or 0, 1))
    L.data = data
    empty:SetShown(#data == 0 and L.emptyText ~= nil)
    empty.text:SetText(L.emptyText or "")
    -- New data: every visible row is filled again (the tables are new, so the "already showing" check misses).
    child:SetHeight(math.max(1, #data * ROW_H))
    -- Fewer rows than before can leave the scroll past the end.
    local maxScroll = math.max(0, #data * ROW_H - (scroll:GetHeight() or 0))
    if (scroll:GetVerticalScroll() or 0) > maxScroll then scroll:SetVerticalScroll(maxScroll) end
    layout()
  end
  return L
end

ns.List = List -- GuildUI.lua's roster uses it too

-- ---------- text canvas (Character tab) ----------
-- Two scrolling columns of lines; item lines are buttons with the item's tooltip.

local LINE_H = { name = 24, heading = 22, body = 19, small = 18, muted = 17 }

local function Canvas(parent, layout)
  local C = { lines = {}, rules = {}, used = 0, usedRules = 0, y = { 0, 0 }, col = 1 }
  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", -26, 0)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(layout and layout.width or 780, 1)
  scroll:SetScrollChild(child)
  local COL_X, COL_W = layout and layout.x or { 6, 386 }, layout and layout.w or 356
  -- Without a layout the two columns split whatever width the canvas has (worked out on each Reset: the window's
  -- size is known by then).
  local function fit()
    if layout and not layout.single then return end
    local w = scroll:GetWidth() or 0
    if w < 200 then return end
    local half = math.floor(w / 2)
    if layout then COL_X, COL_W = { 6, 6 }, w - 24 else COL_X, COL_W = { 10, half + 14 }, half - 30 end
    child:SetWidth(w)
    -- Two columns sit in two inset wells, like the game's two-pane windows.
    if not layout then
      C.wells = C.wells or {}
      for i = 1, 2 do
        local well = C.wells[i]
        if not well then well = CreateFrame("Frame", nil, parent); well:SetFrameLevel(math.max(0, scroll:GetFrameLevel() - 1)); T.inset(well); C.wells[i] = well end
        well:ClearAllPoints()
        well:SetPoint("TOPLEFT", parent, "TOPLEFT", COL_X[i] - 8, 2); well:SetPoint("BOTTOM", parent, "BOTTOM", 0, -2)
        well:SetWidth(COL_W + 14)
      end
    end
  end

  function C:Reset()
    for _, l in ipairs(self.lines) do l:Hide(); l.link = nil; l.onClick = nil; l.actionText = nil; if l.under then l.under:Hide() end end
    for _, r in ipairs(self.rules) do r:Hide() end
    for _, f in ipairs(self.paras or {}) do f:Hide() end
    for _, b in ipairs(self.bars or {}) do b.meter:Hide(); b.text:Hide() end
    self.usedBars = 0
    fit()
    self.used, self.usedRules, self.usedParas, self.y, self.col = 0, 0, 0, { 0, 0 }, 1
    scroll:SetVerticalScroll(0)
  end
  function C:Col(n) self.col = n end
  function C:Gap(h) self.y[self.col] = self.y[self.col] + (h or 10) end
  -- text, font key (Theme fonts), link (hyperlink for the tooltip), indent, right (short text kept at the right
  -- edge: a long text is cut short before it, never the right text)
  function C:Line(text, fontKey, link, indent, right)
    fontKey = fontKey or "body"
    self.used = self.used + 1
    local l = self.lines[self.used]
    if not l then
      l = CreateFrame("Button", nil, child)
      l.fs = T.text(l, "body")
      l.right = T.text(l, "body", "RIGHT")
      l.right:SetPoint("TOPRIGHT"); l.right:SetPoint("BOTTOMRIGHT")
      l:SetScript("OnEnter", function(b)
        if not b.link then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, b.link)
        GameTooltip:Show()
      end)
      l:SetScript("OnLeave", function() GameTooltip:Hide() end)
      l:SetScript("OnClick", function(b) if b.onClick then b.onClick() end end)
      self.lines[self.used] = l
    end
    l.fs:SetFontObject(T.fonts[fontKey])
    l.fs:SetWordWrap(false)
    l.fs:SetText(text)
    l.right:SetFontObject(T.fonts[(fontKey == "small" or fontKey == "body") and "num" or fontKey]) -- numbers, mostly
    l.right:SetText(right or "")
    l.right:SetShown(right ~= nil)
    l.fs:ClearAllPoints()
    l.fs:SetPoint("TOPLEFT"); l.fs:SetPoint("BOTTOMLEFT")
    if right then l.fs:SetPoint("RIGHT", l.right, "LEFT", -8, 0) else l.fs:SetPoint("RIGHT") end
    local h = LINE_H[fontKey] or 20
    local col = self.col
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", COL_X[col] + (indent or 0), -self.y[col])
    l:SetSize(COL_W - (indent or 0), h)
    l.link = link
    l.onClick = nil
    l:Show()
    self.y[col] = self.y[col] + h
    child:SetHeight(math.max(self.y[1], self.y[2]) + 10)
    return l
  end
  -- Wrapped text (forum posts). Each paragraph gets a font string anchored only at its top and sides, so WoW
  -- lays out every line and GetStringHeight reports the real height (a fixed-height box would clip it).
  C.paras, C.usedParas = {}, 0
  function C:Para(text, fontKey, indent)
    self.usedParas = self.usedParas + 1
    local fs = self.paras[self.usedParas]
    if not fs then
      fs = child:CreateFontString(nil, "OVERLAY")
      fs:SetJustifyH("LEFT")
      fs:SetJustifyV("TOP")
      fs:SetWordWrap(true)
      self.paras[self.usedParas] = fs
    end
    local col = self.col
    fs:SetFontObject(T.fonts[fontKey or "body"])
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", COL_X[col] + (indent or 0), -self.y[col])
    fs:SetWidth(COL_W - (indent or 0))
    fs:SetText(text)
    fs:Show()
    local h = math.max(LINE_H[fontKey or "body"] or 20, math.ceil((fs:GetStringHeight() or 16) + 6))
    self.y[col] = self.y[col] + h
    child:SetHeight(math.max(self.y[1], self.y[2]) + 10)
    return fs
  end
  -- A line you can click (opens the copy box for a site address, another page): warm text that turns pale and
  -- underlined under the mouse, the same everywhere.
  function C:Action(text, onClick, fontKey, indent)
    local l = self:Line(color(T.HEX.warm, text), fontKey or "small", nil, indent)
    l.onClick, l.actionText = onClick, text
    if not l.under then
      l.under = T.fill(l, "ARTWORK", T.C.pale, 0.8); l.under:SetHeight(1); l.under:Hide()
      l:HookScript("OnEnter", function(b) if b.onClick and b.actionText then b.under:Show(); b.fs:SetText(color(T.HEX.pale, b.actionText)) end end)
      l:HookScript("OnLeave", function(b)
        b.under:Hide()
        if b.onClick and b.actionText then b.fs:SetText(color(T.HEX.warm, b.actionText)) end
      end)
    end
    l.under:ClearAllPoints()
    l.under:SetPoint("BOTTOMLEFT", l.fs, "BOTTOMLEFT", 0, 3)
    l.under:SetWidth(math.max(1, math.min(l.fs:GetStringWidth() or 0, l:GetWidth() or 0)))
    return l
  end
  -- A label, a gold progress bar and a value on one line (professions, reputation).
  C.bars, C.usedBars = {}, 0
  function C:Bar(label, value, fraction, indent)
    local l = self:Line(label, "small", nil, indent)
    self.usedBars = self.usedBars + 1
    local b = self.bars[self.usedBars]
    if not b then
      b = { meter = T.meter(child), text = T.text(child, "muted", "RIGHT") }
      self.bars[self.usedBars] = b
    end
    local w = COL_W - (indent or 0)
    b.meter:ClearAllPoints(); b.meter:SetPoint("LEFT", l, "LEFT", math.floor(w * 0.36), 0); b.meter:SetWidth(math.floor(w * 0.40))
    b.text:ClearAllPoints(); b.text:SetPoint("RIGHT", l, "RIGHT", -10, 0); b.text:SetWidth(math.floor(w * 0.22))
    b.meter:SetValue(fraction); b.text:SetText(value or "")
    b.meter:Show(); b.text:Show()
    return l
  end
  -- Section heading: Cinzel caps over a faint gold hairline.
  function C:Heading(text)
    if self.y[self.col] > 0 then self:Gap(12) end
    self:Line(text, "heading")
    self.usedRules = self.usedRules + 1
    local r = self.rules[self.usedRules]
    if not r then r = T.fill(child, "ARTWORK", { 1, 0.92, 0.78 }, 0.12); r:SetHeight(1); self.rules[self.usedRules] = r end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", COL_X[self.col], -(self.y[self.col] - 2))
    r:SetWidth(COL_W - 10)
    r:Show()
    self:Gap(4)
  end
  return C
end

-- ---------- Guild tab ----------


-- Icons for the profession list; anything else gets the question mark.
local PROF_ICON = {
  Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Enchanting = "Trade_Engraving",
  Engineering = "Trade_Engineering", Leatherworking = "INV_Misc_ArmorKit_17", Tailoring = "Trade_Tailoring",
  Jewelcrafting = "INV_Misc_Gem_01", Inscription = "INV_Inscription_Tradeskill01", Cooking = "INV_Misc_Food_15",
  ["First Aid"] = "Spell_Holy_SealOfSacrifice", Fishing = "Trade_Fishing", Mining = "Trade_Mining",
  Herbalism = "Trade_Herbalism", Skinning = "INV_Misc_Pelt_Wolf_01",
}
ns.PROF_ICON = PROF_ICON

-- Primary professions as icon + skill ("[icon]300  [icon]225"): two always fit in a narrow column, and the names
-- are in the tooltip (professionLines).
local function professionsIcons(p)
  local out = {}
  for _, x in ipairs(p and p.profs or {}) do
    if x.p == 1 then
      out[#out + 1] = "|TInterface\\Icons\\" .. (PROF_ICON[x.n] or "INV_Misc_QuestionMark") .. ":15:15:0:0:64:64:5:59:5:59|t"
        .. color(T.HEX.pale, x.r and (" " .. x.r) or "")
    end
  end
  return table.concat(out, "   ")
end
-- Every profession with its skill, primary first, for tooltips: { { icon text, name, skill }, ... }.
local function professionLines(p)
  local out = {}
  for _, prim in ipairs({ 1, 0 }) do
    for _, x in ipairs(p and p.profs or {}) do
      if (x.p == 1 and 1 or 0) == prim then
        out[#out + 1] = { "|TInterface\\Icons\\" .. (PROF_ICON[x.n] or "INV_Misc_QuestionMark") .. ":14:14:0:0:64:64:5:59:5:59|t ", safe(x.n), x.r, prim == 1 }
      end
    end
  end
  return out
end
ns.professionsIcons, ns.professionLines = professionsIcons, professionLines

local function professionsText(p)
  local out = {}
  for _, x in ipairs(p and p.profs or {}) do
    if x.p == 1 then out[#out + 1] = safe(x.n) .. (x.r and color(T.HEX.muted, " " .. x.r) or "") end
  end
  return table.concat(out, ", ")
end

local function raidsText(p)
  local out = {}
  for _, a in ipairs(ns.ATTUNEMENTS) do
    if a.group == "Raids" and ns.attuned(p, a) then out[#out + 1] = a.short end
  end
  return color(T.HEX.gold, table.concat(out, " "))
end

-- Characters grouped by WoW account: every profile lists the account's other characters (PerpetuaDB.account on
-- theirs), so anyone linked by those lists is one person. Returns name -> group (a shared table of names).
local function accountGroups(names)
  local parent = {}
  local function find(x)
    while parent[x] and parent[x] ~= x do x = parent[x] end
    return x
  end
  local function union(a, b)
    parent[a] = parent[a] or a
    parent[b] = parent[b] or b
    local ra, rb = find(a), find(b)
    if ra ~= rb then parent[rb] = ra end
  end
  for _, name in ipairs(names) do
    parent[name] = parent[name] or name
    local rec = ns.players()[name]
    for _, alt in ipairs(rec and rec.profile and rec.profile.alts or {}) do
      if alt.n then union(name, ns.fullName(alt.n, alt.s)) end
    end
  end
  for alt in pairs(PerpetuaDB.account or {}) do if ns.selfName then union(ns.selfName, alt) end end
  local groups, out = {}, {}
  for _, name in ipairs(names) do
    local root = find(name)
    groups[root] = groups[root] or {}
    table.insert(groups[root], name)
    out[name] = groups[root]
  end
  return out
end

ns.professionsText, ns.raidsText, ns.accountGroups = professionsText, raidsText, accountGroups

-- The Guild page itself lives in GuildUI.lua (roster, guild sync's data and the officer tools in one list).
local function buildGuild(page) ns.buildRoster(page) end
local function renderGuild() ns.renderRoster() end

-- ---------- Character tab ----------

local char = { view = "Gear" }

-- The Character page, like the game's character and talent windows: Gear (a paper doll: slots down the sides, weapons
-- along the bottom, stats and professions in the middle) and Talents (the three trees side by side on the game's tree
-- art, every talent with its icon and rank, arrows for what needs what, the game's tooltip). Anyone's, from their
-- profile: the trees come from TalentData.lua, the ranks from the profile.

local function itemLink(g)
  return "item:" .. g.id .. ":" .. (g.e or 0) .. ":0:0:0:0:" .. (g.sf or 0)
end

-- What an item is enchanted with, as its tooltip says it ("Enchanted: +9 Agility"), without the word in front. A
-- profile can have the enchant's number and no text (Collect.lua's tooltip read came up empty): then just that it is.
local function enchantOf(g)
  local en = type(g.en) == "string" and g.en:gsub("^Enchanted:%s*", "") or ""
  if en ~= "" then return en end
  return type(g.e) == "number" and g.e > 0 and "Enchanted" or nil
end

-- One paper-doll slot: the item's icon with a quality-coloured edge, its name, the slot under it and the enchant
-- under that. right = the right-hand column (icon on the right, text right-aligned).
local function slotButton(parent, right)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(240, 40)
  b.edge = CreateFrame("Frame", nil, b); b.edge:SetSize(39, 39)
  b.edge:SetPoint(right and "RIGHT" or "LEFT", 0, 0)
  b.edgeFill = T.fill(b.edge, "BACKGROUND", { 0.3, 0.3, 0.3 }, 1); b.edgeFill:SetAllPoints()
  b.icon = b.edge:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.name = T.text(b, "small", right and "RIGHT" or "LEFT")
  b.slot = T.text(b, "muted", right and "RIGHT" or "LEFT")
  b.ench = T.text(b, "small", right and "RIGHT" or "LEFT")
  -- Two lines sit beside the icon's middle; a third (the enchant) moves them up so all three stay centred on it.
  function b:SetEnchant(en)
    self.ench:SetText(en and color(T.HEX.ok, safe(en)) or "")
    self.ench:SetShown(en ~= nil)
    local y = en and 3 or -4
    self.name:ClearAllPoints()
    if right then
      self.name:SetPoint("TOPRIGHT", self.edge, "TOPLEFT", -8, y); self.name:SetPoint("LEFT", 0, 0)
    else
      self.name:SetPoint("TOPLEFT", self.edge, "TOPRIGHT", 8, y); self.name:SetPoint("RIGHT", 0, 0)
    end
  end
  b:SetEnchant(nil)
  local near, far = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT"
  b.slot:SetPoint("TOP" .. near, b.name, "BOTTOM" .. near, 0, -3)
  b.ench:SetPoint("TOP" .. near, b.slot, "BOTTOM" .. near, 0, -3); b.ench:SetPoint(far, b, far, 0, 0)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b.edge); hl:SetTexture("Interface\\Buttons\\WHITE8X8"); hl:SetVertexColor(1, 1, 1, 0.15)
  b:SetScript("OnEnter", function(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- The paper doll's places: { slot id, side, row } (side 1 left, 2 right, 3 the weapons row). Shirt and tabard are
-- left out (less on screen).
local DOLL = {
  { 1, 1, 1 }, { 2, 1, 2 }, { 3, 1, 3 }, { 15, 1, 4 }, { 5, 1, 5 }, { 9, 1, 6 },
  { 10, 2, 1 }, { 6, 2, 2 }, { 7, 2, 3 }, { 8, 2, 4 }, { 11, 2, 5 }, { 12, 2, 6 }, { 13, 2, 7 }, { 14, 2, 8 },
  { 16, 3, 1 }, { 17, 3, 2 }, { 18, 3, 3 },
}
local SLOT_NAME = {}
for _, s in ipairs(ns.SLOTS) do SLOT_NAME[s[1]] = s[2] end

-- ---- talent trees ----
local TREE_W, TREE_H = 250, 494
local function tx(c) return 23 + c * 56 end
local function ty(r) return 36 + r * 63 end
local GOLD, GREEN, GREY = { 1, 0.82, 0 }, { 0.1, 1, 0.1 }, { 0.36, 0.36, 0.36 }

local function talentTooltip(btn)
  local tree, t, rank = btn.tree, btn.t, btn.rank or 0
  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  GameTooltip:AddLine(t.n, 1, 1, 1)
  GameTooltip:AddLine("Rank " .. rank .. "/" .. t.m, 1, 1, 1)
  if rank == 0 and (tree.points or 0) < t.r * 5 then
    GameTooltip:AddLine("Requires " .. (t.r * 5) .. " points in " .. tree.n .. " Talents", 1, 0.13, 0.13)
  end
  if t.req then
    local need = tree.data.t[t.req[1]]
    if need and (tree.ranks[t.req[1]] or 0) < t.req[2] then
      GameTooltip:AddLine("Requires " .. t.req[2] .. " point" .. (t.req[2] > 1 and "s" or "") .. " in " .. need.n, 1, 0.13, 0.13)
    end
  end
  GameTooltip:AddLine(t.d[math.max(1, rank)] or "", 1, 0.82, 0, true)
  if rank > 0 and rank < t.m then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Next rank:", 1, 1, 1)
    GameTooltip:AddLine(t.d[rank + 1] or "", 1, 0.82, 0, true)
  end
  GameTooltip:Show()
end

local function buildTree(parent, i)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(TREE_W, TREE_H); f:SetPoint("TOPLEFT", (i - 1) * (TREE_W + 11), 0)
  f:SetClipsChildren(true)
  local black = T.fill(f, "BACKGROUND", { 0, 0, 0 }, 1); black:SetAllPoints()
  -- The game's tree art comes in four pieces (256 + 64 wide, 256 + 128 tall, of which 300 x 331 is the picture),
  -- stretched to the panel.
  local sx, sy = TREE_W / 300, TREE_H / 331
  f.art = {}
  local pieces = {
    { "TopLeft", 0, 0, 256, 256, 1, 1 }, { "TopRight", 256, 0, 44, 256, 44 / 64, 1 },
    { "BottomLeft", 0, 256, 256, 75, 1, 75 / 128 }, { "BottomRight", 256, 256, 44, 75, 44 / 64, 75 / 128 },
  }
  for _, pc in ipairs(pieces) do
    local tex = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    tex:SetPoint("TOPLEFT", pc[2] * sx, -pc[3] * sy); tex:SetSize(pc[4] * sx, pc[5] * sy)
    tex:SetTexCoord(0, pc[6], 0, pc[7])
    tex:SetAlpha(0.75)
    f.art[#f.art + 1] = { tex = tex, piece = pc[1] }
  end
  local top = T.gradient(f, "BACKGROUND", "VERTICAL", { 0, 0, 0 }, 0, { 0, 0, 0 }, 0.6); top:SetDrawLayer("BACKGROUND", 2)
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(70)
  local bottom = T.gradient(f, "BACKGROUND", "VERTICAL", { 0, 0, 0 }, 0.6, { 0, 0, 0 }, 0); bottom:SetDrawLayer("BACKGROUND", 2)
  bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(70)
  T.outline(f, 0, { 0, 0, 0 }, 1)
  local head = T.gradient(f, "BORDER", "VERTICAL", { 0, 0, 0 }, 0.35, { 0, 0, 0 }, 0.8)
  head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(24)
  f.name = T.text(f, "heading"); f.name:SetPoint("TOPLEFT", 10, -5)
  f.pointsText = T.text(f, "small", "RIGHT"); f.pointsText:SetPoint("TOPRIGHT", -10, -6)
  f.buttons, f.arrows = {}, {}
  return f
end

local function arrowPart(f, n)
  local a = f.arrows[n]
  if not a then
    a = { line = f:CreateTexture(nil, "ARTWORK"), line2 = f:CreateTexture(nil, "ARTWORK"), head = f:CreateTexture(nil, "ARTWORK", nil, 2) }
    a.line:SetTexture("Interface\\Buttons\\WHITE8X8"); a.line2:SetTexture("Interface\\Buttons\\WHITE8X8")
    a.head:SetTexture("Interface\\AddOns\\Perpetua\\Media\\diamond"); a.head:SetSize(11, 11)
    f.arrows[n] = a
  end
  return a
end

local function talentButton(f, n)
  local b = f.buttons[n]
  if b then return b end
  b = CreateFrame("Button", nil, f)
  b:SetSize(36, 36)
  b:SetFrameLevel(f:GetFrameLevel() + 3)
  b.ring = T.fill(b, "BACKGROUND", GREY, 1); b.ring:SetPoint("TOPLEFT", -2, 2); b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
  T.outline(b, -3, { 0, 0, 0 }, 1, "BACKGROUND")
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture("Interface\\Buttons\\WHITE8X8"); hl:SetVertexColor(1, 1, 1, 0.18)
  b.badge = CreateFrame("Frame", nil, b); b.badge:SetSize(22, 14); b.badge:SetPoint("BOTTOMRIGHT", 9, -6)
  b.badge:SetFrameLevel(b:GetFrameLevel() + 2)
  local bbg = T.fill(b.badge, "BACKGROUND", { 0, 0, 0 }, 0.9); bbg:SetAllPoints()
  b.badgeEdge = T.outline(b.badge, 0, GREY, 1)
  b.rankText = T.text(b.badge, "num", "CENTER"); b.rankText:SetPoint("CENTER", 0, 0)
  b:SetScript("OnEnter", talentTooltip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.buttons[n] = b
  return b
end

-- The profile's ranks by talent: keyed by tree and name (the profile's tr is the tree's place in ns.TREES), with the
-- name alone as a fallback for profiles that didn't say which tree.
local function profileRanks(p)
  local by = {}
  for _, t in ipairs(p and p.talents and p.talents.list or {}) do
    if t.n then
      if t.tr then by[t.tr .. "|" .. t.n] = t.r end
      by["|" .. t.n] = by["|" .. t.n] or t.r
    end
  end
  return by
end

local function renderTree(f, i, data, by)
  f.data, f.n = data, data.n
  for _, a in ipairs(f.art) do a.tex:SetTexture("Interface\\TalentFrame\\" .. data.bg .. "-" .. a.piece) end
  f.ranks, f.points = {}, 0
  for k, t in ipairs(data.t) do
    local r = by[i .. "|" .. t.n] or by["|" .. t.n] or 0
    f.ranks[k] = math.min(r, t.m)
    f.points = f.points + f.ranks[k]
  end
  f.name:SetText(data.n)
  f.pointsText:SetText(color("ffffff", f.points))
  local na = 0
  for k, t in ipairs(data.t) do
    local b = talentButton(f, k)
    local r = f.ranks[k]
    b.tree, b.t, b.rank = f, t, r
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", tx(t.c), -ty(t.r))
    b.icon:SetTexture("Interface\\Icons\\" .. t.i)
    local c = r == t.m and GOLD or r > 0 and GREEN or GREY
    b.ring:SetVertexColor(c[1], c[2], c[3], 1)
    b.icon:SetDesaturated(r == 0)
    b.icon:SetVertexColor(r == 0 and 0.55 or 1, r == 0 and 0.55 or 1, r == 0 and 0.55 or 1)
    b.badgeEdge:SetColor(c, 1)
    b.rankText:SetText(r)
    b.rankText:SetTextColor(c[1], c[2], c[3])
    b:Show()
    -- An arrow from what it needs: down a column, along a row, or along then down.
    if t.req and data.t[t.req[1]] then
      local s = data.t[t.req[1]]
      na = na + 1
      local a = arrowPart(f, na)
      local on = (f.ranks[t.req[1]] or 0) >= t.req[2]
      local ac = on and GOLD or GREY
      for _, tex in ipairs({ a.line, a.line2, a.head }) do tex:SetVertexColor(ac[1], ac[2], ac[3], 1); tex:Show() end
      a.line:ClearAllPoints(); a.line2:ClearAllPoints(); a.head:ClearAllPoints()
      if s.c == t.c then
        a.line:SetPoint("TOPLEFT", tx(t.c) + 16, -(ty(s.r) + 40)); a.line:SetSize(4, ty(t.r) - ty(s.r) - 46)
        a.line2:Hide()
        a.head:SetPoint("CENTER", f, "TOPLEFT", tx(t.c) + 18, -(ty(t.r) - 5))
      elseif s.r == t.r then
        local left = math.min(tx(s.c), tx(t.c)) + 40
        a.line:SetPoint("TOPLEFT", left, -(ty(t.r) + 16)); a.line:SetSize(math.abs(tx(t.c) - tx(s.c)) - 46, 4)
        a.line2:Hide()
        a.head:SetPoint("CENTER", f, "TOPLEFT", tx(t.c) > tx(s.c) and (tx(t.c) - 5) or (tx(t.c) + 41), -(ty(t.r) + 18))
      else
        local fromX = tx(t.c) > tx(s.c) and (tx(s.c) + 40) or (tx(t.c) + 16)
        a.line:SetPoint("TOPLEFT", fromX, -(ty(s.r) + 16)); a.line:SetSize(math.abs(tx(t.c) + 18 - (tx(s.c) + 18)) - 20 + 4, 4)
        a.line2:SetPoint("TOPLEFT", tx(t.c) + 16, -(ty(s.r) + 16)); a.line2:SetSize(4, ty(t.r) - ty(s.r) - 22)
        a.head:SetPoint("CENTER", f, "TOPLEFT", tx(t.c) + 18, -(ty(t.r) - 5))
      end
    end
  end
  for k = #data.t + 1, #f.buttons do f.buttons[k]:Hide() end
  for k = na + 1, #f.arrows do local a = f.arrows[k]; a.line:Hide(); a.line2:Hide(); a.head:Hide() end
  return f.points
end

local function buildCharacter(page)
  -- Gear / Talents, and who this is at the right of the same row.
  char.tabs = {}
  local x = 2
  for _, v in ipairs({ "Gear", "Talents" }) do
    local b = T.subTab(page, v, function() char.view = v; ns.refreshUI(true) end)
    b:SetPoint("TOPLEFT", x, 0)
    char.tabs[v] = b
    x = x + b:GetWidth() + 3
  end
  char.who = T.text(page, "heading", "RIGHT"); char.who:SetPoint("TOPRIGHT", -4, -2)
  char.line = T.text(page, "muted", "RIGHT"); char.line:SetPoint("TOPRIGHT", char.who, "BOTTOMRIGHT", 0, -2)
  char.line:SetHeight(1); char.line:Hide()

  local area = CreateFrame("Frame", nil, page)
  area:SetPoint("TOPLEFT", 0, -32); area:SetPoint("BOTTOMRIGHT")
  char.area = area
  char.msg = T.text(area, "body", "CENTER"); char.msg:SetPoint("CENTER", 0, 20); char.msg:SetWidth(520); char.msg:SetWordWrap(true)

  -- Gear: the paper doll in an inset.
  local gear = CreateFrame("Frame", nil, area); gear:SetAllPoints()
  T.inset(gear)
  char.gear = gear
  char.slots = {}
  for _, d in ipairs(DOLL) do
    local b = slotButton(gear, d[2] == 2)
    if d[2] == 1 then b:SetPoint("TOPLEFT", 12, -12 - (d[3] - 1) * 52)
    elseif d[2] == 2 then b:SetPoint("TOPRIGHT", -12, -12 - (d[3] - 1) * 52)
    else b:SetWidth(200); b:SetPoint("BOTTOMLEFT", 60 + (d[3] - 1) * 220, 12) end
    char.slots[d[1]] = b
  end
  local mid = CreateFrame("Frame", nil, gear)
  mid:SetPoint("TOPLEFT", 270, -10); mid:SetPoint("BOTTOMRIGHT", gear, "BOTTOMLEFT", 500, 60)
  char.canvas = Canvas(mid, { single = true })
  -- Defense sits in the free space under Wrist: the middle column has no room left for it.
  local low = CreateFrame("Frame", nil, gear)
  low:SetPoint("TOPLEFT", 6, -320); low:SetSize(250, 126)
  char.defense = Canvas(low, { single = true })

  -- Talents: the three trees.
  local talents = CreateFrame("Frame", nil, area); talents:SetAllPoints()
  char.talents = talents
  char.trees = {}
  for i = 1, 3 do char.trees[i] = buildTree(talents, i) end
end

local function renderGear(p, rec)
  local bySlot = {}
  for _, g in ipairs(p.gear or {}) do bySlot[g.s] = g end
  for id, b in pairs(char.slots) do
    local g = bySlot[id]
    b.link = g and itemLink(g) or nil
    if g then
      local q = ns.QUALITY[g.q or 1] or "ffffff"
      b.icon:SetTexture(try(C_Item and C_Item.GetItemIconByID, g.id) or try(GetItemIcon, g.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
      b.icon:SetDesaturated(false)
      local r, gg, bb = tonumber(q:sub(1, 2), 16) / 255, tonumber(q:sub(3, 4), 16) / 255, tonumber(q:sub(5, 6), 16) / 255
      b.edgeFill:SetVertexColor(r, gg, bb, 1)
      b.name:SetText(color(q, safe(g.n or ("Item " .. g.id))))
    else
      b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); b.icon:SetDesaturated(true)
      b.edgeFill:SetVertexColor(0.3, 0.3, 0.3, 1)
      b.name:SetText(color(T.HEX.dim, "Empty"))
    end
    b.slot:SetText(SLOT_NAME[id] or "")
    b:SetEnchant(g and enchantOf(g))
  end
  local C = char.canvas
  C:Reset()
  local s, r = p.stats or {}, p.res or {}
  local D = char.defense
  D:Reset()
  if next(s) then
    -- Profiles from before 2.35 only have armor here. Nobody without a shield blocks, so a zero is left out.
    D:Heading("Defense")
    for _, k in ipairs({ { "Armor", s.armor }, { "Defense skill", s.def }, { "Dodge", s.dodge, true }, { "Parry", s.parry, true }, { "Block", s.block, true } }) do
      if k[2] and k[2] ~= 0 then
        D:Line(color(T.HEX.muted, k[1]), "small", nil, nil, color("ffffff", k[3] and string.format("%.1f%%", k[2]) or k[2]))
      end
    end
    C:Heading("Stats")
    for _, k in ipairs({ { "Health", s.hp }, { "Mana", s.mp }, { "Strength", s.str }, { "Agility", s.agi },
      { "Stamina", s.sta }, { "Intellect", s["int"] }, { "Spirit", s.spi } }) do
      if k[2] and k[2] ~= 0 then C:Line(color(T.HEX.muted, k[1]), "small", nil, nil, color("ffffff", k[2])) end
    end
    C:Heading("Resistances")
    for _, k in ipairs({ { "Fire", "fire" }, { "Nature", "nature" }, { "Frost", "frost" }, { "Shadow", "shadow" }, { "Arcane", "arcane" } }) do
      C:Line(color(T.HEX[k[2]], k[1]), "small", nil, nil, color("ffffff", r[k[2]] or 0))
    end
  end
  local profs = {}
  for _, prim in ipairs({ 1, 0 }) do
    for _, x in ipairs(p.profs or {}) do if (x.p == 1 and 1 or 0) == prim then profs[#profs + 1] = x end end
  end
  if #profs > 0 then
    C:Heading("Professions")
    for _, x in ipairs(profs) do
      C:Line("|TInterface\\Icons\\" .. (ns.PROF_ICON and ns.PROF_ICON[x.n] or "INV_Misc_QuestionMark") .. ":14:14:0:0:64:64:5:59:5:59|t  " .. safe(x.n),
        "small", nil, nil, x.r and color("ffffff", x.r) or "")
    end
  end
end

local function renderTalents(p, classFile)
  local data = ns.TALENT_DATA and ns.TALENT_DATA[classFile or ""]
  if not data then
    char.msg:SetText("No talent trees for this class.")
    char.msg:Show(); char.talents:Hide()
    return
  end
  local by = profileRanks(p)
  local stats = {}
  for i = 1, 3 do
    local pts = renderTree(char.trees[i], i, data[i], by)
    stats[i] = { pts, data[i].n }
  end
  ns.setStats(stats)
end

local function renderCharacter()
  local name = ns.selected or ns.selfName
  local rec = name and ns.players()[name]
  local p = rec and ns.fullProfile(rec)
  for v, b in pairs(char.tabs) do b:SetSelected(v == char.view) end
  char.msg:Hide()
  local function who(text, line)
    char.who:SetText(text or "")
  end
  if not p then
    char.gear:Hide(); char.talents:Hide()
    if rec then
      local old = rec.addon and ns.newer(ns.VERSION, rec.addon)
      who(classed(name, rec.class))
      char.msg:SetText(old and ("Their addon (" .. safe(rec.addon) .. ") is older than yours and can't share with it. Ask them to update: " .. ns.SITE .. "/addon")
        or "Their profile hasn't arrived yet. It comes through while you're both online.")
    else
      who("")
      char.msg:SetText("Pick someone on the Guild tab.")
    end
    char.msg:Show()
    char.shown = name
    return
  end
  char.shown = name
  local c = p.char or {}
  local spec = p.spec and p.spec.n ~= c.class and p.spec.n or nil
  local level = ns.levelOf(name, c.level)
  who(classed(name, c.classFile) .. color(T.HEX.muted, "   Level " .. (level or "?") .. " " .. (c.race and (safe(c.race) .. " ") or "")
    .. (spec and (safe(spec) .. " ") or "") .. safe(c.class or "")))
  char.gear:SetShown(char.view == "Gear")
  char.talents:SetShown(char.view == "Talents")
  if char.view == "Talents" then renderTalents(p, c.classFile) else renderGear(p, rec) end
end

-- ---------- Hit List tab ----------
-- The guild's open-world PvP (and duels, kept apart): everyone's totals, the leaderboard, the enemies who kill us
-- most, and anyone's own hit list (click a name). Battlegrounds don't count (PvP.lua). Guildmates' lists come from
-- their last profile (top five per list), yours straight from what's recorded.

local hl = { mode = "w" }

local VIEWS = { { "w", "Open world" }, { "du", "Duels" }, { "wanted", "Most wanted" }, { "shit", "Shit List" } }

local function buildHitList(page)
  hl.modes = {}
  local x = 2
  for _, v in ipairs(VIEWS) do
    local b = T.subTab(page, v[2], function() hl.mode = v[1]; ns.refreshUI(true) end)
    b:SetPoint("TOPLEFT", x, 0)
    hl.modes[v[1]] = b
    x = x + b:GetWidth() + 3
  end
  -- The site's hit list is one click from the cog's perpetua.gg address; no button here (less on screen).
  hl.site = T.button(page, "Open on the site", 150, function()
    T.copyBox("The hit list on the site", "https://" .. ns.SITE .. "/hit-list" .. (hl.slug and ("/" .. hl.slug) or ""))
  end, "tab")
  hl.site:Hide()
  local area = CreateFrame("Frame", nil, page)
  area:SetPoint("TOPLEFT", 0, -32); area:SetPoint("BOTTOMRIGHT")
  hl.canvas = Canvas(area)
end

-- Everyone with a record in this mode: { name, class, h }, you included even before your profile goes out (your live
-- numbers). Guildmates come from the hit book (HitBook.lua: passed along by everyone, so it covers people you've
-- never been online with), else the profile they sent you.
local function fighters(mode)
  local out, done = {}, {}
  local function add(name, class, hits)
    done[name] = true
    if type(hits) == "table" and type(hits[mode]) == "table" then out[#out + 1] = { name = name, class = class, h = hits[mode] } end
  end
  if ns.selfName then
    local _, classFile = try(UnitClass, "player")
    add(ns.selfName, classFile, ns.hitsForProfile and ns.hitsForProfile())
  end
  for _, e in ipairs(everyone(false)) do
    if not done[e.name] then
      local h = ns.hitsOf and ns.hitsOf(e.name)
      add(e.name, e.class, h or (e.profile and e.profile.hits))
    end
  end
  for name, e in pairs(ns.hitbookEntries and ns.hitbookEntries() or {}) do
    if not done[name] then add(name, e.c, e.h) end
  end
  table.sort(out, function(a, b)
    if (a.h.nk or 0) ~= (b.h.nk or 0) then return (a.h.nk or 0) > (b.h.nk or 0) end
    if (a.h.nd or 0) ~= (b.h.nd or 0) then return (a.h.nd or 0) < (b.h.nd or 0) end
    return a.name < b.name
  end)
  return out
end

-- Enemies summed over everyone's top fives: { n, c, l, x, lists = how many hit lists they're on, first, t }.
-- Top five only, so the sums are floors: "on 3 hit lists", never "killed 3 of us".
local function tallyEnemies(list, which)
  local by, rows = {}, {}
  for _, f in ipairs(list) do
    for _, r in ipairs(type(f.h[which]) == "table" and f.h[which] or {}) do
      if r.n then
        local t = by[r.n]
        if not t then t = { n = r.n, x = 0, lists = 0 }; by[r.n] = t; rows[#rows + 1] = t end
        t.x, t.lists, t.first = t.x + (r.x or 0), t.lists + 1, t.first or f.name
        t.c, t.l, t.g, t.t = r.c or t.c, math.max(r.l or 0, t.l or 0), r.g or t.g, math.max(r.t or 0, t.t or 0)
      end
    end
  end
  table.sort(rows, function(a, b)
    if a.x ~= b.x then return a.x > b.x end
    if a.lists ~= b.lists then return a.lists > b.lists end
    return a.n < b.n
  end)
  return rows, by
end

local function firstName(n) return safe((n or ""):match("^(%S+)") or n or "") end
local function enemyText(r) return color(ns.classColor(r.c), safe(r.n or "?")) .. (r.l and r.l > 0 and color(T.HEX.muted, "  " .. r.l) or "") end

-- The Shit List view (ShitList.lua): everyone the guild has marked, with why.
local function renderShitList(C)
  local muted, red = T.HEX.muted, "ff4040"
  local list = ns.shitlistEntries()
  local officer = ns.canEditShitlist()
  ns.setStats({ { #list, "on the list" } })
  hl.slug = nil
  C:Col(1)
  C:Heading("The Shit List")
  C:Line(color(muted, "Players we don't group with: terrible attitudes, ninja looters, scammers, griefers, and anyone who's just bad to play with. Don't invite them, don't join their groups, don't trade with them."), "muted")
  C:Line(color(muted, "Anyone in the guild can add a name. They show in red in tooltips and the group finder."), "muted")
  if #list == 0 then C:Line(color(muted, "Nobody yet."), "small") end
  local anyMine = false
  for _, e in ipairs(list) do
    local l = C:Line(color(red, safe(e.n)), "small", nil, nil,
      color(muted, (e.by and (firstName(e.by) .. "  ·  ") or "") .. (e.at and ns.ago(e.at) or "")))
    if ns.canRemoveShitlist(e) then l.onClick = function() ns.promptShitlistRemove(e) end; anyMine = true end
    C:Line(e.r and color("ffb0a8", safe(e.r)) or color(muted, "No reason given."), "muted", nil, 22)
  end
  if anyMine then
    C:Line(color(muted, officer and "Click a name to take them off." or "Click a name you added to take them off."), "muted")
  end
  C:Col(2)
  C:Heading("Add someone")
  C:Action("Add to the Shit List", function() ns.promptShitlistAdd() end)
  C:Gap(4)
  C:Line(color(muted, "Or right-click their portrait or name in chat: \"Add to the Shit List\". Your target fills in the name."), "muted")
  C:Line(color(muted, "/ppta shitlist add First Surname - why"), "muted")
  C:Gap(6)
  C:Line(color(muted, officer and "You can take anyone off. A name you take off stays off: only an officer can put it back."
    or "You can take off names you added. Officers can take off anyone, and a name they take off stays off."), "muted")
  C:Line(color(muted, "The list goes to everyone in the guild with the addon, and to the site."), "muted")
end

local function renderHitList()
  local C, muted, gold = hl.canvas, T.HEX.muted, T.HEX.gold
  C:Reset()
  for key, b in pairs(hl.modes) do b:SetSelected(key == hl.mode) end
  if hl.mode == "shit" then renderShitList(C) return end
  local mode = hl.mode == "du" and "du" or "w"
  local m
  for _, x in ipairs(ns.HIT_MODES) do if x.key == mode then m = x end end
  local duel = mode == "du"
  local list = fighters(mode)
  local nk, nd = 0, 0
  for _, f in ipairs(list) do nk, nd = nk + (f.h.nk or 0), nd + (f.h.nd or 0) end
  -- Raw counts in the header; no K/D (killing blows over deaths isn't one).
  ns.setStats({ { nk, duel and "won" or "kills", "ok" }, { nd, duel and "lost" or "deaths" } })

  if hl.mode == "wanted" then
    hl.slug = nil
    local wanted = tallyEnemies(list, "d")
    local _, killed = tallyEnemies(list, "k")
    C:Col(1)
    C:Heading("Most wanted")
    C:Line(color(muted, "The enemies who keep killing us. Kill on sight."), "muted")
    if #wanted == 0 then C:Line(color(muted, "Nobody yet. Keep it that way."), "small") end
    for i = 1, math.min(#wanted, 12) do
      local r = wanted[i]
      local answer = killed[r.n]
      C:Line(color(muted, i .. ".  ") .. enemyText(r), "small", nil, nil,
        color(gold, r.x) .. color(muted, "  ·  " .. r.lists .. (r.lists == 1 and " list" or " lists")))
      C:Line(answer and color(T.HEX.ok, "Answered: " .. answer.x .. (answer.lists > 1 and (" by " .. answer.lists .. " of us") or (" by " .. firstName(answer.first))))
        or color(T.HEX.danger, "Unanswered"), "muted", nil, 22)
    end
    C:Col(2)
    C:Heading("Favourite targets")
    C:Line(color(muted, "The enemies we've put down the most."), "muted")
    local targets = tallyEnemies(list, "k")
    if #targets == 0 then C:Line(color(muted, "Nobody yet."), "small") end
    for i = 1, math.min(#targets, 12) do
      local r = targets[i]
      C:Line(color(muted, i .. ".  ") .. enemyText(r), "small", nil, nil,
        color(gold, r.x) .. color(muted, "  ·  " .. (r.lists == 1 and firstName(r.first) or (r.lists .. " of us"))))
    end
    return
  end

  -- Whose hit list: the one clicked, else yours, else the leader's.
  local pick
  for _, f in ipairs(list) do if f.name == hl.who then pick = f end end
  if not pick then for _, f in ipairs(list) do if f.name == ns.selfName then pick = f end end end
  pick = pick or list[1]
  hl.slug = pick and pick.name:gsub(" ", "-") or nil

  -- Left: the ledger, everyone with a record (the leaderboard and the way to anyone's list).
  C:Col(1)
  C:Line(color(T.HEX.gold, duel and "Duel ladder" or "The ledger"), "heading", nil, nil, color(T.HEX.gold, duel and "Won    Lost" or "Kills    Deaths"))
  C:Gap(2)
  if #list == 0 then
    C:Line(color(muted, duel and "No duels recorded in the guild yet." or "The ledger is empty. Go kill someone."), "small")
  end
  for i, f in ipairs(list) do
    -- The one shown on the right has its number in gold; kills and deaths in two right-hand columns.
    local mark = color(pick and f.name == pick.name and gold or muted, i .. ".  ")
    local l = C:Line(mark .. classed(f.name, f.class), "small", nil, nil,
      color("ffffff", f.h.nk or 0) .. "    " .. color(muted, string.format("%6s", tostring(f.h.nd or 0))))
    l.onClick = function() hl.who = f.name; ns.refreshUI(true) end
  end
  if #list > 0 then C:Gap(4); C:Line(color(muted, "Click anyone for their list."), "muted") end

  -- Right: the dossier.
  C:Col(2)
  if not pick then
    C:Heading("Your hit list")
    C:Line(color(muted, "You're not on the board. Go fix that."), "small")
    return
  end
  local h = pick.h
  local k, d = h.nk or 0, h.nd or 0
  C:Line(classed(pick.name, pick.class), "name")
  C:Line(color("ffffff", k) .. color(muted, " " .. m.nk .. "  ·  ") .. color("ffffff", d) .. color(muted, " " .. m.nd), "small")
  C:Gap(6)
  -- Nemesis (top of killed by), and a feud: the same player on both lists, as a scoreline.
  local killedBy = type(h.d) == "table" and h.d or {}
  local killedList = type(h.k) == "table" and h.k or {}
  if killedBy[1] then C:Line(color(T.HEX.warm, duel and "Bogey" or "Nemesis") .. "   " .. enemyText(killedBy[1]), "small", nil, nil, color(gold, "x" .. (killedBy[1].x or 0))) end
  local mine = {}
  for _, r in ipairs(killedList) do if r.n then mine[r.n] = r.x or 0 end end
  for _, part in ipairs({ { killedList, m.k }, { killedBy, m.d } }) do
    C:Heading(part[2])
    if #part[1] == 0 then C:Line(color(muted, part[1] == killedList and "No blood yet." or "Nobody has managed it yet."), "muted", nil, 8) end
    for i, x in ipairs(part[1]) do
      C:Line(color(muted, i .. ".  ") .. enemyText(x) .. (x.g and color(muted, "  <" .. safe(x.g) .. ">") or ""), "small", nil, nil, color("ffffff", "x" .. (x.x or 0)))
    end
  end
  if pick.name ~= ns.selfName then
    C:Gap(6)
    C:Action("Their character page", function() ns.selected = pick.name; ns.showTab("Character") end)
  end
end

function ns.showShitList()
  hl.mode = "shit"
  ns.showTab("Hit List")
end

-- Open the Hit List on someone's list (the Character page's link, /ppta hits).
function ns.showHitList(name)
  hl.who = name
  ns.showTab("Hit List")
end

-- ---------- Attunements tab ----------

local att = {}

local function buildAttunements(page)
  -- Budgeted to the header's 746px (the scrollbar keeps the last 26): 12 + 168 + 36 + 10 x (44 + 8) = 736, so
  -- the last column (Runes) clears the scrollbar. 46-wide columns ran 22px under it.
  local cols = { { "Name", 160 }, { "Lvl", 28, "RIGHT", font = "num" } }
  for _, a in ipairs(ns.ATTUNEMENTS) do cols[#cols + 1] = { a.short, 44, "CENTER" } end
  att.list = List(page, cols)
  att.cols = cols
  -- The short names are only room-savers: the full name and how many are attuned are on hover.
  for i, a in ipairs(ns.ATTUNEMENTS) do
    local h = cols[i + 2].header
    h:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(a.name, T.C.gold[1], T.C.gold[2], T.C.gold[3])
      GameTooltip:AddLine((att.counts and att.counts[i] or 0) .. " of " .. (att.total or 0) .. " attuned", 1, 1, 1)
      GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
end

local function renderAttunements()
  local rows, counts = {}, {}
  for _, e in ipairs(everyone(false)) do
    if e.profile then
      local cells = { T.classIcon(e.class) .. classed(e.name, e.class), e.level or "" }
      for i, a in ipairs(ns.ATTUNEMENTS) do
        local done = ns.attuned(e.profile, a)
        if done then counts[i] = (counts[i] or 0) + 1 end
        cells[#cells + 1] = done and READY or "" -- a tick or nothing: a wall of dashes hid the ticks
      end
      rows[#rows + 1] = { cells = cells, name = e.name, level = e.level or 0,
        onClick = function() ns.selected = e.name; ns.showTab("Character") end }
    end
  end
  table.sort(rows, function(a, b) return a.level > b.level or (a.level == b.level and a.name < b.name) end)
  att.counts, att.total = counts, #rows
  -- Headings as written ("Scholo", "Runes"), like the Guild page's "Lvl" and "Name": capitals crowded the narrow columns.
  for i, a in ipairs(ns.ATTUNEMENTS) do att.cols[i + 2].header.label:SetText(a.short) end
  att.list:SetRows(rows)
end

-- ---------- Professions tab ----------
-- One profession at a time: the professions down the left with who has each (skill, online) under them; on the
-- right that profession's recipe book, grouped by slot like the game's window, and the picked recipe's reagents and
-- crafters. Clicking a crafter opens their profession as if they'd linked it in chat (the game's window, when their
-- addon has shared the link) and narrows the book to their recipes; clicking them again shows everyone's.

local crafters = { filter = "" }

local ONLINE_DOT = "|TInterface\\FriendsFrame\\StatusIcon-Online:12:12:0:0|t "
local function profIcon(prof) return "|TInterface\\Icons\\" .. (PROF_ICON[prof] or "INV_Misc_QuestionMark") .. ":16:16:0:0:64:64:5:59:5:59|t  " end

local function whisper(name)
  -- Straight to a whisper: typing "/w First Surname" would stop at the space.
  local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
  if tell and name then pcall(tell, name) end
end

-- Recipes grouped the way the game's profession window groups them, by what they make: armour by slot (Head,
-- Chest, Feet...), weapons by hand, the rest by kind (Potion, Elixir, Bag...). Enchants by the slot in their name.
local SLOT_OF_INVTYPE = {
  INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CLOAK = "Back",
  INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest", INVTYPE_BODY = "Shirt", INVTYPE_TABARD = "Tabard",
  INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs",
  INVTYPE_FEET = "Feet", INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket",
  INVTYPE_WEAPON = "One-Hand", INVTYPE_WEAPONMAINHAND = "Main Hand", INVTYPE_WEAPONOFFHAND = "Off Hand",
  INVTYPE_2HWEAPON = "Two-Hand", INVTYPE_SHIELD = "Shield", INVTYPE_HOLDABLE = "Off Hand",
  INVTYPE_RANGED = "Ranged", INVTYPE_RANGEDRIGHT = "Ranged", INVTYPE_THROWN = "Ranged", INVTYPE_AMMO = "Ammo",
  INVTYPE_BAG = "Bags", INVTYPE_QUIVER = "Bags", INVTYPE_RELIC = "Relic",
}
local SLOT_ORDER = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs",
  "Feet", "Finger", "Trinket", "Weapon", "One-Hand", "Main Hand", "Two-Hand", "Off Hand", "Shield", "Ranged", "Ammo",
  "Relic", "Bags" }
local SLOT_RANK = {}
for i, n in ipairs(SLOT_ORDER) do SLOT_RANK[n] = i end
-- "Enchant Boots - Minor Speed" -> Feet. Also the name's last word for items the client hasn't described yet.
local SLOT_WORD = {
  boots = "Feet", bracer = "Wrist", bracers = "Wrist", gloves = "Hands", chest = "Chest", cloak = "Back", shield = "Shield",
  weapon = "Weapon", ["2h weapon"] = "Two-Hand", helm = "Head", hood = "Head", cap = "Head", headband = "Head",
  circlet = "Head", shoulders = "Shoulder", mantle = "Shoulder", pauldrons = "Shoulder", spaulders = "Shoulder",
  cape = "Back", vest = "Chest", robe = "Chest", tunic = "Chest", breastplate = "Chest", shirt = "Shirt",
  wristguards = "Wrist", cuffs = "Wrist", gauntlets = "Hands", handwraps = "Hands", belt = "Waist", girdle = "Waist",
  sash = "Waist", leggings = "Legs", pants = "Legs", trousers = "Legs", greaves = "Feet", slippers = "Feet",
  shoes = "Feet", sandals = "Feet", ring = "Finger", band = "Finger", bag = "Bags", pack = "Bags", pouch = "Bags",
}
local function recipeGroup(name, item)
  local enchant = name:match("^Enchant (.-) %- ")
  if enchant then return SLOT_WORD[enchant:lower()] or enchant end
  if item then
    local _, itemType, subType, equipLoc, _, classID = ns.try(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, item)
    if equipLoc and SLOT_OF_INVTYPE[equipLoc] then return SLOT_OF_INVTYPE[equipLoc] end
    if equipLoc == nil or equipLoc == "" then
      local word = SLOT_WORD[(name:match("(%S+)$") or ""):lower()]
      if word and (classID == nil or classID == 4 or classID == 1) then return word end -- armour, bags
    end
    -- Consumables by kind (Potion, Elixir, Flask, Food & Drink, Bandage), everything else by its item class.
    if classID == 0 and subType and subType ~= "" and subType ~= "Consumable" and subType ~= "Other" then return subType end
    if itemType and itemType ~= "" then return itemType end
  end
  return "Other"
end
ns.recipeGroupForTest = recipeGroup

local function groupOrder(a, b)
  local ra, rb = SLOT_RANK[a] or (a == "Other" and 999 or 500), SLOT_RANK[b] or (b == "Other" and 999 or 500)
  if ra ~= rb then return ra < rb end
  return a < b
end

-- A profession chat link, only if it is one (it came from a guildmate's addon).
local function tradeLink(lk)
  return type(lk) == "string" and lk:match("|H(trade:[%w%-:]+)|h") and lk or nil
end

-- Opens a crafter's profession the way clicking their link in chat does: the game's profession window with their
-- recipes. True if there was a link to open.
local function openTradeLink(lk)
  lk = tradeLink(lk)
  if not lk then return false end
  local inner = lk:match("|H(trade:[%w%-:]+)|h")
  local ok = pcall(SetItemRef, inner, lk, "LeftButton")
  return ok
end
ns.openTradeLinkForTest = openTradeLink

local function buildProfessions(page)
  local left = CreateFrame("Frame", nil, page)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(220)
  crafters.profArea = CreateFrame("Frame", nil, left)
  crafters.profArea:SetPoint("TOPLEFT"); crafters.profArea:SetPoint("RIGHT"); crafters.profArea:SetHeight(24 + 7 * 26)
  crafters.profList = List(crafters.profArea, { { "Profession", 174 } }) -- no recipe count: the name is enough
  local who = CreateFrame("Frame", nil, left)
  who:SetPoint("TOPLEFT", crafters.profArea, "BOTTOMLEFT", 0, -14); who:SetPoint("BOTTOMRIGHT")
  crafters.whoList = List(who, { { "Crafters", 138 }, { "Skill", 36, "RIGHT" } })

  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0); right:SetPoint("BOTTOMRIGHT")
  -- The book's top line: whose recipes these are, and the game's window for them when they've shared the link.
  crafters.bookTitle = T.text(right, "heading")
  crafters.bookTitle:SetPoint("TOPLEFT", 2, -4); crafters.bookTitle:SetPoint("RIGHT", -128, 0)
  crafters.bookTitle:SetWordWrap(false); crafters.bookTitle:SetJustifyH("LEFT")
  crafters.openGame = T.button(right, "Open in game", 120, function()
    local who = crafters.who and crafters.lastIndex and crafters.lastIndex.people[crafters.who]
    if who then openTradeLink(who.lk) end
  end, "tab")
  crafters.openGame:SetPoint("TOPRIGHT", 0, 0)
  crafters.openGame:HookScript("OnEnter", function(self)
    if self.why then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Opens their " .. (crafters.prof or "profession") .. " in the game's profession window, as if they'd linked it in chat.", 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  crafters.openGame:HookScript("OnLeave", function() GameTooltip:Hide() end)
  local search = T.searchBox(right, 200, "Search recipes…", function(t)
    crafters.filter = t:lower(); crafters.jump = true; ns.refreshUI(true)
  end)
  search:SetPoint("TOPLEFT", 2, -30)
  crafters.hint = T.text(right, "muted")
  crafters.hint:SetPoint("LEFT", search, "RIGHT", 12, 0); crafters.hint:SetPoint("RIGHT", right, "RIGHT", -4, 0)
  crafters.hint:SetWordWrap(false); crafters.hint:SetJustifyH("LEFT")
  -- The recipe list (grouped by slot) and, beside it, the picked recipe: what it makes, its reagents, who makes it.
  local area = CreateFrame("Frame", nil, right)
  area:SetPoint("TOPLEFT", 0, -62); area:SetPoint("BOTTOM"); area:SetWidth(272)
  crafters.list = List(area, { { "Recipe", 226 } })
  local detail = CreateFrame("Frame", nil, right)
  detail:SetPoint("TOPLEFT", area, "TOPRIGHT", 10, 0); detail:SetPoint("BOTTOMRIGHT")
  T.inset(detail)
  crafters.detail = Canvas(detail, { single = true })
  crafters.collapsed = {}
end

-- One player's recipes as a flat list { n, prof, it, id }, unpacked once per recipes version (rec.rv): when
-- someone's recipes change, only theirs are unpacked again. Also their skill per profession from the same data.
local function playerRecipes(name, rec)
  crafters.byPlayer = crafters.byPlayer or {}
  local key = rec.rv or rec.recipes or rec.rz
  local cached = crafters.byPlayer[name]
  if cached and cached.key == key then return cached.list, cached.skill end
  local list, skill = {}, {}
  local recipes = ns.recipesOf(rec)
  for prof, saved in pairs(type(recipes) == "table" and recipes or {}) do
    if type(saved) == "table" then
      skill[prof] = { r = tonumber(saved.r), m = tonumber(saved.m), lk = saved.lk }
      for _, r in ipairs(type(saved.list) == "table" and saved.list or {}) do
        if r.n then list[#list + 1] = { n = r.n, prof = prof, it = r.it, id = r.id } end
      end
    end
  end
  crafters.byPlayer[name] = { key = key, list = list, skill = skill }
  return list, skill
end

-- prof -> { recipes = { name -> { item, spell, people } }, count, people = { name -> { r, m, n } } }, built when
-- the page is shown and rebuilt only when someone's recipes change; let go when the window closes (OnHide).
-- Crafters who never opened their profession window still appear, from their profile, with no recipes.
local function professionsIndex()
  local stamp = (ns.recipesChanged or 0) .. ":" .. (ns.profilesChanged or 0)
  if crafters.index and crafters.indexAt == stamp then return crafters.index, crafters.total end
  local index, total = {}, 0
  local function prof(n)
    local e = index[n]
    if not e then e = { recipes = {}, count = 0, people = {} }; index[n] = e end
    return e
  end
  for name, rec in pairs(ns.players()) do
    if type(rec) == "table" then
      local list, skill = playerRecipes(name, rec)
      for _, r in ipairs(list) do
        local e = prof(r.prof)
        local x = e.recipes[r.n]
        if not x then x = { item = r.it, spell = r.id, people = {} }; e.recipes[r.n] = x; e.count = e.count + 1; total = total + 1 end
        x.people[#x.people + 1] = name
        local who = e.people[name] or { n = 0 }
        who.n = who.n + 1
        e.people[name] = who
      end
      for p, sk in pairs(skill) do
        local who = prof(p).people[name] or { n = 0 }
        who.r, who.m, who.lk = sk.r, sk.m, sk.lk
        prof(p).people[name] = who
      end
      for _, x in ipairs(rec.profile and rec.profile.profs or {}) do
        if x.n and not ns.NO_RECIPES[x.n] then
          local who = prof(x.n).people[name] or { n = 0 }
          who.r, who.m = who.r or x.r, who.m or x.m
          prof(x.n).people[name] = who
        end
      end
    end
  end
  for _, e in pairs(index) do
    for _, x in pairs(e.recipes) do table.sort(x.people) end
  end
  crafters.index, crafters.total, crafters.indexAt = index, total, stamp
  return index, total
end

-- Guildmates online right now, from the guild roster.
local function onlineNow()
  local set = {}
  for i = 1, (GetNumGuildMembers and try(GetNumGuildMembers) or 0) do
    local full, _, _, _, _, _, _, _, online = try(GetGuildRosterInfo, i)
    local key = online and ns.playerKey(full)
    if key then set[key] = true end
  end
  return set
end

local function matches(recipe) return crafters.filter == "" or recipe:lower():find(crafters.filter, 1, true) ~= nil end

-- A recipe's reagents as { itemID, name, need, have }, from the client's recipe data (works for recipes you don't
-- know). nil when the client has no schematic for it. A name not cached yet is nil until GET_ITEM_INFO_RECEIVED.
function ns.recipeReagents(spellID)
  local schematic = spellID and C_TradeSkillUI and ns.try(C_TradeSkillUI.GetRecipeSchematic, spellID, false)
  local slots = schematic and schematic.reagentSlotSchematics
  if type(slots) ~= "table" or #slots == 0 then return nil end
  local list = {}
  for _, slot in ipairs(slots) do
    local reagent = slot.reagents and slot.reagents[1]
    local basic = not (Enum and Enum.CraftingReagentType) or slot.reagentType == Enum.CraftingReagentType.Basic
    if slot.required ~= false and basic and reagent and reagent.itemID then
      local id = reagent.itemID
      local name = ns.try(C_Item and C_Item.GetItemNameByID, id) or ns.try(GetItemInfo, id)
      if not name then ns.try(C_Item and C_Item.RequestLoadItemDataByID, id) end
      local have = ns.try(C_Item and C_Item.GetItemCount, id, true) or ns.try(GetItemCount, id, true) or 0
      list[#list + 1] = { itemID = id, name = name, need = slot.quantityRequired or 1, have = have }
    end
  end
  return #list > 0 and list or nil
end

-- The "Reagents: ..." line from the recipe's spell tooltip, for a client without schematics.
local function reagentsFromSpellTooltip(spellID)
  local data = C_TooltipInfo and ns.try(C_TooltipInfo.GetHyperlink, "spell:" .. spellID)
  for _, line in ipairs(data and data.lines or {}) do
    local t = line.leftText
    if type(t) == "string" and t:find("^" .. ((SPELL_REAGENTS or "Reagents: "):match("^([^%%|]+)") or "Reagents")) then return t end
  end
end

-- Appends the reagents under an item's tooltip, like the Enchanting spell tooltips show them: icon, name and
-- have/need (green once you have enough). Returns true if any name was still loading.
function ns.addReagentLines(tip, spellID)
  local list = ns.recipeReagents(spellID)
  if not list then
    local line = spellID and reagentsFromSpellTooltip(spellID)
    if line then tip:AddLine(" "); tip:AddLine(line, 1, 1, 1, true) end
    return false
  end
  local loading = false
  tip:AddLine(" ")
  tip:AddLine("Reagents", T.C.gold[1], T.C.gold[2], T.C.gold[3])
  for _, r in ipairs(list) do
    if not r.name then loading = true end
    local met = r.have >= r.need
    tip:AddDoubleLine(T.itemIcon(r.itemID, 14) .. (r.name or "…"), r.have .. "/" .. r.need,
      1, 1, 1, met and 0.56 or 0.64, met and 0.82 or 0.67, met and 0.54 or 0.79)
  end
  return loading
end

-- Redraws the hovered recipe's tooltip once a reagent name the client didn't have yet arrives.
local reagentWait = CreateFrame("Frame")
reagentWait:SetScript("OnEvent", function(self)
  local w = self.waiting
  if w and GameTooltip:IsOwned(w.row) then w.redraw(w.row) else self:UnregisterEvent("GET_ITEM_INFO_RECEIVED"); self.waiting = nil end
end)

-- A recipe's name in its item's quality colour (green, blue, purple), like the game's recipe list. An item the
-- client hasn't loaded yet is white until it arrives (GET_ITEM_INFO_RECEIVED redraws the page).
local qualityWait = CreateFrame("Frame")
qualityWait:SetScript("OnEvent", function(self)
  self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
  if ns.currentTabForTest and ns.currentTabForTest() == "Professions" then ns.scheduleRefresh(0.3) end
end)
local function qualityName(item, name)
  if not item then return safe(name) end
  local q = ns.try(C_Item and C_Item.GetItemQualityByID, item)
  if not q then
    q = select(3, ns.try(C_Item and C_Item.GetItemInfo or GetItemInfo, item))
    if not q then
      ns.try(C_Item and C_Item.RequestLoadItemDataByID, item)
      qualityWait:RegisterEvent("GET_ITEM_INFO_RECEIVED")
      return safe(name)
    end
  end
  return color(ns.QUALITY[q] or "ffffff", safe(name))
end

local function renderRecipeDetail(e, online)
  local C = crafters.detail
  C:Reset()
  local x = crafters.pick and e.recipes[crafters.pick]
  if not x then
    C:Para(color(T.HEX.muted, "Pick a recipe to see its reagents and who can make it."), "small")
    return
  end
  local recipe = crafters.pick
  local link = x.item and ("item:" .. x.item) or x.spell and ("spell:" .. x.spell)
  local name = x.item and select(2, ns.try(C_Item and C_Item.GetItemInfo or GetItemInfo, x.item))
  C:Line((x.item and (T.itemIcon(x.item, 18) .. " ") or "") .. (name and name:gsub("[%[%]]", "") or safe(recipe)), "heading", link)
  C:Gap(4)
  local reagents = x.spell and ns.recipeReagents(x.spell)
  if reagents then
    C:Line("Reagents", "label")
    for _, r in ipairs(reagents) do
      local met = r.have >= r.need
      C:Line(T.itemIcon(r.itemID, 14) .. " " .. (r.name and safe(r.name) or "…"), "small", "item:" .. r.itemID, 4,
        color(met and T.HEX.ok or T.HEX.muted, r.have .. "/" .. r.need))
    end
  elseif x.spell then
    local line = reagentsFromSpellTooltip(x.spell)
    if line then C:Para(line, "small") end
  end
  -- Who makes it: online first, then by name. A click whispers them.
  local people = {}
  for _, n in ipairs(x.people) do people[#people + 1] = n end
  table.sort(people, function(a, b) if (online[a] and 1 or 0) ~= (online[b] and 1 or 0) then return online[a] ~= nil end return a < b end)
  C:Gap(8)
  C:Line((#people == 1 and "Made by" or (#people .. " can make it")), "label")
  for i = 1, math.min(#people, 14) do
    local n = people[i]
    local rec = ns.players()[n]
    local l = C:Line((online[n] and ONLINE_DOT or "") .. classed(n, rec and rec.class), "small", nil, 4)
    l.onClick = function() whisper(n) end
  end
  if #people > 14 then C:Line(color(T.HEX.muted, "and " .. (#people - 14) .. " more"), "small", nil, 4) end
  C:Gap(8)
  local target = crafters.who or (function() for _, n in ipairs(people) do if online[n] then return n end end end)() or people[1]
  if target then C:Action("Whisper " .. safe(target), function() whisper(target) end) end
end

local function renderProfessions()
  local index, total = professionsIndex()
  local online = onlineNow()
  local names, hits = {}, {}
  for p, e in pairs(index) do
    names[#names + 1] = p
    local n = 0
    if crafters.filter ~= "" then for r in pairs(e.recipes) do if matches(r) then n = n + 1 end end end
    hits[p] = n
  end
  -- Professions with recipes first (biggest first), then the ones nobody has shared recipes for.
  table.sort(names, function(a, b)
    local ca, cb = index[a].count, index[b].count
    if (ca > 0) ~= (cb > 0) then return ca > 0 end
    return a < b
  end)

  -- Which profession: the one picked, else your own first one with recipes, else the first.
  if not index[crafters.prof or ""] then
    crafters.prof, crafters.who = nil, nil
    local me = ns.me and ns.me()
    for _, x in ipairs(me and me.profile and me.profile.profs or {}) do
      if index[x.n] and index[x.n].count > 0 then crafters.prof = x.n break end
    end
    crafters.prof = crafters.prof or names[1]
  end
  -- A new search that finds nothing here moves to the profession with the most matches.
  if crafters.jump and crafters.filter ~= "" and (hits[crafters.prof] or 0) == 0 then
    local best
    for _, p in ipairs(names) do if hits[p] > 0 and (not best or hits[p] > hits[best]) then best = p end end
    if best then crafters.prof, crafters.who = best, nil end
  end
  crafters.jump = nil

  local profRows = {}
  for _, p in ipairs(names) do
    local e = index[p]
    local n = crafters.filter ~= "" and hits[p] or e.count
    profRows[#profRows + 1] = {
      selected = p == crafters.prof,
      -- Dimmed when it has nothing to show: no shared recipes, or none matching the search.
      cells = { profIcon(p) .. (p == crafters.prof and color(T.HEX.pale, safe(p)) or n > 0 and safe(p) or color(T.HEX.dim, safe(p))) },
      onClick = function() crafters.prof, crafters.who, crafters.pick = p, nil, nil; ns.refreshUI(true) end, -- now, not the sync throttle
    }
  end
  crafters.profArea:SetHeight(24 + math.max(3, math.min(#profRows, 11)) * ROW_H)
  crafters.profList:SetRows(profRows)

  local e = crafters.prof and index[crafters.prof]
  crafters.lastIndex = e
  if not e then
    crafters.whoList:SetRows({}); crafters.list:SetRows({})
    crafters.bookTitle:SetText("")
    crafters.openGame:Hide()
    crafters.detail:Reset()
    crafters.hint:SetText("No professions yet: they arrive as guildmates' profiles do.")
    ns.setStats(nil)
    return
  end

  -- Crafters: highest skill first, then name. A click opens their book (and the game's window, if they've shared
  -- their profession link); a second click goes back to everyone's recipes.
  local people, onlineCount = {}, 0
  for name, who in pairs(e.people) do people[#people + 1] = { name = name, who = who } end
  table.sort(people, function(a, b)
    local ra, rb = a.who.r or 0, b.who.r or 0
    if ra ~= rb then return ra > rb end
    return a.name < b.name
  end)
  if crafters.who and not e.people[crafters.who] then crafters.who = nil end
  local whoRows = {}
  for _, x in ipairs(people) do
    local name, who = x.name, x.who
    local rec = ns.players()[name]
    if online[name] then onlineCount = onlineCount + 1 end
    local label = classed(name, rec and rec.class)
    if who.n == 0 then label = color(T.HEX.dim, safe(name)) end
    whoRows[#whoRows + 1] = {
      selected = name == crafters.who,
      cells = { (online[name] and ONLINE_DOT or "") .. label,
        who.r and color(who.m and who.r >= who.m and T.HEX.ok or T.HEX.text, who.r) or color(T.HEX.dim, "?") },
      onClick = function(_, button)
        if button == "RightButton" then whisper(name) return end
        if crafters.who == name then
          crafters.who = nil
        else
          crafters.who, crafters.pick = name, nil
          openTradeLink(who.lk)
        end
        ns.refreshUI(true)
      end,
      onEnter = function(row)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:AddLine(name, T.C.gold[1], T.C.gold[2], T.C.gold[3])
        GameTooltip:AddLine(crafters.prof .. (who.r and ("  " .. who.r .. (who.m and ("/" .. who.m) or "")) or ""), 1, 1, 1)
        GameTooltip:AddLine(who.n > 0 and (who.n .. " recipes shared") or "No recipes shared yet: they open their profession window once.", 0.64, 0.67, 0.79, true)
        GameTooltip:AddLine(online[name] and "Online" or "Offline", online[name] and 0.56 or 0.5, online[name] and 0.82 or 0.53, online[name] and 0.54 or 0.6)
        GameTooltip:AddLine(name == crafters.who and "Click to show everyone's recipes." or
          (tradeLink(who.lk) and "Click to open their " .. crafters.prof .. ", as if they'd linked it." or "Click to see their recipes."), T.C.gold[1], T.C.gold[2], T.C.gold[3], true)
        GameTooltip:AddLine("Right-click to whisper.", T.C.gold[1], T.C.gold[2], T.C.gold[3])
        GameTooltip:Show()
      end,
    }
  end
  crafters.whoList:SetRows(whoRows)

  -- The book's title and the game-window button.
  local picked = crafters.who and e.people[crafters.who]
  if picked then
    local rec = ns.players()[crafters.who]
    crafters.bookTitle:SetText(classed(crafters.who, rec and rec.class) .. color(T.HEX.gold, "'s " .. safe(crafters.prof))
      .. (picked.r and color(T.HEX.muted, "  " .. picked.r .. (picked.m and ("/" .. picked.m) or "")) or ""))
    crafters.openGame:Show()
    crafters.openGame:SetUsable(tradeLink(picked.lk) ~= nil, "Their profession link arrives once they open their " .. safe(crafters.prof)
      .. " window with this addon version or newer.")
  else
    crafters.bookTitle:SetText(profIcon(crafters.prof) .. safe(crafters.prof) .. color(T.HEX.muted, "  ·  everyone in the guild"))
    crafters.openGame:Hide()
  end

  -- Recipes in this profession (only the picked crafter's, if one is picked), grouped by slot.
  local groups, shown = {}, 0
  for recipe, x in pairs(e.recipes) do
    local mine = not crafters.who
    if crafters.who then for _, n in ipairs(x.people) do if n == crafters.who then mine = true break end end end
    if mine and matches(recipe) then
      shown = shown + 1
      local g = recipeGroup(recipe, x.item)
      groups[g] = groups[g] or {}
      table.insert(groups[g], recipe)
    end
  end
  local order = {}
  for g in pairs(groups) do order[#order + 1] = g end
  table.sort(order, groupOrder)
  -- The picked recipe stays picked while it's in view; otherwise the first one.
  local pickInView = false
  for _, g in ipairs(order) do for _, r in ipairs(groups[g]) do if r == crafters.pick then pickInView = true end end end
  if not pickInView then crafters.pick = nil end
  local rows = {}
  for _, g in ipairs(order) do
    local list = groups[g]
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    local key = crafters.prof .. ":" .. g
    local closed = crafters.collapsed[key] and crafters.filter == ""
    rows[#rows + 1] = {
      cells = { color(T.HEX.gold, (closed and "+ " or "- ") .. safe(g)) .. color(T.HEX.muted, "  " .. #list) },
      onClick = function() crafters.collapsed[key] = not crafters.collapsed[key] or nil; ns.refreshUI(true) end,
    }
    if not closed then
      for _, recipe in ipairs(list) do
        local x = e.recipes[recipe]
        crafters.pick = crafters.pick or recipe
        local function enter(row)
          GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
          local link = x.item and ("item:" .. x.item) or x.spell and ("spell:" .. x.spell)
          if link then pcall(GameTooltip.SetHyperlink, GameTooltip, link) else GameTooltip:AddLine(recipe, 1, 1, 1) end
          -- Spell tooltips (Enchanting) list their reagents already; item tooltips get them added.
          local loading = x.item and x.spell and ns.addReagentLines(GameTooltip, x.spell)
          reagentWait.waiting = loading and { row = row, redraw = enter } or nil
          if loading then reagentWait:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
          GameTooltip:Show()
        end
        rows[#rows + 1] = {
          selected = recipe == crafters.pick,
          cells = { "   " .. T.itemIcon(x.item) .. qualityName(x.item, recipe) },
          onEnter = enter,
          onClick = function(_, button)
            if button == "RightButton" then
              local target = crafters.who or x.people[1]
              for _, n in ipairs(x.people) do if online[n] and not crafters.who then target = n break end end
              whisper(target)
              return
            end
            crafters.pick = recipe; ns.refreshUI(true)
          end,
        }
      end
    end
  end
  crafters.list:SetRows(rows)
  renderRecipeDetail(e, online)

  local hint
  if e.count == 0 then
    hint = "Nobody has shared " .. safe(crafters.prof) .. " recipes yet."
  elseif crafters.filter ~= "" then
    hint = string.format("%d match", shown)
  else
    hint = shown .. " recipes"
  end
  crafters.hint:SetText(hint)
  ns.setStats({ { #people, "crafters" }, { onlineCount, "online", "ok" }, { total, "recipes in the guild" } })
end

-- ---------- Calendar tab ----------

local cal = { selected = nil }
local STATUS_TEXT = { coming = "Coming", tentative = "Tentative", absent = "Can't make it" }
local STATUS_STATE = { coming = "ok", tentative = "wait", absent = "out" } -- glyph + word (T.state)

local function whenText(t) return date("%a %b %d, %H:%M", t) end

local function myClass() return select(2, UnitClass("player")) end

-- The spec's role when the class can take it, otherwise the class's first role.
local function myRole()
  local me = ns.me()
  local role = ns.ROLE[me and me.profile and me.profile.spec and me.profile.spec.role or ""]
  if role and ns.canTake(myClass(), role) then return role end
  return ns.classRoles(myClass())[1]
end

-- ---------- New raid (officers) ----------
-- The form behind the Calendar tab's "New raid" button. Times are this computer's local time, like the rest of
-- the tab; the raid goes to the site with guild sync (Calendar.lua ns.createRaid).

local newRaid
local function stepper(parent, width, onStep)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(width, 26)
  local prev = T.button(holder, "<", 26, function() onStep(-1) end, "tab")
  prev:SetPoint("LEFT")
  local nextB = T.button(holder, ">", 26, function() onStep(1) end, "tab")
  nextB:SetPoint("RIGHT")
  holder.value = T.text(holder, "body", "CENTER")
  holder.value:SetPoint("LEFT", prev, "RIGHT", 6, 0); holder.value:SetPoint("RIGHT", nextB, "LEFT", -6, 0)
  return holder
end

local function showNewRaid()
  if not newRaid then
    local f = CreateFrame("Frame", "PerpetuaNewRaid", UIParent)
    f:SetSize(460, 452)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    T.window(f)
    T.escapeCloses(f)
    local title = T.text(f, "heading")
    title:SetPoint("TOPLEFT", 22, -20)
    title:SetText("NEW RAID")
    local close = T.closeButton(f, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -12, -12)

    local y = -54
    local function row(label, height)
      local l = T.text(f, "label")
      l:SetPoint("TOPLEFT", 22, y - 7)
      l:SetText(label)
      local at = y
      y = y - (height or 26) - 10
      return at
    end
    local W = 290
    local function place(widget, at) widget:SetPoint("TOPLEFT", 148, at) end

    f.raid = stepper(f, W, function(d)
      f.ri = (f.ri - 1 + d) % #ns.RAIDS + 1
      local r = ns.RAIDS[f.ri]
      f.size:SetText(tostring(r[2]))
      if not f.titleTouched then f.title:SetText(r[1]) end
      f:Update()
    end)
    place(f.raid, row("Raid"))
    f.title = T.searchBox(f, W, "Title", function() end)
    f.title:SetMaxLetters(80)
    f.title:HookScript("OnTextChanged", function(_, user) if user then f.titleTouched = true end end)
    place(f.title, row("Title"))
    f.day = stepper(f, W, function(d) f.dayOffset = math.max(0, math.min(60, f.dayOffset + d)); f:Update() end)
    place(f.day, row("Day"))
    f.time = T.searchBox(f, 90, "20:00", function() f:Update() end)
    f.time:SetMaxLetters(5)
    place(f.time, row("Starts (your time)"))
    f.hours = T.searchBox(f, 90, "3", function() end)
    f.hours:SetMaxLetters(4)
    place(f.hours, row("Hours"))
    f.size = T.searchBox(f, 90, "40", function() end)
    f.size:SetMaxLetters(3)
    f.size:SetNumeric(true)
    place(f.size, row("Players"))
    f.weeks = stepper(f, W, function(d) f.w = math.max(1, math.min(12, f.w + d)); f:Update() end)
    place(f.weeks, row("Repeat"))
    f.notes = T.searchBox(f, W, "Notes (optional)", function() end)
    f.notes:SetMaxLetters(300)
    place(f.notes, row("Notes"))
    f.hint = T.text(f, "muted")
    f.hint:SetPoint("TOPLEFT", 22, y - 2); f.hint:SetPoint("RIGHT", -22, 0)
    f.hint:SetWordWrap(true); f.hint:SetJustifyH("LEFT")

    -- The start as UTC seconds, or nil and why not.
    function f:Start()
      local h, m = (self.time:GetText() or ""):match("^%s*(%d%d?):?(%d%d)%s*$")
      if (self.time:GetText() or "") == "" then h, m = "20", "00" end
      h, m = tonumber(h), tonumber(m)
      if not (h and m and h < 24 and m < 60) then return nil, "Time as HH:MM, 24-hour (e.g. 19:30)." end
      local d = date("*t", time() + self.dayOffset * 86400)
      return time({ year = d.year, month = d.month, day = d.day, hour = h, min = m, sec = 0 })
    end
    function f:Update()
      self.raid.value:SetText(ns.RAIDS[self.ri][1])
      self.day.value:SetText(date("%a %b %d", time() + self.dayOffset * 86400) .. (self.dayOffset == 0 and "  (today)" or ""))
      self.weeks.value:SetText(self.w == 1 and "Just once" or ("Weekly, " .. self.w .. " weeks"))
      local t, why = self:Start()
      self.hint:SetText(why or ("The raid goes to " .. ns.SITE .. " with the next guild sync, then to Discord and everyone's addon. "
        .. "Create & sync then asks to reload your UI so it leaves now."))
    end
    local function create(reload)
      local t, why = f:Start()
      if not t then f.hint:SetText(color("e06666", why)) return end
      local r = ns.RAIDS[f.ri]
      local hours = tonumber((string.gsub(f.hours:GetText() or "", ",", "."))) or 3
      local ok, err = ns.createRaid({
        instance = r[1], title = (f.title:GetText() or "") ~= "" and f.title:GetText() or r[1], t = t,
        dur = math.floor(math.max(0.25, math.min(12, hours)) * 60 + 0.5), size = tonumber(f.size:GetText()) or r[2],
        notes = f.notes:GetText() or "", w = f.w,
      })
      if not ok then f.hint:SetText(color("e06666", err)) return end
      f:Hide()
      ns.refreshUI(true)
      if reload then ns.saveAndReload() end -- the reload itself needs a click on its own button
    end
    f.cancel = T.button(f, "Cancel", 100, function() f:Hide() end, "tab")
    f.cancel:SetPoint("BOTTOMRIGHT", -22, 18)
    f.sync = T.button(f, "Create & sync", 150, function() create(true) end)
    f.sync:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    f.ok = T.button(f, "Create", 100, function() create(false) end, "tab")
    f.ok:SetPoint("RIGHT", f.sync, "LEFT", -10, 0)
    newRaid = f
  end
  local f = newRaid
  f.ri, f.dayOffset, f.w, f.titleTouched = 1, 1, 1, false
  f.title:SetText(ns.RAIDS[1][1])
  f.time:SetText("20:00"); f.hours:SetText("3"); f.size:SetText(tostring(ns.RAIDS[1][2])); f.notes:SetText("")
  f:Update()
  f:SetScale(T.scale())
  f:ClearAllPoints()
  f:SetPoint("CENTER", 0, 60)
  f:Show()
end

-- A raid's title without a leading "Monday raid: " (the day is in the When column).
local function shortRaidTitle(title)
  if not title then return nil end
  local rest = title:match("^%a+day raid:%s*(.+)$") or title:match("^%a+day:%s*(.+)$")
  return rest or title
end
ns.shortRaidTitle = shortRaidTitle

-- Tonight's raid, for the top bar: the first raid today (by this PC's clock) that hasn't ended, with how many
-- are coming, the tanks and healers among them, and your own answer. nil on other days.
function ns.tonightRaid()
  local c = ns.calendar()
  local now = ns.now()
  local today = date("%Y%m%d", now)
  local best
  for _, e in ipairs(c and c.events or {}) do
    if e.cancelled ~= 1 and e.t and date("%Y%m%d", e.t) == today and e.t + (e.dur or 180) * 60 > now and (not best or e.t < best.t) then best = e end
  end
  if not best then return nil end
  local out = { e = best, coming = 0, Tank = 0, Healer = 0 }
  for _, s in ipairs(ns.eventSignups(best)) do
    if s.s == "coming" then
      out.coming = out.coming + 1
      local r = s.r == "Off Tank" and "Tank" or s.r
      if out[r] then out[r] = out[r] + 1 end
    end
    if s.n == ns.selfName then out.mine = s.s end
  end
  local mine = PerpetuaCharDB and PerpetuaCharDB.signups and PerpetuaCharDB.signups[best.id]
  if mine and mine.s then out.mine = mine.s end
  return out
end
function ns.openRaid(id) cal.selected = id; cal.roleSet = nil; cal.view = "raid"; cal.jump = true; ns.showTab("Calendar") end

-- The tab is a month, like the game's calendar: a grid of days with each day's raids in it, as many as share a day
-- (two raids at 20:30 sit one above the other, each with its time). Click a raid for its page (sign up, who's
-- coming); "Back to the month" returns. Days outside the month are dimmed but still show their raids.
local CAL_ROWS, CAL_PER_DAY = 6, 3
local WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

-- Midday, so a clock change never moves a day into the next or the one before.
local function dayStart(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end
local function dayKey(t) return date("%Y%m%d", t) end

local function raidTooltip(owner, e)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(safe(shortRaidTitle(e.title) or e.instance or "Raid"), T.C.gold[1], T.C.gold[2], T.C.gold[3])
  GameTooltip:AddLine(date("%A, %B %d  %H:%M", e.t) .. " – " .. date("%H:%M", e.t + (e.dur or 180) * 60), 1, 1, 1)
  if e.pending then
    GameTooltip:AddLine("On its way to the site with the next guild sync.", 0.64, 0.67, 0.79, true)
  elseif e.cancelled == 1 then
    GameTooltip:AddLine("Cancelled", 1, 0.25, 0.25)
  else
    local n = { coming = 0, Tank = 0, Healer = 0 }
    local mine
    for _, s in ipairs(ns.eventSignups(e)) do
      if s.s == "coming" then
        n.coming = n.coming + 1
        local r = s.r == "Off Tank" and "Tank" or s.r
        if n[r] then n[r] = n[r] + 1 end
      end
      if s.n == ns.selfName then mine = s.s end
    end
    local saved = PerpetuaCharDB.signups and PerpetuaCharDB.signups[e.id]
    mine = saved and saved.s or mine
    GameTooltip:AddLine(n.coming .. " of " .. (e.size or 40) .. " coming  ·  " .. n.Tank .. " tanks, " .. n.Healer .. " healers", 1, 1, 1)
    GameTooltip:AddLine(mine and ("You: " .. T.state(STATUS_STATE[mine], STATUS_TEXT[mine])) or "You haven't answered.", 0.64, 0.67, 0.79)
  end
  GameTooltip:Show()
end

-- One raid's line in a day: the time and the raid's name, in the small level font (a day is ~105px wide), and a bar
-- at its left in the colour of your answer (green coming, pale tentative, grey can't, red not answered yet). The
-- answer in words is in the tooltip.
-- Day tiles: dark warm greys a step up from the well, like the game's calendar; today a touch warmer, past days and
-- the next month's days darker. Raids are a slightly lighter brown chip.
local CAL_DAY = {
  month = { 0.11, 0.10, 0.08 }, past = { 0.075, 0.07, 0.06 }, other = { 0.045, 0.042, 0.038 },
  today = { 0.17, 0.14, 0.07 }, chip = { 0.22, 0.18, 0.11 },
}
local ANSWER_EDGE = { coming = { 0.1, 1, 0.1 }, tentative = { 1, 0.82, 0 }, absent = { 0.5, 0.5, 0.5 } }
local function calEventButton(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(17)
  b.bg = T.fill(b, "BACKGROUND", CAL_DAY.chip, 1); b.bg:SetAllPoints()
  b.edge = T.fill(b, "BORDER", { 1, 1, 1 }, 1); b.edge:SetPoint("TOPLEFT"); b.edge:SetPoint("BOTTOMLEFT"); b.edge:SetWidth(3)
  b.sel = T.outline(b, 0, T.C.gold, 0, "ARTWORK")
  b.text = T.text(b, "lvl")
  b.text:SetPoint("LEFT", 6, 0); b.text:SetPoint("RIGHT", -2, 0)
  b.text:SetWordWrap(false); b.text:SetJustifyH("LEFT")
  b:RegisterForClicks("LeftButtonUp")
  b:SetScript("OnEnter", function(self) if self.e then raidTooltip(self, self.e) end end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
  return b
end

local function buildCalendar(page)
  -- Leaving the tab: next time it opens on this month's grid.
  page:HookScript("OnHide", function() cal.y, cal.m, cal.view = nil, nil, "month" end)
  -- ---- the month ----
  local month = CreateFrame("Frame", nil, page)
  month:SetAllPoints()
  cal.monthView = month
  local bar = CreateFrame("Frame", nil, month)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(24)
  local function step(n)
    local y, m = cal.y, cal.m + n
    if m < 1 then y, m = y - 1, 12 elseif m > 12 then y, m = y + 1, 1 end
    cal.y, cal.m = y, m
    ns.refreshUI(true)
  end
  local prev = T.button(bar, "<", 26, function() step(-1) end, "tab"); prev:SetPoint("LEFT", 0, 0)
  cal.monthTitle = T.text(bar, "title", "CENTER"); cal.monthTitle:SetPoint("LEFT", prev, "RIGHT", 4, 0); cal.monthTitle:SetWidth(170)
  local nextB = T.button(bar, ">", 26, function() step(1) end, "tab"); nextB:SetPoint("LEFT", cal.monthTitle, "RIGHT", 4, 0)
  local today = T.button(bar, "Today", 70, function() cal.y, cal.m = nil, nil; ns.refreshUI(true) end, "tab")
  today:SetPoint("LEFT", nextB, "RIGHT", 10, 0)
  cal.newButton = T.button(bar, "New raid", 110, showNewRaid, "tab")
  cal.newButton:SetPoint("RIGHT", 0, 0)

  -- Officers: the guild calendar line under the grid.
  local tools = CreateFrame("Frame", nil, month)
  tools:SetPoint("BOTTOMLEFT"); tools:SetPoint("BOTTOMRIGHT"); tools:SetHeight(26)
  cal.gcText = T.text(tools, "muted")
  cal.gcText:SetPoint("LEFT", 4, 0); cal.gcText:SetPoint("RIGHT", -96, 0)
  cal.gcText:SetJustifyH("LEFT"); cal.gcText:SetWordWrap(false)
  cal.gcButton = T.button(tools, "Add", 86, function() ns.gameCalStep() end)
  cal.gcButton:SetPoint("RIGHT", 0, 0)
  cal.gcButton:SetScript("OnEnter", function(self)
    local tip = self.why or self.tip -- greyed out: why; otherwise what a click does
    if not tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tip, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  cal.gcButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cal.tools = tools

  local grid = CreateFrame("Frame", nil, month)
  grid:SetPoint("TOPLEFT", 0, -30); grid:SetPoint("RIGHT")
  grid:SetPoint("BOTTOM", 0, 0)
  T.inset(grid)
  cal.grid = grid
  cal.weekdays = {}
  for i = 1, 7 do
    local fs = T.text(grid, "label", "CENTER")
    cal.weekdays[i] = fs
  end
  cal.cells = {}
  for i = 1, 7 * CAL_ROWS do
    local cell = CreateFrame("Frame", nil, grid)
    cell.bg = T.fill(cell, "BACKGROUND", CAL_DAY.month, 1); cell.bg:SetAllPoints()
    cell.today = T.outline(cell, 0, T.C.gold, 0, "BORDER")
    cell.num = T.text(cell, "num", "RIGHT"); cell.num:SetPoint("TOPRIGHT", -5, -3)
    cell.events = {}
    for k = 1, CAL_PER_DAY do cell.events[k] = calEventButton(cell) end
    cell.more = CreateFrame("Button", nil, cell)
    cell.more:SetHeight(15)
    cell.more.text = T.text(cell.more, "muted"); cell.more.text:SetAllPoints(); cell.more.text:SetJustifyH("LEFT")
    cell.more:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(date("%A, %B %d", self.day), T.C.gold[1], T.C.gold[2], T.C.gold[3])
      for _, e in ipairs(self.list or {}) do GameTooltip:AddLine(date("%H:%M", e.t) .. "  " .. safe(shortRaidTitle(e.title) or e.instance or "Raid"), 1, 1, 1) end
      GameTooltip:AddLine("Click for the next one.", 0.64, 0.67, 0.79)
      GameTooltip:Show()
    end)
    cell.more:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cell.more:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
    cal.cells[i] = cell
  end
  -- Cells sized from the grid's own size (known once the window is laid out, and again after ctrl+wheel).
  local function place()
    local w, h = grid:GetWidth() or 0, grid:GetHeight() or 0
    if w < 100 or h < 100 then return end
    local cw, top = math.floor((w - 8) / 7), 20
    local ch = math.floor((h - top - 6) / CAL_ROWS)
    for i = 1, 7 do
      local fs = cal.weekdays[i]
      fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 4 + (i - 1) * cw, -4); fs:SetWidth(cw)
    end
    for i, cell in ipairs(cal.cells) do
      local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
      cell:ClearAllPoints()
      cell:SetPoint("TOPLEFT", 4 + col * cw, -(top + row * ch))
      cell:SetSize(cw - 2, ch - 2)
      for k, b in ipairs(cell.events) do
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 3, -(17 + (k - 1) * 18)); b:SetPoint("RIGHT", -3, 0)
      end
    end
    cal.perDay = math.max(1, math.min(CAL_PER_DAY, math.floor((ch - 2 - 18) / 18)))
  end
  grid:SetScript("OnSizeChanged", function() place(); if cal.lastRender then cal.lastRender() end end)
  cal.place = place

  -- ---- one raid ----
  local right = CreateFrame("Frame", nil, page)
  right:SetAllPoints()
  right:Hide()
  cal.raidView = right
  local back = T.button(right, "< Back to the month", 160, function() cal.view = "month"; ns.refreshUI(true) end, "tab")
  back:SetPoint("TOPLEFT", 0, 0)
  local panel = CreateFrame("Frame", nil, right)
  panel:SetPoint("TOPLEFT", 0, -30); panel:SetPoint("BOTTOMRIGHT")
  T.panel(panel)
  cal.title = T.text(panel, "title"); cal.title:SetPoint("TOPLEFT", 14, -12); cal.title:SetPoint("RIGHT", -14, 0)
  cal.when = T.text(panel, "small"); cal.when:SetPoint("TOPLEFT", cal.title, "BOTTOMLEFT", 0, -6); cal.when:SetPoint("RIGHT", -14, 0)
  cal.notes = T.text(panel, "muted"); cal.notes:SetPoint("TOPLEFT", cal.when, "BOTTOMLEFT", 0, -6); cal.notes:SetPoint("RIGHT", -14, 0)
  cal.mine = T.text(panel, "muted"); cal.mine:SetPoint("TOPLEFT", cal.notes, "BOTTOMLEFT", 0, -4); cal.mine:SetPoint("RIGHT", -14, 0)
  cal.status = {}
  local x = 14
  for _, s in ipairs({ "coming", "tentative", "absent" }) do
    local b = T.button(panel, STATUS_TEXT[s], s == "absent" and 118 or 100, function()
      if cal.selected then ns.signUp(cal.selected, s, cal.roleSet or { [myRole()] = true }, myRole()); ns.refreshUI(true) end
    end, "seg")
    b:SetPoint("TOPLEFT", x, -88)
    cal.status[s] = b
    x = x + (s == "absent" and 118 or 100) + T.segGap()
  end
  -- Role toggles: hybrids tick every role they can take tonight (at least one stays on). Placed in renderCalendar.
  cal.roles = {}
  for _, r in ipairs(ns.SIGNUP_ROLES) do
    local b = T.button(panel, r, 78, function()
      local set = {}
      for k, v in pairs(cal.roleSet or {}) do set[k] = v end
      set[r] = not set[r] or nil
      if not next(set) then return end
      cal.roleSet = set
      local mine = cal.selected and PerpetuaCharDB.signups and PerpetuaCharDB.signups[cal.selected]
      if mine then ns.signUp(cal.selected, mine.s, set, myRole()) end
      ns.refreshUI(true)
    end, "seg")
    cal.roles[r] = b
  end
  local area = CreateFrame("Frame", nil, panel)
  area:SetPoint("TOPLEFT", 8, -150); area:SetPoint("BOTTOMRIGHT", -4, 6)
  -- Two columns: tanks and healers on the left, damage on the right (the game's event view).
  cal.canvas = Canvas(area, { width = 730, x = { 6, 372 }, w = 340 })
  cal.right = panel
end

local function pendingDialog(r)
  T.dialog({
    title = "Waiting for the site",
    text = safe(r.title) .. ", " .. whenText(r.t) .. (r.w and r.w > 1 and (", weekly for " .. r.w .. " weeks") or "")
      .. ".\n\nIt goes to " .. ns.SITE .. " with the next guild sync (your /reload or logout, or a guildmate's who runs the Perpetua app). Drop it instead?",
    accept = "Drop it",
    onAccept = function() ns.cancelPendingRaid(r.k); ns.refreshUI(true) end,
  })
end

local function openRaidPage(id) cal.selected = id; cal.roleSet = nil; cal.view = "raid"; ns.refreshUI(true) end

local function renderMonth(events)
  local now = ns.now()
  local nowT = date("*t", now)
  if not cal.y then cal.y, cal.m = nowT.year, nowT.month end
  cal.monthTitle:SetText(date("%B %Y", dayStart(cal.y, cal.m, 1)))

  -- Raids by day, in time order, with the officer's own raids still on their way to the site.
  local byDay = {}
  local function add(e)
    local k = dayKey(e.t)
    byDay[k] = byDay[k] or {}
    table.insert(byDay[k], e)
  end
  for _, e in ipairs(events) do add(e) end
  for _, r in ipairs(ns.pendingRaids()) do
    add({ t = r.t, title = r.title, pending = r, dur = r.dur })
  end
  for _, list in pairs(byDay) do table.sort(list, function(a, b) return a.t < b.t end) end

  -- The grid starts on the Sunday on or before the 1st.
  local first = dayStart(cal.y, cal.m, 1)
  local lead = tonumber(date("%w", first)) -- 0 = Sunday
  local startT = date("*t", first)
  for i = 1, 7 do cal.weekdays[i]:SetText(WEEKDAYS[i]) end
  local todayKey = dayKey(now)
  local per = cal.perDay or CAL_PER_DAY
  local count = 0
  for i, cell in ipairs(cal.cells) do
    local t = dayStart(startT.year, startT.month, startT.day + (i - 1) - lead)
    local d = date("*t", t)
    local inMonth = d.month == cal.m
    local k = dayKey(t)
    local past = k < todayKey
    cell.num:SetText(d.day)
    cell.num:SetTextColor(inMonth and (k == todayKey and T.C.gold[1] or 1) or 0.45, inMonth and (k == todayKey and T.C.gold[2] or 1) or 0.45, inMonth and (k == todayKey and T.C.gold[3] or 1) or 0.45)
    -- Colour set outright, never with SetAlpha on the texture: the client let that override the fill's own alpha
    -- and the days came out solid white.
    local tone = not inMonth and CAL_DAY.other or past and CAL_DAY.past or k == todayKey and CAL_DAY.today or CAL_DAY.month
    cell.bg:SetVertexColor(tone[1], tone[2], tone[3], 1)
    cell.today:SetColor(T.C.gold, k == todayKey and 0.6 or 0)
    local list = byDay[k] or {}
    if inMonth then count = count + #list end
    local slots = #list > per and per - 1 or per
    for j, b in ipairs(cell.events) do
      local e = j <= slots and j <= per and list[j]
      b.e = e or nil
      b:SetShown(e and true or false)
      if e then
        local label = safe(shortRaidTitle(e.title) or e.instance or "Raid")
        local mine = not e.pending and (PerpetuaCharDB.signups and PerpetuaCharDB.signups[e.id])
        local status = mine and mine.s
        if not status and not e.pending then
          for _, s in ipairs(ns.eventSignups(e)) do if s.n == ns.selfName then status = s.s end end
        end
        local text = color(T.HEX.gold, date("%H:%M", e.t)) .. " " .. label
        local ended = e.t + (e.dur or 180) * 60 < now
        if e.cancelled == 1 or e.pending then text = color(T.HEX.dim, date("%H:%M", e.t) .. " " .. label .. (e.pending and " (to the site)" or " (cancelled)")) end
        b.text:SetText(text)
        b:SetAlpha((ended or not inMonth) and 0.55 or 1)
        local edge = ANSWER_EDGE[status] or ((ended or e.cancelled == 1 or e.pending) and { 0.4, 0.4, 0.4 } or { 1, 0.13, 0.13 })
        b.edge:SetVertexColor(edge[1], edge[2], edge[3], 1)
        b.sel:SetColor(T.C.gold, (not e.pending and e.id == cal.selected and cal.view == "raid") and 0.7 or 0)
        b.onClick = e.pending and function() pendingDialog(e.pending) end or function() openRaidPage(e.id) end
      end
    end
    local hidden = #list - slots
    cell.more:SetShown(hidden > 0)
    if hidden > 0 then
      cell.more:ClearAllPoints(); cell.more:SetPoint("TOPLEFT", 6, -(17 + slots * 18)); cell.more:SetPoint("RIGHT", -3, 0)
      cell.more.text:SetText("+" .. hidden .. " more")
      cell.more.day, cell.more.list = t, list
      local nextE = list[slots + 1]
      cell.more.onClick = nextE and (nextE.pending and function() pendingDialog(nextE.pending) end or function() openRaidPage(nextE.id) end)
    end
  end
  return count
end

local function renderCalendar()
  cal.lastRender = renderCalendar
  local c = ns.calendar()
  local events = {}
  for _, e in ipairs(c and c.events or {}) do if e.t then events[#events + 1] = e end end
  table.sort(events, function(a, b) return a.t < b.t end)
  local selected
  for _, e in ipairs(events) do if e.id == cal.selected then selected = e end end
  if not selected then cal.selected = nil end
  if cal.view == "raid" and not selected then cal.view = "month" end
  -- Opening a raid from elsewhere (the top bar, /ppta raids) shows its month behind it.
  if selected and cal.view == "raid" and cal.jump then
    cal.y, cal.m = tonumber(date("%Y", selected.t)), tonumber(date("%m", selected.t))
  end
  cal.jump = nil
  local inRaid = cal.view == "raid"
  cal.monthView:SetShown(not inRaid)
  cal.raidView:SetShown(inRaid)

  local officer = ns.isOfficer(ns.selfName)
  cal.newButton:SetShown(officer)
  cal.tools:SetShown(officer)
  cal.grid:SetPoint("BOTTOM", 0, officer and 32 or 0)
  if officer then
    local st = ns.gameCalStatus and ns.gameCalStatus()
    if st then
      cal.gcText:SetText((st.error and color("e06666", safe(st.text)) or safe(st.text)) .. (st.next and ("  " .. color(T.HEX.muted, safe(st.next))) or ""))
    else
      cal.gcText:SetText(C_Calendar and color(T.HEX.muted, "Guild calendar is up to date.") or "")
    end
    -- Always there for officers; greyed out when there's nothing to do (or a change is on its way).
    cal.gcButton:SetShown(C_Calendar ~= nil)
    cal.gcButton:SetLabel(st and st.button or "Add")
    cal.gcButton.tip = "One change per click: Blizzard's calendar takes one at a time."
    cal.gcButton:SetUsable(st ~= nil and st.button ~= nil,
      st and (st.text:find("…") and "Wait a moment: the guild calendar is busy." or "Nothing to change right now.")
        or "Every raid is on the guild calendar.")
  end

  if not inRaid then
    if cal.place then cal.place() end
    local n = renderMonth(events)
    local upcoming = 0
    for _, e in ipairs(events) do if e.cancelled ~= 1 and e.t + (e.dur or 180) * 60 > ns.now() then upcoming = upcoming + 1 end end
    ns.setStats({ { n, n == 1 and "raid this month" or "raids this month" }, { upcoming, "coming up", "ok" } })
    return
  end
  ns.setStats(nil)

  local C = cal.canvas
  C:Reset()
  local e = selected
  local ended = e.t + (e.dur or 180) * 60 < ns.now()
  local open = e.cancelled ~= 1 and not ended
  for _, b in pairs(cal.status) do b:SetShown(open) end
  -- Only the roles this class can take, side by side.
  local x = 14
  for _, r in ipairs(ns.SIGNUP_ROLES) do
    local b = cal.roles[r]
    local show = open and ns.canTake(myClass(), r)
    b:SetShown(show)
    if show then b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -116); x = x + 84 end
  end
  cal.title:SetText(safe(shortRaidTitle(e.title) or e.instance or e.title) .. (e.cancelled == 1 and color(T.HEX.muted, "  (cancelled)") or ""))
  cal.when:SetText(date("%A, %B %d  ·  %H:%M", e.t) .. " – " .. date("%H:%M", e.t + (e.dur or 180) * 60) .. color(T.HEX.muted, "  ·  " .. (e.size or 40) .. "-player"))
  local firstNote = e.notes and e.notes:match("^%s*([^\n]+)") or ""
  cal.notes:SetText(color(T.HEX.muted, safe(firstNote)))
  local mine = PerpetuaCharDB.signups and PerpetuaCharDB.signups[e.id]
  local list = ns.eventSignups(e)
  local siteMine
  for _, s in ipairs(list) do if s.n == ns.selfName then siteMine = s end end
  local status = mine and mine.s or siteMine and siteMine.s
  -- Ticked roles: this visit's clicks, else the saved sign-up's, else the site's, else the spec's role.
  local set = cal.roleSet or (mine and ns.roleSet(mine.rs, mine.r)) or (siteMine and ns.roleSet(siteMine.rs, siteMine.r)) or {}
  local ticked = ns.orderRoles(myClass(), set)
  if #ticked == 0 then set = { [myRole()] = true } end
  cal.roleSet = set
  for s, b in pairs(cal.status) do b:SetSelected(s == status) end
  for r, b in pairs(cal.roles) do b:SetSelected(set[r] == true) end
  cal.mine:SetText(status and ("You: " .. T.state(STATUS_STATE[status], STATUS_TEXT[status]) .. (mine and (mine.t or 0) > (ns.calendar().t or 0) and "  (goes to the site with the next guild sync)" or ""))
    or (open and "You haven't signed up. Pick one below." or ""))

  -- Everyone under their main role; under the other roles they ticked as flex, dimmed (Off Tank counts for Tanks).
  local groups, flex = { Tank = {}, Healer = {}, DPS = {} }, { Tank = {}, Healer = {}, DPS = {} }
  local col = function(r) return r == "Off Tank" and "Tank" or r end
  local tentative, absent = {}, {}
  for _, s in ipairs(list) do
    local set = ns.roleSet(s.rs, s.r)
    local who = classed(s.n, s.c) .. (s.l == "confirmed" and ("  " .. T.state("ok", "In")) or s.l == "bench" and ("  " .. T.state("wait", "Bench")) or "")
    if s.s == "coming" then
      local main = groups[col(s.r or "")] and col(s.r) or "DPS"
      local offMain = main == "Tank" and set["Off Tank"] and not set.Tank
      table.insert(groups[main], who .. (offMain and color(T.HEX.warm, "  off tank") or ""))
      for _, r in ipairs({ "Tank", "Healer", "DPS" }) do
        if r ~= main and (set[r] or (r == "Tank" and set["Off Tank"])) then
          table.insert(flex[r], color(T.HEX.muted, (r == "Tank" and not set.Tank and "off tank: " or "can also: ")) .. who)
        end
      end
    elseif s.s == "tentative" then tentative[#tentative + 1] = who
    else absent[#absent + 1] = who end
  end
  for _, r in ipairs({ "Tank", "Healer", "DPS" }) do
    C:Col(r == "DPS" and 2 or 1)
    C:Heading((r == "DPS" and "Damage" or r .. "s") .. "  " .. color("ffffff", #groups[r]) .. (#flex[r] > 0 and color(T.HEX.muted, "  +" .. #flex[r] .. " flex") or ""))
    -- No one yet is the line that matters most on the page: a raid without tanks or healers doesn't go.
    if #groups[r] == 0 and #flex[r] == 0 then
      C:Line(r == "DPS" and color(T.HEX.muted, "None yet") or T.state("need", (r == "Tank" and "No tanks" or "No healers") .. " yet"), "small")
    end
    for _, w in ipairs(groups[r]) do C:Line(w, "small", nil, 6) end
    for _, w in ipairs(flex[r]) do C:Line(w, "small", nil, 6) end
  end
  C:Col(1)
  if #tentative > 0 then C:Heading("Tentative  " .. color("ffffff", #tentative)); for _, w in ipairs(tentative) do C:Line(w, "small", nil, 6) end end
  if #absent > 0 then C:Heading("Can't make it  " .. color("ffffff", #absent)); for _, w in ipairs(absent) do C:Line(w, "small", nil, 6) end end
end

-- ---------- Loot tab ----------
-- The loot history (drops with the rolls and how each was decided) and "How loot works": the rules from
-- perpetua.gg/rules, in the same words.

local loot = { filter = "" }

local function firstName(n) return safe((n or ""):match("^(%S+)") or n) end

-- Keep this in the site's words (src/loot-rules.html); the last section is how it runs in game.
local function showLootRules()
  local g = function(s) return color(T.HEX.gold, s) end
  local p = function(s) return color(T.HEX.pale, s) end
  local text = table.concat({
    p("We gear the people who'll be here next week."),
    "Loot should make the raid stronger and reward the people who build it. These are the rules we raid by.",
    "",
    g("I.  MAIN SPEC BEFORE OFF SPEC"),
    "An upgrade for the spec you raid as always comes first. Off-spec rolls are open once no one needs the item for their main spec.",
    "",
    g("II.  LEGENDARIES & HIGH-VALUE ITEMS"),
    "Legendaries and other high-value items are not rolled for. That covers the kind of drop that changes a raider's season (think " .. p("Deathbringer's Will") .. " in ICC) and rare, low drop-rate items that show up on several best-in-slot lists. Perpetua officers decide where they go, and they prioritize:",
    color(T.HEX.gold, "–") .. " " .. p("Performance") .. ": players who know their class and show up prepared.",
    color(T.HEX.gold, "–") .. " " .. p("Loyalty") .. ": raiders with steady attendance and time invested in the guild.",
    "",
    g("III.  NO GEAR-AND-GO"),
    "We don't want someone joining on Tuesday, walking out with the best-in-slot trinket, and leaving on Wednesday. New raiders are welcome and will gear up, but the big-ticket items go to the people who have been here and plan to stay.",
    "",
    "Officer calls on loot are final. If you have a question or think something was missed, bring it to an officer privately after the raid, not in raid chat.",
    color(T.HEX.warm, "Show up, play well, stick around, and the loot follows."),
    "",
    color(T.HEX.muted, "In the raid: main spec /roll 100, off spec /roll 99. The rules are also at " .. ns.SITE .. "/rules."),
  }, "\n")
  T.dialog({ title = "How loot works", text = text, width = 620 })
end
ns.showLootRules = showLootRules

local function buildLoot(page)
  loot.search = T.searchBox(page, 260, "Search items, players or bosses…", function(t) loot.filter = t:lower(); ns.refreshUI(true) end)
  loot.search:SetPoint("TOPLEFT", 2, 0)
  loot.rules = T.button(page, "How loot works", 150, showLootRules, "tab")
  loot.rules:SetPoint("TOPRIGHT", 0, 0)
  local area = CreateFrame("Frame", nil, page)
  area:SetPoint("TOPLEFT", 0, -38); area:SetPoint("BOTTOMRIGHT")
  -- Raid night > raid > boss > the items, as headed rows in one list (the profession book's layout).
  loot.history = List(area, { { "Item", 262 }, { "Winner", 130 }, { "How", 100 }, { "Rolls", 190 } }) -- fits the 800px window
  loot.collapsed = {}
end

-- A raid night runs past midnight: drops before 6 in the morning count for the day before.
local function raidNight(t) return date("%Y%m%d", t - 6 * 3600) end

local function lootHow(e)
  local a = ns.awardFor(e)
  local rolls = ns.rollsFor(e)
  local how, top = color(T.HEX.dim, "—"), {}
  if a and a.lane == "council" then
    how = color(T.HEX.raids, "Loot council")
  elseif a and a.lane == "given" then
    how = color(T.HEX.muted, "Given out")
  elseif a and #(a.rolls or {}) == 0 then
    -- Rolled, but not in the loot master's window (an officer said so afterwards): any /rolls seen around then.
    how = color(T.HEX.gold, "Rolled")
    for j = 1, math.min(3, #rolls) do top[#top + 1] = firstName(rolls[j].n) .. " " .. rolls[j].r end
  elseif a then
    local w
    for _, r in ipairs(a.rolls or {}) do if r.n == a.n then w = r end end
    how = (a.spec == "os" and color(T.HEX.muted, "Off spec ") or color(T.HEX.gold, "Main spec ")) .. (w and w.r or "")
    for j, r in ipairs(a.rolls or {}) do
      if j > 3 then break end
      if r.n ~= a.n then top[#top + 1] = firstName(r.n) .. " " .. r.r end
    end
  else
    for j = 1, math.min(3, #rolls) do top[#top + 1] = firstName(rolls[j].n) .. " " .. rolls[j].r end
  end
  return how, table.concat(top, ", "), a, rolls
end

local function lootTooltip(row, e, a, rolls)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. e.it)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(date("%A %b %d, %H:%M", e.t) .. (e.b and ("  ·  " .. safe(e.b)) or ""), 0.64, 0.67, 0.79)
  if a and a.lane == "roll" and #(a.rolls or {}) > 0 then
    GameTooltip:AddLine(a.spec == "os" and "Off-spec roll" or "Main-spec roll", T.C.gold[1], T.C.gold[2], T.C.gold[3])
    for _, r in ipairs(a.rolls) do
      GameTooltip:AddDoubleLine(safe(r.n) .. (r.n == a.n and "  |TInterface\\RaidFrame\\ReadyCheck-Ready:13|t" or ""), tostring(r.r), 1, 1, 1, 1, 1, 1)
    end
  elseif a and a.lane == "council" then
    GameTooltip:AddLine("A high-value item: the officers decided.", T.C.gold[1], T.C.gold[2], T.C.gold[3])
  elseif a and a.lane == "given" then
    GameTooltip:AddLine("Handed out without a roll or the council.", T.C.gold[1], T.C.gold[2], T.C.gold[3])
  elseif #rolls > 0 then
    GameTooltip:AddLine("Rolls", T.C.gold[1], T.C.gold[2], T.C.gold[3])
    for _, r in ipairs(rolls) do GameTooltip:AddDoubleLine(safe(r.n), r.r .. (r.hi ~= 100 and (" (" .. r.lo .. "-" .. r.hi .. ")") or ""), 1, 1, 1, 1, 1, 1) end
  end
  if a and a.fixedBy then GameTooltip:AddLine("Corrected by " .. safe(a.fixedBy), 0.64, 0.67, 0.79) end
  if ns.isOfficer(ns.selfName) then GameTooltip:AddLine("Right-click to correct how it went.", 0.64, 0.67, 0.79) end
  GameTooltip:Show()
end

-- Officers: right-click a drop to say how it really went (the loot master's window can be clicked wrong).
local function lootFixMenu(owner, e)
  if not (MenuUtil and MenuUtil.CreateContextMenu) or not ns.isOfficer(ns.selfName) then return end
  local a = ns.awardFor(e)
  local now = a and a.lane or "none"
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(safe(e.name or "Item") .. " to " .. safe(firstName(e.n)))
    for _, o in ipairs({ { "roll", "Rolled" }, { "council", "Loot council" }, { "given", "Given out (no roll)" }, { "none", "Not recorded" } }) do
      root:CreateRadio(o[2], function() return now == o[1] end, function() ns.fixAward(e, o[1]) end)
    end
  end)
end
ns.lootFixMenuForTest = lootFixMenu

local TRASH = "Trash and other drops"

local function renderHistory()
  if ns.purgeOutsiderLoot then ns.purgeOutsiderLoot() end
  local log = ns.lootLog()
  -- Night > raid > boss, newest night first; raids and bosses in the order they happened that night.
  local nights, byNight = {}, {}
  local shown = 0
  for i = #log, 1, -1 do
    local e = log[i]
    local text = ((e.name or "") .. " " .. (e.n or "") .. " " .. (e.b or "") .. " " .. (e.z or "")):lower()
    if loot.filter == "" or text:find(loot.filter, 1, true) then
      shown = shown + 1
      local nk = raidNight(e.t)
      local night = byNight[nk]
      if not night then night = { key = nk, t = e.t, raids = {}, byRaid = {}, n = 0 }; byNight[nk] = night; nights[#nights + 1] = night end
      night.n = night.n + 1
      local rk = e.z or "Unknown raid"
      local raid = night.byRaid[rk]
      if not raid then raid = { name = rk, first = e.t, bosses = {}, byBoss = {}, n = 0 }; night.byRaid[rk] = raid; night.raids[#night.raids + 1] = raid end
      raid.n = raid.n + 1
      raid.first = math.min(raid.first, e.t)
      local bk = e.b or TRASH
      local boss = raid.byBoss[bk]
      if not boss then boss = { name = bk, first = e.t, items = {} }; raid.byBoss[bk] = boss; raid.bosses[#raid.bosses + 1] = boss end
      boss.first = math.min(boss.first, e.t)
      table.insert(boss.items, 1, e) -- oldest first within a boss
    end
  end
  -- The newest nights open, older ones folded until clicked (a night stays the way you left it).
  local rows = {}
  for ni, night in ipairs(nights) do
    local closed = loot.collapsed[night.key]
    if closed == nil then closed = ni > 1 and loot.filter == "" end
    if loot.filter ~= "" then closed = false end
    local key = night.key
    rows[#rows + 1] = {
      cells = { color(T.HEX.gold, (closed and "+ " or "- ") .. date("%A, %B %d", night.t)) .. color(T.HEX.muted, "  " .. night.n .. (night.n == 1 and " drop" or " drops")) },
      onClick = function() loot.collapsed[key] = not closed; ns.refreshUI(true) end,
    }
    if not closed then
      table.sort(night.raids, function(a, b) return a.first < b.first end)
      for _, raid in ipairs(night.raids) do
        rows[#rows + 1] = { cells = { "    " .. color(T.HEX.pale, safe(raid.name)) .. color(T.HEX.muted, "  " .. raid.n) } }
        -- Bosses in kill order, trash last.
        table.sort(raid.bosses, function(a, b)
          if (a.name == TRASH) ~= (b.name == TRASH) then return b.name == TRASH end
          return a.first < b.first
        end)
        for _, boss in ipairs(raid.bosses) do
          rows[#rows + 1] = { cells = { "        " .. color(boss.name == TRASH and T.HEX.muted or T.HEX.warm, safe(boss.name)) } }
          for _, e in ipairs(boss.items) do
            local how, top, a, rolls = lootHow(e)
            local rec = ns.players()[e.n]
            rows[#rows + 1] = {
              cells = { "            " .. T.itemIcon(e.it) .. color(ns.QUALITY[e.q or 4] or "a335ee", safe(e.name or ("Item " .. e.it))),
                classed(e.n, rec and rec.class), how, top },
              onEnter = function(row) lootTooltip(row, e, a, rolls) end,
              onClick = function(_, button, row) if button == "RightButton" then lootFixMenu(row, e) end end,
            }
          end
        end
      end
    end
    if #rows >= 600 then break end
  end
  ns.setStats({ { #nights, #nights == 1 and "raid night" or "raid nights" }, { #log, #log == 1 and "drop" or "drops" } })
  loot.history:SetEmpty(#log == 0 and "Nothing has dropped yet. Raid drops show here as the loot master hands them out, with the rolls."
    or ("Nothing matches \"" .. safe(loot.filter) .. "\"."))
  loot.history:SetRows(rows)
  loot.shownForTest = shown
end

local function renderLoot() renderHistory() end

-- ---------- Setup tab (first time) ----------
-- Shown the first time someone opens the addon: what it does, why linking their characters to their Discord
-- account on the site matters, and a box to enter the link code. The status card reads the site's list of
-- known characters (it comes with the raid calendar) to say whether this character is linked yet.

local setup = {}

local function stepCard(parent, number, title, height, bottom)
  local card = CreateFrame("Frame", nil, parent)
  T.panel(card)
  card:SetHeight(height)
  local badge = CreateFrame("Frame", nil, card)
  badge:SetSize(30, 30); badge:SetPoint("TOPLEFT", 14, -14)
  local bbg = T.fill(badge, "BACKGROUND", T.C.gold, 1); bbg:SetAllPoints()
  local n = T.text(badge, "button", "CENTER"); n:SetPoint("CENTER", 0, 0); n:SetText(number)
  n:SetTextColor(T.C.navy[1], T.C.navy[2], T.C.navy[3]); n:SetShadowColor(0, 0, 0, 0)
  local h = T.text(card, "heading"); h:SetPoint("LEFT", badge, "RIGHT", 12, 0); h:SetText(title)
  card.body = card:CreateFontString(nil, "OVERLAY")
  card.body:SetFontObject(T.fonts.small)
  card.body:SetJustifyH("LEFT"); card.body:SetJustifyV("TOP"); card.body:SetWordWrap(true); card.body:SetSpacing(2)
  -- Fixed box, as on the Welcome page: GetStringHeight reports one line before the width resolves, so cards that
  -- measured their text came out too short and the text ran over the next card and out of the window.
  card.body:SetPoint("TOPLEFT", 16, -48); card.body:SetPoint("BOTTOMRIGHT", -16, bottom or 10)
  return card
end

local function buildSetup(page)
  local left = CreateFrame("Frame", nil, page)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(452)
  -- Fixed heights (519px of the page's ~528), each with a line to spare for the text measured in the addon's font.
  setup.cards = {
    -- Heights fit the page under the window's header (496px); the text boxes are the size they always were.
    stepCard(left, "1", "What the addon does", 134),
    stepCard(left, "2", "Why link your characters", 164),
    stepCard(left, "3", "How to link", 179, 48), -- the copy button sits under the text
  }
  local prev
  for _, card in ipairs(setup.cards) do
    if prev then card:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -12) else card:SetPoint("TOPLEFT") end
    card:SetPoint("RIGHT", left, "RIGHT")
    prev = card
  end
  setup.cards[1].body:SetText("Everyone in the guild with the addon shares their gear, talents, professions, attunements and raid loot with each other, "
    .. "right here in game. You'll also see the raid calendar and can sign up for raids with one click.")
  setup.cards[2].body:SetText("Linking ties this WoW account to your Discord account on " .. ns.SITE .. ", so your characters, raid sign-ups "
    .. "and loot show up there under your name.\n\n"
    .. color(T.HEX.pale, "You do it once.") .. " Every character on this WoW account follows by itself.")
  setup.cards[3].body:SetText("1.  On " .. color(T.HEX.pale, ns.SITE .. "/member") .. ", sign in with Discord and click " .. color(T.HEX.pale, "Get my link code") .. ".\n"
    .. "2.  Type the code in the box on the right and press " .. color(T.HEX.pale, "Link") .. ".\n"
    .. "3.  Done. It goes through at the next guild sync, usually the same day.")
  setup.site = T.button(setup.cards[3], "Copy the address", 170, function() T.copyBox("Get your link code", "https://" .. ns.SITE .. "/member") end, "tab")
  setup.site:SetPoint("BOTTOMLEFT", 16, 14)

  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", 468, 0); right:SetPoint("BOTTOMRIGHT")
  local status = CreateFrame("Frame", nil, right)
  status:SetPoint("TOPLEFT"); status:SetPoint("TOPRIGHT", -2, 0); status:SetHeight(250)
  T.panel(status)
  setup.statusAccent = T.fill(status, "ARTWORK", T.C.gold, 1)
  setup.statusAccent:SetPoint("TOPLEFT"); setup.statusAccent:SetPoint("BOTTOMLEFT"); setup.statusAccent:SetWidth(3)
  local sh = T.text(status, "label"); sh:SetPoint("TOPLEFT", 18, -16); sh:SetText("YOUR STATUS")
  setup.state = T.text(status, "heading"); setup.state:SetPoint("TOPLEFT", sh, "BOTTOMLEFT", 0, -10)
  setup.detail = status:CreateFontString(nil, "OVERLAY")
  setup.detail:SetFontObject(T.fonts.small); setup.detail:SetJustifyH("LEFT"); setup.detail:SetJustifyV("TOP"); setup.detail:SetWordWrap(true)
  setup.detail:SetPoint("TOPLEFT", setup.state, "BOTTOMLEFT", 0, -8); setup.detail:SetPoint("RIGHT", -16, 0)
  setup.code = T.searchBox(status, 150, "Link code", function() end)
  setup.code:SetMaxLetters(6)
  setup.code:SetPoint("BOTTOMLEFT", 18, 18)
  setup.link = T.button(status, "Link", 90, function()
    local code = (setup.code:GetText() or ""):upper():gsub("%s", "")
    if not code:match("^%w%w%w%w%w%w$") then setup.error:SetText(color(T.HEX.danger, "Codes are six letters and numbers.")); return end
    PerpetuaDB.link = { code = code, t = ns.now() }
    setup.code:SetText("")
    setup.code:ClearFocus()
    setup.error:SetText("")
    ns.refreshSelf()
    ns.refreshUI(true)
  end)
  setup.link:SetPoint("LEFT", setup.code, "RIGHT", 10, 0)
  setup.code:SetScript("OnEnterPressed", function() setup.link:Click() end)
  setup.error = T.text(status, "muted"); setup.error:SetPoint("BOTTOMLEFT", setup.code, "TOPLEFT", 0, 6)

  local shares = right:CreateFontString(nil, "OVERLAY")
  shares:SetFontObject(T.fonts.muted); shares:SetJustifyH("LEFT"); shares:SetJustifyV("TOP"); shares:SetWordWrap(true)
  shares:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 4, -16); shares:SetPoint("RIGHT", -6, 0)
  shares:SetText(color(T.HEX.gold, "SHARED WITH THE GUILD") .. "\nYour characters' gear, talents, professions, attunements, reputations, raid sign-ups and the loot you see in raids.\n\n"
    .. color(T.HEX.gold, "NEVER SHARED") .. "\nGold, bags and bank, chat and whispers, your Battle.net account. The addon never goes online; it only talks to guildmates in game.")
  local done = T.button(right, "Done", 150, function()
    PerpetuaDB.setupSeen = true
    ns.showTab("Guild")
  end)
  done:SetPoint("BOTTOMRIGHT", -2, 6)
end

-- Whether this character is on the site (the site's list of known characters comes with the raid calendar), and
-- how many of this account's other characters are.
function ns.linkedOnSite()
  local cal = ns.calendar()
  local known = {}
  for _, n in ipairs(cal and cal.roster or {}) do known[n] = true end
  local mine, others = ns.selfName and known[ns.selfName] or false, 0
  for alt in pairs(PerpetuaDB.account or {}) do if alt ~= ns.selfName and known[alt] then others = others + 1 end end
  return mine, others
end

local function renderSetup()
  local cal = ns.calendar()
  local mine, others = ns.linkedOnSite()
  local pending = PerpetuaDB.link

  if mine then
    setup.statusAccent:SetVertexColor(T.C.ok[1], T.C.ok[2], T.C.ok[3])
    setup.state:SetText(color(T.HEX.ok, "LINKED"))
    setup.detail:SetText(safe(ns.selfName) .. " is on " .. ns.SITE .. (others > 0 and (", along with " .. others .. " of your other characters.") or ".")
      .. "\n\nNew characters on this account are added by themselves. Enter a code again only if you want them under a different Discord account.")
  elseif pending then
    setup.statusAccent:SetVertexColor(T.C.gold[1], T.C.gold[2], T.C.gold[3])
    setup.state:SetText(color(T.HEX.warm, "CODE SAVED"))
    setup.detail:SetText("Code " .. color(T.HEX.pale, safe(pending.code)) .. " goes to the site with the next guild sync (saved " .. ns.ago(pending.t) .. ").\n\n"
      .. "Nothing else to do. If a week passes without your characters appearing on the site, get a new code.")
  else
    setup.statusAccent:SetVertexColor(T.C.muted[1], T.C.muted[2], T.C.muted[3])
    setup.state:SetText("NOT LINKED YET")
    setup.detail:SetText("Your characters aren't on " .. ns.SITE .. " yet" .. (cal and "" or " (or the site's list hasn't reached you: it comes with the raid calendar)")
      .. ". Get a code on the site and enter it below.")
  end
end

-- ---------- Welcome page (not in the guild) ----------
-- The addon only works for members of Perpetua (ns.locked). Anyone else sees this page instead of the tabs: who we
-- are, that we're recruiting, where to apply, and why the addon has nothing to show them yet.

local welcome = {}

local function infoCard(parent, iconName, title, height)
  local card = CreateFrame("Frame", nil, parent)
  T.panel(card)
  card:SetHeight(height)
  local icon = T.icon(card, "Interface\\Icons\\" .. iconName, 26)
  icon:SetPoint("TOPLEFT", 14, -14)
  local h = T.text(card, "heading"); h:SetPoint("LEFT", icon, "RIGHT", 12, 0); h:SetText(title)
  -- Fixed box: the text wraps inside the card instead of the card measuring the text (GetStringHeight reported one
  -- line before the width resolved, so the cards came out too short and the text ran over the next one).
  card.body = card:CreateFontString(nil, "OVERLAY")
  card.body:SetFontObject(T.fonts.small)
  card.body:SetJustifyH("LEFT"); card.body:SetJustifyV("TOP"); card.body:SetWordWrap(true); card.body:SetSpacing(2)
  card.body:SetPoint("TOPLEFT", 16, -50); card.body:SetPoint("BOTTOMRIGHT", -16, 10)
  return card
end

local WELCOME_W = 452

local function buildWelcome(page)
  -- Three static cards, stacked with fixed heights (roomier than the text needs; 494px of the page's ~528).
  local left = CreateFrame("Frame", nil, page)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(WELCOME_W)
  welcome.cards = {
    infoCard(left, "INV_BannerPVP_02", "Who we are", 150),
    infoCard(left, "INV_Misc_Note_01", "We're recruiting", 150),
    infoCard(left, "INV_Misc_Book_09", "About this addon", 170),
  }
  local prev
  for _, card in ipairs(welcome.cards) do
    if prev then card:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -12) else card:SetPoint("TOPLEFT") end
    card:SetPoint("RIGHT", left, "RIGHT")
    prev = card
  end
  welcome.cards[1].body:SetText("An " .. color(T.HEX.pale, "Alliance") .. " guild on the " .. color(T.HEX.pale, "PvP")
    .. " ruleset for World of Warcraft: Forever, and a community that has been gaming together for over eight years. "
    .. "People come first: we have a strong PvE and PvP presence, but you don't need to be hardcore to belong here.")
  welcome.cards[2].body:SetText("We're building a raid team and a community that lasts well beyond launch week, and every role is welcome. "
    .. "Apply on " .. color(T.HEX.pale, ns.SITE) .. ", get to know us on Discord, and see if Perpetua feels like home.")
  welcome.cards[3].body:SetText("Members share gear, talents, professions, attunements and raid loot, see the raid calendar and link their characters to "
    .. ns.SITE .. ". " .. color(T.HEX.pale, "It only works inside the guild,") .. " over Perpetua's private guild channel. "
    .. "Keep it installed: the moment you join, it unlocks by itself.")

  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", 468, 0); right:SetPoint("BOTTOMRIGHT")
  local hero = CreateFrame("Frame", nil, right)
  hero:SetPoint("TOPLEFT"); hero:SetPoint("TOPRIGHT", -2, 0); hero:SetHeight(300)
  T.panel(hero)
  local crest = hero:CreateTexture(nil, "ARTWORK")
  crest:SetTexture(T.CREST); crest:SetSize(72, 72); crest:SetPoint("TOP", 0, -26)
  local name = T.text(hero, "title", "CENTER"); name:SetPoint("TOP", crest, "BOTTOM", 0, -12); name:SetText("PERPETUA")
  local tag = T.text(hero, "tagline", "CENTER"); tag:SetPoint("TOP", name, "BOTTOM", 0, -6); tag:SetText("Alliance  ·  PvP  ·  Now recruiting")
  local rule = T.rule(hero); rule:SetWidth(180); rule:SetPoint("TOP", tag, "BOTTOM", 0, -12)
  local apply = T.button(hero, "Apply to join", 190, function() T.copyBox("Apply to join Perpetua", "https://" .. ns.SITE .. "/apply") end)
  apply:SetPoint("TOP", tag, "BOTTOM", 0, -40)
  local about = T.button(hero, "More about us", 190, function() T.copyBox("About Perpetua", "https://" .. ns.SITE .. "/who-we-are") end, "tab")
  about:SetPoint("TOP", apply, "BOTTOM", 0, -10)
  local hint = T.text(hero, "muted", "CENTER"); hint:SetPoint("TOP", about, "BOTTOM", 0, -12)
  hint:SetText("Copy the address and open it in your browser.")

  local status = CreateFrame("Frame", nil, right)
  status:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -12); status:SetPoint("RIGHT", -2, 0); status:SetHeight(140)
  T.panel(status)
  local accent = T.fill(status, "ARTWORK", T.C.muted, 1)
  accent:SetPoint("TOPLEFT"); accent:SetPoint("BOTTOMLEFT"); accent:SetWidth(3)
  local sh = T.text(status, "label"); sh:SetPoint("TOPLEFT", 18, -16); sh:SetText("THIS CHARACTER")
  welcome.state = T.text(status, "heading"); welcome.state:SetPoint("TOPLEFT", sh, "BOTTOMLEFT", 0, -10)
  welcome.detail = status:CreateFontString(nil, "OVERLAY")
  welcome.detail:SetFontObject(T.fonts.small); welcome.detail:SetJustifyH("LEFT"); welcome.detail:SetJustifyV("TOP"); welcome.detail:SetWordWrap(true)
  welcome.detail:SetPoint("TOPLEFT", welcome.state, "BOTTOMLEFT", 0, -8); welcome.detail:SetPoint("RIGHT", -16, 0)
end

local function renderWelcome()
  local guild = IsInGuild() and ns.guildName()
  local horde = try(UnitFactionGroup, "player") == "Horde"
  welcome.state:SetText(guild and ("IN <" .. safe(guild):upper() .. ">") or "NOT IN A GUILD")
  welcome.detail:SetText((guild and "The addon stays locked on characters in other guilds." or "Join Perpetua and everything here unlocks.")
    .. (horde and ("\n\nPerpetua is an Alliance guild, so you'll need an Alliance character to join us.") or ""))
end

-- ---------- Export tab ----------

local export = {}

local function buildExport(page)
  export.info = T.text(page, "body")
  export.info:SetPoint("TOPLEFT", 4, 0)
  export.info:SetPoint("TOPRIGHT", -4, 0)
  export.info:SetWordWrap(true)
  export.info:SetJustifyV("TOP")
  export.info:SetHeight(110)
  export.info:SetSpacing(4)

  local box = CreateFrame("Frame", nil, page)
  box:SetPoint("TOPLEFT", 0, -118)
  box:SetPoint("BOTTOMRIGHT", 0, 46)
  local bg = T.fill(box, "BACKGROUND", T.C.midnight, 1)
  bg:SetAllPoints()
  T.outline(box, 0, T.C.gold, 0.4)

  local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 10, -8)
  scroll:SetPoint("BOTTOMRIGHT", -30, 8)
  local edit = CreateFrame("EditBox", nil, scroll)
  edit:SetMultiLine(true)
  edit:SetMaxLetters(0)
  edit:SetFontObject(ChatFontNormal)
  edit:SetTextColor(T.C.pale[1], T.C.pale[2], T.C.pale[3])
  edit:SetWidth(700)
  edit:SetAutoFocus(false)
  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  -- Read-only: typing puts the export back and selects it again.
  edit:SetScript("OnTextChanged", function(self, userInput)
    if userInput and self:GetText() ~= export.text then self:SetText(export.text or ""); self:HighlightText() end
  end)
  edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  scroll:SetScrollChild(edit)
  export.edit = edit

  local sync = T.button(page, "Save & reload", 150, function() ns.saveAndReload() end, "tab")
  sync:SetPoint("BOTTOMRIGHT", 0, 6)
  sync:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Save & reload", T.C.gold[1], T.C.gold[2], T.C.gold[3])
    GameTooltip:AddLine("Reloads your UI so WoW saves the guild's data for the Perpetua app.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  sync:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local copy = T.button(page, "Select all", 150, function() ns.renderExport(true) end, "tab")
  copy:SetPoint("RIGHT", sync, "LEFT", -12, 0)
  export.status = T.text(page, "muted")
  export.status:SetPoint("BOTTOMLEFT", 2, 12)
end

local function summary(d)
  local parts, missing = {}, {}
  if d.gear then parts[#parts + 1] = #d.gear .. " items" end
  if d.spec and d.spec.n then parts[#parts + 1] = safe(d.spec.n) .. " talents" end
  for _, p in ipairs(d.profs or {}) do
    if p.recipes then parts[#parts + 1] = safe(p.n) .. " (" .. #p.recipes .. " recipes)"
    else
      parts[#parts + 1] = safe(p.n)
      if not ns.NO_RECIPES[p.n] then missing[#missing + 1] = safe(p.n) end
    end
  end
  local line = color(T.HEX.muted, "Includes " .. table.concat(parts, ", ") .. ".")
  if #missing > 0 then line = line .. "\n" .. color(T.HEX.warm, "Open your " .. table.concat(missing, " and ") .. " window once to include those recipes.") end
  if d.errors then line = line .. "\n" .. color(T.HEX.danger, "Some parts couldn't be read (" .. #d.errors .. "). The rest is fine; tell an officer if this keeps happening.") end
  return line
end

function ns.renderExport(focus)
  local me = ns.me()
  if not me or not me.profile then return end
  local d = ns.merge(me.profile, me.recipes)
  d.t = math.max(me.pt or 0, me.rt or 0)
  export.text = ns.pack(d)
  export.edit:SetText(export.text)
  export.info:SetText("Paste this on " .. color(T.HEX.gold, ns.SITE .. "/characters/" .. safe((ns.selfName:gsub(" ", "-")))) .. " while signed in. It's selected: press " ..
    color(T.HEX.pale, "Ctrl+C") .. ".\nOr let the officers' Perpetua app pick it up: it's saved when you log out or press Save & reload.\n" ..
    (PerpetuaDB.link and color(T.HEX.ok, "Link code " .. safe(PerpetuaDB.link.code) .. " is waiting for the next guild sync.")
      or color(T.HEX.muted, "Not on the site yet? Get a code at " .. ns.SITE .. "/member and type /perpetua link CODE.")) .. "\n\n" .. summary(d))
  local n = 0
  for _ in pairs(ns.session.heard) do n = n + 1 end
  export.status:SetText(string.format("Guild sync: heard from %d guildmates this session  ·  %d updates received", n, ns.session.received))
  if focus then export.edit:SetFocus(); export.edit:HighlightText() end
end

-- ---------- window ----------

-- The sidebar, in groups: the guild, you, and reference pages.
local TABS = {
  { "Guild", buildGuild, renderGuild, group = "Guild" },
  { "Hit List", buildHitList, renderHitList, group = "Guild" }, -- second: a PvP server, the fights come first
  -- Guild chat is the Guild page's Chat view (GuildUI.lua), with "Use as the guild window" on.
  { "Guild Info", function(page) ns.buildGuildInfo(page) end, function() ns.renderGuildInfo() end, group = "Guild", newGuild = true }, -- with the New guild window
  { "Calendar", buildCalendar, renderCalendar, group = "Guild" },
  { "Loot", buildLoot, renderLoot, group = "Guild" },
  { "Character", buildCharacter, renderCharacter, group = "You" },
  { "Export", buildExport, function() ns.renderExport() end, group = "You", noNav = true }, -- opened from the cog menu
  -- Setup is for linking this character to the site: once the site lists it, it leaves the sidebar (still there on
  -- /ppta setup, and while it's the page you're on).
  { "Setup", buildSetup, renderSetup, group = "You", unlinkedOnly = true },
  -- Officers and up only: who's attuned is for planning raids.
  { "Attunements", buildAttunements, renderAttunements, group = "Reference", onlyIf = function() return ns.isOfficer(ns.selfName) end },
  { "Professions", buildProfessions, renderProfessions, group = "Reference" },
  { "Welcome", buildWelcome, renderWelcome, noNav = true }, -- the only page for characters outside the guild
}

-- Sidebar icon and the header's line for each page. The line is left empty where it would only restate the title
-- ("Who can make what" under PROFESSIONS): the header says the page's name and, if the page has them, its numbers.
local NAV = {
  Guild = { "INV_BannerPVP_02", "" },
  ["Hit List"] = { "Ability_DualWield", "Open world and duels" },
  ["Guild Info"] = { "INV_Misc_Note_01", "" },
  Character = { "INV_Chest_Plate16", "" },
  Calendar = { "INV_Misc_PocketWatch_01", "" },
  Attunements = { "INV_Misc_Key_14", "" },
  Professions = { "Trade_BlackSmithing", "" },
  Loot = { "INV_Misc_Bag_10", "" },
  Export = { "INV_Scroll_05", "Your profile for perpetua.gg" },
  Setup = { "INV_Misc_Book_09", "Link your characters to perpetua.gg" },
  Welcome = { "INV_BannerPVP_02", "" },
}

-- The window's top row: the guild's name in gold, the page's line in grey after it, and the page's numbers at the
-- right in one quiet line ("9 online · 124 members"). A page's renderer calls
-- ns.setStats({ { 42, "members" }, { 12, "online", "ok" } }); pages that don't, show none.
local PAGE_X = 14
local W, H = 800, 600 -- the window; the tabs hang below it
local function fitBanner(statsWidth)
  local name = main.bannerFor
  if not name then return end
  local left = 66 + (main.guild:GetStringWidth() or 0) + 8
  main.banner:ClearAllPoints(); main.banner:SetPoint("LEFT", main, "TOPLEFT", left, -41)
  main.banner:Set("", NAV[name][2], nil, W - 20 - left - (statsWidth > 0 and (statsWidth + 16) or 0))
  main.headerUsed = true
end
local function setStats(list)
  local parts = {}
  for _, item in ipairs(list or {}) do
    parts[#parts + 1] = color("ffffff", tostring(item[1] or "")) .. " " .. color(T.HEX.muted, item[2] or "")
  end
  main.statsText:SetText(table.concat(parts, color(T.HEX.muted, "  ·  ")))
  fitBanner(#parts > 0 and (main.statsText:GetStringWidth() or 0) or 0)
  main.statsSet = true
end
function ns.setStats(list) if main then setStats(list) end end
-- The Guild tab's count: guild chat lines since the Chat view was last open.
function ns.setChatUnread(n) if tabs.Guild then tabs.Guild:SetCount(n) end end -- chat lines since you last looked

local TOP = 56 -- title bar and the guild's row; pages start under it

local function build()
  main = CreateFrame("Frame", "PerpetuaFrame", UIParent)
  -- Closed: let go of what only the open window needed.
  main:SetScript("OnHide", function() crafters.index, crafters.byPlayer = nil, nil end)
  main:SetSize(W, H)
  main:SetScale(T.scale())
  main:SetPoint("CENTER", 0, 20)
  -- Ctrl + mouse wheel anywhere on the window (outside the scrolling lists) makes it bigger or smaller.
  main:EnableMouseWheel(true)
  main:SetScript("OnMouseWheel", function(_, delta)
    if IsControlKeyDown() then ns.setScale(T.scale() + (delta > 0 and 0.05 or -0.05), true) end
  end)
  main:SetFrameStrata("HIGH")
  main:SetMovable(true)
  main:EnableMouse(true)
  main:RegisterForDrag("LeftButton")
  main:SetScript("OnDragStart", main.StartMoving)
  main:SetScript("OnDragStop", main.StopMovingOrSizing)
  main:SetClampedToScreen(true)
  T.window(main)
  tinsert(UISpecialFrames, "PerpetuaFrame") -- Escape closes it
  main:Hide()

  -- Title bar: "Perpetua" centred, the cog and the red close button at the right (PortraitFrameTemplate's layout).
  local top = CreateFrame("Frame", nil, main)
  top:SetPoint("TOPLEFT", 4, -4); top:SetPoint("TOPRIGHT", -4, -4); top:SetHeight(22)
  local tbg = T.gradient(top, "BACKGROUND", "VERTICAL", { 0.12, 0.11, 0.09 }, 1, { 0.24, 0.22, 0.19 }, 1); tbg:SetAllPoints()
  local tline = T.fill(top, "BORDER", { 0, 0, 0 }, 1); tline:SetHeight(1); tline:SetPoint("BOTTOMLEFT"); tline:SetPoint("BOTTOMRIGHT")
  local title = T.text(top, "heading", "CENTER"); title:SetPoint("CENTER", 0, 0); title:SetText("Perpetua")
  local close = T.closeButton(top, function() main:Hide() end)
  close:SetPoint("RIGHT", -2, 0)
  local cog = CreateFrame("Button", nil, top)
  cog:SetSize(18, 18); cog:SetPoint("RIGHT", close, "LEFT", -4, 0)
  local cbg = T.gradient(cog, "BACKGROUND", "VERTICAL", { 0.12, 0.11, 0.09 }, 1, { 0.24, 0.22, 0.19 }, 1); cbg:SetAllPoints()
  T.outline(cog, 0, { 0, 0, 0 }, 1)
  cog.icon = cog:CreateTexture(nil, "ARTWORK"); cog.icon:SetPoint("TOPLEFT", 2, -2); cog.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  cog.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01"); cog.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local chl = cog:CreateTexture(nil, "HIGHLIGHT"); chl:SetAllPoints(); chl:SetTexture("Interface\\Buttons\\WHITE8X8"); chl:SetVertexColor(1, 1, 1, 0.15)
  cog:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Settings", T.C.gold[1], T.C.gold[2], T.C.gold[3])
    GameTooltip:AddLine("The guild window, window size, export your profile, save & reload.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cog:SetScript("OnClick", function(self) ns.optionsMenu(self) end)
  main.cog = cog
  -- An update notice, quiet, at the left of the title bar.
  main.update = T.text(top, "muted"); main.update:SetPoint("LEFT", 62, 0)
  main.sync = main.update

  -- The crest in a round portrait at the top left, over the corner, like the game's portrait frames.
  local portrait = CreateFrame("Frame", nil, main)
  portrait:SetSize(58, 58); portrait:SetPoint("TOPLEFT", -8, 10); portrait:SetFrameLevel(top:GetFrameLevel() + 5)
  local ring = portrait:CreateTexture(nil, "BACKGROUND"); ring:SetTexture(MEDIA_DOT); ring:SetAllPoints(); ring:SetVertexColor(0.43, 0.39, 0.31, 1)
  local disc = portrait:CreateTexture(nil, "BORDER"); disc:SetTexture(MEDIA_DOT); disc:SetPoint("TOPLEFT", 3, -3); disc:SetPoint("BOTTOMRIGHT", -3, 3)
  disc:SetVertexColor(0.07, 0.15, 0.31, 1)
  local crest = portrait:CreateTexture(nil, "ARTWORK"); crest:SetTexture(T.CREST); crest:SetPoint("TOPLEFT", 9, -9); crest:SetPoint("BOTTOMRIGHT", -9, 9)

  -- The guild's row: <Perpetua> in gold, the page's line after it, the page's numbers at the right.
  main.guild = T.text(main, "brand"); main.guild:SetPoint("LEFT", main, "TOPLEFT", 66, -41)
  main.banner = T.banner(main)
  main.statsText = T.text(main, "small", "RIGHT"); main.statsText:SetPoint("RIGHT", main, "TOPRIGHT", -18, -41)
  main.status = T.text(main, "muted", "RIGHT"); main.status:SetPoint("BOTTOMRIGHT", -18, 4) -- errors only
  -- Raid night used to show a pennant in the top bar; the Calendar tab's count and diamond say it now.
  main.tonight = CreateFrame("Frame", nil, main); main.tonight:Hide()
  main.tonight.label = T.text(main.tonight, "label"); main.tonight.text = T.text(main.tonight, "small")
  main.tonight.cloth = { SetFill = function() end }
  main.syncDot = T.fill(main, "ARTWORK", T.C.ok, 0); main.syncDot:Hide()

  -- The tabs, under the window.
  local bar = CreateFrame("Frame", nil, main)
  bar:SetPoint("TOPLEFT", main, "BOTTOMLEFT", 12, 1); bar:SetPoint("TOPRIGHT", main, "BOTTOMRIGHT", -12, 1); bar:SetHeight(T.TAB_H + 4)
  main.tabBar = bar
  main.dividers = {}
  for _, t in ipairs(TABS) do
    if not t.noNav then
      local b = T.tabButton(bar, t[1], function()
        -- "Character" is you, not whoever was looked at last from the Guild page.
        if t[1] == "Character" then ns.selected = ns.selfName end
        ns.showTab(t[1])
      end)
      tabs[t[1]] = b
    end
  end
  -- Outside the guild the window shows only this in place of the tabs.
  main.lockedNote = T.text(main, "muted")
  main.lockedNote:SetPoint("BOTTOMLEFT", 18, 10); main.lockedNote:SetPoint("RIGHT", -18, 0)
  main.lockedNote:SetText("Guild sync, the calendar, loot and everything else unlock when you join <" .. ns.GUILD .. ">.")
  main.hrule = T.fill(main, "BORDER", T.C.gold, 0); main.hrule:Hide()

  for _, t in ipairs(TABS) do
    local page = CreateFrame("Frame", nil, main)
    page:SetPoint("TOPLEFT", PAGE_X, -TOP)
    page:SetPoint("BOTTOMRIGHT", -PAGE_X, 12)
    page:Hide()
    pages[t[1]] = page
    t[2](page)
  end
end

-- Pages always start under the guild's row.
local function placePages()
  for _, page in pairs(pages) do page:SetPoint("TOPLEFT", PAGE_X, -TOP) end
end

local renderers = {}
for _, t in ipairs(TABS) do renderers[t[1]] = t[3] end

-- The Calendar button: how many raids this week, and the diamond if you haven't answered one.
local function updateCalendarNav(tabsCalendar)
  if tabsCalendar then
    tabsCalendar:SetCount(ns.upcomingRaids and ns.upcomingRaids() or 0)
    local open = ns.unsignedRaids and ns.unsignedRaids() or {}
    local first = open[1]
    tabsCalendar:SetNeed(first and ((#open == 1 and "You haven't answered " or ("You haven't answered " .. #open .. " raids this week, the first ")) ..
      safe(ns.shortRaidTitle(first.title) or first.instance or "a raid") .. ", " .. date("%a %H:%M", first.t) .. ".") or nil)
  end
end

local lastTab -- where a member was before the window locked (they left the guild)
function ns.showTab(name)
  if not main then build() end
  if name == "Guild Chat" then return ns.showGuildChat() end -- the old tab is the Guild page's Chat view
  if not pages[name] then name = "Guild" end -- a page that no longer exists (old slash commands, saved tabs)
  local locked = ns.locked()
  if locked then name = "Welcome" elseif name == "Welcome" then name = lastTab or (not PerpetuaDB.setupSeen and not ns.linkedOnSite() and "Setup") or "Guild" end
  -- Going anywhere but Setup counts as having seen it: no more "new here?" at login, no landing on Setup.
  if not locked and name ~= "Setup" and name ~= "Welcome" then PerpetuaDB.setupSeen = true end
  if name ~= "Welcome" then lastTab = name end
  current = name
  -- Pages that come with the New guild window go away when it's off.
  local newGuild = ns.newGuildWindow()
  for _, t in ipairs(TABS) do
    if t[1] == name and t.newGuild and not newGuild then name = "Guild" end
    if t[1] == name and t.onlyIf and not t.onlyIf() then name = "Guild" end
  end
  current = name
  for n, page in pairs(pages) do page:SetShown(n == name) end
  -- The tabs, left to right, touching like the game's; no gaps for hidden pages.
  local x = 0
  for _, t in ipairs(TABS) do
    local b = tabs[t[1]]
    if b then
      local shown = not locked and (newGuild or not t.newGuild) and not (t.unlinkedOnly and t[1] ~= name and ns.linkedOnSite())
        and not (t.onlyIf and not t.onlyIf())
      b:SetShown(shown)
      b:SetSelected(t[1] == name)
      if shown then
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", main.tabBar, "TOPLEFT", x, 0)
        x = x + b:GetWidth() + 1
      end
    end
  end
  main.lockedNote:SetShown(locked)
  main.bannerFor = name
  local tabsCalendar = tabs.Calendar
  updateCalendarNav(tabsCalendar)
  fitBanner(0)
  placePages()
  main:Show()
  ns.refreshUI(true)
end

-- The window's size (T.scale). It stays centred where it was, and open pop-ups follow.
function ns.setScale(value, quiet)
  value = math.floor((tonumber(value) or 1) * 20 + 0.5) / 20
  value = math.max(T.SCALE_MIN, math.min(T.SCALE_MAX, value))
  PerpetuaDB.scale = value ~= 1 and value or nil
  if main then
    local x, y = main:GetCenter()
    local before = main:GetScale()
    main:SetScale(value)
    if x and y and before then
      main:ClearAllPoints()
      main:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * before / value, y * before / value)
    end
  end
  for _, name in ipairs({ "PerpetuaDialog", "PerpetuaCopyBox", "PerpetuaNewRaid" }) do
    local f = _G[name]
    if f and f:IsShown() then f:SetScale(value) end
  end
  if not quiet then print("|cffd4af37Perpetua|r: window size " .. math.floor(value * 100 + 0.5) .. "%.") end
end

-- Dark mode (Theme.lua T.DARK). The colours are fixed when frames are built, so it asks to reload.
function ns.setDark(on)
  on = on and true or false
  if on == T.dark() then
    print("|cffd4af37Perpetua|r: dark mode is already " .. (on and "on" or "off") .. ".")
    return
  end
  PerpetuaDB.dark = on or nil
  if InCombatLockdown() then
    print("|cffd4af37Perpetua|r: dark mode " .. (on and "on" or "off") .. ". It shows after your next /reload.")
    return
  end
  local slash = type(SLASH_RELOAD1) == "string" and SLASH_RELOAD1:match("^/%S+$") or "/reload"
  T.dialog({
    title = on and "Dark mode on" or "Dark mode off", accept = "Reload",
    text = "Reload your UI to switch the Perpetua window to " .. (on and "dark mode" or "the royal navy look") .. ". Until then it stays as it is.",
    command = function() return slash end,
  })
end

-- Window size as a slider (the cog's "Window size"): 70% to 150% in steps of 5, the window resizing as it moves.
-- It sits on UIParent where it opened, not on the window, so it stays under the mouse while the window grows.
local sizer
function ns.showSizeSlider(owner)
  if not sizer then
    local f = CreateFrame("Frame", "PerpetuaSizeSlider", UIParent)
    f:SetSize(260, 74)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    T.window(f)
    f.title = T.text(f, "label"); f.title:SetPoint("TOPLEFT", 14, -12); f.title:SetText("Window size")
    f.value = T.text(f, "num", "RIGHT"); f.value:SetPoint("TOPRIGHT", -34, -12)
    f.close = T.closeButton(f, function() f:Hide() end); f.close:SetPoint("TOPRIGHT", -6, -6)
    local sl = CreateFrame("Slider", nil, f)
    sl:SetOrientation("HORIZONTAL")
    sl:SetSize(200, 16)
    sl:SetPoint("BOTTOMLEFT", 14, 16); sl:SetPoint("BOTTOMRIGHT", -46, 16)
    sl:SetMinMaxValues(T.SCALE_MIN, T.SCALE_MAX)
    sl:SetValueStep(0.05)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:EnableMouseWheel(true)
    local track = T.fill(sl, "BACKGROUND", { 0, 0, 0 }, 0.8); track:SetHeight(6)
    track:SetPoint("LEFT"); track:SetPoint("RIGHT")
    T.outline(sl, 5, { 0.36, 0.33, 0.27 }, 1)
    -- The handle: a small gold block (drawn, so it doesn't hang on a Blizzard texture this client may not have).
    local thumb = T.fill(sl, "OVERLAY", T.C.gold, 1)
    thumb:SetSize(10, 18)
    sl:SetThumbTexture(thumb)
    sl:SetScript("OnValueChanged", function(self, v)
      v = math.floor(v * 20 + 0.5) / 20
      f.value:SetText(math.floor(v * 100 + 0.5) .. "%")
      if math.abs(v - T.scale()) > 0.001 then ns.setScale(v, true) end
    end)
    sl:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + (delta > 0 and 0.05 or -0.05)) end)
    f.slider = sl
    f.reset = T.button(f, "100%", 30, function() sl:SetValue(1) end, "tab")
    f.reset:SetSize(34, 18); f.reset:SetPoint("LEFT", sl, "RIGHT", 6, 0)
    T.escapeCloses(f)
    sizer = f
  end
  sizer:ClearAllPoints()
  local x, y = owner and owner:GetCenter()
  local s = owner and ((owner:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)) or 1
  if x and y then sizer:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", x * s + 12, y * s - 16) else sizer:SetPoint("CENTER") end
  sizer.slider:SetValue(T.scale())
  sizer.value:SetText(math.floor(T.scale() * 100 + 0.5) .. "%")
  sizer:Show()
end
ns.sizeSliderForTest = function() return sizer end

-- The cog's menu in the top bar: the window's settings, in one place (they're also in Options > AddOns > Perpetua
-- and on /ppta).
function ns.optionsMenu(owner)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Perpetua " .. ns.VERSION)
    local gw = root:CreateCheckbox("Use as the guild window", function() return ns.newGuildWindow() end,
      function() ns.setNewGuildWindow(not ns.newGuildWindow()) end)
    if gw.SetTooltip then
      gw:SetTooltip(function(tooltip)
        tooltip:AddLine("The guild key (J) and the menu bar's guild button open this window, with the officer tools (ranks, notes, invites), guild chat on the Guild page and the Guild Info tab. Hold Shift for Blizzard's.", 1, 1, 1, true)
      end)
    end
    root:CreateButton("Window size: " .. math.floor(T.scale() * 100 + 0.5) .. "%", function() ns.showSizeSlider(owner) end)
    root:CreateDivider()
    root:CreateButton("Export my profile", function() ns.showTab("Export") end)
    root:CreateButton("perpetua.gg address", function() T.copyBox("perpetua.gg", "https://" .. ns.SITE) end)
    root:CreateDivider()
    root:CreateButton("Save & reload", function() ns.saveAndReload() end)
  end)
end

-- WoW only writes saved variables on logout or a UI reload, so "saving" for the Perpetua app means reloading.
-- Asked first (it closes everything for a few seconds), and not in combat.
-- The game refuses ReloadUI from addon code ("Interface action failed because of an AddOn", seen in 2.16 testing),
-- so the Reload button is a secure click that runs Blizzard's own /reload, like the guild buttons
-- (GuildTakeover.lua). Your profile is read when the dialog opens: after the click there's no time left.
function ns.saveAndReload()
  if InCombatLockdown() then
    print("|cffd4af37Perpetua|r: Save & reload waits until you're out of combat.")
    return
  end
  ns.refreshSelf(true)
  local slash = type(SLASH_RELOAD1) == "string" and SLASH_RELOAD1:match("^/%S+$") or "/reload"
  T.dialog({
    title = "Save & reload", accept = "Reload",
    text = "Reloads your UI so WoW saves your profile and the guild's data for the Perpetua app, and loads the newest raid calendar. It takes a few seconds.",
    command = function() return slash end,
  })
end

local pendingRefresh = false
function ns.refreshUI(now)
  if not (main and main:IsShown() and current) then return end
  if not now then
    -- Sync can deliver many updates in a row: redraw at most once a second.
    if pendingRefresh then return end
    pendingRefresh = true
    C_Timer.After(1, function() pendingRefresh = false; ns.refreshUI(true) end)
    return
  end
  -- Joined or left the guild while the window was open, or the New guild window was switched.
  if ns.locked() ~= (current == "Welcome") then ns.showTab(current) return end
  if main.newGuildShown ~= ns.newGuildWindow() then main.newGuildShown = ns.newGuildWindow(); ns.showTab(current) return end
  -- The site's list arrived (or changed) with the calendar: Setup comes or goes from the sidebar.
  if main.linkedShown ~= ns.linkedOnSite() then main.linkedShown = ns.linkedOnSite(); ns.showTab(current) return end
  main.guild:SetText(current ~= "Welcome" and ns.guildName() and ("<" .. safe(ns.guildName()) .. ">") or "")
  local tr = nil -- the raid-night pennant is gone (the Calendar tab says it)
  if tr then
    local e = tr.e
    local parts = { safe(ns.shortRaidTitle(e.title) or e.instance or "Raid"), date("%H:%M", e.t), tr.coming .. "/" .. (e.size or 40) }
    if tr.Tank == 0 then parts[#parts + 1] = T.state("need", "no tanks") elseif tr.Healer == 0 then parts[#parts + 1] = T.state("need", "no healers") end
    parts[#parts + 1] = tr.mine and T.state(STATUS_STATE[tr.mine] or "out", STATUS_TEXT[tr.mine] or tr.mine) or color(T.HEX.warm, "sign up")
    main.tonight.text:SetText(table.concat(parts, color(T.HEX.muted, "  ·  ")))
    main.tonight.id = e.id
    main.tonight:SetWidth(math.min(460, 10 + (main.tonight.label:GetStringWidth() or 0) + 10 + (main.tonight.text:GetStringWidth() or 0) + 22))
  end
  main.status:SetText("")
  local heard = 0
  for _ in pairs(ns.session.heard) do heard = heard + 1 end
  local update = not ns.locked() and ns.updateAvailable()
  main.sync:SetText(update and color(T.HEX.warm, "Update available: " .. safe(update)) or "")
  main.sync:SetShown(not ns.locked()); main.syncDot:SetShown(not ns.locked() and not update)
  main.syncDot:SetVertexColor(heard > 0 and 0.561 or 0.639, heard > 0 and 0.820 or 0.675, heard > 0 and 0.541 or 0.788, 1)
  updateCalendarNav(tabs.Calendar)
  main.statsSet = false
  fitBanner(0)
  local ok, err = pcall(renderers[current])
  if not main.statsSet then setStats(nil) end
  placePages()
  if not ok then main.status:SetText(color(T.HEX.danger, safe(tostring(err):sub(1, 120)))) end
end
ns.fire = function() ns.refreshUI() end
function ns.currentTabForTest() return current end -- for the test harness
ns.uiForTest = { char = char, cal = cal, tabs = tabs, hl = hl, crafters = crafters, att = att, loot = loot }

function ns.toggle(tab)
  if main and main:IsShown() and (not tab or tab == current) then main:Hide() return end
  -- The first time, the setup page; after that wherever they left off.
  ns.showTab(tab or current or (not PerpetuaDB.setupSeen and "Setup") or "Guild")
end
