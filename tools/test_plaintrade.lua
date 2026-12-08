-- Plain trades between a player and their host are never booked at the table.
-- node run.js test_plaintrade.lua
-- (Live, 2026-12-08: a player was stood up with 3g at a house, then traded the host
-- 1g twice as ordinary trades, once unseated and once seated. The host's client booked
-- both as deposits and showed 5g owed while holding 4g 90c. That house was on v0.18.5,
-- which booked every trade from an account holder; this replays the same sequence on
-- the current code, plus a DEPOSIT whose trade was cancelled, which must not carry
-- over to the next, unrelated trade.)
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
local function plainTrade(giver, copper)
  giver.env.InitiateTrade()
  giver.env.SetTradeMoney(copper)
  T.completeTrade()
end
local function cancelTrade(a, b)
  T.closeTrade()
  a.tradeMoney, b.tradeMoney = 0, 0
  a.fire("TRADE_CLOSED") b.fire("TRADE_CLOSED")
  T.pump()
end

local host = T.newClient("Gor Dun", 4 * GOLD)
local player = T.newClient("Ama Lia", 50 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Gor Dun")
pump()
host.ns.HouseSeat(player.name)
pump()
local hs = host.acct(player)
check(player.session() and player.session().seated and hs and hs.seated, "seated")

print("1. an agreed 3g deposit is booked")
player.ns.RequestDeposit(3 * GOLD)
pump()
T.completeTrade()
check(hs.balance == 3 * GOLD and player.session().balance == 3 * GOLD, "both books show 3g")

print("2. the house stands the player up; they keep 3g there")
host.ns.HouseUnseat(player.name, "stood up")
pump() run(3) pump()
check(hs.balance == 3 * GOLD, "the house still owes 3g")

print("3. an ordinary 1g trade while unseated -> not booked")
host.out, player.out = {}, {}
plainTrade(player, 1 * GOLD)
run(3) pump()
check(hs.balance == 3 * GOLD, "the house still shows 3g owed (got " .. host.ns.Money(hs.balance, true) .. ")")
check(not said(host, "deposited"), "the house's feed/chat says no deposit")

print("4. sat back down, another ordinary 1g trade -> not booked")
player.env.SlashCmdList.BILGEWATERCASINO("play Gor Dun")
pump()
host.ns.HouseSeat(player.name)
pump() run(3) pump()
host.out, player.out = {}, {}
plainTrade(player, 1 * GOLD)
run(3) pump()
check(hs.balance == 3 * GOLD, "the house still shows 3g owed (got " .. host.ns.Money(hs.balance, true) .. ")")
check(player.session() == nil or player.session().balance == 3 * GOLD, "the player's book agrees")
check(said(player, "private trade") or said(player, "wasn't counted"), "the player is told it was private")

print("5. a DEPOSIT whose trade was cancelled doesn't book the next, ordinary trade")
player.ns.RequestDeposit(1 * GOLD)
pump()
cancelTrade(player, host)
run(3) pump()
host.out = {}
plainTrade(player, 1 * GOLD)
run(3) pump()
check(hs.balance == 3 * GOLD, "the house still shows 3g owed (got " .. host.ns.Money(hs.balance, true) .. ")")
check(player.session().balance == 3 * GOLD, "the player's book agrees")

print("6. the trade helper has no ACCEPT button of its own")
host.env.InitiateTrade()
check(host.ns.TradeHelper and host.ns.TradeHelper:IsShown(), "the note shows beside the trade window")
check(not host.ns.TradeHelper.btn, "no ACCEPT TRADE button beside Blizzard's Trade button")
cancelTrade(host, player)

print("7. the host can't fix a phantom deposit alone: /bilgewater house paid proposes it, the player decides")
hs.balance = 5 * GOLD -- what the old build left behind (on both sides)
player.session().balance = 5 * GOLD
host.out = {}
host.env.SlashCmdList.BILGEWATERCASINO("house paid Ama Lia 20000 phantom deposits")
pump() run(3) pump()
check(hs.balance == 5 * GOLD, "nothing changes on the host's word alone")
local pst = player.ns.db.myClaims[host.name] and player.ns.db.myClaims[host.name].settle
check(pst and pst.delta == -2 * GOLD and pst.reason == "phantom deposits", "the player's addon shows -2g and the reason")
check(said(player, "proposes a correction"), "and says so")
print("   7a. rejected -> disputed on both sides, nothing booked")
player.ns.SettleAnswer(host.name, false)
pump() run(3) pump()
check(hs.balance == 5 * GOLD and hs.settle.state == "disputed" and pst.state == "disputed", "disputed on both sides, balance unchanged")
print("   7b. offered again and accepted -> booked, signed, both books 3g")
host.env.SlashCmdList.BILGEWATERCASINO("house paid Ama Lia 20000 phantom deposits")
pump()
player.ns.SettleAnswer(host.name, true)
pump() run(6) pump()
check(hs.balance == 3 * GOLD and hs.settle.state == "complete", "the house's book is back to 3g, and both sides acknowledged it")
check(player.session().balance == 3 * GOLD, "the player's client follows the house's signed ledger")
print("   7c. a replayed acceptance books nothing twice")
host.ns.HouseHandlers.ADJA(host.house(), player.name, hs.settle.id, -2 * GOLD)
check(hs.balance == 3 * GOLD, "still 3g")
print("   7d. a player who's offline gets the proposal when their addon is next heard")
player.offline = true
host.env.SlashCmdList.BILGEWATERCASINO("house received Ama Lia 5000 mailed by hand")
pump()
player.offline = nil
run(host.ns.SETTLE_RESEND + 5)
pump() run(player.ns.SYNC_EVERY + 5) pump()
local p2 = player.ns.db.myClaims[host.name].settle
check(p2 and p2.delta == 5000 and p2.state == "offered", "the proposal reached them once they were heard from")

print("test_plaintrade PASSED")
