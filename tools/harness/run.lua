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
check("Show offline starts off", ns.guildUIForTest.R.showOffline == false)
ns.guildUIForTest.R.showOffline = true -- the checks below look at offline members too
ns.guildUIForTest.R.view = "roster" -- the member panel lives in Roster (the page opens on Chat with the guild window)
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
L.scroll:SetVerticalScroll(20 * 100 + 5) -- ROW_H is 20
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
local CH = ns.uiForTest.char
check("gear: the paper doll shows the head slot's item and its slot, no item level",
  strip(CH.slots[1].name._text) == "Bloodsoaked Pauldrons of the Eternal Eagle Lord" and strip(CH.slots[1].slot._text) == "Head"
  and not strip(CH.slots[1].name._text):find("63"), strip(CH.slots[1].name._text))
check("gear: an empty slot says so", strip(CH.slots[2].name._text) == "Empty")
check("gear: no enchant, no enchant line", CH.slots[1].ench._text == "" and CH.slots[2].ench._text == "")
me.profile.gear = { { s = 1, id = 123, n = "Cap", q = 4, e = 0 }, { s = 8, id = 124, n = "Boots", q = 3, e = 911, en = "Enchanted: Minor Speed Increase" },
  { s = 9, id = 125, n = "Bracers", q = 3, e = 1891 }, { s = 16, id = 126, n = "Sword", q = 3, e = 803, en = "Enchanted: |cffff0000Fiery Weapon" } }
ns.refreshUI(true)
check("gear: the enchant shows without the word in front", strip(CH.slots[8].ench._text) == "Minor Speed Increase", CH.slots[8].ench._text)
check("gear: an enchant with no text still says it's enchanted", strip(CH.slots[9].ench._text) == "Enchanted", CH.slots[9].ench._text)
check("gear: enchant number 0 is no enchant", CH.slots[1].ench._text == "")
check("gear: a guildmate's enchant text can't carry colour codes", CH.slots[16].ench._text:find("||cffff0000Fiery Weapon", 1, true) ~= nil, CH.slots[16].ench._text)
me.profile.gear = { { s = 1, id = 123, n = "Cap", q = 4 } }
ns.refreshUI(true)
check("gear: the enchant line goes when the next character has none", CH.slots[8].ench._text == "" and CH.slots[9].ench._text == "")
check("gear: hovering an item gives its link", CH.slots[1].link and CH.slots[1].link:find("^item:123:") ~= nil, CH.slots[1].link)

-- ---------- Character talents: the trees from TalentData.lua, ranks from the profile ----------
do
  local savedChar, savedTalents = me.profile.char, me.profile.talents
  local mage = ns.TALENT_DATA.MAGE
  check("talents: data for all nine classes, three trees each", (function()
    for _, cf in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
      local d = ns.TALENT_DATA[cf]
      if not d or #d ~= 3 or #d[1].t < 10 then return false end
    end
    return true
  end)())
  local frost = mage[3]
  local withReq
  for k, t in ipairs(frost.t) do if t.req and not withReq then withReq = k end end
  local first = frost.t[1]
  me.profile.char = { classFile = "MAGE", class = "Mage", level = 60, race = "Human" }
  me.profile.talents = { list = { { n = first.n, r = first.m, m = first.m, tr = 3 }, { n = mage[1].t[1].n, r = 1, m = mage[1].t[1].m, tr = 1 } } }
  CH.view = "Talents"
  ns.refreshUI(true)
  check("talents: page renders", strip(PerpetuaFrame.status._text) == "", strip(PerpetuaFrame.status._text))
  local trees = CH.trees
  check("talents: three trees named in order", trees[1].n == "Arcane" and trees[2].n == "Fire" and trees[3].n == "Frost")
  check("talents: points per tree", trees[3].points == first.m and trees[1].points == 1 and trees[2].points == 0, trees[3].points .. "/" .. trees[1].points)
  local b1 = trees[3].buttons[1]
  check("talents: a maxed talent shows its rank", strip(b1.rankText._text) == tostring(first.m) and not b1.icon._desaturated)
  local lines = {}
  local tip = GameTooltip
  local oldAdd, oldShow = tip.AddLine, tip.Show
  tip.AddLine = function(_, t) lines[#lines + 1] = t end
  tip.Show = function() end
  b1:GetScript("OnEnter")(b1)
  check("talents: tooltip has name, rank and the rank's text", lines[1] == first.n and lines[2] == ("Rank " .. first.m .. "/" .. first.m) and lines[3] == first.d[first.m], table.concat(lines, " | "))
  if withReq then
    lines = {}
    local b = trees[3].buttons[withReq]
    b:GetScript("OnEnter")(b)
    check("talents: an unmet prerequisite is named in the tooltip", table.concat(lines, "\n"):find("Requires", 1, true) ~= nil, table.concat(lines, " | "))
  end
  tip.AddLine, tip.Show = oldAdd, oldShow
  CH.view = "Gear"
  me.profile.char, me.profile.talents = savedChar, savedTalents
  ns.refreshUI(true)
end

-- ---------- defensive stats ----------
do
  local saved = { UnitDefenseSkill, GetDodgeChance, GetParryChance, GetBlockChance, UnitArmor }
  UnitArmor = function() return 1500, 1637 end
  UnitDefenseSkill = function() return 300, 7 end
  GetDodgeChance, GetParryChance, GetBlockChance = function() return 23.4567 end, function() return 5 end, function() return 0 end
  local s = ns.collectProfile().stats
  check("defense: skill with gear, and chances to two places", s.def == 307 and s.dodge == 23.46 and s.parry == 5 and s.block == 0 and s.armor == 1637)
  local function shown(stats)
    local me = ns.players()[ns.selfName]
    local old = me.profile.stats
    me.profile.stats = stats
    ns.showTab("Character"); ns.refreshUI(true)
    local out = {}
    for _, l in ipairs(ns.uiForTest.char.defense.lines) do if l:IsShown() then out[#out + 1] = (l.fs:GetText() or "") .. "=" .. (l.right:GetText() or "") end end
    me.profile.stats = old
    return (table.concat(out, ";"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
  end
  local now = shown(s)
  check("defense: on the Character page, no Block line at zero", now:find("Armor=1637;Defense skill=307;Dodge=23.5%;Parry=5.0%", 1, true) and not now:find("Block", 1, true), now)
  local old = shown({ armor = 900, str = 20 })
  check("defense: an older version's profile shows armor only", old:find("Armor=900", 1, true) and not old:find("Dodge", 1, true) and not old:find("Defense skill", 1, true), old)
  UnitDefenseSkill, GetDodgeChance = nil, function() error("no") end
  s = ns.collectProfile().stats
  check("defense: functions the client lacks are left out", s.def == nil and s.dodge == nil and s.parry == 5)
  UnitDefenseSkill, GetDodgeChance, GetParryChance, GetBlockChance, UnitArmor = unpack(saved, 1, 5)
end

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
  UnitClass = function() return "Warrior", "WARRIOR", 1 end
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
  ns.uiForTest.cal.y = nil -- the page's OnHide does this in game (the mock doesn't fire it); the clock moved since
  ns.showTab("Calendar")
  local cal = ns.uiForTest.cal
  -- The tab opens on the month: the raid sits in its day, and a click opens its page.
  check("calendar opens on the month view", cal.monthView:IsShown() and not cal.raidView:IsShown())
  local btn
  for _, cell in ipairs(cal.cells) do for _, b in ipairs(cell.events) do if b:IsShown() and b.e and b.e.id == 901 then btn = b end end end
  check("the raid is in its day on the month grid", btn ~= nil)
  if btn then btn:Click() else ns.openRaid(901) end
  check("clicking it opens the raid's page", cal.raidView:IsShown() and not cal.monthView:IsShown() and cal.selected == 901)
  check("warrior sees Tank, Off Tank, DPS toggles (no Healer)", cal.roles.Tank:IsShown() and cal.roles["Off Tank"]:IsShown() and cal.roles.DPS:IsShown() and not cal.roles.Healer:IsShown())
  check("ticked roles show selected", cal.roleSet.DPS and cal.roleSet["Off Tank"] and not cal.roleSet.Tank)
  cal.roles.Tank:Click()
  check("clicking a role adds it to the saved sign-up", PerpetuaCharDB.signups[901].rs == "Tank,Off Tank,DPS", PerpetuaCharDB.signups[901].rs)
  cal.roles.Tank:Click(); cal.roles["Off Tank"]:Click(); cal.roles.DPS:Click()
  check("the last role can't be unticked", PerpetuaCharDB.signups[901].rs == "DPS", PerpetuaCharDB.signups[901].rs)
  -- Two raids on the same day and time both show, each with its time.
  ns.adoptCalendar({ t = ns.now() - 4, events = {
    { id = 901, title = "MC", instance = "Molten Core", t = ns.now() + 86400, dur = 180, size = 40, signups = {} },
    { id = 902, title = "Ony", instance = "Onyxia's Lair", t = ns.now() + 86400, dur = 60, size = 40, signups = {} },
    { id = 903, title = "BWL", instance = "Blackwing Lair", t = ns.now() + 86400 + 3600, dur = 60, size = 40, signups = {} },
    { id = 904, title = "ZG", instance = "Zul'Gurub", t = ns.now() + 86400 + 7200, dur = 60, size = 20, signups = {} } } })
  cal.view = "month"; ns.refreshUI(true)
  local day
  for _, cell in ipairs(cal.cells) do
    local n = 0
    for _, b in ipairs(cell.events) do if b:IsShown() then n = n + 1 end end
    if n > 0 then day = { n = n, more = cell.more:IsShown() and cell.more.text:GetText() } end
  end
  check("a day with four raids shows two and \"+2 more\" (or three and +1)", day and ((day.n == 2 and day.more == "+2 more") or (day.n == 3 and day.more == "+1 more")), day and (day.n .. " / " .. tostring(day.more)))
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
check("Export is no longer a tab (it's in the cog menu)", ns.uiForTest.tabs.Export == nil)
ns.showTab("Export")
check("Export still opens as a page", ns.currentTabForTest() == "Export")
ns.showTab("Guild")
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
  -- The Character page no longer shows hit list totals (the Hit List tab has them).
  ns.showHitList(ns.selfName)
  check("hits: showHitList opens the Hit List tab", ns.currentTabForTest() == "Hit List")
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
  local ia, id = t:find("1.  Aldric Vane | 9", 1, true), t:find("2.  Damndionic Dipndots | 5", 1, true)
  check("hits: Hit List ledger ranks guildmates by kills, you get your own list", ia and id and ia < id and t:find("Killed most", 1, true) and strip(PerpetuaFrame.status._text) == "", t)
  local aldric
  for _, l in ipairs(ns.uiForTest.hl.canvas.lines) do if l:IsShown() and strip(l.fs._text):find("Aldric Vane", 1, true) and l.onClick then aldric = l end end
  aldric.onClick()
  t = hlText()
  check("hits: clicking a guildmate shows their hit list, with nemesis and feud", t:find("\nAldric Vane | \n9 killing blows", 1, true) and t:find("Nemesis", 1, true), t)
  ns.uiForTest.hl.modes.wanted:GetScript("OnClick")()
  t = hlText()
  check("hits: Most wanted adds up everyone's killed-by lists", t:find("Most wanted", 1, true) and t:find("Gankz Bloodfang", 1, true) and t:find("Answered", 1, true), t)
  ns.uiForTest.hl.modes.du:GetScript("OnClick")()
  t = hlText()
  check("hits: Duels view shows the duel ladder", t:find("Duel ladder", 1, true) and strip(PerpetuaFrame.status._text) == "", t)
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

-- Dark mode is retired with the Blizzard-native look (it's already dark): /ppta dark only says so.
do
  local T = ns.T
  PerpetuaDB.dark = true
  check("dark: never on, even with an old saved setting", not T.dark())
  PRINTED = {}
  SlashCmdList.PERPETUA("dark")
  check("dark: /ppta dark explains", table.concat(PRINTED, "\n"):find("already dark", 1, true) ~= nil, table.concat(PRINTED, "|"))
  PerpetuaDB.dark = nil
  PRINTED = {}
end

-- Roster: always by level (no header sorting), crowns for the Guild Master and officers.
do
  local rows = ns.lastRosterRows or {}
  local sorted = true
  for i = 2, #rows do if (rows[i].key[2] or 0) > (rows[i - 1].key[2] or 0) then sorted = false end end
  check("roster: sorted by level, highest first", #rows > 1 and sorted)
  local c = ns.crownForTest
  check("roster: filled crown for the GM, outline for officers, blank for the rest",
    c({ rankOrder = 1, rank = "Guild Master" }):find("crown:", 1, true) and c({ rankOrder = 2, rank = "Veteran" }):find("crown%-outline")
    and c({ rankOrder = 4, rank = "Class Officer" }):find("crown%-outline") and c({ rankOrder = 5, rank = "Member" }):find("blank", 1, true))
end

-- Window size slider (the cog's Window size).
do
  ns.showSizeSlider(nil)
  local f = ns.sizeSliderForTest()
  check("size slider opens", f and f:IsShown())
  f.slider._scripts.OnValueChanged(f.slider, 1.26)
  check("moving it resizes the window, in steps of 5%", math.abs(ns.T.scale() - 1.25) < 0.001 and PerpetuaDB.scale == 1.25, tostring(PerpetuaDB.scale))
  f.slider._scripts.OnValueChanged(f.slider, 1)
  check("back to 100% saves nothing", PerpetuaDB.scale == nil)
  f:Hide()
end

-- Loot: night > raid > boss > item, and the boss comes from the last kill.
do
  local log = ns.lootLog()
  local saved = {}
  for i, e in ipairs(log) do saved[i] = e end
  for i = #log, 1, -1 do log[i] = nil end
  local now = ns.now()
  log[1] = { n = "Damndionic Dipndots", it = 1, name = "Onyxia Hide Backpack", q = 4, z = "Onyxia's Lair", b = "Onyxia", t = now - 3600 }
  log[2] = { n = "Mista Dworf", it = 2, name = "Eskhandar's Right Claw", q = 4, z = "Molten Core", b = "Lucifron", t = now - 1800 }
  log[3] = { n = "Soulphia Lightbubble", it = 3, name = "Felheart Gloves", q = 4, z = "Molten Core", b = "Lucifron", t = now - 1700 }
  log[4] = { n = "Old Timer", it = 4, name = "Core Hound Tooth", q = 4, z = "Molten Core", t = now - 1600 }
  ns.showTab("Loot")
  local L = ns.uiForTest.loot
  local labels = {}
  for _, r in ipairs(L.history.data or {}) do labels[#labels + 1] = (r.cells[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("^%s+", "")) end
  local j = table.concat(labels, " / ")
  local function at(t) for i, l in ipairs(labels) do if l:find(t, 1, true) then return i end end end
  check("loot: a night heading, then the raids in the order they happened", at("drops") == 1 and at("Onyxia's Lair") and at("Molten Core") and at("Onyxia's Lair") < at("Molten Core"), j)
  check("loot: bosses under their raid, items under their boss, trash last", at("Lucifron") < at("Eskhandar") and at("Eskhandar") < at("Felheart")
    and at("Felheart") < at("Trash and other drops") and at("Trash and other drops") < at("Core Hound Tooth"), j)
  for i = #log, 1, -1 do log[i] = nil end
  for i, e in ipairs(saved) do log[i] = e end
  -- A kill tags the drops that follow it in the same zone.
  ns.bossKilledForTest("Ragnaros")
  local realIn, realRaid = IsInInstance, IsInRaid
  IsInRaid = function() return true end
  log = ns.lootLog()
  local n = #log
  ns.onLootChat(string.format(LOOT_ITEM, "Mista-Dworf", "|cffa335ee|Hitem:16922::::::::::::|h[Leggings of Transcendence]|h|r"))
  check("loot: a drop right after a kill is that boss's", #log == n + 1 and log[#log].b == "Ragnaros", tostring(log[#log] and log[#log].b))
  -- Only the guild's loot.
  n = #log
  ns.onLootChat(string.format(LOOT_ITEM, "Pug-Randomer", "|cffa335ee|Hitem:16923::::::::::::|h[Robes of Transcendence]|h|r"))
  check("loot: a drop to someone outside the guild isn't logged", #log == n, #log - n)
  ns.onLootMessage({ "L", tostring(ns.now()), "Pug Randomer", "16924", "4", "Pauldrons", "Molten Core", "" }, "Old Timer")
  check("loot: nor one an older addon sends", #log == n)
  log[#log + 1] = { n = "Pug Randomer", it = 16925, name = "Old Pug Drop", q = 4, z = "Molten Core", t = ns.now() - 100 }
  ns.showTab("Loot")
  local still = false
  for _, e in ipairs(ns.lootLog()) do if e.n == "Pug Randomer" then still = true end end
  check("loot: outsiders' drops already in the log are cleared out", not still)
  ns.bossKilledForTest(nil)
  IsInRaid = realRaid
end

-- The two awards the old window called council calls are corrected in every copy.
do
  local list = ns.awardLog()
  list[#list + 1] = { it = 278615, n = "Damndionic Daemongore", t = 1797477496, lane = "council", rolls = {}, by = "Zeecho Valancius" }
  list[#list + 1] = { it = 278992, n = "Tygrez Bladeweaver", t = 1797477891, lane = "council", rolls = {}, by = "Zeecho Valancius" }
  ns.awardFixesForTest(list)
  check("known fixes: the Crown was rolled, the Bastion given out", list[#list - 1].lane == "roll" and list[#list].lane == "given")
  list[#list], list[#list - 1] = nil, nil
end

-- Loot corrections: an officer fixes a drop the loot master's window called a council item.
do
  local e = { n = "Damndionic Dipndots", it = 278615, name = "Crown of the Hollow Queen", q = 4, z = "The Barrow Deeps", t = ns.now() - 7200 }
  table.insert(ns.lootLog(), e)
  ns.recordAward({ t = e.t, it = e.it, n = e.n, name = e.name, q = 4, lane = "council", by = "Zeecho Valancius" })
  check("fix: starts as loot council", ns.awardFor(e) and ns.awardFor(e).lane == "council")
  local sent = {}
  local realSend = ns.sendLine
  ns.sendLine = function(f) sent[#sent + 1] = f end
  ns.fixAward(e, "roll")
  ns.sendLine = realSend
  check("fix: an officer marks it rolled, and tells the guild", ns.awardFor(e).lane == "roll" and sent[1] and sent[1][1] == "AF" and sent[1][5] == "roll")
  ns.onAwardFixMessage({ "AF", tostring(e.t), tostring(e.it), e.n, "given" }, "Soulphia Lightbubble")
  check("fix: a member's correction is ignored", ns.awardFor(e).lane == "roll")
  ns.onAwardFixMessage({ "AF", tostring(e.t), tostring(e.it), e.n, "given" }, "Mista Dworf")
  check("fix: an officer's correction from the guild counts", ns.awardFor(e).lane == "given")
  for i, x in ipairs(ns.lootLog()) do if x == e then table.remove(ns.lootLog(), i) break end end
end

-- Professions: the book grouped by slot, and a crafter's click opening their shared profession link (2.33).
do
  local g = ns.recipeGroupForTest
  check("professions: enchants group by the slot in their name", g("Enchant Boots - Minor Speed") == "Feet" and g("Enchant 2H Weapon - Lesser Intellect") == "Two-Hand")
  local savedItem, savedGIII = C_Item, GetItemInfoInstant
  C_Item = setmetatable({ GetItemQualityByID = function(id) return id == 1 and 3 or nil end, GetItemInfoInstant = function(id)
    if id == 1 then return 1, "Armor", "Cloth", "INVTYPE_ROBE", 0, 4, 1 end
    if id == 2 then return 2, "Consumable", "Potion", "", 0, 0, 1 end
    if id == 3 then return 3, "Armor", "Cloth", "", 0, 4, 1 end
  end }, { __index = savedItem })
  check("professions: a robe goes under Chest", g("Black Mageweave Robe", 1) == "Chest")
  check("professions: potions under Potion", g("Major Healing Potion", 2) == "Potion")
  check("professions: an item with no slot yet goes by its name", g("Azure Silk Gloves", 3) == "Hands")
  check("professions: no item and no slot word is Other", g("Smelt Iron") == "Other")
  local LINK = "|cffffd000|Htrade:Player-1-0A1B2C:3908:197|h[Tailoring]|h|r"
  local players = ns.players()
  players["Tay Lor"] = { class = "MAGE", recipes = { Tailoring = { r = 250, m = 300, t = ns.now(), lk = LINK,
    list = { { n = "Black Mageweave Robe", it = 1, id = 12050 }, { n = "Azure Silk Gloves", it = 3, id = 3854 } } } } }
  players["Sew Ing"] = { class = "PRIEST", recipes = { Tailoring = { r = 200, m = 225, t = ns.now(),
    list = { { n = "Azure Silk Gloves", it = 3, id = 3854 } } } } }
  ns.recipesChanged = (ns.recipesChanged or 0) + 1
  local crafters = ns.uiForTest.crafters
  crafters.prof, crafters.who, crafters.filter = "Tailoring", nil, ""
  ns.showTab("Professions")
  local labels = {}
  for _, r in ipairs(crafters.list.data or {}) do labels[#labels + 1] = (r.cells[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
  local joined = table.concat(labels, ",")
  check("professions: the book has group headings in slot order (Chest before Hands)", joined:find("- Chest", 1, true) and joined:find("- Hands", 1, true)
    and joined:find("- Chest", 1, true) < joined:find("- Hands", 1, true), joined)
  local refs = {}
  local savedRef = SetItemRef
  SetItemRef = function(link, text) refs[#refs + 1] = link end
  local function clickCrafter(name)
    for _, r in ipairs(crafters.whoList.data or {}) do if r.cells[1]:find(name, 1, true) then r.onClick(r, "LeftButton") return true end end
  end
  clickCrafter("Tay Lor")
  check("professions: clicking a crafter with a shared link opens it like a chat link", refs[1] == "trade:Player-1-0A1B2C:3908:197", tostring(refs[1]))
  check("professions: and narrows the book to them, with Open in game usable", crafters.who == "Tay Lor" and crafters.openGame:IsShown() and crafters.openGame:IsEnabled())
  check("professions: armour names in their quality colour", (function()
    for _, r in ipairs(crafters.list.data or {}) do if r.cells[1]:find("Black Mageweave Robe", 1, true) then return r.cells[1]:find("|cff" .. ns.QUALITY[3], 1, true) ~= nil end end
  end)())
  clickCrafter("Sew Ing")
  check("professions: a crafter without a link opens only the book", #refs == 1 and crafters.who == "Sew Ing" and not crafters.openGame:IsEnabled())
  local one = 0
  for _, r in ipairs(crafters.list.data or {}) do if r.selected ~= nil or r.onEnter then one = one + 1 end end
  check("professions: their book has only their recipe", one == 1, one)
  check("professions: a received link that isn't a trade link is ignored", ns.openTradeLinkForTest("|Hitem:1|h[x]|h") == false)
  SetItemRef = savedRef
  C_Item = savedItem
  players["Tay Lor"], players["Sew Ing"] = nil, nil
  crafters.who, crafters.prof = nil, nil
  ns.recipesChanged = ns.recipesChanged + 1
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

-- The redesign (ui-redesign branch): professions as icons, numbers, short raid titles, tonight's raid, the cog.
local savedUnitName, savedUnitClass = UnitName, UnitClass
-- An earlier block can leave these unset; the mock's own values.
UnitName = UnitName or function() return "Damndionic", "Dipndots" end
UnitClass = UnitClass or function() return "Warlock", "WARLOCK", 9 end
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

-- Emoji in chat (Emoji.lua): Whisper Messenger's :codes: and the real characters become the same pictures.
do
  local thumbs = ns.EMOJI_KEYS.thumbsup
  check("emoji: 18 emoji, as Whisper Messenger has", (function() local n = 0; for _ in pairs(ns.EMOJI_KEYS) do n = n + 1 end; return n end)() == 18)
  check("emoji: :thumbsup: becomes the picture", ns.emoji("nice :thumbsup:") == "nice " .. thumbs, ns.emoji("nice :thumbsup:"))
  check("emoji: a typed thumbs up becomes the same picture", ns.emoji("nice \240\159\145\141") == "nice " .. thumbs)
  check("emoji: skin tone goes with it", ns.emoji("\240\159\145\141\240\159\143\189") == thumbs)
  check("emoji: heart with and without FE0F", ns.emoji("\226\157\164\239\184\143") == ns.EMOJI_KEYS.heart and ns.emoji("\226\157\164") == ns.EMOJI_KEYS.heart)
  check("emoji: skull", ns.emoji("\240\159\146\128") == ns.EMOJI_KEYS.skull)
  check("emoji: unknown codes and other emoji stay", ns.emoji(":nope: 12:30: \240\159\154\128") == ":nope: 12:30: \240\159\154\128")
  check("emoji: plain text is the same string", ns.emoji("hello there") == "hello there")
  local link = "|cff0070dd|Hitem:1234::::::::60:::::|h[:fire: Blade]|h|r"
  check("emoji: links untouched", ns.emoji(link .. " :fire:") == link .. " " .. ns.EMOJI_KEYS.fire, ns.emoji(link .. " :fire:"))
  check("emoji: the picture is our own sheet", thumbs:find("Interface\\AddOns\\Perpetua\\Media\\emoji", 1, true) ~= nil, thumbs)
  local f = CHAT_FILTERS.CHAT_MSG_GUILD and CHAT_FILTERS.CHAT_MSG_GUILD[1]
  check("emoji: filter registered on guild, say, whisper, channel", f and CHAT_FILTERS.CHAT_MSG_SAY and CHAT_FILTERS.CHAT_MSG_WHISPER and CHAT_FILTERS.CHAT_MSG_CHANNEL, #ns.emojiFilterErrors)
  if f then
    local hide, msg, sender, lang = f(nil, "CHAT_MSG_GUILD", "gg :gg:", "Soul-Realm", "Common")
    check("emoji: filter swaps text and passes the rest on", hide == false and msg == "gg " .. ns.EMOJI_KEYS.gg and sender == "Soul-Realm" and lang == "Common")
    local h2, m2 = f(nil, "CHAT_MSG_GUILD", "plain", "Soul-Realm")
    check("emoji: filter leaves plain lines alone", h2 == false and m2 == nil)
    local sec = setmetatable({}, {}); SECRETS[sec] = true
    local h3, m3 = f(nil, "CHAT_MSG_GUILD", sec, "Soul-Realm")
    check("emoji: secret text never touched", h3 == false and m3 == nil)
  end
end


-- ---------- raid sign-ups reach everyone quickly (2.34) ----------
do
  local clock, sent = 5000, {}
  local savedClass, savedGuild = UnitClass, GetGuildInfo -- earlier tests can leave these unset
  GetGuildInfo = function() return "Perpetua", "Guild Master", 0 end
  UnitClass = function() return "Warlock", "WARLOCK", 9 end
  local savedGT, savedAfter, savedTicker, savedSend, savedCombat = GetTime, C_Timer.After, C_Timer.NewTicker, C_ChatInfo.SendAddonMessage, InCombatLockdown
  local jobs = {}
  GetTime = function() return clock end
  C_Timer.After = function(d, f) jobs[#jobs + 1] = { at = clock + d, f = f } end
  C_Timer.NewTicker = function(d, f)
    local job = { at = clock + d, f = f, every = d }
    jobs[#jobs + 1] = job
    return { Cancel = function() job.dead = true end }
  end
  C_ChatInfo.SendAddonMessage = function(_, m) sent[#sent + 1] = m; return 0 end
  local function run(seconds)
    local stop = clock + seconds
    while clock < stop do
      clock = clock + 0.2
      local now = jobs; jobs = {}
      for _, j in ipairs(now) do
        if not j.dead and j.at <= clock then j.f(); if j.every and not j.dead then j.at = clock + j.every end end
        if not j.dead and (j.every or j.at > clock) then jobs[#jobs + 1] = j end
      end
    end
  end
  local function count(prefix) local n = 0; for _, m in ipairs(sent) do if m:sub(1, #prefix) == prefix then n = n + 1 end end return n end
  local function get(from, ...) ns.onAddonMessage("PERPETUA", table.concat({ ... }, "\t"), "GUILD", from) end
  local function find(e, name) local hit, n = nil, 0; for _, s in ipairs(ns.eventSignups(e)) do if s.n:lower() == name:lower() then hit = s; n = n + 1 end end return hit, n end
  ns.announce(); run(60); sent = {} -- the messages earlier tests queued (their timers never ran)

  local T = ns.now()
  local e = { id = 950, title = "Fast", instance = "Molten Core", t = T + 86400, dur = 180, size = 40, signups = {
    { n = "Site Person", c = "MAGE", s = "coming", r = "DPS", u = T - 500 }, { n = "Cap TV", c = "PRIEST", s = "coming", r = "DPS", u = T - 500 },
    { n = "Main Char", c = "MAGE", s = "coming", r = "DPS", u = T - 100 } } }
  -- setting it directly: earlier tests left a newer calendar behind
  local g = PerpetuaDB.guilds.Perpetua
  local savedCal = g.calendar
  g.calendar = { t = T - 10, events = { e }, roster = { "Site Person", "Cap TV", "Main Char", "Alt Char", "Took Back" } }

  -- Mine goes out at once, even in combat, where the hello waits.
  InCombatLockdown = function() return true end
  ns.signUp(950, "coming", { DPS = true }, "DPS")
  run(1)
  check("sign-up: sent within a second, even in combat", count("U\t950\tcoming") == 1 and count("H\t") == 0, table.concat(sent, " | "))
  InCombatLockdown = savedCombat
  local mine = sent[1]
  check("sign-up: one message, under the 255 limit", mine and #mine < 255)
  -- The site doesn't have it yet: the raid page must still draw (2.34.0 broke here: UnitClass's third value, the
  -- class number, landed in the alts).
  local okMine, own = pcall(find, e, ns.selfName)
  check("sign-up: mine shows on the raid before the site has it", okMine and own and own.s == "coming" and own.c == "WARLOCK", own)

  -- Someone else's.
  get("Fast-Friend", "U", 950, "tentative", "Healer", "Healer,DPS", T, "PRIEST")
  local s = find(e, "Fast Friend")
  check("sign-up: a guildmate's shows straight away, before their profile", s and s.s == "tentative" and s.r == "Healer" and s.rs == "Healer,DPS" and s.c == "PRIEST")
  get("Fast-Friend", "U", 950, "coming", "DPS", "DPS", T - 60, "PRIEST")
  check("sign-up: an older message doesn't undo a newer one", find(e, "Fast Friend").s == "tentative")
  get("Bad-One", "U", 950, "maybe", "DPS", "DPS", T, "PRIEST"); get("Bad-Two", "U", 950, "coming", "DPS", "DPS", T + 9999, "PRIEST")
  get("Bad-Three", "U", 950, "coming", "DPS", "DPS", T, "PIRATE"); get("Bad-Four", "U", 950, "coming", "Tank", "Tank", T, "PRIEST")
  check("sign-up: nonsense is refused", not find(e, "Bad One") and not find(e, "Bad Two") and not find(e, "Bad Three") and not find(e, "Bad Four"))

  -- The calendar was made after the sign-up, but the site hadn't been told yet: still shown.
  local P = ns.players()
  local function prof(name, t, alts) P[name] = { class = "MAGE", profile = { signups = { { e = 950, s = "tentative", r = "DPS", t = t } }, alts = alts } } end
  prof("Not Linked", T - 3 * 86400); prof("Site Person", T - 300); prof("Cap Tv", T - 600); prof("Took Back", T - 2 * 86400)
  prof("Alt Char", T - 200, { { n = "Main", s = "Char" } })
  check("sign-up: kept when the calendar is newer but the site doesn't know them", find(e, "Not Linked") ~= nil)
  check("sign-up: a change in game newer than the site's entry wins", find(e, "Site Person").s == "tentative")
  local cap, n = find(e, "Cap TV")
  check("sign-up: different capitals are one person, the newer entry wins", n == 1 and cap.s == "coming", n)
  check("sign-up: withdrawn on the site stays gone", find(e, "Took Back") == nil)
  check("sign-up: replaced by a newer one on their other character", find(e, "Alt Char") == nil and find(e, "Main Char") ~= nil)
  e.signups[1].u = nil
  check("sign-up: a site entry without a time falls back to the calendar's", find(e, "Site Person").s == "coming")
  g.calendar = savedCal

  -- A profile that never arrives is asked for again, and not forever.
  sent = {}
  get("Slow-Sender", "H", "v1", "-", "2.33.1", "-", "-", "2.21.0", "-", "-", "-")
  run(10)
  check("sync: asks for a new profile", count("Q\tSlow Sender\tP\tv1") == 1, table.concat(sent, " | "))
  local body = ns.pack({ t = T, char = { name = "Slow", surname = "Sender", classFile = "MAGE", level = 60 }, pad = string.rep("abcdefghij0123456789", 1) })
  local parts, half = 2, math.ceil(#body / 2)
  get("Slow-Sender", "D", "P", "v1", 1, parts, body:sub(1, half)) -- the second piece is lost
  run(45)
  check("sync: asks again when a piece is lost", count("Q\tSlow Sender\tP\tv1") == 2, count("Q\tSlow Sender\tP\tv1"))
  get("Slow-Sender", "D", "P", "v1", 2, parts, body:sub(half + 1))
  check("sync: the missing piece completes it", P["Slow Sender"].pv == "v1")
  run(200)
  check("sync: stops asking once it has it", count("Q\tSlow Sender\tP\tv1") == 2)
  get("Gone-Away", "H", "v9", "-", "2.33.1", "-", "-", "2.21.0", "-", "-", "-")
  run(400)
  check("sync: gives up after three tries", count("Q\tGone Away\tP\tv9") == 3, count("Q\tGone Away\tP\tv9"))

  -- Someone who relogs gets an answer in seconds, not at the next 10-minute hello.
  sent = {}
  get("Slow-Sender", "H", "v1", "-", "2.34.0", "-", "-", "2.21.0", "-", "-", "-", "-"); run(12)
  check("sync: an ordinary hello from someone here isn't answered", count("H\t") == 0)
  get("Slow-Sender", "H", "v1", "-", "2.34.0", "-", "-", "2.21.0", "-", "-", "-", "1")
  run(12)
  local flagged = 0; for _, m in ipairs(sent) do local f = { strsplit("\t", m) }; if f[1] == "H" and f[11] == "1" then flagged = flagged + 1 end end
  check("sync: the first hello after a relog is answered once", count("H\t") == 1, count("H\t"))
  GetTime, C_Timer.After, C_Timer.NewTicker, C_ChatInfo.SendAddonMessage = savedGT, savedAfter, savedTicker, savedSend
  UnitClass, GetGuildInfo = savedClass, savedGuild
end

io.write(fails == 0 and "ALL PASS\n" or (fails .. " FAILED\n"))
io.write("printed: " .. table.concat(PRINTED, " / ") .. "\n")
