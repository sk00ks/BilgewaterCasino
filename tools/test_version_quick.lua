-- Build fingerprints and bug reports.  node run.js test_version_quick.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump

local host = T.newClient("Gallywix", 1000 * 10000)
local player = T.newClient("Sassy", 300 * 10000)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")

print("1. both clients take the same fingerprint")
local fp = player.ns.BuildPrint()
check(fp:match("^%x%x%x%x%x%x%x%x$") ~= nil, "fingerprint is 8 hex digits (" .. fp .. ", over " .. player.ns.buildBytes .. " bytes)")
check(host.ns.BuildPrint() == fp, "host and player agree")
check(player.ns.PROTOCOL == 8, "protocol 8")

print("2. a math change moves the fingerprint")
do
  local ns2 = { RegisterGame = function() end }
  -- rebuild a fresh copy of Core + one engine, nudge a pay, and compare
  local env = setmetatable({}, { __index = player.env })
  local function load(f) assert(loadfile("../BilgewaterCasino/" .. f, "t", env))("BilgewaterCasino", ns2) end
  load("Core.lua") load("VaultEngine.lua")
  local a = ns2.BuildPrint()
  ns2.buildPrint = nil
  ns2.VaultEngine.Pays[ns2.VaultEngine.SEVEN] = 81
  local b = ns2.BuildPrint()
  ns2.buildPrint = nil
  ns2.VaultEngine.Pays[ns2.VaultEngine.SEVEN] = 80
  ns2.VaultEngine.Symbols[ns2.VaultEngine.SEVEN].name = "Renamed Ruby"
  local c = ns2.BuildPrint()
  check(a ~= b, "changing a pay changes it")
  check(a == c, "renaming a symbol doesn't")
end

print("3. the house turns away a different build")
host.ns.buildPrint = "deadbeef"
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
local said = table.concat(player.out, "\n")
check(said:find("different build", 1, true) and said:find("deadbeef", 1, true) and said:find(fp, 1, true), "player is told both builds")
check(not (player.session() and player.session().seated), "player not seated")
local hsaid = table.concat(host.out, "\n")
check(hsaid:find("Turned away", 1, true), "host is told too")

print("4. same build: the seat request goes through")
host.ns.buildPrint = fp
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
check(host.popups[#host.popups] and host.popups[#host.popups].which == "BILGEWATERCASINO_INVITE", "host is asked to seat them")
host.ns.HouseSeat(player.name)
pump()
check(player.session() and player.session().seated, "player is seated")

print("5. /bilgewater version and /bilgewater bug")
player.out = {}
player.env.SlashCmdList.BILGEWATERCASINO("version")
check(table.concat(player.out, "\n"):find(fp, 1, true), "version prints the fingerprint")
player.ns.errors[1] = { at = "12:00:00", msg = "Interface/AddOns/BilgewaterCasino/VaultUI.lua:10: oops", count = 2 }
player.env.SlashCmdList.BILGEWATERCASINO("bug the reels froze")
local r = player.ns.BugReport("the reels froze")
check(r:find("the reels froze", 1, true) and r:find(fp, 1, true) and r:find("at Gallywix", 1, true), "report has the note, build and table")
check(r:find("VaultUI.lua:10: oops", 1, true) and r:find("x2", 1, true), "report has our Lua errors")
check(not r:find("|c", 1, true), "no color codes in the report")

print("QUICK VERSION TESTS PASSED")
