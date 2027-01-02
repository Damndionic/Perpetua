-- A made-up <Perpetua> for the simulator when there are no real SavedVariables to start from: the guild's
-- regulars (names from the beta roster) and some new faces, each with a profile the way guild sync stores it
-- (gear, talents, professions with recipes, attunements, reputation, stats, alts). Deterministic, so a reload
-- shows the same guild.
local SIM = SIM
local floor = math.floor

local seed = 20261104
local function rnd(a, b)
  seed = (seed * 1103515245 + 12345) % 2147483648
  local x = seed / 2147483648
  if not a then return x end
  return a + floor(x * (b - a + 1))
end
local function pick(t) return t[rnd(1, #t)] end

local TREES = {
  DRUID = { "Balance", "Feral Combat", "Restoration" }, HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
  MAGE = { "Arcane", "Fire", "Frost" }, PALADIN = { "Holy", "Protection", "Retribution" },
  PRIEST = { "Discipline", "Holy", "Shadow" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
  SHAMAN = { "Elemental", "Enhancement", "Restoration" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
  WARRIOR = { "Arms", "Fury", "Protection" },
}
local TALENTS = {
  WARLOCK = { { "Improved Corruption", 5 }, { "Suppression", 5 }, { "Improved Life Tap", 2 }, { "Fel Concentration", 5 }, { "Amplify Curse", 1 }, { "Siphon Life", 1 },
    { "Demonic Embrace", 5 }, { "Improved Imp", 3 }, { "Improved Shadow Bolt", 5 }, { "Bane", 5 } },
  ROGUE = { { "Improved Sinister Strike", 2 }, { "Lightning Reflexes", 5 }, { "Precision", 5 }, { "Dual Wield Specialization", 5 }, { "Blade Flurry", 1 },
    { "Malice", 5 }, { "Murder", 2 }, { "Relentless Strikes", 1 }, { "Improved Backstab", 3 } },
  HUNTER = { { "Improved Aspect of the Hawk", 5 }, { "Endurance Training", 5 }, { "Unleashed Fury", 5 }, { "Ferocity", 5 }, { "Bestial Wrath", 1 },
    { "Lethal Shots", 5 }, { "Aimed Shot", 1 }, { "Improved Concussive Shot", 5 } },
  SHAMAN = { { "Ancestral Knowledge", 5 }, { "Shield Specialization", 5 }, { "Flurry", 5 }, { "Stormstrike", 1 }, { "Tidal Focus", 5 },
    { "Totemic Focus", 5 }, { "Healing Way", 3 }, { "Nature's Swiftness", 1 } },
  PRIEST = { { "Wand Specialization", 5 }, { "Improved Power Word: Shield", 3 }, { "Inner Focus", 1 }, { "Spiritual Healing", 5 },
    { "Holy Specialization", 5 }, { "Improved Renew", 3 }, { "Spirit Tap", 5 }, { "Mind Flay", 1 } },
  WARRIOR = { { "Shield Specialization", 5 }, { "Toughness", 5 }, { "Defiance", 5 }, { "Last Stand", 1 }, { "Improved Heroic Strike", 3 },
    { "Deflection", 5 }, { "Tactical Mastery", 5 }, { "Cruelty", 5 }, { "Unbridled Wrath", 5 } },
  PALADIN = { { "Divine Strength", 5 }, { "Spiritual Focus", 5 }, { "Illumination", 5 }, { "Divine Favor", 1 }, { "Improved Devotion Aura", 5 },
    { "Benediction", 5 }, { "Seal of Command", 1 }, { "Conviction", 5 } },
  MAGE = { { "Arcane Subtlety", 2 }, { "Arcane Focus", 5 }, { "Improved Fireball", 5 }, { "Ignite", 5 }, { "Impact", 5 }, { "Improved Frostbolt", 5 },
    { "Elemental Precision", 3 }, { "Ice Shards", 5 }, { "Shatter", 5 } },
  DRUID = { { "Ferocity", 5 }, { "Feral Instinct", 5 }, { "Thick Hide", 5 }, { "Feral Charge", 1 }, { "Improved Mark of the Wild", 5 },
    { "Furor", 5 }, { "Natural Shapeshifter", 3 }, { "Nature's Grace", 1 }, { "Moonfury", 5 } },
}
-- Classic items around levels 15-40, by slot: { id, name, quality, item level }.
local GEAR = {
  [1] = { { 10399, "Blackened Defias Armor", 3, 24 }, { 7719, "Raging Berserker's Helm", 3, 40 }, { 7720, "Whitemane's Chapeau", 3, 40 }, { 10413, "Gloves of the Fang", 3, 25 } },
  [2] = { { 5002, "Glowing Green Talisman", 2, 25 }, { 12047, "Spectral Necklace", 2, 30 }, { 7673, "Talisman of Binding Shard", 4, 37 } },
  [3] = { { 7718, "Herod's Shoulder", 3, 40 }, { 6087, "Chausses of Westfall", 2, 21 }, { 10771, "Deathmage Sash", 3, 40 } },
  [5] = { { 6473, "Armor of the Fang", 3, 25 }, { 5202, "Corsair's Overshirt", 3, 21 }, { 10399, "Blackened Defias Armor", 3, 24 }, { 7726, "Aegis of the Scarlet Commander", 3, 40 } },
  [6] = { { 10412, "Belt of the Fang", 3, 25 }, { 10403, "Blackened Defias Belt", 3, 24 }, { 6460, "Cobrahn's Grasp", 3, 24 } },
  [7] = { { 10410, "Leggings of the Fang", 3, 25 }, { 10400, "Blackened Defias Leggings", 3, 24 }, { 5199, "Smelting Pants", 3, 22 } },
  [8] = { { 10411, "Footpads of the Fang", 3, 25 }, { 10402, "Blackened Defias Boots", 3, 24 }, { 6459, "Savage Trodders", 3, 26 } },
  [9] = { { 6902, "Bands of Serra'kis", 3, 26 }, { 6061, "Graystone Bracers", 2, 26 }, { 4710, "Forest Leather Bracers", 2, 22 } },
  [10] = { { 10401, "Blackened Defias Gloves", 3, 24 }, { 5195, "Gold-flecked Gloves", 3, 20 }, { 7724, "Gauntlets of Divinity", 3, 40 } },
  [11] = { { 6414, "Seal of Sylvanas", 3, 24 }, { 2933, "Seal of Wrynn", 3, 24 }, { 1156, "Lavishly Jeweled Ring", 3, 25 } },
  [15] = { { 5193, "Cape of the Brotherhood", 3, 23 }, { 6901, "Glowing Thresher Cape", 3, 27 }, { 4114, "Darktide Cape", 2, 27 } },
  [16] = { { 5191, "Cruel Barb", 3, 24 }, { 5196, "Smite's Reaver", 3, 21 }, { 6905, "Reef Axe", 3, 27 }, { 7730, "Cobalt Crusher", 3, 40 }, { 5198, "Cookie's Stirring Rod", 3, 22 } },
  [17] = { { 7723, "Mograine's Might", 3, 40 }, { 6559, "Bard's Buckler", 2, 23 } },
  [18] = { { 5200, "Impaling Harpoon", 3, 23 }, { 2099, "Dwarven Hand Cannon", 3, 40 } },
}
local RECIPES = {
  Tailoring = { { 2963, "Bolt of Linen Cloth", 2996 }, { 2964, "Bolt of Woolen Cloth", 2997 }, { 3839, "Bolt of Silk Cloth", 4305 },
    { 3755, "Linen Bag", 4238 }, { 3757, "Woolen Bag", 4240 }, { 6521, "Pearl-clasped Cloak", 5542 }, { 2402, "Woolen Cape", 2584 }, { 2397, "Reinforced Linen Cape", 2580 } },
  Blacksmithing = { { 2660, "Rough Sharpening Stone", 2862 }, { 2662, "Copper Chain Pants", 2852 }, { 2738, "Copper Axe", 2845 }, { 3116, "Coarse Weightstone", 3240 },
    { 2665, "Coarse Sharpening Stone", 2863 }, { 3293, "Copper Battle Axe", 3488 } },
  Leatherworking = { { 2149, "Handstitched Leather Boots", 2302 }, { 2152, "Light Armor Kit", 2304 }, { 2159, "Fine Leather Cloak", 2310 }, { 3753, "Handstitched Leather Belt", 4237 } },
  Alchemy = { { 2330, "Minor Healing Potion", 118 }, { 2332, "Minor Mana Potion", 2455 }, { 3171, "Elixir of Wisdom", 3383 }, { 7836, "Swim Speed Potion", 6372 } },
  Engineering = { { 3918, "Rough Blasting Powder", 4357 }, { 3923, "Rough Copper Bomb", 4360 }, { 3925, "Rough Boomstick", 4362 }, { 3928, "Mechanical Squirrel Box", 4401 } },
  Enchanting = { { 7418, "Enchant Bracer - Minor Health", nil }, { 7428, "Enchant Bracer - Minor Deflection", nil }, { 7771, "Enchant Cloak - Minor Protection", nil } },
  Cooking = { { 2538, "Charred Wolf Meat", 2679 }, { 2540, "Roasted Boar Meat", 2681 }, { 8604, "Herb Baked Egg", 6888 } },
}
local PAIRS = { { "Tailoring", "Enchanting" }, { "Mining", "Blacksmithing" }, { "Skinning", "Leatherworking" }, { "Herbalism", "Alchemy" },
  { "Mining", "Engineering" }, { "Herbalism", "Skinning" } }

local MEMBERS = {
  -- name, surname, class, race, level, rank, has the addon
  { "Damndionic", "Dipndots", "WARLOCK", "Human", 23, 0, true },
  { "Mista", "Dworf", "SHAMAN", "Dwarf", 30, 1, true },
  { "Soulphia", "Lightbubble", "PRIEST", "Human", 16, 2, true },
  { "Tygrez", "Raijin", "SHAMAN", "Dwarf", 22, 2, true },
  { "Damndionic", "Rog", "ROGUE", "Human", 26, 3, true },
  { "Sung", "Jiinnwoo", "ROGUE", "Night Elf", 21, 3, true },
  { "Toasty", "Time", "SHAMAN", "Dwarf", 18, 3, true },
  { "Angus", "Mcspank", "WARRIOR", "Human", 17, 3, true },
  { "Soulphia", "Moonsong", "HUNTER", "Night Elf", 14, 3, true },
  { "Soulphia", "Faryn", "ROGUE", "Night Elf", 14, 3, true },
  { "Damndionic", "Huntard", "HUNTER", "Dwarf", 20, 3, true },
  { "Tygrez", "Hammersmith", "WARRIOR", "Dwarf", 12, 4, true },
  { "Damnadin", "Cinoidnmad", "PALADIN", "Human", 12, 3, true },
  { "Brakka", "Stonefist", "WARRIOR", "Dwarf", 34, 3, true },
  { "Elowen", "Brightleaf", "DRUID", "Night Elf", 28, 3, true },
  { "Corvin", "Ashby", "MAGE", "Gnome", 31, 2, true },
  { "Mirelle", "Dawnsong", "PRIEST", "Human", 27, 3, false },
  { "Thane", "Ironvein", "PALADIN", "Dwarf", 25, 4, false },
  { "Isolde", "Varr", "MAGE", "Human", 19, 4, false },
  { "Rook", "Hallow", "WARLOCK", "Gnome", 24, 3, true },
  { "Senna", "Quickwater", "HUNTER", "Night Elf", 33, 3, false },
  { "Garrick", "Thorne", "ROGUE", "Human", 29, 4, false },
}
SIM.MEMBERS = MEMBERS
local RACE_FILE = { Human = "Human", Dwarf = "Dwarf", ["Night Elf"] = "NightElf", Gnome = "Gnome" }
local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman",
  MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local RANKS = { "Guild Master", "Officer", "Veteran", "Member", "Initiate" }

local function profile(m, now, alts)
  local first, surname, classFile, race, level, rank = m[1], m[2], m[3], m[4], m[5], m[6]
  local trees = TREES[classFile]
  local main = rnd(1, 3)
  local points = math.max(0, level - 9)
  local list, pts = {}, { 0, 0, 0 }
  for i, t in ipairs(TALENTS[classFile] or {}) do
    if points <= 0 then break end
    local tree = (i <= 4) and main or ((i % 3) + 1)
    local r = math.min(t[2], points, rnd(1, t[2]))
    points = points - r
    pts[tree] = pts[tree] + r
    list[#list + 1] = { n = t[1], r = r, m = t[2], x = tree * 1000 + (i % 4) * 100, y = floor(i / 2) * 100, tr = tree }
  end
  local best = 1
  for i = 1, 3 do if pts[i] > pts[best] then best = i end end
  local specRole = (trees[best] == "Protection" and "TANK") or ((trees[best] == "Holy" or trees[best] == "Discipline" or trees[best] == "Restoration") and "HEALER") or "DAMAGER"
  local gear = {}
  for slot, items in pairs(GEAR) do
    if rnd() < 0.85 then
      local it = pick(items)
      gear[#gear + 1] = { s = slot, id = it[1], n = it[2], q = it[3], il = math.min(it[4], level + 5) }
    end
  end
  -- Enchants, in the words the real client's tooltips use.
  for _, g in ipairs(gear) do
    local en = ({ [5] = "Spell Power +6 and Armor +40", [8] = "Minor Speed Increase", [9] = "+9 Agility", [16] = "Fiery Weapon", [7] = "Attack Power +10 and Armor +40" })[g.s]
    if en then g.e, g.en = 1, "Enchanted: " .. en end
  end
  if rnd() < 0.5 then gear[#gear + 1] = { s = 12, id = 2933, n = "Seal of Wrynn", q = 3, il = 24 } end
  table.sort(gear, function(a, b) return a.s < b.s end)
  local pair = pick(PAIRS)
  local profs = {
    { n = pair[1], r = math.min(level * 5, rnd(40, 150)), m = level >= 20 and 150 or 75, p = 1 },
    { n = pair[2], r = math.min(level * 5, rnd(30, 150)), m = level >= 20 and 150 or 75, p = 1 },
    { n = "Cooking", r = rnd(1, 75), m = 75, p = 0 }, { n = "First Aid", r = rnd(40, 150), m = 150, p = 0 },
  }
  local quests, items = {}, {}
  if level >= 25 and rnd() < 0.6 then quests[#quests + 1] = 7848 end -- MC
  if level >= 28 and rnd() < 0.4 then quests[#quests + 1] = 6502 end -- Ony
  if rnd() < 0.5 then items["11000"] = 1 end -- Shadowforge Key
  if rnd() < 0.3 then items["18249"] = 1 end -- Crescent Key
  if rnd() < 0.3 then items["12382"] = 1 end -- Key to the City
  local rep = {
    { id = 749, n = "Hydraxian Waterlords", s = rnd(4, 5), v = rnd(0, 2900), m = 3000 },
    { id = 529, n = "Argent Dawn", s = rnd(4, 6), v = rnd(0, 5900), m = 6000 },
    { id = 270, n = "Zandalar Tribe", s = 4, v = rnd(0, 2900), m = 3000 },
    { id = 609, n = "Cenarion Circle", s = rnd(4, 5), v = rnd(0, 5900), m = 6000 },
    { id = 576, n = "Timbermaw Hold", s = rnd(2, 4), v = rnd(0, 2900), m = 3000 },
    { id = 59, n = "Thorium Brotherhood", s = 4, v = rnd(0, 2900), m = 3000 },
  }
  local stats = { str = 20 + level, agi = 18 + level, sta = 22 + level * 2, int = 15 + level, spi = 16 + level, armor = level * 30,
    hp = 200 + level * 45, mp = (classFile == "WARRIOR" or classFile == "ROGUE") and 100 or 150 + level * 40,
    def = level * 5 + (specRole == "TANK" and 90 or 0), dodge = 8.25, parry = (classFile == "WARRIOR" or classFile == "ROGUE" or classFile == "PALADIN") and 9.6 or 0,
    block = specRole == "TANK" and 14.35 or 0 }
  local recipes = {}
  for _, p in ipairs(profs) do
    local r = RECIPES[p.n]
    if r then
      local list2 = {}
      for i, x in ipairs(r) do if i <= 2 + floor(p.r / 30) then list2[#list2 + 1] = { id = x[1], n = x[2], it = x[3] } end end
      recipes[p.n] = { list = list2, t = now - rnd(3600, 86400 * 5), r = p.r, m = p.m }
    end
  end
  return {
    v = 1, addon = SIM.toc.Version or "2.16.0", build = "1.60.1 (16001)", t = now - rnd(600, 86400 * 3),
    char = { name = first, surname = surname, realm = "Forever", level = level, race = race, raceFile = RACE_FILE[race], class = CLASS_NAMES[classFile],
      classFile = classFile, sex = 2, faction = "Alliance", guild = "Perpetua", guildRank = RANKS[rank + 1] },
    spec = { n = trees[best], role = specRole, class = CLASS_NAMES[classFile] },
    talents = { list = list, trees = { { n = trees[1], pts = pts[1] }, { n = trees[2], pts = pts[2] }, { n = trees[3], pts = pts[3] } } },
    gear = gear, profs = profs, quests = quests, items = items, rep = rep, stats = stats, powerType = (classFile == "WARRIOR" and "RAGE") or (classFile == "ROGUE" and "ENERGY") or "MANA",
    res = { fire = rnd(0, 10), nature = rnd(0, 10), frost = rnd(0, 10), shadow = rnd(0, 15), arcane = 0 },
    alts = alts,
  }, recipes
end

-- PerpetuaDB and PerpetuaCharDB for a fresh sim.
function SIM.syntheticSaved()
  local now = GetServerTime()
  local players, account, rosterSeen = {}, {}, {}
  -- My characters are one account: each lists the others.
  local mine = {}
  for _, m in ipairs(MEMBERS) do if m[1] == "Damndionic" or m[1] == "Damnadin" then mine[#mine + 1] = m end end
  local function altsFor(m)
    if not (m[1] == "Damndionic" or m[1] == "Damnadin") then return {} end
    local out = {}
    for _, o in ipairs(mine) do
      if o ~= m then out[#out + 1] = { n = o[1], s = o[2], c = o[3], sp = TREES[o[3]][1], l = o[5] } end
    end
    return out
  end
  local charDB = { raids = {}, signups = {} }
  for i, m in ipairs(MEMBERS) do
    local key = m[1] .. " " .. m[2]
    if m[7] then
      local p, recipes = profile(m, now, altsFor(m))
      local rec = { profile = p, class = m[3], level = m[5], heard = now - (i == 1 and 0 or rnd(60, 86400 * 4)), pt = p.t, pv = string.format("%08x", rnd(1, 2 ^ 30)), addon = p.addon }
      if i == 1 then
        rec.self = true
        rec.heard = now
        rec.recipes = recipes
        rec.rv, rec.rt = "0000beef", now - 3600
        charDB.recipes = recipes
      else
        rec.recipes = recipes
        rec.rv, rec.rt = string.format("%08x", rnd(1, 2 ^ 30)), now - rnd(3600, 86400 * 5)
      end
      players[key] = rec
    end
    if m[1] == "Damndionic" or m[1] == "Damnadin" then
      account[key] = { n = m[1], s = m[2], c = m[3], sp = TREES[m[3]][1], l = m[5], g = "Perpetua", t = now - i * 3600 }
    end
    rosterSeen[key] = { c = m[3], l = m[5], s = now - rnd(0, 86400 * 3) }
  end
  local db = {
    setupSeen = true, guildTakeover = true, guildTakeoverTold = true, minimap = {}, account = account,
    guilds = { Perpetua = { players = players, roster = rosterSeen, rosterAt = now - 600, loot = {}, rolls = {} } },
  }
  return db, charDB
end
