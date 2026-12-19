-- Loot and /roll history. In a raid, the addon notes every epic (or better) drop from the loot messages and
-- every /roll from the system messages, and tells the guild (addon messages "L" and "R"), so the history fills
-- in even when no officer is in the raid. The Perpetua app uploads it to the site, which drops duplicates:
-- several raiders' addons report the same drop.
local _, ns = ...
local MIN_QUALITY = 4 -- epic
local KEEP_LOOT, KEEP_ROLLS = 1500, 3000
-- Rolls only matter in the couple of minutes before a drop, and the Perpetua app uploads both to the site, so old
-- ones are dropped (once a session) instead of filling everyone's saved variables.
local LOOT_DAYS, ROLL_DAYS = 60, 14

-- Blizzard's message formats ("%s receives loot: %s.") as Lua patterns with captures.
local function pattern(fmt)
  if type(fmt) ~= "string" then return nil end
  fmt = fmt:gsub("%%%d%$", "%%") -- positional forms (%1$s) in some locales
  local p = fmt:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end

local LOOT_OTHER = { pattern(LOOT_ITEM_MULTIPLE), pattern(LOOT_ITEM) }
local LOOT_SELF = { pattern(LOOT_ITEM_SELF_MULTIPLE), pattern(LOOT_ITEM_SELF), pattern(LOOT_ITEM_PUSHED_SELF) }
local ROLL = pattern(RANDOM_ROLL_RESULT)
local QUALITY_BY_COLOR = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }

local pruned = {}
local function prune(list, days)
  local cutoff, keep = ns.now() - days * 86400, {}
  for _, e in ipairs(list) do if (e.t or 0) >= cutoff then keep[#keep + 1] = e end end
  return keep
end

local function store()
  local g = PerpetuaDB.guilds and PerpetuaDB.guilds[ns.guildName() or "No guild"]
  if not g then ns.players(); g = PerpetuaDB.guilds[ns.guildName() or "No guild"] end
  g.loot, g.rolls = g.loot or {}, g.rolls or {}
  if not pruned[g] then
    pruned[g] = true
    g.loot, g.rolls = prune(g.loot, LOOT_DAYS), prune(g.rolls, ROLL_DAYS)
  end
  return g
end

-- Drops that went to people outside the guild (pugs, or logged by older versions) leave the log once the roster
-- has loaded, so they're neither shown nor uploaded to the site. Checked each time the Loot page draws (a few
-- hundred lookups); new ones aren't logged at all.
function ns.purgeOutsiderLoot()
  local g = store()
  if ns.isGuildMember(nil) == nil then return end -- the roster isn't here yet: try again next time
  local keep = {}
  for _, e in ipairs(g.loot) do if ns.isGuildMember(e.n) ~= false then keep[#keep + 1] = e end end
  if #keep ~= #g.loot then g.loot = keep end
end

function ns.lootLog() return store().loot end
function ns.rollLog() return store().rolls end

-- Raid members' names as they appear in chat, mapped to the addon's full names ("First Surname").
local function nameMap()
  local map = {}
  for i = 1, (ns.try(GetNumGroupMembers) or 0) do
    local unit = (ns.try(IsInRaid) and "raid" or "party") .. i
    local first, second = ns.try(UnitName, unit)
    first, second = ns.readable(first), ns.readable(second)
    if type(first) == "string" then
      local full = ns.fullName(first, ns.FOREVER and type(second) == "string" and second ~= "" and second or nil)
      map[first] = full
      map[full] = full
      if type(second) == "string" then map[first .. "-" .. second] = full end
    end
  end
  return map
end

-- Rolls come in bursts: the map is reused for a few seconds rather than rebuilt for every one.
local map, mapAt = nil, 0
local function resolve(name)
  if not name then return nil end
  if not map or GetTime() - mapAt > 5 then map, mapAt = nameMap(), GetTime() end
  return map[name] or ns.playerKey(name)
end

-- Adds an entry unless it's already there (another raider reported the same thing a moment apart).
local function addLoot(e)
  local list = store().loot
  for i = #list, math.max(1, #list - 60), -1 do
    local x = list[i]
    if x.n == e.n and x.it == e.it and math.abs((x.t or 0) - e.t) <= 120 then
      if not x.b and e.b then x.b = e.b; return true end -- the same drop from someone who saw the kill
      return false
    end
  end
  list[#list + 1] = e
  while #list > KEEP_LOOT do table.remove(list, 1) end
  return true
end

local function addRoll(e)
  local list = store().rolls
  for i = #list, math.max(1, #list - 80), -1 do
    local x = list[i]
    if x.n == e.n and x.r == e.r and x.lo == e.lo and x.hi == e.hi and math.abs((x.t or 0) - e.t) <= 15 then return false end
  end
  list[#list + 1] = e
  while #list > KEEP_ROLLS do table.remove(list, 1) end
  return true
end

local function inRaid()
  local _, kind = ns.try(IsInInstance)
  return ns.try(IsInRaid) or kind == "raid"
end

local function zone()
  return ns.text(ns.try(GetInstanceInfo)) or ns.text(ns.try(GetRealZoneText))
end

-- The boss each drop came from: the last boss killed in this zone, if the drop came within 10 minutes of the kill
-- (loot goes out while the raid stands at the corpse). Anything else is trash. The kill comes from ENCOUNTER_END
-- (success) or BOSS_KILL, whichever the client sends.
local lastBoss -- { name, t, z }
local BOSS_WINDOW = 600
local bossEvents = CreateFrame("Frame")
for _, e in ipairs({ "ENCOUNTER_END", "BOSS_KILL" }) do pcall(bossEvents.RegisterEvent, bossEvents, e) end
bossEvents:SetScript("OnEvent", function(_, event, _, name, _, _, success)
  if event == "ENCOUNTER_END" and success ~= 1 then return end
  name = ns.text(ns.readable(name))
  if name then lastBoss = { name = name, t = ns.now(), z = zone() } end
end)
local function bossNow()
  local b = lastBoss
  if b and ns.now() - b.t <= BOSS_WINDOW and b.z == zone() then return b.name end
end
ns.bossKilledForTest = function(name) lastBoss = name and { name = name, t = ns.now(), z = zone() } or nil end

function ns.onLootChat(msg)
  msg = ns.readable(msg)
  if type(msg) ~= "string" or not inRaid() then return end
  local who, link
  for _, p in ipairs(LOOT_SELF) do
    link = msg:match(p)
    if link then who = ns.selfName break end
  end
  if not link then
    for _, p in ipairs(LOOT_OTHER) do
      who, link = msg:match(p)
      if link then who = resolve(who) break end
    end
  end
  local id = ns.itemIdFrom(link)
  if not (who and id) then return end
  local quality = ns.num(select(3, ns.try(C_Item and C_Item.GetItemInfo or GetItemInfo, link)))
    or QUALITY_BY_COLOR[(link:match("|cff(%x%x%x%x%x%x)") or ""):lower()]
  if (quality or 0) < MIN_QUALITY then return end
  local e = { n = who, it = id, name = link:match("%[(.-)%]"), q = quality, z = zone(), b = bossNow(), t = ns.now(), by = ns.selfName }
  if ns.lootMaster then ns.lootMaster.onLooted(e) end -- a council item the loot master announced has gone to someone
  -- Only the guild's loot: a pug's drop isn't logged, shown or sent.
  if ns.isGuildMember and ns.isGuildMember(who) == false then return end
  if addLoot(e) then
    ns.sendLine({ "L", e.t, e.n, e.it, e.q, e.name or "", e.z or "", e.b or "" }) -- field 8 (boss) is new in 2.33: older addons ignore it
    ns.fire()
  end
end

function ns.onSystemChat(msg)
  msg = ns.readable(msg)
  if type(msg) ~= "string" or not ROLL or not ns.try(IsInGroup) then return end
  local who, roll, lo, hi = msg:match(ROLL)
  roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
  if not (who and roll and lo and hi) then return end
  local e = { n = resolve(who), r = roll, lo = lo, hi = hi, t = ns.now() }
  if e.n and ns.lootMaster then ns.lootMaster.onRoll(e) end -- the loot master's window is collecting
  if e.n and addRoll(e) then
    ns.sendLine({ "R", e.t, e.n, e.r, e.lo, e.hi })
    ns.fire()
  end
end

-- From a guildmate: "L", t, winner, item, quality, name, zone, boss / "R", t, roller, roll, low, high.
function ns.onLootMessage(f, from)
  local t = tonumber(f[2])
  if not t or math.abs(t - ns.now()) > 6 * 3600 then return end
  if f[1] == "L" then
    local id, q = tonumber(f[4]), tonumber(f[5])
    if not (f[3] and id and q and q >= MIN_QUALITY) then return end
    if ns.isGuildMember and ns.isGuildMember(f[3]) == false then return end -- from an older addon: a pug's drop
    local boss = f[8] ~= "" and f[8] or nil
    if addLoot({ n = f[3], it = id, q = q, name = f[6] ~= "" and f[6] or nil, z = f[7] ~= "" and f[7] or nil, b = boss, t = t, by = from }) then ns.fire() end
  elseif f[1] == "R" then
    local r, lo, hi = tonumber(f[4]), tonumber(f[5]), tonumber(f[6])
    if not (f[3] and r and lo and hi) then return end
    if addRoll({ n = f[3], r = r, lo = lo, hi = hi, t = t }) then ns.fire() end
  end
end

-- The rolls by time, made again only when the list changes (the Loot page asks once per drop shown: up to 300
-- drops against up to 3000 rolls). Guildmates' rolls can arrive a little out of order, hence the sort.
local byTime, byTimeFor, byTimeN, byTimeLast = {}, nil, -1, nil
local function rollsByTime()
  local list = store().rolls
  local lastRoll = list[#list]
  if list ~= byTimeFor or #list ~= byTimeN or lastRoll ~= byTimeLast then
    byTime = {}
    for i, r in ipairs(list) do byTime[i] = r end
    table.sort(byTime, function(a, b) return (a.t or 0) < (b.t or 0) end)
    byTimeFor, byTimeN, byTimeLast = list, #list, lastRoll
  end
  return byTime
end

-- The /rolls in the couple of minutes before a drop, highest first.
function ns.rollsFor(e)
  local list, from = rollsByTime(), e.t - 150
  -- First roll at or after from (binary search), then forward while still in the window.
  local lo, hi = 1, #list + 1
  while lo < hi do
    local mid = math.floor((lo + hi) / 2)
    if (list[mid].t or 0) < from then lo = mid + 1 else hi = mid end
  end
  local out = {}
  for i = lo, #list do
    local r = list[i]
    if (r.t or 0) > e.t + 5 then break end
    out[#out + 1] = r
  end
  table.sort(out, function(a, b) return a.r > b.r end)
  return out
end

-- ---------- rolls and awards ----------
-- The guild's rules (perpetua.gg/rules): main spec before off spec, rolled (main spec /roll 100, off spec /roll 99).
-- Legendaries and other high-value items aren't rolled: officers decide (the loot council). The loot master's
-- window (LootMaster.lua) runs the roll or announces a council item and records the award.
--
-- Awards (part of guild sync, officers only): { t, it, name, q, n = winner, lane = "roll"|"council", spec = "ms"|"os",
--   rolls = { { n, r } }, by }

-- Awards the loot master's window got wrong before it had Hand out (2.33), corrected once in every copy: the
-- Guild Master's word (Dec 2026). { item, winner, around when, how it really went }.
local KNOWN_FIXES = {
  { it = 278615, n = "Damndionic Daemongore", t = 1797477496, lane = "roll" },  -- Crown of the Hollow Queen: rolled against Nate
  { it = 278992, n = "Tygrez Bladeweaver", t = 1797477891, lane = "given" },     -- Barrow Bastion: a pug passed it to Tygrez
}
local fixed = {}
local function applyKnownFixes(list)
  for _, k in ipairs(KNOWN_FIXES) do
    for _, a in ipairs(list) do
      if a.it == k.it and a.n == k.n and math.abs((a.t or 0) - k.t) <= 600 and a.lane == "council" and not a.fixedBy then
        a.lane, a.fixedBy = k.lane, "Damndionic Daemongore"
      end
    end
  end
end

ns.awardFixesForTest = applyKnownFixes

function ns.awardLog()
  local g = store()
  g.awards = g.awards or {}
  if not fixed[g] then fixed[g] = true; applyKnownFixes(g.awards) end
  return g.awards
end

-- Who wins a roll: main spec (1-100) before off spec (1-99), highest roll within each. Anything else (/roll 50,
-- a second roll) doesn't count. rolls: { { n, r, lo, hi } } -> sorted { { n, r, spec } } and the winner.
function ns.scoreRolls(rolls)
  local seen, out = {}, {}
  for _, r in ipairs(rolls) do
    if not seen[r.n] and r.lo == 1 and (r.hi == 100 or r.hi == 99) then
      seen[r.n] = true -- a second roll doesn't count
      out[#out + 1] = { n = r.n, r = r.r, spec = r.hi == 100 and "ms" or "os" }
    end
  end
  table.sort(out, function(x, y)
    if x.spec ~= y.spec then return x.spec == "ms" end
    return x.r > y.r
  end)
  return out, out[1]
end

-- An award: kept and told to the guild ("A" line).
local function addAward(a)
  local list = ns.awardLog()
  for i = #list, math.max(1, #list - 40), -1 do
    local x = list[i]
    if x.it == a.it and x.n == a.n and math.abs((x.t or 0) - a.t) <= 120 then return false end
  end
  list[#list + 1] = a
  while #list > 500 do table.remove(list, 1) end
  return true
end

function ns.recordAward(a)
  a.t, a.by = a.t or ns.now(), a.by or ns.selfName
  if not addAward(a) then return end
  local rolls = {}
  for _, r in ipairs(a.rolls or {}) do rolls[#rolls + 1] = r.n .. "=" .. r.r .. "+0" end
  -- Field 9 (empty) was the pity version's list of losing rolls; kept so the layout stays the same.
  ns.sendLine({ "A", a.t, a.n, a.it, a.q or 4, a.name or "", a.lane, a.spec or "", "", table.concat(rolls, ",") })
  ns.fire()
end

-- From a guildmate: only an officer's award counts (anyone could send one).
function ns.onAwardMessage(f, from)
  local t, id = tonumber(f[2]), tonumber(f[4])
  if not (t and id and f[3]) or math.abs(t - ns.now()) > 6 * 3600 then return end
  if not (ns.isOfficer and ns.isOfficer(from)) then return end
  local rolls = {}
  for n, r in (f[10] or ""):gmatch("([^,=]+)=(%d+)") do rolls[#rolls + 1] = { n = n, r = tonumber(r) } end
  local lane = (f[7] == "roll" or f[7] == "given") and f[7] or "council"
  if addAward({ t = t, n = f[3], it = id, q = tonumber(f[5]), name = f[6] ~= "" and f[6] or nil, lane = lane,
    spec = f[8] == "os" and "os" or "ms", rolls = rolls, by = from }) then ns.fire() end
end

-- An officer's correction to how a drop went: "roll", "council", "given", or "none" (no award). Kept on the award
-- (fixedBy) and told to the guild ("AF", t, item, winner, lane); only an officer's correction counts. Older addons
-- ignore AF lines.
local function applyFix(t, it, n, lane, by)
  local list = ns.awardLog()
  for i = #list, 1, -1 do
    local a = list[i]
    if a.it == it and a.n == n and math.abs((a.t or 0) - t) <= 600 then
      if lane == "none" then table.remove(list, i) else a.lane, a.fixedBy = lane, by end
      return true
    end
  end
  if lane == "none" then return false end
  list[#list + 1] = { t = t, it = it, n = n, lane = lane, spec = "ms", rolls = {}, by = by, fixedBy = by }
  return true
end

function ns.fixAward(e, lane)
  if not (ns.isOfficer and ns.isOfficer(ns.selfName)) then return end
  applyFix(e.t, e.it, e.n, lane, ns.selfName)
  ns.sendLine({ "AF", e.t, e.it, e.n, lane })
  ns.fire()
end

function ns.onAwardFixMessage(f, from)
  local t, it, lane = tonumber(f[2]), tonumber(f[3]), f[5]
  if not (t and it and f[4]) or not (lane == "roll" or lane == "council" or lane == "given" or lane == "none") then return end
  if t > ns.now() + 3600 then return end
  if not (ns.isOfficer and ns.isOfficer(from)) then return end
  if applyFix(t, it, f[4], lane, from) then ns.fire() end
end

-- The award for a drop in the loot log (same item, same winner, a few minutes apart).
function ns.awardFor(e)
  local list = ns.awardLog()
  for i = #list, 1, -1 do
    local a = list[i]
    if a.it == e.it and a.n == e.n and math.abs((a.t or 0) - (e.t or 0)) <= 600 then return a end
  end
end
