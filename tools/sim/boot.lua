-- Starting the simulator: SavedVariables (your beta copy, or what the last /reload in the sim saved), the world
-- built from them (you, the roster, guild chat history, raids on the site calendar, some loot), then the addon's
-- files in .toc order and the login events, the way the game does it.
local SIM = SIM
local floor = math.floor

-- days_from_civil: UTC epoch seconds for a calendar date and time (os.time works in local time).
local function timegm(y, m, d, h, mi)
  y = m <= 2 and y - 1 or y
  local era = floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
  return ((era * 146097 + doe - 719468) * 86400) + (h or 0) * 3600 + (mi or 0) * 60
end
SIM.timegm = timegm

-- US Eastern: daylight time until the first Sunday in November (2am).
local function easternOffset(utc)
  local t = os.date("!*t", utc)
  local function firstSunday(y, m) local w = os.date("!*t", timegm(y, m, 1, 12)).wday return 1 + (8 - w) % 7 end
  local startDST = timegm(t.year, 3, firstSunday(t.year, 3) + 7, 7)
  local endDST = timegm(t.year, 11, firstSunday(t.year, 11), 6)
  return (utc >= startDST and utc < endDST) and -4 * 3600 or -5 * 3600
end
SIM.easternOffset = easternOffset

function SIM.parseToc(text)
  local toc, files = {}, {}
  for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    local k, v = line:match("^##%s*([^:]+):%s*(.-)%s*$")
    if k then toc[k] = v
    elseif line:match("%.lua%s*$") and not line:match("^#") then files[#files + 1] = (line:gsub("%s+$", "")) end
  end
  SIM.toc = toc
  return files
end

-- ---------- the world, from the saved data ----------

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ZONES = { "Stormwind City", "Westfall", "Redridge Mountains", "Duskwood", "Ironforge", "Wetlands", "Stranglethorn Vale",
  "Barrow Deeps", "Hillsbrad Foothills", "Ashenvale", "Darkshore", "Loch Modan" }

local function seedWorld()
  local g = PerpetuaDB.guilds and PerpetuaDB.guilds[SIM.guildName]
  local players = g and g.players or {}
  -- You: the newest of your own characters in the guild.
  local me, meName
  for name, rec in pairs(players) do
    if type(rec) == "table" and rec.self and type(rec.profile) == "table" and rec.profile.char and (not me or (rec.heard or 0) > (me.heard or 0)) then
      me, meName = rec, name
    end
  end
  if me then
    local c = me.profile.char
    SIM.player = { first = c.name, surname = c.surname, classFile = c.classFile or me.class or "WARLOCK", race = c.race or "Human",
      raceFile = c.raceFile or "Human", level = c.level or me.level or 20, faction = c.faction or "Alliance",
      realm = c.realm or "Forever", guid = "Player-1-0000AAAA" }
  end
  -- The roster: everyone the guild data knows, then a few made-up members so the list scrolls.
  local seen, roster = {}, {}
  local function add(name, classFile, level)
    if seen[name] then return end
    seen[name] = true
    roster[#roster + 1] = { name = name:gsub(" ", "-"), classFile = classFile, level = level }
  end
  local myKey = SIM.player.first .. " " .. (SIM.player.surname or "")
  add(myKey, SIM.player.classFile, SIM.player.level)
  local names = {}
  for name in pairs(players) do names[#names + 1] = name end
  for name in pairs(g and g.roster or {}) do names[#names + 1] = name end
  for _, n in ipairs(PerpetuaSiteData and PerpetuaSiteData.roster or {}) do names[#names + 1] = n end
  table.sort(names)
  for _, name in ipairs(names) do
    local rec, r = players[name], g and g.roster and g.roster[name]
    add(name, (rec and rec.class) or (r and r.c) or CLASSES[(#name % 9) + 1], (rec and rec.level) or (r and r.l) or 10)
  end
  for _, m in ipairs(SIM.MEMBERS or {}) do add(m[1] .. " " .. m[2], m[3], m[5]) end
  local rankOf = {}
  for _, m in ipairs(SIM.MEMBERS or {}) do rankOf[m[1] .. "-" .. m[2]] = m[6] end
  for i, m in ipairs(roster) do
    m.rank = i == 1 and 0 or rankOf[m.name] or ((i % 5 == 0) and 4 or ((i % 3 == 0) and 2 or 3))
    if i > 1 and m.rank == 0 then m.rank = 1 end
    m.zone = ZONES[(i * 3) % #ZONES + 1]
    m.online = i == 1 or (i % 3 ~= 1 and i < 14)
    m.lastOnline = { 0, 0, (i % 6), (i * 5) % 24 }
    m.note = ({ "", "tank", "healer", "main", "alt of Soulphia", "PvP", "", "crafter: tailoring" })[(i % 8) + 1]
    m.onote = i % 4 == 0 and "trial ends 11/10" or ""
    m.guid = "Player-1-" .. string.format("%08X", 4096 + i)
  end
  SIM.roster = roster

  -- The site's calendar: raid nights Mon and Wed 8:30-11pm ET for three weeks, with sign-ups.
  local now = GetServerTime()
  local events, id = {}, 900
  local instances = { "Barrow Deeps", "Hyjal Summit", "Barrow Deeps", "Onyxia's Lair", "Barrow Deeps", "Hyjal Summit" }
  local statuses = { "coming", "coming", "coming", "tentative", "absent", "coming" }
  local roles = { WARRIOR = "Tank", PALADIN = "Healer", PRIEST = "Healer", DRUID = "Healer", SHAMAN = "Healer" }
  for day = -3, 21 do
    local utc = now + day * 86400
    local off = easternOffset(utc)
    local t = os.date("!*t", utc + off)
    if t.wday == 2 or t.wday == 4 then
      id = id + 1
      local inst = instances[(id % #instances) + 1]
      local start = timegm(t.year, t.month, t.day, 20, 30) - off
      local signups = {}
      for i, m in ipairs(roster) do
        if (i + id) % 3 ~= 0 and i <= 18 then
          signups[#signups + 1] = { n = m.name:gsub("%-", " "), c = m.classFile, s = statuses[(i + id) % #statuses + 1],
            r = roles[m.classFile] or "DPS", l = m.level }
        end
      end
      events[#events + 1] = { id = id, title = (t.wday == 2 and "Monday" or "Wednesday") .. " raid: " .. inst, instance = inst, t = start, dur = 150,
        size = inst == "Barrow Deeps" and 10 or (inst == "Onyxia's Lair" and 40 or 20),
        notes = "Bring flasks and food. Invites at 8:15, pull at 8:30. Loot: council for BiS, then rolls.", signups = signups,
        cancelled = (id % 11 == 0) or nil }
    end
  end
  PerpetuaSiteData = { t = now, events = events, roster = PerpetuaSiteData and PerpetuaSiteData.roster or {} }
  if PerpetuaSiteForums then PerpetuaSiteForums.t = now end

  -- Some loot from last week's raids (the beta never saw an epic).
  if g then
    g.loot = g.loot or {}
    if #g.loot == 0 then
      local drops = { { 18832, "Brutality Blade" }, { 16309, "Drakefire Amulet" }, { 18814, "Choker of the Fire Lord" },
        { 17076, "Bonereaver's Edge" }, { 16922, "Leggings of Transcendence" }, { 19019, "Thunderfury, Blessed Blade of the Windseeker" } }
      for i, d in ipairs(drops) do
        local who = roster[(i * 4) % #roster + 1].name:gsub("%-", " ")
        g.loot[#g.loot + 1] = { n = who, it = d[1], name = d[2], q = i == 6 and 5 or 4, z = "Barrow Deeps", t = now - 86400 * (2 + i), by = myKey }
        SIM.items[d[1]] = SIM.items[d[1]] or { name = d[2], q = i == 6 and 5 or 4, il = 66 + i }
        g.rolls = g.rolls or {}
        for j = 1, 4 do
          local r = roster[(i + j * 3) % #roster + 1].name:gsub("%-", " ")
          g.rolls[#g.rolls + 1] = { n = r, r = (i * 37 + j * 23) % 100 + 1, lo = 1, hi = 100, t = now - 86400 * (2 + i) - 30 - j }
        end
      end
    end
  end

  -- Guild chat history: yesterday and today.
  local chat = {
    { -26, "Mista-Dworf", "anyone up for Barrow Deeps tonight?" },
    { -25.9, "Soulphia-Lightbubble", "after I finish this quest chain" },
    { -25.5, "Tygrez-Raijin", "I'm in, need the shoulders" },
    { -25, myKey:gsub(" ", "-"), "raid signups are up on the site, sign up in /ppta too" },
    { -24.8, "Toasty-Time", "what time is invites?" },
    { -24.7, "Mista-Dworf", "8:15, pull 8:30" },
    { -6, "Soulphia-Moonsong", "anyone have a spare Linen Bag?" },
    { -5.8, "Damndionic-Huntard", "I can make some, tailoring 103" },
    { -2, "Angus-Mcspank", "lf tank for Deadmines" },
    { -1.5, "Tygrez-Hammersmith", "omw" },
    { -0.4, "Soulphia-Faryn", "grats on the Brutality Blade Mista!!" },
    { -0.3, "Mista-Dworf", "ty ty" },
  }
  for i, c in ipairs(chat) do
    local m = SIM.findMember(c[2]:gsub("%-", " ")) or { name = c[2], classFile = "WARRIOR" }
    local classId = ({ WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 })[m.classFile] or 1
    SIM.club.add("s-guild", m.name, classId, c[3], floor((now + c[1] * 3600) * 1000000) + i)
  end
  SIM.club.add("s-off", "Mista-Dworf", 7, "should we promote Soulphia? she's been at every raid", floor((now - 3 * 3600) * 1000000))

  -- The guild log (newest last): who joined, promotions.
  SIM.guildEvents = {
    { "join", "Rook-Hallow", nil, nil, 0, 0, 6, 2 }, { "invite", myKey:gsub(" ", "-"), "Senna-Quickwater", nil, 0, 0, 4, 5 },
    { "join", "Senna-Quickwater", nil, nil, 0, 0, 4, 5 }, { "promote", myKey:gsub(" ", "-"), "Corvin-Ashby", "Veteran", 0, 0, 2, 1 },
    { "demote", "Mista-Dworf", "Thane-Ironvein", "Initiate", 0, 0, 1, 7 }, { "quit", "Garrick-Thorne", nil, nil, 0, 0, 0, 9 },
  }

end

-- What the page's scenario buttons do.
SIM.scenarios = {
  joinRequest = function(name)
    name = name ~= "" and name or "Rowan-Hale"
    table.insert(SIM.roster, { name = name, rank = 4, classFile = "DRUID", level = 12, zone = "Darnassus", online = true, note = "", onote = "", guid = "Player-1-NEW" })
    SIM.system((name:gsub("%-.*", "")) .. " has joined the guild.")
    table.insert(SIM.guildEvents, { "join", name, nil, nil, 0, 0, 0, 0 })
    SIM.fire("GUILD_ROSTER_UPDATE", true)
  end,
  memberOffline = function()
    for _, m in ipairs(SIM.roster) do if m.online and m ~= SIM.myEntry() then m.online = false; SIM.system((m.name:gsub("%-.*", "")) .. " has gone offline.") break end end
    SIM.fire("GUILD_ROSTER_UPDATE", true)
  end,
  -- Into a raid as its loot master, and an epic drops. arg "council": a high-value one, sent to the loot council.
  lootMaster = function(arg)
    local raid = {}
    for i = 1, math.min(15, #SIM.roster) do raid[i] = SIM.roster[i] end
    SIM.raid, SIM.instance = raid, "raid"
    SIM.fire("GROUP_ROSTER_UPDATE")
    local drops = arg == "council" and { { 19019, "Thunderfury, Blessed Blade of the Windseeker", 5 } }
      or { { 18832, "Brutality Blade", 4 }, { 16922, "Leggings of Transcendence", 4 }, { 17105, "Aurastone Hammer", 4 }, { 18821, "Quick Strike Ring", 4 } }
    local d = drops[math.random(#drops)]
    SIM.items[d[1]] = SIM.items[d[1]] or { name = d[2], q = d[3], il = 66 }
    SIM.log("game", "Epic drop: " .. d[2] .. " (you're the loot master)")
    if SIM.ns.lootMaster then
      SIM.ns.lootMaster.open({ id = d[1], name = d[2], q = d[3] })
      if arg == "council" then SIM.ns.lootMaster.council() end
    end
  end,
  leaveRaid = function() SIM.raid, SIM.instance = nil, nil; SIM.fire("GROUP_ROSTER_UPDATE") end,
  roll = function()
    local who = SIM.roster[math.random(2, #SIM.roster)].name:gsub("%-.*", "")
    SIM.system(string.format(RANDOM_ROLL_RESULT, who, math.random(1, 100), 1, 100))
  end,
}

-- Raiders answer a roll call: most roll main spec, a couple off spec, one rolls the wrong range, one rolls twice.
function SIM.raidRolls()
  local raid = SIM.raid or {}
  local delay = 1
  for i = 2, #raid do
    if math.random() < 0.6 then
      local first = raid[i].name:match("^[^-]+")
      local hi = math.random() < 0.8 and 100 or 99
      if i == 7 then hi = 50 end
      delay = delay + math.random() * 1.6
      C_Timer.After(delay, function() SIM.system(string.format(RANDOM_ROLL_RESULT, first, math.random(1, hi), 1, hi)) end)
      if i == 4 then C_Timer.After(delay + 2, function() SIM.system(string.format(RANDOM_ROLL_RESULT, first, math.random(1, 100), 1, 100)) end) end
    end
  end
end

-- ---------- boot ----------

-- The page hands over the addon's files one at a time (name, source), then boots with the .toc and the
-- SavedVariables' Lua source ("" for none).
SIM_files = {}
function SIM_addFile(name, src) SIM_files[#SIM_files + 1] = name; SIM_files[#SIM_files + 1] = src end
function SIM_boot(tocText, saved, charSaved, w, h, files)
  files = files or SIM_files
  SIM.resize(w or 1280, h or 800)
  local list = SIM.parseToc(tocText)
  -- SiteData.lua and SavedVariables first (the world is built from them), then the addon.
  local sources = {}
  for i = 1, #files, 2 do sources[files[i]] = files[i + 1] end
  SIM.pcall(function()
    local site = sources["SiteData.lua"]
    if site then assert(load(site, "@Perpetua/SiteData.lua"))() end
  end)
  local siteData, siteForums = PerpetuaSiteData, PerpetuaSiteForums
  PerpetuaDB, PerpetuaCharDB = nil, nil
  if saved and saved ~= "" then SIM.pcall(function() assert(load(saved, "=SavedVariables/Perpetua.lua"))() end) end
  if charSaved and charSaved ~= "" then SIM.pcall(function() assert(load(charSaved, "=SavedVariables/char/Perpetua.lua"))() end) end
  if not PerpetuaDB then
    PerpetuaDB, PerpetuaCharDB = SIM.syntheticSaved()
    SIM.log("game", "No SavedVariables yet: starting from the made-up guild in seed.lua.")
  end
  local db, cdb = PerpetuaDB or {}, PerpetuaCharDB or {}
  PerpetuaDB, PerpetuaCharDB = db, cdb
  seedWorld()
  siteData, siteForums = PerpetuaSiteData, siteForums
  -- The addon's files run first, then the game hands it its SavedVariables.
  local ns = {}
  SIM.ns = ns
  for _, name in ipairs(list) do
    local src = sources[name]
    if not src then
      SIM.log("error", "missing file listed in the .toc: " .. name)
    else
      local chunk, err = load(src, "@Perpetua/" .. name)
      if not chunk then SIM.pcall(error, err) else SIM.pcall(chunk, "Perpetua", ns) end
    end
  end
  PerpetuaDB, PerpetuaCharDB = db, cdb
  PerpetuaSiteData, PerpetuaSiteForums = siteData, siteForums
  SIM.fire("ADDON_LOADED", "Perpetua")
  SIM.fire("SPELLS_CHANGED")
  SIM.fire("PLAYER_LOGIN")
  SIM.fire("PLAYER_ENTERING_WORLD", true, false)
  SIM.fire("GUILD_ROSTER_UPDATE", true)
  SIM.advance(0.1)
  return SIM.frame()
end

-- The login wait (the addon waits 8 seconds for guild info before its first announce): run it quickly.
function SIM_fastForward(seconds)
  for _ = 1, math.floor((seconds or 10) / 0.5) do SIM.advance(0.5) end
  return SIM.frame()
end

-- SavedVariables as Lua source, the way the game writes them on /reload.
local function serialize(v, indent, out, seen)
  local t = type(v)
  if t == "string" then out[#out + 1] = string.format("%q", v)
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "0"
    elseif math.type and math.type(v) == "integer" then out[#out + 1] = tostring(v)
    else out[#out + 1] = string.format("%.17g", v) end
  elseif t == "boolean" then out[#out + 1] = tostring(v)
  elseif t == "table" then
    if seen[v] then out[#out + 1] = "nil" return end
    seen[v] = true
    out[#out + 1] = "{\n"
    local keys = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b)
      if type(a) == type(b) then return a < b end
      return type(a) == "number"
    end)
    for _, k in ipairs(keys) do
      local x = v[k]
      local tx = type(x)
      if tx == "string" or tx == "number" or tx == "boolean" or tx == "table" then
        out[#out + 1] = indent .. "\t["
        serialize(k, "", out, seen)
        out[#out + 1] = "] = "
        serialize(x, indent .. "\t", out, seen)
        out[#out + 1] = ",\n"
      end
    end
    out[#out + 1] = indent .. "}"
    seen[v] = nil
  else out[#out + 1] = "nil" end
end
function SIM_saveVariables(which)
  local out = {}
  local name = which == "char" and "PerpetuaCharDB" or "PerpetuaDB"
  out[1] = name .. " = "
  serialize(_G[name] or {}, "", out, {})
  out[#out + 1] = "\n"
  return table.concat(out)
end
