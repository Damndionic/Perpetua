-- Offline checks of the whole addon against a fake client (mock.lua): every page renders, window size, officer
-- tools by rank, list row reuse, rolls lookup, former-member pruning, gear ilvl, calendar Add.
-- lua run.lua [addon dir]   (default: this repo's Perpetua folder). Prints ok/FAIL lines, then ALL PASS.
local here = (arg[0]:match("^(.*)[/\\][^/\\]*$") or ".") .. "/"
dofile(here .. "mock.lua")
local dir = (arg[1] or (here .. "../../Perpetua")) .. "/"
local ns = {}
for line in io.lines(dir .. "Perpetua.toc") do
  if line:match("%.lua$") then
    local chunk, err = loadfile(dir .. line)
    if not chunk then error(err) end
    local ok, e = pcall(chunk, "Perpetua", ns)
    if not ok then error(line .. ": " .. tostring(e)) end
  end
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
fire("PLAYER_LOGIN")
for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
local fails = 0
local function check(label, cond, extra)
  if not cond then fails = fails + 1 end
  io.write((cond and "ok   " or "FAIL ") .. label .. (extra and ("  [" .. tostring(extra) .. "]") or "") .. "\n")
end
local function strip(s) return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- ---------- every page renders ----------
ns.setNewGuildWindow(true, true)
for _, tab in ipairs({ "Guild", "Guild Info", "Calendar", "Loot", "Character", "Export", "Setup", "Attunements", "Professions" }) do
  ns.showTab(tab)
  check("page renders: " .. tab, ns.currentTabForTest() == tab and strip(PerpetuaFrame.status._text) == "", strip(PerpetuaFrame.status._text))
end

-- ---------- scale ----------
check("window starts at 100%", PerpetuaFrame:GetScale() == 1)
ns.setScale(1.2, true)
check("setScale 1.2", PerpetuaFrame:GetScale() == 1.2 and PerpetuaDB.scale == 1.2)
ns.setScale(3, true)
check("clamped to 150%", PerpetuaFrame:GetScale() == 1.5)
ns.setScale(0.73, true)
check("rounded to 5% steps (0.73 -> 0.75)", math.abs(PerpetuaFrame:GetScale() - 0.75) < 1e-9, PerpetuaFrame:GetScale())
SlashCmdList.PERPETUA("scale 90")
check("/ppta scale 90", math.abs(PerpetuaFrame:GetScale() - 0.9) < 1e-9)
local slider = SETTINGS.PERPETUA_WINDOW_SCALE
check("Options slider registered", slider and slider.options and slider.options.lo == 0.7 and slider.options.hi == 1.5)
check("slider label 90%", slider and slider.options.fmt and slider.options.fmt(0.9) == "90%")
slider.set(1.1)
check("slider sets scale", math.abs(PerpetuaFrame:GetScale() - 1.1) < 1e-9 and math.abs(slider.get() - 1.1) < 1e-9)
CTRL_DOWN = true
PerpetuaFrame._scripts.OnMouseWheel(PerpetuaFrame, 1)
check("Ctrl + wheel up: +5%", math.abs(PerpetuaFrame:GetScale() - 1.15) < 1e-9, PerpetuaFrame:GetScale())
CTRL_DOWN = false
PerpetuaFrame._scripts.OnMouseWheel(PerpetuaFrame, 1)
check("plain wheel does nothing", math.abs(PerpetuaFrame:GetScale() - 1.15) < 1e-9)
ns.setScale(1, true)
check("back to 100% clears the setting", PerpetuaDB.scale == nil)
ns.guildActions.invite()
check("dialog follows the scale", PerpetuaDialog:GetScale() == 1)
PerpetuaDialog:Hide()

-- ---------- Guild page as Guild Master ----------
ns.showTab("Guild")
local function row(name) for _, r in ipairs(ns.lastRosterRows) do if r.member.name == name then return r end end end
local mista = row("Mista Dworf")
mista.onClick(mista, "LeftButton", {})
ns.refreshUI(true)
local UI = ns.guildUIForTest
-- Class bar: counts what the list shows, legend sorted by count, a click filters to that class and again clears it.
do
  local mix = UI.R.mix
  local total = 0
  for _, k in ipairs(mix.keys) do total = total + (k.n or 0) end
  check("class bar: shown with every class in the legend", mix:IsShown() and #mix.keys == 9 and total == #ns.lastRosterRows, total .. " vs " .. #ns.lastRosterRows)
  check("class bar: legend sorted by count", mix.keys[1].n >= mix.keys[2].n and mix.keys[2].n >= mix.keys[9].n)
  local top = mix.keys[1]
  top._scripts.OnClick(top)
  local only = true
  for _, r in ipairs(ns.lastRosterRows) do only = only and r.member.classFile == top.cf end
  check("class bar: click shows only that class", UI.R.cls == top.cf and only and #ns.lastRosterRows == top.n, top.cf .. " " .. #ns.lastRosterRows)
  top._scripts.OnEnter(top); GameTooltip:Hide()
  mix.keys[1]._scripts.OnClick(mix.keys[1])
  check("class bar: second click clears the filter", UI.R.cls == nil and #ns.lastRosterRows == total)
end
local pb = UI.R.panel.buttons
check("GM: panel shows Promote/Demote/Remove/Make leader", pb.promote:IsShown() and pb.demote:IsShown() and pb.remove:IsShown() and pb.leader:IsShown())
check("GM: Promote names the rank above (Guild Master is ours, so greyed)", not pb.promote:IsEnabled(), strip(pb.promote.label._text))
check("GM: Demote to Veteran, usable, tooltip has the rank", pb.demote:IsEnabled() and strip(pb.demote.label._text):find("Veteran") and pb.demote.secureTip == "To Veteran.", strip(pb.demote.label._text))
check("rank labels are width-capped", pb.promote.label._w == 96 and pb.demote.label._w == 96)
check("GM: top bar Invite usable", UI.R.invite:IsEnabled() and UI.R.invite:IsShown())

-- ---------- officer (not GM) view ----------
IsGuildLeader = function() return false end
GetGuildInfo = function() return "Perpetua", "Officer", 1 end
CanGuildInvite = function() return false end
ns.refreshUI(true)
-- Mista is an Officer (rank 2), same as us: promote/demote/remove greyed
check("officer: Invite greyed (rank can't invite), still shown", UI.R.invite:IsShown() and not UI.R.invite:IsEnabled() and UI.R.invite.why ~= nil)
check("officer: panel keeps officer tools, greyed for a same-rank officer",
  pb.promote:IsShown() and not pb.promote:IsEnabled() and not pb.demote:IsEnabled() and not pb.remove:IsEnabled() and not pb.leader:IsEnabled(),
  tostring(pb.remove.why))
check("officer: why texts", pb.leader.why == "Only the Guild Master can hand over the guild." and pb.remove.why:find("yours or above") ~= nil)
mista = row("Mista Dworf")
mista.onClick(mista, "RightButton", {})
local menu = MENUS[#MENUS]
local items = {}
for _, it in ipairs(menu.items) do if it.text then items[strip(it.text)] = it end end
check("officer menu: Change rank greyed for a same-rank officer", items["Change rank…"] and items["Change rank…"].enabled == false)
check("officer menu: Make guild leader greyed", items["Make guild leader"] and items["Make guild leader"].enabled == false)
check("officer menu: Remove greyed", items["Remove from guild"] and items["Remove from guild"].enabled == false)
local old = row("Old Timer")
old.onClick(old, "RightButton", {})
menu = MENUS[#MENUS]; items = {}
for _, it in ipairs(menu.items) do if it.text then items[strip(it.text)] = it end end
check("officer menu: Remove usable on an Initiate", items["Remove from guild"] and items["Remove from guild"].enabled ~= false)
check("officer menu: Change rank usable on an Initiate", items["Change rank…"] and items["Change rank…"].enabled ~= false)

-- member view: no officer tools
CanGuildPromote = function() return false end; CanGuildDemote = function() return false end; CanGuildRemove = function() return false end
GetGuildInfo = function() return "Perpetua", "Member", 3 end
ns.refreshUI(true)
old = row("Old Timer")
old.onClick(old, "RightButton", {})
menu = MENUS[#MENUS]; items = {}
for _, it in ipairs(menu.items) do if it.text then items[strip(it.text)] = it end end
check("member menu: no officer items", not items["Change rank…"] and not items["Remove from guild"] and not items["Make guild leader"])
local oldRow = row("Old Timer"); oldRow.onClick(oldRow, "LeftButton", {}); ns.refreshUI(true)
check("member panel: no officer buttons", not pb.promote:IsShown() and not pb.remove:IsShown() and not pb.leader:IsShown() and pb.whisper:IsShown())

-- Guild Info as a member: edits and disband greyed, not hidden
CanEditMOTD = function() return false end; CanEditGuildInfo = function() return false end
ns.showTab("Guild Info")
check("Guild Info renders as a member", strip(PerpetuaFrame.status._text) == "", strip(PerpetuaFrame.status._text))
local G = UI.G
check("member: MOTD Edit greyed, not hidden", G.motdEdit:IsShown() and not G.motdEdit:IsEnabled() and G.motdEdit.why ~= nil)
check("member: Disband greyed, not hidden", G.disband:IsShown() and not G.disband:IsEnabled())
local blizz = PerpetuaBlizzardGuild
blizz._shown = false
G.motdEdit._scripts.OnEnter(G.motdEdit)
check("greyed Edit: hovering doesn't put Blizzard's button over it", not blizz:IsShown())
CanEditMOTD = function() return true end
ns.refreshUI(true)
G.motdEdit._scripts.OnEnter(G.motdEdit)
check("usable Edit: hovering puts Blizzard's button over it", blizz:IsShown())
blizz._scripts.OnLeave(blizz)
check("leaving parks it again", not blizz:IsShown())

-- ---------- list virtualisation ----------
local holder = CreateFrame("Frame")
local L = ns.List(holder, { { "A", 100 }, { "B", 50 } })
-- the scroll frame is the second frame created by List: find it through L.child's parent is not stored; use rows
L.scroll._h = 260 -- ten rows' worth
local data = {}
for i = 1, 200 do data[i] = { cells = { "row " .. i, tostring(i) } } end
L:SetRows(data)
local made = 0
for _ in pairs(L.rows) do made = made + 1 end
check("200 rows -> only a screenful of row frames", made > 0 and made <= 40, made)
local shown = {}
for _, r in ipairs(L.rows) do if r:IsShown() then shown[#shown + 1] = r.index end end
check("first rows shown are 1..n", shown[1] == 1, table.concat(shown, ","))
check("row text matches its data", L.rows[1].cells[1]._text == "row 1")
L.scroll:SetVerticalScroll(24 * 100 + 5)
local seen = {}
for _, r in ipairs(L.rows) do if r:IsShown() then seen[#seen + 1] = r.index .. "=" .. r.cells[1]._text:match("%d+") end end
check("scrolled to row 101: rows show 101.. with their own text", seen[1] == "101=101", table.concat(seen, ","))
local made2 = 0
for _ in pairs(L.rows) do made2 = made2 + 1 end
check("no new frames from scrolling", made2 == made, made2)
L:SetRows({ { cells = { "only", "1" } } })
local vis = 0
for _, r in ipairs(L.rows) do if r:IsShown() then vis = vis + 1 end end
check("shrinking to one row hides the rest", vis == 1, vis)

-- ---------- rolls ----------
local rolls = ns.rollLog()
for k in pairs(rolls) do rolls[k] = nil end
math.randomseed(7)
local base = ns.now()
for i = 1, 400 do rolls[#rolls + 1] = { n = "P" .. i, r = math.random(1, 100), lo = 1, hi = 100, t = base - math.random(0, 3000) } end
local function brute(e)
  local out = {}
  for _, r in ipairs(rolls) do if r.t >= e.t - 150 and r.t <= e.t + 5 then out[#out + 1] = r end end
  table.sort(out, function(a, b) return a.r > b.r end)
  return out
end
local same = true
for i = 1, 60 do
  local e = { t = base - math.random(0, 3000) }
  local a, b = ns.rollsFor(e), brute(e)
  if #a ~= #b then same = false end
  local sa, sb = {}, {}
  for _, r in ipairs(a) do sa[r] = true end
  for _, r in ipairs(b) do if not sa[r] then same = false end end
end
check("rollsFor matches the full scan (60 drops x 400 rolls)", same)
rolls[#rolls + 1] = { n = "Late", r = 100, lo = 1, hi = 100, t = base - 10 }
local got = ns.rollsFor({ t = base })
check("a new roll is seen (cache refreshed)", got[1] and got[1].n == "Late")

-- ---------- prune former members ----------
GetGuildInfo = function() return "Perpetua", "Guild Master", 0 end
IsGuildLeader = function() return true end
local players = ns.players()
players["Gone Person"] = { profile = { char = {} }, level = 10 }
players["Mista Dworf"] = players["Mista Dworf"] or { level = 30 }
local now = 1800000000
GetServerTime = function() return now end
fire("GUILD_ROSTER_UPDATE"); for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
check("former member marked gone", players["Gone Person"] and players["Gone Person"].gone == now)
check("member on the roster not marked", players["Mista Dworf"].gone == nil)
now = now + 31 * 86400
fire("GUILD_ROSTER_UPDATE"); for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
check("dropped after 30 days", players["Gone Person"] == nil)
players["Back Again"] = { gone = now - 5 * 86400 }
table.insert(ROSTER, { "Back-Again", "Member", 3, 12, "Rogue", "", "", "", false, 0, "ROGUE", nil, nil, false, nil, nil, "Player-1-EEE", { 0, 0, 1, 0 } })
fire("GUILD_ROSTER_UPDATE"); for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
check("back on the roster: no longer gone", players["Back Again"] and players["Back Again"].gone == nil)
-- a partial roster read (under half) changes nothing
local full = ROSTER
ROSTER = { full[1] }
players["Someone"] = { level = 5 }
fire("GUILD_ROSTER_UPDATE"); for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
check("partial roster: nobody marked gone", players["Mista Dworf"].gone == nil and players["Someone"].gone == nil)
ROSTER = full

-- ---------- Character gear ilvl ----------
ns.refreshSelf(true)
ns.selected = ns.selfName
ns.showTab("Character")
check("Character renders", strip(PerpetuaFrame.status._text) == "", strip(PerpetuaFrame.status._text))
-- a long-named item keeps its item level at the right
local me = ns.me()
me.profile.gear = { { s = 1, id = 123, n = "Bloodsoaked Pauldrons of the Eternal Eagle Lord", q = 4, il = 63 } }
ns.refreshUI(true)
local line
for _, l in ipairs(ns.uiForTest.char.canvas.lines) do if l:IsShown() and strip(l.fs._text):find("Bloodsoaked") then line = l end end
check("gear line: name on the left, ilvl in its own right-hand text", line and strip(line.right._text) == "63" and not strip(line.fs._text):find("63"), line and strip(line.fs._text))

-- ---------- calendar Add ----------
C_Calendar = C_Calendar or {}
ns.showTab("Calendar")
local gc = ns.uiForTest.cal.gcButton
check("officer calendar: Add shown greyed when nothing to do", gc:IsShown() and not gc:IsEnabled(), gc.why)

-- ---------- Save & reload ----------
local reloaded = false
ReloadUI = function() reloaded = true end
ns.saveAndReload()
check("Save & reload: dialog's Reload is a secure /reload, not a ReloadUI call",
  PerpetuaDialog:IsShown() and PerpetuaDialog.command and PerpetuaDialog.command() == "/reload" and PerpetuaDialog.onAccept == nil)
PerpetuaDialog.ok:Click()
check("clicking our own OK handler doesn't reload (the secure button does)", not reloaded)
PerpetuaDialog:Hide()
SlashCmdList.PERPETUA("sync")
check("/ppta sync asks the same way", PerpetuaDialog:IsShown() and PerpetuaDialog.command() == "/reload" and not reloaded)
PerpetuaDialog:Hide()

-- The Reload button is armed when the dialog opens, not on the first hover (2.17: the first click only armed it).
ns.saveAndReload()
for _, f in ipairs(TIMERS) do f() end; TIMERS = {}
check("Save & reload: the secure /reload sits over Reload as soon as the dialog opens",
  PerpetuaGuildAction:IsShown() and PerpetuaGuildAction:GetAttribute("macrotext") == "/reload", tostring(PerpetuaGuildAction:GetAttribute("macrotext")))
PerpetuaDialog:Hide()
PerpetuaDialog.ok:GetScript("OnHide")(PerpetuaDialog.ok) -- the game fires a hidden parent's children's OnHide; the mock doesn't
check("closing the dialog parks it again", not PerpetuaGuildAction:IsShown() and PerpetuaGuildAction:GetAttribute("macrotext") == nil)

-- ---------- hybrid sign-ups (several roles) ----------
do
  local realClass = UnitClass
  UnitClass = function() return "Warrior", "WARRIOR" end
  ns.adoptCalendar({ t = ns.now() - 5, events = { { id = 901, title = "MC", instance = "Molten Core", t = ns.now() + 86400, dur = 180, size = 40,
    signups = { { n = "Ana Lee", c = "DRUID", s = "coming", r = "Healer", rs = "Tank,Healer" }, { n = "Bo Ray", c = "PALADIN", s = "coming", r = "Tank" } } } } })
  ns.signUp(901, "coming", { DPS = true, ["Off Tank"] = true }, "DPS")
  local m = PerpetuaCharDB.signups[901]
  check("hybrid sign-up: main is the spec's role, every ticked role kept", m.r == "DPS" and m.rs == "Off Tank,DPS", tostring(m.r) .. " / " .. tostring(m.rs))
  ns.signUp(901, "coming", { ["Off Tank"] = true, Healer = true }, "DPS")
  m = PerpetuaCharDB.signups[901]
  check("roles the class can't take are dropped (warrior: no Healer)", m.r == "Off Tank" and m.rs == "Off Tank", tostring(m.r) .. " / " .. tostring(m.rs))
  local mine
  for _, x in ipairs(ns.mySignups()) do if x.e == 901 then mine = x end end
  check("the profile carries rs to the site", mine and mine.rs == "Off Tank")
  ns.signUp(901, "coming", { DPS = true, ["Off Tank"] = true }, "DPS")
  ns.showTab("Calendar")
  local cal = ns.uiForTest.cal
  check("warrior sees Tank, Off Tank, DPS toggles (no Healer)", cal.roles.Tank:IsShown() and cal.roles["Off Tank"]:IsShown() and cal.roles.DPS:IsShown() and not cal.roles.Healer:IsShown())
  check("ticked roles show selected", cal.roleSet.DPS and cal.roleSet["Off Tank"] and not cal.roleSet.Tank)
  cal.roles.Tank:Click()
  check("clicking a role adds it to the saved sign-up", PerpetuaCharDB.signups[901].rs == "Tank,Off Tank,DPS", PerpetuaCharDB.signups[901].rs)
  cal.roles.Tank:Click(); cal.roles["Off Tank"]:Click(); cal.roles.DPS:Click()
  check("the last role can't be unticked", PerpetuaCharDB.signups[901].rs == "DPS", PerpetuaCharDB.signups[901].rs)
  PerpetuaCharDB.signups[901] = nil
  ns.calendar().t = 1 -- let the later tests' calendars in (they're stamped earlier than this one)
  UnitClass = realClass
end

-- ---------- loot rolls (main spec before off spec; no bonuses) ----------
local scored, win = ns.scoreRolls({ { n = "Ana Lee", r = 41, lo = 1, hi = 100 }, { n = "Bo Ray", r = 88, lo = 1, hi = 100 },
  { n = "Cy Dee", r = 99, lo = 1, hi = 99 }, { n = "Ana Lee", r = 100, lo = 1, hi = 100 }, { n = "Di Eve", r = 50, lo = 1, hi = 50 } })
check("rolls: highest main-spec roll wins", win and win.n == "Bo Ray", win and win.n)
check("rolls: off spec after main spec, second roll and /roll 50 ignored", #scored == 3 and scored[3].n == "Cy Dee" and scored[3].spec == "os", #scored)
local _, osWin = ns.scoreRolls({ { n = "Cy Dee", r = 12, lo = 1, hi = 99 }, { n = "Di Eve", r = 70, lo = 1, hi = 99 } })
check("rolls: off spec wins when nobody rolls main spec", osWin and osWin.n == "Di Eve")
check("no pity left", ns.pityBonus == nil and ns.pityStandings == nil and ns.contestedFor == nil)
ns.recordAward({ it = 777, name = "Thing", n = "Bo Ray", lane = "roll", spec = "ms", rolls = { { n = "Bo Ray", r = 88 }, { n = "Ana Lee", r = 41 } } })
local last = ns.awardLog()[#ns.awardLog()]
check("award recorded for a roll", last and last.n == "Bo Ray" and last.lane == "roll")
ns.lootMaster.open({ id = 19019, name = "Thunderfury", q = 5 })
ns.lootMaster.council()
ns.lootMaster.onLooted({ n = "Ana Lee", it = 19019, name = "Thunderfury", q = 5 })
last = ns.awardLog()[#ns.awardLog()]
check("council item: award recorded when it's looted", last and last.n == "Ana Lee" and last.lane == "council")
ns.lootMaster.onLooted({ n = "Bo Ray", it = 19019 })
check("council item: only the first loot counts", ns.awardLog()[#ns.awardLog()].n == "Ana Lee")
ns.showLootRules()
check("How loot works uses the site's words", PerpetuaDialog and strip(PerpetuaDialog.body._text):find("We gear the people who'll be here next week", 1, true) ~= nil
  and strip(PerpetuaDialog.body._text):find("NO GEAR-AND-GO", 1, true) ~= nil and not strip(PerpetuaDialog.body._text):lower():find("pity"))
PerpetuaDialog:Hide()
ns.showTab("Loot")
check("Loot page renders", strip(PerpetuaFrame.status._text) == "", strip(PerpetuaFrame.status._text))

-- ---------- Setup only for characters the site doesn't have ----------
local exportBtn = ns.uiForTest.tabs.Setup
ns.adoptCalendar({ t = ns.now() - 20, events = {}, roster = { "Someone Else" } })
ns.showTab("Guild")
check("Setup in the sidebar while this character isn't on the site", exportBtn:IsShown())
ns.adoptCalendar({ t = ns.now() - 10, events = {}, roster = { ns.selfName } })
ns.refreshUI(true)
check("Setup leaves the sidebar once the site lists this character", not exportBtn:IsShown())
check("Export stays in the sidebar for linked characters", ns.uiForTest.tabs.Export:IsShown())
SlashCmdList.PERPETUA("setup")
check("/ppta setup still opens it (and it shows while you're on it)", ns.currentTabForTest() == "Setup" and exportBtn:IsShown())
ns.showTab("Guild")

-- ---------- hit list (PvP.lua) ----------
do
  local H = ns.hitsForTest
  local saved = { UnitExists, UnitIsPlayer, UnitIsEnemy, UnitIsUnit, UnitName, UnitGUID, UnitClass, UnitLevel, UnitFactionGroup, GetGuildInfo, GetServerTime }
  -- Units: player, pet, and an enemy Horde rogue on the target / nameplate1.
  local units = {
    player = { guid = "Player-1-AAA", n = "Damndionic", s = "Dipndots", c = "WARLOCK", l = 20, f = "Alliance", g = "Perpetua" },
    pet = { guid = "Pet-0-PET1" },
    target = { guid = "Player-1-H1", n = "Gankz", s = "Bloodfang", c = "ROGUE", l = 22, f = "Horde", g = "Zug Zug Co", enemy = true },
  }
  units.nameplate1 = units.target
  local function u(unit) return units[unit] end
  UnitExists = function(unit) return u(unit) ~= nil end
  UnitIsPlayer = function(unit) return u(unit) ~= nil and u(unit).n ~= nil end
  UnitIsEnemy = function(_, unit) return u(unit) and u(unit).enemy or false end
  UnitIsUnit = function(a, b) return a == "nameplate1target" and b == "player" and TARGETING end
  UnitName = function(unit) local x = u(unit or "player") return x and x.n, x and x.s end
  UnitGUID = function(unit) local x = u(unit or "player") return x and x.guid end
  UnitClass = function(unit) local x = u(unit or "player") return x and x.c, x and x.c end
  UnitLevel = function(unit) local x = u(unit or "player") return x and x.l or 0 end
  UnitFactionGroup = function(unit) local x = u(unit or "player") return x and x.f end
  GetGuildInfo = function(unit) local x = u(unit or "player") return x and x.g, "Member", 0 end
  GetPlayerInfoByGUID = function(guid) if guid == "Player-1-H2" then return "Mage", "MAGE", "Orc", "Orc", 2, "Zapz", "" end end
  INSTANCE = nil
  local clock = 1800000000
  GetServerTime = function() return clock end
  PerpetuaCharDB.hits = nil

  fire("PLAYER_TARGET_CHANGED")
  check("hits: an enemy player on target is remembered with surname", H.seen()["Player-1-H1"] and H.seen()["Player-1-H1"].n == "Gankz Bloodfang")
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H1")
  local w = PerpetuaCharDB.hits.world
  check("hits: our killing blow counts in world PvP", w.nk == 1 and w.k["Gankz Bloodfang"] and w.k["Gankz Bloodfang"].x == 1 and w.k["Gankz Bloodfang"].c == "ROGUE")
  fire("PARTY_KILL", "Player-1-OTHER", "Player-1-H1")
  check("hits: a group member's kill doesn't count", w.nk == 1)
  fire("PARTY_KILL", "Pet-0-PET1", "Player-1-H1")
  check("hits: our pet's kill counts", w.nk == 2 and w.k["Gankz Bloodfang"].x == 2)
  fire("PARTY_KILL", "Player-1-AAA", "Creature-0-1-2-3")
  check("hits: an NPC kill doesn't count", w.nk == 2)

  -- Pet killing blows the game sends no PARTY_KILL for (Forever Spy's warlock report).
  local now = 1000 -- well after the PARTY_KILLs above (GetTime 100), which would settle these deaths
  local savedGT, savedDead = GetTime, UnitIsDead
  GetTime = function() return now end
  units.pettarget = units.target
  local function settle() for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {} end
  TIMERS = {}
  fire("UNIT_TARGET", "pet")
  now = now + 2
  fire("UNIT_DIED", "Player-1-H1"); settle()
  check("hits: pet's target dies with no PARTY_KILL: our kill", w.nk == 3 and w.k["Gankz Bloodfang"].x == 3 and ns.lastHit.pet)
  fire("UNIT_TARGET", "pet"); now = now + 1
  fire("UNIT_DIED", "Player-1-H1"); fire("PARTY_KILL", "Player-1-OTHER", "Player-1-H1"); settle()
  check("hits: pet's target killed by someone else (PARTY_KILL names them): not ours", w.nk == 3)
  fire("UNIT_TARGET", "pet"); now = now + 1
  fire("PARTY_KILL", "Pet-0-PET1", "Player-1-H1"); fire("UNIT_DIED", "Player-1-H1"); settle()
  check("hits: pet kill with PARTY_KILL and UNIT_DIED counts once", w.nk == 4)
  fire("UNIT_TARGET", "pet"); now = now + 10
  fire("UNIT_DIED", "Player-1-H1"); settle()
  check("hits: pet left him long before he died: not ours", w.nk == 4)
  fire("UNIT_TARGET", "pet"); now = now + 1
  UnitIsDead = function(unit) return unit == "nameplate1" end
  fire("UNIT_HEALTH", "nameplate1"); fire("UNIT_HEALTH", "nameplate1"); settle()
  check("hits: no UNIT_DIED: seen dead on a nameplate counts once", w.nk == 5)
  w.nk, w.k["Gankz Bloodfang"].x = 2, 2 -- back to where the checks below expect
  units.pettarget = nil
  GetTime, UnitIsDead = savedGT, savedDead
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H2")
  check("hits: an unseen player is named by GUID lookup", w.k["Zapz"] and w.k["Zapz"].c == "MAGE")
  check("hits: the first hit stamps hv at once (the profile goes out)", PerpetuaCharDB.hits.flushed == clock)
  clock = clock + 60
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H1")
  check("hits: within 15 minutes the stamp doesn't move", PerpetuaCharDB.hits.flushed == clock - 60 and PerpetuaCharDB.hits.dirty)
  clock = clock + 15 * 60
  H.flush()
  check("hits: after 15 minutes the stamp moves", PerpetuaCharDB.hits.flushed == clock and not PerpetuaCharDB.hits.dirty)

  INSTANCE = "pvp"
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H1")
  check("hits: battlegrounds don't count (open world only)", PerpetuaCharDB.hits.bg == nil and w.nk == 4)
  INSTANCE = "arena"
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H1")
  check("hits: arenas don't count either", w.nk == 4)
  PerpetuaCharDB.hits.dirty = true -- a kill from just before the queue popped
  clock = clock + 20 * 60
  H.flush()
  check("hits: nothing is flushed inside a battleground", PerpetuaCharDB.hits.dirty == true)
  INSTANCE = "party"
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H1")
  check("hits: dungeons don't count", w.nk == 4)
  INSTANCE = nil

  -- Deaths: recap names the killer.
  C_DeathRecap = { GetRecapLink = function() return RECAP_LINK end, GetRecapEvents = function() return RECAP end }
  RECAP_LINK, RECAP = "|Hdeath:7|h[Death]|h", { { sourceGUID = "Player-1-H1", sourceName = "Gankz", timestamp = time() } }
  TIMERS = {}
  fire("PLAYER_DEAD")
  for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
  check("hits: death recap names the killer", w.nd == 1 and w.d["Gankz Bloodfang"] and w.d["Gankz Bloodfang"].x == 1, ns.lastDeath and ns.lastDeath.why)
  fire("PLAYER_DEAD")
  for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
  for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
  check("hits: the same recap isn't blamed twice", w.nd == 1, ns.lastDeath and ns.lastDeath.why)
  RECAP_LINK, RECAP = "|Hdeath:8|h[Death]|h", { { sourceGUID = "Creature-0-1", sourceName = "Defias Pillager", timestamp = time() } }
  fire("PLAYER_DEAD")
  for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
  check("hits: a death to a mob isn't a PvP death", w.nd == 1)
  -- Recap unreadable: the one enemy targeting us gets it.
  RECAP_LINK, RECAP = "|Hdeath:9|h[Death]|h", nil
  TARGETING = true
  fire("PLAYER_DEAD")
  for _, t in ipairs(TIMERS) do pcall(t) end TIMERS = {}
  check("hits: unreadable recap falls back to the one enemy targeting us", w.nd == 2 and w.d["Gankz Bloodfang"].x == 2, ns.lastDeath and ns.lastDeath.why)
  TARGETING = false

  local prof = ns.hitsForProfile()
  check("hits: profile carries top lists and totals per mode", prof and prof.w and prof.w.k[1].n == "Gankz Bloodfang" and prof.w.nk == 4 and prof.w.nd == 2 and prof.b == nil)
  if ns.me() and ns.me().profile then ns.me().profile.gear = {} end
  ns.refreshSelf(true)
  local me = ns.me()
  -- (an earlier check gave this character gear the mock client can't read back; the naked-profile guard would skip the refresh)
  check("hits: refresh puts hits and hv in the saved profile", me and me.profile.hits and me.profile.hv == PerpetuaCharDB.hits.flushed)
  local pv = me.pv
  fire("PARTY_KILL", "Player-1-AAA", "Player-1-H2") -- within 15 min of the last stamp: hv stays
  ns.refreshSelf(true)
  local sentNk = PerpetuaCharDB.hits.sent and PerpetuaCharDB.hits.sent.w.nk
  check("hits: a new kill alone doesn't change the profile version", ns.me().pv == pv and ns.hitsForProfile().w.nk == 5)
  check("hits: between flushes the profile keeps the last flush's hits (same version = same hits everywhere)",
    sentNk and sentNk < 5 and ns.me().profile.hits.w.nk == sentNk, sentNk)
  clock = clock + 16 * 60
  H.flush()
  ns.refreshSelf(true)
  check("hits: the next flush moves the version and sends the new hits", ns.me().pv ~= pv and ns.me().profile.hits.w.nk == 5
    and ns.me().profile.hv == PerpetuaCharDB.hits.flushed)
  local saved = PerpetuaCharDB.hits.sent
  PerpetuaCharDB.hits.sent = nil -- saved by 2.20, which kept no snapshot
  check("hits: an older save starts its snapshot from now", ns.hitsForSend() and ns.hitsForSend().w.nk == 5)
  PerpetuaCharDB.hits.sent = saved
  ns.selected = ns.selfName
  ns.showTab("Character")
  local found, link = false, false
  for _, l in ipairs(ns.uiForTest.char.canvas.lines) do
    if l:IsShown() and strip(l.fs._text):find("HIT LIST") then found = true end
    if l:IsShown() and strip(l.fs._text):find("See your hit list", 1, true) then link = l end
  end
  check("hits: Character page shows the totals and a link, not the lists", found and link and strip(PerpetuaFrame.status._text) == "")
  link.onClick()
  check("hits: the link opens the Hit List tab", ns.currentTabForTest() == "Hit List")
  PRINTED = {}
  SlashCmdList.PERPETUA("hits")
  check("hits: /ppta hits prints the totals and the last death", (PRINTED[1] or ""):find("Open world 5 killing blows, 2 deaths", 1, true) and table.concat(PRINTED, " "):find("last death", 1, true), PRINTED[1])
  -- Duels: the system message, counted only when it names us; guildmates count.
  units.focus = { guid = "Player-1-G1", n = "Soul", s = "Keeper", c = "PRIEST", l = 40, f = "Alliance", g = "Perpetua" }
  fire("CHAT_MSG_SYSTEM", "Damndionic has defeated Soul in a duel")
  local du = PerpetuaCharDB.hits.duel
  check("hits: a duel win counts, opponent named from the unit in sight", du.nk == 1 and du.k["Soul Keeper"] and du.k["Soul Keeper"].c == "PRIEST" and du.k["Soul Keeper"].g == "Perpetua")
  fire("CHAT_MSG_SYSTEM", "Soul Keeper has defeated Damndionic Dipndots in a duel")
  check("hits: a duel loss counts (full names in the message)", du.nd == 1 and du.d["Soul Keeper"] and du.d["Soul Keeper"].x == 1)
  fire("CHAT_MSG_SYSTEM", "Damndionic has fled from Soul in a duel")
  check("hits: fleeing a duel is a loss", du.nd == 2 and du.d["Soul Keeper"].x == 2)
  fire("CHAT_MSG_SYSTEM", "Soul has defeated Otherguy in a duel")
  check("hits: other people's duels nearby don't count", du.nk == 1 and du.nd == 2)
  units.focus = nil
  fire("DUEL_REQUESTED", "Brawlz-Ironfist")
  fire("CHAT_MSG_SYSTEM", "Brawlz Ironfist has fled from Damndionic in a duel")
  check("hits: the other side fleeing is our win; an unseen challenger is kept by name", du.nk == 2 and du.k["Brawlz Ironfist"])
  check("hits: duels don't touch the open-world totals", w.nk == 5 and w.nd == 2)
  prof = ns.hitsForProfile()
  check("hits: profile carries duels as du", prof.du and prof.du.nk == 2 and prof.du.nd == 2 and prof.du.d[1].n == "Soul Keeper")
  -- Hit List tab: a guildmate's hits survive the summary, the ledger lists both, a click shows theirs, Most wanted adds up.
  local mateHits = { w = { nk = 9, nd = 1, k = { { n = "Gankz Bloodfang", x = 6, c = "ROGUE", l = 60 } }, d = { { n = "Gankz Bloodfang", x = 1, c = "ROGUE" } } },
    b = { nk = 50, nd = 0, k = {}, d = {} } }
  local sum = ns.summarize({ char = { name = "Aldric", classFile = "WARRIOR" }, hits = mateHits })
  check("hits: the guildmate summary keeps open world, drops battlegrounds", sum.hits and sum.hits.w.nk == 9 and sum.hits.b == nil and sum.hc == 1)
  ns.players()["Aldric Vane"] = { profile = sum, class = "WARRIOR", pt = clock }
  local legacy = { char = { name = "Mira" }, hits = mateHits }
  ns.players()["Mira Old"] = { profile = { summary = true, char = { name = "Mira" } }, pz = ns.pack(legacy), class = "MAGE", pt = clock }
  ns.compactPlayers()
  check("hits: old summaries get the hit list from the packed profile once", ns.players()["Mira Old"].profile.hits and ns.players()["Mira Old"].profile.hits.w.nk == 9)
  ns.players()["Mira Old"] = nil
  ns.showTab("Hit List")
  local function hlText()
    local out = {}
    for _, l in ipairs(ns.uiForTest.hl.canvas.lines) do if l:IsShown() then out[#out + 1] = strip(l.fs._text) .. " | " .. strip(l.right._text or "") end end
    return table.concat(out, "\n")
  end
  local t = hlText()
  check("hits: Hit List ledger ranks guildmates by killing blows, you get your own list", t:find("Aldric Vane  90% | 9 - 1\n  Damndionic Dipndots  71%", 1, true) and t:find("YOUR HIT LIST", 1, true) and strip(PerpetuaFrame.status._text) == "", t)
  local aldric
  for _, l in ipairs(ns.uiForTest.hl.canvas.lines) do if l:IsShown() and strip(l.fs._text):find("Aldric Vane", 1, true) and l.onClick then aldric = l end end
  aldric.onClick()
  t = hlText()
  check("hits: clicking a guildmate shows their hit list, with nemesis and feud", t:find("ALDRIC'S HIT LIST", 1, true) and t:find("Nemesis", 1, true) and t:find("Blood feud", 1, true), t)
  ns.uiForTest.hl.modes.wanted:GetScript("OnClick")()
  t = hlText()
  check("hits: Most wanted adds up everyone's killed-by lists", t:find("MOST WANTED", 1, true) and t:find("Gankz Bloodfang", 1, true) and t:find("Answered", 1, true), t)
  ns.uiForTest.hl.modes.du:GetScript("OnClick")()
  t = hlText()
  check("hits: Duels view shows the duel ladder", t:find("DUEL LADDER", 1, true) and strip(PerpetuaFrame.status._text) == "", t)
  ns.uiForTest.hl.mode, ns.uiForTest.hl.who = "w", nil
  ns.players()["Aldric Vane"] = nil
  PRINTED = {}
  SlashCmdList.PERPETUA("hits")
  check("hits: /ppta hits prints duels", (PRINTED[1] or ""):find("Duels 2 wins, 2 losses", 1, true) and table.concat(PRINTED, " "):find("beat Brawlz Ironfist", 1, true), PRINTED[1] .. " | " .. tostring(PRINTED[2]))
  PRINTED = {}
  UnitExists, UnitIsPlayer, UnitIsEnemy, UnitIsUnit, UnitName, UnitGUID, UnitClass, UnitLevel, UnitFactionGroup, GetGuildInfo, GetServerTime = unpack(saved)
  C_DeathRecap = nil
end


-- Hit book (HitBook.lua): everyone's hit lists passed along by anyone.
do
  ns.refreshSelf(true)
  local b = ns.hitbookEntries()
  local mine = b[ns.selfName]
  check("hitbook: your own entry is the last flush's snapshot", mine and mine.hv == PerpetuaCharDB.hits.flushed
    and ns.hitTotal(mine.h) == ns.hitTotal(PerpetuaCharDB.hits.sent), mine and mine.hv)
  local now = ns.now()
  local function entry(hv, nk, nd) return { hv = hv, c = "MAGE", h = { w = { k = {}, d = {}, nk = nk, nd = nd } } } end
  local d0 = ns.hitbookDigest()
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now - 100, 3, 1) } })
  check("hitbook: a passed-along entry goes in", b["Yan Far"] and b["Yan Far"].h.w.nk == 3 and b["Yan Far"].c == "MAGE")
  check("hitbook: the digest moves with the book", ns.hitbookDigest() ~= d0)
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now - 100, 2, 1) } })
  check("hitbook: same stamp with fewer hits doesn't replace", b["Yan Far"].h.w.nk == 3)
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now - 100, 5, 1) } })
  check("hitbook: same stamp with more hits replaces (2.20's live lists)", b["Yan Far"].h.w.nk == 5)
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now - 5000, 9, 9) } })
  check("hitbook: an older stamp doesn't replace", b["Yan Far"].h.w.nk == 5)
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now + 5000, 1, 0), ["Zed Other"] = entry(now + 5000, 1, 0) } })
  check("hitbook: stamps from the future are refused", b["Yan Far"].h.w.nk == 5 and b["Zed Other"] == nil)
  ns.hitbookMerge({ e = { [ns.selfName] = entry(now, 99, 0) } })
  check("hitbook: nobody else can write your entry", b[ns.selfName].h.w.nk ~= 99)
  ns.hitbookMerge({ e = { ["Yan Far"] = entry(now - 50, 6, 2) } })
  check("hitbook: a newer stamp replaces even with the same counts shape", b["Yan Far"].h.w.nk == 6)

  -- The same thing arriving over guild sync as part B, in chunks.
  local s = ns.pack({ t = now, e = { ["Kel Distant"] = entry(now - 10, 7, 3) } })
  local n = math.ceil(#s / 200)
  for i = 1, n do
    ns.onAddonMessage("PERPETUA", table.concat({ "D", "B", "digest1", i, n, s:sub((i - 1) * 200 + 1, i * 200) }, "\t"), "GUILD", "Some-Body")
  end
  check("hitbook: a book sent over guild sync is merged", b["Kel Distant"] and b["Kel Distant"].h.w.nk == 7)
  local h = ns.hitsOf("Kel Distant")
  check("hitbook: hitsOf reads someone you've never synced with", h and h.w.nd == 3)
  local digestA = ns.hitbookDigest()
  b["Kel Distant"] = nil
  ns.hitbookMerge({ e = { ["Kel Distant"] = entry(now - 10, 7, 3) } })
  check("hitbook: same entries, same digest", ns.hitbookDigest() == digestA)

  -- A guildmate's profile feeds the book.
  ns.hitbookFromProfile("Pat Direct", { hv = now - 20, char = { classFile = "ROGUE" }, hits = { w = { k = {}, d = {}, nk = 2, nd = 0 } } })
  check("hitbook: a received profile's hits go in the book", b["Pat Direct"] and b["Pat Direct"].c == "ROGUE")

  -- Required version.
  PerpetuaDB.required = nil
  ns.onAddonMessage("PERPETUA", table.concat({ "H", "-", "-", "2.21.0", "-", "-", "9.9.9", "-" }, "\t"), "GUILD", "Rando-Guy")
  check("required: a non-officer's required version is ignored", PerpetuaDB.required == nil)
  ns.noteRequired("1.0.0")
  check("required: an older required version does nothing", PerpetuaDB.required == nil)
  ns.noteRequired("9.0.0")
  check("required: a newer required version shows the update popup", PerpetuaDB.required == "9.0.0" and PerpetuaDialog and PerpetuaDialog:IsShown()
    and (PerpetuaDialog.body._text or ""):find("9.0.0", 1, true))
  PerpetuaDialog:Hide()
  PerpetuaDB.required = "1.0.0"
  ns.showRequiredForTest()
  check("required: once you're up to date it clears", PerpetuaDB.required == nil)
  PRINTED = {}

  -- Shit List (ShitList.lua): officers mark enemies; guild sync part S; tooltip, group finder, right-click menus.
  do
    local SL = ns.shitlistForTest
    local n1, w1 = ns.parseShitlistInput("Gankus Maximus - camps the flight path")
    check("shitlist: input splits name and reason", n1 == "Gankus Maximus" and w1 == "camps the flight path", n1 .. "|" .. tostring(w1))
    local n2, w2 = ns.parseShitlistInput("gankus-maximus corpse camps")
    check("shitlist: no separator takes the first two words", n2 == "gankus maximus" and w2 == "corpse camps", n2 .. "|" .. tostring(w2))
    check("shitlist: GM can edit", ns.canEditShitlist())
    local ok = ns.shitlistAdd("gankus maximus", "camps the flight path")
    local e = ns.shitlistEntry("Gankus-Maximus")
    check("shitlist: added, tidied, found in any form", ok and e and e.n == "Gankus Maximus" and e.r == "camps the flight path" and e.by == ns.selfName)
    local v1 = ns.shitlistVersion()
    check("shitlist: has a version once it has a change", v1 ~= nil)
    check("shitlist: can't add yourself", not ns.shitlistAdd(ns.selfName, "x"))
    ns.shitlistAdd("Rude Dude", nil)
    check("shitlist: every change moves the version", tonumber(ns.shitlistVersion()) > tonumber(v1))
    local v2 = ns.shitlistVersion()
    ns.shitlistRemove("rude dude")
    check("shitlist: removed", ns.shitlistEntry("Rude Dude") == nil and tonumber(ns.shitlistVersion()) > tonumber(v2))

    local function send(from, data, version)
      local s = ns.pack(data)
      local n = math.ceil(#s / 200)
      for i = 1, n do ns.onAddonMessage("PERPETUA", table.concat({ "D", "S", version, i, n, s:sub((i - 1) * 200 + 1, i * 200) }, "\t"), "GUILD", from) end
    end
    local later = tonumber(ns.shitlistVersion()) + 5
    local fake = { t = later, list = { x = { n = "Fake Entry", r = "lies" } } }
    send("Soulphia-Lightbubble", fake, tostring(later))
    check("shitlist: a member's list is refused", ns.shitlistEntry("Fake Entry") == nil and ns.shitlistEntry("Gankus Maximus") ~= nil)
    send("Mista-Dworf", { t = later, list = { a = { n = "Gankus Maximus", r = "camps the flight path", by = "Mista Dworf", at = later }, b = { n = "New Guy", r = "|cffff0000red|r" } } }, tostring(later))
    check("shitlist: an officer's newer list replaces ours", ns.shitlistEntry("New Guy") ~= nil and ns.shitlistVersion() == tostring(later))
    send("Mista-Dworf", { t = later - 100, list = {} }, tostring(later - 100))
    check("shitlist: an older list is refused", ns.shitlistEntry("New Guy") ~= nil)
    send("Mista-Dworf", { t = ns.now() + 99999, list = {} }, "future")
    check("shitlist: a list from the future is refused", ns.shitlistEntry("New Guy") ~= nil)

    -- Right-click menus.
    MENUS = {}
    local root = { items = {} }
    function root:CreateDivider() self.items[#self.items + 1] = { divider = true } end
    function root:CreateTitle(t) self.items[#self.items + 1] = { title = t } end
    function root:CreateButton(t, f) local c = { text = t, fn = f }; self.items[#self.items + 1] = c; return c end
    SL.addToMenu(nil, root, { name = "Somebody", surname = "Else" })
    local add
    for _, it in ipairs(root.items) do if it.text and it.text:find("Add to the Shit List", 1, true) then add = it end end
    check("shitlist: officers get Add on a stranger's menu", add ~= nil)
    add.fn()
    check("shitlist: Add from a menu names them and only asks why", PerpetuaDialog:IsShown() and (PerpetuaDialog.body._text or ""):find("Somebody Else", 1, true)
      and (PerpetuaDialog.edit:GetText() or "") == "")
    PerpetuaDialog.edit:SetText("ninja looted")
    PerpetuaDialog.ok:Click()
    check("shitlist: the dialog adds them with the reason", ns.shitlistEntry("Somebody Else") and ns.shitlistEntry("Somebody Else").r == "ninja looted")
    root.items = {}
    SL.addToMenu(nil, root, { name = "Somebody", surname = "Else" })
    local title, remove
    for _, it in ipairs(root.items) do
      if it.title and it.title:find("ninja looted", 1, true) then title = it end
      if it.text and it.text:find("Take off", 1, true) then remove = it end
    end
    check("shitlist: a listed player's menu shows the reason and Remove", title ~= nil and remove ~= nil)
    root.items = {}
    SL.addToMenu(nil, root, { name = "Damndionic", surname = "Dipndots" })
    check("shitlist: nothing on your own menu", #root.items == 0)
    local oldExists, oldIsPlayer2, oldName2 = UnitExists, UnitIsPlayer, UnitName
    UnitExists = function() return true end
    UnitName = function() return "Hogger" end
    UnitIsPlayer = function() return false end
    SL.addToMenu(nil, root, { unit = "target", name = "Hogger" })
    check("shitlist: nothing on an NPC's menu", #root.items == 0)
    UnitIsPlayer = function() return true end
    SL.addToMenu(nil, root, { unit = "target", name = "Gankus", surname = "Minimus" })
    check("shitlist: a targeted player still gets the menu", #root.items > 0)
    root.items = {}
    UnitExists, UnitIsPlayer, UnitName = oldExists, oldIsPlayer2, oldName2

    -- Tooltip.
    local lines = {}
    local tip = GameTooltip
    local oldGetUnit, oldAdd, oldName, oldIsPlayer, oldShow, oldNum = tip.GetUnit, tip.AddLine, UnitName, UnitIsPlayer, tip.Show, tip.NumLines
    tip.GetUnit = function() return "Gankus", "mouseover" end
    tip.AddLine = function(_, t) lines[#lines + 1] = t end
    tip.NumLines = function() return #lines end
    tip.Show = function() end
    UnitIsPlayer = function() return true end
    UnitName = function(u) if u == "mouseover" then return "Gankus", "Maximus" end return "Damndionic", "Dipndots" end
    SL.onUnitTooltip(tip)
    local joined = table.concat(lines, "\n")
    check("shitlist: tooltip shows the banner and reason", joined:find("SHIT LIST", 1, true) and joined:find("camps the flight path", 1, true), joined)
    lines = {}
    UnitName = function(u) if u == "mouseover" then return "Nice", "Person" end return "Damndionic", "Dipndots" end
    SL.onUnitTooltip(tip)
    check("shitlist: tooltip untouched for others", #lines == 0)
    tip.GetUnit, tip.AddLine, UnitName, UnitIsPlayer, tip.Show, tip.NumLines = oldGetUnit, oldAdd, oldName, oldIsPlayer, oldShow, oldNum

    -- Group finder rows.
    C_LFGList = {
      GetSearchResultInfo = function(id) return { leaderName = id == 1 and "Leader Guy" or "Clean Lead", numMembers = 2 } end,
      GetSearchResultPlayerInfo = function(id, i) return { name = (id == 1 and i == 2) and "New Guy" or "Okay Member" } end,
    }
    local row = CreateFrame("Button")
    row.resultID = 1
    SL.markRow(row)
    check("shitlist: a group with a listed member is marked", row.perpetuaFlag and row.perpetuaFlag.label:IsShown())
    row.resultID = 2
    SL.markRow(row)
    check("shitlist: the mark goes when the row is reused for a clean group", not row.perpetuaFlag.label:IsShown())
    local flagged = SL.flaggedIn(1)
    check("shitlist: the group's warning names who", #flagged == 1 and flagged[1].n == "New Guy")

    -- The page and the slash command.
    ns.showShitList()
    check("shitlist: the Hit List opens on the Shit List view", ns.currentTabForTest() == "Hit List")
    SlashCmdList.PERPETUA("shitlist add Typed Name - Mixed Case Reason")
    local te = ns.shitlistEntry("typed name")
    check("shitlist: slash add keeps the case typed", te and te.n == "Typed Name" and te.r == "Mixed Case Reason", te and (te.n .. "|" .. tostring(te.r)))
    SlashCmdList.PERPETUA("shitlist remove Typed Name")
    check("shitlist: slash remove", ns.shitlistEntry("typed name") == nil)

    -- Members' own adds (2.24, part M): anyone adds, only the member sends their adds, officers fold them in.
    local function sendM(from, data, version)
      local s = ns.pack(data)
      local n = math.ceil(#s / 200)
      for i = 1, n do ns.onAddonMessage("PERPETUA", table.concat({ "D", "M", version, i, n, s:sub((i - 1) * 200 + 1, i * 200) }, "\t"), "GUILD", from) end
    end
    local now = ns.now()
    local vOff = tonumber(ns.shitlistVersion())
    sendM("Soulphia-Lightbubble", { t = now, list = { x = { n = "Mean Mage", r = "trained mobs on us", at = now, by = "Mista Dworf" } } }, tostring(now))
    local me1 = ns.shitlistEntry("Mean Mage")
    check("shitlist: a member's add shows, credited to the sender", me1 and me1.by == "Soulphia Lightbubble" and me1.r == "trained mobs on us", me1 and me1.by)
    check("shitlist: an officer folds it into the official list", ns.shitlistPayload().list["mean mage"] and ns.shitlistPayload().list["mean mage"].m == 1
      and tonumber(ns.shitlistVersion()) > vOff)
    sendM("Soulphia-Lightbubble", { t = now - 50, list = {} }, tostring(now - 50))
    check("shitlist: an older member list is ignored", ns.shitlistEntry("Mean Mage") ~= nil)
    sendM("Soulphia-Lightbubble", { t = now + 1, list = {} }, tostring(now + 1))
    check("shitlist: the member takes it back off", ns.shitlistEntry("Mean Mage") == nil and ns.shitlistPayload().list["mean mage"] == nil)
    sendM("Soulphia-Lightbubble", { t = now + 2, list = { x = { n = "Mean Mage", r = "again", at = now + 2 } } }, tostring(now + 2))
    check("shitlist: the officer can take a member's add off", ns.canRemoveShitlist(ns.shitlistEntry("Mean Mage")) and ns.shitlistRemove("Mean Mage"))
    sendM("Soulphia-Lightbubble", { t = now + 3, list = { x = { n = "Mean Mage", r = "again!", at = now + 3 } } }, tostring(now + 3))
    check("shitlist: an officer's removal sticks against the member's list", ns.shitlistEntry("Mean Mage") == nil and ns.shitlistPayload().removed["mean mage"] ~= nil)
    ns.shitlistAdd("Mean Mage", "officer says so")
    check("shitlist: an officer can put a removed name back", ns.shitlistEntry("Mean Mage") and ns.shitlistPayload().removed["mean mage"] == nil)
    ns.shitlistRemove("Mean Mage")

    -- As a plain member.
    local realOfficer = ns.isOfficer
    ns.isOfficer = function(n) return n ~= ns.selfName and realOfficer(n) end
    check("shitlist: a member can't edit the official list", not ns.canEditShitlist())
    local vOff2 = ns.shitlistVersion()
    local okM, errM = ns.shitlistAdd("Bad Rogue", "ninja'd the chest")
    local br = ns.shitlistEntry("Bad Rogue")
    check("shitlist: a member can add", okM and br and br.m == 1 and br.by == ns.selfName, tostring(errM))
    check("shitlist: a member's add moves their own version, not the official one", ns.shitlistMemberVersion() ~= nil and ns.shitlistVersion() == vOff2)
    check("shitlist: the member's payload carries it", ns.shitlistMemberPayload().list["bad rogue"] ~= nil)
    check("shitlist: a member can't add a name an officer removed", not ns.shitlistAdd("Mean Mage", "x"))
    check("shitlist: a member can't take off someone else's name", not ns.canRemoveShitlist(ns.shitlistEntry("Gankus Maximus")) and not ns.shitlistRemove("Gankus Maximus"))
    check("shitlist: no double adds", not ns.shitlistAdd("Gankus Maximus", "x"))
    root.items = {}
    SL.addToMenu(nil, root, { name = "Gankus", surname = "Maximus" })
    local rm
    for _, it in ipairs(root.items) do if it.text and it.text:find("Take off", 1, true) then rm = it end end
    check("shitlist: no Remove on someone else's name for a member", rm == nil)
    root.items = {}
    SL.addToMenu(nil, root, { name = "Random", surname = "Stranger" })
    local addM
    for _, it in ipairs(root.items) do if it.text and it.text:find("Add to the Shit List", 1, true) then addM = it end end
    check("shitlist: members get Add on a stranger's menu", addM ~= nil)
    check("shitlist: a member can take off their own", ns.canRemoveShitlist(br) and ns.shitlistRemove("Bad Rogue") and ns.shitlistEntry("Bad Rogue") == nil)
    ns.showShitList()
    ns.isOfficer = realOfficer
    PRINTED = {}
  end
end

-- Dark mode: the palette swaps in place, the setting saves, the slash command toggles it.
do
  local T = ns.T
  local navy = T.C.navy
  local before = navy[1]
  PerpetuaDB.dark = nil
  T.applyDark()
  check("dark: off leaves navy alone", T.C.navy[1] == before)
  SlashCmdList.PERPETUA("dark")
  check("dark: /ppta dark turns it on", PerpetuaDB.dark == true and T.dark())
  T.applyDark()
  check("dark: applyDark swaps navy in the same table", T.C.navy == navy and navy[1] == T.DARK.navy[1] and T.C.midnight[1] == T.DARK.midnight[1])
  check("dark: gold turns brass, hex follows", T.C.gold[1] == T.DARK.gold[1] and T.HEX.gold == "9e8233" and T.HEX.danger == T.DARK_HEX.danger, T.HEX.gold)
  local savedRCC = RAID_CLASS_COLORS
  RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" } }
  check("dark: class colours dimmed", ns.classColor("SHAMAN") == "408cdb" and ns.classColor("WARRIOR") == "aa855e"
    and math.abs(ns.classRGB("WARRIOR")[1] - 0.78 * T.CLASS_DIM) < 1e-6, ns.classColor("SHAMAN") .. " " .. ns.classColor("WARRIOR"))
  RAID_CLASS_COLORS = savedRCC
  local sw = PerpetuaFrame and PerpetuaFrame.darkSwitch
  check("dark: header switch follows the setting", sw == nil or sw.on == true, tostring(sw and sw.on))
  SlashCmdList.PERPETUA("dark off")
  check("dark: /ppta dark off saves off", PerpetuaDB.dark == nil and not T.dark())
  check("dark: header switch turns off", sw == nil or sw.on == false)
  PRINTED = {}
end

-- Recipe reagents in the Professions page's tooltips (2.26).
do
  local savedTS, savedItem, savedEnum = C_TradeSkillUI, C_Item, Enum
  Enum = Enum or {}
  local savedCRT = Enum.CraftingReagentType
  Enum.CraftingReagentType = { Basic = 0, Optional = 1 }
  C_TradeSkillUI = { GetRecipeSchematic = function(id)
    if id ~= 3839 then return nil end
    return { reagentSlotSchematics = {
      { required = true, reagentType = 0, quantityRequired = 3, reagents = { { itemID = 2589 } } },
      { required = true, reagentType = 0, quantityRequired = 1, reagents = { { itemID = 2320 } } },
      { required = false, reagentType = 1, quantityRequired = 1, reagents = { { itemID = 9999 } } },
    } }
  end }
  local requested = {}
  C_Item = setmetatable({
    GetItemNameByID = function(id) return id == 2589 and "Linen Cloth" or nil end,
    RequestLoadItemDataByID = function(id) requested[id] = true end,
    GetItemCount = function(id) return id == 2589 and 5 or 0 end,
  }, { __index = savedItem })
  local list = ns.recipeReagents(3839)
  check("reagents: basic required slots only, with need and have", list and #list == 2 and list[1].name == "Linen Cloth"
    and list[1].need == 3 and list[1].have == 5 and list[2].need == 1 and list[2].have == 0)
  check("reagents: an uncached name is requested", list and list[2].name == nil and requested[2320])
  check("reagents: no schematic gives nil", ns.recipeReagents(1) == nil)
  local tip, lines = {}, {}
  tip.AddLine = function(_, t) lines[#lines + 1] = t end
  tip.AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " | " .. r end
  local loading = ns.addReagentLines(tip, 3839)
  local joined = table.concat(lines, "\n")
  check("reagents: tooltip lists them with have/need", joined:find("Reagents", 1, true) and joined:find("Linen Cloth | 5/3", 1, true)
    and joined:find("… | 0/1", 1, true), joined)
  check("reagents: says a name is still loading", loading == true)
  C_TradeSkillUI, C_Item = savedTS, savedItem
  Enum.CraftingReagentType = savedCRT
  if savedEnum == nil then Enum = nil end
end

-- ---------- pre-raid BiS (PreRaid.lua) ----------
do
  local T = ns.preRaidForTest
  local wasName, wasClass = UnitName, UnitClass -- an earlier block can leave these unset
  UnitName = function() return "Damndionic", "Dipndots" end
  UnitClass = function() return "Warlock", "WARLOCK" end
  T.reset() -- the mock player is Damndionic, a Warlock: the Affliction lists are theirs
  local blade = "|cff0070dd|Hitem:22383::::::::60:::::|h[Sageblade]|h|r" -- Pre-Raid BiS #1 for Damndionic and Zeecho
  local f = ns.preRaidFor(blade)
  check("pre-raid: Sageblade is on two lists, yours first", f and #f == 2 and f[1].mine and f[1].list.who == "Damndionic"
    and f[2].list.who == "Zeecho" and not f[2].mine)
  local iron = ns.preRaidFor("|cff0070dd|Hitem:11815::::::::60:::::|h[Hand of Justice]|h|r")
  check("pre-raid: someone else's item names them with its rank, not you", iron and #iron == 1 and iron[1].list.who == "Tygrez"
    and iron[1].r == 3 and iron[1].rr == 3 and iron[1].rb == 4 and not iron[1].mine)
  check("pre-raid: a roll for it names them", T.rollText(iron):find("Tygrez", 1, true) and T.rollText(iron):find("#3", 1, true))
  check("pre-raid: a roll for yours says so", T.rollText(f):find("Your pre-raid BiS", 1, true) and T.rollText(f):find("Weapon", 1, true))
  -- A random-suffix entry (the wowtbc.gg lists have none today, but the generator writes them when they do).
  ns.PRERAID.items[8215] = { { l = 3, slot = "Back", r = 4, of = 4, name = "Wild Leather Cloak of Healing" } }
  check("pre-raid: the listed suffix counts", ns.preRaidFor("|cff1eff00|Hitem:8215::::::::60:::::|h[Wild Leather Cloak of Healing]|h|r") ~= nil)
  check("pre-raid: another suffix doesn't", ns.preRaidFor("|cff1eff00|Hitem:8215::::::::60:::::|h[Wild Leather Cloak of the Owl]|h|r") == nil)
  ns.PRERAID.items[8215] = nil
  check("pre-raid: an item on no list", ns.preRaidFor("|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r") == nil)
  local tip, lines = {}, {}
  tip.GetItem = function() return "Sageblade", blade end
  tip.AddLine = function(_, t) lines[#lines + 1] = t end
  tip.AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " | " .. r end
  tip.Show = function() end
  local savedGT = GameTooltip
  GameTooltip = tip
  T.tooltip(tip)
  local joined = table.concat(lines, "\n")
  check("pre-raid: tooltip says it's on the list, you then Zeecho", joined:find("On pre-raid BiS list", 1, true)
    and joined:find("You", 1, true) and joined:find("Zeecho", 1, true) and select(2, joined:gsub("Weapon  BiS #1 of 4", "")) == 2, joined)
  -- On both of someone's lists: both ranks.
  local hoj, hl = "|cff0070dd|Hitem:11815::::::::60:::::|h[Hand of Justice]|h|r", {}
  local tip3 = { GetItem = function() return "Hand of Justice", hoj end, Show = function() end,
    AddLine = function(_, t) hl[#hl + 1] = t end, AddDoubleLine = function(_, l, r) hl[#hl + 1] = l .. " | " .. r end }
  GameTooltip = tip3; T.tooltip(tip3); GameTooltip = tip
  check("pre-raid: an item on both lists shows both ranks", table.concat(hl, "\n"):find("Trinket  #3 · BiS #4", 1, true), table.concat(hl, "\n"))
  -- A roll frame gets the line; one for an item on no list hides it again.
  local fs = { shown = false }
  function fs:SetText(t) self.text = t end
  function fs:Show() self.shown = true end
  function fs:Hide() self.shown = false end
  local frame = { rollID = 7, perpetuaBiS = fs }
  local savedLink = GetLootRollItemLink
  GetLootRollItemLink = function(id) return id == 7 and blade or "|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r" end
  T.updateRoll(frame)
  check("pre-raid: roll frame shows your line", fs.shown and fs.text:find("Your pre-raid BiS", 1, true))
  frame.rollID = 8; T.updateRoll(frame)
  check("pre-raid: roll frame hides it for other items", not fs.shown)
  GetLootRollItemLink, GameTooltip = savedLink, savedGT
  -- Someone not in the five-stack sees nothing.
  UnitName = function() return "Gankus", "Maximus" end
  T.reset()
  check("pre-raid: nothing for players without a list", ns.preRaidFor(blade) == nil)
  -- Zeecho's druid alt isn't the Protection Paladin: shown, but not as "You".
  UnitName = function() return "Zeecho", "Elentari" end
  UnitClass = function() return "Druid", "DRUID" end
  T.reset()
  local alt = ns.preRaidFor(blade)
  check("pre-raid: a member's other-class alt sees the lists, none as theirs", alt and #alt == 2 and not alt[1].mine and not alt[2].mine)
  UnitName, UnitClass = wasName, wasClass
  T.reset()
end

-- ---------- gear page + shared ticks (PreRaid.lua, PreRaidUI.lua) ----------
do
  local T, U = ns.preRaidForTest, ns.preRaidUIForTest
  local wasName, wasClass, wasSend, wasInv = UnitName, UnitClass, ns.sendLine, GetInventoryItemLink
  local sent = {}
  ns.sendLine = function(f) sent[#sent + 1] = f end
  UnitName = function() return "Damndionic", "Dipndots" end
  UnitClass = function() return "Warlock", "WARLOCK" end
  T.reset()
  PerpetuaDB.gearTicks = nil
  local li = ns.gearOwnList()
  check("gear: the warlock's own list is the Affliction one", li and ns.PRERAID.lists[li].spec == "Affliction")
  -- Bits survive the trip.
  local picks = T.picks(li)
  ns.gearTicks(li).got = { [picks[1].key] = true, [picks[7].key] = true, [picks[#picks].key] = true }
  local enc = T.encode(li)
  local dec = T.decode(li, enc)
  local n = 0
  for _ in pairs(dec) do n = n + 1 end
  check("gear: ticks encode and decode", n == 3 and dec[picks[1].key] and dec[picks[7].key] and dec[picks[#picks].key], enc)
  check("gear: a list fits in one short line", #enc <= 16, #enc)
  -- A tick below another in its slot is covered, not needed.
  ns.gearTicks(li).got = { [picks[1].key] = true }
  local st = U.standing(li)
  check("gear: ticked #1 makes the rest of the slot covered", st[1].owned and st[2].covered and st[4].covered)
  -- Rings take two.
  local ringA
  for i, x in ipairs(st) do if x.slot == "Finger" and x.r == 1 then ringA = i end end
  ns.gearTicks(li).got = { [st[ringA].key] = true }
  st = U.standing(li)
  check("gear: one ring ticked leaves the others open", st[ringA + 1].needed and st[ringA + 2].needed)
  ns.gearTicks(li).got = { [st[ringA].key] = true, [st[ringA + 1].key] = true }
  st = U.standing(li)
  check("gear: two rings ticked cover the rest", st[ringA + 2].covered and st[ringA + 3].covered and st[ringA + 2].slot == "Finger")
  -- Ticking sends after a moment, and an untick isn't undone by the bag scan.
  ns.gearTicks(li).got = {}; ns.gearTicks(li).t = 0
  TIMERS = {}
  ns.setGearTick(picks[1].key, true)
  check("gear: ticking stamps the list", ns.gearTicks(li).got[picks[1].key] and ns.gearTicks(li).t > 0)
  GetInventoryItemLink = function(_, slot) return slot == 1 and ("|cff0070dd|Hitem:" .. picks[1].p.id .. "::::::::60:::::|h[Worn Item]|h|r") or nil end
  ns.setGearTick(picks[1].key, false)
  T.scan()
  check("gear: an untick sticks through the bag scan", not ns.gearTicks(li).got[picks[1].key])
  ns.gearTicks(li).off = {}
  T.scan()
  check("gear: worn gear ticks itself", ns.gearTicks(li).got[picks[1].key])
  GetInventoryItemLink = wasInv
  -- Lines from others: from a member, newer only, same version; strangers ignored.
  local zl = 1
  local zp = T.picks(zl)
  ns.gearTicks(zl).got, ns.gearTicks(zl).t = {}, 0
  ns.gearTicks(li).got = { [zp[1].key] = true } -- (warlock list, unrelated key) keep own list simple
  local function line(from, f) ns.onGearMessage(f, from) end
  local bits = "w" -- 110000: first two picks
  line("Gankus Maximus", { "G", ns.PRERAID.version, zl, 500, bits })
  check("gear: a stranger's line is ignored", ns.gearTicks(zl).t == 0)
  line("Zeecho Valancius", { "G", "oldver", zl, 500, bits })
  check("gear: another version's line is ignored", ns.gearTicks(zl).t == 0)
  line("Zeecho Valancius", { "G", ns.PRERAID.version, zl, 500, bits })
  check("gear: a member's line is taken", ns.gearTicks(zl).t == 500 and ns.gearTicks(zl).got[zp[1].key] and ns.gearTicks(zl).got[zp[2].key] and not ns.gearTicks(zl).got[zp[3].key])
  line("Soul Soulphia", { "G", ns.PRERAID.version, zl, 400, "" })
  check("gear: an older copy doesn't replace it", ns.gearTicks(zl).t == 500 and ns.gearTicks(zl).got[zp[1].key])
  -- "What I have": answer with the lists we have newer.
  sent, TIMERS = {}, {}
  line("Tygrez Bladeweaver", { "GA", ns.PRERAID.version, "0,0,0,0,0" })
  for _, f in ipairs(TIMERS) do f() end
  local lists = {}
  for _, f in ipairs(sent) do if f[1] == "G" then lists[f[3]] = true end end
  check("gear: an ask gets the newer lists back", lists[zl] and lists[li])
  -- Who has it: a check beside their name in tooltips and on roll frames.
  local carver = "|cff0070dd|Hitem:18396::::::::60:::::|h[Mind Carver]|h|r"
  ns.gearTicks(1).got = { ["Weapon:18396"] = true }
  local fc = ns.preRaidFor(carver)
  local z
  for _, x in ipairs(fc) do if x.list.who == "Zeecho" then z = x end end
  check("gear: Zeecho has the Mind Carver", z and z.has)
  local tl = {}
  local tip2 = { GetItem = function() return "Mind Carver", carver end, Show = function() end,
    AddLine = function(_, t) tl[#tl + 1] = t end, AddDoubleLine = function(_, l, r) tl[#tl + 1] = l .. " | " .. r end }
  local gt = GameTooltip; GameTooltip = tip2
  T.tooltip(tip2)
  GameTooltip = gt
  local tj = table.concat(tl, "\n")
  check("gear: tooltip checks Zeecho and says has it", tj:find("Zeecho|r |TInterface\\RaidFrame\\ReadyCheck%-Ready") and tj:find("has it", 1, true), tj)
  check("gear: roll line checks Zeecho", T.rollText({ z }):find("ReadyCheck", 1, true))
  ns.gearTicks(1).got = {}
  -- Ticks go over both lists: a BiS-only pick (Sageblade) travels too.
  ns.gearTicks(li).got = { ["Weapon:22383"] = true }
  check("gear: a Pre-Raid BiS-only pick survives the trip", T.decode(li, T.encode(li))["Weapon:22383"])
  -- The switch picks the list both views use; a tick counts on both.
  PerpetuaDB.gearKind = nil
  local realN = #U.standing(li)
  local sawReal = false
  for _, x in ipairs(U.standing(li)) do if x.key == "Weapon:22383" then sawReal = true end end
  PerpetuaDB.gearKind = "bis"
  local bisSt, sawBis = U.standing(li), nil
  for _, x in ipairs(bisSt) do if x.key == "Weapon:22383" then sawBis = x end end
  check("gear: Sageblade is on the BiS list only, ticked there", not sawReal and sawBis and sawBis.owned and U.kind() == "bis" and #bisSt ~= realN)
  PerpetuaDB.gearKind = nil
  ns.gearTicks(li).got = {}
  -- The page draws both views without errors, and the dungeons rank.
  ns.showTab("Pre-raid")
  check("gear: the page opens for a member", ns.currentTabForTest() == "Pre-raid")
  check("gear: no error on the gear view", (PerpetuaFrame and true) and U.pr.gear.data and #U.pr.gear.data > 40)
  U.pr.kindB.bis:Click(); ns.refreshUI(true)
  check("gear: the BiS switch shows the BiS list", U.kind() == "bis" and #U.pr.gear.data == #U.standing(U.pr.list))
  PerpetuaDB.gearKind = nil; ns.refreshUI(true)
  U.pr.view = "dungeons"; ns.refreshUI(true)
  local d = U.dungeons()
  check("gear: dungeons ranked by value", #d > 5 and d[1].hr >= d[2].hr and d[1].hr > 0, d[1] and d[1].name)
  check("gear: the top dungeon's drops are listed", U.pr.drops.data and #U.pr.drops.data > 0)
  U.pr.view = "gear"
  -- Tygrez's second spec: the warlock only peeks at it; Tygrez sets it, and lists, tooltips and the wire follow.
  local tl4
  for i, l in ipairs(ns.PRERAID.lists) do if l.who == "Tygrez" then tl4 = i end end
  local defl = "|cff0070dd|Hitem:12602::::::::60:::::|h[Draconian Deflector]|h|r" -- his Protection list only
  local function hisEntry(link) for _, x in ipairs(ns.preRaidFor(link) or {}) do if x.list.who == "Tygrez" then return x end end end
  check("spec: no switch on a one-spec list", not U.pr.specB.main:IsShown() and U.pr.list == li)
  U.pr.list = tl4; ns.refreshUI(true)
  check("spec: Tygrez's list has it, on Fury", U.pr.specB.alt:IsShown() and U.pr.specB.main.selected and not U.pr.specB.alt.selected)
  local furyN = #U.pr.gear.data
  U.pr.specB.alt:Click(); ns.refreshUI(true)
  check("spec: someone else peeks without setting it", U.pr.specB.alt.selected and not ns.gearAlt(tl4) and #U.pr.gear.data ~= furyN)
  check("spec: a Protection item isn't his while he's Fury", hisEntry(defl) == nil)
  U.pr.list = li; ns.refreshUI(true); U.pr.list = tl4; ns.refreshUI(true)
  check("spec: the peek ends on leaving the list", U.pr.specB.main.selected)
  local wn, wc = UnitName, UnitClass
  UnitName = function() return "Tygrez", "Bladeweaver" end
  UnitClass = function() return "Warrior", "WARRIOR" end
  T.reset()
  ns.refreshUI(true); U.pr.specB.alt:Click(); ns.refreshUI(true)
  local he = hisEntry(defl)
  check("spec: Tygrez switches to Protection", ns.gearAlt(tl4) and U.pr.specB.alt.selected and he and he.mine and he.spec == "Protection")
  check("spec: the switch travels with the ticks", T.decode(tl4, T.encode(tl4))["@alt:1"])
  check("spec: a Fury item isn't his now", hisEntry("|cff0070dd|Hitem:11815::::::::60:::::|h[Hand of Justice]|h|r") == nil)
  U.pr.view = "dungeons"; ns.refreshUI(true)
  check("spec: on Dungeons for Tygrez", U.pr.specB.main:IsShown())
  U.pr.specB.main:Click(); ns.refreshUI(true)
  check("spec: and back to Fury", not ns.gearAlt(tl4) and hisEntry(defl) == nil)
  U.pr.view = "gear"; U.pr.list = li
  UnitName, UnitClass = wn, wc
  T.reset()
  -- Someone without a list doesn't get the page.
  UnitName = function() return "Gankus", "Maximus" end
  T.reset()
  ns.showTab("Pre-raid")
  check("gear: no page for players without a list", ns.currentTabForTest() == "Guild")
  UnitName, UnitClass, ns.sendLine = wasName, wasClass, wasSend
  PerpetuaDB.gearTicks = nil
  T.reset()
end

-- The redesign (ui-redesign branch): professions as icons, numbers, short raid titles, tonight's raid, the cog.
local savedUnitName, savedUnitClass = UnitName, UnitClass
-- An earlier block can leave these unset; the mock's own values.
UnitName = UnitName or function() return "Damndionic", "Dipndots" end
UnitClass = UnitClass or function() return "Warlock", "WARLOCK" end
local redesignOk, redesignErr = pcall(function()
  local p = { profs = { { n = "Alchemy", r = 300, p = 1 }, { n = "Herbalism", r = 275, p = 1 }, { n = "Cooking", r = 150, p = 0 } } }
  local icons = ns.professionsIcons(p)
  check("redesign: both primary professions fit as icon + skill", icons:find("Trade_Alchemy", 1, true) and icons:find("Trade_Herbalism", 1, true)
    and icons:find("300", 1, true) and icons:find("275", 1, true) and not icons:find("Cooking", 1, true), icons)
  local lines = ns.professionLines(p)
  check("redesign: tooltip lines list every profession, primary first", #lines == 3 and lines[1][2] == "Alchemy" and lines[3][2] == "Cooking" and lines[3][4] == false)
  check("redesign: weekday dropped from raid titles", ns.shortRaidTitle("Monday raid: Hyjal Summit") == "Hyjal Summit"
    and ns.shortRaidTitle("Wednesday: Onyxia's Lair") == "Onyxia's Lair" and ns.shortRaidTitle("Molten Core") == "Molten Core")
  check("redesign: number fonts exist", ns.T.fonts.num ~= nil and ns.T.fonts.statNum ~= nil)
  ns.showTab("Guild")
  local any
  for _, r in ipairs(ns.lastRosterRows or {}) do if r.info and r.info.profIcons ~= "" then any = r end end
  check("redesign: roster professions cell is the icons", any == nil or (any.cells[6] == any.info.profIcons and any.cells[6]:find("|T", 1, true)))
  local savedCal = ns.calendar
  local now = ns.now()
  ns.calendar = function() return { t = now, events = { { id = 7, t = now + 3600, dur = 150, title = "Monday raid: Hyjal Summit", size = 20,
    signups = {} } } } end
  local tr = ns.tonightRaid()
  check("redesign: tonight's raid found", tr and tr.e.id == 7 and tr.coming >= 0, tr and tr.e.id)
  ns.calendar = function() return { t = now, events = { { id = 8, t = now + 86400 * 2, dur = 150, title = "Later" } } } end
  check("redesign: no ribbon on other days", ns.tonightRaid() == nil)
  ns.calendar = function() return { t = now, events = {
    { id = 1, t = now + 3600, cancelled = 0, title = "A" }, { id = 2, t = now + 86400, cancelled = 1, title = "B" },
    { id = 3, t = now + 2 * 86400, cancelled = 0, title = "C" } } } end
  check("redesign: raids with cancelled = 0 count on the Calendar button", ns.upcomingRaids() == 2, ns.upcomingRaids())
  local savedSign = PerpetuaCharDB.signups
  PerpetuaCharDB.signups = { [1] = { s = "coming" } }
  local open = ns.unsignedRaids()
  check("redesign: unanswered raids skip answered and cancelled ones", #open == 1 and open[1].id == 3, #open)
  PerpetuaCharDB.signups = savedSign
  ns.calendar = savedCal
  local before = #MENUS
  ns.optionsMenu(PerpetuaFrame)
  local m = MENUS[#MENUS]
  local texts = {}
  for _, it in ipairs(m and m.items or {}) do texts[#texts + 1] = it.text or it.title or "" end
  check("redesign: cog menu has the window settings", #MENUS == before + 1 and table.concat(texts, "|"):find("Save & reload", 1, true), table.concat(texts, "|"))
end)
UnitName, UnitClass = savedUnitName, savedUnitClass
check("redesign: checks ran without an error", redesignOk, redesignErr)

io.write(fails == 0 and "ALL PASS\n" or (fails .. " FAILED\n"))
io.write("printed: " .. table.concat(PRINTED, " / ") .. "\n")
