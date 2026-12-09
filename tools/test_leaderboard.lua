-- The leaderboard (Leaderboard.lua + the LEADERS page): only what a house and its player
-- both signed counts. Each side publishes its totals for the other from their shared
-- ledger; a pair counts only when both match exactly. One lying client changes nothing.
-- Harness only.  node run.js test_leaderboard.lua
local T = dofile("harness.lua")
local check, run, pump = T.check, T.run, T.pump
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
local a = T.newClient("Pitboss", 300 * GOLD)
local b = T.newClient("Nib", 300 * GOLD)
local w = T.newClient("Watcher", 10 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
host.house().autoSeat = true
host.ns.SetHouseOpen(true)
run(10)
local function know(x, y) x.ns.Net.AddPeer(y.name, "test") y.ns.Net.AddPeer(x.name, "test") end
for _, x in ipairs({ host, a, b }) do know(x, w) end
know(host, a) know(host, b) know(a, b)
run(15)

local function seatAndDeposit(p, gold)
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  p.ns.RequestDeposit(gold * GOLD)
  pump()
  T.completeTrade()
end
local function play(p, times)
  for i = 1, times do
    local game = i % 2 == 0 and "kettles" or "wolves"
    local list = p.ns.AllowedBets(p.session(), game)
    if list and list[1] and p.session().balance >= list[1] then
      assert(p.ns.Spin(list[1], game), "spin refused")
      pump()
    end
  end
end
local function board(kind)
  local by = {}
  for _, e in ipairs(w.ns.Leaderboard.Rows(kind)) do by[e.origin] = e end
  return by
end

print("1. both sides count the same pair from their shared ledger")
seatAndDeposit(a, 20) seatAndDeposit(b, 10)
play(a, 20) play(b, 12)
local HA = host.acct(a).lbt
local PA = a.ns.db.hostStats[host.name].lbt
check(HA and PA and HA.n > 0, "the house and the player both keep totals for the pair")
check(HA.c0 == PA.c0 and HA.lc == PA.lc and HA.n == PA.n and HA.wager == PA.wager and HA.won == PA.won and HA.best == PA.best,
  "and they're identical: same stretch of the book, same spins, bets, wins and best")
check(HA.n == 20 and HA.wager == host.acct(a).wagered and HA.won == host.acct(a).won, "20 spins, matching the account's own figures")

print("2. published and matched: the board shows only agreed figures")
for _, x in ipairs({ host, a, b }) do x.ns.Leaderboard.Publish(true) end
run(30)
local WL = w.ns.Leaderboard
local by = board("net")
check(by[a.name] and by[b.name], "the watcher sees both players (on by default)")
check(by[a.name].n == HA.n and by[a.name].net == HA.won - HA.wager and by[a.name].best == HA.best, "Pitboss: exactly the signed pair")
local houses = WL.Rows("volume")
check(#houses == 1 and houses[1].origin == host.name and houses[1].players == 2, "the house board: Grizzle, 2 players")
check(houses[1].wager == host.acct(a).lbt.wager + host.acct(b).lbt.wager, "volume is the sum of the agreed pairs")

print("3. one lying client changes nothing")
-- the player claims a much bigger best win, signed with their own real key
local PS = a.ns.db.hostStats[host.name].lbt
local realBest, realWon = PS.best, PS.won
PS.best, PS.won = realBest + 5000 * GOLD, realWon + 5000 * GOLD
a.ns.Leaderboard.Publish(true)
run(30)
by = board("best")
check(by[a.name] and by[a.name].best == HA.best, "Pitboss inflating their own record: the board keeps the last agreed figures")
PS.best, PS.won = realBest, realWon
-- the house inflates a player's figures (a friend), signed with the house's real key
local HB = host.acct(b).lbt
local bWon = HB.won
HB.won = HB.won + 9000 * GOLD
host.ns.Leaderboard.Publish(true)
run(30)
by = board("net")
check(by[b.name].net < 9000 * GOLD, "a house inflating a player: no change")
check(WL.Rows("paid")[1].won < bWon + 9000 * GOLD, "and its own paid out doesn't grow either")
HB.won = bWon
-- a record that names a pair with impossible numbers is refused outright
check(WL.Parse("lb", "2~on~Grizzle:5:3:1:1:1:1") == nil, "c0 after lc: refused")
check(WL.Parse("lb", "2~on~Grizzle:0:3:9:1:1:1") == nil, "more spins than entries: refused")
check(WL.Parse("lbh", "2~Nib:0:3:1:1:1:5") == nil, "a best win bigger than all wins: refused")
check(WL.Parse("lb", "2~maybe~") == nil and WL.Parse("lb", "1~on~") == nil, "unknown flag or version: refused")
check(WL.Parse("lb", "2~on~Grizzle:0:3:1:1e3:1:1") == nil and WL.Parse("lb", "2~on~a:b:0:3:1:1:1:1") == nil, "bad numbers or names: refused")
check(WL.Parse("lb", "2~on~Grizzle:0:3:1:100:50:50").pairs.Grizzle.wager == 100, "a good one parses")

print("4. players can hide their net or leave the board")
a.ns.Leaderboard.Set("hideNet", true)
run(30)
by = board("net")
check(by[a.name] and by[a.name].hideNet, "Hide my net: shown as hidden")
a.ns.Leaderboard.Set("show", false)
run(30)
by = board("net")
check(not by[a.name], "unticked: Pitboss leaves the player board")
check(WL.Rows("volume")[1].players == 2, "the house still counts their play in its volume")
a.ns.Leaderboard.Set("show", true)
a.ns.Leaderboard.Set("hideNet", false)

print("5. a gap in the player's book restarts their count; the house follows")
local before = a.ns.db.hostStats[host.name].lbt
before.lc = before.lc - 1 -- the player's count lost track of an entry
play(a, 3)
local P2 = a.ns.db.hostStats[host.name].lbt
check(P2.c0 > before.c0, "the player's count restarted from the gap")
a.ns.Leaderboard.Publish(true)
run(30)
local H2 = host.acct(a).lbt
check(H2.c0 == P2.c0 and H2.n == P2.n and H2.wager == P2.wager, "the house followed it from its own ledger")
host.ns.Leaderboard.Publish(true)
run(30)
local key = host.name .. "\n" .. a.name
check(WL.agreed[key] and WL.agreed[key].c0 == P2.c0, "and the pair matches again")

print("6. the page")
local L = w.ns.Lobby
L:Show("board", true)
check(L.current == "board" and L.pages.board:IsShown(), "LEADERS opens the leaderboard page")
L.lbView = "volume"
L:RefreshBoard()
check(L.lbRows[1]:IsShown() and L.lbRows[1].cells[2]:GetText():find("Grizzle"), "house volume: Grizzle")
L.lbView = "net"
L:RefreshBoard()
check(L.lbRows[1]:IsShown(), "players listed")
check(w.ns.Leaderboard.Settings().show == true, "the box starts ticked (on unless you leave)")

print("LEADERBOARD TESTS PASSED")
