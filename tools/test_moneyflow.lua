-- Money only moves on the books by agreement, and the player's balance can't drift
-- from the house's ledger.  node run.js test_moneyflow.lua
-- (v0.18.7: the owner's first live test showed 1g 1s 23c until a /reload, then 1s 23c.)
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
local function clearOut(c) c.out = {} end
-- drop every message of one kind on its way to c, while fn runs
local function dropping(c, verb, fn)
  local deliver = T.deliverOne
  T.deliverOne = function(x)
    if x == c and x.queue and x.queue[1] and x.queue[1][2]:match("^" .. verb .. "|?") then table.remove(x.queue, 1) return true end
    return deliver(x)
  end
  fn()
  T.deliverOne = deliver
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

print("1. an agreed deposit: offered, accepted, exact amount -> booked on both sides")
player.ns.RequestDeposit(10 * GOLD)
pump()
check(ps.pendingDeposit and ps.pendingDeposit.acked, "the house's client accepted the 10g deposit")
T.completeTrade()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "both books show 10g")
check(ps.pendingDeposit == nil, "the agreement is used up")

print("2. the amount changed at the last second -> booked at neither table")
clearOut(player) clearOut(host)
player.ns.RequestDeposit(5 * GOLD)
pump()
player.env.SetTradeMoney(7 * GOLD) -- typed over in the trade window
T.completeTrade()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "neither side booked the 7g")
check(said(player, "wasn't counted") and said(host, "wasn't counted"), "both are told it wasn't counted")

print("3. a private trade (no DEPOSIT clicked) between a seated player and their host -> not booked")
clearOut(player)
player.env.InitiateTrade()
player.env.SetTradeMoney(1 * GOLD)
T.completeTrade()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "the 1g gift is on neither book")
check(said(player, "private trade"), "the player is told it was a private trade")

print("4. gold traded with an item -> not booked")
player.ns.RequestDeposit(2 * GOLD)
pump()
player.env.GetTradePlayerItemLink = function(i) return i == 1 and "|Hitem:2589|h[Linen Cloth]|h" or nil end
host.env.GetTradeTargetItemLink = player.env.GetTradePlayerItemLink
player.ns.SnapshotTrade() host.ns.SnapshotTrade()
T.completeTrade()
player.env.GetTradePlayerItemLink, host.env.GetTradeTargetItemLink = nil, nil
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "the purchase is on neither book")

print("5. the house's PAY OUT (unasked): the player's client accepts, both book it")
host.ns.HousePayout(player.name, 3 * GOLD)
pump()
check(host.house().pendingPayout and host.house().pendingPayout.acked, "the player's client accepted the 3g payout")
T.completeTrade()
check(ps.balance == 7 * GOLD and hs.balance == 7 * GOLD, "both books show 7g")

print("6. a PAY OUT whose offer the player's client never accepted -> not booked; the host is told how to book it")
clearOut(host)
dropping(host, "TRA", function()
  host.ns.HousePayout(player.name, 2 * GOLD)
  pump()
  host.env.SetTradeMoney(2 * GOLD) -- (unanswered: the addon leaves it empty; the host fills it in anyway)
  T.completeTrade()
end)
check(hs.balance == 7 * GOLD, "the house didn't book it")
check(ps.balance == 7 * GOLD and ps.payWait and ps.payWait.amount == 2 * GOLD, "the player's client holds it as waiting instead of booking it (no flicker)")
check(said(player, "Waiting for the house"), "the player is told it's waiting")
run(10) pump()
check(ps.balance == 7 * GOLD, "the player's client (which did hear the offer) follows the house's ledger within seconds")
check(said(host, "never accepted") and said(host, "house paid"), "the host sees why, and /bilgewater house paid")
-- (the player really got 2g: the host proposes booking it, the player accepts, both follow)
host.env.SlashCmdList.BILGEWATERCASINO("house paid pitboss 20000 trade the addon missed")
pump()
check(hs.balance == 7 * GOLD, "proposed only: the house books nothing until the player accepts")
check(player.ns.db.myClaims[host.name].settle.state == "offered", "the player's addon shows the proposal")
player.ns.SettleAnswer(host.name, true)
pump() run(6) pump()
print("      house " .. hs.balance .. " player " .. ps.balance .. " " .. tostring(said(host, "paid") ))
check(hs.balance == 5 * GOLD and ps.balance == 5 * GOLD, "accepted: both books show 5g")
check(ps.payWait == nil, "the waiting payout is booked by the host's hand entry")

print("7. the books disagree (this client booked gold the house never did): frozen on both sides, never auto-picked")
clearOut(player) clearOut(host)
-- (this tests the freeze itself: the resolver's automatic fix, tested in test_dispute,
-- is kept from answering for the player here)
local autoAccept = player.ns.DisputeAutoAccept
player.ns.DisputeAutoAccept = function() return false end
ps.balance = ps.balance + 1 * GOLD -- what the mis-booked trade left behind
run(player.ns.SYNC_EVERY + 5)
pump()
check(ps.balance == 6 * GOLD and hs.balance == 5 * GOLD, "neither figure was taken over the other")
check(ps.dispute and ps.dispute.mine == 6 * GOLD and ps.dispute.host == 5 * GOLD, "both figures are kept")
check(hs.dispute and hs.dispute.player == 6 * GOLD, "the house's addon is told and freezes too")
check(said(player, "disagree") and said(host, "disagree"), "both are told plainly")
local okSpin, whySpin = player.ns.Spin(player.ns.AllowedBets(ps, "kettles")[1], "kettles", false, "")
check(not okSpin and tostring(whySpin):find("frozen"), "no play while frozen")
host.ns.HousePayout(player.name, 1 * GOLD)
check(not host.house().pendingPayout, "no payout while frozen")
player.ns.Lobby:Show("table", true)
check(true, "My table page draws with the warning")
print("   7b. a correction both accept clears it")
host.env.SlashCmdList.BILGEWATERCASINO("house received Pitboss 10000 the 1g trade")
pump()
player.ns.SettleAnswer(host.name, true)
pump() run(3) pump()
check(not ps.dispute and not hs.dispute and ps.balance == 6 * GOLD and hs.balance == 6 * GOLD, "both books 6g, open again")
-- (back to where the rest of this test expects it)
host.env.SlashCmdList.BILGEWATERCASINO("house paid Pitboss 10000 undo")
pump() player.ns.SettleAnswer(host.name, true) pump() run(3) pump()
check(ps.balance == 5 * GOLD and hs.balance == 5 * GOLD, "and back to 5g the same way")

print("8. a figure that differs after a spin: checked again, and frozen if it still differs (never auto-picked)")
ps.balance = ps.balance - 123
local b = player.ns.AllowedBets(ps, "kettles")[1]
check(player.ns.Spin(b, "kettles", false, ""), "spin")
pump()
run(5)
pump()
check(ps.dispute and hs.dispute and ps.balance ~= hs.balance, "after the CHK it still differs: frozen on both sides")
local fix = hs.balance - ps.balance
host.ns.HouseRecordPaid(player.name, 1, "test") -- the resolver's job; here a 1c correction both accept
pump() player.ns.SettleAnswer(host.name, true) pump() run(3) pump()
check(not ps.dispute and not hs.dispute and ps.balance == hs.balance, "a correction both accepted settles it at the house's figure after it")

print("9. stood up mid-spin: the spin is kept and settles when the house gives up on it")
local b2 = player.ns.AllowedBets(ps, "kettles")[1]
dropping(player, "SEED", function()
  check(player.ns.Spin(b2, "kettles", false, ""), "spin sent")
  pump()
end)
host.ns.HouseUnseat(player.name, "the house closed")
pump()
check(ps.cancelled and ps.seated == false, "the spin is kept as unsettled, not forgotten")
run(host.ns.GIVEUP_SECONDS + 130)
pump()
check(ps.balance == hs.balance, "after the house counts it lost both books agree: " .. player.ns.Money(ps.balance, true))

print("10. rejoining with a different figure and no missed spins: frozen, not taken")
ps.balance = ps.balance + 777
ps.drift = nil
player.ns.Resume()
pump()
host.ns.HouseSeat(player.name)
pump()
check(ps.drift and ps.drift.why == "on rejoining" and (ps.dispute or ps.balance == hs.balance), "rejoin with a different figure is never just taken: frozen until the books show one figure")
host.ns.HouseRecordPaid(player.name, 1, "test")
pump() player.ns.SettleAnswer(host.name, true) pump() run(3) pump()
check(not ps.dispute and ps.balance == hs.balance, "settled by a correction both accept")

player.ns.DisputeAutoAccept = autoAccept

print("11. mail payout, unasked: offered, accepted, then sent and booked (old mail path, switched on)")
host.ns.TABLE_MAIL, player.ns.TABLE_MAIL = true, true
host.fire("MAIL_SHOW") player.fire("MAIL_SHOW")
run(2)
local owed = hs.balance
check(hs.cashRequest == nil, "(being stood up asked for nothing: cash-out is manual only)")
hs.cashRequest = nil -- start from an unasked account
host.ns.MailPayout(player.name, 1 * GOLD)
pump()
check(#player.mail == 0, "not sent yet: an offer first")
local pop
for _, p in ipairs(host.popups) do if p.which == "BILGEWATERCASINO_MAIL_PAYOUT" then pop = p end end
check(pop, "the host is asked to send it once the player accepted")
host.env.StaticPopupDialogs.BILGEWATERCASINO_MAIL_PAYOUT.OnAccept(nil, pop.data)
pump()
check(#player.mail == 1 and player.mail[1].money == 1 * GOLD, "mailed")
check(hs.balance == owed - GOLD and ps.balance == hs.balance, "booked on both sides")

print("12. mail payout to a player who is offline and never asked: nothing is sent")
local other = T.newClient("Ghost", 10 * GOLD)
other.fire("PLAYER_LOGIN")
host.house().accounts[other.name] = nil
local ga = { name = other.name, balance = 4 * GOLD, nonce = 0, levels = {}, spins = 0, wagered = 0, won = 0, deposited = 0, withdrawn = 0, created = 0 }
host.house().accounts[other.name] = ga
other.offline = true
host.ns.MailPayout(other.name, 4 * GOLD)
pump()
check(#other.mail == 0 and ga.balance == 4 * GOLD, "no unagreed mail went out")
other.offline = false

print("13. a mail deposit collected from the normal mail window (not COLLECT)")
host.house().autoCollect = false
local hb = hs.balance
player.ns.MailDeposit(2 * GOLD)
pump()
host.fire("MAIL_INBOX_UPDATE")
run(1)
check(hs.balance == hb, "not booked until the gold is taken")
host.env.TakeInboxMoney(1) -- the Blizzard "take money" button
run(1)
pump()
check(hs.balance == hb + 2 * GOLD and ps.balance == hs.balance, "booked when the gold landed: both +2g")

print("14. a deposit mailed by hand with its own subject")
hb = hs.balance
-- the player told the house (MAIL) but typed the mail themselves
player.ns.Send(host.name, "MAIL", 3 * GOLD)
pump()
host.mail[#host.mail + 1] = { sender = "Pitboss", subject = "for the slots", money = 3 * GOLD }
host.fire("MAIL_INBOX_UPDATE")
run(1)
host.env.TakeInboxMoney(#host.mail)
run(1)
pump()
check(hs.balance == hb + 3 * GOLD and ps.balance == hs.balance, "matched by sender and amount: booked")
clearOut(host)
host.mail[#host.mail + 1] = { sender = "Pitboss", subject = "lol", money = 9 * GOLD }
host.fire("MAIL_INBOX_UPDATE")
run(1)
check(said(host, "isn't booked"), "gold from a player that matches nothing is flagged, not booked")
host.env.TakeInboxMoney(#host.mail)
run(12)
check(hs.balance == hb + 3 * GOLD, "taking it doesn't book it")
host.env.SlashCmdList.BILGEWATERCASINO("house received pitboss 90000")
pump()
player.ns.SettleAnswer(host.name, true)
pump() run(6) pump()
check(hs.balance == hb + 12 * GOLD and ps.balance == hs.balance, "the host can book it by hand: both books +9g")

print("15. a payout mail that comes back is flagged")
clearOut(host)
host.mail[#host.mail + 1] = { sender = "Pitboss", subject = host.ns.MAIL_PAYOUT, money = 1 * GOLD }
host.fire("MAIL_INBOX_UPDATE")
run(1)
check(said(host, "came back"), "returned payout flagged")
host.fire("MAIL_CLOSED") player.fire("MAIL_CLOSED")

host.ns.TABLE_MAIL, player.ns.TABLE_MAIL = false, false

print("16. the phantom from the live test, and one under an old 'Name-' key")
local H = host.house()
H.accounts["Gob Phantom"] = { name = "Gob Phantom", balance = GOLD, nonce = 0, levels = {}, spins = 0, wagered = 0, won = 0, deposited = GOLD, withdrawn = 0,
  created = 0, cashRequest = { amount = GOLD, mode = "trade", t = 0 } }
host.env.SlashCmdList.BILGEWATERCASINO("house paid gob phantom 10000")
check(H.accounts["Gob Phantom"].balance == GOLD and H.accounts["Gob Phantom"].settle.state == "offered", "the host alone can't clear it: it waits for the player to accept")
host.ns.HouseHandlers.ADJA(H, "Gob Phantom", H.accounts["Gob Phantom"].settle.id, -GOLD)
check(H.accounts["Gob Phantom"].balance == 0 and H.accounts["Gob Phantom"].cashRequest == nil, "once they accept, the phantom 1g and its 'wants trade' are cleared")
H.accounts["Old-"] = { name = "Old-", balance = 5000, nonce = 0, levels = {}, spins = 0, wagered = 0, won = 0, deposited = 0, withdrawn = 0, created = 0 }
host.env.SlashCmdList.BILGEWATERCASINO("house paid old 5000")
check(H.accounts["Old-"].settle and H.accounts["Old-"].settle.delta == -5000, "an old-style 'Name-' account is found by its plain name")

print("17. the house goes offline: no bounce spam, it's shown")
host.offline = true
clearOut(player)
run(player.ns.SYNC_EVERY + 5)
check(ps.hostOffline, "the bounce marks the house offline")
local sends = 0
local rawSend = player.env.C_ChatInfo.SendAddonMessage
player.env.C_ChatInfo.SendAddonMessage = function(p, m, ch, to) if ch == "WHISPER" then sends = sends + 1 end return rawSend(p, m, ch, to) end
run(player.ns.SYNC_EVERY * 2)


check(sends == 0, "no more whispers to it for ten minutes")
host.offline = false

print("18. an alt on the same WoW account doesn't get the main's house or seat")
do
  local env = host.env
  local main = host.ns.Me()
  local H0 = host.house()
  check(next(H0.accounts) ~= nil, "the main has accounts at its house")
  env.UnitName = function(u) if u == "player" then return "Altie" end end
  env.UnitGUID = function(u) if u == "player" then return "Player-1-ALT" end end
  check(host.ns.Me() ~= main, "now logged in as " .. host.ns.Me())
  check(next(host.house().accounts) == nil and host.session() == nil, "the alt sees an empty house and no seat")
  host.ns.SetHouseOpen(true)
  check(env.BilgewaterCasinoDB.chars[main].house == H0 and next(H0.accounts) ~= nil, "the main's house is untouched")
  host.ns.SetHouseOpen(false)
end

print("19. records saved before per-character data go to the character that signed them")
do
  local c = T.newClient("Legacy", 100 * GOLD)
  local db = c.env.BilgewaterCasinoDB
  local stmt = c.ns.Fair.Statement("Owner-Realm", "Guest-Realm", 3, "aa", 500)
  db.chars = nil
  rawset(db, "house", { accounts = { ["Guest-Realm"] = { name = "Guest-Realm", balance = 500, stmts = { [3] = stmt } } } })
  c.ns.InitDB()
  check(db.chars["Owner-Realm"] and db.chars["Owner-Realm"].house.accounts["Guest-Realm"], "the old house went to Owner (who signed its statements)")
  check(next(c.house().accounts) == nil, "Legacy, logged in now, doesn't get it")
  check(rawget(db, "house") == nil, "nothing left in the shared part")
end

-- A fresh table for the audit's leftovers (2026-12-08).
local bk = T.newClient("Bookie", 1000 * GOLD)
local gm = T.newClient("Gambler", 300 * GOLD)
bk.fire("PLAYER_LOGIN") gm.fire("PLAYER_LOGIN")
T.trade(gm, bk)
gm.env.SlashCmdList.BILGEWATERCASINO("play Bookie")
pump()
bk.ns.HouseSeat(gm.name)
pump()
local gs, ba = gm.session(), bk.acct(gm)
check(gs and gs.seated and ba and ba.seated, "a second table: seated")
gm.ns.RequestDeposit(20 * GOLD)
pump()
T.completeTrade()
check(gs.balance == 20 * GOLD and ba.balance == 20 * GOLD, "20g deposited")
run(10) pump()

-- the house reloads with the trade window open; the trade completes on the player's side
-- while the house's addon is down (it sees no "Trade complete"), then the house comes back
local function hostReloadsDuringTrade(giver, amount)
  bk.fire("PLAYER_LOGOUT")
  bk.ns.trade, bk.ns.tradeIntent = nil, {} -- what a reload forgets
  -- the trade goes through: gold moves, only the player's client sees it
  gm.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  if giver == gm then gm.money, bk.money = gm.money - amount, bk.money + amount
  else gm.money, bk.money = gm.money + amount, bk.money - amount end
  gm.tradeMoney, bk.tradeMoney = 0, 0
  gm.fire("TRADE_CLOSED") gm.fire("UI_INFO_MESSAGE", 0, "Trade complete.") gm.fire("PLAYER_MONEY")
  T.closeTrade()
  pump()
  bk.fire("ADDON_LOADED", "BilgewaterCasino")
  bk.fire("PLAYER_LOGIN")
  run(6) pump()
end

print("20. a deposit trade that finishes while the HOST is mid-/reload is booked when it comes back")
clearOut(bk) clearOut(gm)
gm.ns.RequestDeposit(5 * GOLD)
pump()
check(gs.pendingDeposit and gs.pendingDeposit.acked, "the house's client accepted the 5g deposit")
gm.env.SetTradeMoney(5 * GOLD)
hostReloadsDuringTrade(gm, 5 * GOLD)
check(ba.balance == 25 * GOLD, "the house booked it after its reload: " .. bk.ns.Money(ba.balance, true))
check(gs.balance == 25 * GOLD and not gs.drift, "the player's book agrees, with no sync warning")
check(said(bk, "while you were reloading"), "the host is told")
check(bk.house().atLogout == nil, "the note is used up")

print("21. a PAY OUT trade that finishes while the host is mid-/reload is booked too")
clearOut(bk)
bk.ns.HousePayout(gm.name, 4 * GOLD)
pump()
check(bk.house().pendingPayout and bk.house().pendingPayout.acked, "the player's client accepted the 4g payout")
bk.env.SetTradeMoney(4 * GOLD)
hostReloadsDuringTrade(bk, 4 * GOLD)
check(ba.balance == 21 * GOLD and gs.balance == 21 * GOLD, "both books show 21g: " .. bk.ns.Money(ba.balance, true) .. " / " .. gm.ns.Money(gs.balance, true))

print("22. gold moved by an amount nobody agreed to during the reload: not booked, the host gets the command")
clearOut(bk)
gm.ns.RequestDeposit(3 * GOLD)
pump()
gm.env.SetTradeMoney(2 * GOLD) -- typed over
hostReloadsDuringTrade(gm, 2 * GOLD)
check(ba.balance == 21 * GOLD, "the house didn't book the 2g")
check(said(bk, "wasn't booked") and said(bk, "house received Gambler 20000"), "the host is shown the exact command")
run(10) pump()
check(gs.balance == ba.balance, "the player's book follows the house's")


print("23. a normal PAY OUT books on both sides with no warning, whichever side hears the trade first")
clearOut(gm)
gs.drift = nil
bk.ns.HousePayout(gm.name, 1 * GOLD)
pump()
T.completeTrade()
check(ba.balance == 20 * GOLD and gs.balance == 20 * GOLD and not gs.payWait, "both books show 20g")
check(said(gm, "Paid out") and not gs.drift and not said(gm, "out of sync"), "no sync warning")
-- the house's BAL reaches the player before the player's own "Trade complete"
bk.ns.HousePayout(gm.name, 1 * GOLD)
pump()
run(0.3, true) -- the accepted gold goes in a moment later
pump()
-- the house sees "Trade complete" first and books it; its BAL lands before the player's own
bk.fire("TRADE_ACCEPT_UPDATE", 1, 1) gm.fire("TRADE_ACCEPT_UPDATE", 1, 1)
bk.money, gm.money = bk.money - GOLD, gm.money + GOLD
bk.tradeMoney, gm.tradeMoney = 0, 0
bk.fire("TRADE_CLOSED") bk.fire("UI_INFO_MESSAGE", 0, "Trade complete.")
while T.deliverOne(gm) do end
gm.fire("TRADE_CLOSED") gm.fire("UI_INFO_MESSAGE", 0, "Trade complete.")
T.closeTrade()
pump() run(10) pump()
check(ba.balance == 19 * GOLD and gs.balance == 19 * GOLD and not gs.payWait and not gs.payEarly, "both books show 19g")
check(not gs.drift and not gs.mismatch, "still no sync warning")


print("24. a flood of bad spins gets a few answers, not one each; a good spin still goes through")
do
  local rejs = 0
  local deliver = T.deliverOne
  T.deliverOne = function(x)
    if x == gm and x.queue and x.queue[1] and x.queue[1][2]:match("^REJ|") then rejs = rejs + 1 end
    return deliver(x)
  end
  local ns = gm.ns
  for i = 1, 200 do gm.env.C_ChatInfo.SendAddonMessage(ns.PREFIX, "SPIN|999|1|" .. ("ab"):rep(32) .. "|kettles||", "WHISPER", bk.name) end
  pump()
  T.deliverOne = deliver
  check(rejs > 0 and rejs <= bk.ns.REJ_MAX, ("200 bad spins got %d answers"):format(rejs))
  local logged
  for _, l in ipairs(bk.ns.db.history) do if tostring(l):find("had to turn down") then logged = true end end
  check(logged, "the host's log notes it once")
  local b = gm.ns.AllowedBets(gs, "kettles")[1]
  check(gm.ns.Spin(b, "kettles", false, ""), "a good spin sent straight after")
  pump() run(3) pump()
  check(not gs.pending and gs.balance == ba.balance, "it settled: both books " .. gm.ns.Money(gs.balance, true))
  run(bk.ns.REJ_WINDOW + 1)
end

print("ALL MONEYFLOW TESTS PASSED")
