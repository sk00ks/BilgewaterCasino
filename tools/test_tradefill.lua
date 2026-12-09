-- Trade helper pieces: the agreed gold goes in a
-- moment after the window opens and only for that same trade, it is read back (and the
-- note says to type it when the client didn't take it, with REFILL), the other side's
-- gold is checked against the agreement, out-of-range trades say so, and the house's
-- PAY NEXT pays requested cash-outs oldest first, skipping frozen books.
-- node run.js test_tradefill.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local host = T.newClient("Grizzle", 200 * GOLD)
local p1 = T.newClient("Pitboss", 50 * GOLD)
local p2 = T.newClient("Sprocket", 50 * GOLD)
for _, c in ipairs({ host, p1, p2 }) do c.fire("PLAYER_LOGIN") end
run(20)

local function seatAndDeposit(p, gold)
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  host.ns.HouseSeat(p.name)
  pump()
  p.ns.RequestDeposit(gold * GOLD)
  pump()
  T.completeTrade()
  check(host.acct(p).balance == gold * GOLD, p.short .. " deposited " .. gold .. "g")
end
seatAndDeposit(p1, 10)
seatAndDeposit(p2, 8)

print("1. the gold goes in a moment after the offer is accepted, then is read back")
T.trade(p1, host)
p1.ns.RequestDeposit(2 * GOLD)
pump()
check(T.tradeOpen(), "the deposit opened a trade")
check((p1.tradeMoney or 0) == 0, "nothing is put in at once (the window may not be ready)")
run(0.3, true)
pump()
check(p1.tradeMoney == 2 * GOLD, "after a moment the agreed 2g is in")
local t = p1.ns.trade
check(t.fillWant == 2 * GOLD and t.fillOK == true, "and read back: it matches")
check((p1.ns.TradeFillText or ""):find("is in", 1, true), "the note says it's in: " .. tostring(p1.ns.TradeFillText))
check(p1.ns.TradeHelper.state == "ok" or p1.ns.TradeHelper.state == "wait", "the status line is green or waiting, not red: " .. tostring(p1.ns.TradeHelper.state))
T.completeTrade()
check(host.acct(p1).balance == 12 * GOLD, "booked: 12g")

print("2. a client that won't take the gold: the note says to type it, REFILL retries")
local realSet = p1.env.SetTradeMoney
p1.env.SetTradeMoney = function() error("blocked") end
T.trade(p1, host)
p1.ns.RequestDeposit(1 * GOLD)
pump()
run(0.3, true)
pump()
t = p1.ns.trade
check(t.fillOK == false, "read back: the gold box is empty")
check((p1.ns.TradeFillText or ""):find("yourself", 1, true), "the note says enter 1g yourself: " .. tostring(p1.ns.TradeFillText))
check(p1.ns.TradeHelper.refill:IsShown(), "REFILL is offered")
check(p1.ns.TradeHelper.state == "stop", "and the status line says STOP")
p1.env.SetTradeMoney = realSet
p1.ns.RefillTrade()
run(0.3, true)
pump()
check(p1.tradeMoney == 1 * GOLD and p1.ns.trade.fillOK == true, "REFILL put it in")
check(not p1.ns.TradeHelper.refill:IsShown(), "and REFILL goes away")

print("3. typing a different amount by hand is caught")
p1.env.SetTradeMoney(5000) -- the player changes the box to 50s
pump()
check(p1.ns.trade.fillOK == false and (p1.ns.TradeFillText or ""):find("yourself", 1, true), "50s instead of 1g: flagged")
p1.env.SetTradeMoney(1 * GOLD)
pump()
check(p1.ns.trade.fillOK == true, "back to 1g: fine again")
-- the house sees what the player put in against the agreed deposit
check(not (host.ns.TradeFillText or ""):find("not", 1, true), "the house sees the agreed 1g: no warning")
p1.env.SetTradeMoney(3 * GOLD)
pump()
check((host.ns.TradeFillText or ""):find("Don't press Trade", 1, true), "the house is warned when 3g arrives for a 1g deposit: " .. tostring(host.ns.TradeFillText))
check(host.ns.TradeHelper.state == "stop", "the house's status line says STOP too")
p1.env.SetTradeMoney(1 * GOLD)
pump()
T.completeTrade()
check(host.acct(p1).balance == 13 * GOLD, "booked: 13g")

print("4. a fill meant for one trade never lands in the next")
T.trade(p1, host)
p1.env.InitiateTrade()
pump()
p1.tradeMoney = 0
p1.ns.FillTrade(host.name, 7 * GOLD)
-- that window closes and another opens before the fill fires
p1.fire("TRADE_SHOW")
p1.tradeMoney = 0
run(0.3, true)
pump()
check((p1.tradeMoney or 0) ~= 7 * GOLD, "the first window's gold was not put in the second")
T.closeTrade()
p1.fire("TRADE_CLOSED") host.fire("TRADE_CLOSED")
p1.tradeMoney, host.tradeMoney = 0, 0
run(3)
pump()

print("5. out of trade range: said plainly, no trade asked for")
host.env.CheckInteractDistance = function() return false end
host.target = p2
p2.target = host
local before = #host.out
check(host.ns.OpenTrade(p2.name) == false and not T.tradeOpen(), "no trade opened out of range")
local said = false
for i = before + 1, #host.out do if tostring(host.out[i]):find("too far away", 1, true) then said = true end end
check(said, "the host is told to move closer")
host.env.CheckInteractDistance = function() return true end

print("6. PAY NEXT: requested cash-outs, oldest first, frozen books skipped")
local B1, B2 = p1.ns.Board, p2.ns.Board
B2.RequestCashout(host.name, 3 * GOLD)
pump()
run(2)
B1.RequestCashout(host.name, 4 * GOLD)
pump()
local H = host.house()
local name, amt, waiting = host.ns.HouseNextCashout(H)
check(waiting == 2 and name == p2.name and amt == 3 * GOLD, "two waiting; Sprocket asked first: 3g")
host.acct(p2).dispute = { player = 1 }
name, amt, waiting = host.ns.HouseNextCashout(H)
check(waiting == 1 and name == p1.name and amt == 4 * GOLD, "Sprocket's books disagree: skipped, Pitboss next")
host.acct(p2).dispute = nil
host.target, p2.target = p2, host
host.ns.HousePayNext()
pump()
check(H.pendingPayout and H.pendingPayout.name == p2.name and H.pendingPayout.amount == 3 * GOLD, "PAY NEXT offered Sprocket 3g")
check(T.tradeOpen(), "and opened the trade")
run(0.3, true)
pump()
check(host.tradeMoney == 3 * GOLD and host.ns.trade.fillOK, "the accepted 3g went in and was read back")
T.completeTrade()
check(host.acct(p2).balance == 5 * GOLD and host.acct(p2).cashRequest == nil, "paid: Sprocket 5g left, request closed")
name, amt, waiting = host.ns.HouseNextCashout(H)
check(waiting == 1 and name == p1.name, "Pitboss is next")
host.target, p1.target = p1, host
host.ns.HousePayNext()
pump()
T.completeTrade()
check(host.acct(p1).cashRequest == nil and host.acct(p1).balance == 9 * GOLD, "Pitboss paid 4g, 9g left")
name, amt, waiting = host.ns.HouseNextCashout(H)
check(waiting == 0 and name == nil, "nothing left to pay")
check(host.ns.HousePayNext() == nil, "PAY NEXT with nothing waiting just says so")

print("7. the helper stays on screen: right, else left, else under the trade window")
do
  local UI, TF, UIP = host.ns.UI, host.env.TradeFrame, host.env.UIParent
  local h = host.ns.TradeHelper
  local where
  h.SetPoint = function(_, p) where = p end
  TF.GetLeft = function() return 300 end
  TF.GetRight = function() return 640 end
  UIP.GetRight = function() return 1920 end
  check(UI.PlaceTradeHelper(h) == "right" and where == "TOPLEFT", "room on the right: beside it, right")
  TF.GetLeft, TF.GetRight = function() return 1500 end, function() return 1840 end
  check(UI.PlaceTradeHelper(h) == "left" and where == "TOPRIGHT", "at the right edge: it moves to the left")
  UIP.GetRight = function() return 500 end
  TF.GetLeft, TF.GetRight = function() return 100 end, function() return 440 end
  check(UI.PlaceTradeHelper(h) == "below" and where == "TOP", "no room either side: under the trade window")
end
print("TRADE FILL TESTS PASSED")
