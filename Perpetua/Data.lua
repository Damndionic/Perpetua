-- Game data the addon and the site both read. Keep the attunement list in step with ATTUNEMENTS in
-- src/profile.html on the site.
local _, ns = ...

-- From Perpetua.toc's ## Version, so it can't fall behind (2.8.2-2.8.4 shipped saying "2.8.1", which hid every
-- update notice). The fallback is only for clients without the metadata API.
ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata or function() end)("Perpetua", "Version") or "2.9.0"
ns.SITE = "perpetua.gg"
ns.GUILD = "Perpetua" -- the addon only works for characters in this guild (ns.locked)

-- Raids officers can schedule in game (Calendar tab), with their size. Same names and order as INSTANCES in the
-- site's worker/raids.js: Forever's raids first, then the classic ones Blizzard brings back later.
ns.RAIDS = {
  { "Barrow Deeps", 10 }, { "Hyjal Summit", 20 }, { "Onyxia's Lair", 40 },
  { "Molten Core", 40 }, { "Blackwing Lair", 40 }, { "Zul'Gurub", 20 }, { "Ruins of Ahn'Qiraj", 20 },
  { "Temple of Ahn'Qiraj", 40 }, { "Naxxramas", 40 }, { "Dungeon", 5 }, { "Guild Meeting", 100 }, { "Other", 40 },
}

-- quests: any one completed counts; per faction where the two sides differ. items: holding one counts.
-- short: column heading in the Attunements tab.
ns.ATTUNEMENTS = {
  { group = "Raids", short = "Ony", name = "Onyxia's Lair", quests = { Alliance = { 6502 }, Horde = { 6602 } }, items = { 16309 }, how = "Drakefire Amulet" },
  { group = "Raids", short = "MC", name = "Molten Core", quests = { 7848 }, how = "Attunement to the Core" },
  { group = "Raids", short = "BWL", name = "Blackwing Lair", quests = { 7761 }, how = "Blackhand's Command" },
  { group = "Raids", short = "Naxx", name = "Naxxramas", quests = { 9121, 9122, 9123 }, how = "The Dread Citadel" },
  { group = "Keys", short = "UBRS", name = "Upper Blackrock Spire", quests = { 4743 }, items = { 12344 }, how = "Seal of Ascension" },
  { group = "Keys", short = "Scholo", name = "Scholomance", quests = { Alliance = { 5505 }, Horde = { 5511 } }, items = { 13704 }, how = "Skeleton Key" },
  { group = "Keys", short = "Strat", name = "Stratholme", items = { 12382 }, how = "Key to the City" },
  { group = "Keys", short = "BRD", name = "Blackrock Depths", items = { 11000 }, how = "Shadowforge Key" },
  { group = "Keys", short = "DM", name = "Dire Maul", items = { 18249 }, how = "Crescent Key" },
  { group = "Keys", short = "Runes", name = "Molten Core runes", items = { 17333, 22754 }, how = "Aqual or Eternal Quintessence" },
}

-- What the addon checks. Built from the list above plus the Prison Cell Key and the other dungeon keys the
-- site may show later.
ns.WATCH_QUESTS, ns.WATCH_ITEMS = {}, {}
do
  local seenQ, seenI = {}, {}
  for _, a in ipairs(ns.ATTUNEMENTS) do
    for k, v in pairs(a.quests or {}) do
      for _, q in ipairs(type(v) == "table" and v or { v }) do
        if not seenQ[q] then seenQ[q] = true; ns.WATCH_QUESTS[#ns.WATCH_QUESTS + 1] = q end
      end
    end
    for _, i in ipairs(a.items or {}) do
      if not seenI[i] then seenI[i] = true; ns.WATCH_ITEMS[#ns.WATCH_ITEMS + 1] = i end
    end
  end
  for _, i in ipairs({ 11140, 6893, 7146, 9240 }) do -- Prison Cell Key, Workshop Key, Scarlet Key, Mallet of Zul'Farrak
    if not seenI[i] then ns.WATCH_ITEMS[#ns.WATCH_ITEMS + 1] = i end
  end
end

-- Whether a profile shows this attunement done.
function ns.attuned(profile, a)
  if not profile then return false end
  local faction = profile.char and profile.char.faction
  local done = {}
  for _, q in ipairs(profile.quests or {}) do done[q] = true end
  local qs = a.quests or {}
  if qs[1] == nil then qs = qs[faction] or {} end
  for _, q in ipairs(qs) do if done[q] then return true end end
  for _, i in ipairs(a.items or {}) do
    if profile.items and ((profile.items[tostring(i)] or 0) > 0) then return true end
  end
  return false
end

ns.SLOTS = {
  { 1, "Head" }, { 2, "Neck" }, { 3, "Shoulder" }, { 15, "Back" }, { 5, "Chest" }, { 4, "Shirt" }, { 19, "Tabard" }, { 9, "Wrist" },
  { 10, "Hands" }, { 6, "Waist" }, { 7, "Legs" }, { 8, "Feet" }, { 11, "Finger" }, { 12, "Finger" }, { 13, "Trinket" }, { 14, "Trinket" },
  { 16, "Main hand" }, { 17, "Off hand" }, { 18, "Ranged" },
}

-- Factions raiders care about, shown in the Character tab.
ns.RAID_FACTIONS = { 749, 529, 270, 910, 609, 576, 59 }
ns.STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
ns.STANDING_COLOR = { "cc3333", "e0573f", "ee8a3f", "e8d65a", "7fd46a", "4fd49a", "3fd0c8", "5fd8ff" }
ns.ROLE = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

-- Classic's three talent trees per class, left to right as the talent frame lays them out. Forever reports one
-- "specialization" per class, named after the class, so the addon names the spec after the tree with the most
-- points instead (Collect.lua).
ns.TREES = {
  DRUID = { "Balance", "Feral Combat", "Restoration" }, HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
  MAGE = { "Arcane", "Fire", "Frost" }, PALADIN = { "Holy", "Protection", "Retribution" },
  PRIEST = { "Discipline", "Holy", "Shadow" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
  SHAMAN = { "Elemental", "Enhancement", "Restoration" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
  WARRIOR = { "Arms", "Fury", "Protection" },
}
local TREE_ROLE = { Protection = "TANK", Holy = "HEALER", Discipline = "HEALER", Restoration = "HEALER" }
function ns.treeRole(tree) return TREE_ROLE[tree] or "DAMAGER" end

-- The roles each class can fill in Classic (same as CLASS_ROLES on the site).
ns.CLASS_ROLES = {
  DRUID = { "Tank", "Healer", "DPS" }, HUNTER = { "DPS" }, MAGE = { "DPS" }, PALADIN = { "Tank", "Healer", "DPS" }, PRIEST = { "Healer", "DPS" },
  ROGUE = { "DPS" }, SHAMAN = { "Healer", "DPS" }, WARLOCK = { "DPS" }, WARRIOR = { "Tank", "DPS" },
}
function ns.classRoles(classFile)
  return ns.CLASS_ROLES[classFile or ""] or { "Tank", "Healer", "DPS" }
end
function ns.canTake(classFile, role)
  if role == "Off Tank" then role = "Tank" end -- any class that can tank can off-tank
  for _, r in ipairs(ns.classRoles(classFile)) do if r == role then return true end end
  return false
end

-- Raid sign-ups tick every role the player can take (same as SIGNUP_ROLES / signupRoles on the site). The main role
-- is the spec's when it's ticked, else the first ticked in MAIN_ORDER; the site lists the others as flex.
ns.SIGNUP_ROLES = { "Tank", "Off Tank", "Healer", "DPS" }
local MAIN_ORDER = { "Tank", "Healer", "DPS", "Off Tank" }
function ns.signupRolesFor(classFile)
  local out = {}
  for _, r in ipairs(ns.SIGNUP_ROLES) do if ns.canTake(classFile, r) then out[#out + 1] = r end end
  return out
end
-- set: { [role] = true } -> the ticked roles in display order, and the main one (prefer: the spec's role).
function ns.orderRoles(classFile, set, prefer)
  local list = {}
  for _, r in ipairs(ns.SIGNUP_ROLES) do if set[r] and ns.canTake(classFile, r) then list[#list + 1] = r end end
  local main = prefer and set[prefer] and ns.canTake(classFile, prefer) and prefer or nil
  if not main then for _, r in ipairs(MAIN_ORDER) do if set[r] and ns.canTake(classFile, r) then main = r break end end end
  return list, main
end
-- "Tank,Off Tank" (or a lone main role from an older sign-up) -> { [role] = true }
function ns.roleSet(rs, r)
  local set = {}
  for x in tostring(rs or ""):gmatch("[^,]+") do set[x] = true end
  if not next(set) and r then set[r] = true end
  return set
end

-- Gathering professions have no recipe window.
ns.NO_RECIPES = { Herbalism = true, Skinning = true, Fishing = true, Archaeology = true, Mining = true }

-- Item quality colours. Rare is lifted from Blizzard's 0070dd (about 3:1 on navy, hard to read in a list) to a
-- lighter blue that still reads as rare.
ns.QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "3d8ef0", "a335ee", "ff8000", "e6cc80", "00ccff", "00ccff" }

-- Class colours for text. Warlock purple is lifted a little (the site's perpetua.js TEXT_COLOR) to read on the dark
-- panel; ns.classRGB gives the real colour for bars and edges. Shaman is pinned to Blizzard's own shaman blue: the
-- old lifted 4aa3ff read as mage blue on the Blizzard-native look (2.33.0), and Classic clients may hand back
-- paladin pink for SHAMAN in RAID_CLASS_COLORS. Dark mode draws them all at T.CLASS_DIM.
local TEXT_COLOR = { SHAMAN = "0070de", WARLOCK = "a3a4ff" }
local function dimHex(hex) return ns.T.dark() and ns.T.dimHex(hex) or hex end
function ns.classColor(classFile)
  if classFile and TEXT_COLOR[classFile] then return dimHex(TEXT_COLOR[classFile]) end
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if not c then return ns.T.HEX.gold end
  if c.colorStr then return dimHex(c.colorStr:sub(-6)) end
  return dimHex(string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255))
end

function ns.classRGB(classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if not c then local g = ns.T.C.gold; return { g[1], g[2], g[3] } end
  local k = ns.T.dark() and ns.T.CLASS_DIM or 1
  return { c.r * k, c.g * k, c.b * k }
end

-- Average item level of equipped gear (shirt and tabard left out).
function ns.avgItemLevel(profile)
  if profile and profile.il then return profile.il end -- a guildmate's summary carries it
  local total, n = 0, 0
  for _, g in ipairs(profile and profile.gear or {}) do
    if g.il and g.s ~= 4 and g.s ~= 19 then total = total + g.il; n = n + 1 end
  end
  return n > 0 and math.floor(total / n + 0.5) or nil
end
