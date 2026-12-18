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

print("6. the report: fingerprint, client, ledger, links, and no secrets")
T.trade(player, host)
player.ns.RequestDeposit(10 * 10000)
pump() T.run(0.3, true)
T.completeTrade()
check(player.session().balance == 100000, "deposited 10g")
check(player.ns.Spin(100, "kettles"), "one spin")
pump() T.run(5, true) pump()
r = player.ns.BugReport("the reels froze")
check(r:find("fingerprint " .. fp, 1, true), "report names the fingerprint")
check(r:find("client ", 1, true) and r:find("interface ", 1, true), "report has client info")
check(r:find("ledger at this table", 1, true) and r:find("#1 ", 1, true), "report has the last ledger entries")
local secrets = {}
local seed = player.ns.Fair.SeedFor(player.ns.Me())
if seed then secrets[#secrets + 1] = seed end
local s = player.session()
for _, k in ipairs({ "seed", "serverSeed", "clientSeed", "secret", "nextSeed" }) do
  if type(s[k]) == "string" and #s[k] >= 16 then secrets[#secrets + 1] = s[k] end
end
check(#secrets > 0, "found a secret to look for (" .. #secrets .. ")")
-- even if a log line held one, it comes out cut
player.ns.Log("test line with a seed %s", secrets[1])
local r2 = player.ns.BugReport("seed " .. secrets[1])
local leaked = false
for _, x in ipairs(secrets) do
  if r2:find(x, 1, true) or r2:find(x:sub(1, 16), 1, true) then leaked = true end
end
check(not leaked, "no key seed or table secret in the report, even from a log line or the note")
check(not r2:find(("%x"):rep(16)), "no hex run of 16+ characters at all")
local hr = host.ns.BugReport("")
local hledger = hr:match("house ledger, seat A.-\n\n") or ""
check(hledger:find("spin no. 1, cost", 1, true) and not hledger:find("Sassy", 1, true), "house ledger shows seats by letter, not names")
check(player.ns.BUG_LINKS.github:find("^https://github.com/sk00ks/BilgewaterCasino/issues/new") and player.ns.BUG_LINKS.curseforge:find("^https://www.curseforge.com/"), "links: GitHub issue form and CurseForge")
player.ns.ShowBugReport("x")
local f = player.ns.bugBox
check(f and f.links and f.links[1]:GetText() == player.ns.BUG_LINKS.github and f.links[2]:GetText() == player.ns.BUG_LINKS.curseforge, "window shows both links to copy")
check(f.edit:GetText():find("fingerprint " .. fp, 1, true), "window holds the report")
player.ns.Lobby:Build()
check(player.ns.Lobby.bugBtn and player.ns.Lobby.bugBtn.scripts.OnClick, "the casino window has a bug button")
player.ns.bugBox.report = nil
player.ns.Lobby.bugBtn.scripts.OnClick()
check(player.ns.bugBox.report and player.ns.bugBox.report:find("not given", 1, true), "the button opens a fresh report")

print("QUICK VERSION TESTS PASSED")
