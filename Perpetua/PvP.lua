-- Hit list: the enemy players this character killed and the ones who killed it in the open world, plus duels won and
-- lost (anyone, guildmates included). Battlegrounds and arenas don't count: open-world kills mean more (owner,
-- 2026-11-14; 2.19.0 kept a battleground list, which stays in PerpetuaCharDB.hits.bg but is no longer shown or sent).
-- Shown on the Hit List page and on the site (perpetua.gg/hit-list).
--
-- Forever closes the combat log to addons (COMBAT_LOG_EVENT_UNFILTERED has no payload), so this works the way the
-- Forever port of Spy does, which counted kills and deaths fine on the live client:
--   * a kill is PARTY_KILL with us (or our pet) as the attacker: killing blows only, by the owner's choice. The game
--     may not send PARTY_KILL for a pet's killing blow at all (a warlock's report on Forever Spy: the succubus's kills
--     went missing), so, as Spy does, an enemy player our pet had targeted in the last few seconds who dies with no
--     PARTY_KILL naming him is our kill too. The death comes from UNIT_DIED, or from seeing him dead on a unit
--     (target, nameplate) for clients without that event;
--   * a death is PLAYER_DEAD, the killer read from the death recap (C_DeathRecap) a moment later, or, when the
--     recap can't say, the one enemy player who had us targeted when we fell (two or more: nobody gets it).
--   * a duel is the game's own system message ("A has defeated B in a duel", "A has fled from B in a duel": fleeing
--     loses), counted only when it names us; the opponent's class, level and guild from the unit we challenged or
--     were challenged by, or any unit of that name in sight.
-- Names come from the units we've seen (nameplates, target, mouseover), because GetPlayerInfoByGUID doesn't give
-- the surname. Any value can be secret; ns.readable turns those into nil.
--
-- Saved per character (PerpetuaCharDB.hits). What goes in the profile is the top five of each list and the totals.
-- A kill doesn't re-send the profile on the spot: the hit list is left out of the profile's fingerprint, and a
-- stamp (hv) that moves at most every 15 minutes, never inside a battleground, makes guild sync pick it up.
local _, ns = ...
local readable, text, num, try = ns.readable, ns.text, ns.num, ns.try

local TOP = 5                 -- per list, in the profile
local KEEP = 200              -- names kept per list; the least-hit, oldest go first
local FLUSH_EVERY = 15 * 60   -- seconds between hit-list re-sends
local RECAP_DELAYS = { 0.5, 2 } -- the death recap is filled in shortly after PLAYER_DEAD
local SEEN_LIMIT = 1000
local PET_WINDOW = 4          -- seconds since our pet last had him targeted, for a death to be the pet's kill
local KILL_WAIT = 0.5         -- wait this long for a PARTY_KILL before calling a death the pet's kill
local KILL_MATCH = 3          -- a PARTY_KILL this close to the death settles who killed him

local function db()
  local h = PerpetuaCharDB.hits
  if type(h) ~= "table" or h.v ~= 1 then h = { v = 1 }; PerpetuaCharDB.hits = h end
  for _, mode in ipairs({ "world", "duel" }) do
    h[mode] = h[mode] or { k = {}, d = {}, nk = 0, nd = 0 }
  end
  return h
end

local function instanceKind()
  local _, kind = try(IsInInstance)
  return readable(kind)
end
local function inBattleground()
  local kind = instanceKind()
  return kind == "pvp" or kind == "arena"
end

-- "world", or nil where we don't count: battlegrounds and arenas (by choice), dungeons and raids (no enemy players
-- there, and mind control would confuse it).
local function mode()
  local kind = instanceKind()
  if kind == nil or kind == "none" then return "world" end
end

-- ---------- who's who ----------

local seen, seenCount = {}, 0 -- GUID -> { n = full name, c = class, l = level, g = guild, f = faction }

-- A player unit as { n, c, l, g, f } (old: what we knew before, for what the client won't say right now), and its GUID.
local function describe(unit, old)
  if not readable(UnitExists(unit)) or not readable(UnitIsPlayer(unit)) then return end
  local first, surname = UnitName(unit)
  first = text(first)
  if not first then return end
  local _, classFile = try(UnitClass, unit)
  local level = num(try(UnitLevel, unit))
  return {
    n = ns.fullName(first, ns.FOREVER and text(surname) or nil),
    c = text(classFile), l = level and level > 0 and level or (old and old.l) or nil,
    g = text(try(GetGuildInfo, unit)) or (old and old.g), f = text(try(UnitFactionGroup, unit)),
  }, text(UnitGUID(unit))
end

local function remember(unit)
  if not readable(UnitExists(unit)) or not readable(try(UnitIsEnemy, "player", unit)) then return end
  local guid = text(UnitGUID(unit))
  if not guid then return end
  local old = seen[guid]
  local who = describe(unit, old)
  if not who then return end
  if not old then
    if seenCount >= SEEN_LIMIT then seen, seenCount = {}, 0 end
    seenCount = seenCount + 1
  end
  seen[guid] = who
end

-- What we know about a player GUID, or nil for anything that isn't an enemy player.
local function whoIs(guid)
  guid = text(guid)
  if not guid or not guid:find("^Player%-") then return nil end
  if seen[guid] then return seen[guid] end
  local _, classFile, _, _, _, name = try(GetPlayerInfoByGUID, guid)
  name = text(name)
  if not name then return nil end
  return { n = name, c = text(classFile) }
end

local function isMine(guid)
  return guid == text(UnitGUID("player")) or guid == text(UnitGUID("pet"))
end

-- ---------- recording ----------

local function prune(list)
  local count, worst, worstKey = 0, nil, nil
  for key, r in pairs(list) do
    count = count + 1
    if not worst or r.x < worst.x or (r.x == worst.x and (r.t or 0) < (worst.t or 0)) then worst, worstKey = r, key end
  end
  if count > KEEP and worstKey then list[worstKey] = nil end
end

local flushTry -- below

local function record(kind, who, where)
  local h = db()
  local bucket = h[where]
  if kind == "k" then bucket.nk = bucket.nk + 1 else bucket.nd = bucket.nd + 1 end
  if who and who.n then
    local list = bucket[kind]
    local r = list[who.n]
    -- Seen by first name only before (GetPlayerInfoByGUID), and now with the surname: fold the old entry in.
    local first = who.n:match("^(%S+) ")
    if not r and first and list[first] and (not who.c or list[first].c == who.c) then
      r = list[first]; list[first] = nil
    end
    r = r or { x = 0 }
    list[who.n] = r
    r.x, r.t = r.x + 1, ns.now()
    r.c, r.l, r.g = who.c or r.c, who.l or r.l, who.g or r.g
    prune(list)
  end
  h.dirty = true
  ns.lastHit = { kind = kind, name = who and who.n, where = where, at = ns.now() } -- for /ppta hits
  flushTry()
  ns.refreshUI()
end

-- An enemy player, in a place we count, who isn't on our side (a duel can't kill, but mind control and the like can).
local function enemyVictim(victim)
  local where = mode()
  if not where then return end
  local who = whoIs(victim)
  if not who then return end
  local mine = text(try(UnitFactionGroup, "player"))
  if who.f and mine and who.f == mine then return end
  return who, where
end

local partyKills = {} -- victim GUID -> GetTime() a PARTY_KILL named him (anyone's), so the pet check doesn't count him twice

local function onPartyKill(attacker, victim)
  attacker, victim = text(attacker), text(victim)
  if victim then partyKills[victim] = GetTime() end
  if not (attacker and victim) or not isMine(attacker) then return end
  local who, where = enemyVictim(victim)
  if who then record("k", who, where) end
end

-- ---------- pet kills without PARTY_KILL ----------

local petTargets = {} -- victim GUID -> GetTime() our pet last had him targeted

local function notePetTarget()
  local guid = text(try(UnitGUID, "pettarget"))
  if guid and guid:find("^Player%-") then petTargets[guid] = GetTime() end
  -- Keep it small: nobody older than a minute.
  local now = GetTime()
  for g, at in pairs(petTargets) do if now - at > 60 then petTargets[g] = nil end end
  for g, at in pairs(partyKills) do if now - at > 60 then partyKills[g] = nil end end
end

-- Someone died (by GUID). If our pet was on him just now and no PARTY_KILL turns up, the kill is ours.
local function onUnitDied(guid)
  guid = text(guid)
  local at = guid and petTargets[guid]
  if not at then return end
  local died = GetTime()
  if died - at > PET_WINDOW then return end
  petTargets[guid] = nil -- once per death, whichever way we heard of it
  local who, where = enemyVictim(guid)
  if not who then return end
  C_Timer.After(KILL_WAIT, function()
    local kill = partyKills[guid]
    if kill and math.abs(kill - died) <= KILL_MATCH then return end -- the game said who killed him
    record("k", who, where)
    ns.lastHit.pet = true
  end)
end

-- Without UNIT_DIED: a unit we can see, dead, that our pet was on.
local function checkDead(unit)
  if not next(petTargets) then return end
  local guid = text(try(UnitGUID, unit))
  if guid and petTargets[guid] and readable(try(UnitIsDead, unit)) then onUnitDied(guid) end
end

-- ---------- deaths ----------

local lastRecapID

local function recapID()
  local link = text(try(C_DeathRecap and C_DeathRecap.GetRecapLink))
  return link and tonumber(link:match("death:(%d+)"))
end

-- The killing blow of the latest death recap: who, or nil and why not.
local function killerFromRecap()
  if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil, "unavailable" end
  local id = recapID()
  if id and id == lastRecapID then return nil, "stale" end
  lastRecapID = id -- this recap belongs to this death now, read or not
  local events = try(C_DeathRecap.GetRecapEvents)
  if type(events) ~= "table" or (issecrettable and issecrettable(events)) then return nil, "unreadable" end
  local e = events[1]
  if type(e) ~= "table" or (issecrettable and issecrettable(e)) then return nil, "empty" end
  local stamp = num(e.timestamp)
  if stamp and stamp > 1e9 and math.abs(time() - stamp) > 60 then return nil, "stale" end
  if readable(e.hideCaster) then return nil, "hidden" end
  local guid = text(e.sourceGUID)
  if not (guid and guid:find("^Player%-")) then return nil, "no player" end -- a creature, a fall, a pet
  local who = whoIs(guid)
  if who and not who.f then
    local name = text(e.sourceName)
    if name and not who.n then who.n = name end
  end
  if not (who and who.n) then return nil, "no name" end
  if who.f and who.f == text(try(UnitFactionGroup, "player")) then return nil, "own side" end
  return who, "recap"
end

local UNKNOWN = { unavailable = true, unreadable = true, empty = true, stale = true, hidden = true }

-- The enemy players who have us targeted right now (taken at the moment of death).
local function suspects()
  local out, found = {}, {}
  local units = { "target", "focus", "mouseover" }
  for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
  for _, unit in ipairs(units) do
    if readable(UnitExists(unit)) and readable(UnitIsPlayer(unit)) and readable(try(UnitIsEnemy, "player", unit))
      and readable(try(UnitIsUnit, unit .. "target", "player")) then
      remember(unit)
      local guid = text(UnitGUID(unit))
      if guid and seen[guid] and not found[guid] then found[guid] = true; out[#out + 1] = seen[guid] end
    end
  end
  return out
end

local function resolveDeath(where, targeting, attempt)
  local who, why = killerFromRecap()
  if not who and why == "stale" and attempt < #RECAP_DELAYS then
    C_Timer.After(RECAP_DELAYS[attempt + 1] - RECAP_DELAYS[attempt], function() pcall(resolveDeath, where, targeting, attempt + 1) end)
    return
  end
  if not who and UNKNOWN[why] and #targeting == 1 then who, why = targeting[1], "targeting" end
  ns.lastDeath = { why = why, name = who and who.n, at = ns.now() }
  if who then record("d", who, where) end -- a death nobody gets (a mob, a fall) isn't a PvP death
end

local function onDead()
  local where = mode()
  if not where then return end
  local targeting = suspects()
  C_Timer.After(RECAP_DELAYS[1], function() pcall(resolveDeath, where, targeting, 1) end)
end

-- ---------- duels ----------

-- Blizzard's duel messages as patterns, with which capture is the winner (%1$s is the winner; where it lands in the
-- sentence differs by language).
local function duelPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local order = {}
  local p = fmt:gsub("%%(%d)%$s", function(i) order[#order + 1] = tonumber(i); return "%s" end)
  if #order == 0 then order = { 1, 2 } end
  p = p:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%s", "(.+)")
  local winner = order[1] == 1 and 1 or 2
  -- English says it outright: "X has fled from Y" means Y won, whichever way the arguments are numbered.
  if fmt:find(" has fled from ", 1, true) then winner = 2 end
  return { p = "^" .. p .. "$", winner = winner }
end
-- The game fills both in with (winner, loser).
local DUEL_MESSAGES = {
  duelPattern(DUEL_WINNER_KNOCKOUT or "%1$s has defeated %2$s in a duel"),
  duelPattern(DUEL_WINNER_RETREAT or "%2$s has fled from %1$s in a duel"),
}

local opponent -- { who, at }: the player we last challenged or were challenged by

local function sameName(name, who)
  if not (name and who and who.n) then return false end
  return who.n == name or who.n:match("^(%S+)") == name or name:match("^(%S+)") == who.n
end

-- A unit in sight with this name (the message may give the first name only, or "First Surname").
local function whoByName(name)
  if opponent and ns.now() - opponent.at < 600 and sameName(name, opponent.who) then return opponent.who end
  local units = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
  for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
  for _, unit in ipairs(units) do
    local first = readable(UnitExists(unit)) and text(UnitName(unit))
    if first and (first == name or first == name:match("^(%S+)")) then
      local who = describe(unit)
      if who then return who end
    end
  end
  return { n = name }
end

local function noteOpponent(unit)
  local who = describe(unit)
  if who then opponent = { who = who, at = ns.now() } end
end

local function onDuelRequested(name)
  name = ns.playerKey(text(name))
  if not name then return end
  local who = whoByName(name)
  opponent = { who = who, at = ns.now() }
end

local function onSystemMessage(msg)
  msg = text(msg)
  if not msg then return end
  local first, surname = UnitName("player")
  first = text(first)
  local me = first and ns.fullName(first, ns.FOREVER and text(surname) or nil)
  for _, m in ipairs(DUEL_MESSAGES) do
    local a, b = msg:match(m.p)
    if a then
      a, b = ns.playerKey(a), ns.playerKey(b)
      local winner, loser = a, b
      if m.winner == 2 then winner, loser = b, a end
      local isMe = function(n) return n and (n == first or n == me) end
      if isMe(winner) and loser then record("k", whoByName(loser), "duel")
      elseif isMe(loser) and winner then record("d", whoByName(winner), "duel") end
      return
    end
  end
end

-- ---------- for the profile ----------

-- The profile's keys, in the order shown, with their words (the site has the same list in perpetua.js).
ns.HIT_MODES = {
  { key = "w", label = "Open world", nk = "killing blows", nd = "deaths", k = "Killed most", d = "Killed by most" },
  { key = "du", label = "Duels", nk = "wins", nd = "losses", k = "Beat most", d = "Lost to most" },
}

local function top(list)
  local rows = {}
  for name, r in pairs(list) do rows[#rows + 1] = { n = name, x = r.x, c = r.c, l = r.l, g = r.g, t = r.t } end
  table.sort(rows, function(a, b)
    if a.x ~= b.x then return a.x > b.x end
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
    return a.n < b.n
  end)
  while #rows > TOP do table.remove(rows) end
  return rows
end

-- { w = { k, d, nk, nd }, du = { ... } }, or nil before the first kill or death. For duels k is the
-- players beaten and nk the wins, d and nd the losses.
function ns.hitsForProfile()
  local h = PerpetuaCharDB and PerpetuaCharDB.hits
  if type(h) ~= "table" or h.v ~= 1 then return nil end
  local out
  for where, key in pairs({ world = "w", duel = "du" }) do
    local m = h[where]
    if m and (m.nk > 0 or m.nd > 0) then
      out = out or {}
      out[key] = { k = top(m.k), d = top(m.d), nk = m.nk, nd = m.nd }
    end
  end
  return out
end

-- What goes in the profile: the hit list as it was at the last flush, not as it is now. The profile's version (and
-- its time stamp, which the site uses to pick the newest copy) only moves when the stamp does, so between flushes
-- every guildmate, and every officer's sync app, must hold the same hits for the same version. Sending the live list
-- let two copies with the same time stamp disagree, and the site showed whichever was uploaded last. You still see
-- your own live numbers in game (ns.hitsForProfile).
function ns.hitsForSend()
  local h = PerpetuaCharDB and PerpetuaCharDB.hits
  if type(h) ~= "table" or h.v ~= 1 then return nil end
  if h.flushed and h.sent == nil then h.sent = ns.hitsForProfile() or false end -- saved before 2.21: start from now
  return h.sent or nil
end

-- The stamp that goes in the profile's fingerprint.
function ns.hitsVersion()
  local h = PerpetuaCharDB and PerpetuaCharDB.hits
  return type(h) == "table" and h.flushed or nil
end

-- New hits go out with the next profile send once 15 minutes have passed since the last time, outside battlegrounds
-- (every kill there would have the guild asking for the profile mid-fight).
function flushTry()
  local h = PerpetuaCharDB and PerpetuaCharDB.hits
  if type(h) ~= "table" or not h.dirty or inBattleground() then return end
  if h.flushed and ns.now() - h.flushed < FLUSH_EVERY then return end
  h.flushed, h.dirty = ns.now(), nil
  h.sent = ns.hitsForProfile() or false -- the snapshot this stamp stands for
  if ns.scheduleRefresh then ns.scheduleRefresh(10) end
end

-- ---------- events ----------

local frame = CreateFrame("Frame")
for _, e in ipairs({ "PARTY_KILL", "PLAYER_DEAD", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
  "PLAYER_FOCUS_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "DUEL_REQUESTED", "CHAT_MSG_SYSTEM",
  "UNIT_DIED", "UNIT_HEALTH", "UNIT_PET" }) do
  pcall(frame.RegisterEvent, frame, e)
end
pcall(frame.RegisterUnitEvent, frame, "UNIT_TARGET", "pet")
frame:SetScript("OnEvent", function(_, event, a, b)
  if ns.locked and ns.locked() then return end
  if event == "PARTY_KILL" then pcall(onPartyKill, a, b)
  elseif event == "UNIT_DIED" then pcall(onUnitDied, a)
  elseif event == "UNIT_HEALTH" then pcall(checkDead, a)
  elseif event == "UNIT_TARGET" or event == "UNIT_PET" then pcall(notePetTarget)
  elseif event == "PLAYER_DEAD" then pcall(onDead)
  elseif event == "NAME_PLATE_UNIT_ADDED" then pcall(remember, a)
  elseif event == "PLAYER_TARGET_CHANGED" then pcall(remember, "target"); pcall(checkDead, "target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then pcall(remember, "mouseover")
  elseif event == "PLAYER_FOCUS_CHANGED" then pcall(remember, "focus")
  elseif event == "DUEL_REQUESTED" then pcall(onDuelRequested, a)
  elseif event == "CHAT_MSG_SYSTEM" then pcall(onSystemMessage, a)
  else
    -- Leaving a battleground (or logging in with hits waiting): send what's new. A recap left over from before a
    -- /reload belongs to an earlier death.
    if event == "PLAYER_ENTERING_WORLD" and lastRecapID == nil then lastRecapID = recapID() or false end
    C_Timer.After(5, function() pcall(flushTry) end)
  end
end)
C_Timer.NewTicker(300, function() pcall(flushTry) end)
-- Challenging someone: StartDuel("target") from the unit menu or /duel.
if hooksecurefunc and StartDuel then hooksecurefunc("StartDuel", function(unit) pcall(noteOpponent, unit or "target") end) end

ns.hitsForTest = { onPartyKill = onPartyKill, onUnitDied = onUnitDied, notePetTarget = notePetTarget, checkDead = checkDead, onDead = onDead, remember = remember, seen = function() return seen end,
  resolveDeath = resolveDeath, flush = function() return flushTry() end, onSystemMessage = onSystemMessage,
  onDuelRequested = onDuelRequested, noteOpponent = noteOpponent }
