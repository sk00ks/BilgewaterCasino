-- Table gold moves by trade only (owner, 2026-12-08): mail can't be checked from both
-- sides, so the addon never sends table gold by mail, and mail sent anyway isn't booked.
--   node run.js test_nomail.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
local function clearOut(c) c.out = {} end
local function sent(c, verb, fn)
  local n, deliver = 0, T.deliverOne
  T.deliverOne = function(x)
    if x.queue and x.queue[1] and x.queue[1][4] == c.name and x.queue[1][2]:match("^" .. verb .. "|") then n = n + 1 end
    return deliver(x)
  end
  fn()
  T.deliverOne = deliver
  return n
end

local host = T.newClient("Grizzle", 1000 * GOLD)
local player = T.newClient("Pitboss", 300 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "seated")
check(host.ns.TABLE_MAIL == false, "table mail is off")
player.ns.RequestDeposit(20 * GOLD)
pump()
T.completeTrade()
check(ps.balance == 20 * GOLD and hs.balance == 20 * GOLD, "a trade deposit still works: both books 20g")

print("1. no mail deposit")
host.fire("MAIL_SHOW") player.fire("MAIL_SHOW")
run(2)
clearOut(player)
local before = player.money
local tri = sent(player, "TRI", function() player.ns.MailDeposit(5 * GOLD) pump() end)
check(#host.mail == 0 and player.money == before and tri == 0, "nothing mailed, nothing offered")
check(said(player, "by TRADE"), "the player is told to trade")

print("2. cash-outs are by trade")
host.popups = {}
player.ns.RequestCashout("mail")
pump()
check(hs.cashRequest and hs.cashRequest.mode == "trade", "a 'mail' cash-out asks for a trade")
check(host.popups[#host.popups].which == "BILGEWATERCASINO_CASHOUT", "the host gets the trade payout popup")
clearOut(host)
host.ns.MailPayout(player.name, 5 * GOLD)
pump()
check(#player.mail == 0 and hs.balance == 20 * GOLD and said(host, "by TRADE"), "the host can't mail a payout")
check(not player.env.StaticPopupDialogs.BILGEWATERCASINO_CASHMODE.button3, "the cash-out popup has no By Mail button")

print("3. an older house offering a mail payout gets no acceptance")
local tra = sent(player, "TRA", function() host.ns.Send(player.name, "TRI", "mpay", 5 * GOLD) pump() end)
check(tra == 0, "the player's client doesn't accept it")

print("4. an older player mails a deposit anyway: flagged, never booked")
player.ns.TABLE_MAIL = true -- (the old version's mail button)
tra = sent(host, "TRA", function() player.ns.MailDeposit(5 * GOLD) pump() end)
player.ns.TABLE_MAIL = false
check(tra == 0, "the house's client didn't accept the mail offer")
check(#host.mail == 1 and (hs.mailExpected or 0) == 0, "the mail is in the house's inbox, not expected on the books")
check(said(host, "older version") and said(host, "house received Pitboss 50000"), "the host is told how to return or book it")
clearOut(host)
host.fire("MAIL_INBOX_UPDATE")
run(1)
check(said(host, "Return it to them") or said(host, "RETURN it"), "the mail is flagged in the mailbox")
host.env.TakeInboxMoney(1)
run(12) pump()
check(hs.balance == 20 * GOLD and ps.balance == 20 * GOLD, "taking it doesn't book it")
host.env.SlashCmdList.BILGEWATERCASINO("house received pitboss 50000 mailed by an old build")
pump()
player.ns.SettleAnswer(host.name, true)
pump() run(6) pump()
check(hs.balance == 25 * GOLD and ps.balance == hs.balance, "the host can still propose booking it; the player accepts")
host.fire("MAIL_CLOSED") player.fire("MAIL_CLOSED")

print("5. leaving with gold asks for nothing (cash-out is manual); asking from the board asks for a trade")
host.popups = {}
hs.cashRequest = nil -- (whatever earlier sections asked for)
player.ns.EndSession()
pump()
check(hs.cashRequest == nil, "leaving files no request")
clearOut(player)
player.env.SlashCmdList.BILGEWATERCASINO("cashout Grizzle")
pump()
check(hs.cashRequest and hs.cashRequest.mode == "trade", "the house got a trade payout request")
local c = player.ns.db.myClaims[host.name]
check(c and c.asked and c.req, "it's on the player's debt board")
check(said(player, "by trade"), "asking from the board asks for a trade")

print("ALL NOMAIL TESTS PASSED")
