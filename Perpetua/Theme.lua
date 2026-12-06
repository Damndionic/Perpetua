-- The site's look in game: gold linework on deep royal navy, Cinzel for headings and buttons, Cormorant
-- Garamond for text (both SIL Open Font License, in Media/Fonts; the Cormorant files are cut down to Latin, Cyrillic
-- and common symbols to keep the download small, with lining figures as the default digits), the crest and the corner brackets from
-- perpetua.css. Everything is drawn with plain textures, so it doesn't depend on Blizzard's frame art.
local _, ns = ...
local T = {}
ns.T = T

local MEDIA = "Interface\\AddOns\\Perpetua\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
T.CREST = MEDIA .. "crest"

-- perpetua.css :root
local C = {
  gold = { 0.831, 0.686, 0.216 }, pale = { 0.949, 0.843, 0.549 }, warm = { 0.910, 0.784, 0.455 },
  navy = { 0.055, 0.102, 0.251 }, midnight = { 0.047, 0.090, 0.188 }, royal = { 0.082, 0.165, 0.369 },
  royalLight = { 0.110, 0.184, 0.431 }, ink = { 0.027, 0.051, 0.118 }, dim = { 0.498, 0.533, 0.659 },
  text = { 0.937, 0.902, 0.784 }, muted = { 0.639, 0.675, 0.788 },
  ok = { 0.561, 0.820, 0.541 },
  raids = { 0.753, 0.314, 0.247 }, -- the site's section tint for raids and loot (docs/design.md §2)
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
function T.dark() return PerpetuaDB and PerpetuaDB.dark == true end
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
T.HEX = { gold = "d4af37", pale = "f2d78c", warm = "e8c874", text = "efe6c8", muted = "a3acc9", ok = "8fd18a", danger = "ff8a7a", dim = "7f88a8", raids = "c0503f",
  fire = "ff7a45", nature = "7fd46a", frost = "6fc8ff", shadow = "b28cff", arcane = "f0d8ff" } -- resistances

local function font(name, file, size, color, fallback)
  local f = CreateFont(name)
  if f:SetFont(MEDIA .. "Fonts\\" .. file, size, "") == false and fallback then f:CopyFontObject(fallback) end
  f:SetTextColor(color[1], color[2], color[3])
  f.perpetuaColor = color -- a C entry: dark mode recolours from it (T.applyDark)
  f:SetShadowColor(0, 0, 0, 0.85)
  f:SetShadowOffset(1, -1)
  return f
end

T.fonts = {
  title   = font("PerpetuaFontTitle", "Cinzel-Bold.ttf", 24, C.gold, GameFontNormalLarge),
  heading = font("PerpetuaFontHeading", "Cinzel-Bold.ttf", 12, C.gold, GameFontNormal),
  label   = font("PerpetuaFontLabel", "Cinzel-SemiBold.ttf", 10, C.gold, GameFontNormalSmall),
  button  = font("PerpetuaFontButton", "Cinzel-Bold.ttf", 11, C.gold, GameFontNormal),
  name    = font("PerpetuaFontName", "Cinzel-Bold.ttf", 22, C.text, GameFontNormalLarge),
  body    = font("PerpetuaFontBody", "CormorantGaramond-SemiBold.ttf", 16, C.text, GameFontHighlight),
  small   = font("PerpetuaFontSmall", "CormorantGaramond-SemiBold.ttf", 15, C.text, GameFontHighlightSmall),
  muted   = font("PerpetuaFontMuted", "CormorantGaramond-SemiBoldItalic.ttf", 14, C.muted, GameFontDisableSmall),
  tagline = font("PerpetuaFontTagline", "CormorantGaramond-SemiBoldItalic.ttf", 14, C.warm, GameFontNormalSmall),
  close   = font("PerpetuaFontClose", "CormorantGaramond-SemiBold.ttf", 30, C.warm, GameFontNormalLarge),
  brand   = font("PerpetuaFontBrand", "Cinzel-Bold.ttf", 17, C.gold, GameFontNormalLarge),
  page    = font("PerpetuaFontPage", "Cinzel-Bold.ttf", 18, C.gold, GameFontNormalLarge),
  nav     = font("PerpetuaFontNav", "Cinzel-SemiBold.ttf", 11, C.text, GameFontNormal),
  group   = font("PerpetuaFontGroup", "Cinzel-SemiBold.ttf", 10, C.dim, GameFontNormalSmall),
  stat    = font("PerpetuaFontStat", "Cinzel-Bold.ttf", 26, C.pale, GameFontNormalLarge),
  hero    = font("PerpetuaFontHero", "Cinzel-Bold.ttf", 28, C.text, GameFontNormalLarge),
  badge   = font("PerpetuaFontBadge", "Cinzel-SemiBold.ttf", 10, C.muted, GameFontNormalSmall),
  badgeValue = font("PerpetuaFontBadgeValue", "CormorantGaramond-SemiBold.ttf", 15, C.pale, GameFontNormalSmall), -- a number
  lvl     = font("PerpetuaFontLevel", "Cinzel-SemiBold.ttf", 11, C.pale, GameFontNormalSmall),
  btnText = font("PerpetuaFontBtnText", "CormorantGaramond-SemiBold.ttf", 16, C.text, GameFontHighlight), -- sentence-case buttons
  surname = font("PerpetuaFontSurname", "CormorantGaramond-SemiBoldItalic.ttf", 17, C.muted, GameFontDisable),
  -- Numbers: the same Cormorant. Its default figures were old-style (they sink and shrink, "1" read as "I", "0"
  -- as "o", and columns didn't line up), so the files in Media/Fonts are cut with the tabular lining figures made
  -- the default (fontTools, from the OFL originals). num is for columns of numbers, statNum for the page header's.
  num     = font("PerpetuaFontNum", "CormorantGaramond-SemiBold.ttf", 15, C.text, GameFontHighlightSmall),
  statNum = font("PerpetuaFontStatNum", "CormorantGaramond-SemiBold.ttf", 20, C.pale, GameFontNormal),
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

-- The window, like the site's .card: royal-navy field with a glow along the top, a gold border, a faint
-- hairline 5px inside and the corner brackets.
function T.window(frame)
  local base = T.gradient(frame, "BACKGROUND", "VERTICAL", C.midnight, 0.98, C.navy, 0.98)
  base:SetAllPoints()
  local glow = T.gradient(frame, "BACKGROUND", "VERTICAL", C.royalLight, 0, C.royalLight, 0.85)
  glow:SetPoint("TOPLEFT"); glow:SetPoint("TOPRIGHT"); glow:SetHeight(260)
  T.outline(frame, 0, C.gold, 0.9)
  T.outline(frame, 5, C.gold, 0.2)
  local coords = { TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 }, BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 } }
  for point, tc in pairs(coords) do
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetTexture(MEDIA .. "bracket")
    t:SetSize(30, 30)
    t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    t:SetPoint(point, point:find("LEFT") and 2 or -2, point:find("TOP") and -2 or 2)
  end
end

-- A small framed label and value, like the site's .badge ("LEVEL 20"). b:Set(label, value, gold) sizes it.
function T.badge(parent)
  local b = CreateFrame("Frame", nil, parent)
  b:SetHeight(22)
  local bg = T.fill(b, "BACKGROUND", C.midnight, 0.6); bg:SetAllPoints()
  b.edge = T.outline(b, 0, C.gold, 0.32)
  b.label = T.text(b, "badge"); b.label:SetPoint("LEFT", 9, 0)
  b.value = T.text(b, "badgeValue"); b.value:SetPoint("LEFT", b.label, "RIGHT", 6, 0)
  function b:Set(label, value, gold)
    self.label:SetText(label and label:upper() or "")
    self.value:SetText(value and tostring(value) or "")
    self.value:ClearAllPoints()
    if label and label ~= "" then self.value:SetPoint("LEFT", self.label, "RIGHT", 6, 0) else self.value:SetPoint("LEFT", 9, 0) end
    local w = (label and label ~= "" and (self.label:GetStringWidth() + 6) or 0) + (self.value:GetStringWidth() or 0) + 18
    self:SetWidth(math.max(28, w))
    self.edge:SetColor(C.gold, gold and 1 or 0.32)
  end
  return b
end

-- A small outlined tag (rank in the guild list): gold for officers, quiet otherwise.
-- maxWidth (the column's width) caps it: a longer rank name ends in "…" rather than running into the next column.
function T.pill(parent, maxWidth)
  local p = CreateFrame("Frame", nil, parent)
  p:SetHeight(17)
  p.edge = T.outline(p, 0, C.gold, 0.32)
  p.text = T.text(p, "badge", "CENTER"); p.text:SetPoint("LEFT", 7, 0); p.text:SetPoint("RIGHT", -7, 0)
  function p:Set(text, gold)
    self.text:SetText((text or ""):upper())
    local c = gold and C.pale or C.muted
    self.text:SetTextColor(c[1], c[2], c[3])
    self.edge:SetColor(C.gold, gold and 1 or 0.32)
    local w = math.max(20, (self.text:GetStringWidth() or 0) + 14)
    if maxWidth then w = math.min(w, maxWidth) end
    self:SetWidth(w)
  end
  return p
end

-- A thin progress bar with a gold fill (professions, reputation). m:SetValue(fraction).
function T.meter(parent)
  local m = CreateFrame("Frame", nil, parent)
  m:SetHeight(6)
  local track = T.fill(m, "BACKGROUND", C.muted, 0.12); track:SetAllPoints()
  m.fill = T.gradient(m, "ARTWORK", "HORIZONTAL", C.gold, 1, C.pale, 1)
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
  holder.edge = T.outline(holder, 0, C.gold, 0.35, "OVERLAY")
  holder.tex = tex
  return holder
end


-- The site's corner brackets, small: an L at each corner of frame, `len` px a side. The mark for "this one" (the
-- selected row). Returns an object with :SetShown(on).
function T.corners(frame, len, color, alpha)
  local parts = {}
  for _, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
    local h = T.fill(frame, "ARTWORK", color, alpha); h:SetSize(len, 1); h:SetPoint(pt)
    local v = T.fill(frame, "ARTWORK", color, alpha); v:SetSize(1, len); v:SetPoint(pt)
    parts[#parts + 1] = h; parts[#parts + 1] = v
  end
  return { parts = parts, SetShown = function(_, on) for _, t in ipairs(parts) do t:SetShown(on) end end }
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

-- A page tab in the window's tab bar: the name in Cinzel, a gold underline under the page you're on (crimson for
-- raids and loot: b:SetSelected(on, tint)), a faint wash on hover. Same API as the old sidebar entry: SetCount,
-- SetNeed, SetSelected.
T.TAB_H = 34
function T.tabButton(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(T.TAB_H)
  b.label = T.text(b, "nav", "CENTER")
  b.label:SetPoint("LEFT", 10, 0)
  b.label:SetText(label:upper())
  local wash = T.fill(b, "BACKGROUND", C.gold, 0.06); wash:SetAllPoints(); wash:Hide()
  b.under = T.fill(b, "ARTWORK", C.gold, 1); b.under:SetHeight(2)
  b.under:SetPoint("BOTTOMLEFT", 6, 0); b.under:SetPoint("BOTTOMRIGHT", -6, 0); b.under:Hide()
  b.count = CreateFrame("Frame", nil, b)
  b.count:SetSize(16, 14); b.count:SetPoint("LEFT", b.label, "RIGHT", 6, 0)
  b.count.bg = T.fill(b.count, "BACKGROUND", C.gold, 0.9); b.count.bg:SetAllPoints()
  b.count.text = T.text(b.count, "num", "CENTER"); b.count.text:SetPoint("CENTER", 0, 0)
  b.count.text:SetTextColor(C.navy[1], C.navy[2], C.navy[3]); b.count.text:SetShadowColor(0, 0, 0, 0)
  b.count:Hide()
  b.need = b:CreateTexture(nil, "OVERLAY"); b.need:SetTexture(MEDIA .. "diamond"); b.need:SetSize(8, 8)
  b.need:SetVertexColor(C.raids[1], C.raids[2], C.raids[3], 1); b.need:Hide()
  local function size(self)
    local w = (self.label:GetStringWidth() or 0) + 20
    self.need:ClearAllPoints()
    if self.count:IsShown() then w = w + 6 + self.count:GetWidth() end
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
  function b:SetSelected(on, tint)
    self.selected, self.tint = on, tint
    tint = tint or C.gold
    self.under:SetShown(on); self.under:SetVertexColor(tint[1], tint[2], tint[3], 1)
    local c = on and C.pale or C.text
    self.label:SetTextColor(c[1], c[2], c[3], on and 1 or 0.66)
  end
  b:SetScript("OnEnter", function(self)
    if not self.selected then wash:Show(); self.label:SetTextColor(C.text[1], C.text[2], C.text[3], 1) end
    if self.needText then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(self.needText, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) wash:Hide(); self:SetSelected(self.selected, self.tint); GameTooltip:Hide() end)
  b:SetSelected(false)
  size(b)
  b:SetScript("OnClick", onClick)
  return b
end

-- The page header: the title in Cinzel with a short underline in the section's tint (crimson for raids and loot),
-- and, when it says something the title doesn't, one italic line after it on the same baseline. Flat: the
-- pennant is kept for the sidebar's current page, so it means "you are here" and nothing else.
-- banner:Set(title, line, tint, maxWidth).
function T.banner(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(30)
  f.title = T.text(f, "page"); f.title:SetPoint("BOTTOMLEFT", 0, 6)
  f.edge = T.fill(f, "BORDER", C.gold, 1); f.edge:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.edge:SetHeight(2)
  f.line = T.text(f, "muted"); f.line:SetPoint("BOTTOMLEFT", f.title, "BOTTOMRIGHT", 14, 1)
  f.line:SetWordWrap(false)
  function f:Set(title, line, tint, maxWidth)
    tint = tint or C.gold
    self.edge:SetVertexColor(tint[1], tint[2], tint[3], 1)
    self.title:SetText(title or "")
    -- No title (the tab bar names the page): the line starts at the left, without the underline.
    local none = (title or "") == ""
    self.edge:SetShown(not none)
    self.line:ClearAllPoints()
    if none then self.line:SetPoint("BOTTOMLEFT", 0, 7) else self.line:SetPoint("BOTTOMLEFT", self.title, "BOTTOMRIGHT", 14, 1) end
    self.edge:SetWidth(math.min(36, math.max(12, self.title:GetStringWidth() or 0)))
    self.line:SetText(line or "")
    self.line:SetWidth(0)
    local tw = none and 0 or ((self.title:GetStringWidth() or 0) + 14)
    local w = tw + (self.line:GetStringWidth() or 0) + 1
    if maxWidth and w > maxWidth then w = maxWidth; self.line:SetWidth(math.max(1, maxWidth - tw)) end
    self:SetWidth(math.max(120, w))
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

-- The site's .card: navy gradient, gold line, a fainter line inside, and the four corner brackets.
function T.card(frame)
  local bg = T.fill(frame, "BACKGROUND", C.midnight, 0.97)
  bg:SetAllPoints()
  pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(C.midnight[1], C.midnight[2], C.midnight[3], 0.98),
    CreateColor(C.royal[1], C.royal[2], C.royal[3], 0.97))
  T.outline(frame, 0, C.gold, 1)
  T.outline(frame, 5, C.gold, 0.22)
  T.outline(frame, 10, C.gold, 0.38)
  local coords = { TOPLEFT = { 0, 1, 0, 1 }, TOPRIGHT = { 1, 0, 0, 1 }, BOTTOMLEFT = { 0, 1, 1, 0 }, BOTTOMRIGHT = { 1, 0, 1, 0 } }
  local offsets = { TOPLEFT = { -7, 7 }, TOPRIGHT = { 7, 7 }, BOTTOMLEFT = { -7, -7 }, BOTTOMRIGHT = { 7, -7 } }
  for point, tc in pairs(coords) do
    local t = frame:CreateTexture(nil, "OVERLAY")
    t:SetTexture(MEDIA .. "bracket")
    t:SetSize(42, 42)
    t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    t:SetPoint(point, offsets[point][1], offsets[point][2])
  end
end

-- The gold rule with a diamond in the middle (.rule on the site).
function T.rule(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(10)
  local left, right = T.fill(f, "ARTWORK", C.gold, 0.6), T.fill(f, "ARTWORK", C.gold, 0.6)
  left:SetHeight(1); right:SetHeight(1)
  left:SetPoint("LEFT"); left:SetPoint("RIGHT", f, "CENTER", -9, 0)
  right:SetPoint("RIGHT"); right:SetPoint("LEFT", f, "CENTER", 9, 0)
  local diamond = T.fill(f, "ARTWORK", C.gold, 1)
  diamond:SetSize(7, 7)
  diamond:SetPoint("CENTER")
  pcall(diamond.SetRotation, diamond, math.rad(45))
  return f
end

-- Buttons like the site's .cta: "solid" (gold, navy text) or "tab" (gold outline, solid when selected).
-- Buttons. kind says what the button is, the style (T.buttonStyle) how that looks:
--   nil       the main action of its area (one per area: + Invite, Coming, Link)
--   "tab"     a secondary action (Guild Control, Open on the site), or one of a set that SetSelected marks
--   "seg"     one of a set of choices shown side by side (Guild / Officer, Open world / Duels): place them 2px apart
--   "danger"  removes or leaves something (Remove, Leave guild, Disband)
-- Styles: "classic" (every button a gold-outlined box in Cinzel caps, as before), "quiet" (one solid gold main
-- action, the rest text that fills on hover, choices as a connected track, sentence case) and "soft" (every
-- button a soft dark fill, the main one gold). PerpetuaDB.buttonStyle picks one; read when the window is built.
T.BUTTON_STYLES = { classic = true, quiet = true, soft = true }
function T.buttonStyle()
  local st = PerpetuaDB and PerpetuaDB.buttonStyle
  return T.BUTTON_STYLES[st] and st or "classic"
end

-- Space between buttons of one "seg" set: apart in classic, a connected track otherwise.
function T.segGap() return T.buttonStyle() == "classic" and 8 or 2 end

function T.button(parent, label, width, onClick, kind)
  local style = T.buttonStyle()
  local b = CreateFrame("Button", nil, parent)
  b.kind, b.style = kind, style
  b:SetSize(width or 120, style == "classic" and 26 or 26)
  b.bg = T.fill(b, "BACKGROUND", C.gold, 1)
  b.bg:SetAllPoints()
  b.edge = T.outline(b, 0, C.pale, 1)
  local sentence = style ~= "classic" and #label > 1
  b.label = T.text(b, sentence and "btnText" or "button", "CENTER")
  b.label:SetPoint("CENTER", 0, sentence and 1 or 0)
  b.label:SetText(sentence and label or label:upper())
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetTexture(WHITE)
  hl:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.18)
  b.hl = hl
  local function paint(bg, bgA, edgeC, edgeA, text, shadow, hlC, hlA)
    b.bg:SetVertexColor(bg[1], bg[2], bg[3], 1); b.bg:SetAlpha(bgA)
    b.edge:SetColor(edgeC or C.gold, edgeA or 0)
    b.label:SetTextColor(text[1], text[2], text[3])
    b.label:SetShadowColor(0, 0, 0, shadow and 0.85 or 0)
    hl:SetVertexColor((hlC or C.gold)[1], (hlC or C.gold)[2], (hlC or C.gold)[3], hlA or 0.18)
  end
  function b:SetSelected(on)
    self.selected = on
    local primary, danger = kind == nil, kind == "danger"
    if style == "classic" then
      local solid = (kind ~= "tab" and kind ~= "seg" and kind ~= "danger") or on
      paint(C.gold, solid and 1 or 0, solid and C.pale or C.gold, solid and 1 or 0.55, solid and C.navy or (danger and { 1, 0.54, 0.48 } or C.gold), not solid)
    elseif style == "quiet" then
      if primary or on then
        paint(on and not primary and C.gold or C.gold, 1, C.pale, primary and 0.0 or 0, C.navy, false, C.pale, 0.25)
      elseif danger then
        paint(C.raids, 0, nil, 0, { 0.88, 0.45, 0.40 }, true, C.raids, 0.22)
      elseif kind == "seg" then
        paint(C.midnight, 0.75, C.gold, 0.18, C.muted, true, C.gold, 0.12)
      else
        paint(C.gold, 0, nil, 0, C.warm, true, C.gold, 0.12)
      end
    else -- soft
      if primary or on then
        paint(C.gold, 0.92, nil, 0, C.navy, false, C.pale, 0.25)
      elseif danger then
        paint(C.raids, 0.32, nil, 0, C.pale, true, C.raids, 0.25)
      else
        paint(C.royalLight, 0.75, nil, 0, C.text, true, C.text, 0.08)
      end
    end
  end
  -- A new label, cased the style's way (caps in classic, as written otherwise).
  function b:SetLabel(text) self.label:SetText(style == "classic" and text:upper() or text) end
  b:SetSelected(false)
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

-- On/off switch: an outlined track with a square knob, filled gold with the knob on the right when on.
-- onChange(on) gets the state a click asks for; the caller saves it and calls SetOn.
function T.switch(parent, onChange)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(36, 18)
  b.track = T.fill(b, "BACKGROUND", C.midnight, 1)
  b.track:SetAllPoints()
  b.edge = T.outline(b, 0, C.gold, 0.55)
  b.knob = T.fill(b, "ARTWORK", C.muted, 1)
  b.knob:SetSize(12, 12)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(); hl:SetTexture(WHITE); hl:SetVertexColor(C.pale[1], C.pale[2], C.pale[3], 0.15)
  function b:SetOn(on)
    self.on = on and true or false
    local track, knob = on and C.gold or C.midnight, on and C.navy or C.muted
    self.track:SetVertexColor(track[1], track[2], track[3], 1)
    self.knob:SetVertexColor(knob[1], knob[2], knob[3], 1)
    self.knob:ClearAllPoints()
    self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -3 or 3, 0)
    self.edge:SetColor(on and C.pale or C.gold, on and 1 or 0.55)
  end
  b:SetOn(false)
  b:SetScript("OnClick", function(self) onChange(not self.on) end)
  return b
end

-- Search box: midnight field with a gold hairline, placeholder text while empty.
function T.searchBox(parent, width, placeholder, onChange)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(width, 26)
  e:SetAutoFocus(false)
  e:SetFontObject(T.fonts.small)
  e:SetTextInsets(10, 10, 0, 0)
  local bg = T.fill(e, "BACKGROUND", C.midnight, 1)
  bg:SetAllPoints()
  local edge = T.outline(e, 0, C.gold, 0.4)
  local hint = T.text(e, "muted")
  hint:SetPoint("LEFT", 10, 0)
  hint:SetPoint("RIGHT", -10, 0) -- a placeholder longer than the box ends in "…" instead of running past it
  hint:SetText(placeholder or "")
  local function sync() hint:SetShown((e:GetText() or "") == "" and not e:HasFocus()) end
  e:SetScript("OnTextChanged", function(self) sync(); onChange(self:GetText() or "") end)
  e:SetScript("OnEditFocusGained", function() edge:SetAlpha(1); sync() end)
  e:SetScript("OnEditFocusLost", function() edge:SetAlpha(0.4); sync() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  function e:SetPlaceholder(text) hint:SetText(text or "") end
  return e
end

function T.closeButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(28, 28)
  local x = T.text(b, "close", "CENTER")
  x:SetPoint("CENTER", 0, 1)
  x:SetText("×")
  b:SetScript("OnEnter", function() x:SetTextColor(C.pale[1], C.pale[2], C.pale[3]) end)
  b:SetScript("OnLeave", function() x:SetTextColor(C.warm[1], C.warm[2], C.warm[3]) end)
  b:SetScript("OnClick", onClick)
  return b
end

-- A plain panel (.panel): faint navy fill and a gold hairline.
function T.panel(frame)
  local bg = T.fill(frame, "BACKGROUND", C.midnight, 0.55)
  bg:SetAllPoints()
  T.outline(frame, 0, C.gold, 0.32)
end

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
  copyBox.title:SetText((title or "Open on the site"):upper())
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
  f.cancel.label:SetText(confirmable and "CANCEL" or "OK")
  f.ok:SetUsable(true)
  if f.command and not f.secured and ns.secureGuildCommand then
    f.secured = true
    ns.secureGuildCommand(f.ok, function()
      return f:IsShown() and f.command and f.command(f.holder:IsShown() and (f.edit:GetText() or "") or nil) or nil
    end, nil, nil, function() f:Hide(); if C_GuildInfo and C_GuildInfo.GuildRoster then C_Timer.After(0.6, function() pcall(C_GuildInfo.GuildRoster) end) end end)
  end
  f.title:SetText((opts.title or ""):upper())
  -- The width first: the body's height is measured at the width it will have (a stale width gave long text one line).
  f:SetWidth(opts.width or 440)
  f:ClearAllPoints()
  f:SetPoint("CENTER", 0, 120)
  f.body:SetText(opts.text or "")
  f.ok.label:SetText((opts.accept or "OK"):upper())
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
