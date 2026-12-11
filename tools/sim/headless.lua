-- The simulator without the page: boots the addon in the sim engine with native Lua, opens every tab, and
-- lists Lua errors and the client functions the engine doesn't know. Text is measured roughly (no fonts here),
-- so it checks code paths, not looks.
--   lua headless.lua [addon dir] [savedvariables file]
local here = (arg[0]:match("^(.*)[/\\][^/\\]*$") or ".") .. "/"
local dir = (arg[1] or (here .. "../../Perpetua")) .. "/"
for _, f in ipairs({ "engine.lua", "render.lua", "world.lua", "seed.lua", "boot.lua" }) do dofile(here .. f) end
local function read(p) local f = io.open(p, "rb") if not f then return "" end local s = f:read("a") f:close() return s end
local toc = read(dir .. "Perpetua.toc")
local files = {}
for _, name in ipairs(SIM.parseToc(toc)) do files[#files + 1] = name; files[#files + 1] = read(dir .. name) end
local saved = arg[2] and read(arg[2]) or ""
SIM_boot(toc, saved, "", 1440, 900, files)
SIM_fastForward(12)
local ns = SIM.ns
ns.toggle()
local tabs = { "Guild", "Guild Info", "Guild Chat", "Calendar", "Loot", "Character", "Attunements", "Professions", "Export", "Setup", "Pre-raid" }
for _, t in ipairs(tabs) do
  SIM.pcall(ns.showTab, t)
  local json = SIM_render()
  io.write(string.format("%-12s %6d bytes  %s\n", t, #json, ns.currentTabForTest and ns.currentTabForTest() or "?"))
end
-- a few interactions
SIM.pcall(ns.showTab, "Guild")
SIM_mouse("move", 300, 300, "LeftButton", false, false, false, 0)
SIM_mouse("down", 300, 300, "LeftButton", false, false, false, 0)
SIM_mouse("up", 300, 300, "LeftButton", false, false, false, 0)
SIM_mouse("wheel", 300, 300, "LeftButton", false, false, false, -1)
SIM_key("down", "ESCAPE", false, false, false)
SIM_control("slash", "/ppta raids")
SIM_control("say", "Mista Dworf", "hello from the sim", false)
SIM_tick(0.5)
local missing = {}
for k in pairs(SIM.missing) do missing[#missing + 1] = k end
table.sort(missing)
io.write("\nmissing (" .. #missing .. "): " .. table.concat(missing, ", ") .. "\n")
io.write("\nerrors (" .. #SIM.errors .. "):\n")
for _, e in ipairs(SIM.errors) do io.write("  x" .. e.count .. " " .. e.msg .. "\n") end
local logs = SIM.takeLogs()
io.write("\nlog: " .. logs:sub(1, 1500) .. "\n")
-- loot views and the loot master flow
SIM.pcall(ns.showTab, "Loot")
SIM.pcall(ns.showLootRules)
SIM.scenarios.lootMaster()
SIM.pcall(ns.lootMaster.primary) -- start roll
for _ = 1, 50 do SIM.advance(0.5); SIM_tick(0.05) end
SIM.pcall(ns.lootMaster.primary) -- award (rolling ends by itself)
SIM.pcall(ns.lootMaster.primary)
SIM.scenarios.lootMaster("council")
SIM.pcall(ns.lootMaster.primary) -- done
io.write("\nafter loot master: errors " .. #SIM.errors .. "\n")
for _, e in ipairs(SIM.errors) do io.write("  " .. e.msg .. "\n") end
io.write(SIM.takeLogs():gsub('},{', '}\n{'):sub(1, 2500) .. "\n")
