-- The look: like a frame Blizzard shipped (the "Blizzard-native" direction, 2026-12; mock-up in
-- tools/mockups/blizzard-native). The game's own font (Friz Quadrata), gold labels and white data, a dark panel with a
-- metal trim, red panel buttons, inset lists, blue for the selected row like the quest log, tabs under the window.
-- Everything is drawn with plain textures (WHITE8X8 fills), so it looks the same in the simulator and doesn't depend
-- on Blizzard's frame templates. Cinzel and Cormorant are no longer used (still in Media/Fonts for now).
local _, ns = ...
local T = {}
ns.T = T

local MEDIA = "Interface\\AddOns\\Perpetua\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
T.CREST = MEDIA .. "crest"

-- perpetua.css :root
-- The game's colours: gold is NORMAL_FONT_COLOR, text is HIGHLIGHT_FONT_COLOR, the greys are the disabled/secondary
-- ones. The "navy" names are kept from the old theme so every caller still works; they are the panel's dark browns now.
local C = {
  gold = { 1, 0.82, 0 }, pale = { 1, 1, 1 }, warm = { 1, 0.82, 0 },
  navy = { 0.086, 0.078, 0.067 }, midnight = { 0.055, 0.050, 0.043 }, royal = { 0.141, 0.129, 0.114 },
  royalLight = { 0.165, 0.150, 0.130 }, ink = { 0.020, 0.018, 0.016 }, dim = { 0.50, 0.50, 0.50 },
  text = { 1, 1, 1 }, muted = { 0.62, 0.62, 0.62 },
  ok = { 0.10, 1, 0.10 },
  raids = { 0.85, 0.13, 0.08 }, -- red: the game's button red, for what needs attention
  sel = { 0.31, 0.55, 1 }, -- the quest log's selection blue
  trimLight = { 0.54, 0.50, 0.42 }, trimDark = { 0.16, 0.14, 0.12 },
  btnTop = { 0.61, 0.11, 0.06 }, btnBottom = { 0.31, 0.04, 0.02 },
}
T.C = C

-- Dark mode (Options > AddOns > Perpetua, /ppta dark): a shadowier window, after BetterBlizzFrames' dark look. The
-- navy fields turn to warm charcoal, the gold to a muted brass (borders, headings, buttons), the bright status and
-- text colours step down, and class and item quality colours are drawn at CLASS_DIM (Data.lua). The colours are swapped inside the
-- same tables at ADDON_LOADED, before any of our frames exist, so everything built from C picks them up; switching
-- takes a /reload.
T.DARK = {
  navy = { 0.067, 0.063, 0.071 }, midnight = { 0.043, 0.041, 0.047 }, royal = { 0.102, 0.098, 0.110 },
  royalLight = { 0.149, 0.141, 0.157 }, ink = { 0.020, 0.020, 0.024 },
  gold = { 0.620, 0.510, 0.200 }, pale = { 0.780, 0.690, 0.470 }, warm = { 0.720, 0.620, 0.380 },
  text = { 0.840, 0.810, 0.720 }, muted = { 0.560, 0.570, 0.620 }, dim = { 0.420, 0.430, 0.480 },
  ok = { 0.450, 0.660, 0.440 }, raids = { 0.600, 0.270, 0.220 },
}
T.DARK_HEX = { danger = "c76a5e" } -- text-only colours with no C entry
-- 0.86, not lower: dim enough to sit in the charcoal, bright enough that priest purple and shaman blue names stay
-- readable (they fell under 3:1 at 0.78).
T.CLASS_DIM = 0.86
-- "rrggbb" at k (default CLASS_DIM) of its brightness.
function T.dimHex(hex, k)
  k = k or T.CLASS_DIM
  return string.format("%02x%02x%02x", math.floor(tonumber(hex:sub(1, 2), 16) * k + 0.5),
    math.floor(tonumber(hex:sub(3, 4), 16) * k + 0.5), math.floor(tonumber(hex:sub(5, 6), 16) * k + 0.5))
end
-- Dark mode belonged to the navy look; the Blizzard-native look is already dark, so it's off for good.
function T.dark() return false end
function T.applyDark()
  if not T.dark() then return end
  for k, v in pairs(T.DARK) do
    C[k][1], C[k][2], C[k][3] = v[1], v[2], v[3]
    if T.HEX[k] then T.HEX[k] = string.format("%02x%02x%02x", math.floor(v[1] * 255 + 0.5), math.floor(v[2] * 255 + 0.5), math.floor(v[3] * 255 + 0.5)) end
  end
  for k, v in pairs(T.DARK_HEX) do T.HEX[k] = v end
  -- Item quality and resistance colours step down like the class colours.
  for q, hex in pairs(ns.QUALITY or {}) do ns.QUALITY[q] = T.dimHex(hex) end
  for _, k in ipairs({ "fire", "nature", "frost", "shadow", "arcane" }) do T.HEX[k] = T.dimHex(T.HEX[k]) end
  -- The fonts took their colour when Theme.lua loaded; give them the new one.
  for _, f in pairs(T.fonts) do
    local c = f.perpetuaColor
    if c then f:SetTextColor(c[1], c[2], c[3]) end
  end
end
T.HEX = { gold = "ffd100", pale = "ffffff", warm = "ffd100", text = "ffffff", muted = "9d9d9d", ok = "19ff19", danger = "ff4040", dim = "808080", raids = "ff2020",
  fire = "ff7a45", nature = "7fd46a", frost = "6fc8ff", shadow = "b28cff", arcane = "f0d8ff" } -- resistances

local FRIZ = "Fonts\\FRIZQT__.TTF"
local function font(name, file, size, color, fallback)
  local f = CreateFont(name)
  if f:SetFont(file or FRIZ, size, "") == false and fallback then f:CopyFontObject(fallback) end
  f:SetTextColor(color[1], color[2], color[3])
  f.perpetuaColor = color -- a C entry: dark mode recolours from it (T.applyDark)
  f:SetShadowColor(0, 0, 0, 0.85)
  f:SetShadowOffset(1, -1)
  return f
end

-- Everything in the game's font, Friz Quadrata (nil file = FRIZ), at the sizes Blizzard's frames use: gold for labels
-- and headings, white for data, grey for what's secondary.
T.fonts = {
  title   = font("PerpetuaFontTitle", nil, 16, C.gold, GameFontNormalLarge),
  heading = font("PerpetuaFontHeading", nil, 13, C.gold, GameFontNormal),
  label   = font("PerpetuaFontLabel", nil, 11, C.gold, GameFontNormalSmall),
  button  = font("PerpetuaFontButton", nil, 12, C.gold, GameFontNormal),
  name    = font("PerpetuaFontName", nil, 16, C.text, GameFontNormalLarge),
  body    = font("PerpetuaFontBody", nil, 12, C.text, GameFontHighlight),
  small   = font("PerpetuaFontSmall", nil, 12, C.text, GameFontHighlightSmall),
  muted   = font("PerpetuaFontMuted", nil, 12, C.muted, GameFontDisableSmall),
  tagline = font("PerpetuaFontTagline", nil, 12, C.gold, GameFontNormalSmall),
  close   = font("PerpetuaFontClose", nil, 14, C.text, GameFontNormalLarge),
  brand   = font("PerpetuaFontBrand", nil, 14, C.gold, GameFontNormalLarge),
  page    = font("PerpetuaFontPage", nil, 14, C.gold, GameFontNormalLarge),
  nav     = font("PerpetuaFontNav", nil, 12, C.gold, GameFontNormal),
  group   = font("PerpetuaFontGroup", nil, 10, C.dim, GameFontNormalSmall),
  stat    = font("PerpetuaFontStat", nil, 18, C.pale, GameFontNormalLarge),
  hero    = font("PerpetuaFontHero", nil, 20, C.text, GameFontNormalLarge),
  badge   = font("PerpetuaFontBadge", nil, 11, C.muted, GameFontNormalSmall),
  badgeValue = font("PerpetuaFontBadgeValue", nil, 12, C.pale, GameFontNormalSmall),
  lvl     = font("PerpetuaFontLevel", nil, 11, C.pale, GameFontNormalSmall),
  btnText = font("PerpetuaFontBtnText", nil, 12, C.gold, GameFontNormal),
  surname = font("PerpetuaFontSurname", nil, 13, C.muted, GameFontDisable),
  num     = font("PerpetuaFontNum", nil, 12, C.text, GameFontHighlightSmall),
  statNum = font("PerpetuaFontStatNum", nil, 12, C.pale, GameFontNormal),
}

function T.hex(key, s) return "|cff" .. (T.HEX[key] or key) .. s .. "|r" end

-- How faded something greyed out is: still readable (about 3.4:1 for gold on navy), clearly not active.
T.DISABLED_ALPHA = 0.55

-- The window's size setting (Options > AddOns > Perpetua, /ppta scale, Ctrl + mouse wheel on the window): the
-- Perpetua window and its pop-ups are drawn at this scale. 1 = as designed.
T.SCALE_MIN, T.SCALE_MAX = 0.7, 1.5
function T.scale()
  local s = tonumber(PerpetuaDB and PerpetuaDB.scale) or 1
  return math.max(T.SCALE_MIN, math.min(T.SCALE_MAX, s))
end

function T.text(parent, fontKey, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject(T.fonts[fontKey or "body"])
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

function T.fill(frame, layer, color, alpha)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetTexture(WHITE)
  t:SetVertexColor(color[1], color[2], color[3], alpha or 1)
  return t
end

-- A texture that fades from color c1/alpha a1 to c2/alpha a2, "VERTICAL" (bottom to top) or "HORIZONTAL" (left to right).
function T.gradient(frame, layer, orientation, c1, a1, c2, a2)
  local t = T.fill(frame, layer, { 1, 1, 1 }, 1)
  if not pcall(t.SetGradient, t, orientation, CreateColor(c1[1], c1[2], c1[3], a1), CreateColor(c2[1], c2[2], c2[3], a2)) then
    t:SetVertexColor(c2[1], c2[2], c2[3], (a1 + a2) / 2)
  end
  return t
end

-- A 1px rectangle `inset` pixels inside frame. Returns an object with SetAlpha / SetColor for all four sides.
function T.outline(frame, inset, color, alpha, layer)
  inset = inset or 0
  local sides = {}
  for i = 1, 4 do sides[i] = T.fill(frame, layer or "BORDER", color or C.gold, alpha) end
  local top, bottom, left, right = sides[1], sides[2], sides[3], sides[4]
  top:SetPoint("TOPLEFT", inset, -inset); top:SetPoint("TOPRIGHT", -inset, -inset); top:SetHeight(1)
  bottom:SetPoint("BOTTOMLEFT", inset, inset); bottom:SetPoint("BOTTOMRIGHT", -inset, inset); bottom:SetHeight(1)
  left:SetPoint("TOPLEFT", inset, -inset); left:SetPoint("BOTTOMLEFT", inset, inset); left:SetWidth(1)
  right:SetPoint("TOPRIGHT", -inset, -inset); right:SetPoint("BOTTOMRIGHT", -inset, inset); right:SetWidth(1)
  return {
    SetAlpha = function(_, a) for _, s in ipairs(sides) do s:SetAlpha(a) end end,
    SetColor = function(_, c, a) for _, s in ipairs(sides) do s:SetVertexColor(c[1], c[2], c[3], a or 1) end end,
  }
end

-- A bevelled edge `w` px wide: light along the top and left, dark along the bottom and right, like the metal trim
-- on Blizzard's frames.
local function bevel(frame, w, light, dark, layer)
  local sides = {}
  local function side(c, a) local t = T.fill(frame, layer or "BORDER", c, a or 1); sides[#sides + 1] = t; return t end
  local top, left, bottom, right = side(light), side(light), side(dark), side(dark)
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(w)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(w)
  bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(w)
  right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(w)
  return sides
end
T.bevel = bevel

-- The window: a dark panel with a 3px metal trim and a black line inside it.
function T.window(frame)
  local base = T.gradient(frame, "BACKGROUND", "VERTICAL", C.midnight, 0.97, C.royal, 0.97)
  base:SetAllPoints()
  bevel(frame, 3, C.trimLight, C.trimDark)
  T.outline(frame, 3, { 0, 0, 0 }, 1)
  T.outline(frame, -1, { 0, 0, 0 }, 1)
end

-- An inset (InsetFrameTemplate): a darker well for lists and panels, its edge shaded the other way round.
function T.inset(frame)
  local bg = T.fill(frame, "BACKGROUND", { 0, 0, 0 }, 0.5); bg:SetAllPoints()
  bevel(frame, 1, { 0, 0, 0 }, { 0.30, 0.28, 0.24 })
end

-- A label and a value ("Level 20"): grey word, white value, no box. b:Set(label, value, gold) sizes it.
function T.badge(parent)
  local b = CreateFrame("Frame", nil, parent)
  b:SetHeight(18)
  b.label = T.text(b, "badge"); b.label:SetPoint("LEFT", 0, 0)
  b.value = T.text(b, "badgeValue"); b.value:SetPoint("LEFT", b.label, "RIGHT", 4, 0)
  b.edge = { SetColor = function() end, SetAlpha = function() end }
  function b:Set(label, value, gold)
    self.label:SetText(label or "")
    self.value:SetText(value and tostring(value) or "")
    self.value:ClearAllPoints()
    if label and label ~= "" then self.value:SetPoint("LEFT", self.label, "RIGHT", 4, 0) else self.value:SetPoint("LEFT", 0, 0) end
    local c = gold and C.gold or C.pale
    self.value:SetTextColor(c[1], c[2], c[3])
    local w = (label and label ~= "" and (self.label:GetStringWidth() + 4) or 0) + (self.value:GetStringWidth() or 0) + 4
    self:SetWidth(math.max(12, w))
  end
  return b
end

-- A rank in the guild list: plain text, white for officers, grey otherwise.
function T.pill(parent, maxWidth)
  local p = CreateFrame("Frame", nil, parent)
  p:SetHeight(17)
  p.edge = { SetColor = function() end, SetAlpha = function() end }
  p.text = T.text(p, "small"); p.text:SetPoint("LEFT", 0, 0); p.text:SetPoint("RIGHT", 0, 0)
  function p:Set(text, gold)
    self.text:SetText(text or "")
    local c = gold and C.pale or C.muted
    self.text:SetTextColor(c[1], c[2], c[3])
    local w = math.max(20, (self.text:GetStringWidth() or 0) + 4)
    if maxWidth then w = math.min(w, maxWidth) end
    self:SetWidth(w)
  end
  return p
end

-- A thin progress bar with a gold fill (professions, reputation). m:SetValue(fraction).
function T.meter(parent)
  local m = CreateFrame("Frame", nil, parent)
  m:SetHeight(6)
  local track = T.fill(m, "BACKGROUND", { 0, 0, 0 }, 0.6); track:SetAllPoints()
  m.fill = T.gradient(m, "ARTWORK", "VERTICAL", { 0.55, 0.40, 0 }, 1, C.gold, 1)
  m.fill:SetPoint("TOPLEFT"); m.fill:SetPoint("BOTTOMLEFT")
  function m:SetValue(f)
    f = math.max(0, math.min(1, f or 0))
    self.fill:SetShown(f > 0)
    self.fill:SetWidth(math.max(1, (self:GetWidth() or 0) * f))
    self.frac = f
  end
  m:SetScript("OnSizeChanged", function(self) if self.frac then self:SetValue(self.frac) end end)
  return m
end

-- A game icon cropped of its baked-in border, with a thin gold edge. Returns the texture.
function T.icon(parent, path, size)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(size, size)
  local tex = holder:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", 1, -1); tex:SetPoint("BOTTOMRIGHT", -1, 1)
  tex:SetTexture(path)
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  holder.edge = T.outline(holder, 0, { 0, 0, 0 }, 1, "OVERLAY")
  holder.tex = tex
  return holder
end


-- Corner marks belonged to the old look; the selected row is the blue bar now (List in UI.lua). Kept as a no-op so
-- callers don't change.
function T.corners()
  return { parts = {}, SetShown = function() end }
end

-- The site's pennant cut (The Standard, docs/design.md §3) for horizontal shapes: a flat fill whose right edge has
-- a notch `depth` px deep, like the section banners. Drawn as a body plus two triangles (Media/notch). Returns an
-- object: :SetFill(cTop, aTop, cBot, aBot) fades top to bottom (cBot omitted = flat), :SetShown(on).
-- The textures belong to `frame`; `area` (default frame) is the rectangle they fill, so a shape inset in a button
-- stays on the button's own layers, under its text.
local NOTCH = MEDIA .. "notch"
function T.notched(frame, layer, depth, area)
  area = area or frame
  local body = frame:CreateTexture(nil, layer); body:SetTexture(WHITE)
  body:SetPoint("TOPLEFT", area); body:SetPoint("BOTTOMRIGHT", area, -depth, 0)
  local top = frame:CreateTexture(nil, layer); top:SetTexture(NOTCH)
  top:SetPoint("TOPLEFT", body, "TOPRIGHT"); top:SetPoint("BOTTOMLEFT", body, "RIGHT"); top:SetWidth(depth)
  local bot = frame:CreateTexture(nil, layer); bot:SetTexture(NOTCH); bot:SetTexCoord(0, 1, 1, 0)
  bot:SetPoint("TOPLEFT", body, "RIGHT"); bot:SetPoint("BOTTOMLEFT", body, "BOTTOMRIGHT"); bot:SetWidth(depth)
  local parts = { body, top, bot }
  local function grad(t, c1, a1, c2, a2) -- c1 at the top
    t:SetVertexColor(1, 1, 1, 1)
    if not pcall(t.SetGradient, t, "VERTICAL", CreateColor(c2[1], c2[2], c2[3], a2), CreateColor(c1[1], c1[2], c1[3], a1)) then
      t:SetVertexColor(c1[1], c1[2], c1[3], (a1 + a2) / 2)
    end
  end
  return {
    parts = parts,
    SetFill = function(_, c1, a1, c2, a2)
      if not c2 then
        for _, t in ipairs(parts) do pcall(t.SetGradient, t, "VERTICAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1)); t:SetVertexColor(c1[1], c1[2], c1[3], a1 or 1) end
        return
      end
      local mid = { (c1[1] + c2[1]) / 2, (c1[2] + c2[2]) / 2, (c1[3] + c2[3]) / 2 }
      grad(body, c1, a1, c2, a2)
      grad(top, c1, a1, mid, (a1 + a2) / 2)
      grad(bot, mid, (a1 + a2) / 2, c2, a2)
    end,
    SetShown = function(_, on) for _, t in ipairs(parts) do t:SetShown(on) end end,
  }
end

-- A page tab under the window (CharacterFrameTabTemplate): dark with lit edges, the page you're on taller, lighter
-- and with a white name. A red bubble counts things (raids this week); a small red diamond means something waits
-- for you. Same API as before: SetCount, SetNeed, SetSelected.
T.TAB_H = 30
function T.tabButton(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(T.TAB_H)
  b.body = T.gradient(b, "BACKGROUND", "VERTICAL", C.ink, 1, C.royal, 1); b.body:SetAllPoints()
  b.trim = bevel(b, 1, C.trimLight, C.trimDark)
  T.outline(b, -1, { 0, 0, 0 }, 1)
  b.label = T.text(b, "nav", "CENTER")
  b.label:SetPoint("LEFT", 12, 1)
  b.label:SetText(label)
  local wash = T.fill(b, "BORDER", C.gold, 0.08); wash:SetAllPoints(); wash:Hide()
  b.under = T.fill(b, "ARTWORK", C.gold, 0); b.under:SetHeight(1); b.under:SetPoint("BOTTOMLEFT"); b.under:SetPoint("BOTTOMRIGHT"); b.under:Hide()
  b.count = CreateFrame("Frame", nil, b)
  b.count:SetSize(16, 14); b.count:SetPoint("LEFT", b.label, "RIGHT", 5, 0)
  b.count.bg = T.fill(b.count, "BACKGROUND", { 0.71, 0.11, 0.05 }, 1); b.count.bg:SetAllPoints()
  b.count.text = T.text(b.count, "num", "CENTER"); b.count.text:SetPoint("CENTER", 0, 0)
  b.count:Hide()
  b.need = b:CreateTexture(nil, "OVERLAY"); b.need:SetTexture(MEDIA .. "diamond"); b.need:SetSize(8, 8)
  b.need:SetVertexColor(C.raids[1], C.raids[2], C.raids[3], 1); b.need:Hide()
  local function size(self)
    local w = (self.label:GetStringWidth() or 0) + 24
    self.need:ClearAllPoints()
    if self.count:IsShown() then w = w + 5 + self.count:GetWidth() end
    if self.need:IsShown() then
      self.need:SetPoint("LEFT", self.count:IsShown() and self.count or self.label, "RIGHT", 5, 0)
      w = w + 13
    end
    self:SetWidth(math.floor(w + 0.5))
  end
  function b:SetCount(n)
    self.count:SetShown((n or 0) > 0)
    self.count.text:SetText(n and tostring(n) or "")
    self.count:SetWidth(math.max(16, (self.count.text:GetStringWidth() or 0) + 8))
    size(self)
  end
  function b:SetNeed(text) self.needText = text; self.need:SetShown(text ~= nil); size(self) end
  function b:SetSelected(on)
    self.selected = on
    self:SetHeight(on and T.TAB_H + 3 or T.TAB_H)
    local top = on and C.royalLight or C.royal
    pcall(self.body.SetGradient, self.body, "VERTICAL", CreateColor(C.ink[1], C.ink[2], C.ink[3], 1), CreateColor(top[1], top[2], top[3], 1))
    local c = on and C.pale or C.gold
    self.label:SetTextColor(c[1], c[2], c[3], 1)
  end
  b:SetScript("OnEnter", function(self)
    if not self.selected then wash:Show() end
    if self.needText then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(self.needText, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() wash:Hide(); GameTooltip:Hide() end)
  b:SetSelected(false)
  size(b)
  b:SetScript("OnClick", onClick)
  return b
end

-- A small tab on top of a page's content (PanelTopTabButtonTemplate): for views inside a page (Open world / Duels,
-- Gear / Talents). b:SetSelected(on).
function T.subTab(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(24)
  b.body = T.gradient(b, "BACKGROUND", "VERTICAL", C.ink, 1, C.royal, 1); b.body:SetAllPoints()
  bevel(b, 1, C.trimLight, C.trimDark)
  T.outline(b, -1, { 0, 0, 0 }, 1)
  b.label = T.text(b, "button", "CENTER"); b.label:SetPoint("CENTER", 0, 0); b.label:SetText(label)
  b:SetWidth(math.max(60, (b.label:GetStringWidth() or 40) + 28))
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(WHITE); hl:SetVertexColor(1, 0.82, 0, 0.08)
  function b:SetSelected(on)
    self.selected = on
    local top = on and C.royalLight or C.royal
    pcall(self.body.SetGradient, self.body, "VERTICAL", CreateColor(C.ink[1], C.ink[2], C.ink[3], 1), CreateColor(top[1], top[2], top[3], 1))
    local c = on and C.pale or C.gold
    self.label:SetTextColor(c[1], c[2], c[3])
  end
  b:SetSelected(false)
  b:SetScript("OnClick", onClick)
  return b
end

-- The page header line (grey, after the guild's name in the window's top row). banner:Set(title, line, tint,
-- maxWidth): title is shown in gold before the line when given.
function T.banner(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(18)
  f.title = T.text(f, "heading"); f.title:SetPoint("LEFT", 0, 0)
  f.edge = T.fill(f, "BORDER", C.gold, 0); f.edge:Hide()
  f.line = T.text(f, "muted"); f.line:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
  function f:Set(title, line, tint, maxWidth)
    self.title:SetText(title or "")
    local none = (title or "") == ""
    self.line:ClearAllPoints()
    if none then self.line:SetPoint("LEFT", 0, 0) else self.line:SetPoint("LEFT", self.title, "RIGHT", 8, 0) end
    self.line:SetText(line or "")
    self.line:SetWidth(0)
    local tw = none and 0 or ((self.title:GetStringWidth() or 0) + 8)
    local w = tw + (self.line:GetStringWidth() or 0) + 1
    if maxWidth and w > maxWidth then w = maxWidth; self.line:SetWidth(math.max(1, maxWidth - tw)) end
    self:SetWidth(math.max(60, w))
  end
  return f
end

-- States the way the site shows them (docs/design.md §5): a glyph and a word, never colour alone.
-- T.state("ok" | "wait" | "out" | "need", word)
local STATE = {
  ok = { "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14:0:0|t", T.HEX.ok },
  wait = { "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14:0:0|t", T.HEX.pale },
  out = { "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14:14:0:0|t", T.HEX.muted },
  need = { "|T" .. MEDIA .. "diamond:11:11:0:0:32:32:0:32:0:32:192:80:63|t", T.HEX.raids },
}
function T.glyph(kind) return (STATE[kind] or STATE.out)[1] end
function T.state(kind, word)
  local st = STATE[kind] or STATE.out
  return st[1] .. " |cff" .. st[2] .. word .. "|r"
end

-- Icons inside text: a class crest or an item's icon, as a |T...|t escape.
function T.classIcon(classFile, size)
  local c = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
  if not c then return "" end
  size = size or 16
  return string.format("|TInterface\\WorldStateFrame\\ICONS-CLASSES:%d:%d:0:0:256:256:%d:%d:%d:%d|t ", size, size,
    c[1] * 256 + 4, c[2] * 256 - 4, c[3] * 256 + 4, c[4] * 256 - 4)
end

function T.itemIcon(itemID, size)
  local icon = itemID and (ns.try(C_Item and C_Item.GetItemIconByID, itemID) or ns.try(GetItemIcon, itemID))
  if not icon then return "" end
  size = size or 16
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", tostring(icon), size, size)
end

-- A card: an inset well (the old gold-bracketed card).
function T.card(frame) T.inset(frame) end

-- A plain divider line.
function T.rule(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(10)
  local line = T.fill(f, "ARTWORK", { 1, 0.92, 0.78 }, 0.12)
  line:SetHeight(1); line:SetPoint("LEFT"); line:SetPoint("RIGHT")
  return f
end

-- Buttons like the site's .cta: "solid" (gold, navy text) or "tab" (gold outline, solid when selected).
-- Buttons. kind says what the button is:
--   nil       the main action of its area (one per area: + Invite, Whisper, Link): solid gold
--   "tab"     a secondary action (Guild Control, Open on the site): text that fills on hover; SetSelected(true)
--             turns it solid, for one of a set
--   "seg"     one of a set of choices side by side (Guild / Officer, Coming / Tentative): dark segments
--             T.segGap() apart, so the set reads as one track, the chosen one gold
--   "danger"  removes or leaves something (Remove, Leave guild, Disband): crimson text
-- Labels are as written, not capitals: one solid action per area, the rest quiet, so the main thing stands out.
function T.segGap() return 2 end

function T.button(parent, label, width, onClick, kind)
  -- Every kind is the game's red panel button now (UIPanelButtonTemplate): gold label, darker and gold-edged when
  -- pressed/selected. "danger" keeps the same button: the words say what it does.
  local b = CreateFrame("Button", nil, parent)
  b.kind = kind
  b:SetSize(width or 120, 22)
  b.bg = T.gradient(b, "BACKGROUND", "VERTICAL", C.btnBottom, 1, C.btnTop, 1)
  b.bg:SetAllPoints()
  b.shine = T.fill(b, "BORDER", { 1, 0.75, 0.6 }, 0.30); b.shine:SetHeight(1)
  b.shine:SetPoint("TOPLEFT", 1, -1); b.shine:SetPoint("TOPRIGHT", -1, -1)
  T.outline(b, 0, { 0.16, 0.02, 0.01 }, 1)
  b.edge = T.outline(b, -1, C.gold, 0, "BACKGROUND")
  b.label = T.text(b, "btnText", "CENTER")
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetText(label)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetTexture(WHITE)
  hl:SetVertexColor(1, 0.6, 0.4, 0.15)
  b.hl = hl
  function b:SetSelected(on)
    self.selected = on
    local top, bottom = C.btnTop, C.btnBottom
    if on then top, bottom = { 0.31, 0.04, 0.02 }, { 0.43, 0.06, 0.03 } end
    pcall(self.bg.SetGradient, self.bg, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], 1), CreateColor(top[1], top[2], top[3], 1))
    self.shine:SetShown(not on)
    self.edge:SetColor(C.gold, on and 0.6 or 0)
    local c = on and C.pale or C.gold
    self.label:SetTextColor(c[1], c[2], c[3])
  end
  b:SetSelected(false)
  function b:SetLabel(text) self.label:SetText(text) end
  b:SetScript("OnClick", onClick)
  -- Greyed out and unclickable when there's nothing it can do; why goes in the tooltip (optional).
  function b:SetUsable(on, why)
    on = on and true or false
    self:SetEnabled(on)
    self:SetAlpha(on and 1 or T.DISABLED_ALPHA)
    self.why = not on and why or nil
  end
  b:HookScript("OnEnter", function(self)
    if not self.why then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.why, 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function(self) if self.why then GameTooltip:Hide() end end)
  return b
end

-- On/off: a Blizzard-style checkbox (a dark box with a gold mark when on). onChange(on) gets the state a click asks
-- for; the caller saves it and calls SetOn.
function T.switch(parent, onChange)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(16, 16)
  b.track = T.gradient(b, "BACKGROUND", "VERTICAL", { 0, 0, 0 }, 1, { 0.09, 0.08, 0.06 }, 1)
  b.track:SetAllPoints()
  b.edge = T.outline(b, 0, { 0.43, 0.39, 0.31 }, 1)
  b.knob = T.fill(b, "ARTWORK", C.gold, 1)
  b.knob:SetPoint("TOPLEFT", 4, -4); b.knob:SetPoint("BOTTOMRIGHT", -4, 4)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(); hl:SetTexture(WHITE); hl:SetVertexColor(1, 1, 1, 0.12)
  function b:SetOn(on)
    self.on = on and true or false
    self.knob:SetShown(self.on)
  end
  b:SetOn(false)
  b:SetScript("OnClick", function(self) onChange(not self.on) end)
  return b
end

-- Search box: a dark rounded-looking field with a grey edge, grey placeholder while empty.
function T.searchBox(parent, width, placeholder, onChange)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(width, 22)
  e:SetAutoFocus(false)
  e:SetFontObject(T.fonts.small)
  e:SetTextInsets(8, 8, 0, 0)
  local bg = T.fill(e, "BACKGROUND", { 0.04, 0.035, 0.03 }, 1)
  bg:SetAllPoints()
  local edge = T.outline(e, 0, { 0.35, 0.32, 0.27 }, 1)
  local hint = T.text(e, "muted")
  hint:SetPoint("LEFT", 8, 0)
  hint:SetPoint("RIGHT", -8, 0) -- a placeholder longer than the box ends in "…" instead of running past it
  hint:SetText(placeholder or "")
  local function sync() hint:SetShown((e:GetText() or "") == "" and not e:HasFocus()) end
  e:SetScript("OnTextChanged", function(self) sync(); onChange(self:GetText() or "") end)
  e:SetScript("OnEditFocusGained", function() edge:SetColor(C.gold, 0.8); sync() end)
  e:SetScript("OnEditFocusLost", function() edge:SetColor({ 0.35, 0.32, 0.27 }, 1); sync() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  function e:SetPlaceholder(text) hint:SetText(text or "") end
  return e
end

-- The red close button with an X (UIPanelCloseButton's look).
function T.closeButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(18, 18)
  local bg = T.gradient(b, "BACKGROUND", "VERTICAL", { 0.42, 0.05, 0.03 }, 1, { 0.70, 0.13, 0.09 }, 1); bg:SetAllPoints()
  T.outline(b, 0, { 0.10, 0.02, 0.01 }, 1)
  local x = T.text(b, "close", "CENTER")
  x:SetPoint("CENTER", 0, 0)
  x:SetText("x")
  x:SetTextColor(0.96, 0.84, 0.76)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture(WHITE); hl:SetVertexColor(1, 1, 1, 0.15)
  b:SetScript("OnClick", onClick)
  return b
end

-- A plain panel: the inset well.
function T.panel(frame) T.inset(frame) end

-- Escape closes this frame only. (Frames in UISpecialFrames all close together, so a dialog listed there took the
-- whole Perpetua window with it.) In combat the key can't be kept from the game, so there it just closes.
function T.escapeCloses(f)
  f:EnableKeyboard(true)
  pcall(f.SetPropagateKeyboardInput, f, true) -- other keys (movement!) keep working, in combat too
  f:SetScript("OnKeyDown", function(self, key)
    local own = key == "ESCAPE"
    if not InCombatLockdown() then pcall(self.SetPropagateKeyboardInput, self, not own) end
    if own then self:Hide() end
  end)
end

-- Addons can't open a browser, so a web address is shown in a box, selected, ready for Ctrl+C.
local copyBox
function T.copyBox(title, url)
  if not copyBox then
    local f = CreateFrame("Frame", "PerpetuaCopyBox", UIParent)
    f:SetSize(520, 150)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    T.window(f)
    T.escapeCloses(f)
    f.title = T.text(f, "heading")
    f.title:SetPoint("TOPLEFT", 22, -20)
    f.title:SetPoint("RIGHT", -50, 0)
    local close = T.closeButton(f, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    local field = CreateFrame("EditBox", nil, f)
    field:SetPoint("TOPLEFT", 22, -52)
    field:SetPoint("RIGHT", -22, 0)
    field:SetHeight(30)
    field:SetAutoFocus(false)
    field:SetFontObject(ChatFontNormal)
    field:SetTextColor(C.pale[1], C.pale[2], C.pale[3])
    field:SetTextInsets(10, 10, 0, 0)
    local bg = T.fill(field, "BACKGROUND", C.midnight, 1)
    bg:SetAllPoints()
    T.outline(field, 0, C.gold, 0.6)
    -- Read-only: typing puts the address back, selected.
    field:SetScript("OnTextChanged", function(self, userInput) if userInput then self:SetText(f.url); self:HighlightText() end end)
    field:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    field:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    field:SetScript("OnEscapePressed", function() f:Hide() end)
    field:SetScript("OnEnterPressed", function() f:Hide() end)
    -- Close once it's been copied.
    field:SetScript("OnKeyUp", function(_, key) if key == "C" and IsControlKeyDown() then C_Timer.After(0.1, function() f:Hide() end) end end)
    f.field = field
    f.hint = T.text(f, "muted")
    f.hint:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -10)
    f.hint:SetText("Press Ctrl+C to copy, then paste it into your browser.")
    copyBox = f
  end
  copyBox.url = url
  copyBox:SetScale(T.scale())
  copyBox.title:SetText(title or "Open on the site")
  copyBox.field:SetText(url)
  copyBox:Show()
  copyBox.field:SetFocus()
  copyBox.field:HighlightText()
end

-- A small modal dialog in the window's style, used instead of Blizzard's StaticPopups (which addon code would
-- taint). opts: title, text, accept (button label), input = { text, maxLetters, multiline, height },
-- onAccept(value) (value is the input's text when there is one), or command(value) for a guild action the game
-- only allows through Blizzard's secure slash commands: it returns the macro text (e.g. "/gremove Name"), or nil
-- while the input isn't right, and the OK button runs it with a secure click (GuildTakeover.lua). Only one is open at a time.
local dialog
function T.dialog(opts)
  if not dialog then
    local f = CreateFrame("Frame", "PerpetuaDialog", UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    T.window(f)
    T.escapeCloses(f)
    f.title = T.text(f, "heading")
    f.title:SetPoint("TOPLEFT", 22, -20); f.title:SetPoint("RIGHT", -22, 0)
    f.body = T.text(f, "body")
    f.body:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -10); f.body:SetPoint("RIGHT", -22, 0)
    f.body:SetWordWrap(true); f.body:SetJustifyV("TOP")
    -- One edit box in a scroll frame serves both one-line and multi-line input.
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("LEFT", 22, 0); holder:SetPoint("RIGHT", -22, 0)
    local bg = T.fill(holder, "BACKGROUND", C.midnight, 1); bg:SetAllPoints()
    T.outline(holder, 0, C.gold, 0.6)
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -6); scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetFontObject(ChatFontNormal)
    edit:SetTextColor(C.text[1], C.text[2], C.text[3])
    edit:SetAutoFocus(false)
    edit:SetWidth(300)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnSizeChanged", function(self, w) edit:SetWidth(w) end)
    holder:SetScript("OnMouseDown", function() edit:SetFocus() end)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    edit:SetScript("OnEnterPressed", function(self)
      if self:IsMultiLine() and not IsShiftKeyDown() then self:Insert("\n") return end
      if f.command then -- a guild action needs a real click on the button
        f.hint:SetText("Click " .. (f.ok.label:GetText() or "OK"):lower() .. " to confirm.")
        return
      end
      f.ok:Click()
    end)
    edit:SetScript("OnTextChanged", function(self)
      local n, max = #(self:GetText() or ""), self:GetMaxLetters()
      f.count:SetText(max > 0 and (n .. " / " .. max) or "")
      if f.okUsable then f.ok:SetUsable(f.okUsable(self:GetText() or ""), f.okWhy) end
    end)
    f.holder, f.scroll, f.edit = holder, scroll, edit
    f.count = T.text(f, "muted", "RIGHT")
    f.count:SetPoint("TOPRIGHT", holder, "BOTTOMRIGHT", 0, -4)
    f.hint = T.text(f, "muted")
    f.hint:SetPoint("BOTTOMLEFT", 22, 24)
    f.ok = T.button(f, "OK", 110, function()
      if f.command then return end -- guild actions run through the secure button over this one (or not, in combat)
      local value = f.holder:IsShown() and (f.edit:GetText() or "") or nil
      local cb = f.onAccept
      f:Hide()
      if cb then cb(value) end
    end)
    f.cancel = T.button(f, "Cancel", 110, function() f:Hide() end, "tab")
    f.cancel:SetPoint("BOTTOMRIGHT", -22, 18)
    f.ok:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    f:SetScript("OnHide", function() f.onAccept, f.command = nil, nil; f.edit:ClearFocus() end)
    dialog = f
  end
  local f = dialog
  f:SetScale(T.scale())
  f.onAccept = opts.onAccept
  f.command = opts.command
  -- okUsable(text): the confirm button stays greyed until the input is right (okWhy says what's missing). A dialog
  -- with nothing to confirm (no onAccept or command) shows just one button.
  f.okUsable, f.okWhy = opts.okUsable, opts.okWhy
  f.hint:SetText("")
  local confirmable = opts.onAccept ~= nil or opts.command ~= nil
  f.ok:SetShown(confirmable)
  f.cancel.label:SetText(confirmable and "Cancel" or "OK")
  f.ok:SetUsable(true)
  if f.command and not f.secured and ns.secureGuildCommand then
    f.secured = true
    ns.secureGuildCommand(f.ok, function()
      return f:IsShown() and f.command and f.command(f.holder:IsShown() and (f.edit:GetText() or "") or nil) or nil
    end, nil, nil, function() f:Hide(); if C_GuildInfo and C_GuildInfo.GuildRoster then C_Timer.After(0.6, function() pcall(C_GuildInfo.GuildRoster) end) end end)
  end
  f.title:SetText(opts.title or "")
  -- The width first: the body's height is measured at the width it will have (a stale width gave long text one line).
  f:SetWidth(opts.width or 440)
  f:ClearAllPoints()
  f:SetPoint("CENTER", 0, 120)
  f.body:SetText(opts.text or "")
  f.ok:SetLabel(opts.accept or "OK")
  local input = opts.input
  local bodyH = (opts.text and opts.text ~= "") and (f.body:GetStringHeight() + 12) or 0
  local inputH = input and (input.height or (input.multiline and 120 or 30)) or 0
  f:SetSize(opts.width or 440, 20 + 22 + bodyH + inputH + (input and 26 or 0) + 62)
  f.holder:SetShown(input ~= nil)
  f.count:SetShown(input ~= nil)
  if input then
    f.holder:ClearAllPoints()
    f.holder:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -bodyH)
    f.holder:SetPoint("RIGHT", -22, 0)
    f.holder:SetHeight(inputH)
    f.edit:SetMultiLine(input.multiline and true or false)
    f.edit:SetMaxLetters(input.maxLetters or 0)
    f.edit:SetText(input.text or "")
    if f.okUsable then f.ok:SetUsable(f.okUsable(input.text or ""), f.okWhy) end
    f.edit:SetHeight(inputH - 12)
    f.edit:HighlightText()
  end
  f:ClearAllPoints()
  f:SetPoint("CENTER", 0, 120)
  f:Show()
  if input then f.edit:SetFocus() end
  if f.command and f.secured and ns.armSecureCommand then ns.armSecureCommand(f.ok) end
end
