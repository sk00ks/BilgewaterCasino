-- The leaderboard (Leaderboard.lua + the LEADERS page): opt-in, signed lines over
-- Bilgewater Net. Players share spins, net (or hide it) and biggest win; houses share
-- volume and paid out; malformed lines are refused; withdrawing takes a line down.
-- Harness only.  node run.js test_leaderboard.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run

local A = T.newClient("Nix", 100 * 10000)
local B = T.newClient("Brixi", 100 * 10000)
local C = T.newClient("Grim", 100 * 10000)
for _, x in ipairs(T.list) do x.house().open = false x.fire("PLAYER_LOGIN") end
run(10)
local function know(x, y) x.ns.Net.AddPeer(y.name, "test") y.ns.Net.AddPeer(x.name, "test") end
know(A, B) know(B, C)
run(15)

print("1. off by default: nothing shared")
local LA = A.ns.Leaderboard
check(LA and not LA.Settings().player and not LA.Settings().house, "both boxes start off")
check(LA.Body() == "off" and LA.Publish() == nil, "nothing to publish, nothing withdrawn")

print("2. the body: checked both ways")
local P = LA.Parse
check(P("1~10~-500~2000~kettles~~~").player and P("1~10~-500~2000~kettles~~~").net == -500, "a player line")
check(P("1~10~x~2000~~~~").hideNet, "net hidden")
check(P("1~~~~~3~9000~8600").house and P("1~~~~~3~9000~8600").paid == 8600, "a house line")
check(P("off").off and P("1~~~~~~~").off, "withdrawn")
for _, bad in ipairs({ "2~10~5~5~~~~", "1~-3~5~5~~~~", "1~10~5~5~nope~~~", "1~10~1e5~5~~~~", "1~10~5~5~~3~~",
  "1~~~5~~~~", "1~10~nan~5~~~~", "1~10~5~0x10~~~~", ("1~" .. ("9"):rep(20) .. "~5~5~~~~") }) do
  check(P(bad) == nil, "refused: " .. bad)
end

print("3. a player opts in: the line reaches others, signed")
A.ns.db.stats = { real = { kettles = { n = 12, cost = 1200, win = 2000, wins = 3, hits = 1, best = 900, bestCost = 100 } }, practice = {}, since = 0 }
LA.Set("player", true)
run(20)
local e = C.ns.Leaderboard.found[A.name]
check(e and e.player and e.spins == 12 and e.net == 800 and e.best == 900 and e.bestGame == "kettles", "Grim sees Nix: 12 spins, +800, best 900 on kettles")
check(LA.found[A.name] ~= nil, "and Nix sees their own line")
LA.Set("hideNet", true)
run(20)
e = C.ns.Leaderboard.found[A.name]
check(e and e.hideNet and e.net == nil and e.best == 900, "Hide my net: the net is gone from the line, the rest stays")

print("4. a house opts in")
local LB2 = B.ns.Leaderboard
local hs = B.ns.HouseStats()
hs.n, hs.wager, hs.paid = 40, 50000, 47000
LB2.Set("house", true)
run(20)
e = C.ns.Leaderboard.found[B.name]
check(e and e.house and e.wager == 50000 and e.paid == 47000 and e.hSpins == 40 and not e.player, "Grim sees Brixi's house: 50000 wagered, 47000 paid")
local rows = C.ns.Leaderboard.Rows("volume")
check(#rows == 1 and rows[1].origin == B.name, "the house board lists it")
check(#C.ns.Leaderboard.Rows("net") == 1, "the player board lists Nix only")

print("5. a forged line is refused")
local CN = C.ns.Net
local before = C.ns.Leaderboard.found[A.name].best
local r = { origin = A.name, kind = "lb", seq = CN.Clock() + 50, exp = CN.Clock() + 3600, body = "1~12~x~99999999~kettles~~~", sig = ("ab"):rep(64) }
r.id = A.name .. "/lb/" .. r.seq
C.ns.NetDeliver(B.name, CN.Wire(r, 1), "WHISPER")
run(5)
check(C.ns.Leaderboard.found[A.name].best == before, "a line with a bad signature changes nothing")

print("6. opting out takes the line down")
LA.Set("player", false)
LA.Set("hideNet", false)
run(20)
check(C.ns.Leaderboard.found[A.name] == nil, "Nix's line is gone for Grim")
check(LA.Publish() == nil, "and nothing more is sent while off")

print("7. the page")
local L = C.ns.Lobby
L:Show("board", true)
check(L.current == "board" and L.pages.board:IsShown(), "LEADERS opens the leaderboard page")
L.lbView = "volume"
L:RefreshBoard()
check(L.lbRows[1]:IsShown() and L.lbRows[1].cells[2]:GetText():find("Brixi"), "house volume: Brixi's house on top")
L.lbView = "net"
L:RefreshBoard()
check(not L.lbRows[1]:IsShown() and L.lbEmpty:IsShown(), "players: none shared now, it says so")
L.lbShare.scripts.OnClick(L.lbShare)
check(C.ns.Leaderboard.Settings().player, "ticking the box shares your line")
run(5)
L:RefreshBoard()
check(L.lbRows[1]:IsShown() and L.lbRows[1].cells[2]:GetText():find("Grim"), "and it's on your own board")

print("LEADERBOARD TESTS PASSED")
