-- Everything Blizzard's guild window does, in the Perpetua window: the full roster (rank, zone, notes, last
-- online) with a member panel and a right-click menu (rank, notes, whisper, invite to group, remove, make leader),
-- inviting, and the Guild Info page (message of the day, guild information, the guild event log, leave and
-- disband). GuildTakeover.lua makes the guild key and button open it.
--
-- Every action uses the same permission checks as Blizzard's Communities guild UI (Blizzard_Communities/GuildRoster.lua,
-- GuildInfo.lua on the Forever client), with our own dialogs in place of StaticPopups, which addon code would taint.
--
-- What addons may call: the Forever client marks C_GuildInfo.SetGuildRankOrder, RemoveFromGuild, SetNote, SetMOTD
-- and SetInfoText "HasRestrictions" (Blizzard's UI only; Blizzard_APIDocumentationGenerated/GuildInfoDocumentation.lua).
-- So ranks change one step at a time with Promote/Demote, removing uses Uninvite (by name), and notes, the message of
-- the day and guild info are edited in Blizzard's guild window, which our buttons open through a secure click
-- (GuildTakeover.lua ns.opensBlizzardGuild). Guild Control (rank names, permissions, bank tabs) is Blizzard's window.
local _, ns = ...
local try, safe, T = ns.try, ns.safe, ns.T

local function color(hex, s) return "|cff" .. hex .. s .. "|r" end
local function say(msg) print("|cffd4af37Perpetua|r: " .. msg) end

-- Runs a guild action; some are refused in combat or instances on this client, so say so instead of erroring.
local function act(what, fn, ...)
  if type(fn) ~= "function" then say("can't " .. what .. " on this client.") return end
  local ok, err = pcall(fn, ...)
  if not ok then say("couldn't " .. what .. " (" .. tostring(err):gsub("^.-:%d+: ", "") .. ").") end
end

-- ---------- roster data ----------

local function myRankOrder()
  local _, _, rankIndex = try(GetGuildInfo, "player")
  return (ns.num(rankIndex) or 99) + 1
end

local function lastOnlineText(m)
  if m.online then return color(T.HEX.ok, "Online") end
  if m.mobile then return color(T.HEX.warm, "Mobile") end
  local y, mo, d, h = unpack(m.last)
  if not (y or mo or d or h) then return "" end
  local text = TimeUtil and TimeUtil.GetRecentTimeDate and try(TimeUtil.GetRecentTimeDate, y, mo, d, h)
  if text then return text end
  if (y or 0) > 0 then return y .. "y" elseif (mo or 0) > 0 then return mo .. "mo" elseif (d or 0) > 0 then return d .. "d" end
  return math.max(h or 0, 1) .. "h"
end

-- The Last on column, short so it lines up: "now" for online, else "5h", "3d", "2mo", "1y".
local function lastOnlineShort(m)
  if m.online then return color(T.HEX.ok, "now") end
  if m.mobile then return color(T.HEX.warm, "app") end
  local y, mo, d, h = unpack(m.last)
  if not (y or mo or d or h) then return "" end
  local text
  if (y or 0) > 0 then text = y .. "y" elseif (mo or 0) > 0 then text = mo .. "mo" elseif (d or 0) > 0 then text = d .. "d" else text = math.max(h or 0, 1) .. "h" end
  return color(T.HEX.muted, text)
end
ns.lastOnlineShort = lastOnlineShort

-- Every member, offline ones included: { full ("First-Surname", what the API wants), name ("First Surname"),
-- rank, rankOrder (1 = Guild Master), level, classFile, zone, note, officerNote, online, guid, ... }.
local function members()
  local list, me = {}, UnitGUID("player")
  for i = 1, (ns.num(try(GetNumGuildMembers)) or 0) do
    local full, rankName, rankIndex, level, className, zone, note, officerNote, online, _, classFile, _, _, isMobile,
      _, _, guid = try(GetGuildRosterInfo, i)
    full = ns.text(full)
    if full then
      local y, mo, d, h = try(GetGuildRosterLastOnline, i)
      local m = {
        index = i, full = full, name = ns.playerKey(full), rank = ns.text(rankName) or "?",
        rankOrder = (ns.num(rankIndex) or 0) + 1, level = ns.num(level), className = ns.text(className),
        classFile = ns.text(classFile), zone = ns.text(zone) or "", note = ns.text(note) or "",
        officerNote = ns.text(officerNote) or "", online = ns.readable(online) and true or false,
        mobile = ns.readable(isMobile) and true or false, guid = ns.text(guid),
        last = { ns.num(y), ns.num(mo), ns.num(d), ns.num(h) },
      }
      m.isSelf = m.guid ~= nil and m.guid == me
      m.away = m.online and 0 or ((m.last[1] or 0) * 8760 + (m.last[2] or 0) * 730 + (m.last[3] or 0) * 24 + (m.last[4] or 0) + (m.mobile and 0.5 or 1))
      list[#list + 1] = m
    end
  end
  return list
end
ns.guildMembers = members

-- What I may do to member m, by Blizzard's own rules (CommunitiesGuildMemberDetailMixin:DisplayMember).
local function rights(m)
  local mine, maxRank = myRankOrder(), ns.num(try(GuildControlGetNumRanks)) or 0
  local promote, demote = try(CanGuildPromote), try(CanGuildDemote)
  return {
    -- One rank up (never to your own rank or above) or one down.
    promote = not m.isSelf and promote and m.rankOrder > mine + 1,
    demote = not m.isSelf and demote and m.rankOrder < maxRank and m.rankOrder > mine,
    remove = not m.isSelf and try(CanGuildRemove) and m.rankOrder > mine,
    publicNote = m.isSelf or try(CanEditPublicNote),
    viewOfficer = try(C_GuildInfo.CanViewOfficerNote),
    officerNote = try(C_GuildInfo.CanEditOfficerNote),
    leader = not m.isSelf and try(IsGuildLeader),
    -- Any officer power at all: officers see every officer tool, greyed out with the reason when it doesn't apply
    -- to this member, so the panel and menu look the same for everyone. Members see none of them.
    officer = (promote or demote or try(CanGuildRemove) or try(IsGuildLeader)) and true or false,
  }
end

-- Why an officer tool is greyed out for member m (rights r).
local function whyNot(kind, m, r)
  local mine = myRankOrder()
  if kind == "remove" then
    if not try(CanGuildRemove) then return "Your rank can't remove members." end
    return "Can't remove " .. m.name .. ": their rank is yours or above."
  elseif kind == "leader" then
    return "Only the Guild Master can hand over the guild."
  elseif kind == "promote" then
    if not try(CanGuildPromote) then return "Your rank can't promote." end
    return "Can't promote " .. m.name .. " further: the next rank up is yours or above."
  elseif kind == "demote" then
    if not try(CanGuildDemote) then return "Your rank can't demote." end
    if m.rankOrder <= mine then return "Can't demote " .. m.name .. ": their rank is yours or above." end
    return m.name .. " is already at the lowest rank."
  end
end

-- ---------- actions ----------

local A = {}
function A.whisper(m)
  local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
  if tell then tell(m.full) end
end
function A.groupInvite(m) act("invite " .. m.name .. " to your group", C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit, m.full) end
local function rankName(order) return try(GuildControlGetRankName, order) or ("rank " .. order) end
-- Promote / demote / remove / make leader / leave / disband run Blizzard's secure slash commands from a real click
-- (GuildTakeover.lua ns.secureGuildCommand), since the game blocks addons calling them. The roster update redraws.
local function refreshSoon() C_Timer.After(0.6, function() try(C_GuildInfo.GuildRoster) end) end
-- The command for one step up (dir -1) or down (+1), or nil if not allowed.
function A.stepCommand(m, dir)
  local r = m and rights(m)
  if not r or not (dir < 0 and r.promote or dir > 0 and r.demote) then return nil end
  if dir < 0 and m.guid and try(C_GuildInfo.IsGuildRankAssignmentAllowed, m.guid, m.rankOrder - 1) == false then return nil end
  return ns.guildSlash(dir < 0 and "promote" or "demote", m.full)
end
function A.remove(m)
  T.dialog({
    title = "Remove from guild", accept = "Remove",
    text = "Remove " .. m.name .. " from the guild?",
    command = function() return ns.guildSlash("remove", m.full) end,
  })
end
-- Blizzard's Guild Control: rank names and permissions, adding and removing ranks, guild bank tabs.
function A.guildControl()
  if GuildControlUI_Show then GuildControlUI_Show() return end
  if UIParentLoadAddOn then try(UIParentLoadAddOn, "Blizzard_GuildControlUI") end
  if GuildControlUI then ShowUIPanel(GuildControlUI) else say("Guild Control isn't available on this client.") end
end
function A.canGuildControl() return (try(IsGuildLeader) or try(CanGuildPromote)) and true or false end
function A.leader(m)
  T.dialog({
    title = "Make guild leader", accept = "Make leader",
    text = "Make " .. m.name .. " the Guild Master? You'll step down to the rank below.",
    command = function() return ns.guildSlash("leader", m.full) end,
  })
end
function A.invite()
  T.dialog({
    title = "Invite to guild", text = "Their character name (First-Surname works too).", accept = "Invite",
    input = { maxLetters = 48 },
    onAccept = function(name)
      name = (name or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", "-")
      if name ~= "" then act("invite " .. name, C_GuildInfo.Invite, name) end
    end,
  })
end
function A.leave()
  local leader = try(IsGuildLeader)
  T.dialog({
    title = "Leave guild", accept = "Leave",
    text = leader and "You're the Guild Master: make someone else leader first, or disband the guild."
      or ("Leave <" .. safe(ns.guildName() or "") .. ">?"),
    command = not leader and function() return ns.guildSlash("leave") end or nil,
  })
end
function A.disband()
  T.dialog({
    title = "Disband guild", accept = "Disband",
    text = "Disband <" .. safe(ns.guildName() or "") .. ">? Everyone is removed and the guild is gone for good.\n\nType DISBAND to confirm.",
    input = { maxLetters = 7 },
    command = function(text) return (text or ""):upper() == "DISBAND" and ns.guildSlash("disband") or nil end,
    okUsable = function(text) return text:upper() == "DISBAND" end, okWhy = "Type DISBAND first.",
  })
end
ns.guildActions = A

-- Always sorted by level, highest first, then who's online, then name. The headers don't sort (the owner's call:
-- one order everyone knows, no arrow to explain).
local R = { showOffline = false, alts = false, filter = "", selected = nil }

-- ---------- right-click menu ----------

local function memberMenu(owner, m)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
  local r = rights(m)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(m.name)
    if not m.isSelf then
      root:CreateButton("Whisper", function() A.whisper(m) end)
      local inv = root:CreateButton("Invite to group", function() A.groupInvite(m) end)
      if not m.online then inv:SetEnabled(false) end
    end
    if ns.players()[m.name] then
      root:CreateButton("View profile", function() ns.selected = m.name; ns.showTab("Character") end)
    end
    -- Officer tools: greyed out (with the reason) when they don't apply to this member.
    local function officerItem(text, allowed, why, fn)
      local b = root:CreateButton(text, fn)
      if not allowed then
        b:SetEnabled(false)
        if b.SetTooltip then b:SetTooltip(function(tooltip) tooltip:AddLine(why, 1, 1, 1, true) end) end
      end
    end
    if r.officer and not m.isSelf then
      -- Rank changes need a real click on a button (the game's rule), so the menu opens the member panel for them.
      officerItem("Change rank…", r.promote or r.demote, whyNot(r.promote and "demote" or "promote", m, r),
        function() R.selected = m.guid; ns.refreshUI(true) end)
      officerItem("Make guild leader", r.leader, whyNot("leader", m, r), function() A.leader(m) end)
      officerItem(r.remove and color(T.HEX.danger, "Remove from guild") or "Remove from guild", r.remove, whyNot("remove", m, r),
        function() A.remove(m) end)
    end
    if m.isSelf then root:CreateButton(color(T.HEX.danger, "Leave guild"), function() A.leave() end) end
  end)
end

-- The right-click menu for a member by name (the Guild Chat page's names). Returns false if they aren't on the roster.
function ns.guildMemberMenu(owner, name)
  for _, m in ipairs(members()) do
    if m.name == name then memberMenu(owner, m) return true end
  end
  return false
end

-- ---------- member panel ----------


local function noteBox(parent, label)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(46)
  b.label = T.text(b, "label"); b.label:SetPoint("TOPLEFT"); b.label:SetText(label:upper())
  local bg = T.fill(b, "BACKGROUND", T.C.ink, 0.55)
  bg:SetPoint("TOPLEFT", 0, -14); bg:SetPoint("BOTTOMRIGHT")
  local edge = CreateFrame("Frame", nil, b); edge:SetPoint("TOPLEFT", 0, -14); edge:SetPoint("BOTTOMRIGHT")
  b.edge = T.outline(edge, 0, T.C.gold, 0.22)
  b.text = T.text(b, "small")
  b.text:SetPoint("TOPLEFT", 9, -21); b.text:SetPoint("RIGHT", -9, 0)
  local hl = T.fill(b, "HIGHLIGHT", T.C.gold, 0.08)
  hl:SetPoint("TOPLEFT", 0, -14); hl:SetPoint("BOTTOMRIGHT")
  return b
end

-- The member panel: the site's character header in miniature (name, surname, badges), their notes and alts, and
-- what you can do, two buttons to a row along the bottom.
local function buildPanel(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetWidth(256)
  p:SetPoint("TOPRIGHT"); p:SetPoint("BOTTOMRIGHT")
  local bg = T.gradient(p, "BACKGROUND", "VERTICAL", T.C.midnight, 1, T.C.royal, 1); bg:SetAllPoints()
  T.outline(p, 0, T.C.gold, 0.45)
  p:SetClipsChildren(true)
  local mark = p:CreateTexture(nil, "BORDER")
  mark:SetTexture(T.CREST); mark:SetSize(150, 150); mark:SetPoint("TOPRIGHT", 36, 32); mark:SetAlpha(0.07)
  p.bar = T.fill(p, "ARTWORK", { 1, 1, 1 }, 1); p.bar:SetPoint("TOPLEFT", 1, -1); p.bar:SetPoint("BOTTOMLEFT", 1, 1); p.bar:SetWidth(3)
  p:Hide()
  local close = T.closeButton(p, function() R.selected = nil; ns.refreshUI(true) end)
  close:SetPoint("TOPRIGHT", -4, -4)
  p.name = T.text(p, "name"); p.name:SetPoint("TOPLEFT", 16, -16); p.name:SetPoint("RIGHT", -34, 0)
  p.surname = T.text(p, "surname"); p.surname:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -2)
  p.badges = {}
  for i = 1, 3 do p.badges[i] = T.badge(p) end
  p.badges[1]:SetPoint("TOPLEFT", p.surname, "BOTTOMLEFT", 0, -9)
  p.badges[2]:SetPoint("LEFT", p.badges[1], "RIGHT", 5, 0)
  p.badges[3]:SetPoint("LEFT", p.badges[2], "RIGHT", 5, 0)
  p.line1 = T.text(p, "small"); p.line1:SetPoint("TOPLEFT", p.badges[1], "BOTTOMLEFT", 0, -9); p.line1:SetPoint("RIGHT", -14, 0)
  p.line2 = T.text(p, "muted"); p.line2:SetPoint("TOPLEFT", p.line1, "BOTTOMLEFT", 0, -3); p.line2:SetPoint("RIGHT", -14, 0)
  p.note = noteBox(p, "Public note")
  p.note:SetPoint("TOPLEFT", p.line2, "BOTTOMLEFT", 0, -11); p.note:SetPoint("RIGHT", -16, 0)
  ns.opensBlizzardGuild(p.note, "Edit notes", "The game only lets Blizzard's guild window change notes. This opens it: click the member there, then their note.")
  p.officer = noteBox(p, "Officer note")
  p.officer:SetPoint("TOPLEFT", p.note, "BOTTOMLEFT", 0, -8); p.officer:SetPoint("RIGHT", -16, 0)
  ns.opensBlizzardGuild(p.officer, "Edit notes", "The game only lets Blizzard's guild window change notes. This opens it: click the member there, then their note.")
  p.altsLabel = T.text(p, "label"); p.altsLabel:SetText("ALSO PLAYS")
  p.alts = {}
  -- Buttons, two to a row from the bottom up, laid out by render.
  p.buttons = {
    whisper = T.button(p, "Whisper", 108, function() A.whisper(R.member) end),
    group = T.button(p, "Invite", 108, function() A.groupInvite(R.member) end, "tab"),
    promote = T.button(p, "Promote", 108, function() end, "tab"),
    demote = T.button(p, "Demote", 108, function() end, "tab"),
    profile = T.button(p, "Profile", 108, function() ns.selected = R.member.name; ns.showTab("Character") end, "tab"),
    leader = T.button(p, "Make leader", 108, function() A.leader(R.member) end, "tab"),
    remove = T.button(p, "Remove", 108, function() A.remove(R.member) end, "danger"),
    leave = T.button(p, "Leave guild", 108, function() A.leave() end, "danger"),
  }
  ns.secureGuildCommand(p.buttons.promote, function() return A.stepCommand(R.member, -1) end, "Promote", nil, refreshSoon)
  ns.secureGuildCommand(p.buttons.demote, function() return A.stepCommand(R.member, 1) end, "Demote", nil, refreshSoon)
  -- A long rank name ends in "…" inside the button; the tooltip has it in full.
  for _, k in ipairs({ "promote", "demote" }) do p.buttons[k].label:SetWidth(96); p.buttons[k].label:SetWordWrap(false) end
  return p
end

local function renderPanel(p, m, others, info)
  R.member = m
  local r = rights(m)
  local first, surname = m.name:match("^(%S+)%s+(.+)$")
  p.name:SetText(color(ns.classColor(m.classFile), safe(first or m.name)))
  p.surname:SetText(surname and safe(surname) or "")
  local rgb = ns.classRGB(m.classFile)
  p.bar:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
  p.badges[1]:Set("Level", m.level or "?", true)
  p.badges[2]:Set(nil, safe(m.rank), m.rankOrder <= 2)
  p.badges[3]:SetShown(info and info.ilvl ~= nil)
  if info and info.ilvl then p.badges[3]:Set("iLvl", info.ilvl) end
  -- A long rank name leaves no room for the third badge on the panel (it would run off the edge): it's in the list.
  if p.badges[1]:GetWidth() + p.badges[2]:GetWidth() + p.badges[3]:GetWidth() + 10 > 224 then p.badges[3]:Hide() end
  local spec = info and info.spec ~= "" and (info.spec .. " ") or ""
  p.line1:SetText(spec .. safe(m.className or ""))
  p.line2:SetText((m.zone ~= "" and (safe(m.zone) .. "  ·  ") or "") .. lastOnlineText(m))
  p.note.text:SetText(m.note ~= "" and safe(m.note) or (r.publicNote and color(T.HEX.dim, "Add one in Blizzard's guild window") or color(T.HEX.dim, "—")))
  p.note:EnableMouse(r.publicNote and true or false)
  p.officer:SetShown(r.viewOfficer and true or false)
  p.officer.text:SetText(m.officerNote ~= "" and safe(m.officerNote) or (r.officerNote and color(T.HEX.dim, "Add one in Blizzard's guild window") or color(T.HEX.dim, "—")))
  p.officer:EnableMouse(r.officerNote and true or false)
  -- Also plays
  local anchor = r.viewOfficer and p.officer or p.note
  for _, fs in ipairs(p.alts) do fs:Hide() end
  p.altsLabel:SetShown(#others > 0)
  if #others > 0 then
    p.altsLabel:ClearAllPoints(); p.altsLabel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -11)
    local prev = p.altsLabel
    for i, o in ipairs(others) do
      if i > 4 then break end
      local fs = p.alts[i]
      if not fs then fs = T.text(p, "small"); p.alts[i] = fs end
      fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, i == 1 and -5 or -2); fs:SetPoint("RIGHT", -16, 0)
      fs:SetText(color(ns.classColor(o.classFile), safe(o.name)) .. color(T.HEX.muted, "   Level " .. (o.level or "?")) .. (o.online and color(T.HEX.ok, "  online") or ""))
      fs:Show()
      prev = fs
    end
  end
  local officer = r.officer and not m.isSelf
  local show = {
    -- Officer tools stay put for officers (greyed out when they don't apply) so the panel doesn't shift.
    whisper = not m.isSelf, group = not m.isSelf, promote = officer, demote = officer,
    profile = true, leader = officer, remove = officer, leave = m.isSelf,
  }
  -- Fixed pairs, one pair per row, so related buttons stay side by side whatever else is shown.
  local PAIRS = { { "whisper", "group" }, { "promote", "demote" }, { "profile", "leader" }, { "remove", "leave" } }
  local rowsShown = {}
  for _, pair in ipairs(PAIRS) do
    local row = {}
    for _, key in ipairs(pair) do
      if show[key] then row[#row + 1] = key else p.buttons[key]:Hide() end
    end
    if #row > 0 then rowsShown[#rowsShown + 1] = row end
  end
  -- Our own arrows (Media/arrow-*.tga, tinted gold): the button font has no arrow characters.
  local function arrow(dir) return "|TInterface\\AddOns\\Perpetua\\Media\\arrow-" .. dir .. ":9:9:0:0:32:32:0:32:0:32:212:175:55|t " end
  p.buttons.promote:SetLabel(r.promote and (arrow("up") .. rankName(m.rankOrder - 1)) or "Promote")
  p.buttons.demote:SetLabel(r.demote and (arrow("down") .. rankName(m.rankOrder + 1)) or "Demote")
  p.buttons.promote.secureTip = r.promote and ("To " .. rankName(m.rankOrder - 1) .. ".") or nil
  p.buttons.demote.secureTip = r.demote and ("To " .. rankName(m.rankOrder + 1) .. ".") or nil
  -- Profile is always there, greyed out for members without the addon (nothing to show yet).
  local rec = ns.players()[m.name]
  p.buttons.profile:SetUsable(type(rec) == "table" and rec.profile ~= nil,
    m.name .. " doesn't have the Perpetua addon yet (or hasn't been online with it), so there's no profile to show.")
  p.buttons.promote:SetUsable(r.promote, whyNot("promote", m, r))
  p.buttons.demote:SetUsable(r.demote, whyNot("demote", m, r))
  p.buttons.remove:SetUsable(r.remove, whyNot("remove", m, r))
  p.buttons.leader:SetUsable(r.leader, whyNot("leader", m, r))
  p.buttons.group:SetUsable(m.online, m.name .. " is offline.")
  local rows = #rowsShown
  for row, keys in ipairs(rowsShown) do
    for col, key in ipairs(keys) do
      local b = p.buttons[key]
      b:ClearAllPoints()
      b:SetPoint("BOTTOMLEFT", 16 + (col - 1) * 116, 14 + (rows - row) * 32)
      b:Show()
    end
  end
  p:Show()
end

-- ---------- the Guild list ----------
-- One list: everyone on the guild roster (rank, note, last online, the officer tools) with what guild sync knows
-- about them (spec, item level, professions, raid attunements, alts).

-- Builds the Guild page: controls along the top, the list, and the member panel.
-- ---------- Class mix (the site's /roster class bar) ----------
-- A bar of every class in the guild, wide by head count, and a legend under it that filters the list to one class.
-- Counts people (one per account, the character the list shows for them), or every character with "Alts
-- separately"; the online and search filters don't change them.
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function className(cf)
  local n = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cf]
  return n or (cf:sub(1, 1) .. cf:sub(2):lower())
end

local function buildMix(page)
  local mix = CreateFrame("Frame", nil, page)
  mix:SetHeight(32)
  local stack = CreateFrame("Frame", nil, mix)
  stack:SetPoint("TOPLEFT", 2, 0); stack:SetPoint("TOPRIGHT", -2, 0); stack:SetHeight(8)
  mix.stack, mix.segs, mix.keys = stack, {}, {}
  for i, cf in ipairs(CLASSES) do
    local seg = stack:CreateTexture(nil, "ARTWORK")
    seg:SetTexture("Interface\\Buttons\\WHITE8X8")
    mix.segs[i] = seg
    local key = CreateFrame("Button", nil, mix)
    key:SetHeight(20)
    key.dot = key:CreateTexture(nil, "ARTWORK")
    key.dot:SetTexture("Interface\\Buttons\\WHITE8X8"); key.dot:SetSize(7, 7); key.dot:SetPoint("LEFT", 0, 0)
    key.name = T.text(key, "small"); key.name:SetPoint("LEFT", key.dot, "RIGHT", 5, 0)
    key.count = T.text(key, "badgeValue"); key.count:SetPoint("LEFT", key.name, "RIGHT", 5, 0)
    key.line = T.fill(key, "ARTWORK", T.C.pale, 0.9); key.line:SetHeight(1)
    key.line:SetPoint("BOTTOMLEFT", key.name, "BOTTOMLEFT", 0, -2); key.line:SetPoint("BOTTOMRIGHT", key.count, "BOTTOMRIGHT", 0, -2)
    key:SetScript("OnClick", function(self)
      R.cls = (R.cls ~= self.cf) and self.cf or nil
      ns.refreshUI(true)
    end)
    key:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(T.classIcon(self.cf) .. color(ns.classColor(self.cf), className(self.cf)))
      GameTooltip:AddLine(self.n .. " in the guild, " .. self.on .. " online", 1, 1, 1)
      GameTooltip:AddLine(R.cls == self.cf and "Click to show every class." or "Click to show only " .. className(self.cf) .. "s.", 0.64, 0.67, 0.79)
      GameTooltip:Show()
    end)
    key:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mix.keys[i] = key
  end
  return mix
end

-- counts: { [classFile] = { n, online } } from what the list shows.
local function renderMix(mix, counts)
  local order, total = {}, 0
  for _, cf in ipairs(CLASSES) do
    local c = counts[cf] or { 0, 0 }
    order[#order + 1] = { cf = cf, n = c[1], on = c[2] }
    total = total + c[1]
  end
  table.sort(order, function(a, b) if a.n ~= b.n then return a.n > b.n end return className(a.cf) < className(b.cf) end)
  -- The bar: each class as wide as its share, 2px between them.
  local width = mix.stack:GetWidth()
  if not width or width < 10 then width = 770 end
  local used = 0
  for _, o in ipairs(order) do if o.n > 0 then used = used + 1 end end
  local room, x = width - 2 * math.max(used - 1, 0), 0
  for i, o in ipairs(order) do
    local seg = mix.segs[i]
    if o.n > 0 and total > 0 then
      local w = math.max(3, room * o.n / total)
      local rgb = ns.classRGB(o.cf)
      seg:SetVertexColor(rgb[1], rgb[2], rgb[3], (R.cls and R.cls ~= o.cf) and 0.35 or 1)
      seg:ClearAllPoints(); seg:SetPoint("TOPLEFT", x, 0); seg:SetSize(w, 8); seg:Show()
      x = x + w + 2
    else
      seg:Hide()
    end
  end
  -- The legend, in the same order, one row.
  local lx = 2
  for i, o in ipairs(order) do
    local key = mix.keys[i]
    key.cf, key.n, key.on = o.cf, o.n, o.on
    local rgb = ns.classRGB(o.cf)
    key.dot:SetVertexColor(rgb[1], rgb[2], rgb[3])
    key.name:SetText(color(ns.classColor(o.cf), className(o.cf)))
    key.count:SetText(o.n)
    key.line:SetShown(R.cls == o.cf)
    key:SetAlpha(o.n > 0 and 1 or 0.4)
    key:SetWidth(12 + key.name:GetStringWidth() + 5 + key.count:GetStringWidth())
    key:ClearAllPoints(); key:SetPoint("TOPLEFT", mix, "TOPLEFT", lx, -12)
    lx = lx + key:GetWidth() + 14
  end
  mix:SetShown(total > 0)
end
ns.renderMixForTest = renderMix

function ns.buildRoster(page)
  local bar = CreateFrame("Frame", nil, page)
  bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(28)
  -- The class bar is replaced by the "All classes" menu (less on screen); it's still built, hidden, because its
  -- counts drive that menu and the tests.
  local mixHolder = CreateFrame("Frame", nil, page); mixHolder:Hide()
  R.mix = buildMix(mixHolder)
  R.mix:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -36); R.mix:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -36)
  local area = CreateFrame("Frame", nil, page)
  area:SetPoint("TOPLEFT", 0, -32); area:SetPoint("BOTTOMRIGHT")
  R.area = area
  local holder = CreateFrame("Frame", nil, area)
  holder:SetPoint("TOPLEFT"); holder:SetPoint("BOTTOMRIGHT")
  R.holder = holder
  R.list = ns.List(holder, {
    -- Widths are a budget, not leftovers: professions are two icons with their skill (both always fit, names in
    -- the tooltip), the rank is plain text, and the note gets what that frees. Numbers are set in Cinzel ("num").
    -- Less is more: who's on, level, name, rank, spec. Last online, item level, professions and notes are gone
    -- (the Professions page has who makes what; notes are in the tooltip and the member's panel).
    { "", 12 }, { "Lvl", 28, "RIGHT", font = "num" }, { "Name", 240 }, { "Rank", 160 }, { "Spec", 200 },
  }) -- no sorting by header: always by level (see renderRoster)
  R.list.header:SetClipsChildren(true)
  -- With a member's panel open the list has about 680px: the same rows without the note (it's in the panel),
  -- rather than every column cut off at the panel's edge.
  local narrow = CreateFrame("Frame", nil, area)
  narrow:SetPoint("TOPLEFT"); narrow:SetPoint("BOTTOMRIGHT", -268, 0)
  narrow:Hide()
  R.narrowHolder = narrow
  R.narrow = ns.List(narrow, {
    { "", 12, from = 1 }, { "Lvl", 28, "RIGHT", font = "num", from = 2 }, { "Name", 200, from = 3 }, { "Rank", 150, from = 4 },
  })
  R.narrow.header:SetClipsChildren(true)
  R.panel = buildPanel(area)

  -- Chat and Roster, like Blizzard's Communities window: with "Use as the guild window" the page opens on the
  -- guild chat with who's on down the right; Roster is the full list. Without it there's no chat (the game's chat
  -- is enough) and the page is the list.
  R.view = "chat"
  R.viewTabs = {}
  for i, v in ipairs({ { "chat", "Chat" }, { "roster", "Roster" } }) do
    local b = T.subTab(bar, v[2], function() R.view = v[1]; ns.refreshUI(true) end)
    b:SetHeight(22)
    R.viewTabs[v[1]] = b
    if i == 1 then b:SetPoint("TOPLEFT", 2, 0) else b:SetPoint("LEFT", R.viewTabs.chat, "RIGHT", 2, 0) end
  end
  local chat = CreateFrame("Frame", nil, page)
  chat:SetPoint("TOPLEFT", 0, -32); chat:SetPoint("BOTTOMRIGHT", -258, 0)
  chat:Hide()
  R.chatArea = chat
  ns.buildGuildChat(chat) -- GuildChat.lua
  local side = CreateFrame("Frame", nil, page)
  side:SetPoint("TOPLEFT", chat, "TOPRIGHT", 12, -36); side:SetPoint("BOTTOMRIGHT", 0, 0)
  side:Hide()
  R.sideHolder = side
  R.side = ns.List(side, {
    { "", 12, from = 1 }, { "Lvl", 24, "RIGHT", font = "num", from = 2 }, { "Name", 140, from = 3 },
  }) -- no sorting by header: always by level (see renderRoster)
  R.side.header:SetClipsChildren(true)

  R.search = T.searchBox(bar, 180, "Search the guild…", function(t) R.filter = t:lower(); ns.refreshUI() end)
  R.search:SetPoint("TOPLEFT", 2, 0)
  local function toggle(label, key)
    local check = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetChecked(R[key])
    check:SetScript("OnClick", function(self)
      R[key] = self:GetChecked() and true or false
      try(C_GuildInfo.GuildRoster)
      ns.refreshUI(true)
    end)
    local text = T.text(bar, "label"); text:SetText(label)
    return check, text
  end
  local c1, t1 = toggle("Show offline", "showOffline")
  local c2, t2 = toggle("Alts separately", "alts")
  -- "All classes": a menu in place of the class bar.
  local drop = CreateFrame("Button", nil, bar)
  drop:SetSize(130, 22); drop:SetPoint("LEFT", R.search, "RIGHT", 10, 0)
  local dbg = T.gradient(drop, "BACKGROUND", "VERTICAL", { 0.09, 0.08, 0.06 }, 1, { 0.17, 0.16, 0.14 }, 1); dbg:SetAllPoints()
  T.outline(drop, 0, { 0.36, 0.33, 0.27 }, 1)
  drop.text = T.text(drop, "small"); drop.text:SetPoint("LEFT", 8, 0); drop.text:SetPoint("RIGHT", -18, 0)
  local arrow = T.text(drop, "label", "RIGHT"); arrow:SetPoint("RIGHT", -6, 0); arrow:SetText("v")
  local dhl = drop:CreateTexture(nil, "HIGHLIGHT"); dhl:SetAllPoints(); dhl:SetTexture("Interface\\Buttons\\WHITE8X8"); dhl:SetVertexColor(1, 1, 1, 0.08)
  drop:SetScript("OnClick", function(self)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(self, function(_, root)
      root:CreateRadio("All classes", function() return R.cls == nil end, function() R.cls = nil; ns.refreshUI(true) end)
      for _, cf in ipairs(CLASSES) do
        local c = R.counts and R.counts[cf]
        if c and c[1] > 0 then
          root:CreateRadio(color(ns.classColor(cf), className(cf)) .. color(T.HEX.muted, "  " .. c[1]),
            function() return R.cls == cf end, function() R.cls = cf; ns.refreshUI(true) end)
        end
      end
    end)
  end)
  R.classDrop = drop
  c1:SetPoint("LEFT", drop, "RIGHT", 12, 0); t1:SetPoint("LEFT", c1, "RIGHT", 2, 0)
  c2:SetPoint("LEFT", t1, "RIGHT", 12, 0); t2:SetPoint("LEFT", c2, "RIGHT", 2, 0)
  -- The officer buttons sit under the list (the Communities window keeps its Add Member there), only with
  -- "Use as the guild window".
  local foot = CreateFrame("Frame", nil, page)
  foot:SetPoint("BOTTOMLEFT"); foot:SetPoint("BOTTOMRIGHT"); foot:SetHeight(24)
  R.foot = foot
  R.invite = T.button(foot, "Invite", 100, function() A.invite() end)
  R.invite:SetPoint("BOTTOMRIGHT", 0, 0)
  R.control = T.button(foot, "Guild Control", 118, function() A.guildControl() end, "tab")
  R.blizzard = T.button(foot, "Blizzard UI", 100, function() end, "tab")
  ns.opensBlizzardGuild(R.blizzard, "Blizzard's guild window", "For what only Blizzard's window can do here: notes, the message of the day and guild info.")
  page:SetScript("OnShow", function() try(C_GuildInfo.GuildRoster) end)
end

-- Guild sync's knowledge of a player, for the list and the tooltip. Worked out once per profile: a new profile
-- is a new table (Comm.lua accept, refreshSelf), so the cache is checked by identity.
local infoCache = {}
local ONLINE_DOT = "|TInterface\\AddOns\\Perpetua\\Media\\online:10:10|t"
-- Left of the name, like TBC's guild list: a filled crown for the Guild Master, an outlined one for officers, and
-- the same space left empty for everyone else so the names line up.
local CROWN_GM = "|TInterface\\AddOns\\Perpetua\\Media\\crown:14:14:0:1|t "
local CROWN_OFFICER = "|TInterface\\AddOns\\Perpetua\\Media\\crown-outline:14:14:0:1|t "
local CROWN_NONE = "|TInterface\\AddOns\\Perpetua\\Media\\blank:14:14:0:1|t "
local function crownFor(m)
  -- rankOrder is the game's rank index + 1: 1 is the Guild Master, 2 the rank under it (officers, as in
  -- Calendar.lua ns.isOfficer), and any rank named "...officer..." too.
  if m.rankOrder == 1 then return CROWN_GM end
  if m.rankOrder == 2 or (m.rank or ""):lower():find("officer", 1, true) then return CROWN_OFFICER end
  return CROWN_NONE
end
ns.crownForTest = crownFor
local function syncInfo(name)
  local rec = ns.players()[name]
  rec = type(rec) == "table" and rec or nil
  local p = rec and rec.profile or nil
  local cached = infoCache[name]
  if cached and cached.rec == rec and cached.profile == p then return cached end
  local spec = p and p.spec and p.spec.n
  local cls = p and p.char and p.char.class
  if spec and cls and spec == cls then spec = nil end -- older addons sent Forever's class-named spec
  local info = {
    rec = rec, profile = p,
    spec = spec and safe(spec) or "", ilvl = p and ns.avgItemLevel(p),
    profs = ns.professionsText(p), profIcons = ns.professionsIcons(p), raids = ns.raidsText(p),
  }
  infoCache[name] = info
  return info
end

local function addonStatus(info)
  local rec = info.rec
  if not rec then return color(T.HEX.dim, "no addon") end
  if not info.profile and rec.addon and ns.newer(ns.VERSION, rec.addon) then return color(T.HEX.warm, "old addon " .. safe(rec.addon)) end
  local stamp = math.max(rec.pt or 0, rec.rt or 0)
  return color(T.HEX.muted, "profile from " .. ns.ago(stamp > 0 and stamp or rec.heard))
end

local function rowTooltip(row, d)
  local m, info = d.member, d.info
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(T.classIcon(m.classFile) .. " " .. color(ns.classColor(m.classFile), safe(m.name)))
  local where = (m.zone ~= "" and safe(m.zone) or "") .. (m.zone ~= "" and "  ·  " or "") .. lastOnlineText(m)
  if where ~= "" then GameTooltip:AddLine(where, 0.64, 0.67, 0.79) end
  local p = info.profile
  local who = (info.spec ~= "" and (info.spec .. " ") or "") .. (m.className or "")
  if who ~= "" or info.ilvl then
    GameTooltip:AddDoubleLine((m.level and ("Level " .. m.level .. " ") or "") .. who, info.ilvl and ("item level " .. info.ilvl) or "",
      1, 1, 1, T.C.pale[1], T.C.pale[2], T.C.pale[3])
  end
  local profs = ns.professionLines(p)
  if #profs > 0 then
    GameTooltip:AddLine(" ")
    for _, x in ipairs(profs) do
      GameTooltip:AddDoubleLine(x[1] .. x[2], x[3] and tostring(x[3]) or "", x[4] and 1 or 0.64, x[4] and 1 or 0.67, x[4] and 1 or 0.79,
        T.C.pale[1], T.C.pale[2], T.C.pale[3])
    end
  end
  if m.note ~= "" or (d.officer and m.officerNote ~= "") then GameTooltip:AddLine(" ") end
  if m.note ~= "" then GameTooltip:AddLine("Note: " .. safe(m.note), 1, 1, 1, true) end
  if d.officer and m.officerNote ~= "" then GameTooltip:AddLine("Officer note: " .. safe(m.officerNote), 1, 1, 1, true) end
  if info.raids:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") ~= "" then GameTooltip:AddLine("Attuned: " .. info.raids, 1, 1, 1) end
  GameTooltip:AddLine(addonStatus(info), 1, 1, 1)
  if #d.others > 0 then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Also plays", T.C.gold[1], T.C.gold[2], T.C.gold[3])
    for _, o in ipairs(d.others) do
      GameTooltip:AddDoubleLine(T.classIcon(o.classFile) .. color(ns.classColor(o.classFile), safe(o.name)),
        (o.level and ("Level " .. o.level) or "") .. (o.online and "  online" or ""), 1, 1, 1, 0.64, 0.67, 0.79)
    end
  end
  GameTooltip:Show()
end

-- Before the roster has loaded (just after login), what guild sync heard, so the page isn't empty.
local function fromSync()
  local list = {}
  for name, rec in pairs(ns.players()) do
    if type(rec) == "table" then
      list[#list + 1] = { name = name, full = name, rank = "", rankOrder = 99, level = ns.levelOf(name, rec.level),
        classFile = rec.class, zone = "", note = "", officerNote = "", online = false, mobile = false,
        last = {}, away = 1e9, noRoster = true }
    end
  end
  return list
end

-- The Guild page on its Chat view (old "Guild Chat" tab links, /ppta chat).
function ns.showGuildChat() R.view = "chat"; ns.showTab("Guild") end

function ns.renderRoster()
  local all = members()
  if #all == 0 then all = fromSync() end
  local byName, names = {}, {}
  for _, m in ipairs(all) do byName[m.name] = m; names[#names + 1] = m.name end
  local groups = ns.accountGroups(names)

  -- One row per person unless "Alts separately": the character they're on now, else the one seen last.
  local shown, online = {}, 0
  for _, m in ipairs(all) do
    if m.online then online = online + 1 end
    local group = groups[m.name] or { m.name }
    if R.alts or #group == 1 then
      shown[#shown + 1] = { m = m, others = {} }
    else
      local best = m
      for _, n in ipairs(group) do
        local o = byName[n]
        if o and (o.away < best.away or (o.away == best.away and n < best.name)) then best = o end
      end
      if best == m then
        local others = {}
        for _, n in ipairs(group) do if n ~= m.name and byName[n] then others[#others + 1] = byName[n] end end
        shown[#shown + 1] = { m = m, others = others }
      end
    end
  end

  local counts = {}
  for _, row in ipairs(shown) do
    local cf = row.m.classFile
    if cf then
      local c = counts[cf] or { 0, 0 }
      c[1] = c[1] + 1
      if row.m.online then c[2] = c[2] + 1 end
      counts[cf] = c
    end
  end
  R.counts = counts
  if R.cls and not counts[R.cls] then R.cls = nil end -- the last of that class left (or the list hasn't loaded)
  renderMix(R.mix, counts)

  local officer = try(C_GuildInfo.CanViewOfficerNote)
  local rows, selected = {}, nil
  for _, row in ipairs(shown) do
    local m, others = row.m, row.others
    local info = syncInfo(m.name)
    if R.selected and m.guid == R.selected then selected = { m = m, others = others, info = info } end
    local anyOnline = m.online or m.mobile
    for _, o in ipairs(others) do anyOnline = anyOnline or o.online end
    local text = (m.name .. " " .. m.rank .. " " .. m.zone .. " " .. m.note .. " " .. (m.className or "") .. " "
      .. info.spec .. " " .. info.profs) :lower()
    for _, o in ipairs(others) do text = text .. " " .. o.name:lower() end
    if (R.showOffline or anyOnline) and (R.filter == "" or text:find(R.filter, 1, true)) and (not R.cls or m.classFile == R.cls) then
      local dim = not m.online
      local extra = #others > 0 and color(T.HEX.muted, "  +" .. #others) or ""
      rows[#rows + 1] = {
        key = { anyOnline and 0 or 1, m.level or 0, m.name:lower(), m.rankOrder, info.spec:lower() },
        cells = {
          -- A green dot for who's on (mobile chat counts as away: no dot).
          (m.online or (#others > 0 and anyOnline and not m.mobile)) and ONLINE_DOT or "",
          m.level and color("ffffff", m.level) or "",
          crownFor(m) .. color(ns.classColor(m.classFile), safe(m.name)) .. extra,
          m.rank ~= "" and color(m.rankOrder <= 2 and "ffffff" or T.HEX.muted, safe(m.rank)) or "",
          color(T.HEX.muted, info.spec),
        },
        selected = ns.newGuildWindow() and R.selected ~= nil and m.guid == R.selected,
        member = m, info = info, others = others, officer = officer,
        onClick = function(d, button, r)
          -- Without the New guild window the list is just the list: a click opens their profile, as it always did.
          if d.member.noRoster or not ns.newGuildWindow() then
            if d.info.profile then ns.selected = d.member.name; ns.showTab("Character") end
            return
          end
          if button == "RightButton" then memberMenu(r, d.member) return end
          R.selected = (R.selected ~= d.member.guid) and d.member.guid or nil
          ns.refreshUI(true)
        end,
        onEnter = rowTooltip,
      }
    end
  end
  table.sort(rows, function(a, b)
    local ka, kb = a.key, b.key
    if ka[2] ~= kb[2] then return ka[2] > kb[2] end -- level, highest first
    if ka[1] ~= kb[1] then return ka[1] < kb[1] end -- online first
    return ka[3] < kb[3] -- name
  end)
  local withAddon = 0
  for _, rec in pairs(ns.players()) do if type(rec) == "table" and rec.profile then withAddon = withAddon + 1 end end
  ns.setStats({ { online, "online", "ok" }, { #all, "members" } })
  -- Right end of the top bar, right to left: + Invite, Guild Control, Blizzard UI, with the New guild window. A
  -- rank that can't invite or open Guild Control sees them greyed out, with the reason.
  local on = ns.newGuildWindow()
  R.invite:SetUsable(try(CanGuildInvite), "Your rank can't invite to the guild.")
  R.control:SetUsable(A.canGuildControl(), "Guild Control (rank names and permissions) is for the Guild Master and ranks that can promote.")
  local x = 0
  for _, b in ipairs({ R.invite, R.control, R.blizzard }) do
    b:SetShown(on)
    if on then b:ClearAllPoints(); b:SetPoint("BOTTOMRIGHT", x, 0); x = x - b:GetWidth() - 6 end
  end
  R.area:SetPoint("BOTTOMRIGHT", 0, on and 30 or 0)
  -- Chat or Roster (chat only with the guild window). In Chat the bar keeps the search and filters for the list
  -- at the right; the roster's own list and member panel step aside.
  local chatView = on and R.view == "chat"
  for v, b in pairs(R.viewTabs) do b:SetShown(on); b:SetSelected(v == (chatView and "chat" or "roster")) end
  R.search:ClearAllPoints()
  if on then R.search:SetPoint("LEFT", R.viewTabs.roster, "RIGHT", 12, 0) else R.search:SetPoint("TOPLEFT", 2, 0) end
  R.search:SetWidth(on and 150 or 180)
  R.area:SetShown(not chatView)
  R.chatArea:SetShown(chatView); R.sideHolder:SetShown(chatView)
  R.chatArea:SetPoint("BOTTOMRIGHT", -258, on and 30 or 0)
  R.sideHolder:SetPoint("BOTTOMRIGHT", 0, on and 30 or 0)
  R.classDrop.text:SetText(R.cls and color(ns.classColor(R.cls), className(R.cls)) or "All classes")
  if not ns.newGuildWindow() then selected = nil end
  R.holder:SetShown(not selected); R.narrowHolder:SetShown(selected ~= nil)
  local list = selected and R.narrow or R.list
  list:SetEmpty(R.filter ~= "" and ("No one in the guild matches \"" .. safe(R.filter) .. "\".")
    or (not R.showOffline and "No one is online right now. Tick Show offline for everyone.") or "The guild list is loading.")
  list:SetRows(rows)
  if chatView then
    -- Who's on, down the side of the chat. A click opens their panel in Roster; right-click is the member menu.
    local side = {}
    for i, r in ipairs(rows) do
      local d = setmetatable({ selected = false }, { __index = r })
      d.onClick = function(_, button, frame)
        if r.member.noRoster then return r.onClick(r, button, frame) end
        if button == "RightButton" then memberMenu(frame, r.member) return end
        R.view, R.selected = "roster", r.member.guid
        ns.refreshUI(true)
      end
      side[i] = d
    end
    R.side:SetEmpty(list.emptyText)
    R.side:SetRows(side)
    ns.renderGuildChat()
  end
  if selected and not chatView then renderPanel(R.panel, selected.m, selected.others, selected.info) else R.panel:Hide(); R.selected = nil; R.member = nil end
  ns.lastRosterRows = rows -- for the test harness
end

-- ---------- Guild Info page ----------

local G = {}
ns.guildUIForTest = { R = R, G = G } -- for the test harness

local function scrollText(parent, fontKey)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(1, 1)
  scroll:SetScrollChild(child)
  local fs = T.text(child, fontKey or "body")
  fs:SetPoint("TOPLEFT"); fs:SetWordWrap(true); fs:SetJustifyV("TOP"); fs:SetNonSpaceWrap(true)
  scroll:SetScript("OnSizeChanged", function(_, w) child:SetWidth(w); fs:SetWidth(w) end)
  function scroll:SetText(text)
    fs:SetText(text)
    child:SetHeight(math.max(1, fs:GetStringHeight() + 4))
  end
  return scroll
end

-- A heading, with an Edit button that opens Blizzard's guild window (the only place the game allows the edit).
local function section(parent, title, editable)
  local h = T.text(parent, "heading"); h:SetText(title:upper())
  local edit = editable and T.button(parent, "Edit", 64, function() end, "tab") or nil
  if edit then
    edit:SetHeight(20); edit:SetPoint("LEFT", h, "RIGHT", 10, 0)
    ns.opensBlizzardGuild(edit, "Edit " .. title:lower(), "The game only lets Blizzard's guild window change this. This opens it: the Guild Info tab.")
  end
  return h, edit
end

function ns.buildGuildInfo(page)
  local left = CreateFrame("Frame", nil, page)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT", 0, 46); left:SetWidth(360)
  local right = CreateFrame("Frame", nil, page)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 24, 0); right:SetPoint("BOTTOMRIGHT", 0, 46)

  local h1, e1 = section(left, "Message of the day", true)
  h1:SetPoint("TOPLEFT", 2, 0)
  G.motdEdit = e1
  local motdBox = CreateFrame("Frame", nil, left); T.panel(motdBox)
  motdBox:SetPoint("TOPLEFT", 0, -22); motdBox:SetPoint("RIGHT"); motdBox:SetHeight(90)
  G.motd = scrollText(motdBox); G.motd:SetPoint("TOPLEFT", 10, -8); G.motd:SetPoint("BOTTOMRIGHT", -28, 8)

  local h2, e2 = section(left, "Guild information", true)
  h2:SetPoint("TOPLEFT", motdBox, "BOTTOMLEFT", 2, -18)
  G.infoEdit = e2
  local infoBox = CreateFrame("Frame", nil, left); T.panel(infoBox)
  infoBox:SetPoint("TOPLEFT", motdBox, "BOTTOMLEFT", 0, -40); infoBox:SetPoint("BOTTOMRIGHT")
  G.info = scrollText(infoBox); G.info:SetPoint("TOPLEFT", 10, -8); G.info:SetPoint("BOTTOMRIGHT", -28, 8)

  local h3 = section(right, "Guild log")
  h3:SetPoint("TOPLEFT", 2, 0)
  local logBox = CreateFrame("Frame", nil, right); T.panel(logBox)
  logBox:SetPoint("TOPLEFT", 0, -22); logBox:SetPoint("BOTTOMRIGHT")
  G.log = scrollText(logBox, "small"); G.log:SetPoint("TOPLEFT", 10, -8); G.log:SetPoint("BOTTOMRIGHT", -28, 8)

  -- Bottom row: the New guild window switch (also at the top of the window), then leave / disband.
  local switch = T.switch(page, function(on) ns.setNewGuildWindow(on, true) end)
  switch:SetPoint("BOTTOMLEFT", 2, 8)
  G.switch = switch
  local sl = T.text(page, "small"); sl:SetPoint("LEFT", switch, "RIGHT", 10, 0)
  sl:SetText("New guild window")
  G.control = T.button(page, "Guild Control", 130, function() A.guildControl() end, "tab")
  G.disband = T.button(page, "Disband", 100, function() A.disband() end, "danger")
  G.disband:SetPoint("BOTTOMRIGHT", 0, 4)
  G.leave = T.button(page, "Leave guild", 120, function() A.leave() end, "danger")
  G.leave:SetPoint("RIGHT", G.disband, "LEFT", -10, 0)
  G.control:SetPoint("RIGHT", G.leave, "LEFT", -10, 0)

  -- The hint fills what's left between the switch and the buttons, ending in "…" if it must (it used to run under
  -- Guild Control for a Guild Master).
  local hint = T.text(page, "muted"); hint:SetPoint("LEFT", sl, "RIGHT", 8, 0); hint:SetPoint("RIGHT", G.control, "LEFT", -12, 0)
  hint:SetText("(the guild key opens this; Shift for Blizzard's)")
  G.shown = false
  page:SetScript("OnShow", function() try(QueryGuildEventLog); try(C_GuildInfo.GuildRoster) end)
end

local LOG = {
  invite = "GUILDEVENT_TYPE_INVITE", join = "GUILDEVENT_TYPE_JOIN", promote = "GUILDEVENT_TYPE_PROMOTE",
  demote = "GUILDEVENT_TYPE_DEMOTE", remove = "GUILDEVENT_TYPE_REMOVE", quit = "GUILDEVENT_TYPE_QUIT",
}

function ns.renderGuildInfo()
  local motd = try(C_GuildInfo.GetMOTD) or ""
  local info = try(C_GuildInfo.GetInfoText) or ""
  G.motd:SetText(motd ~= "" and safe(motd) or color(T.HEX.muted, "No message of the day."))
  G.info:SetText(info ~= "" and safe(info) or color(T.HEX.muted, "No guild information yet."))
  G.motdEdit:SetUsable(try(CanEditMOTD), "Your rank can't change the message of the day.")
  G.infoEdit:SetUsable(try(CanEditGuildInfo), "Your rank can't change the guild information.")
  local lines = {}
  for i = (ns.num(try(GetNumGuildEvents)) or 0), 1, -1 do
    local kind, p1, p2, rank, y, mo, d, h = try(GetGuildEventInfo, i)
    local fmt = LOG[kind or ""] and _G[LOG[kind]]
    if fmt then
      local a, b = ns.playerKey(ns.text(p1)) or UNKNOWN, ns.playerKey(ns.text(p2)) or UNKNOWN
      local ok, msg = pcall(string.format, fmt, a, b, ns.text(rank) or "")
      if ok then
        local when = TimeUtil and try(TimeUtil.GetRecentTimeDate, y, mo, d, h)
        lines[#lines + 1] = safe(msg) .. (when and color(T.HEX.muted, "  " .. when) or "")
      end
    end
  end
  G.log:SetText(#lines > 0 and table.concat(lines, "\n") or color(T.HEX.muted, "Nothing in the log yet."))
  G.switch:SetOn(ns.newGuildWindow())
  G.disband:SetUsable(try(IsGuildLeader), "Only the Guild Master can disband the guild.")
  G.control:SetUsable(A.canGuildControl(), "Guild Control (rank names and permissions) is for the Guild Master and ranks that can promote.")
end

-- Redraw when the guild changes.
local ev = CreateFrame("Frame")
for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "GUILD_MOTD", "GUILD_EVENT_LOG_UPDATE", "GUILD_RANKS_UPDATE", "PLAYER_GUILD_UPDATE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
-- Which pages show what these events change; other pages aren't redrawn for them.
local SHOWS = {
  GUILD_ROSTER_UPDATE = { Guild = true, ["Guild Info"] = true }, GUILD_RANKS_UPDATE = { Guild = true, ["Guild Info"] = true },
  GUILD_MOTD = { ["Guild Info"] = true }, GUILD_EVENT_LOG_UPDATE = { ["Guild Info"] = true },
}
ev:SetScript("OnEvent", function(_, event, arg1)
  -- Blizzard's member panel asks for a fresh roster when the update says it may.
  if event == "GUILD_ROSTER_UPDATE" and arg1 and PerpetuaFrame and PerpetuaFrame:IsShown() then try(C_GuildInfo.GuildRoster) end
  local pages = SHOWS[event]
  if pages and not pages[ns.currentTabForTest and ns.currentTabForTest() or ""] then return end
  ns.refreshUI()
end)
