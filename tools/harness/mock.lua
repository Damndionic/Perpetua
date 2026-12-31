-- A permissive fake of the WoW client: any frame method exists (unknown ones do nothing and return nil); a few
-- remember state. Add to it when new code calls something whose result matters (see the "2.15 additions" block).
unpack = table.unpack
table.maxn = table.maxn or function(t) local n = 0 for k in pairs(t) do if type(k) == "number" and k > n then n = k end end return n end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
format = string.format
LOG_ERRORS = {}
local function noop() end
local Frame = {}
local function newObj(kind, name)
  local o = { _kind = kind, _shown = true, _text = "", _scripts = {}, _attrs = {}, _w = 100, _h = 20, _checked = false }
  return setmetatable(o, { __index = function(t, k)
    local v = Frame[k]; if v then return v end
    if type(k) == "string" and k:match("^%u") then return noop end
    return nil
  end })
end
function Frame:SetText(s) self._text = s end
function Frame:GetText() return self._text end
function Frame:SetFormattedText(f, ...) self._text = string.format(f, ...) end
function Frame:Show() self._shown = true end
function Frame:Hide() self._shown = false; if self._scripts.OnHide then self._scripts.OnHide(self) end end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() return self._shown end
function Frame:SetScript(k, f) self._scripts[k] = f end
function Frame:GetScript(k) return self._scripts[k] end
function Frame:HookScript(k, f) self._scripts[k] = f end
function Frame:CreateFontString() return newObj("FontString") end
function Frame:CreateTexture() return newObj("Texture") end
function Frame:CreateAnimationGroup() return newObj("Anim") end
function Frame:GetWidth() return self._w end
function Frame:GetHeight() return self._h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:GetStringHeight() return 14 end
function Frame:GetStringWidth() return 50 end
function Frame:GetFrameLevel() return 1 end
function Frame:SetAttribute(k, v) self._attrs[k] = v end
function Frame:GetAttribute(k) return self._attrs[k] end
function Frame:GetChecked() return self._checked end
function Frame:SetChecked(v) self._checked = v end
function Frame:GetMaxLetters() return self._max or 0 end
function Frame:SetMaxLetters(n) self._max = n end
function Frame:IsMultiLine() return self._ml end
function Frame:SetMultiLine(v) self._ml = v end
function Frame:Click(button) if self._scripts.OnClick then self._scripts.OnClick(self, button or "LeftButton") end end
function Frame:SetFont() return true end
-- Alignment the way the game does it for the chat log: a new font object centres, and SetFontObject on a
-- ScrollingMessageFrame brings the font's alignment along (font strings keep their own).
function Frame:SetJustifyH(j) self._justifyH = j end
function Frame:GetJustifyH() return self._justifyH or "CENTER" end
function Frame:SetFontObject(f)
  self._fontObj = f
  if self._kind == "ScrollingMessageFrame" then self._justifyH = f and f._justifyH or "CENTER" end
end
function Frame:GetParent() return self._parent end
function Frame:RegisterEvent(e) self._events = self._events or {}; self._events[e] = true; ALL_FRAMES[#ALL_FRAMES + 1] = self end
function Frame:RegisterUnitEvent(e) return self:RegisterEvent(e) end
function Frame:HasFocus() return false end
function Frame:IsOwned() return false end
ALL_FRAMES = {}
function CreateFrame(kind, name, parent, template)
  local o = newObj(kind, name); o._parent = parent
  if name then _G[name] = o end
  return o
end
function CreateFont(name) local f = newObj("Font"); _G[name] = f; return f end
-- The game's loot message formats (Loot.lua turns them into patterns at load).
LOOT_ITEM, LOOT_ITEM_SELF = "%s receives loot: %s.", "You receive loot: %s."
LOOT_ITEM_MULTIPLE, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF = "%s receives loot: %sx%d.", "You receive loot: %sx%d.", "You receive item: %s."
UIParent = newObj("Frame"); GameTooltip = newObj("Frame"); WorldFrame = newObj("Frame")
GameFontNormal, GameFontNormalLarge, GameFontHighlight, GameFontHighlightSmall, GameFontDisableSmall, GameFontNormalSmall, ChatFontNormal = {}, {}, {}, {}, {}, {}, {}
CreateColor = function() return {} end
UISpecialFrames = {}
C_Timer = { After = function(_, f) TIMERS[#TIMERS + 1] = f end, NewTicker = noop,
  NewTimer = function(_, f) TIMERS[#TIMERS + 1] = f; return { Cancel = noop } end }
TIMERS = {}
GetTime = function() return 100 end
GetServerTime = function() return 1800000000 end
time = os.time
date = os.date
GetBuildInfo = function() return "1.60.1", "70235", "", 16001 end
C_AddOns = { GetAddOnMetadata = function() return "2.11.0" end, IsAddOnLoaded = function() return false end }
C_ChatInfo = { RegisterAddonMessagePrefix = noop, SendAddonMessage = noop }
InCombatLockdown = function() return false end
IsShiftKeyDown = function() return false end
UnitName = function() return "Damndionic", "Dipndots" end
UnitGUID = function() return "Player-1-AAA" end
UnitClass = function() return "Warlock", "WARLOCK", 9 end
UnitLevel = function() return 20 end
UnitRace = function() return "Human", "Human" end
UnitFactionGroup = function() return "Alliance" end
IsInGuild = function() return true end
GetGuildInfo = function() return "Perpetua", "Guild Master", 0 end
issecretvalue = nil
print = function(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end PRINTED[#PRINTED + 1] = table.concat(t, " ") end
PRINTED = {}
-- Guild roster: GM self, an officer, two members.
ROSTER = {
  { "Damndionic-Dipndots", "Guild Master", 0, 20, "Warlock", "Elwynn Forest", "GM", "boss", true, 0, "WARLOCK", nil, nil, false, nil, nil, "Player-1-AAA", { } },
  { "Mista-Dworf", "Officer", 1, 30, "Warrior", "Westfall", "tank", "solid", false, 0, "WARRIOR", nil, nil, false, nil, nil, "Player-1-BBB", { 0, 0, 1, 3 } },
  { "Soulphia-Lightbubble", "Member", 3, 15, "Priest", "Darkshire", "healer", "", true, 0, "PRIEST", nil, nil, false, nil, nil, "Player-1-CCC", { } },
  { "Old-Timer", "Initiate", 4, 8, "Mage", "", "", "inactive?", false, 0, "MAGE", nil, nil, false, nil, nil, "Player-1-DDD", { 0, 2, 3, 0 } },
}
GetNumGuildMembers = function() return #ROSTER, 2, 2 end
GetGuildRosterInfo = function(i) return unpack(ROSTER[i], 1, 17) end
GetGuildRosterLastOnline = function(i) return unpack(ROSTER[i][18]) end
GuildControlGetNumRanks = function() return 5 end
GuildControlGetRankName = function(i) return ({ "Guild Master", "Officer", "Veteran", "Member", "Initiate" })[i] end
CanGuildPromote = function() return true end
CanGuildDemote = function() return true end
CanGuildRemove = function() return true end
CanGuildInvite = function() return true end
CanEditPublicNote = function() return true end
CanEditMOTD = function() return true end
CanEditGuildInfo = function() return true end
IsGuildLeader = function() return true end
CALLS = {}
local function rec(name) return function(...) CALLS[#CALLS + 1] = { name, ... } end end
C_GuildInfo = {
  GuildRoster = noop, CanViewOfficerNote = function() return true end, CanEditOfficerNote = function() return true end,
  IsGuildRankAssignmentAllowed = function(_, r) return r ~= 2 end, SetGuildRankOrder = rec("SetGuildRankOrder"),
  SetNote = rec("SetNote"), RemoveFromGuild = rec("RemoveFromGuild"), SetLeader = rec("SetLeader"), Invite = rec("Invite"),
  Leave = rec("Leave"), Disband = rec("Disband"), SetMOTD = rec("SetMOTD"), SetInfoText = rec("SetInfoText"),
  GetMOTD = function() return "Raid Saturday 8pm" end, GetInfoText = function() return "Perpetua: the grind never stops." end,
}
GetNumGuildEvents = function() return 2 end
GetGuildEventInfo = function(i) if i == 1 then return "join", "Soulphia-Lightbubble", nil, nil, 0, 0, 2, 0 else return "promote", "Damndionic-Dipndots", "Mista-Dworf", "Officer", 0, 0, 0, 5 end end
GUILDEVENT_TYPE_JOIN = "%s joined the guild."; GUILDEVENT_TYPE_PROMOTE = "%s promoted %s to %s."
QueryGuildEventLog = noop
UNKNOWN = "Unknown"
TimeUtil = { GetRecentTimeDate = function(y, m, d, h) return (d or 0) .. "d " .. (h or 0) .. "h" end }
C_PartyInfo = { InviteUnit = rec("InviteUnit") }
CHAT_FILTERS = {} -- event -> { filter, ... } (Emoji.lua)
ChatFrameUtil = { SendTell = rec("SendTell"), AddMessageEventFilter = function(event, fn)
  CHAT_FILTERS[event] = CHAT_FILTERS[event] or {}; table.insert(CHAT_FILTERS[event], fn) end }
MENUS = {}
local function menuNode()
  local n = { items = {} }
  function n:CreateTitle(t) self.items[#self.items + 1] = { title = t } end
  function n:CreateDivider() self.items[#self.items + 1] = { divider = true } end
  function n:CreateButton(t, f) local c = menuNode(); c.text, c.fn = t, f; self.items[#self.items + 1] = c; c.SetEnabled = function(s, v) s.enabled = v end; return c end
  function n:CreateCheckbox(t, sel, f, d) local c = { text = t, fn = function() f(d) end, sel = sel(d) }; c.SetEnabled = function(s, v) s.enabled = v end; c.SetTooltip = function(s, fn) s.tooltip = fn end; self.items[#self.items + 1] = c; return c end
  function n:CreateRadio(t, sel, f, d) local c = { text = t, fn = function() f(d) end, sel = sel(d) }; c.SetEnabled = function(s, v) s.enabled = v end; self.items[#self.items + 1] = c; return c end
  return n
end
MenuUtil = { CreateContextMenu = function(owner, gen) local root = menuNode(); gen(owner, root); MENUS[#MENUS + 1] = root end }
GuildMicroButton = newObj("Button")
GetBindingKey = function(a) if a == "TOGGLEGUILDTAB" then return "J" end end
GetBindingAction = function() return "" end
OVERRIDES = {}
ClearOverrideBindings = function() OVERRIDES = {} end
SetOverrideBindingClick = function(_, _, key, btn) OVERRIDES[key] = btn end
ReloadUI = noop
SlashCmdList = {}
SETTINGS = {}
Settings = { VarType = { Boolean = "boolean" },
  RegisterVerticalLayoutCategory = function(name) return { name = name } end,
  RegisterProxySetting = function(cat, var, t, name, def, get, set) local s = { name = name, get = get, set = set }; SETTINGS[var] = s; return s end,
  CreateCheckbox = function(cat, s, tip) s.tip = tip end,
  RegisterAddOnCategory = function(cat) SETTINGS._category = cat.name end }
-- 2.15 additions: enabled state, scale, scroll position, chained HookScript, settings slider, calendar clock.
local baseCreate = CreateFrame
local extra = {
  SetEnabled = function(self, v) self._enabled = v and true or false end,
  IsEnabled = function(self) return self._enabled ~= false end,
  Enable = function(self) self._enabled = true end, Disable = function(self) self._enabled = false end,
  SetScale = function(self, s) self._scale = s end, GetScale = function(self) return self._scale or 1 end,
  GetEffectiveScale = function(self) return self._scale or 1 end,
  GetCenter = function(self) return 500, 400 end,
  GetLeft = function() return 10 end, GetBottom = function() return 10 end,
  SetVerticalScroll = function(self, v) self._vscroll = v; if self._scripts.OnVerticalScroll then self._scripts.OnVerticalScroll(self, v) end end,
  GetVerticalScroll = function(self) return self._vscroll or 0 end,
  SetAlpha = function(self, a) self._alpha = a end, GetAlpha = function(self) return self._alpha or 1 end,
  SetWordWrap = function(self, v) self._wrap = v end,
  HookScript = function(self, k, f)
    local old = self._scripts[k]
    if old then self._scripts[k] = function(...) old(...); f(...) end else self._scripts[k] = f end
  end,
}
local function patch(o)
  local mt = getmetatable(o)
  local idx = mt.__index
  mt.__index = function(t, k) if extra[k] then return extra[k] end return idx(t, k) end
  return o
end
CreateFrame = function(...) return patch(baseCreate(...)) end
UIParent = patch(UIParent); GameTooltip = patch(GameTooltip); GuildMicroButton = patch(GuildMicroButton)
-- font strings and textures come from frame methods: patch those too
extra.CreateFontString = function(self) local o = CreateFrame("FontString"); o._parent = self; return o end
extra.CreateTexture = function(self) return CreateFrame("Texture") end
IsControlKeyDown = function() return CTRL_DOWN end
Settings.VarType.Number = "number"
Settings.CreateSliderOptions = function(lo, hi, step) return { lo = lo, hi = hi, step = step, SetLabelFormatter = function(self, _, fn) self.fmt = fn end } end
Settings.CreateSlider = function(cat, s, options, tip) s.options, s.tip = options, tip end
MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
GetCurrentRegion = function() return 1 end
C_DateAndTime = { GetCurrentCalendarTime = function() return { year = 2026, month = 10, monthDay = 10, hour = 20, minute = 0 } end }
-- 2.16 additions: ScrollingMessageFrame lines, the guild club (chat history, streams, sending), secret values.
extra.AddMessage = function(self, text) self._lines = self._lines or {}; table.insert(self._lines, text) end
extra.BackFillMessage = function(self, text) self._lines = self._lines or {}; table.insert(self._lines, 1, text) end
extra.Clear = function(self) self._lines = {} end
extra.GetNumMessages = function(self) return #(self._lines or {}) end
extra.Insert = function(self, s) self._text = (self._text or "") .. s end
SECRETS = setmetatable({}, { __mode = "k" })
issecretvalue = function(v) return type(v) == "table" and SECRETS[v] == true end
CLUB = { id = "club-1", streams = { { streamId = "s-guild", streamType = 1, name = "Guild" }, { streamId = "s-off", streamType = 2, name = "Officer" } },
  messages = { ["s-guild"] = {}, ["s-off"] = {} }, sent = {}, sendMode = "ok", focused = {}, requested = 0 }
local function mid(epoch, pos) return { epoch = epoch, position = pos or 0 } end
function CLUB.add(stream, name, classID, text, epoch)
  local list = CLUB.messages[stream]
  local m = { messageId = mid(epoch or (1800000000 + #list * 60) * 1000000, #list), content = text,
    author = { name = name, classID = classID, clubType = 2 } }
  list[#list + 1] = m
  return m
end
C_Club = {
  GetGuildClubId = function() return CLUB.id end,
  GetStreams = function() return CLUB.streams end,
  FocusStream = function(_, s) CLUB.focused[s] = true; return true end,
  UnfocusStream = function(_, s) CLUB.focused[s] = nil end,
  GetMessageRanges = function(_, s)
    local list = CLUB.messages[s]
    if #list == 0 then return {} end
    return { { oldestMessageId = list[1].messageId, newestMessageId = list[#list].messageId } }
  end,
  GetMessagesBefore = function(_, s, newest, n)
    local list, out = CLUB.messages[s], {}
    for _, m in ipairs(list) do if m.messageId.epoch <= newest.epoch then out[#out + 1] = m end end
    while #out > n do table.remove(out, 1) end
    return out
  end,
  RequestMoreMessagesBefore = function() CLUB.requested = CLUB.requested + 1; return CLUB.haveOlder == true end,
  IsBeginningOfStream = function(_, s, id) return CLUB.messages[s][1] and CLUB.messages[s][1].messageId.epoch == id.epoch end,
  AdvanceStreamViewMarker = function() end,
  GetMessageInfo = function(_, s, id) for _, m in ipairs(CLUB.messages[s]) do if m.messageId == id then return m end end end,
  SendMessage = function(_, s, text)
    if CLUB.sendMode == "error" then error("blocked") end
    if CLUB.sendMode == "forbidden" then
      for _, f in ipairs(ALL_FRAMES) do if f._events and f._events.ADDON_ACTION_FORBIDDEN and f._scripts.OnEvent then f._scripts.OnEvent(f, "ADDON_ACTION_FORBIDDEN", "Perpetua", "SendMessage()") end end
      return
    end
    CLUB.sent[#CLUB.sent + 1] = { s, text }
  end,
}
C_CreatureInfo = { GetClassInfo = function(id) return ({ [1] = { classFile = "WARRIOR" }, [9] = { classFile = "WARLOCK" }, [5] = { classFile = "PRIEST" } })[id] end }
C_GuildInfo.CanSpeakInGuildChat = function() return CAN_SPEAK ~= false end
OPENED_CHAT = {}
ChatFrameUtil.OpenChat = function(text) OPENED_CHAT[#OPENED_CHAT + 1] = text end
IsInInstance = function() return INSTANCE ~= nil, INSTANCE or "none" end
IsModifiedClick = function() return false end

-- WoW's strsplit (same as sim/world.lua): guild sync splits every message with it
function strsplit(sep, s, limit)
  if s == nil then return end
  local out, start = {}, 1
  local plain = #sep == 1
  while true do
    if limit and #out == limit - 1 then break end
    local i, j
    if plain then i = s:find(sep, start, true); j = i
    else i, j = s:find("[" .. sep:gsub("[%]%^%-]", "%%%0") .. "]", start) end
    if not i then break end
    out[#out + 1] = s:sub(start, i - 1)
    start = j + 1
  end
  out[#out + 1] = s:sub(start)
  return table.unpack(out)
end
