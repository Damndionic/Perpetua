-- The fake game behind the simulator: clock and timers, chat, the guild and its roster, items, the guild club
-- (chat history), the game calendar, secure actions (macro text such as /gpromote does what the game would),
-- slash commands, key bindings, settings and the Blizzard globals the addon reads. The roster and guildmates come
-- from your beta SavedVariables (boot.lua seeds them); everything here can be changed from the page's controls.
local SIM = SIM
local floor, max, min = math.floor, math.max, math.min
local function noop() end

-- ---------- log to the page ----------

local logs = {}
function SIM.log(kind, text)
  logs[#logs + 1] = '{"k":' .. SIM.jsonStr(kind) .. ',"x":' .. SIM.jsonStr(text) .. ',"t":' .. string.format("%.1f", SIM.clock or 0) .. "}"
end
function SIM.hasLogs() return #logs > 0 end
function SIM.takeLogs()
  local s = "[" .. table.concat(logs, ",") .. "]"
  logs = {}
  return s
end

print = function(...)
  local t = {}
  for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
  SIM.log("chat", table.concat(t, " "))
end

-- ---------- Lua 5.1 / WoW standard library ----------

unpack = unpack or table.unpack
loadstring = loadstring or load
table.getn = table.getn or function(t) return #t end
table.maxn = table.maxn or function(t) local n = 0 for k in pairs(t) do if type(k) == "number" and k > n then n = k end end return n end
math.pow = math.pow or function(a, b) return a ^ b end
math.mod = math.fmod
string.gfind = string.gmatch
tinsert, tremove, tsort, tconcat = table.insert, table.remove, table.sort, table.concat
format, gsub, strfind, strmatch, strsub, strlen, strlower, strupper, strrep, strbyte, strchar, strrev =
  string.format, string.gsub, string.find, string.match, string.sub, string.len, string.lower, string.upper, string.rep, string.byte, string.char, string.reverse
gmatch = string.gmatch
date, time = os.date, os.time
floor, ceil, abs, sqrt = math.floor, math.ceil, math.abs, math.sqrt
mod = math.fmod
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
function strtrim(s, chars)
  if chars then
    local p = "[" .. chars:gsub("[%]%^%-]", "%%%0") .. "]"
    return (s:gsub("^" .. p .. "+", ""):gsub(p .. "+$", ""))
  end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end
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
function strjoin(sep, ...) return table.concat({ ... }, sep) end
function strconcat(...) return table.concat({ ... }) end
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function tInvert(t) local o = {} for k, v in pairs(t) do o[v] = k end return o end
function CopyTable(t, seen)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end
  return o
end
function Mixin(o, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end return o end
function CreateFromMixins(...) return Mixin({}, ...) end
function CreateAndInitFromMixin(m, ...) local o = Mixin({}, m); if o.Init then o:Init(...) end return o end
function hooksecurefunc(a, b, c)
  local tbl, name, fn = a, b, c
  if type(a) == "string" then tbl, name, fn = _G, a, b end
  local orig = tbl[name]
  if type(orig) ~= "function" then error("hooksecurefunc: " .. tostring(name) .. " is not a function", 2) end
  tbl[name] = function(...)
    local r = table.pack(orig(...))
    SIM.pcall(fn, ...)
    return table.unpack(r, 1, r.n)
  end
end
function securecall(fn, ...) if type(fn) == "string" then fn = _G[fn] end return SIM.pcall(fn, ...) end
function securecallfunction(fn, ...) return SIM.pcall(fn, ...) end
function issecurevariable() return true, nil end
function issecure() return false end
function forceinsecure() end
function issecretvalue() return false end
function canaccessvalue() return true end
function canaccesstable() return true end
function debugprofilestop() return (SIM.clock or 0) * 1000 end
function GetFramerate() return 60 end
function Ambiguate(name, context) if type(name) ~= "string" then return name end return (name:gsub("%-.*$", "")) end
bit = {
  band = function(a, b) return a & b end, bor = function(a, b) return a | b end, bxor = function(a, b) return a ~ b end,
  bnot = function(a) return ~a end, lshift = function(a, n) return a << n end, rshift = function(a, n) return a >> n end,
}

-- ---------- clock and timers ----------

SIM.clock = 1000
local serverBase = os.time()
local timers = {}
function GetTime() return SIM.clock end
function GetTimePreciseSec() return SIM.clock end
function GetServerTime() return serverBase + floor(SIM.clock - 1000) end
function SIM.time() return SIM.clock end
function SIM.advance(dt)
  local target = SIM.clock + dt
  for _ = 1, 10000 do
    local due, idx
    for i, t in ipairs(timers) do
      if not t.cancelled and t.at <= target and (not due or t.at < due.at) then due, idx = t, i end
    end
    if not due then break end
    SIM.clock = max(SIM.clock, due.at)
    if due.every and (due.left == nil or due.left > 1) then
      due.at = due.at + due.every
      if due.left then due.left = due.left - 1 end
    else
      table.remove(timers, idx)
      due.cancelled = true
    end
    SIM.pcall(due.fn, due.handle)
  end
  for i = #timers, 1, -1 do if timers[i].cancelled then table.remove(timers, i) end end
  SIM.clock = target
end
local function addTimer(delay, fn, every, count)
  if type(fn) ~= "function" then error("C_Timer: callback must be a function", 3) end
  local t = { at = SIM.clock + max(0, tonumber(delay) or 0), fn = fn, every = every, left = count }
  local handle = {}
  function handle:Cancel() t.cancelled = true end
  function handle:IsCancelled() return t.cancelled == true end
  t.handle = handle
  timers[#timers + 1] = t
  return handle
end
C_Timer = {
  After = function(d, fn) addTimer(d, fn) end,
  NewTimer = function(d, fn) return addTimer(d, fn) end,
  NewTicker = function(d, fn, n) return addTimer(d, fn, max(0.01, tonumber(d) or 0.1), n) end,
}

-- ---------- Blizzard fonts and frames ----------

local FRIZ, ARIAL = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF"
local function blizzFont(name, file, size, r, g, b)
  local f = CreateFont(name)
  f:SetFont(file, size, "")
  f:SetTextColor(r or 1, g or 0.82, b or 0)
  f:SetShadowColor(0, 0, 0, 1)
  f:SetShadowOffset(1, -1)
  return f
end
blizzFont("GameFontNormal", FRIZ, 12)
blizzFont("GameFontNormalSmall", FRIZ, 10)
blizzFont("GameFontNormalLarge", FRIZ, 16)
blizzFont("GameFontNormalHuge", FRIZ, 20)
blizzFont("GameFontHighlight", FRIZ, 12, 1, 1, 1)
blizzFont("GameFontHighlightSmall", FRIZ, 10, 1, 1, 1)
blizzFont("GameFontHighlightLarge", FRIZ, 16, 1, 1, 1)
blizzFont("GameFontDisable", FRIZ, 12, 0.5, 0.5, 0.5)
blizzFont("GameFontDisableSmall", FRIZ, 10, 0.5, 0.5, 0.5)
blizzFont("GameFontWhite", FRIZ, 12, 1, 1, 1)
blizzFont("GameFontGreen", FRIZ, 12, 0.1, 1, 0.1)
blizzFont("GameFontRed", FRIZ, 12, 1, 0.1, 0.1)
blizzFont("ChatFontNormal", ARIAL, 14, 1, 1, 1)
blizzFont("ChatFontSmall", ARIAL, 12, 1, 1, 1)
blizzFont("GameTooltipText", FRIZ, 12, 1, 1, 1)
blizzFont("GameTooltipHeaderText", FRIZ, 14, 1, 1, 1)
blizzFont("ObjectiveTrackerLineFont", FRIZ, 12, 0.8, 0.8, 0.8)
blizzFont("SystemFont_Shadow_Med1", FRIZ, 12)
NumberFontNormal = blizzFont("NumberFontNormal", ARIAL, 12, 1, 1, 1)

GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
GameTooltip:SetFrameStrata("TOOLTIP")
GameTooltip:Hide()
ItemRefTooltip = CreateFrame("GameTooltip", "ItemRefTooltip", UIParent)
ItemRefTooltip:SetFrameStrata("TOOLTIP")
ItemRefTooltip:Hide()

-- The minimap, so the crest button has something to sit on.
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -30)
Minimap:SetFrameStrata("LOW")
do
  local t = Minimap:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetTexture("sim:minimap")
  local border = Minimap:CreateTexture(nil, "OVERLAY"); border:SetPoint("TOPLEFT", -6, 6); border:SetPoint("BOTTOMRIGHT", 6, -6); border:SetTexture("sim:minimap-border")
  local zone = Minimap:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  zone:SetPoint("BOTTOM", Minimap, "TOP", 0, 10)
  zone:SetText("Stormwind City")
  SIM.zoneText = zone
end
MinimapCluster = Minimap

-- The micro menu's guild button: opening Blizzard's guild window is something the sim can only report.
GuildMicroButton = CreateFrame("Button", "GuildMicroButton", UIParent)
GuildMicroButton:SetSize(28, 36)
GuildMicroButton:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -12, 8)
do
  local t = GuildMicroButton:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture("sim:micro-guild")
  GuildMicroButton:SetHighlightTexture("sim:micro-hl")
  GuildMicroButton:SetScript("OnClick", function() SIM.log("game", "Blizzard's guild window would open here (not simulated).") end)
  GuildMicroButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText("Guild & Communities (J)", 1, 1, 1); GameTooltip:Show()
  end)
  GuildMicroButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

UISpecialFrames = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) SIM.log("chat", tostring(text)) end }
ChatFrame1 = DEFAULT_CHAT_FRAME
SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME

-- ---------- tables Blizzard's UI defines ----------

local CLASS_RGB = {
  WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 },
  PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 },
  DRUID = { 1, 0.49, 0.04 }, DEATHKNIGHT = { 0.77, 0.12, 0.23 }, MONK = { 0, 1, 0.6 },
}
RAID_CLASS_COLORS = {}
for k, c in pairs(CLASS_RGB) do
  local col = CreateColor(c[1], c[2], c[3], 1)
  col.colorStr = string.format("ff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
  RAID_CLASS_COLORS[k] = col
end
CLASS_ICON_TCOORDS = {
  WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
  DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
  PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11 }
local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman",
  MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid", DEATHKNIGHT = "Death Knight", MONK = "Monk" }
LOCALIZED_CLASS_NAMES_MALE = CLASS_NAMES
CLASS_SORT_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
C_CreatureInfo = {
  GetClassInfo = function(id)
    for file, i in pairs(CLASS_IDS) do if i == id then return { className = CLASS_NAMES[file], classFile = file, classID = i } end end
  end,
}
function GetNumClasses() return 11 end
function GetClassInfo(i) local c = C_CreatureInfo.GetClassInfo(i) if c then return c.className, c.classFile, c.classID end end

ITEM_QUALITY_COLORS = {}
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }
for q, hex in pairs(QUALITY) do
  local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
  ITEM_QUALITY_COLORS[q] = { r = r, g = g, b = b, hex = "|cff" .. hex, color = CreateColor(r, g, b, 1) }
end
ChatTypeInfo = {
  GUILD = { r = 0.25, g = 1, b = 0.25 }, OFFICER = { r = 0.25, g = 0.75, b = 0.25 }, SAY = { r = 1, g = 1, b = 1 },
  WHISPER = { r = 1, g = 0.5, b = 1 }, PARTY = { r = 0.67, g = 0.67, b = 1 }, RAID = { r = 1, g = 0.5, b = 0 },
  SYSTEM = { r = 1, g = 1, b = 0 }, CHANNEL = { r = 1, g = 0.75, b = 0.75 }, YELL = { r = 1, g = 0.25, b = 0.25 },
}
Enum = {
  ClubStreamType = { General = 0, Guild = 1, Officer = 2, Other = 3 },
  CalendarEventType = { Raid = 0, Dungeon = 1, PvP = 2, Meeting = 3, Other = 4, HeroicDeprecated = 5 },
  SendAddonMessageResult = { Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3, InvalidChatType = 4,
    NotInGroup = 5, TargetRequired = 6, InvalidChannel = 7, ChannelThrottle = 8, GeneralError = 9, NotInGuild = 10 },
  TooltipDataLineType = { ItemEnchantmentPermanent = 15 },
  CraftingReagentType = { Basic = 1 },
}
MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }
SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
function PlaySound() end
function PlaySoundFile() end

-- Global strings the addon formats.
GUILDEVENT_TYPE_JOIN = "%s joined the guild."
GUILDEVENT_TYPE_INVITE = "%s invited %s to the guild."
GUILDEVENT_TYPE_PROMOTE = "%s promoted %s to %s."
GUILDEVENT_TYPE_DEMOTE = "%s demoted %s to %s."
GUILDEVENT_TYPE_REMOVE = "%s removed %s from the guild."
GUILDEVENT_TYPE_QUIT = "%s has left the guild."
PROFESSIONS_TITLE, SECONDARY_SKILLS = "Professions", "Secondary Skills"
UNKNOWN = "Unknown"
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
ERR_GUILD_PROMOTE_SSS = "%s has promoted %s to %s."
ERR_GUILD_DEMOTE_SSS = "%s has demoted %s to %s."
ERR_GUILD_REMOVE_SS = "%s has been kicked out of the guild by %s."
ERR_GUILD_LEADER_CHANGED_SS = "%s has made %s the new Guild Master."
OBJECTIVE_TRACKER_COLOR = { Header = { r = 1, g = 0.82, b = 0 }, Normal = { r = 0.8, g = 0.8, b = 0.8 } }
PROFESSIONS_TRACKER_REAGENT_FORMAT = "%s %s"
PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT = "%d/%d"
QUEST_DASH = "- "
TimeUtil = {
  GetRecentTimeDate = function(y, m, d, h)
    if (y or 0) > 0 then return y .. " yr" elseif (m or 0) > 0 then return m .. " mo" elseif (d or 0) > 0 then return d .. " day" .. (d > 1 and "s" or "")
    elseif (h or 0) > 0 then return h .. " hr" end
    return "< an hour"
  end,
}

-- ---------- the player ----------

SIM.player = SIM.player or { first = "Damndionic", surname = "Dipndots", classFile = "WARLOCK", race = "Human", raceFile = "Human",
  level = 25, faction = "Alliance", realm = "Forever", guid = "Player-1-0000AAAA" }
SIM.role = SIM.role or "gm" -- gm / officer / member / none
SIM.combat = false
SIM.instance = nil

function UnitName(unit)
  if unit == "player" then return SIM.player.first, SIM.player.surname end
  return nil
end
function UnitFullName(unit) if unit == "player" then return SIM.player.first, SIM.player.realm end end
function UnitGUID(unit) if unit == "player" then return SIM.player.guid end end
function UnitClass(unit) if unit == "player" then return CLASS_NAMES[SIM.player.classFile], SIM.player.classFile, CLASS_IDS[SIM.player.classFile] end end
function UnitClassBase(unit) if unit == "player" then return SIM.player.classFile, CLASS_IDS[SIM.player.classFile] end end
function UnitLevel(unit) if unit == "player" then return SIM.player.level end return 0 end
function UnitRace(unit) if unit == "player" then return SIM.player.race, SIM.player.raceFile end end
function UnitSex() return 2 end
function UnitFactionGroup(unit) if unit == "player" then return SIM.player.faction, SIM.player.faction end end
function UnitExists(unit) return unit == "player" end
function UnitIsPlayer(unit) return unit == "player" end
function UnitIsUnit(a, b) return a == b end
function UnitInRaid() return nil end
function UnitInParty() return false end
function UnitPVPRank() return 0 end
function UnitHealthMax() return 1000 end
function UnitPowerMax() return 800 end
function UnitPowerType() return 0, "MANA" end
function UnitArmor() return 1637, 1637, 1637, 0, 0 end
function UnitDefenseSkill() return 300, 7 end
function GetDodgeChance() return 23.4567 end
function GetParryChance() return 5 end
function GetBlockChance() return 0 end
function GetRealmName() return SIM.player.realm end
function GetNormalizedRealmName() return (SIM.player.realm:gsub("[%s%-]", "")) end
function GetCurrentRegion() return 1 end
function GetCurrentRegionName() return "US" end
function GetLocale() return "enUS" end
function GetBuildInfo() return "1.60.1", "70235", "Oct 20 2026", 16001, "", "", 16001 end
function InCombatLockdown() return SIM.combat == true end
function IsInInstance() return SIM.instance ~= nil, SIM.instance or "none" end
function GetInstanceInfo() if SIM.instance then return "Barrow Deeps", SIM.instance, 0, "", 10 end return "Eastern Kingdoms", "none" end
-- The raid you're in (a list of roster entries), when a scenario puts you in one.
function IsInGroup() return SIM.raid ~= nil end
function IsInRaid() return SIM.raid ~= nil end
function GetNumGroupMembers() return SIM.raid and #SIM.raid or 0 end
function UnitInRaid(unit) if SIM.raid and unit == "player" then return 1 end end
function GetLootMethod() if SIM.raid then return "master", 0, 1 end return "group" end
function GetRaidRosterInfo(i)
  local m = SIM.raid and SIM.raid[i]
  if not m then return end
  return m.name, i == 1 and 2 or 0, 1, m.level, CLASS_NAMES[m.classFile], m.classFile, m.zone, true, false
end
local baseUnitName = UnitName
function UnitName(unit)
  local i = type(unit) == "string" and tonumber(unit:match("^raid(%d+)$") or unit:match("^party(%d+)$"))
  if i and SIM.raid and SIM.raid[i] then return strsplit("-", SIM.raid[i].name) end
  return baseUnitName(unit)
end
function IsShiftKeyDown() return SIM.mods and SIM.mods.shift or false end
function IsControlKeyDown() return SIM.mods and SIM.mods.ctrl or false end
function IsAltKeyDown() return SIM.mods and SIM.mods.alt or false end
function IsModifiedClick(what) return (what == "CHATLINK" or what == "DRESSUP") and IsShiftKeyDown() or false end
function GetCursorPosition() return SIM.mouseX or 0, SIM.mouseY or 0 end
function GetScreenWidth() return SIM.screenRect[3] end
function GetScreenHeight() return SIM.screenRect[4] end
function GetRealZoneText() return "Stormwind City" end
function GetZoneText() return "Stormwind City" end
function GetCVar() return nil end
function GetCVarBool() return false end
function SetCVar() end
function C_CVar_GetCVar() end
C_CVar = { GetCVar = function() return nil end, SetCVar = noop, GetCVarBool = function() return false end }
function ReloadUI() SIM.log("blocked", "ReloadUI() from addon code: on this client that's \"Interface action failed because of an AddOn\".") end
function UIParentLoadAddOn() return true end
function ShowUIPanel(f) if f and f.Show then f:Show() end end
function HideUIPanel(f) if f and f.Hide then f:Hide() end end
function StaticPopup_Hide() end
function StaticPopup_Show(which) SIM.log("game", "StaticPopup_Show(" .. tostring(which) .. ")") end
function CloseDropDownMenus() end
function GetBindingKey(action) if action == "TOGGLEGUILDTAB" then return "J" end end
function GetBindingAction(key) if key == "J" then return "TOGGLEGUILDTAB" end return "" end
function SetItemRef(link, text, button) SIM.log("game", "SetItemRef " .. tostring(link)) end

-- ---------- addons ----------

SIM.toc = SIM.toc or {}
C_AddOns = {
  GetAddOnMetadata = function(name, field) if name == "Perpetua" then return SIM.toc[field] end end,
  IsAddOnLoaded = function(name) return name == "Perpetua", name == "Perpetua" end,
  LoadAddOn = function() return true end,
  GetNumAddOns = function() return 1 end,
  GetAddOnInfo = function() return "Perpetua", "Perpetua", "", true end,
  EnableAddOn = noop, DisableAddOn = noop,
}
GetAddOnMetadata = C_AddOns.GetAddOnMetadata
IsAddOnLoaded = C_AddOns.IsAddOnLoaded

-- ---------- settings (shown in the page's Options panel) ----------

SIM.settings = {}
Settings = {
  VarType = { Boolean = "boolean", Number = "number", String = "string" },
  RegisterVerticalLayoutCategory = function(name) return { name = name, GetID = function() return name end } end,
  RegisterCanvasLayoutCategory = function(frame, name) return { name = name, frame = frame, GetID = function() return name end } end,
  RegisterProxySetting = function(cat, var, varType, name, default, get, set)
    local s = { var = var, varType = varType, name = name, default = default, get = get, set = set }
    SIM.settings[#SIM.settings + 1] = s
    function s:GetValue() return self.get() end
    function s:SetValue(v) self.set(v) end
    return s
  end,
  RegisterAddOnSetting = function(cat, var, key, tbl, varType, name, default)
    local s = { var = var, varType = varType, name = name, default = default,
      get = function() local v = tbl[key] if v == nil then return default end return v end, set = function(v) tbl[key] = v end }
    SIM.settings[#SIM.settings + 1] = s
    return s
  end,
  CreateCheckbox = function(cat, s, tip) s.kind = "checkbox"; s.tip = tip; return s end,
  CreateCheckBox = function(cat, s, tip) s.kind = "checkbox"; s.tip = tip; return s end,
  CreateSliderOptions = function(lo, hi, step)
    return { lo = lo, hi = hi, step = step, SetLabelFormatter = function(self, where, fn) self.fmt = fn end }
  end,
  CreateSlider = function(cat, s, options, tip) s.kind = "slider"; s.options = options; s.tip = tip; return s end,
  RegisterAddOnCategory = function(cat) SIM.settingsCategory = cat.name end,
  OpenToCategory = function(id) SIM.log("game", "Options > AddOns > " .. tostring(id) .. " would open (see the Options panel on the right).") end,
}
MinimalSliderWithSteppersMixin = { Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 } }

-- ---------- context menus ----------

local MenuNode = {}
MenuNode.__index = function(t, k)
  local v = MenuNode[k]
  if v then return v end
  if type(k) == "string" and k:match("^%u") then return noop end
end
local function menuNode(kind, text) return setmetatable({ kind = kind, text = text, items = {} }, MenuNode) end
function MenuNode:CreateTitle(text) local n = menuNode("title", text); table.insert(self.items, n); return n end
function MenuNode:CreateButton(text, fn, data) local n = menuNode("button", text); n.fn, n.data = fn, data; table.insert(self.items, n); return n end
function MenuNode:CreateCheckbox(text, isSelected, setSelected, data)
  local n = menuNode("checkbox", text); n.isSelected, n.setSelected, n.data = isSelected, setSelected, data; table.insert(self.items, n); return n
end
function MenuNode:CreateRadio(text, isSelected, setSelected, data)
  local n = menuNode("radio", text); n.isSelected, n.setSelected, n.data = isSelected, setSelected, data; table.insert(self.items, n); return n
end
function MenuNode:CreateDivider() local n = menuNode("divider", ""); table.insert(self.items, n); return n end
function MenuNode:CreateSpacer() local n = menuNode("divider", ""); table.insert(self.items, n); return n end
function MenuNode:SetEnabled(v) self.enabled = v and true or false end
function MenuNode:IsEnabled() return self.enabled ~= false end
function MenuNode:SetTooltip(fn) self.tooltip = fn end
MenuUtil = {
  CreateContextMenu = function(owner, generator)
    local root = menuNode("root")
    SIM.pcall(generator, owner, root)
    SIM.menu = { x = (SIM.mouseX or 400) + 2, y = (SIM.mouseY or 400) - 2, root = root, owner = owner }
    SIM.changed()
    return root
  end,
}

-- ---------- chat ----------

local filters = {}
ChatFrameUtil = {
  AddMessageEventFilter = function(event, fn) filters[event] = filters[event] or {}; table.insert(filters[event], fn) end,
  RemoveMessageEventFilter = function(event, fn)
    for i, f in ipairs(filters[event] or {}) do if f == fn then table.remove(filters[event], i) return end end
  end,
  SendTell = function(name) SIM.log("game", "Chat box opens: /w " .. tostring(name) .. " ") end,
  OpenChat = function(text) SIM.log("game", "Chat box opens with: " .. tostring(text)) end,
}
ChatFrame_AddMessageEventFilter = ChatFrameUtil.AddMessageEventFilter
ChatFrame_RemoveMessageEventFilter = ChatFrameUtil.RemoveMessageEventFilter
ChatFrame_SendTell = ChatFrameUtil.SendTell
ChatFrame_OpenChat = ChatFrameUtil.OpenChat
SIM.filters = filters

local CHAT_LABEL = { CHAT_MSG_RAID = "[Raid]", CHAT_MSG_RAID_WARNING = "[Raid Warning]", CHAT_MSG_RAID_LEADER = "[Raid Leader]", CHAT_MSG_GUILD = "[Guild]", CHAT_MSG_OFFICER = "[Officer]", CHAT_MSG_SAY = "", CHAT_MSG_YELL = "",
  CHAT_MSG_WHISPER = "[Whisper]", CHAT_MSG_CHANNEL = "[1. General]", CHAT_MSG_SYSTEM = "", CHAT_MSG_PARTY = "[Party]" }
-- A chat line: events to the addon first, then the chat frame's filters decide whether it shows.
function SIM.chatEvent(event, msg, sender, ...)
  SIM.fire(event, msg, sender, ...)
  for _, fn in ipairs(filters[event] or {}) do
    local ok, hide = pcall(fn, ChatFrame1, event, msg, sender, ...)
    if ok and hide == true then
      SIM.log("filtered", (CHAT_LABEL[event] or event) .. " " .. (sender and sender ~= "" and ("[" .. sender .. "]: ") or "") .. msg)
      return
    end
  end
  SIM.log(event == "CHAT_MSG_SYSTEM" and "system" or "chat", (CHAT_LABEL[event] or event) .. " " .. (sender and sender ~= "" and ("[" .. sender .. "]: ") or "") .. msg)
end
function SIM.system(msg) SIM.chatEvent("CHAT_MSG_SYSTEM", msg, "", "", "", "", 0, 0, "", 0, 0, nil, 0) end

C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  IsAddonMessagePrefixRegistered = function() return true end,
  SendAddonMessage = function(prefix, text, channel, target)
    if InCombatLockdown() and SIM.instance then return Enum.SendAddonMessageResult.AddonMessageThrottle end
    SIM.log("addon", prefix .. " → " .. tostring(channel) .. ": " .. tostring(text):sub(1, 90) .. (#tostring(text) > 90 and "…" or ""))
    -- The server echoes guild messages back to the sender.
    local me = SIM.player.first .. "-" .. (SIM.player.surname or "")
    C_Timer.After(0.05, function() SIM.fire("CHAT_MSG_ADDON", prefix, text, channel, me, me, 0, 0, "", 0) end)
    return Enum.SendAddonMessageResult.Success
  end,
  SendChatMessage = function(msg, chatType) SIM.chatMessage(msg, chatType) end,
}
C_ChatInfo.SendAddonMessageLogged = C_ChatInfo.SendAddonMessage
SendAddonMessage = C_ChatInfo.SendAddonMessage
function SendChatMessage(msg, chatType, lang, target) SIM.chatMessage(msg, chatType, target) end
function SIM.chatMessage(msg, chatType, target)
  chatType = (chatType or "SAY"):upper()
  if chatType == "RAID_WARNING" and SIM.raid and msg:find("/roll 100", 1, true) then SIM.raidRolls() end
  local me = SIM.player.first .. "-" .. (SIM.player.surname or "")
  if chatType == "GUILD" or chatType == "OFFICER" then
    local m = SIM.club.add(chatType == "GUILD" and "s-guild" or "s-off", me, CLASS_IDS[SIM.player.classFile], msg)
    SIM.fire("CLUB_MESSAGE_ADDED", SIM.club.id, m.stream, m.messageId)
  end
  SIM.chatEvent("CHAT_MSG_" .. chatType, msg, me, "Common", "", target or "", "", 0, 0, "", 0, 0, SIM.player.guid)
end

-- ---------- items ----------

local SLOT_NAMES = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands", "Finger", "Finger",
  "Trinket", "Trinket", "Back", "Main Hand", "Off Hand", "Ranged", "Tabard" }
SIM.items = {}
local itemsBuilt = false
-- Names, qualities and item levels from every profile the guild has shared (what the beta saw).
local function buildItems()
  if itemsBuilt or not SIM.ns or not SIM.ns.players then return end
  itemsBuilt = true
  local ns = SIM.ns
  local function addGear(list)
    for _, g in ipairs(list or {}) do
      if type(g) == "table" and g.id and not SIM.items[g.id] then SIM.items[g.id] = { name = g.n, q = g.q, il = g.il, slot = g.s } end
    end
  end
  for _, gd in pairs(PerpetuaDB and PerpetuaDB.guilds or {}) do
    for _, rec in pairs(gd.players or {}) do
      if type(rec) == "table" then
        local p = rec.profile
        if type(p) == "table" and p.gear then addGear(p.gear) end
        if rec.pz then local ok, full = pcall(ns.unpack, rec.pz, 600000) if ok and type(full) == "table" then addGear(full.gear) end end
      end
    end
    for _, l in ipairs(gd.loot or {}) do
      if type(l) == "table" and l.it and not SIM.items[l.it] then SIM.items[l.it] = { name = l.name, q = l.q } end
    end
  end
end
function SIM.item(id)
  id = tonumber(id)
  if not id then return nil end
  buildItems()
  return SIM.items[id]
end
local function itemLink(id, it)
  local q = it and it.q or 1
  return ITEM_QUALITY_COLORS[q].hex .. "|Hitem:" .. id .. "::::::::" .. (SIM.player.level or 60) .. ":::::|h[" .. (it and it.name or ("Item " .. id)) .. "]|h|r"
end
local function idOf(x)
  if type(x) == "number" then return x end
  if type(x) == "string" then return tonumber(x:match("item:(%d+)") or x) end
end
SIM_SLOT_WORDS = {
  { "boots", "INVTYPE_FEET" }, { "slippers", "INVTYPE_FEET" }, { "gloves", "INVTYPE_HAND" }, { "gauntlets", "INVTYPE_HAND" },
  { "belt", "INVTYPE_WAIST" }, { "cloak", "INVTYPE_CLOAK" }, { "cape", "INVTYPE_CLOAK" }, { "robe", "INVTYPE_ROBE" },
  { "vest", "INVTYPE_CHEST" }, { "tunic", "INVTYPE_CHEST" }, { "breastplate", "INVTYPE_CHEST" }, { "shirt", "INVTYPE_BODY" },
  { "shoulders", "INVTYPE_SHOULDER" }, { "pauldrons", "INVTYPE_SHOULDER" }, { "leggings", "INVTYPE_LEGS" }, { "pants", "INVTYPE_LEGS" },
  { "hood", "INVTYPE_HEAD" }, { "helm", "INVTYPE_HEAD" }, { "headband", "INVTYPE_HEAD" }, { "bracers", "INVTYPE_WRIST" },
  { "wristguards", "INVTYPE_WRIST" }, { "bag", "INVTYPE_BAG", "Container", 1 }, { "pack", "INVTYPE_BAG", "Container", 1 },
  { "sword", "INVTYPE_WEAPON", "Weapon", 2 }, { "axe", "INVTYPE_WEAPON", "Weapon", 2 }, { "mace", "INVTYPE_WEAPON", "Weapon", 2 },
}
local function getItemInfo(x)
  local id = idOf(x)
  local it = SIM.item(id)
  if not it then return nil end
  return it.name, itemLink(id, it), it.q or 1, it.il or 1, 1, "Armor", "Miscellaneous", 1, "", "sim/item/" .. id, 0, 4, 0
end
C_Item = {
  GetItemInfo = getItemInfo,
  -- The slot from the item's name (the sim has names, not item data), so the Professions book groups as in game.
  GetItemInfoInstant = function(x)
    local id = idOf(x)
    local it = SIM.item(id)
    if not it then return id end -- unknown to the sim: the addon falls back to the recipe's name
    local name = (it.name or ""):lower()
    for _, w in ipairs(SIM_SLOT_WORDS) do
      if name:find(w[1]) then return id, w[3] or "Armor", "Miscellaneous", w[2], "sim/item/" .. tostring(id), w[4] or 4, 0 end
    end
    if name:find("potion") or name:find("elixir") or name:find("flask") then return id, "Consumable", name:find("potion") and "Potion" or name:find("elixir") and "Elixir" or "Flask", "", "sim/item/" .. tostring(id), 0, 1 end
    return id, "Trade Goods", "Miscellaneous", "", "sim/item/" .. tostring(id), 7, 0
  end,
  GetItemNameByID = function(x) local it = SIM.item(idOf(x)) return it and it.name end,
  GetItemQualityByID = function(x) local it = SIM.item(idOf(x)) return it and it.q end,
  GetItemIconByID = function(x) local id = idOf(x) return id and ("sim/item/" .. id) end,
  GetDetailedItemLevelInfo = function(x) local it = SIM.item(idOf(x)) return it and it.il end,
  GetItemCount = function() return 0 end,
  RequestLoadItemDataByID = noop,
  IsItemDataCachedByID = function() return true end,
  GetItemLink = function(x) local id = idOf(x) return id and itemLink(id, SIM.item(id)) end,
}
GetItemInfo = getItemInfo
GetItemIcon = C_Item.GetItemIconByID
GetItemCount = C_Item.GetItemCount
GetDetailedItemLevelInfo = C_Item.GetDetailedItemLevelInfo
ItemUtil = { GetCraftingReagentCount = function() return 0 end }
C_Spell = { GetSpellName = function(id) return "Spell " .. tostring(id) end, GetSpellInfo = function() return nil end }
function GetSpellInfo() return nil end
C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, GetNumQuestLogEntries = function() return 0 end }
C_TooltipInfo = nil

-- Tooltips for links: items show what the guild's data knows about them.
function SIM.tooltipLink(tt, link)
  link = tostring(link)
  local id = tonumber(link:match("item:(%d+)"))
  if id then
    local it = SIM.item(id)
    local q = it and it.q or 1
    local c = ITEM_QUALITY_COLORS[q]
    tt:AddLine(it and it.name or ("Item " .. id), c.r, c.g, c.b)
    if it and it.il then tt:AddLine("Item Level " .. it.il, 1, 0.82, 0) end
    if it and it.slot then tt:AddLine(SLOT_NAMES[it.slot] or "", 1, 1, 1) end
    tt:AddLine("Item " .. id .. " (the simulator only knows its name and level)", 0.5, 0.5, 0.5, true)
    return
  end
  if link:find("^addon:") or link:find("^player:") then error("SetHyperlink: not a tooltip link") end
  tt:AddLine(link, 1, 1, 1)
end

-- ---------- the guild ----------

SIM.guildName = SIM.guildName or "Perpetua"
local RANKS = { "Guild Master", "Officer", "Veteran", "Member", "Initiate" }
SIM.ranks = RANKS
SIM.roster = SIM.roster or {}
-- roster entry: { name = "First-Surname", rank = index (0 = GM), level, classFile, zone, note, onote, online, lastOnline = {y,m,d,h} }
local function myEntry()
  local key = SIM.player.first .. "-" .. (SIM.player.surname or "")
  for _, m in ipairs(SIM.roster) do if m.name == key then return m end end
end
SIM.myEntry = myEntry
local function myRank()
  if SIM.role == "gm" then return 0 elseif SIM.role == "officer" then return 1 elseif SIM.role == "member" then return 3 end
end
function IsInGuild() return SIM.role ~= "none" and SIM.guildKnown ~= false end
function GetGuildInfo(unit)
  if unit ~= "player" or SIM.role == "none" or SIM.guildKnown == false then return nil end
  local r = myRank()
  return SIM.guildName, RANKS[r + 1], r, SIM.player.realm
end
function IsGuildLeader() return SIM.role == "gm" end
function IsGuildMember() return SIM.role ~= "none" end
function CanGuildInvite() return SIM.role == "gm" end
function CanGuildPromote() return SIM.role == "gm" or SIM.role == "officer" end
function CanGuildDemote() return SIM.role == "gm" or SIM.role == "officer" end
function CanGuildRemove() return SIM.role == "gm" or SIM.role == "officer" end
function CanEditPublicNote() return SIM.role == "gm" or SIM.role == "officer" end
function CanEditOfficerNote() return SIM.role == "gm" or SIM.role == "officer" end
function CanViewOfficerNote() return SIM.role == "gm" or SIM.role == "officer" end
function CanEditMOTD() return SIM.role == "gm" or SIM.role == "officer" end
function CanEditGuildInfo() return SIM.role == "gm" end
function GetNumGuildMembers()
  if SIM.role == "none" then return 0, 0, 0 end
  local online = 0
  for _, m in ipairs(SIM.roster) do if m.online then online = online + 1 end end
  return #SIM.roster, online, online
end
function GetGuildRosterInfo(i)
  local m = SIM.roster[i]
  if not m then return end
  local isMe = m == myEntry()
  local rank = isMe and myRank() or m.rank
  return m.name, RANKS[rank + 1], rank, m.level, CLASS_NAMES[m.classFile], m.zone or "", m.note or "", m.onote or "",
    m.online or isMe, m.status or 0, m.classFile, 0, 0, false, false, 0, m.guid or ("Player-1-" .. i)
end
function GetGuildRosterLastOnline(i)
  local m = SIM.roster[i]
  if not m or m.online then return 0, 0, 0, 0 end
  local l = m.lastOnline or { 0, 0, 2, 0 }
  return l[1], l[2], l[3], l[4]
end
function GuildControlGetNumRanks() return #RANKS end
function GuildControlGetRankName(i) return RANKS[i] end
function GuildRoster() SIM.rosterRequested() end
function GetGuildRosterMOTD() return SIM.motd or "" end
function SIM.rosterRequested()
  if SIM.rosterPending then return end
  SIM.rosterPending = true
  C_Timer.After(0.3, function() SIM.rosterPending = false; SIM.fire("GUILD_ROSTER_UPDATE", false) end)
end
SIM.motd = SIM.motd or "Raids Mon & Wed 8:30-11 ET. Sign up on perpetua.gg or in /ppta."
SIM.guildInfo = SIM.guildInfo or "Perpetua: Alliance PvP on WoW Forever. perpetua.gg"
C_GuildInfo = {
  GuildRoster = function() SIM.rosterRequested() end,
  CanViewOfficerNote = CanViewOfficerNote, CanEditOfficerNote = CanEditOfficerNote,
  CanSpeakInGuildChat = function() return SIM.role ~= "none" end,
  IsGuildRankAssignmentAllowed = function(guid, rank) return true end,
  GetMOTD = function() return SIM.motd end,
  GetInfoText = function() return SIM.guildInfo end,
  Invite = function(name) SIM.log("game", "Guild invite sent to " .. tostring(name)); SIM.system("You have invited " .. tostring(name) .. " to join your guild.") end,
  QueryGuildEventLog = noop,
}
-- What the game forbids addons to call: the call is refused and the addon blamed.
for _, fn in ipairs({ "SetGuildRankOrder", "RemoveFromGuild", "SetNote", "SetMOTD", "SetInfoText", "Promote", "Demote", "Uninvite", "SetLeader", "Leave", "Disband" }) do
  C_GuildInfo[fn] = function()
    SIM.log("blocked", "ADDON_ACTION_FORBIDDEN: Perpetua called C_GuildInfo." .. fn .. "(), which only Blizzard's UI may use")
    SIM.fire("ADDON_ACTION_FORBIDDEN", "Perpetua", "C_GuildInfo." .. fn .. "()")
  end
end
function GuildInvite(name) C_GuildInfo.Invite(name) end
function QueryGuildEventLog() end
SIM.guildEvents = SIM.guildEvents or {}
function GetNumGuildEvents() return #SIM.guildEvents end
function GetGuildEventInfo(i) local e = SIM.guildEvents[i] if e then return table.unpack(e) end end
function GuildControlUI_Show() SIM.log("game", "Blizzard's Guild Control window would open here (not simulated).") end
function AcceptGuild() SIM.log("game", "AcceptGuild()") end
function DeclineGuild() SIM.log("game", "DeclineGuild(): the guild invite was declined") end
function DeclineGroup() SIM.log("game", "DeclineGroup(): the group invite was declined") end
function CancelDuel() SIM.log("game", "CancelDuel()") end
function CancelTrade() SIM.log("game", "CancelTrade()") end
function ClosePetition() SIM.log("game", "ClosePetition()") end
function GetPetitionInfo() return nil end
C_PartyInfo = {
  InviteUnit = function(name) SIM.log("game", "Group invite sent to " .. tostring(name)) end,
  LeaveParty = noop,
  GetLootMethod = function() return GetLootMethod() end,
}
InviteUnit = C_PartyInfo.InviteUnit

local function findMember(name)
  if not name then return end
  local key = name:gsub(" ", "-")
  for i, m in ipairs(SIM.roster) do
    if m.name:lower() == key:lower() or m.name:lower():match("^" .. key:lower():gsub("%-", "%%-") .. "%-") then return m, i end
  end
end
SIM.findMember = findMember
local function myFull() return SIM.player.first .. "-" .. (SIM.player.surname or "") end
local function rosterChanged(eventLine)
  if eventLine then table.insert(SIM.guildEvents, eventLine) end
  SIM.fire("GUILD_ROSTER_UPDATE", true)
  SIM.fire("GUILD_RANKS_UPDATE")
end

-- Secure slash commands, as the game runs them (from a secure click or typed by you).
local SECURE = {}
SECURE.gpromote = function(arg)
  local m = findMember(arg)
  if not m then SIM.system(arg .. " is not in your guild.") return end
  if m.rank <= (myRank() or 9) + 1 then SIM.system("You cannot promote " .. arg .. " any further.") return end
  m.rank = m.rank - 1
  SIM.system(string.format(ERR_GUILD_PROMOTE_SSS, SIM.player.first, (m.name:gsub("%-.*", "")), RANKS[m.rank + 1]))
  rosterChanged({ "promote", myFull(), m.name, RANKS[m.rank + 1], 0, 0, 0, 0 })
end
SECURE.gdemote = function(arg)
  local m = findMember(arg)
  if not m then SIM.system(arg .. " is not in your guild.") return end
  if m.rank >= #RANKS - 1 or m.rank <= (myRank() or 9) then SIM.system("You cannot demote " .. arg .. ".") return end
  m.rank = m.rank + 1
  SIM.system(string.format(ERR_GUILD_DEMOTE_SSS, SIM.player.first, (m.name:gsub("%-.*", "")), RANKS[m.rank + 1]))
  rosterChanged({ "demote", myFull(), m.name, RANKS[m.rank + 1], 0, 0, 0, 0 })
end
SECURE.gremove = function(arg)
  local m, i = findMember(arg)
  if not m then SIM.system(arg .. " is not in your guild.") return end
  if m.rank <= (myRank() or 9) then SIM.system("You can't remove " .. arg .. ": their rank is yours or above.") return end
  table.remove(SIM.roster, i)
  SIM.system(string.format(ERR_GUILD_REMOVE_SS, (m.name:gsub("%-.*", "")), SIM.player.first))
  rosterChanged({ "remove", myFull(), m.name, nil, 0, 0, 0, 0 })
end
SECURE.guninvite = SECURE.gremove
SECURE.gleader = function(arg)
  local m = findMember(arg)
  if not m then SIM.system(arg .. " is not in your guild.") return end
  if SIM.role ~= "gm" then SIM.system("You are not the guild master.") return end
  m.rank = 0
  local me = myEntry()
  if me then me.rank = 1 end
  SIM.role = "officer"
  SIM.system(string.format(ERR_GUILD_LEADER_CHANGED_SS, SIM.player.first, (m.name:gsub("%-.*", ""))))
  rosterChanged()
end
SECURE.gquit = function() SIM.system("You would leave the guild here (the sim keeps you in, so you can carry on testing).") end
SECURE.gdisband = function() SIM.system("The guild would be disbanded here (not simulated).") end
SECURE.ginvite = function(arg) C_GuildInfo.Invite(arg) end
SECURE.reload = function() SIM.requestReload() end
SECURE.rl = SECURE.reload
SECURE.g = function(arg) SIM.chatMessage(arg, "GUILD") end
SECURE.o = function(arg) SIM.chatMessage(arg, "OFFICER") end
SECURE.s = function(arg) SIM.chatMessage(arg, "SAY") end
SECURE.say = SECURE.s
SECURE.dump = function(arg)
  local fn, err = load("return " .. arg, "=dump")
  if not fn then SIM.log("chat", "|cffff6666dump: " .. err .. "|r") return end
  local res = table.pack(SIM.pcall(fn))
  local parts = {}
  for i = 1, res.n do parts[i] = SIM.dumpValue(res[i]) end
  SIM.log("chat", "Dump: " .. arg .. " = " .. (res.n > 0 and table.concat(parts, ", ") or "nil"))
end
SECURE.run = function(arg)
  local fn, err = load(arg, "=/run")
  if not fn then SIM.log("chat", "|cffff6666/run: " .. err .. "|r") return end
  SIM.pcall(fn)
end
SECURE.script = SECURE.run
function SIM.dumpValue(v, depth)
  depth = depth or 0
  if type(v) == "string" then return string.format("%q", v) end
  if type(v) ~= "table" then return tostring(v) end
  if v._id and v._type then return tostring(v) end
  if depth >= 2 then return "{…}" end
  local parts, n = {}, 0
  for k, x in pairs(v) do
    n = n + 1
    if n > 12 then parts[#parts + 1] = "…" break end
    parts[#parts + 1] = tostring(k) .. "=" .. SIM.dumpValue(x, depth + 1)
  end
  return "{" .. table.concat(parts, ", ") .. "}"
end

-- A line of chat-box input: slash commands (the addon's and the game's), or plain text said in guild chat.
function SIM.slash(line, fromSecure)
  line = strtrim(line or "")
  if line == "" then return end
  local cmd, rest = line:match("^/(%S+)%s*(.-)$")
  if not cmd then SIM.chatMessage(line, "GUILD") return end
  cmd = cmd:lower()
  for key, fn in pairs(SlashCmdList) do
    for i = 1, 9 do
      local alias = _G["SLASH_" .. key .. i]
      if not alias then break end
      if alias:lower() == "/" .. cmd then
        if fromSecure then SIM.log("game", "macro runs " .. line) end
        SIM.pcall(fn, rest, nil)
        return
      end
    end
  end
  local s = SECURE[cmd]
  if s then
    if fromSecure then SIM.log("secure", line) end
    s(rest)
    return
  end
  SIM.log("chat", "|cffffff00Unknown command: /" .. cmd .. "|r")
end
SlashCmdList = SlashCmdList or {}
function SIM.runMacro(text)
  for line in tostring(text):gmatch("[^\n]+") do SIM.slash(line, true) end
end
function SIM.secureAction(b, button)
  local function attr(k)
    return b:GetAttribute(k) or b:GetAttribute(k .. "1") or b:GetAttribute("*" .. k .. "1") or b:GetAttribute("*" .. k)
  end
  local kind = attr("type")
  if kind == "macro" then
    local text = attr("macrotext")
    if text and text ~= "" then SIM.runMacro(text) else SIM.log("secure", "secure button clicked with no macro text") end
  elseif kind == "click" then
    local target = attr("clickbutton")
    if type(target) == "string" then target = _G[target] end
    if target and target.Click then
      SIM.log("secure", "secure click → " .. (target._name or "a button"))
      target:Click(button)
    end
  elseif kind then
    SIM.log("secure", "secure action type=" .. tostring(kind) .. " (not simulated)")
  end
end

-- Key bindings: override bindings first, then the game's defaults.
local overrides = {}
function SetOverrideBindingClick(owner, priority, key, buttonName, mouse)
  overrides[key] = { click = buttonName, mouse = mouse }
end
function SetOverrideBinding(owner, priority, key, command) overrides[key] = { command = command } end
function ClearOverrideBindings(owner) for k in pairs(overrides) do overrides[k] = nil end end
SIM.overrides = overrides
function SIM.binding(key)
  local full = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
  local o = overrides[full]
  if o and o.click then
    local b = _G[o.click]
    if b and b.Click then SIM.log("game", full .. " → clicks " .. o.click); b:Click(o.mouse or "LeftButton") return true end
  end
  if full == "J" then SIM.log("game", "J → Blizzard's guild window would open (no Perpetua override bound)") return true end
  if key == "ESCAPE" then
    for _, name in ipairs(UISpecialFrames) do
      local f = _G[name]
      if f and f:IsShown() then f:Hide() return true end
    end
    SIM.log("game", "Escape → the game menu would open")
    return true
  end
  if full == "ENTER" then SIM.log("game", "Enter → opens the chat box (use the chat box on the right)") return true end
end

-- ---------- the guild club: chat history ----------

local club = { id = "club-1", streams = { { streamId = "s-guild", streamType = 1, name = "Guild" }, { streamId = "s-off", streamType = 2, name = "Officer" } },
  messages = { ["s-guild"] = {}, ["s-off"] = {} } }
SIM.club = club
local pos = 0
function club.add(stream, name, classID, text, epoch)
  local list = club.messages[stream]
  pos = pos + 1
  epoch = epoch or (GetServerTime() * 1000000 + pos)
  local m = { messageId = { epoch = epoch, position = pos }, content = text, stream = stream,
    author = { name = name, classID = classID, clubType = 2, isSelf = name == myFull() } }
  list[#list + 1] = m
  table.sort(list, function(a, b) return a.messageId.epoch < b.messageId.epoch end)
  return m
end
C_Club = {
  GetGuildClubId = function() return SIM.role ~= "none" and club.id or nil end,
  GetStreams = function() return club.streams end,
  FocusStream = function() return true end,
  UnfocusStream = noop,
  GetMessageRanges = function(_, s)
    local list = club.messages[s] or {}
    if #list == 0 then return {} end
    return { { oldestMessageId = list[1].messageId, newestMessageId = list[#list].messageId } }
  end,
  GetMessagesBefore = function(_, s, newest, n)
    local out = {}
    for _, m in ipairs(club.messages[s] or {}) do if m.messageId.epoch <= newest.epoch then out[#out + 1] = m end end
    while #out > n do table.remove(out, 1) end
    return out
  end,
  GetMessagesInRange = function(_, s, a, b)
    local out = {}
    for _, m in ipairs(club.messages[s] or {}) do if m.messageId.epoch >= a.epoch and m.messageId.epoch <= b.epoch then out[#out + 1] = m end end
    return out
  end,
  RequestMoreMessagesBefore = function() return false end,
  IsBeginningOfStream = function(_, s, id) local l = club.messages[s] return l and l[1] and l[1].messageId.epoch == id.epoch end,
  AdvanceStreamViewMarker = noop,
  GetMessageInfo = function(_, s, id) for _, m in ipairs(club.messages[s] or {}) do if m.messageId.epoch == id.epoch then return m end end end,
  SendMessage = function(_, s, text)
    if SIM.instance and SIM.combat then
      SIM.log("blocked", "ADDON_ACTION_FORBIDDEN: C_Club.SendMessage() in combat in an instance")
      SIM.fire("ADDON_ACTION_FORBIDDEN", "Perpetua", "SendMessage()")
      return
    end
    local me = myFull()
    local m = club.add(s, me, CLASS_IDS[SIM.player.classFile], text)
    C_Timer.After(0.1, function()
      SIM.fire("CLUB_MESSAGE_ADDED", club.id, s, m.messageId)
      SIM.chatEvent(s == "s-off" and "CHAT_MSG_OFFICER" or "CHAT_MSG_GUILD", text, me, "Common", "", "", "", 0, 0, "", 0, 0, SIM.player.guid)
    end)
  end,
  GetClubInfo = function() return { name = SIM.guildName, clubType = 2 } end,
}

-- A guildmate says something (from the page's controls).
function SIM.guildmateSays(name, text, officer)
  local m = findMember(name) or { name = name, classFile = "WARRIOR" }
  local stream = officer and "s-off" or "s-guild"
  local msg = club.add(stream, m.name, CLASS_IDS[m.classFile] or 1, text)
  SIM.fire("CLUB_MESSAGE_ADDED", club.id, stream, msg.messageId)
  SIM.chatEvent(officer and "CHAT_MSG_OFFICER" or "CHAT_MSG_GUILD", text, m.name, "Common", "", "", "", 0, 0, "", 0, 0, m.guid or "Player-1-X")
end

-- ---------- the game calendar ----------

local gameCal = { events = {}, viewMonth = nil, viewYear = nil, pending = nil, selected = nil }
SIM.gameCal = gameCal
local function realmNow()
  -- US realms run on Eastern time.
  local t = GetServerTime() - 4 * 3600
  return os.date("!*t", t)
end
local function monthOffset(offset)
  local base = gameCal.viewMonth and { month = gameCal.viewMonth, year = gameCal.viewYear } or realmNow()
  local m = base.month + (offset or 0)
  local y = base.year
  while m > 12 do m = m - 12; y = y + 1 end
  while m < 1 do m = m + 12; y = y - 1 end
  return m, y
end
local function daysIn(m, y) return os.date("!*t", os.time({ year = m == 12 and y + 1 or y, month = m == 12 and 1 or m + 1, day = 1, hour = 12 }) - 86400).day end
local function dayEvents(offset, day)
  local m, y = monthOffset(offset)
  local out = {}
  for _, e in ipairs(gameCal.events) do
    if e.startTime.year == y and e.startTime.month == m and e.startTime.monthDay == day then out[#out + 1] = e end
  end
  table.sort(out, function(a, b) return a.startTime.hour * 60 + a.startTime.minute < b.startTime.hour * 60 + b.startTime.minute end)
  return out
end
C_Calendar = {
  OpenCalendar = function() C_Timer.After(0.5, function() SIM.fire("CALENDAR_UPDATE_EVENT_LIST") end) end,
  SetAbsMonth = function(month, year)
    gameCal.viewMonth, gameCal.viewYear = month, year
    SIM.fire("CALENDAR_UPDATE_EVENT_LIST") -- the real client fires this synchronously
  end,
  SetMonth = function(offset) local m, y = monthOffset(offset); C_Calendar.SetAbsMonth(m, y) end,
  GetMonthInfo = function(offset)
    local m, y = monthOffset(offset)
    local first = os.date("!*t", os.time({ year = y, month = m, day = 1, hour = 12 })).wday
    return { month = m, year = y, numDays = daysIn(m, y), firstWeekday = first }
  end,
  GetNumDayEvents = function(offset, day) return #dayEvents(offset, day) end,
  GetDayEvent = function(offset, day, i) return dayEvents(offset, day)[i] end,
  GetMaxCreateDate = function() local t = os.date("!*t", GetServerTime() + 365 * 86400) return { year = t.year, month = t.month, monthDay = t.day } end,
  GetMinDate = function() return { year = 2026, month = 1, monthDay = 1 } end,
  IsActionPending = function() return false end,
  CloseEvent = function() gameCal.pending = nil end,
  CreateGuildSignUpEvent = function() gameCal.pending = { calendarType = "GUILD_EVENT", sequenceType = "", eventType = Enum.CalendarEventType.Other } end,
  CreateGuildAnnouncementEvent = function() gameCal.pending = { calendarType = "GUILD_ANNOUNCEMENT", sequenceType = "", eventType = Enum.CalendarEventType.Other } end,
  EventSetTitle = function(t) if gameCal.pending then gameCal.pending.title = t end end,
  EventSetDescription = function(t) if gameCal.pending then gameCal.pending.description = t end end,
  EventSetType = function(t) if gameCal.pending then gameCal.pending.eventType = t end end,
  EventSetTextureID = function(i) if gameCal.pending then gameCal.pending.textureIndex = i end end,
  EventGetTextures = function(kind)
    if kind == Enum.CalendarEventType.Raid then
      local out = {}
      for i, r in ipairs({ "Barrow Deeps", "Hyjal Summit", "Onyxia's Lair", "Molten Core", "Blackwing Lair", "Zul'Gurub" }) do
        out[i] = { title = r, iconTexture = 0, expansionLevel = 0, difficultyId = 0, mapId = i, isLfr = false }
      end
      return out
    end
    return {}
  end,
  EventSetDate = function(m, d, y) if gameCal.pending then gameCal.pending.date = { m, d, y } end end,
  EventSetTime = function(h, mi) if gameCal.pending then gameCal.pending.time = { h, mi } end end,
  AddEvent = function()
    local p = gameCal.pending
    if not (p and p.title and p.date and p.time) then SIM.log("game", "C_Calendar.AddEvent(): missing title, date or time") return end
    p.startTime = { year = p.date[3], month = p.date[1], monthDay = p.date[2], hour = p.time[1], minute = p.time[2] }
    p.invitedBy = SIM.player.first
    table.insert(gameCal.events, p)
    gameCal.pending = nil
    SIM.log("game", string.format("Game calendar: added \"%s\" on %d/%d/%d at %02d:%02d realm time", p.title, p.date[1], p.date[2], p.date[3], p.time[1], p.time[2]))
    C_Timer.After(0.4, function() SIM.fire("CALENDAR_NEW_EVENT", false); SIM.fire("CALENDAR_UPDATE_EVENT_LIST") end)
  end,
  ContextMenuSelectEvent = function(offset, day, i) gameCal.selected = dayEvents(offset, day)[i] end,
  ContextMenuEventCanRemove = function() return gameCal.selected ~= nil end,
  ContextMenuEventRemove = function()
    for i, e in ipairs(gameCal.events) do
      if e == gameCal.selected then
        table.remove(gameCal.events, i)
        SIM.log("game", "Game calendar: removed \"" .. tostring(e.title) .. "\"")
        break
      end
    end
    gameCal.selected = nil
    C_Timer.After(0.4, function() SIM.fire("CALENDAR_UPDATE_EVENT_LIST") end)
  end,
  CanAddEvent = function() return true end,
}
C_DateAndTime = {
  GetCurrentCalendarTime = function()
    local t = realmNow()
    return { year = t.year, month = t.month, monthDay = t.day, hour = t.hour, minute = t.min, weekday = t.wday }
  end,
  GetServerTimeLocal = function() return GetServerTime() end,
}

-- ---------- who ----------

SIM.whoResults = {}
C_FriendList = {
  SendWho = function(filter)
    SIM.log("game", "/who " .. tostring(filter))
    C_Timer.After(0.6, function()
      SIM.whoResults = SIM.whoFor and SIM.whoFor(filter) or {}
      SIM.fire("WHO_LIST_UPDATE")
    end)
  end,
  GetNumWhoResults = function() return #SIM.whoResults, #SIM.whoResults end,
  GetWhoInfo = function(i) return SIM.whoResults[i] end,
  IsFriend = function() return false end,
  SetWhoToUi = noop,
}
SendWho = C_FriendList.SendWho
function GetNumWhoResults() return #SIM.whoResults, #SIM.whoResults end

-- ---------- reload ----------

function SIM.requestReload() SIM.reloadRequested = true; SIM.changed(); SIM.log("game", "/reload: saving and reloading the UI…") end

-- ---------- state for the page ----------

function SIM.stateJSON()
  local s = SIM.jsonStr
  local settings = {}
  for i, x in ipairs(SIM.settings) do
    local ok, v = pcall(x.get)
    local label = ""
    if x.options and x.options.fmt then local ok2, l = pcall(x.options.fmt, v) label = ok2 and tostring(l) or "" end
    settings[i] = '{"i":' .. i .. ',"name":' .. s(x.name or x.var) .. ',"kind":' .. s(x.kind or x.varType or "") .. ',"v":' .. (type(v) == "number" and tostring(v) or (v and "true" or "false"))
      .. (x.options and (',"lo":' .. x.options.lo .. ',"hi":' .. x.options.hi .. ',"step":' .. (x.options.step or 0.05)) or "") .. ',"label":' .. s(label) .. ',"tip":' .. s(x.tip or "") .. "}"
  end
  local names = {}
  for i, m in ipairs(SIM.roster) do names[i] = s((m.name:gsub("%-", " "))) end
  local missingCount = 0
  for _ in pairs(SIM.missing) do missingCount = missingCount + 1 end
  return '{"role":' .. s(SIM.role) .. ',"combat":' .. (SIM.combat and "true" or "false") .. ',"instance":' .. s(SIM.instance or "")
    .. ',"clock":' .. string.format("%.1f", SIM.clock) .. ',"server":' .. GetServerTime() .. ',"reload":' .. (SIM.reloadRequested and "true" or "false")
    .. ',"settings":[' .. table.concat(settings, ",") .. '],"roster":[' .. table.concat(names, ",") .. '],"missing":' .. missingCount
    .. ',"version":' .. s(SIM.toc.Version or "") .. ',"player":' .. s(SIM.player.first .. " " .. (SIM.player.surname or "")) .. "}"
end

-- The page's controls.
function SIM_control(cmd, a, b, c)
  if cmd == "role" then
    SIM.role = a
    SIM.fire("PLAYER_GUILD_UPDATE", "player")
    SIM.fire("GUILD_ROSTER_UPDATE", true)
    SIM.fire("GUILD_RANKS_UPDATE")
  elseif cmd == "combat" then
    SIM.combat = a == true or a == "true"
    SIM.fire(SIM.combat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
  elseif cmd == "instance" then
    SIM.instance = (a ~= "" and a) or nil
    SIM.fire("ZONE_CHANGED_NEW_AREA")
    SIM.fire("PLAYER_ENTERING_WORLD", false, false)
  elseif cmd == "slash" then
    SIM.slash(a)
  elseif cmd == "say" then
    SIM.guildmateSays(a, b, c == true or c == "true")
  elseif cmd == "event" then
    SIM.fire(a)
  elseif cmd == "setting" then
    local s = SIM.settings[tonumber(a)]
    if s then SIM.pcall(s.set, b) end
  elseif cmd == "advance" then
    SIM.advance(tonumber(a) or 10)
  elseif cmd == "lua" then
    local fn, err = load(a, "=console")
    if fn then SIM.pcall(fn) else SIM.log("chat", "|cffff6666" .. err .. "|r") end
  elseif cmd == "compartment" then
    if Perpetua_Toggle then SIM.pcall(Perpetua_Toggle) end
  elseif cmd == "scenario" and SIM.scenarios and SIM.scenarios[a] then
    SIM.pcall(SIM.scenarios[a], b)
  end
  SIM.changed()
  return SIM.frame()
end
