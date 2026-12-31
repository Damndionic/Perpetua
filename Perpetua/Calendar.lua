-- Raid calendar in game. The site is the source: an officer's Perpetua app writes it into SiteData.lua (loaded at
-- login and /reload), and the addon passes it around the guild as part "C" of guild sync. Only a calendar sent
-- by an officer (by guild rank) is accepted, so nobody can post fake raids.
--
-- Signing up in game stores the choice on this character (PerpetuaCharDB.signups) and sends it with the
-- character's profile; guild sync takes it to the site, where a newer sign-up made on the site wins.
local _, ns = ...

-- ---------- officers ----------

local rankCache, rankCacheAt = {}, 0

local function refreshRanks()
  wipe(rankCache)
  for i = 1, (ns.try(GetNumGuildMembers) or 0) do
    local full, rankName, rankIndex = ns.try(GetGuildRosterInfo, i)
    local key = ns.playerKey(ns.readable(full))
    if key then rankCache[key] = { index = ns.num(rankIndex), name = ns.text(rankName) } end
  end
  rankCacheAt = GetTime()
end

-- In the guild right now? true / false, or nil while the roster hasn't loaded (don't throw anything away then).
function ns.isGuildMember(name)
  if GetTime() - rankCacheAt > 60 or not next(rankCache) then refreshRanks() end
  if not next(rankCache) then
    ns.try(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster)
    return nil
  end
  return name ~= nil and rankCache[name] ~= nil
end

-- Guild Master and the rank below it, or a rank with "officer" in its name ("Officer", "Sr. Officer"). Not just any
-- name with "leader" or "master" in it: "Raid Leader", "Quartermaster" and "Loot Master" aren't officers.
function ns.isOfficer(name)
  if GetTime() - rankCacheAt > 60 then refreshRanks() end
  local r = rankCache[name]
  if not r then
    ns.try(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster) -- ask for the roster; next time it'll be there
    return false
  end
  if r.index and r.index <= 1 then return true end
  local n = (r.name or ""):lower()
  return n:find("officer") ~= nil
end

-- ---------- the calendar ----------

local function store()
  local g = PerpetuaDB.guilds and PerpetuaDB.guilds[ns.guildName() or "No guild"]
  if not g then ns.players(); g = PerpetuaDB.guilds[ns.guildName() or "No guild"] end
  return g
end

-- { t = when the site made it, events = { { id, title, instance, t, dur, size, notes, cancelled, signups = {...} } } }
function ns.calendar()
  return store().calendar
end

-- Raids in the next week that aren't cancelled (the count on the Calendar button).
function ns.upcomingRaids()
  local c, now, n = ns.calendar(), ns.now(), 0
  for _, e in ipairs(c and c.events or {}) do
    local t = tonumber(e.t)
    -- cancelled is 1 or 0 from the site, and 0 is true in Lua: compare, don't test.
    if t and e.cancelled ~= 1 and t > now - 3600 and t < now + 7 * 86400 then n = n + 1 end
  end
  return n
end

-- Raids in the next week you haven't answered (here or on the site): the diamond on the Calendar button.
function ns.unsignedRaids()
  local c, now, out = ns.calendar(), ns.now(), {}
  local mine = PerpetuaCharDB and PerpetuaCharDB.signups or {}
  for _, e in ipairs(c and c.events or {}) do
    local t = tonumber(e.t)
    if t and e.cancelled ~= 1 and t > now and t < now + 7 * 86400 and not (mine[e.id] and mine[e.id].s) then
      local answered = false
      for _, s in ipairs(ns.eventSignups(e)) do if s.n == ns.selfName and s.s then answered = true end end
      if not answered then out[#out + 1] = e end
    end
  end
  table.sort(out, function(a, b) return a.t < b.t end)
  return out
end

function ns.calendarVersion()
  local c = ns.calendar()
  return c and c.t and tostring(c.t) or nil
end

local function valid(cal)
  return type(cal) == "table" and tonumber(cal.t) and type(cal.events) == "table"
end

-- A calendar from SiteData.lua (this computer runs the Perpetua app) or from an officer in the guild.
function ns.adoptCalendar(cal)
  if not valid(cal) then return false end
  -- Not before the guild's name is known (it'd be filed under "No guild"), and not one stamped in the future:
  -- a bad clock would make it "newer" than every real calendar after it.
  if not ns.guildName() or cal.t > ns.now() + 86400 then return false end
  local cur = ns.calendar()
  if cur and (cur.t or 0) >= cal.t then return false end
  store().calendar = cal
  -- Raids this officer made in game that the site has now made: stop sending them.
  if ns.prunePendingRaids() then ns.scheduleRefresh(2) end
  ns.fire()
  return true
end

function ns.loadSiteCalendar()
  if PerpetuaSiteData and ns.adoptCalendar(PerpetuaSiteData) then ns.announce() end
end

-- ---------- sign-ups ----------

local STATUSES = { coming = true, tentative = true, absent = true }

-- roles: { [role] = true } for every role ticked; prefer: the spec's role, the main one when it's ticked.
-- Saved as r = main role (what older sites read) and rs = all of them ("Tank,Off Tank").
function ns.signUp(eventId, status, roles, prefer)
  if not STATUSES[status] then return end
  local class = select(2, UnitClass("player"))
  local list, main = ns.orderRoles(class, roles or {}, prefer)
  if not main then main = ns.classRoles(class)[1]; list = { main } end
  PerpetuaCharDB.signups = PerpetuaCharDB.signups or {}
  PerpetuaCharDB.signups[eventId] = { s = status, r = main, rs = table.concat(list, ","), t = ns.now() }
  ns.sendSignup(eventId, PerpetuaCharDB.signups[eventId])
  ns.refreshSelf()
end

-- A guildmate's sign-up, sent the moment they made it (Comm.lua, message U). Kept beside their profile, which brings
-- the same one later. Only ever their own: the sender is who the server says it is.
function ns.onSignupMessage(f, from)
  local id, status, t = tonumber(f[2]), f[3], tonumber(f[6])
  if not (id and STATUSES[status] and t) or t > ns.now() + 300 then return end
  local class = f[7]
  if not (class and ns.CLASS_ROLES[class]) then return end
  local ticked = {}
  for role in (f[5] or ""):gmatch("[^,]+") do ticked[role] = true end
  local list, main = ns.orderRoles(class, ticked, f[4]) -- drops anything that isn't a role this class can take
  if not main then return end
  local players = ns.players()
  local rec = players[from] or {}
  players[from] = rec
  rec.class = rec.class or class
  rec.su = rec.su or {}
  for k, s in pairs(rec.su) do if ns.now() - (s.t or 0) > 60 * 86400 then rec.su[k] = nil end end
  local cur = rec.su[id]
  if cur and cur.t >= t then return end
  rec.su[id] = { e = id, s = status, r = main, rs = table.concat(list, ","), t = t }
  ns.fire()
end

-- This character's sign-ups for raids that haven't finished, for its profile.
function ns.mySignups()
  local out, cal = {}, ns.calendar()
  local ends = {}
  for _, e in ipairs(cal and cal.events or {}) do ends[e.id] = (e.t or 0) + (e.dur or 180) * 60 end
  for id, s in pairs(PerpetuaCharDB.signups or {}) do
    local finish = ends[tonumber(id)]
    if finish and finish < ns.now() then PerpetuaCharDB.signups[id] = nil
    elseif not finish and ns.now() - (s.t or 0) > 30 * 86400 then PerpetuaCharDB.signups[id] = nil
    else out[#out + 1] = { e = tonumber(id), s = s.s, r = s.r, rs = s.rs, t = s.t } end
  end
  table.sort(out, function(a, b) return a.e < b.e end)
  return out
end

-- Is a sign-up made in game newer than what the site's calendar says about that player?
-- The calendar's own time can't answer that: it's when the site was asked, and a sign-up made before then may still
-- be waiting for an officer's /reload to take it there. Hiding it made people vanish from the list (until 2.34).
-- site: their entry in the calendar, with u = when it was made (a calendar from before the site sent u has none).
local WITHDRAWN_AFTER = 86400
local function newerThanSite(s, site, key, cal, known)
  local t, calT = s.t or 0, cal and cal.t or 0
  if site then return t > (site.u or calT) end
  -- Not on the site's list. Someone the site doesn't know never will be. For the rest, after a day it isn't on its
  -- way any more: they took it back on the site.
  return t > calT - WITHDRAWN_AFTER or not known[key]
end

-- Who's coming to an event: the site's list, updated with sign-ups made in game that the site doesn't have yet
-- (from guildmates' messages and profiles, and this character's own).
function ns.eventSignups(e)
  local cal = ns.calendar()
  -- Names are matched without their capitals: the site can have "Ana TV" where the game says "Ana Tv".
  local byName, site, known = {}, {}, {}
  for _, n in ipairs(cal and cal.roster or {}) do known[n:lower()] = true end
  local me = ns.selfName and ns.selfName:lower()
  for _, s in ipairs(e.signups or {}) do
    local key = s.n:lower()
    byName[key] = { n = key == me and ns.selfName or s.n, c = s.c, s = s.s, r = s.r, rs = s.rs, l = s.l }
    site[key] = s
  end
  local best = {} -- name -> their newest in-game sign-up for this raid
  local function consider(name, s, class, alts)
    local key = name:lower()
    if s and (not best[key] or (s.t or 0) > (best[key].s.t or 0)) then best[key] = { n = name, s = s, c = class, alts = alts } end
  end
  for name, rec in pairs(ns.players()) do
    if type(rec) == "table" and name:lower() ~= me then
      local p = rec.profile
      for _, s in ipairs(p and p.signups or {}) do if s.e == e.id then consider(name, s, rec.class, p.alts) end end
      consider(name, rec.su and rec.su[e.id], rec.class, p and p.alts)
    end
  end
  if me then
    local _, class = UnitClass("player") -- a third value follows (the class number): it must not reach consider's alts
    consider(ns.selfName, PerpetuaCharDB.signups and PerpetuaCharDB.signups[e.id], class)
  end
  for key, b in pairs(best) do
    local s = b.s
    local show = newerThanSite(s, site[key], key, cal, known)
    -- The site keeps one sign-up per person: a newer one on another of their characters replaced this one.
    if show and not site[key] then
      for _, a in ipairs(b.alts or {}) do
        local other = a.n and site[ns.fullName(a.n, a.s):lower()]
        if other and (other.u or cal.t or 0) >= (s.t or 0) then show = false end
      end
    end
    if show then
      local cur = byName[key] or { n = b.n, c = b.c }
      cur.s, cur.r, cur.rs, cur.game = s.s, s.r, s.rs, true
      byName[key] = cur
    end
  end
  local list = {}
  for _, s in pairs(byName) do list[#list + 1] = s end
  table.sort(list, function(a, b) return a.n < b.n end)
  return list
end

-- ---------- raids made in game ----------
-- An officer's new raid waits in PerpetuaCharDB.raids and rides along with this character's profile, so guild
-- sync carries it to whoever runs the Perpetua app; the site makes the raid (and its Discord event) from it
-- (worker/raids.js applyAddonRaids). Once the site's calendar comes back with the raid's key, the wait is over.
-- The site only accepts it if this character's owner is also an officer on Discord.

-- { k, title, instance, t, dur, size, notes, w (weeks), made }
function ns.pendingRaids()
  PerpetuaCharDB.raids = PerpetuaCharDB.raids or {}
  return PerpetuaCharDB.raids
end

-- Drops raids the site has made (its calendar carries their key) and ones whose start has passed.
function ns.prunePendingRaids()
  local list, cal = ns.pendingRaids(), ns.calendar()
  local made = {}
  for _, e in ipairs(cal and cal.events or {}) do if e.gk then made[e.gk] = true end end
  local changed = false
  for i = #list, 1, -1 do
    local r = list[i]
    if made[(ns.selfName or "") .. ":" .. r.k] or (r.t or 0) < ns.now() - 3600 then table.remove(list, i); changed = true end
  end
  return changed
end

-- The part of the profile the site reads.
function ns.raidsForProfile()
  ns.prunePendingRaids()
  local out = {}
  for _, r in ipairs(ns.pendingRaids()) do
    out[#out + 1] = { k = r.k, title = r.title, instance = r.instance, t = r.t, dur = r.dur, size = r.size, notes = r.notes, w = r.w }
  end
  return out
end

function ns.createRaid(r)
  if not ns.isOfficer(ns.selfName) then return false, "Only officers can schedule raids." end
  if not (r.t and r.t > ns.now()) then return false, "Pick a time in the future." end
  local list = ns.pendingRaids()
  if #list >= 10 then return false, "Ten raids are already waiting for the site. Sync first." end
  r.k = tostring(ns.now()) .. "-" .. math.random(1000, 9999)
  r.made = ns.now()
  list[#list + 1] = r
  ns.refreshSelf()
  return true
end

function ns.cancelPendingRaid(k)
  local list = ns.pendingRaids()
  for i = #list, 1, -1 do if list[i].k == k then table.remove(list, i) end end
  ns.refreshSelf()
end
