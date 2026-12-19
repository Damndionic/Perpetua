-- The frame engine of the Perpetua simulator: a WoW-like widget system good enough to draw the addon and let you
-- click it. Frames, textures and font strings with real anchoring (SetPoint / SetAllPoints / scale), visibility
-- with OnShow / OnHide, strata and levels, scroll frames, edit boxes, message frames, tooltips and context
-- menus. It knows nothing about the addon; world.lua is the fake game behind it, boot.lua loads the addon.
--
-- Coordinates: "screen units" with the origin at the bottom left of UIParent, y up, UIParent at scale 1 (one
-- unit is one CSS pixel at 100% zoom). Rects are { l, b, r, t } in screen units. Text is measured by the page
-- (JS_measure, canvas measureText with the real fonts) so layout matches what gets drawn.
SIM = SIM or {}
local SIM = SIM

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local function noop() end

-- ---------- errors (shown in the page's error panel, like BugSack) ----------

SIM.errors = {}
local function report(err)
  local msg = tostring(err)
  for _, e in ipairs(SIM.errors) do
    if e.msg == msg then e.count = e.count + 1; SIM.errorsChanged = true; return end
  end
  SIM.errors[#SIM.errors + 1] = { msg = msg, trace = debug.traceback("", 3), count = 1, t = SIM.time and SIM.time() or 0 }
  SIM.errorsChanged = true
  if JS_log then JS_log("error", msg) end
end
function SIM.pcall(fn, ...)
  local res = table.pack(xpcall(fn, function(e) report(e) return e end, ...))
  if res[1] then return table.unpack(res, 2, res.n) end
end

-- What the addon calls that the engine doesn't know: listed once each in the page's log.
SIM.missing = {}
local function missing(kind, name)
  local key = kind .. ":" .. name
  if SIM.missing[key] then return end
  SIM.missing[key] = true
  if JS_log then JS_log("missing", kind .. ":" .. name .. "()") end
end

-- ---------- layout generations ----------
-- Anything that can move or resize something bumps the generation; rects are cached per generation.
local gen = 1
local function changed() gen = gen + 1; SIM.dirty = true end
SIM.changed = changed
SIM._genFn = function() return gen end

-- ---------- object model ----------

local all = {}       -- id -> object
local nextId = 0
local classes = {}   -- type name -> method table
SIM.objects = all

local function class(name, parent)
  local c = { __type = name, __super = parent and classes[parent] or nil }
  classes[name] = c
  return c
end

local function lookup(c, k)
  while c do
    local v = rawget(c, k)
    if v ~= nil then return v end
    c = c.__super
  end
end

local function makeMeta(c)
  return {
    __index = function(t, k)
      local v = lookup(c, k)
      if v ~= nil then return v end
      if type(k) == "string" and k:match("^%u") then
        missing(c.__type, k)
        return noop
      end
      return nil
    end,
    __tostring = function(t) return c.__type .. "#" .. t._id .. (t._name and (" " .. t._name) or "") end,
  }
end
local metas = setmetatable({}, { __index = function(m, name) local mt = makeMeta(classes[name]); m[name] = mt; return mt end })

local function new(typeName, name, parent)
  nextId = nextId + 1
  local o = setmetatable({ _id = nextId, _type = typeName, _shown = true, _alpha = 1, _pts = {} }, metas[typeName])
  all[nextId] = o
  if type(name) == "string" and name ~= "" then
    if parent and name:find("$parent", 1, true) then name = name:gsub("%$parent", parent._name or "") end
    o._name = name
    _G[name] = o
  end
  return o
end
SIM.new = new

-- ---------- Region: what textures, font strings and frames share ----------

local Region = class("Region")

function Region:GetName() return self._name end
function Region:GetObjectType() return self._type end
function Region:IsObjectType(t)
  local c = classes[self._type]
  while c do if c.__type == t then return true end c = c.__super end
  return false
end
function Region:IsForbidden() return false end
function Region:GetParent() return self._parent end
function Region:GetDebugName() return self._name or tostring(self) end

-- Anchors. SetPoint(point [, relativeTo [, relativePoint]] [, x, y])
local POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }
function Region:SetPoint(point, a, b, c, d)
  point = type(point) == "string" and point:upper() or "CENTER"
  if not POINTS[point] then error("SetPoint: bad point " .. tostring(point), 2) end
  local rel, relPoint, x, y
  if type(a) == "number" then x, y = a, b
  else
    rel = a
    if type(b) == "number" then x, y = b, c
    else relPoint, x, y = b, c, d end
  end
  if type(rel) == "string" then rel = _G[rel] end
  if rel == nil then rel = self._parent or UIParent end
  if rel == self then error("SetPoint: a region can't be anchored to itself", 2) end
  relPoint = type(relPoint) == "string" and relPoint:upper() or point
  local list = self._pts
  for i, p in ipairs(list) do if p[1] == point then table.remove(list, i) break end end
  list[#list + 1] = { point, rel, relPoint, tonumber(x) or 0, tonumber(y) or 0 }
  changed()
end
function Region:SetAllPoints(rel)
  if type(rel) == "string" then rel = _G[rel] end
  rel = rel or self._parent or UIParent
  self._pts = {}
  self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
  self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
end
function Region:ClearAllPoints() if #self._pts > 0 then self._pts = {}; changed() end end
function Region:ClearPoint(point)
  for i, p in ipairs(self._pts) do if p[1] == point then table.remove(self._pts, i); changed() return end end
end
function Region:GetNumPoints() return #self._pts end
function Region:GetPoint(i)
  local p = self._pts[i or 1]
  if p then return p[1], p[2], p[3], p[4], p[5] end
end
function Region:GetPointByName(name)
  for _, p in ipairs(self._pts) do if p[1] == name then return p[1], p[2], p[3], p[4], p[5] end end
end
function Region:AdjustPointsOffset(dx, dy)
  for _, p in ipairs(self._pts) do p[4], p[5] = p[4] + dx, p[5] + dy end
  changed()
end

function Region:SetWidth(w) w = tonumber(w) or 0; if self._w ~= w then self._w = w; changed() end end
function Region:SetHeight(h) h = tonumber(h) or 0; if self._h ~= h then self._h = h; changed() end end
function Region:SetSize(w, h) self:SetWidth(w); self:SetHeight(h or w) end

function Region:Show()
  if self._shown then return end
  self._shown = true
  changed()
  if SIM.parentVisible(self) then SIM.visibilityChanged(self, true) end
end
function Region:Hide()
  if not self._shown then return end
  local was = SIM.isVisible(self)
  self._shown = false
  changed()
  if was then SIM.visibilityChanged(self, false) end
end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:IsShown() return self._shown end
function Region:IsVisible() return SIM.isVisible(self) end

function Region:SetAlpha(a) a = tonumber(a) or 1; if self._alpha ~= a then self._alpha = max(0, min(1, a)); changed() end end
function Region:GetAlpha() return self._alpha end
function Region:GetEffectiveAlpha()
  local a, o = 1, self
  while o do a = a * (o._alpha or 1); o = o._parent end
  return a
end

-- Where it is, in its own scale's units (what the WoW API returns).
function Region:GetRect()
  local r = SIM.rect(self)
  if not r then return end
  local s = SIM.scaleOf(self)
  return r[1] / s, r[2] / s, (r[3] - r[1]) / s, (r[4] - r[2]) / s
end
function Region:GetLeft() local r = SIM.rect(self) return r and r[1] / SIM.scaleOf(self) end
function Region:GetBottom() local r = SIM.rect(self) return r and r[2] / SIM.scaleOf(self) end
function Region:GetRight() local r = SIM.rect(self) return r and r[3] / SIM.scaleOf(self) end
function Region:GetTop() local r = SIM.rect(self) return r and r[4] / SIM.scaleOf(self) end
function Region:GetCenter()
  local r = SIM.rect(self)
  if not r then return end
  local s = SIM.scaleOf(self)
  return (r[1] + r[3]) / 2 / s, (r[2] + r[4]) / 2 / s
end
function Region:GetWidth()
  local r = SIM.rect(self)
  if r then return (r[3] - r[1]) / SIM.scaleOf(self) end
  return self._w or 0
end
function Region:GetHeight()
  local r = SIM.rect(self)
  if r then return (r[4] - r[2]) / SIM.scaleOf(self) end
  return self._h or 0
end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:IsMouseOver(top, bottom, left, right)
  local r = SIM.rect(self)
  if not r or not SIM.mouseX then return false end
  local s = SIM.scaleOf(self)
  return SIM.mouseX >= r[1] - (left or 0) * s and SIM.mouseX <= r[3] + (right or 0) * s
    and SIM.mouseY >= r[2] - (bottom or 0) * s and SIM.mouseY <= r[4] + (top or 0) * s
end
function Region:IsAnchoringRestricted() return false end
function Region:IsRectValid() return SIM.rect(self) ~= nil end
function Region:IsProtected() return false end

-- Drawn things (textures, font strings): a layer within their frame.
local LayeredRegion = class("LayeredRegion", "Region")
function LayeredRegion:SetDrawLayer(layer, sub)
  self._layer = layer or self._layer
  self._sub = sub or self._sub or 0
  changed()
end
function LayeredRegion:GetDrawLayer() return self._layer, self._sub end
function LayeredRegion:SetVertexColor(r, g, b, a)
  local c = { r or 1, g or 1, b or 1, a or 1 }
  self._vc = { c, c, c, c } -- TL, TR, BL, BR
  self._grad = nil
  changed()
end
function LayeredRegion:GetVertexColor() local c = self._vc and self._vc[1] or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function LayeredRegion:SetParent(p)
  if self._parent == p then return end
  local old = self._parent
  if old and old._regions then for i, r in ipairs(old._regions) do if r == self then table.remove(old._regions, i) break end end end
  self._parent = p
  if p then p._regions = p._regions or {}; table.insert(p._regions, self) end
  changed()
end

-- ---------- Texture ----------

local Texture = class("Texture", "LayeredRegion")
function Texture:SetTexture(path, wrapH, wrapV, filter)
  self._path = path
  self._color = nil
  changed()
  return true
end
function Texture:GetTexture() return self._path end
function Texture:GetTextureFilePath() return self._path end
function Texture:GetTextureFileID() return type(self._path) == "number" and self._path or nil end
function Texture:SetColorTexture(r, g, b, a)
  self._path = nil
  self._color = { r or 1, g or 1, b or 1, a or 1 }
  changed()
end
function Texture:SetAtlas(atlas, useSize)
  self._path = "atlas:" .. tostring(atlas)
  self._color = nil
  changed()
end
function Texture:GetAtlas() local p = self._path return type(p) == "string" and p:match("^atlas:(.*)") end
function Texture:SetTexCoord(...)
  local n = select("#", ...)
  local a = { ... }
  if n >= 8 then
    -- ULx, ULy, LLx, LLy, URx, URy, LRx, LRy
    self._tc = { a[1], a[5], a[2], a[4] }
  else
    self._tc = { a[1] or 0, a[2] or 1, a[3] or 0, a[4] or 1 }
  end
  changed()
end
function Texture:GetTexCoord()
  local t = self._tc or { 0, 1, 0, 1 }
  return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4]
end
function Texture:SetGradient(orientation, minColor, maxColor)
  local function rgba(c)
    if type(c) ~= "table" then error("SetGradient: colors must be color objects", 3) end
    return { c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, c.a or c[4] or 1 }
  end
  local lo, hi = rgba(minColor), rgba(maxColor)
  if orientation == "VERTICAL" then self._vc = { hi, hi, lo, lo } -- min at the bottom
  elseif orientation == "HORIZONTAL" then self._vc = { lo, hi, lo, hi } -- min at the left
  else error("SetGradient: bad orientation", 2) end
  changed()
end
function Texture:SetDesaturated(v) self._desat = v and true or false; changed() end
function Texture:IsDesaturated() return self._desat end
function Texture:SetDesaturation(v) self._desat = (v or 0) > 0.5; changed() end
function Texture:SetRotation(rad) self._rot = rad; changed() end
function Texture:GetRotation() return self._rot or 0 end
function Texture:SetBlendMode(m) self._blend = m; changed() end
function Texture:GetBlendMode() return self._blend or "BLEND" end
function Texture:SetMask(path) self._mask = path; changed() end
function Texture:AddMaskTexture(m) self._mask = m and m._path; changed() end
function Texture:RemoveMaskTexture() self._mask = nil; changed() end
function Texture:SetHorizTile() end
function Texture:SetVertTile() end
function Texture:SetSnapToPixelGrid() end
function Texture:SetTexelSnappingBias() end
function Texture:IsObjectLoaded() return true end
classes.MaskTexture = nil
class("MaskTexture", "Texture")
class("Line", "Texture")
function classes.Line:SetStartPoint(p, rel, x, y) self._lstart = { p, rel, x or 0, y or 0 }; changed() end
function classes.Line:SetEndPoint(p, rel, x, y) self._lend = { p, rel, x or 0, y or 0 }; changed() end
function classes.Line:SetThickness(t) self._thick = t; changed() end

-- ---------- Font objects and font strings ----------

-- Shared font settings: Font objects (CreateFont), font strings and edit boxes all keep a _font table, and a
-- font object's settings show through until the region sets its own.
local function fontOf(o)
  local f = o._font or {}
  local obj = o._fontObj
  local function get(k)
    if f[k] ~= nil then return f[k] end
    local seen = 0
    while obj and seen < 10 do
      local of = obj._font or {}
      if of[k] ~= nil then return of[k] end
      obj = obj._fontObj
      seen = seen + 1
    end
    obj = o._fontObj
  end
  return get
end
SIM.fontOf = fontOf

local FontMixin = {}
function FontMixin:SetFont(file, size, flags)
  if type(file) ~= "string" or type(size) ~= "number" then return false end
  self._font = self._font or {}
  self._font.file, self._font.size, self._font.flags = file, size, flags or ""
  changed()
  return true
end
function FontMixin:GetFont()
  local get = fontOf(self)
  return get("file"), get("size"), get("flags")
end
function FontMixin:SetFontObject(obj)
  if type(obj) == "string" then obj = _G[obj] end
  self._fontObj = obj
  -- As in the game, for the chat log only (font strings keep their own SetJustifyH): the font object's alignment
  -- comes with it, and a font made with CreateFont centres. Perpetua's chat went centred on a text-size change.
  if self._font and self._type == "ScrollingMessageFrame" then self._font.jh = nil end
  changed()
end
function FontMixin:GetFontObject() return self._fontObj end
function FontMixin:SetTextColor(r, g, b, a) self._font = self._font or {}; self._font.color = { r or 1, g or 1, b or 1, a or 1 }; changed() end
function FontMixin:GetTextColor() local c = fontOf(self)("color") or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function FontMixin:SetShadowColor(r, g, b, a) self._font = self._font or {}; self._font.shadow = { r or 0, g or 0, b or 0, a or 1 }; changed() end
function FontMixin:GetShadowColor() local c = fontOf(self)("shadow") or { 0, 0, 0, 0 } return c[1], c[2], c[3], c[4] end
function FontMixin:SetShadowOffset(x, y) self._font = self._font or {}; self._font.shadowOff = { x or 0, y or 0 }; changed() end
function FontMixin:GetShadowOffset() local o = fontOf(self)("shadowOff") or { 0, 0 } return o[1], o[2] end
function FontMixin:SetJustifyH(j) self._font = self._font or {}; self._font.jh = j and j:upper() or "CENTER"; changed() end
function FontMixin:GetJustifyH() return fontOf(self)("jh") or "CENTER" end
function FontMixin:SetJustifyV(j) self._font = self._font or {}; self._font.jv = j and j:upper() or "MIDDLE"; changed() end
function FontMixin:GetJustifyV() return fontOf(self)("jv") or "MIDDLE" end
function FontMixin:SetSpacing(s) self._font = self._font or {}; self._font.spacing = s or 0; changed() end
function FontMixin:GetSpacing() return fontOf(self)("spacing") or 0 end
function FontMixin:CopyFontObject(src)
  if type(src) == "string" then src = _G[src] end
  if not src then return end
  local get = fontOf(src)
  self._font = self._font or {}
  for _, k in ipairs({ "file", "size", "flags", "color", "shadow", "shadowOff", "jh", "jv", "spacing" }) do
    if get(k) ~= nil then self._font[k] = get(k) end
  end
  changed()
end

local Font = class("Font")
for k, v in pairs(FontMixin) do Font[k] = v end
function Font:GetName() return self._name end
function Font:GetObjectType() return "Font" end
function Font:IsObjectType(t) return t == "Font" end

local FontString = class("FontString", "LayeredRegion")
for k, v in pairs(FontMixin) do FontString[k] = v end
function FontString:SetText(s)
  if s ~= nil and type(s) ~= "string" and type(s) ~= "number" then error("SetText: bad argument (" .. type(s) .. ")", 2) end
  s = s ~= nil and tostring(s) or ""
  if self._text ~= s then self._text = s; changed() end
end
function FontString:GetText() return self._text end
function FontString:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
function FontString:SetWordWrap(v) self._wrap = v and true or false; changed() end
function FontString:GetWordWrap() return self._wrap ~= false end
function FontString:SetNonSpaceWrap(v) self._nsw = v and true or false; changed() end
function FontString:CanNonSpaceWrap() return self._nsw end
function FontString:SetMaxLines(n) self._maxLines = n; changed() end
function FontString:GetMaxLines() return self._maxLines or 0 end
function FontString:SetIndentedWordWrap(v) self._indent = v; changed() end
function FontString:SetTextHeight(h) self._font = self._font or {}; self._font.size = h; changed() end
function FontString:GetLineHeight() return fontOf(self)("size") or 12 end
function FontString:GetNumLines() local _, _, n = SIM.textSize(self, true) return n end
function FontString:GetStringWidth() local w = SIM.textSize(self, false) return w end
function FontString:GetUnboundedStringWidth() local w = SIM.textSize(self, false) return w end
function FontString:GetStringHeight() local _, h = SIM.textSize(self, true) return h end
function FontString:IsTruncated()
  local w = SIM.textSize(self, false)
  return w > self:GetWidth() + 0.5
end
function FontString:SetFixedColor() end
function FontString:SetAlphaGradient() end

-- ---------- Frame ----------

local Frame = class("Frame", "Region")
SIM.Frame = Frame

-- Scripts: one handler plus hooks (HookScript runs after it).
function Frame:SetScript(name, fn)
  self._scripts = self._scripts or {}
  self._scripts[name] = fn
  if fn and (name == "OnEnter" or name == "OnLeave" or name == "OnMouseDown" or name == "OnMouseUp" or name == "OnDragStart") then
    if self._mouse == nil then self._mouse = true end
  end
  if fn and name == "OnMouseWheel" and self._wheel == nil then self._wheel = true end
  if name == "OnSizeChanged" or name == "OnUpdate" then SIM.watch(self, name, fn ~= nil) end
end
function Frame:GetScript(name)
  local s = self._scripts and self._scripts[name]
  local hooks = self._hooks and self._hooks[name]
  if hooks and #hooks > 0 then
    return function(...) if s then s(...) end for _, h in ipairs(hooks) do h(...) end end
  end
  return s
end
function Frame:HasScript(name) return true end
function Frame:HookScript(name, fn)
  self._hooks = self._hooks or {}
  self._hooks[name] = self._hooks[name] or {}
  table.insert(self._hooks[name], fn)
  if name == "OnEnter" or name == "OnLeave" or name == "OnMouseDown" or name == "OnMouseUp" then
    if self._mouse == nil then self._mouse = true end
  end
  if name == "OnSizeChanged" or name == "OnUpdate" then SIM.watch(self, name, true) end
end
-- Runs a script and its hooks, errors caught and reported.
function SIM.run(o, name, ...)
  local s = o._scripts and o._scripts[name]
  local r1, r2
  if s then r1, r2 = SIM.pcall(s, o, ...) end
  local hooks = o._hooks and o._hooks[name]
  if hooks then for _, h in ipairs(hooks) do SIM.pcall(h, o, ...) end end
  return r1, r2
end
function SIM.hasScript(o, name)
  return (o._scripts and o._scripts[name]) or (o._hooks and o._hooks[name] and #o._hooks[name] > 0)
end

function Frame:SetParent(p)
  if type(p) == "string" then p = _G[p] end
  if self._parent == p then return end
  local wasVisible = SIM.isVisible(self)
  local old = self._parent
  if old and old._kids then for i, k in ipairs(old._kids) do if k == self then table.remove(old._kids, i) break end end end
  self._parent = p
  if p then p._kids = p._kids or {}; table.insert(p._kids, self) end
  changed()
  local nowVisible = SIM.isVisible(self)
  if wasVisible ~= nowVisible then SIM.visibilityChanged(self, nowVisible) end
end
function Frame:GetChildren() return table.unpack(self._kids or {}) end
function Frame:GetNumChildren() return #(self._kids or {}) end
function Frame:GetRegions() return table.unpack(self._regions or {}) end
function Frame:GetNumRegions() return #(self._regions or {}) end

function Frame:SetScale(s) s = tonumber(s) or 1; if self._scale ~= s then self._scale = s; changed() end end
function Frame:GetScale() return self._scale or 1 end
function Frame:GetEffectiveScale() return SIM.scaleOf(self) end
function Frame:SetIgnoreParentScale(v) self._ignoreScale = v; changed() end
function Frame:SetIgnoreParentAlpha(v) self._ignoreAlpha = v; changed() end

local STRATA = { "WORLD", "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_INDEX = {}
for i, s in ipairs(STRATA) do STRATA_INDEX[s] = i end
SIM.STRATA_INDEX = STRATA_INDEX
function Frame:SetFrameStrata(s) if STRATA_INDEX[s] then self._strata = s; changed() end end
function Frame:GetFrameStrata()
  local o = self
  while o do if o._strata then return o._strata end o = o._parent end
  return "MEDIUM"
end
function Frame:SetFrameLevel(n) self._level = tonumber(n) or 0; changed() end
function Frame:GetFrameLevel()
  if self._level then return self._level end
  local p = self._parent
  return p and p.GetFrameLevel and (p:GetFrameLevel() + 1) or 0
end
function Frame:SetFixedFrameStrata() end
function Frame:SetFixedFrameLevel() end
function Frame:SetToplevel(v) self._toplevel = v and true or false end
function Frame:IsToplevel() return self._toplevel end
local raiseCounter = 0
function Frame:Raise() raiseCounter = raiseCounter + 1; self._raise = raiseCounter; changed() end
function Frame:Lower() self._raise = -1; changed() end

function Frame:EnableMouse(v) self._mouse = v and true or false end
function Frame:IsMouseEnabled() return self._mouse == true end
function Frame:EnableMouseMotion(v) self._mouse = v and true or self._mouse end
function Frame:IsMouseMotionEnabled() return self._mouse == true end
function Frame:EnableMouseWheel(v) self._wheel = v and true or false end
function Frame:IsMouseWheelEnabled() return self._wheel == true end
function Frame:SetMouseClickEnabled(v) self._mouse = v and true or false end
function Frame:SetMouseMotionEnabled(v) if v then self._mouse = true end end
function Frame:EnableKeyboard(v) self._kbd = v and true or false end
function Frame:IsKeyboardEnabled() return self._kbd end
function Frame:SetPropagateKeyboardInput(v)
  if InCombatLockdown and InCombatLockdown() and SIM.keyboardOwner ~= self then
    error("Frame:SetPropagateKeyboardInput(): can't be changed in combat", 2)
  end
  self._propagate = v and true or false
end
function Frame:GetPropagateKeyboardInput() return self._propagate end
function Frame:SetHitRectInsets(l, r, t, b) self._hit = { l or 0, r or 0, t or 0, b or 0 } end
function Frame:GetHitRectInsets() local h = self._hit or { 0, 0, 0, 0 } return h[1], h[2], h[3], h[4] end
function Frame:SetClipsChildren(v) self._clips = v and true or false; changed() end
function Frame:DoesClipChildren() return self._clips end
function Frame:SetMovable(v) self._movable = v and true or false end
function Frame:IsMovable() return self._movable end
function Frame:SetResizable(v) self._resizable = v end
function Frame:SetClampedToScreen(v) self._clamped = v and true or false end
function Frame:IsClampedToScreen() return self._clamped end
function Frame:SetClampRectInsets() end
function Frame:SetUserPlaced(v) self._userPlaced = v end
function Frame:IsUserPlaced() return self._userPlaced end
function Frame:SetDontSavePosition() end
function Frame:RegisterForDrag(...) self._drag = {}; for _, b in ipairs({ ... }) do self._drag[b] = true end end
function Frame:StartMoving()
  if not self._movable then error("Frame:StartMoving(): frame is not movable", 2) end
  SIM.startMoving(self)
end
function Frame:StartSizing() end
function Frame:StopMovingOrSizing() SIM.stopMoving(self) end
function Frame:SetID(n) self._idn = n end
function Frame:GetID() return self._idn or 0 end
function Frame:SetAttribute(k, v)
  self._attrs = self._attrs or {}
  self._attrs[k] = v
  if self._scripts and self._scripts.OnAttributeChanged then SIM.run(self, "OnAttributeChanged", k, v) end
end
function Frame:GetAttribute(k) return self._attrs and self._attrs[k] end
function Frame:SetAttributeNoHandler(k, v) self._attrs = self._attrs or {}; self._attrs[k] = v end

function Frame:RegisterEvent(e)
  if type(e) ~= "string" then error("RegisterEvent: bad event", 2) end
  if SIM.knownEvents and not SIM.knownEvents[e] then error("Frame:RegisterEvent(): Attempt to register unknown event \"" .. e .. "\"", 2) end
  self._events = self._events or {}
  self._events[e] = true
  SIM.listen(self, e)
  return true
end
function Frame:RegisterUnitEvent(e, ...) return self:RegisterEvent(e) end
function Frame:UnregisterEvent(e) if self._events then self._events[e] = nil end end
function Frame:UnregisterAllEvents() self._events = {} end
function Frame:IsEventRegistered(e) return self._events and self._events[e] or false end
function Frame:RegisterAllEvents() end

function Frame:CreateTexture(name, layer, template, sub)
  local t = new("Texture", name, self)
  t._parent = self
  t._layer = layer or "ARTWORK"
  t._sub = sub or 0
  self._regions = self._regions or {}
  table.insert(self._regions, t)
  changed()
  return t
end
function Frame:CreateMaskTexture(name, layer)
  local t = self:CreateTexture(name, layer)
  setmetatable(t, metas.MaskTexture)
  t._type = "MaskTexture"
  t._isMask = true
  return t
end
function Frame:CreateLine(name, layer)
  local t = self:CreateTexture(name, layer)
  setmetatable(t, metas.Line)
  t._type = "Line"
  return t
end
function Frame:CreateFontString(name, layer, inherits)
  local fs = new("FontString", name, self)
  fs._parent = self
  fs._layer = layer or "ARTWORK"
  fs._sub = 0
  fs._text = ""
  if inherits then fs:SetFontObject(inherits) end
  self._regions = self._regions or {}
  table.insert(self._regions, fs)
  changed()
  return fs
end

-- Animations: kept as objects so code that builds them works; they finish at once.
local AnimGroup = class("AnimationGroup")
function AnimGroup:CreateAnimation(kind)
  local a = setmetatable({ _id = 0 }, metas.Animation)
  self._anims = self._anims or {}
  table.insert(self._anims, a)
  return a
end
function AnimGroup:Play() self._playing = true; if self._scripts and self._scripts.OnFinished then SIM.pcall(self._scripts.OnFinished, self) end; self._playing = false end
function AnimGroup:Stop() self._playing = false end
function AnimGroup:IsPlaying() return self._playing end
function AnimGroup:SetScript(k, f) self._scripts = self._scripts or {}; self._scripts[k] = f end
function AnimGroup:SetLooping() end
function AnimGroup:GetParent() return self._parent end
class("Animation")
function classes.Animation:SetScript() end
function Frame:CreateAnimationGroup()
  local g = setmetatable({ _id = 0, _parent = self }, metas.AnimationGroup)
  return g
end

-- ---------- Button ----------

local Button = class("Button", "Frame")
function Button:SetEnabled(v)
  v = v and true or false
  if self._disabled == not v then return end
  self._disabled = not v
  changed()
  SIM.run(self, v and "OnEnable" or "OnDisable")
end
function Button:Enable() self:SetEnabled(true) end
function Button:Disable() self:SetEnabled(false) end
function Button:IsEnabled() return not self._disabled end
function Button:RegisterForClicks(...)
  self._clicks = {}
  for _, c in ipairs({ ... }) do self._clicks[c] = true end
end
function Button:RegisterForMouse() end
function Button:SetMotionScriptsWhileDisabled(v) self._motionDisabled = v and true or false end
function Button:GetMotionScriptsWhileDisabled() return self._motionDisabled end
function Button:LockHighlight() self._lockHL = true; changed() end
function Button:UnlockHighlight() self._lockHL = false; changed() end
function Button:SetButtonState(state, lock) self._pushed = state == "PUSHED"; changed() end
function Button:GetButtonState() return self._disabled and "DISABLED" or (self._pushed and "PUSHED" or "NORMAL") end
function Button:Click(button, down) SIM.click(self, button or "LeftButton", down) end
function Button:GetFontString() return self._fs end
function Button:SetFontString(fs) self._fs = fs end
local function buttonFS(self)
  if not self._fs then
    self._fs = self:CreateFontString(nil, "ARTWORK")
    self._fs:SetPoint("CENTER")
    self._fs:SetFontObject(self._normalFont or GameFontNormal)
  end
  return self._fs
end
function Button:SetText(s) buttonFS(self):SetText(s) end
function Button:GetText() return self._fs and self._fs:GetText() end
function Button:SetFormattedText(f, ...) buttonFS(self):SetText(string.format(f, ...)) end
function Button:GetTextWidth() return self._fs and self._fs:GetStringWidth() or 0 end
function Button:SetNormalFontObject(f) self._normalFont = f; if self._fs then self._fs:SetFontObject(f) end end
function Button:SetHighlightFontObject(f) self._hlFont = f end
function Button:SetDisabledFontObject(f) self._disFont = f end
function Button:GetNormalFontObject() return self._normalFont end
local function stateTexture(self, key, layer, tex)
  local t = self[key]
  if type(tex) == "table" then
    t = tex
    t:SetDrawLayer(layer)
  else
    if not t then t = self:CreateTexture(nil, layer); t:SetAllPoints() end
    if tex then t:SetTexture(tex) end
  end
  if #t._pts == 0 then t:SetAllPoints() end
  t._state = key
  self[key] = t
  return t
end
function Button:SetNormalTexture(t) stateTexture(self, "_normalTex", "ARTWORK", t) end
function Button:SetPushedTexture(t) stateTexture(self, "_pushedTex", "ARTWORK", t) end
function Button:SetDisabledTexture(t) stateTexture(self, "_disabledTex", "ARTWORK", t) end
function Button:SetHighlightTexture(t, blend) local x = stateTexture(self, "_hlTex", "HIGHLIGHT", t); if blend then x:SetBlendMode(blend) end end
function Button:SetNormalAtlas(a) stateTexture(self, "_normalTex", "ARTWORK"):SetAtlas(a) end
function Button:SetPushedAtlas(a) stateTexture(self, "_pushedTex", "ARTWORK"):SetAtlas(a) end
function Button:SetHighlightAtlas(a) stateTexture(self, "_hlTex", "HIGHLIGHT"):SetAtlas(a) end
function Button:SetDisabledAtlas(a) stateTexture(self, "_disabledTex", "ARTWORK"):SetAtlas(a) end
function Button:GetNormalTexture() return self._normalTex end
function Button:GetPushedTexture() return self._pushedTex end
function Button:GetHighlightTexture() return self._hlTex end
function Button:GetDisabledTexture() return self._disabledTex end
function Button:SetPushedTextOffset() end

local CheckButton = class("CheckButton", "Button")
function CheckButton:SetChecked(v) v = v and true or false; if self._checked ~= v then self._checked = v; changed() end end
function CheckButton:GetChecked() return self._checked == true end
function CheckButton:SetCheckedTexture(t) stateTexture(self, "_checkedTex", "ARTWORK", t) end
function CheckButton:SetDisabledCheckedTexture(t) stateTexture(self, "_disCheckedTex", "ARTWORK", t) end
function CheckButton:GetCheckedTexture() return self._checkedTex end

-- ---------- EditBox ----------

local EditBox = class("EditBox", "Frame")
for k, v in pairs(FontMixin) do EditBox[k] = v end
local function setEditText(self, s, userInput)
  s = s ~= nil and tostring(s) or ""
  if self._maxLetters and self._maxLetters > 0 and utf8.len(s) and utf8.len(s) > self._maxLetters then
    s = s:sub(1, utf8.offset(s, self._maxLetters + 1) - 1)
  end
  if self._numeric then s = s:gsub("%D", "") end
  if not self._multi then s = s:gsub("\n", "") end
  local old = self._text or ""
  self._text = s
  self._cursor = #s
  self._textVersion = (self._textVersion or 0) + (userInput and 0 or 1)
  changed()
  if old ~= s or not userInput then SIM.run(self, "OnTextChanged", userInput and true or false) end
end
SIM.setEditText = setEditText
function EditBox:SetText(s) setEditText(self, s, false) end
function EditBox:GetText() return self._text or "" end
function EditBox:Insert(s)
  local t, c = self._text or "", self._cursor or #(self._text or "")
  local new = t:sub(1, c) .. tostring(s) .. t:sub(c + 1)
  setEditText(self, new, false)
  self._cursor = c + #tostring(s)
end
function EditBox:GetNumber() return tonumber(self._text) or 0 end
function EditBox:SetNumber(n) self:SetText(tostring(n)) end
function EditBox:SetNumeric(v) self._numeric = v and true or false end
function EditBox:IsNumeric() return self._numeric end
function EditBox:SetMaxLetters(n) self._maxLetters = n end
function EditBox:GetMaxLetters() return self._maxLetters or 0 end
function EditBox:SetMaxBytes(n) self._maxBytes = n end
function EditBox:GetNumLetters() return utf8.len(self._text or "") or #(self._text or "") end
function EditBox:SetMultiLine(v) self._multi = v and true or false; changed() end
function EditBox:IsMultiLine() return self._multi == true end
function EditBox:SetAutoFocus(v) self._autoFocus = v and true or false end
function EditBox:IsAutoFocus() return self._autoFocus ~= false end
function EditBox:SetFocus() SIM.setFocus(self) end
function EditBox:ClearFocus() if SIM.focus == self then SIM.setFocus(nil) end end
function EditBox:HasFocus() return SIM.focus == self end
function EditBox:HighlightText(a, b)
  local len = #(self._text or "")
  self._sel = { a or 0, (b == nil or b < 0) and len or b }
  self._selVersion = (self._selVersion or 0) + 1
  changed()
end
function EditBox:SetCursorPosition(n) self._cursor = n; self._cursorVersion = (self._cursorVersion or 0) + 1; changed() end
function EditBox:GetCursorPosition() return self._cursor or #(self._text or "") end
function EditBox:SetTextInsets(l, r, t, b) self._insets = { l or 0, r or 0, t or 0, b or 0 }; changed() end
function EditBox:GetTextInsets() local i = self._insets or { 0, 0, 0, 0 } return i[1], i[2], i[3], i[4] end
function EditBox:SetHistoryLines() end
function EditBox:AddHistoryLine() end
function EditBox:SetAltArrowKeyMode() end
function EditBox:SetBlinkSpeed() end
function EditBox:SetCountInvisibleLetters() end
function EditBox:SetSecureText() end
function EditBox:SetEnabled(v) self._disabled = not v; changed() end
function EditBox:Enable() self:SetEnabled(true) end
function EditBox:Disable() self:SetEnabled(false) end
function EditBox:IsEnabled() return not self._disabled end
function EditBox:SetHyperlinksEnabled() end
function EditBox:IsInIMECompositionMode() return false end
function EditBox:SetPassword(v) self._password = v end

-- ---------- ScrollFrame ----------

local ScrollFrame = class("ScrollFrame", "Frame")
function ScrollFrame:SetScrollChild(child)
  if self._child then self._child._scrollParent = nil end
  self._child = child
  if child then
    child._scrollParent = self
    if child._parent ~= self then child:SetParent(self) end
  end
  changed()
end
function ScrollFrame:GetScrollChild() return self._child end
function ScrollFrame:SetVerticalScroll(v)
  v = tonumber(v) or 0
  if self._vs ~= v then self._vs = v; changed() end
  SIM.run(self, "OnVerticalScroll", v)
end
function ScrollFrame:GetVerticalScroll() return self._vs or 0 end
function ScrollFrame:SetHorizontalScroll(v) self._hs = tonumber(v) or 0; changed(); SIM.run(self, "OnHorizontalScroll", self._hs) end
function ScrollFrame:GetHorizontalScroll() return self._hs or 0 end
function ScrollFrame:GetVerticalScrollRange()
  local c = self._child
  if not c then return 0 end
  return max(0, c:GetHeight() - self:GetHeight())
end
function ScrollFrame:GetHorizontalScrollRange()
  local c = self._child
  if not c then return 0 end
  return max(0, c:GetWidth() - self:GetWidth())
end
function ScrollFrame:UpdateScrollChildRect() changed() end

-- ---------- Slider ----------

local Slider = class("Slider", "Frame")
function Slider:SetMinMaxValues(lo, hi)
  self._min, self._max = lo or 0, hi or 0
  if (self._value or 0) < self._min then self:SetValue(self._min) elseif (self._value or 0) > self._max then self:SetValue(self._max) end
  changed()
  SIM.run(self, "OnMinMaxChanged", self._min, self._max)
end
function Slider:GetMinMaxValues() return self._min or 0, self._max or 0 end
function Slider:SetValue(v, userInput)
  v = max(self._min or 0, min(self._max or 0, tonumber(v) or 0))
  if self._value == v then return end
  self._value = v
  changed()
  SIM.run(self, "OnValueChanged", v, userInput and true or false)
end
function Slider:GetValue() return self._value or 0 end
function Slider:SetValueStep(s) self._step = s end
function Slider:GetValueStep() return self._step or 0 end
function Slider:SetObeyStepOnDrag() end
function Slider:SetStepsPerPage() end
function Slider:SetOrientation(o) self._orient = o end
function Slider:GetOrientation() return self._orient or "HORIZONTAL" end
function Slider:SetThumbTexture(t)
  if type(t) ~= "table" then local x = self:CreateTexture(nil, "OVERLAY"); x:SetTexture(t); t = x end
  self._thumb = t
  changed()
end
function Slider:GetThumbTexture() return self._thumb end
function Slider:SetEnabled(v) self._disabled = not v; changed() end
function Slider:Enable() self:SetEnabled(true) end
function Slider:Disable() self:SetEnabled(false) end
function Slider:IsEnabled() return not self._disabled end

local StatusBar = class("StatusBar", "Frame")
function StatusBar:SetMinMaxValues(lo, hi) self._min, self._max = lo, hi; changed() end
function StatusBar:GetMinMaxValues() return self._min or 0, self._max or 1 end
function StatusBar:SetValue(v) self._value = v; changed() end
function StatusBar:GetValue() return self._value or 0 end
function StatusBar:SetStatusBarTexture(t)
  if type(t) ~= "table" then local x = self:CreateTexture(nil, "ARTWORK"); x:SetTexture(t); t = x end
  self._bar = t; changed()
end
function StatusBar:GetStatusBarTexture() return self._bar end
function StatusBar:SetStatusBarColor(r, g, b, a) if self._bar then self._bar:SetVertexColor(r, g, b, a) end end

-- ---------- ScrollingMessageFrame ----------

local SMF = class("ScrollingMessageFrame", "Frame")
for k, v in pairs(FontMixin) do SMF[k] = v end
local function smfAdd(self, text, r, g, b, front)
  if text == nil then return end
  self._lines = self._lines or {}
  local line = { text = tostring(text), c = { r or 1, g or 1, b or 1 } }
  if front then table.insert(self._lines, 1, line) else table.insert(self._lines, line) end
  local cap = self._maxLines or 120
  while #self._lines > cap do
    if front then table.remove(self._lines) else table.remove(self._lines, 1) end
  end
  if not front and (self._offset or 0) > 0 then self._offset = self._offset + 1 end
  changed()
end
function SMF:AddMessage(text, r, g, b) smfAdd(self, text, r, g, b, false) end
function SMF:BackFillMessage(text, r, g, b) smfAdd(self, text, r, g, b, true) end
function SMF:Clear() self._lines = {}; self._offset = 0; changed() end
function SMF:GetNumMessages() return #(self._lines or {}) end
function SMF:GetMessageInfo(i) local l = (self._lines or {})[i] if l then return l.text, l.c[1], l.c[2], l.c[3] end end
function SMF:SetMaxLines(n) self._maxLines = n end
function SMF:GetMaxLines() return self._maxLines or 120 end
function SMF:SetFading(v) self._fading = v end
function SMF:SetFadeDuration() end
function SMF:SetTimeVisible() end
function SMF:SetInsertMode(m) self._insert = m end
function SMF:SetHyperlinksEnabled(v) self._links = v and true or false; if v and self._mouse == nil then self._mouse = true end end
function SMF:GetHyperlinksEnabled() return self._links end
function SMF:SetIndentedWordWrap(v) self._indent = v end
function SMF:SetTextCopyable() end
function SMF:GetScrollOffset() return self._offset or 0 end
function SMF:SetScrollOffset(n) self._offset = max(0, min(n or 0, self:GetMaxScrollRange())); changed() end
function SMF:GetMaxScrollRange() return max(0, #(self._lines or {}) - 1) end
function SMF:ScrollUp() self:SetScrollOffset((self._offset or 0) + 1) end
function SMF:ScrollDown() self:SetScrollOffset((self._offset or 0) - 1) end
function SMF:PageUp() self:SetScrollOffset((self._offset or 0) + 10) end
function SMF:PageDown() self:SetScrollOffset((self._offset or 0) - 10) end
function SMF:ScrollToTop() self:SetScrollOffset(self:GetMaxScrollRange()) end
function SMF:ScrollToBottom() self:SetScrollOffset(0) end
function SMF:AtBottom() return (self._offset or 0) == 0 end
function SMF:AtTop() return (self._offset or 0) >= self:GetMaxScrollRange() end
function SMF:SetOnDisplayRefreshedCallback() end

class("Cooldown", "Frame")
class("Model", "Frame")
class("PlayerModel", "Frame")
class("SimpleHTML", "Frame")
class("MessageFrame", "ScrollingMessageFrame")

-- ---------- GameTooltip ----------

local Tooltip = class("GameTooltip", "Frame")
function Tooltip:SetOwner(owner, anchor, x, y)
  self._owner, self._anchor, self._ax, self._ay = owner, anchor or "ANCHOR_LEFT", x or 0, y or 0
  self._lines = {}
  self._minW = nil
  self:Hide()
end
function Tooltip:GetOwner() return self._owner end
function Tooltip:IsOwned(f) return self._owner == f and self._shown end
function Tooltip:SetAnchorType(a, x, y) self._anchor, self._ax, self._ay = a, x or 0, y or 0 end
function Tooltip:GetAnchorType() return self._anchor end
function Tooltip:ClearLines() self._lines = {}; changed() end
function Tooltip:AddLine(text, r, g, b, wrap)
  if text == nil then return end
  self._lines = self._lines or {}
  table.insert(self._lines, { l = tostring(text), lc = { r or 1, g or 0.82, b or 0 }, wrap = wrap and true or false })
  changed()
end
function Tooltip:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
  self._lines = self._lines or {}
  table.insert(self._lines, { l = tostring(left or ""), r = tostring(right or ""), lc = { lr or 1, lg or 0.82, lb or 0 }, rc = { rr or 1, rg or 0.82, rb or 0 } })
  changed()
end
function Tooltip:SetText(text, r, g, b, a, wrap)
  self._lines = { { l = tostring(text or ""), lc = { r or 1, g or 0.82, b or 0 }, wrap = wrap and true or false } }
  changed()
end
function Tooltip:NumLines() return #(self._lines or {}) end
function Tooltip:SetMinimumWidth(w) self._minW = w end
function Tooltip:SetPadding() end
function Tooltip:AddTexture() end
function Tooltip:SetHyperlink(link)
  if not SIM.tooltipLink then error("SetHyperlink: unknown link", 2) end
  self._lines = {}
  SIM.tooltipLink(self, link)
  changed()
end
function Tooltip:SetItemByID(id) self:SetHyperlink("item:" .. tostring(id)) end
function Tooltip:SetUnit() end
function Tooltip:SetSpellByID(id) self:SetText("Spell " .. tostring(id)) end
function Tooltip:FadeOut() self:Hide() end
function Tooltip:Show()
  Region.Show(self)
  changed()
end
function Tooltip:Hide()
  Region.Hide(self)
  if self._shown == false then self._owner = self._owner end
end

-- ---------- CreateFrame and the templates the addon uses ----------

SIM.templates = {}
local KINDS = { Frame = true, Button = true, CheckButton = true, EditBox = true, ScrollFrame = true, Slider = true,
  StatusBar = true, ScrollingMessageFrame = true, GameTooltip = true, Cooldown = true, Model = true, PlayerModel = true,
  SimpleHTML = true, MessageFrame = true }

function CreateFrame(kind, name, parent, template, id)
  if not KINDS[kind] then error("CreateFrame: unknown frame type '" .. tostring(kind) .. "'", 2) end
  if type(parent) == "string" then parent = _G[parent] end
  local f = new(kind, name, parent)
  f._kind = kind
  if parent then f:SetParent(parent) end
  if kind == "Button" or kind == "CheckButton" then f._mouse = true; f._clicks = { LeftButtonUp = true } end
  if kind == "EditBox" then f._mouse = true; f._text = ""; f._autoFocus = true; f._kbd = true end
  if kind == "Slider" then f._mouse = true; f._min, f._max, f._value = 0, 0, 0 end
  if id then f:SetID(id) end
  if template then
    for t in tostring(template):gmatch("[^,%s]+") do
      local build = SIM.templates[t]
      if build then build(f, parent) else missing("template", t) end
    end
  end
  if kind == "EditBox" and f._autoFocus and SIM.isVisible(f) then SIM.setFocus(f) end
  return f
end

function CreateFont(name)
  local f = new("Font", name)
  f._font = {}
  return f
end

function CreateColor(r, g, b, a)
  local c = { r = r or 1, g = g or 1, b = b or 1, a = a or 1 }
  function c:GetRGB() return self.r, self.g, self.b end
  function c:GetRGBA() return self.r, self.g, self.b, self.a end
  function c:GetRGBAsBytes() return floor(self.r * 255), floor(self.g * 255), floor(self.b * 255) end
  function c:GenerateHexColor() return string.format("ff%02x%02x%02x", self.r * 255, self.g * 255, self.b * 255) end
  function c:GenerateHexColorMarkup() return "|c" .. self:GenerateHexColor() end
  function c:WrapTextInColorCode(s) return "|c" .. self:GenerateHexColor() .. s .. "|r" end
  function c:SetRGBA(r2, g2, b2, a2) self.r, self.g, self.b, self.a = r2, g2, b2, a2 or 1 end
  function c:SetRGB(r2, g2, b2) self.r, self.g, self.b = r2, g2, b2 end
  return c
end

-- ---------- visibility ----------

function SIM.isVisible(o)
  while o do
    if not o._shown then return false end
    if o == UIParent then return SIM.uiShown ~= false end
    o = o._parent
  end
  return true
end
function SIM.parentVisible(o)
  local p = o._parent
  return p == nil or SIM.isVisible(p)
end
-- o became visible (or hidden): OnShow / OnHide for it and every shown frame under it, top down.
function SIM.visibilityChanged(o, nowVisible)
  if o._kind then
    if nowVisible then
      SIM.run(o, "OnShow")
      if o._kind == "EditBox" and o._autoFocus then SIM.setFocus(o) end
    else
      SIM.run(o, "OnHide")
      if SIM.focus == o then SIM.setFocus(nil) end
      if SIM.moving == o then SIM.moving = nil end
    end
  end
  for _, k in ipairs(o._kids or {}) do
    if k._shown then SIM.visibilityChanged(k, nowVisible) end
  end
end

-- ---------- scale ----------

function SIM.scaleOf(o)
  local s = 1
  while o do
    if o._scale then s = s * o._scale end
    if o._ignoreScale then break end
    o = o._parent
  end
  return s
end

-- ---------- text measurement (through the page) ----------

local measureCache = {}
local measureCount = 0
local function measure(file, size, flags, text, width, wrap, nsw, spacing, maxLines, indent)
  local key = table.concat({ file or "", size or 0, text, width or -1, wrap and 1 or 0, nsw and 1 or 0, spacing or 0, maxLines or 0, indent and 1 or 0 }, "\1")
  local hit = measureCache[key]
  if hit then return hit[1], hit[2], hit[3] end
  local w, h, n
  if JS_measure then
    local res = JS_measure(file or "", size or 12, flags or "", text, width or -1, wrap and true or false, nsw and true or false, spacing or 0, maxLines or 0, indent and true or false)
    local a, b, c = tostring(res):match("^(%S+) (%S+) (%S+)")
    w, h, n = tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 1
  else
    -- Headless (native Lua): a rough guess so layout still runs.
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "WW"):gsub("|H.-|h(.-)|h", "%1")
    w = #plain * (size or 12) * 0.5
    n = 1
    if wrap and width and width > 0 and w > width then n = math.ceil(w / width); w = width end
    if maxLines and maxLines > 0 then n = min(n, maxLines) end
    h = text == "" and 0 or n * (size or 12) + (n - 1) * (spacing or 0)
  end
  measureCount = measureCount + 1
  if measureCount > 20000 then measureCache = {}; measureCount = 0 end
  measureCache[key] = { w, h, n }
  return w, h, n
end
SIM.measure = measure

-- A font string's text size in its own units. withHeight: lay it out at its current width (wrapping).
function SIM.textSize(fs, withHeight, knownWidth)
  local get = fontOf(fs)
  local text = fs._text or ""
  if text == "" then return 0, 0, 0 end
  local file, size, flags = get("file"), get("size") or 12, get("flags")
  local wrap = fs._wrap ~= false
  local width
  if withHeight then
    width = knownWidth
    if not width then
      local r = SIM.rect(fs)
      if r then width = (r[3] - r[1]) / SIM.scaleOf(fs) end
    end
  end
  local constrained = width and SIM.widthConstrained(fs)
  return measure(file, size, flags, text, constrained and width or -1, wrap and constrained, fs._nsw, get("spacing") or 0, fs._maxLines, fs._indent)
end

-- ---------- layout: rects ----------

local POINT_ORDER = { TOPLEFT = 1, TOP = 2, TOPRIGHT = 3, LEFT = 4, CENTER = 5, RIGHT = 6, BOTTOMLEFT = 7, BOTTOM = 8, BOTTOMRIGHT = 9 }
local function hpart(point) return point:find("LEFT") and "L" or (point:find("RIGHT") and "R" or "C") end
local function vpart(point) return point:find("TOP") and "T" or (point:find("BOTTOM") and "B" or "C") end
local function anchorX(r, point) local h = hpart(point) return h == "L" and r[1] or (h == "R" and r[3] or (r[1] + r[3]) / 2) end
local function anchorY(r, point) local v = vpart(point) return v == "T" and r[4] or (v == "B" and r[2] or (r[2] + r[4]) / 2) end

function SIM.widthConstrained(o)
  if o._w and o._w > 0 then return true end
  local hasL, hasR = false, false
  for _, p in ipairs(o._pts) do
    local h = hpart(p[1])
    if h == "L" then hasL = true elseif h == "R" then hasR = true end
  end
  return hasL and hasR
end

local resolving = {}
function SIM.rect(o)
  if o == UIParent then return SIM.screenRect end
  if o._rg == gen then return o._rc end
  if resolving[o] then return nil end -- anchor loop
  resolving[o] = true
  local r = SIM.computeRect(o)
  resolving[o] = nil
  o._rc, o._rg = r, gen
  return r
end

function SIM.computeRect(o)
  local s = SIM.scaleOf(o)
  local sp = o._scrollParent
  if sp then
    -- A scroll child sits at the scroll frame's top left, moved by the scroll offset; its size is its own.
    local pr = SIM.rect(sp)
    if not pr then return nil end
    local w = (o._w or 0) * s
    local h = (o._h or 0) * s
    if o._kind == "EditBox" and o._multi then h = max(h, SIM.editHeight(o) * s) end
    local l = pr[1] - (sp._hs or 0) * SIM.scaleOf(sp)
    local t = pr[4] + (sp._vs or 0) * SIM.scaleOf(sp)
    return { l, t - h, l + w, t }
  end
  -- Points in the client's order (TOPLEFT ... BOTTOMRIGHT); when two set the same edge or centre line, the
  -- first wins (a LEFT anchor's height beats a RIGHT anchor's).
  local L, R, CX, T, B, CY
  local pts = o._pts
  if #pts > 1 then
    pts = { table.unpack(pts) }
    table.sort(pts, function(a, b) return POINT_ORDER[a[1]] < POINT_ORDER[b[1]] end)
  end
  for _, p in ipairs(pts) do
    local rel = p[2]
    local rr = rel and SIM.rect(rel)
    if rr then
      local x = anchorX(rr, p[3]) + p[4] * s
      local y = anchorY(rr, p[3]) + p[5] * s
      local h, v = hpart(p[1]), vpart(p[1])
      if h == "L" then L = L or x elseif h == "R" then R = R or x else CX = CX or x end
      if v == "T" then T = T or y elseif v == "B" then B = B or y else CY = CY or y end
    end
  end
  if not (L or R or CX) or not (T or B or CY) then return nil end
  local isText = o._type == "FontString"
  -- width
  local l, r
  if L and R then l, r = L, R
  else
    local w = (o._w and o._w > 0) and o._w * s or nil
    if not w then
      if isText then w = (SIM.textSize(o, false)) * s
      else w = 0 end
    end
    if L then l, r = L, L + w elseif R then l, r = R - w, R else l, r = CX - w / 2, CX + w / 2 end
  end
  -- height
  local b, t
  if T and B then b, t = B, T
  else
    local h = (o._h and o._h > 0) and o._h * s or nil
    if not h and o._kind == "EditBox" and o._multi then h = SIM.editHeight(o) * s end
    if not h then
      if isText then
        local _, th = SIM.textSize(o, true, (r - l) / s)
        h = th * s
      else h = 0 end
    end
    if T then b, t = T - h, T elseif B then b, t = B, B + h else b, t = CY - h / 2, CY + h / 2 end
  end
  return { l, b, r, t }
end

-- A multi-line edit box grows with its text.
function SIM.editHeight(e)
  local get = fontOf(e)
  local ins = e._insets or { 0, 0, 0, 0 }
  local w = (e._w and e._w > 0) and e._w or 200
  local text = (e._text or "") == "" and " " or e._text
  if text:sub(-1) == "\n" then text = text .. " " end
  local _, h = measure(get("file"), get("size") or 12, get("flags"), text, w - ins[1] - ins[2], true, true, get("spacing") or 0, 0, false)
  return max(e._h or 0, h + ins[3] + ins[4])
end

-- ---------- watchers: OnSizeChanged, OnUpdate ----------

local sizeWatch, updateWatch = {}, {}
function SIM.watch(o, name, on)
  local set = name == "OnSizeChanged" and sizeWatch or updateWatch
  set[o] = on and true or nil
end
SIM.updateWatch = updateWatch

-- Fires OnSizeChanged for visible frames whose size moved, until things settle; keeps template scroll bars in
-- step with their scroll range.
function SIM.settle()
  for pass = 1, 8 do
    local fired = false
    for o in pairs(sizeWatch) do
      if SIM.isVisible(o) then
        local r = SIM.rect(o)
        if r then
          local s = SIM.scaleOf(o)
          local w, h = (r[3] - r[1]) / s, (r[4] - r[2]) / s
          if not o._lastW or abs(o._lastW - w) > 0.01 or abs(o._lastH - h) > 0.01 then
            o._lastW, o._lastH = w, h
            SIM.run(o, "OnSizeChanged", w, h)
            fired = true
          end
        end
      end
    end
    if SIM.updateScrollBars then if SIM.updateScrollBars() then fired = true end end
    if not fired then break end
  end
end

-- ---------- events ----------

local listeners = {} -- event -> ordered list of frames
function SIM.listen(f, e)
  local l = listeners[e]
  if not l then l = {}; listeners[e] = l end
  for _, x in ipairs(l) do if x == f then return end end
  l[#l + 1] = f
end
function SIM.fire(event, ...)
  local l = listeners[event]
  if not l then return end
  local copy = { table.unpack(l) }
  for _, f in ipairs(copy) do
    if f._events and f._events[event] then SIM.run(f, "OnEvent", event, ...) end
  end
end
_G.SIM_fire = SIM.fire

-- ---------- focus ----------

function SIM.setFocus(e)
  if SIM.focus == e then return end
  local old = SIM.focus
  SIM.focus = e
  changed()
  if old then SIM.run(old, "OnEditFocusLost") end
  if e then e._cursor = #(e._text or ""); SIM.run(e, "OnEditFocusGained") end
end

-- ---------- moving frames ----------

function SIM.startMoving(f)
  local r = SIM.rect(f)
  if not r or not SIM.mouseX then return end
  SIM.moving = f
  SIM.moveOffset = { SIM.mouseX - r[1], SIM.mouseY - r[2] }
end
function SIM.stopMoving(f)
  if SIM.moving == f then SIM.moving = nil end
end
function SIM.moveTo(x, y)
  local f = SIM.moving
  local r = SIM.rect(f)
  if not r then return end
  local w, h = r[3] - r[1], r[4] - r[2]
  local l, b = x - SIM.moveOffset[1], y - SIM.moveOffset[2]
  if f._clamped then
    local sr = SIM.screenRect
    l = max(sr[1], min(l, sr[3] - w))
    b = max(sr[2], min(b, sr[4] - h))
  end
  local s = SIM.scaleOf(f)
  f._pts = {}
  f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l / s, b / s)
end

-- ---------- clicks ----------

-- The secure templates do their thing (macro text, clicking another button) and log it: the sim can't run
-- Blizzard's protected actions, but it shows what would happen.
function SIM.click(b, button, down)
  if b._disabled then return end
  SIM.run(b, "PreClick", button, down)
  if b._kind == "CheckButton" then b:SetChecked(not b._checked) end
  if b._secure then SIM.secureAction(b, button) end
  SIM.run(b, "OnClick", button, down)
  SIM.run(b, "PostClick", button, down)
end

-- ---------- the UIParent ----------

UIParent = new("Frame", "UIParent")
UIParent._kind = "Frame"
UIParent._level = 0
SIM.screenRect = { 0, 0, 1280, 800 }
function SIM.resize(w, h)
  SIM.screenRect = { 0, 0, w, h }
  changed()
end
WorldFrame = new("Frame", "WorldFrame")
WorldFrame._kind = "Frame"
WorldFrame:SetAllPoints(UIParent)
