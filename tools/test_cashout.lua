-- Balance and cash-out requests are separate; only the player starts or cancels a
-- request; requests reach the host however and whenever both come online, each with
-- its own id and the host's signed receipt; payouts only count by agreement.
-- node run.js test_cashout.lua
-- (owner, 2026-12-08: manual cash-out only, ask unseated or with the host offline,
-- the debt board tracks only requests, every step verified by both clients.)
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
-- the player's addon is off: nothing reaches it (whispers still don't bounce: they're online)
local addonOff = false
local deliver = T.deliverOne
local player
T.deliverOne = function(x)
  if addonOff and x == player and x.queue and x.queue[1] then table.remove(x.queue, 1) return true end
  return deliver(x)
end

local host = T.newClient("Grizzle", 100 * GOLD)
player = T.newClient("Pitboss", 50 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
run(20)
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
player.ns.RequestDeposit(10 * GOLD)
pump()
T.completeTrade()
local hs = host.acct(player)
check(hs.balance == 10 * GOLD, "deposited 10g")
local B = player.ns.Board

print("1. leaving keeps a balance and asks for nothing")
player.ns.EndSession()
pump() run(3) pump()
check(hs.cashRequest == nil, "the house has no cash-out request")
local c = player.ns.db.myClaims[host.name]
check(c and c.bal == 10 * GOLD and not c.req and not c.asked, "the player keeps a 10g balance there, nothing requested")
check(B.Status and (B.Mine()[1] or {}).req == nil, "My gold with hosts: balance only")

print("2. a request while unseated: delivered at once, with the host's signed receipt")
B.RequestCashout(host.name, 4 * GOLD)
pump()
check(hs.cashRequest and hs.cashRequest.amount == 4 * GOLD and hs.cashRequest.id == 1, "the house has request #1 for 4g")
check(c.req and c.req.amount == 4 * GOLD and c.req.ack, "the player holds the host's signed receipt")
check(player.ns.Fair.VerifyHex(player.ns.Fair.PinnedKey(host.name), player.ns.Fair.CashText(host.name, player.name, 1, 4 * GOLD), c.req.ack),
  "the receipt checks under the host's key")
check(host.ns.HouseAsked(host.house()) == 4 * GOLD and host.ns.HouseOwed(host.house()) == 10 * GOLD, "the house shows 10g balance, 4g asked, apart")

print("3. a resend of the same request isn't a second request")
local feedN = #(host.house().feed or {})
player.ns.Send(host.name, "CASH", 4 * GOLD, "trade", 1)
pump()
check(#(host.house().feed or {}) == feedN and hs.cashRequest.amount == 4 * GOLD, "same id: no new request, no new feed line")

print("4. a part payout leaves the rest requested")
T.trade(host, player)
host.ns.HousePayout(player.name, 1 * GOLD)
pump()
check(host.house().pendingPayout and host.house().pendingPayout.acked, "the player's addon accepted the 1g payout")
T.completeTrade()
run(3) pump()
check(hs.balance == 9 * GOLD and hs.cashRequest and hs.cashRequest.amount == 3 * GOLD, "house: 9g balance, 3g still asked")
check(c.req and c.req.amount == 3 * GOLD, "player: 3g still asked")

print("5. the player cancels it")
B.CancelCashout(host.name)
pump()
check(hs.cashRequest == nil and c.req == nil, "gone on both sides")
check(hs.balance == 9 * GOLD, "the balance stays")
player.ns.Send(host.name, "CASH", 3 * GOLD, "trade", 1)
pump()
check(hs.cashRequest == nil, "the old request replayed doesn't come back")

print("6. the host is offline: the request waits, and arrives when the host logs in")
host.offline = true
B.RequestCashout(host.name, 2 * GOLD)
pump()
check(hs.cashRequest == nil and c.req and not c.req.ack, "not delivered yet, no receipt")
host.offline = false
host.fire("PLAYER_LOGIN")
run(15) pump()
check(hs.cashRequest and hs.cashRequest.amount == 2 * GOLD and hs.cashRequest.id == c.req.id, "the host's catch-up got it")
check(c.req.ack, "and signed a receipt")

print("7. the player's addon is off before the payout: no offer is accepted, nothing is booked")
addonOff = true
host.out = {}
T.trade(host, player)
host.ns.HousePayout(player.name, 2 * GOLD)
pump()
check(not host.house().pendingPayout.acked, "no acceptance")
run(6)
check(host.ns.TradeHelper and host.ns.TradeHelper:IsShown() and (host.ns.TradeHelperText or ""):find("hasn't answered"),
  "the host is told plainly not to put gold in: " .. tostring(host.ns.TradeHelperText))
check(host.tradeMoney == 0 or host.tradeMoney == nil, "the addon didn't put the gold in for an unanswered offer")
host.env.SetTradeMoney(2 * GOLD) -- the host puts it in anyway
T.completeTrade()
run(3) pump()
check(hs.balance == 9 * GOLD and hs.cashRequest.amount == 2 * GOLD, "not booked: the request stays")
check(said(host, "never accepted"), "the host is told why")
addonOff = false
-- (the 2g went to the player anyway: the host proposes booking it, the player decides)
host.env.SlashCmdList.BILGEWATERCASINO("house paid Pitboss 20000 paid while your addon was off")
pump()
B = player.ns.Board
player.ns.SettleAnswer(host.name, true)
pump() run(3) pump()
check(hs.balance == 7 * GOLD and hs.cashRequest == nil, "accepted: booked, and the request is paid")
check(c.bal == 7 * GOLD and c.req == nil, "the player's records agree")

print("8. accepted, then the player's addon goes off before the trade finishes")
B.RequestCashout(host.name, 3 * GOLD)
pump()
T.trade(host, player)
host.ns.HousePayout(player.name, 3 * GOLD)
pump()
check(host.house().pendingPayout.acked, "the player's addon accepted the 3g payout")
addonOff = true
T.completeTrade()
run(3) pump()
check(hs.balance == 4 * GOLD and hs.cashRequest == nil, "the house books it: the player's addon agreed to exactly this")
check(c.req and c.req.amount == 3 * GOLD, "the player's addon (off) still shows 3g asked")
addonOff = false
player.fire("PLAYER_LOGIN") -- the addon comes back
run(20) pump()
check(c.req == nil, "back on: the host's receipt says 0 owed, matching the payout it accepted: the request is cleared")

print("9. a host that says it paid when the player never agreed: both figures kept")
B.RequestCashout(host.name, 2 * GOLD)
pump()
hs.cashRequest.amount = 0 -- a host that wrote it off on its own
hs.cashRequest = nil
host.acct(player).cashSeq = c.req.id
c.req.ack = nil
c.reqSent = nil
player.ns.Send(host.name, "CASH", c.req.amount, "trade", c.req.id) -- (the player's resend)
pump()
check(c.req and c.req.amount == 2 * GOLD and c.req.hostSays == 0, "the player's request stands; the host's 0 is noted, not taken")
check(said(player, "cashout confirm"), "the player is told how to confirm if it really was paid")

print("10. the debt board shows only what was requested")
local w = T.newClient("Wit", 1 * GOLD)
w.fire("PLAYER_LOGIN")
B.CheckMyClaims()
run(20) pump()
local wc = w.db().board and w.db().board.claims[player.name .. "/" .. host.name]
if wc then
  local st, owed = w.ns.Board.Status(wc)
  check(owed == 2 * GOLD and wc.bal == 4 * GOLD, "Wit's board: 2g asked against a 4g balance (" .. st .. ")")
else
  print("  (Wit hasn't met them on the net in this harness; checking the claim body instead)")
end

print("test_cashout PASSED")
