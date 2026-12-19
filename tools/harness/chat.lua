-- Guild Chat page (GuildChat.lua): history, tabs, sending and the hand-off when the game refuses, secret text,
-- unread count, name clicks. lua chat.lua [addon dir]
local here = (arg[0]:match("^(.*)[/\\][^/\\]*$") or ".") .. "/"
dofile(here .. "mock.lua")
local dir = (arg[1] or (here .. "../../Perpetua")) .. "/"
local ns = {}
for line in io.lines(dir .. "Perpetua.toc") do
  if line:match("%.lua$") then assert(pcall(assert(loadfile(dir .. line)), "Perpetua", ns)) end
end
PerpetuaDB = PerpetuaDB or {}; PerpetuaCharDB = PerpetuaCharDB or {}
PerpetuaDB.setupSeen = true
-- Each frame once (ALL_FRAMES lists a frame again for every event it registers).
local function fire(event, ...)
  local seen = {}
  for _, f in ipairs(ALL_FRAMES) do
    if not seen[f] and f._events and f._events[event] and f._scripts.OnEvent then seen[f] = true; f._scripts.OnEvent(f, event, ...) end
  end
end
fire("PLAYER_LOGIN"); for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
local fails = 0
local function check(label, cond, extra)
  if not cond then fails = fails + 1 end
  io.write((cond and "ok   " or "FAIL ") .. label .. (extra and ("  [" .. tostring(extra) .. "]") or "") .. "\n")
end
local function strip(s) return (tostring(s or ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local GC = ns.guildChat
local function lines() local out = {} for _, l in ipairs(GC.log._lines or {}) do out[#out + 1] = type(l) == "string" and strip(l) or "<secret>" end return out end
local function has(text) for _, l in ipairs(lines()) do if l:find(text, 1, true) then return true end end return false end

-- Guild chat only with "Use as the guild window" on (the default); turned off, the Guild page is the list.
check("the guild window is on by default", PerpetuaDB.guildTakeover == nil and ns.newGuildWindow())
PerpetuaDB.guildTakeover = false
ns.showTab("Guild Chat")
check("no chat without the guild window: the Guild page is the list", ns.currentTabForTest() == "Guild" and not ns.guildUIForTest.R.chatArea:IsShown() and ns.guildUIForTest.R.area:IsShown())
PerpetuaDB.guildTakeover = true

-- empty history: asks for it
ns.showTab("Guild Chat")
GC.page._scripts.OnShow(GC.page)
check("page renders: Guild Chat opens the Guild page on its Chat view", ns.currentTabForTest() == "Guild" and ns.guildUIForTest.R.view == "chat"
  and ns.guildUIForTest.R.chatArea:IsShown() and ns.guildUIForTest.R.sideHolder:IsShown() and not ns.guildUIForTest.R.area:IsShown())
check("the online list beside the chat has rows", #(ns.guildUIForTest.R.side.data or {}) == #(ns.lastRosterRows or {}))
check("no history yet: asks the server", CLUB.requested >= 1 and has("Loading the chat history"))
check("focuses the guild stream", CLUB.focused["s-guild"])

-- history arrives
CLUB.add("s-guild", "Mista-Dworf", 1, "anyone for Deadmines?", 1800000000 * 1000000)
CLUB.add("s-guild", "Damndionic-Dipndots", 9, "on my way |cff1eff00|Hitem:123::::|h[Sword]|h|r", (1800000000 + 120) * 1000000)
fire("CLUB_MESSAGE_HISTORY_RECEIVED", "club-1", "s-guild")
check("history shown with names and text", has("Mista Dworf: anyone for Deadmines?") and has("Damndionic Dipndots: on my way"), table.concat(lines(), " / "))
check("a day separator before the first message", lines()[1]:find("—", 1, true) ~= nil, lines()[1])
local raw = GC.log._lines[2]
check("names are clickable perpetua links", raw:find("|Haddon:perpetua:player:Mista Dworf|h", 1, true) ~= nil, raw)

-- a new message while open
local m = CLUB.add("s-guild", "Soulphia-Lightbubble", 5, "inv pls")
fire("CLUB_MESSAGE_ADDED", "club-1", "s-guild", m.messageId)
check("new message added live", has("Soulphia Lightbubble: inv pls"))

-- sending works
GC.box:SetText("hello guild"); GC.box._scripts.OnEnterPressed(GC.box)
check("Enter sends through the club", CLUB.sent[1] and CLUB.sent[1][1] == "s-guild" and CLUB.sent[1][2] == "hello guild")
check("box cleared after sending", GC.box._text == "")

-- refused (forbidden event): hands off to the chat box, and remembers for this kind of place
CLUB.sendMode = "forbidden"
GC.box:SetText("second try"); GC.box._scripts.OnEnterPressed(GC.box)
check("refused send: message goes to your chat box as /g", OPENED_CHAT[1] == "/g second try", OPENED_CHAT[1])
check("remembered as refused in the world", GC.blockedIn.world == true)
CLUB.sendMode = "ok"
GC.box:SetText("third"); GC.box._scripts.OnEnterPressed(GC.box)
check("after a refusal, Enter goes straight to the chat box (no new refusal pop-up)", OPENED_CHAT[2] == "/g third" and #CLUB.sent == 1)
INSTANCE = "party"
GC.box:SetText("in a dungeon"); GC.box._scripts.OnEnterPressed(GC.box)
check("a dungeon is tried on its own", CLUB.sent[2] and CLUB.sent[2][2] == "in a dungeon")
INSTANCE = nil
CLUB.sendMode = "error"; GC.blockedIn = {}
GC.box:SetText("err"); GC.box._scripts.OnEnterPressed(GC.box)
check("a send error also hands off", OPENED_CHAT[#OPENED_CHAT] == "/g err")
CLUB.sendMode = "ok"; GC.blockedIn = {}
CAN_SPEAK = false
GC.box:SetText("muted"); GC.box._scripts.OnEnterPressed(GC.box)
check("rank that can't speak: told so, nothing sent", has("can't speak in guild chat") and CLUB.sent[3] == nil)
CAN_SPEAK = nil

-- officer tab
ns.refreshUI(true)
check("officer tab shown for the GM", GC.tabs[2]:IsShown())
CLUB.add("s-off", "Mista-Dworf", 1, "officer stuff")
GC.tabs[2]._scripts.OnClick(GC.tabs[2])
check("officer tab shows officer chat only", has("officer stuff") and not has("inv pls"))
GC.box:SetText("for officers"); GC.box._scripts.OnEnterPressed(GC.box)
check("sends to the officer stream", CLUB.sent[#CLUB.sent][1] == "s-off")
CLUB.sendMode = "error"
GC.box:SetText("o hand"); GC.box._scripts.OnEnterPressed(GC.box)
check("officer hand-off uses /o", OPENED_CHAT[#OPENED_CHAT] == "/o o hand")
CLUB.sendMode = "ok"; GC.blockedIn = {}
local oldView = C_GuildInfo.CanViewOfficerNote; local oldLeader = IsGuildLeader
C_GuildInfo.CanViewOfficerNote = function() return false end; IsGuildLeader = function() return false end
ns.refreshUI(true)
check("no officer tab without officer rights; back on Guild", not GC.tabs[2]:IsShown() and GC.kind == 1)
C_GuildInfo.CanViewOfficerNote = oldView; IsGuildLeader = oldLeader

-- secret text
local s = setmetatable({}, { __concat = function() error("can't join a secret") end })
SECRETS[s] = true
local sm = CLUB.add("s-guild", "Mista-Dworf", 1, s)
fire("CLUB_MESSAGE_ADDED", "club-1", "s-guild", sm.messageId)
local last = GC.log._lines[#GC.log._lines]
check("secret text shown as given (own line), not read", last == s)

-- name click: left whispers, right opens the member menu
CALLS = {}
GC.log._scripts.OnHyperlinkClick(GC.log, "addon:perpetua:player:Mista Dworf", "[Mista]", "LeftButton")
check("clicking a name whispers them", CALLS[#CALLS] and CALLS[#CALLS][1] == "SendTell" and CALLS[#CALLS][2] == "Mista Dworf")
local menus = #MENUS
GC.log._scripts.OnHyperlinkClick(GC.log, "addon:perpetua:player:Mista Dworf", "[Mista]", "RightButton")
check("right-clicking a name opens the member menu", #MENUS == menus + 1 and MENUS[#MENUS].items[1].title == "Mista Dworf")

-- unread count while away
ns.showTab("Guild")
GC.page._shown = false
fire("CHAT_MSG_GUILD", "hi"); fire("CHAT_MSG_GUILD", "again")
check("unread counted while the page is closed", GC.unread == 2)
ns.showTab("Guild Chat"); GC.page._shown = true; GC.page._scripts.OnShow(GC.page)
check("opening the page clears it", GC.unread == 0)

-- older messages
for i = 1, 150 do CLUB.add("s-guild", "Old-Timer", 8, "old " .. i, (1700000000 + i) * 1000000) end
table.sort(CLUB.messages["s-guild"], function(a, b) return a.messageId.epoch < b.messageId.epoch end)
GC.page._scripts.OnShow(GC.page)
local before = #GC.log._lines
GC.older._scripts.OnClick(GC.older)
check("Older messages: not loaded yet, nothing added, waits for the server", #GC.log._lines == before and GC.wantOlder == true)
CLUB.haveOlder = true
fire("CLUB_MESSAGE_HISTORY_RECEIVED", "club-1", "s-guild")
check("history arrives: older lines added above", #GC.log._lines > before and strip(GC.log._lines[1]):find("old 1", 1, true) ~= nil, #GC.log._lines .. " vs " .. before)
local n = #GC.log._lines
fire("CLUB_MESSAGE_HISTORY_RECEIVED", "club-1", "s-guild")
check("another history event without a click adds nothing (no runaway paging)", #GC.log._lines == n)

-- Hovering links: items get a tooltip; a profession link must not open the profession window.
do
  local seen = {}
  local savedSet = GameTooltip.SetHyperlink
  GameTooltip.SetHyperlink = function(_, l) seen[#seen + 1] = l end
  local enter = GC.log._scripts.OnHyperlinkEnter
  enter(GC.log, "item:123::::")
  enter(GC.log, "trade:Player-1-0A1B2C:2018:164")
  enter(GC.log, "addon:perpetua:player:Mista Dworf")
  check("hovering an item link shows its tooltip; a profession link and our name links don't", #seen == 1 and seen[1] == "item:123::::", table.concat(seen, ", "))
  GameTooltip.SetHyperlink = savedSet
end

-- Text size: A- / A+ beside Older messages, saved, within limits.
GC.sizeButtons[2]:Click(); GC.sizeButtons[2]:Click()
check("A+ makes the chat text bigger and saves it", PerpetuaDB.chatSize == 14, tostring(PerpetuaDB.chatSize))
GC.setSizeForTest(99)
check("no bigger than 20, and A+ greys out", PerpetuaDB.chatSize == 20 and not GC.sizeButtons[2]:IsEnabled())
check("the text stays left-aligned after a size change", GC.log:GetJustifyH() == "LEFT", tostring(GC.log:GetJustifyH()))
GC.setSizeForTest(12)
check("back to the default size saves nothing", PerpetuaDB.chatSize == nil and GC.sizeButtons[1]:IsEnabled())

io.write(fails == 0 and "ALL PASS\n" or (fails .. " FAILED\n"))
