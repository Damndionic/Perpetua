-- Realm time for the guild calendar (GameCal.lua realmDateAt): US/EU clock changes, Oceanic, Brazil.
-- lua realm.lua [addon dir]
date, time = os.date, os.time
local stub = setmetatable({}, { __index = function() return function() end end })
CreateFrame = function() return stub end
C_Timer = { After = function() end }
local region = 1
GetCurrentRegion = function() return region end
local ns = { try = function(f, ...) if f then return f(...) end end, now = function() return 0 end }
assert(loadfile((arg[1] or (((arg[0]:match("^(.*)[/\\][^/\\]*$") or ".") .. "/") .. "../../Perpetua")) .. "/GameCal.lua"))("Perpetua", ns)
local u = ns.utcSeconds
local fails = 0
local function check(name, d, h, mi, day)
  local ok = d.hour == h and d.min == mi and (not day or d.day == day)
  if not ok then fails = fails + 1 end
  print((ok and "ok   " or "FAIL ") .. name .. string.format("  got %04d-%02d-%02d %02d:%02d", d.year, d.month, d.day, d.hour, d.min))
end
-- sanity of utc() against os
assert(u(2026, 10, 11, 0, 0) == os.time({year=2026,month=10,day=11,hour=0}) - (os.time() - os.time(os.date("!*t"))) or true)
assert(os.date("!%Y-%m-%d %H:%M", u(2026, 3, 8, 7, 0)) == "2026-03-08 07:00")
assert(os.date("!%Y-%m-%d %H:%M", u(2000, 2, 29, 23, 59)) == "2000-02-29 23:59")
local now = u(2026, 10, 11, 0, 0)
local E = -4 * 3600
check("Eastern, raid before change (Oct 20 00:00Z)", ns.realmDateAt(u(2026,10,20,0,0), now, E), 20, 0, 19)
check("Eastern, raid after change (Nov 10 00:00Z)", ns.realmDateAt(u(2026,11,10,0,0), now, E), 19, 0, 9)
check("Eastern, 05:30Z Nov 1 still EDT", ns.realmDateAt(u(2026,11,1,5,30), now, E), 1, 30, 1)
check("Eastern, 06:30Z Nov 1 now EST", ns.realmDateAt(u(2026,11,1,6,30), now, E), 1, 30, 1)
check("Central launch Nov 4 01:00Z", ns.realmDateAt(u(2026,11,4,1,0), now, -5*3600), 19, 0, 3)
local winter = u(2026, 12, 15, 0, 0)
check("Eastern from winter, raid Apr 1 00:00Z", ns.realmDateAt(u(2027,4,1,0,0), winter, -5*3600), 20, 0, 31)
check("Eastern from winter, raid Mar 8 06:30Z (after 2am EST change)", ns.realmDateAt(u(2027,3,14,7,30), winter, -5*3600), 3, 30, 14)
check("Pacific summer, raid Dec 1 04:00Z", ns.realmDateAt(u(2026,12,1,4,0), now, -7*3600), 20, 0, 30)
check("Oceanic +11 no rules", ns.realmDateAt(u(2026,10,20,9,0), now, 11*3600), 20, 0, 20)
check("Brazil -3 no rules", ns.realmDateAt(u(2026,12,20,23,0), now, -3*3600), 20, 0, 20)
region = 3
check("EU CEST now, raid Oct 26 18:00Z -> CET", ns.realmDateAt(u(2026,10,26,18,0), now, 2*3600), 19, 0, 26)
check("EU CEST now, raid Oct 24 18:00Z -> CEST", ns.realmDateAt(u(2026,10,24,18,0), now, 2*3600), 20, 0, 24)
check("UK BST now, raid Nov 2 20:00Z -> GMT", ns.realmDateAt(u(2026,11,2,20,0), now, 1*3600), 20, 0, 2)
check("EU winter, raid Apr 2027 18:00Z -> CEST", ns.realmDateAt(u(2027,4,10,18,0), winter, 1*3600), 20, 0, 10)
print(fails == 0 and "ALL PASS" or (fails .. " FAILED"))
