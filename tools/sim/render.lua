-- The simulator's input and drawing: Blizzard templates the addon uses (scroll frame with its bar, check button,
-- secure action button), hit testing, mouse / keyboard / edit box / menu / hyperlink handling, and the display
-- list (JSON) the page draws. Every SIM_* function here is called by the page and returns the next frame to draw
-- (or "" when nothing changed).
local SIM = SIM
local floor, max, min = math.floor, math.max, math.min

-- ---------- templates ----------

local scrollFrames = setmetatable({}, { __mode = "k" })
local sliders = setmetatable({}, { __mode = "k" })

SIM.templates.UIPanelScrollFrameTemplate = function(sf)
  local bar = CreateFrame("Slider", sf._name and (sf._name .. "ScrollBar") or nil, sf)
  bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 6, -16)
  bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 6, 16)
  bar:SetWidth(16)
  bar:SetOrientation("VERTICAL")
  bar:SetValueStep(1)
  local track = bar:CreateTexture(nil, "BACKGROUND"); track:SetAllPoints(); track:SetTexture("sim:track")
  local thumb = bar:CreateTexture(nil, "OVERLAY"); thumb:SetSize(16, 24); thumb:SetTexture("sim:thumb")
  bar:SetThumbTexture(thumb)
  local function arrow(dir)
    local b = CreateFrame("Button", nil, bar)
    b:SetSize(16, 16)
    if dir == "up" then b:SetPoint("BOTTOM", bar, "TOP", 0, 0) else b:SetPoint("TOP", bar, "BOTTOM", 0, 0) end
    b:SetNormalTexture("sim:scroll-" .. dir)
    b:SetDisabledTexture("sim:scroll-" .. dir .. "-disabled")
    b:SetHighlightTexture("sim:scroll-hl")
    b:SetScript("OnClick", function()
      local step = max(1, (sf:GetHeight() or 0) / 2)
      bar:SetValue(bar:GetValue() + (dir == "up" and -step or step), true)
    end)
    return b
  end
  bar.ScrollUpButton, bar.ScrollDownButton = arrow("up"), arrow("down")
  bar:SetScript("OnValueChanged", function(self, v) sf:SetVerticalScroll(v) end)
  sf.ScrollBar = bar
  if sf._name then _G[sf._name .. "ScrollBar"] = bar end
  sf:SetScript("OnVerticalScroll", function(self, v)
    if math.abs(bar:GetValue() - v) > 0.5 then bar:SetValue(v) end
  end)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local step = max(1, (self:GetHeight() or 0) / 2)
    bar:SetValue(bar:GetValue() - delta * step, true)
  end)
  scrollFrames[sf] = true
  sliders[bar] = true
end
SIM.templates.ScrollFrameTemplate = SIM.templates.UIPanelScrollFrameTemplate

SIM.templates.UICheckButtonTemplate = function(c)
  c:SetSize(32, 32)
  c:SetNormalTexture("sim:checkbox")
  c:SetPushedTexture("sim:checkbox")
  c:SetHighlightTexture("sim:checkbox-hl")
  c:SetCheckedTexture("sim:check")
  c:SetDisabledCheckedTexture("sim:check-disabled")
  local fs = c:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
  fs:SetPoint("LEFT", c, "RIGHT", -2, 0)
  c.Text, c.text = fs, fs
end
SIM.templates.ChatConfigCheckButtonTemplate = SIM.templates.UICheckButtonTemplate

SIM.templates.SecureActionButtonTemplate = function(b)
  b._secure = true
  -- Protected: insecure code can't show, hide, move or change it in combat (the game blocks it and blames the addon).
  for _, m in ipairs({ "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "SetAttribute", "SetParent", "EnableMouse" }) do
    local orig = b[m]
    b[m] = function(self, ...)
      if InCombatLockdown() then
        SIM.log("blocked", "ADDON_ACTION_BLOCKED: Perpetua tried " .. (self._name or "a secure button") .. ":" .. m .. "() in combat")
        SIM.fire("ADDON_ACTION_BLOCKED", "Perpetua", (self._name or "?") .. ":" .. m .. "()")
        return
      end
      return orig(self, ...)
    end
  end
end
SIM.templates.SecureHandlerBaseTemplate = function() end
SIM.templates.SecureHandlerClickTemplate = function() end
SIM.templates.SecureHandlerStateTemplate = function() end
SIM.templates.InsecureActionButtonTemplate = SIM.templates.SecureActionButtonTemplate

SIM.templates.BackdropTemplate = function(f)
  function f:SetBackdrop(b) self._backdrop = b; SIM.changed() end
  function f:SetBackdropColor(r, g, b, a)
    self._bdBg = self._bdBg or self:CreateTexture(nil, "BACKGROUND", nil, -8)
    self._bdBg:SetAllPoints(); self._bdBg:SetColorTexture(r, g, b, a)
  end
  function f:SetBackdropBorderColor() end
  function f:ApplyBackdrop() end
end

-- Template scroll bars follow their scroll range; slider thumbs follow their value. True if anything moved.
function SIM.updateScrollBars()
  local moved = false
  for sf in pairs(scrollFrames) do
    if SIM.isVisible(sf) then
      local bar = sf.ScrollBar
      local range = floor(sf:GetVerticalScrollRange() + 0.5)
      local lo, hi = bar:GetMinMaxValues()
      if hi ~= range then
        bar:SetMinMaxValues(0, range)
        SIM.run(sf, "OnScrollRangeChanged", 0, range)
        moved = true
      end
      local v = bar:GetValue()
      bar.ScrollUpButton:SetEnabled(v > 0)
      bar.ScrollDownButton:SetEnabled(v < range)
    end
  end
  for s in pairs(sliders) do
    local t = s._thumb
    if t and SIM.isVisible(s) then
      local lo, hi = s:GetMinMaxValues()
      local frac = hi > lo and (s:GetValue() - lo) / (hi - lo) or 0
      local vertical = s:GetOrientation() == "VERTICAL"
      local span = vertical and (s:GetHeight() - t:GetHeight()) or (s:GetWidth() - t:GetWidth())
      local off = floor(max(0, span) * frac + 0.5)
      if t._off ~= off or t._vert ~= vertical or #t._pts == 0 then
        t._off, t._vert = off, vertical
        t._pts = {}
        if vertical then t:SetPoint("TOP", s, "TOP", 0, -off) else t:SetPoint("LEFT", s, "LEFT", off, 0) end
      end
      t:SetShown(hi > lo or not vertical)
    end
  end
  return moved
end
function SIM.addSlider(s) sliders[s] = true end

-- ---------- the frame order and hit lists ----------

local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local layoutGen = -1
local order, hitList, wheelList, kbdList = {}, {}, {}, {}

local function raiseOf(f)
  local o = f
  while o do
    if o._raise then return o._raise end
    o = o._parent
  end
  return 0
end

local function intersect(a, b)
  if not a then return b end
  if not b then return a end
  local r = { max(a[1], b[1]), max(a[2], b[2]), min(a[3], b[3]), min(a[4], b[4]) }
  if r[3] <= r[1] or r[4] <= r[2] then return { r[1], r[2], r[1], r[2] } end
  return r
end
SIM.intersect = intersect

-- The clip rect for things inside f: scroll frames and SetClipsChildren frames above it cut them off.
local function clipFor(f)
  local clip
  local o = f._parent
  while o do
    if o._kind == "ScrollFrame" or o._clips then clip = intersect(clip, SIM.rect(o)) end
    o = o._parent
  end
  return clip
end

local function collect(f, out)
  if not f._shown then return end
  out[#out + 1] = f
  for _, k in ipairs(f._kids or {}) do collect(k, out) end
end

function SIM.ensureLayout()
  local g = SIM.gen()
  if layoutGen == g then return end
  layoutGen = g
  local frames = {}
  if SIM.uiShown ~= false then collect(UIParent, frames) end
  for _, o in pairs(SIM.objects) do
    if o._kind and o._parent == nil and o ~= UIParent and o._shown then collect(o, frames) end
  end
  for i, f in ipairs(frames) do
    f._sortStrata = SIM.STRATA_INDEX[f:GetFrameStrata()] or 4
    f._sortRaise = raiseOf(f)
    f._sortLevel = f:GetFrameLevel()
  end
  table.sort(frames, function(a, b)
    if a._sortStrata ~= b._sortStrata then return a._sortStrata < b._sortStrata end
    if a._sortRaise ~= b._sortRaise then return a._sortRaise < b._sortRaise end
    if a._sortLevel ~= b._sortLevel then return a._sortLevel < b._sortLevel end
    return a._id < b._id
  end)
  order, hitList, wheelList, kbdList = frames, {}, {}, {}
  for _, f in ipairs(frames) do
    local r = SIM.rect(f)
    if r and r[3] > r[1] and r[4] > r[2] then
      local clip = clipFor(f)
      f._clip = clip
      local hr = r
      if f._hit then
        local s = SIM.scaleOf(f)
        hr = { r[1] + f._hit[1] * s, r[2] + f._hit[4] * s, r[3] - f._hit[2] * s, r[4] - f._hit[3] * s }
      end
      hr = clip and intersect(hr, clip) or hr
      if f._mouse then hitList[#hitList + 1] = { f, hr } end
      if f._wheel then wheelList[#wheelList + 1] = { f, hr } end
    else
      f._clip = clipFor(f)
    end
    if f._kbd and f._kind ~= "EditBox" then kbdList[#kbdList + 1] = f end
  end
end

local function hitTest(list, x, y)
  for i = #list, 1, -1 do
    local e = list[i]
    local r = e[2]
    if x >= r[1] and x < r[3] and y >= r[2] and y < r[4] and SIM.isVisible(e[1]) then return e[1] end
  end
end

-- ---------- hover ----------

local function motion(f, script, ...)
  if f._kind == "Button" or f._kind == "CheckButton" then
    if f._disabled and not f._motionDisabled then return end
  end
  SIM.run(f, script, ...)
end

function SIM.updateHover()
  if not SIM.mouseX then return end
  SIM.ensureLayout()
  local f = hitTest(hitList, SIM.mouseX, SIM.mouseY)
  if f ~= SIM.hover then
    local old = SIM.hover
    SIM.hover = f
    SIM.changed()
    if SIM.hoverLink and SIM.hoverLink.frame == old then
      SIM.run(old, "OnHyperlinkLeave", SIM.hoverLink.link)
      SIM.hoverLink = nil
    end
    if old and old._shown ~= nil then motion(old, "OnLeave", true) end
    if f then motion(f, "OnEnter", true) end
    return true
  end
end

-- After anything happens: OnSizeChanged settles, hover follows frames that moved or appeared under the mouse.
local function after()
  for _ = 1, 4 do
    SIM.settle()
    if not SIM.updateHover() then break end
  end
end
SIM.after = after

-- ---------- display list ----------

local fmt = string.format
local function num(x) return fmt("%.2f", x):gsub("%.?0+$", "") end
local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function str(s)
  s = tostring(s or "")
  return '"' .. s:gsub('[%c"\\]', function(c) return escapes[c] or fmt("\\u%04x", c:byte()) end) .. '"'
end
SIM.jsonStr = str
local function color(c) if not c then return "null" end return "[" .. num(c[1] or 1) .. "," .. num(c[2] or 1) .. "," .. num(c[3] or 1) .. "," .. num(c[4] or 1) .. "]" end
local function rectJSON(r)
  local H = SIM.screenRect[4]
  return num(r[1]) .. "," .. num(H - r[4]) .. "," .. num(r[3] - r[1]) .. "," .. num(r[4] - r[2])
end
local function clipJSON(c) if not c then return "null" end return "[" .. rectJSON(c) .. "]" end

local function effAlpha(o)
  local a = 1
  while o do a = a * (o._alpha or 1); if o._ignoreAlpha then break end o = o._parent end
  return a
end

local function fontJSON(o, jhDefault, jvForce)
  local get = SIM.fontOf(o)
  local sh = get("shadow")
  local so = get("shadowOff") or { 0, 0 }
  return '"font":' .. str(get("file") or "") .. ',"size":' .. num(get("size") or 12) .. ',"flags":' .. str(get("flags") or "")
    .. ',"color":' .. color(get("color") or { 1, 1, 1, 1 })
    .. ',"shadow":' .. (sh and sh[4] and sh[4] > 0 and (color(sh) .. ',"so":[' .. num(so[1]) .. "," .. num(so[2]) .. "]") or "null")
    .. ',"jh":' .. str(get("jh") or jhDefault or "CENTER") .. ',"jv":' .. str(jvForce or get("jv") or "MIDDLE") .. ',"sp":' .. num(get("spacing") or 0)
end

local function regionVisible(f, r)
  if not r._shown then return false end
  local st = r._state
  if st then
    if st == "_pushedTex" then return f._pushed and not f._disabled end
    if st == "_disabledTex" then return f._disabled == true end
    if st == "_normalTex" then
      if f._disabled and f._disabledTex then return false end
      if f._pushed and f._pushedTex then return false end
      return true
    end
    if st == "_checkedTex" then return f._checked == true and not (f._disabled and f._disCheckedTex) end
    if st == "_disCheckedTex" then return f._checked == true and f._disabled == true end
  end
  if r._layer == "HIGHLIGHT" then
    if f._lockHL then return true end
    if SIM.hover ~= f then return false end
    if f._disabled then return false end
    return true
  end
  return true
end

local function emitTexture(out, f, t, r, clip)
  local fill
  if t._color then fill = '"fill":' .. color(t._color)
  elseif t._path ~= nil then fill = '"path":' .. str(t._path)
  else return end
  local vc = t._vc
  local vcs = "null"
  if vc then vcs = "[" .. color(vc[1]) .. "," .. color(vc[2]) .. "," .. color(vc[3]) .. "," .. color(vc[4]) .. "]" end
  local tc = t._tc
  out[#out + 1] = '{"t":"tex","r":[' .. rectJSON(r) .. '],"clip":' .. clipJSON(clip) .. ',"a":' .. num(effAlpha(t)) .. "," .. fill
    .. ',"vc":' .. vcs .. (tc and (',"tc":[' .. num(tc[1]) .. "," .. num(tc[2]) .. "," .. num(tc[3]) .. "," .. num(tc[4]) .. "]") or "")
    .. (t._rot and t._rot ~= 0 and (',"rot":' .. num(t._rot)) or "") .. (t._desat and ',"desat":1' or "")
    .. (t._blend == "ADD" and ',"add":1' or "") .. (t._mask and (',"mask":' .. str(t._mask)) or "") .. "}"
end

local function emitText(out, f, fs, r, clip)
  if (fs._text or "") == "" then return end
  out[#out + 1] = '{"t":"text","r":[' .. rectJSON(r) .. '],"clip":' .. clipJSON(clip) .. ',"a":' .. num(effAlpha(fs)) .. ',"s":' .. num(SIM.scaleOf(fs))
    .. "," .. fontJSON(fs) .. ',"text":' .. str(fs._text) .. ',"wrap":' .. ((fs._wrap ~= false and SIM.widthConstrained(fs)) and "1" or "0")
    .. ',"nsw":' .. (fs._nsw and "1" or "0") .. ',"ml":' .. (fs._maxLines or 0) .. "}"
end

local function emitFrame(out, f, r, clip)
  if f._kind == "EditBox" then
    local text = f._text or ""
    if SIM.focus ~= f and text ~= "" then
      local ins = f._insets or { 0, 0, 0, 0 }
      local s = SIM.scaleOf(f)
      local ir = { r[1] + ins[1] * s, r[2] + ins[4] * s, r[3] - ins[2] * s, r[4] - ins[3] * s }
      out[#out + 1] = '{"t":"text","r":[' .. rectJSON(ir) .. '],"clip":' .. clipJSON(intersect(clip, r)) .. ',"a":' .. num(effAlpha(f)) .. ',"s":' .. num(s)
        .. "," .. fontJSON(f, "LEFT", f._multi and "TOP" or "MIDDLE")
        .. ',"text":' .. str(f._password and string.rep("*", #text) or text) .. ',"wrap":' .. (f._multi and "1" or "0") .. ',"nsw":1,"ml":0,"edit":1}'
    end
  elseif f._kind == "ScrollingMessageFrame" then
    local lines = {}
    for i, l in ipairs(f._lines or {}) do lines[i] = '{"x":' .. str(l.text) .. ',"c":' .. color(l.c) .. "}" end
    out[#out + 1] = '{"t":"smf","id":' .. f._id .. ',"r":[' .. rectJSON(r) .. '],"clip":' .. clipJSON(clip) .. ',"a":' .. num(effAlpha(f)) .. ',"s":' .. num(SIM.scaleOf(f))
      .. "," .. fontJSON(f) .. ',"off":' .. (f._offset or 0) .. ',"links":' .. (f._links and "1" or "0") .. ',"indent":' .. (f._indent and "1" or "0")
      .. ',"lines":[' .. table.concat(lines, ",") .. "]}"
  end
end

local function tooltipJSON()
  local tt = GameTooltip
  if not (tt and SIM.isVisible(tt) and tt._lines and #tt._lines > 0) then return "null" end
  local owner = tt._owner
  local or_ = owner and SIM.rect(owner)
  local lines = {}
  for i, l in ipairs(tt._lines) do
    lines[i] = '{"l":' .. str(l.l) .. ',"lc":' .. color(l.lc) .. (l.r and (',"r":' .. str(l.r) .. ',"rc":' .. color(l.rc)) or "") .. ',"wrap":' .. (l.wrap and "1" or "0") .. "}"
  end
  local H = SIM.screenRect[4]
  return '{"owner":' .. (or_ and ("[" .. rectJSON(or_) .. "]") or "null") .. ',"anchor":' .. str(tt._anchor or "ANCHOR_LEFT")
    .. ',"ax":' .. num(tt._ax or 0) .. ',"ay":' .. num(tt._ay or 0) .. ',"mouse":[' .. num(SIM.mouseX or 0) .. "," .. num(H - (SIM.mouseY or 0)) .. "]"
    .. ',"minW":' .. num(tt._minW or 0) .. ',"s":' .. num(SIM.scaleOf(tt)) .. ',"lines":[' .. table.concat(lines, ",") .. "]}"
end

local function focusJSON()
  local e = SIM.focus
  if not (e and SIM.isVisible(e)) then return "null" end
  local r = SIM.rect(e)
  if not r then return "null" end
  local ins = e._insets or { 0, 0, 0, 0 }
  local get = SIM.fontOf(e)
  return '{"id":' .. e._id .. ',"r":[' .. rectJSON(r) .. '],"clip":' .. clipJSON(e._clip) .. ',"s":' .. num(SIM.scaleOf(e)) .. "," .. fontJSON(e, "LEFT", e._multi and "TOP" or "MIDDLE")
    .. ',"text":' .. str(e._text or "") .. ',"tv":' .. (e._textVersion or 0) .. ',"sv":' .. (e._selVersion or 0) .. ',"cv":' .. (e._cursorVersion or 0)
    .. ',"sel":' .. (e._sel and ("[" .. e._sel[1] .. "," .. e._sel[2] .. "]") or "null") .. ',"cursor":' .. (e._cursor or 0)
    .. ',"multi":' .. (e._multi and "1" or "0") .. ',"max":' .. (e._maxLetters or 0) .. ',"numeric":' .. (e._numeric and "1" or "0")
    .. ',"ins":[' .. num(ins[1]) .. "," .. num(ins[2]) .. "," .. num(ins[3]) .. "," .. num(ins[4]) .. "]}"
end

-- Context menu (MenuUtil): a tree of items, drawn by the page.
SIM.menuItems = {}
local menuId = 0
local function menuJSON(node)
  local items = {}
  for _, it in ipairs(node.items or {}) do
    menuId = menuId + 1
    SIM.menuItems[menuId] = it
    local kind = it.kind or "button"
    local sel = "null"
    if it.isSelected then
      local ok, v = pcall(it.isSelected, it.data)
      sel = (ok and v) and "1" or "0"
    end
    local sub = (it.items and #it.items > 0) and (',"sub":' .. menuJSON(it)) or ""
    items[#items + 1] = '{"id":' .. menuId .. ',"k":' .. str(kind) .. ',"x":' .. str(it.text or "") .. ',"en":' .. (it.enabled == false and "0" or "1")
      .. ',"sel":' .. sel .. sub .. "}"
  end
  return "[" .. table.concat(items, ",") .. "]"
end

local lastFrame = ""
function SIM.render()
  SIM.ensureLayout()
  local out = {}
  for _, f in ipairs(order) do
    if SIM.isVisible(f) and f ~= GameTooltip then
      local clip = f._clip
      local regs = f._regions
      if regs and #regs > 0 then
        local list = {}
        for _, r in ipairs(regs) do if r._shown then list[#list + 1] = r end end
        table.sort(list, function(a, b)
          local la, lb = LAYERS[a._layer] or 3, LAYERS[b._layer] or 3
          if la ~= lb then return la < lb end
          if (a._sub or 0) ~= (b._sub or 0) then return (a._sub or 0) < (b._sub or 0) end
          return a._id < b._id
        end)
        for _, reg in ipairs(list) do
          if regionVisible(f, reg) then
            local rr = SIM.rect(reg)
            if rr and rr[3] - rr[1] > 0.01 and rr[4] - rr[2] > 0.01 then
              if reg._type == "FontString" then emitText(out, f, reg, rr, clip)
              elseif not reg._isMask then emitTexture(out, f, reg, rr, clip) end
            elseif rr and reg._type == "FontString" and (reg._text or "") ~= "" then
              emitText(out, f, reg, rr, clip)
            end
          end
        end
      end
      local r = SIM.rect(f)
      if r then emitFrame(out, f, r, clip) end
    end
  end
  SIM.menuItems, menuId = {}, 0
  local menu = "null"
  if SIM.menu then
    local H = SIM.screenRect[4]
    menu = '{"x":' .. num(SIM.menu.x) .. ',"y":' .. num(H - SIM.menu.y) .. ',"items":' .. menuJSON(SIM.menu.root) .. "}"
  end
  local hover = SIM.hover
  local cursor = (hover and (hover._kind == "Button" or hover._kind == "CheckButton") and not hover._disabled) and "pointer"
    or (hover and hover._kind == "EditBox" and "text") or (SIM.moving and "move") or "default"
  local logs = SIM.takeLogs and SIM.takeLogs() or "[]"
  local errs = "null"
  if SIM.errorsChanged then
    SIM.errorsChanged = false
    local e = {}
    for i, x in ipairs(SIM.errors) do e[i] = '{"msg":' .. str(x.msg) .. ',"trace":' .. str(x.trace) .. ',"n":' .. x.count .. "}" end
    errs = "[" .. table.concat(e, ",") .. "]"
  end
  local hoverName = "null"
  if hover then
    local n, o = {}, hover
    while o and o ~= UIParent and #n < 6 do n[#n + 1] = o._name or (o._kind .. "#" .. o._id); o = o._parent end
    hoverName = str(table.concat(n, " < "))
  end
  SIM.dirty = false
  lastFrame = '{"ops":[' .. table.concat(out, ",") .. '],"tip":' .. tooltipJSON() .. ',"focus":' .. focusJSON() .. ',"menu":' .. menu
    .. ',"cursor":' .. str(cursor) .. ',"hover":' .. hoverName .. ',"logs":' .. logs .. ',"errors":' .. errs
    .. ',"state":' .. (SIM.stateJSON and SIM.stateJSON() or "null") .. "}"
  return lastFrame
end

local function frame()
  after()
  if SIM.dirty or SIM.hasLogs() or SIM.errorsChanged then return SIM.render() end
  return ""
end
SIM.frame = frame

-- ---------- mouse ----------

local DRAG_DIST = 5
local function setMods(shift, ctrl, alt)
  local was = SIM.mods or {}
  SIM.mods = { shift = shift == true, ctrl = ctrl == true, alt = alt == true }
  if was.shift ~= SIM.mods.shift or was.ctrl ~= SIM.mods.ctrl or was.alt ~= SIM.mods.alt then
    if was.shift ~= SIM.mods.shift then SIM.fire("MODIFIER_STATE_CHANGED", "LSHIFT", SIM.mods.shift and 1 or 0) end
    if was.ctrl ~= SIM.mods.ctrl then SIM.fire("MODIFIER_STATE_CHANGED", "LCTRL", SIM.mods.ctrl and 1 or 0) end
    if was.alt ~= SIM.mods.alt then SIM.fire("MODIFIER_STATE_CHANGED", "LALT", SIM.mods.alt and 1 or 0) end
  end
end

local function sliderSet(s)
  local r = SIM.rect(s)
  if not r or s._disabled then return end
  local lo, hi = s:GetMinMaxValues()
  if hi <= lo then return end
  local t = s._thumb
  local tr = t and SIM.rect(t)
  local frac
  if s:GetOrientation() == "VERTICAL" then
    local th = tr and (tr[4] - tr[2]) or 0
    frac = (r[4] - th / 2 - SIM.mouseY) / max(1, (r[4] - r[2]) - th)
  else
    local tw = tr and (tr[3] - tr[1]) or 0
    frac = (SIM.mouseX - r[1] - tw / 2) / max(1, (r[3] - r[1]) - tw)
  end
  frac = max(0, min(1, frac))
  local v = lo + frac * (hi - lo)
  local step = s._step or 0
  if step > 0 then v = lo + floor((v - lo) / step + 0.5) * step end
  s:SetValue(v, true)
end

local function toplevelOf(f)
  local o, top = f, nil
  while o do if o._toplevel then top = o end o = o._parent end
  return top
end

function SIM_mouse(kind, x, y, button, shift, ctrl, alt, delta)
  setMods(shift, ctrl, alt)
  local H = SIM.screenRect[4]
  SIM.mouseX, SIM.mouseY = x, H - y
  SIM.ensureLayout()
  if kind == "move" then
    if SIM.moving then SIM.moveTo(SIM.mouseX, SIM.mouseY) end
    if SIM.sliderDrag then sliderSet(SIM.sliderDrag) end
    local p = SIM.pressed
    if p and not SIM.dragging and p._drag and p._drag[SIM.pressBtn] and SIM.pressAt then
      local dx, dy = SIM.mouseX - SIM.pressAt[1], SIM.mouseY - SIM.pressAt[2]
      if dx * dx + dy * dy >= DRAG_DIST * DRAG_DIST then
        SIM.dragging = p
        p._pushed = false
        SIM.run(p, "OnDragStart", SIM.pressBtn)
      end
    end
    SIM.updateHover()
  elseif kind == "down" then
    SIM.updateHover()
    if SIM.menu then SIM.menu = nil; SIM.changed() end
    local f = SIM.hover
    if f then
      local top = toplevelOf(f)
      if top then top:Raise() end
      SIM.pressed, SIM.pressBtn, SIM.pressAt = f, button, { SIM.mouseX, SIM.mouseY }
      if f._kind == "EditBox" then
        if not f._disabled then f:SetFocus() end
        SIM.run(f, "OnMouseDown", button)
      elseif f._kind == "Button" or f._kind == "CheckButton" then
        if not f._disabled then f._pushed = true; SIM.changed(); SIM.run(f, "OnMouseDown", button) end
      elseif f._kind == "Slider" then
        SIM.sliderDrag = f
        sliderSet(f)
        SIM.run(f, "OnMouseDown", button)
      else
        SIM.run(f, "OnMouseDown", button)
      end
      if SIM.focus and f._kind ~= "EditBox" and f ~= SIM.focus then
        -- Clicking another frame doesn't move the focus in WoW, except onto the world.
      end
    else
      if SIM.focus then SIM.focus:ClearFocus() end
      SIM.pressed = nil
    end
  elseif kind == "up" then
    SIM.updateHover()
    local f = SIM.pressed
    SIM.pressed = nil
    SIM.sliderDrag = nil
    if SIM.dragging then
      local d = SIM.dragging
      SIM.dragging = nil
      SIM.run(d, "OnDragStop", button)
      if SIM.moving == d then SIM.moving = nil end
      d._pushed = false
      SIM.changed()
    elseif f then
      local inside = SIM.hover == f
      local isButton = f._kind == "Button" or f._kind == "CheckButton"
      if isButton then
        f._pushed = false
        SIM.changed()
        if not f._disabled then SIM.run(f, "OnMouseUp", button, inside) end
        local clicks = f._clicks or {}
        if inside and not f._disabled and (clicks[button .. "Up"] or clicks.AnyUp) then
          if SIM.hoverLink and SIM.hoverLink.frame == f then
            SIM.run(f, "OnHyperlinkClick", SIM.hoverLink.link, SIM.hoverLink.text, button)
          end
          SIM.click(f, button, false)
        end
      else
        SIM.run(f, "OnMouseUp", button, inside)
        if inside and SIM.hoverLink and SIM.hoverLink.frame == f then
          SIM.run(f, "OnHyperlinkClick", SIM.hoverLink.link, SIM.hoverLink.text, button)
        end
      end
    end
  elseif kind == "wheel" then
    local w = hitTest(wheelList, SIM.mouseX, SIM.mouseY)
    if w then SIM.run(w, "OnMouseWheel", delta) end
  elseif kind == "leave" then
    SIM.mouseX = nil
    local old = SIM.hover
    SIM.hover = nil
    if old then motion(old, "OnLeave", true); SIM.changed() end
  end
  return frame()
end

-- The page found a hyperlink under the mouse (in a message frame): frameId 0 when there's none.
function SIM_hyperlink(frameId, link, text)
  local f = frameId and frameId > 0 and SIM.objects[frameId] or nil
  local cur = SIM.hoverLink
  if cur and (not f or cur.frame ~= f or cur.link ~= link) then
    SIM.run(cur.frame, "OnHyperlinkLeave", cur.link)
    SIM.hoverLink = nil
  end
  if f and (not SIM.hoverLink) and SIM.hover == f then
    SIM.hoverLink = { frame = f, link = link, text = text }
    SIM.run(f, "OnHyperlinkEnter", link, text)
  end
  return frame()
end

-- ---------- keyboard ----------

-- A key with no edit box focused: keyboard-enabled frames from the top down, then key bindings.
function SIM_key(kind, key, shift, ctrl, alt)
  setMods(shift, ctrl, alt)
  if key == "LSHIFT" or key == "LCTRL" or key == "LALT" then return frame() end
  if SIM.menu and key == "ESCAPE" then -- an open menu takes Escape first
    if kind == "down" then SIM.menu = nil; SIM.changed() end
    return frame()
  end
  SIM.ensureLayout()
  local consumed = false
  local list = {}
  for i = #kbdList, 1, -1 do list[#list + 1] = kbdList[i] end
  for _, f in ipairs(list) do
    if SIM.isVisible(f) then
      SIM.keyboardOwner = f
      SIM.run(f, kind == "down" and "OnKeyDown" or "OnKeyUp", key)
      SIM.keyboardOwner = nil
      if not f._propagate then consumed = true break end
    end
  end
  if not consumed and kind == "down" then SIM.binding(key) end
  return frame()
end

-- Typing in the focused edit box (the page's input element mirrors it).
function SIM_editText(text, cursor)
  local e = SIM.focus
  if not e then return frame() end
  SIM.setEditText(e, text, true)
  e._cursor = cursor or #text
  return frame()
end
function SIM_editCursor(cursor)
  if SIM.focus then SIM.focus._cursor = cursor end
  return ""
end
function SIM_editKey(kind, key, shift, ctrl, alt)
  setMods(shift, ctrl, alt)
  local e = SIM.focus
  if not e then return frame() end
  if kind == "up" then SIM.run(e, "OnKeyUp", key) return frame() end
  SIM.run(e, "OnKeyDown", key)
  if SIM.focus ~= e then return frame() end
  if key == "ENTER" then
    if SIM.hasScript(e, "OnEnterPressed") then SIM.run(e, "OnEnterPressed")
    elseif e._multi then e:Insert("\n") end
  elseif key == "ESCAPE" then
    if SIM.hasScript(e, "OnEscapePressed") then SIM.run(e, "OnEscapePressed") else e:ClearFocus() end
  elseif key == "TAB" then
    SIM.run(e, "OnTabPressed")
  elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
    SIM.run(e, "OnArrowPressed", key)
  end
  return frame()
end

-- ---------- menus ----------

function SIM_menu(id)
  local it = id and id > 0 and SIM.menuItems[id] or nil
  SIM.menu = nil
  SIM.changed()
  if it and it.enabled ~= false then
    if it.kind == "checkbox" or it.kind == "radio" then
      if it.setSelected then SIM.pcall(it.setSelected, it.data) end
    elseif it.fn then
      SIM.pcall(it.fn, it.data, { buttonName = "LeftButton" })
    end
  end
  return frame()
end

-- ---------- time ----------

function SIM_tick(dt)
  SIM.advance(dt)
  for f in pairs(SIM.updateWatch) do
    if SIM.isVisible(f) then SIM.run(f, "OnUpdate", dt) end
  end
  return frame()
end

function SIM_resize(w, h)
  SIM.resize(w, h)
  return SIM.render()
end

function SIM_render() after(); return SIM.render() end
function SIM.gen() return SIM._genFn() end
