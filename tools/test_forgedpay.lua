-- A host can't book a payout that never happened (security audit, 2026-12-18).
-- A tampered house addon can whisper anything its own key signs: a "pay" or "mpay" BAL and
-- a signed statement with a lower balance. Gold counts as paid only when this player's own
-- client saw the agreed trade finish (or accepted a correction): otherwise the balance, the
-- cash-out request and the public debt-board claim stay where they were.
-- lua5.1 run51.lua test_forgedpay.lua   (or node run.js test_forgedpay.lua)
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

-- A fresh host and player (new names each time), 10g deposited and seated.
local n = 0
local function table10()
  n = n + 1
  local host = T.newClient("Grizzle" .. string.char(96 + n), 100 * GOLD)
  local player = T.newClient("Pitboss" .. string.char(96 + n), 50 * GOLD)
  player.house().open = false
  host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
  run(20)
  host.ns.SetHouseOpen(true)
  run(10)
  T.trade(player, host)
  player.env.SlashCmdList.BILGEWATERCASINO("play " .. host.short)
  pump()
  host.ns.HouseSeat(player.name)
  pump()
  player.ns.RequestDeposit(10 * GOLD)
  pump()
  T.completeTrade()
  run(3) pump() run(3) pump()
  local hs = host.acct(player)
  check(hs.balance == 10 * GOLD and player.ns.db.session.balance == 10 * GOLD, "deposited 10g, both books agree")
  return host, player, hs
end

-- what a tampered house does: books a payout on its own side and sends the signed result
local function forge(host, player, hs, kind, amount)
  hs.balance = math.max(0, hs.balance - amount)
  host.ns.Fair.LedgerAppend(hs, kind, 0, amount, 0)
  host.ns.Send(player.name, "BAL", hs.balance, kind, amount, hs.lh, hs.lc)
  host.ns.HouseSignHead(host.house(), player.name, hs)
  pump() run(3) pump()
end

print("1. seated: a mail payout that never happened (table mail is off)")
do
  local host, player, hs = table10()
  local s = player.ns.db.session
  forge(host, player, hs, "mpay", 3 * GOLD)
  check(s.balance == 10 * GOLD, "player's balance stays 10g, not 7g: " .. tostring(s.balance))
  local c = player.ns.db.myClaims[host.name]
  check(c and c.bal == 10 * GOLD, "the debt board's copy keeps the 10g statement: " .. tostring(c and c.bal))
end

print("2. seated: a trade payout with no trade")
do
  local host, player, hs = table10()
  local s = player.ns.db.session
  player.ns.RequestCashout("trade", 10 * GOLD)
  pump() run(3) pump()
  local c = player.ns.db.myClaims[host.name]
  check(c and c.req and c.req.amount == 10 * GOLD, "10g cash-out requested")
  forge(host, player, hs, "pay", 10 * GOLD)
  check(s.balance == 10 * GOLD, "player's balance stays 10g: " .. tostring(s.balance))
  check(c.req and c.req.amount == 10 * GOLD, "the request still says 10g: " .. tostring(c.req and c.req.amount))
  check(c.bal == 10 * GOLD, "the claim keeps the 10g statement: " .. tostring(c.bal))
end

print("3. away: after the player leaves, a signed 'paid' statement can't erase the debt")
do
  local host, player, hs = table10()
  player.ns.RequestCashout("trade", 10 * GOLD)
  pump() run(3) pump()
  player.ns.EndSession()
  pump() run(3) pump()
  local c = player.ns.db.myClaims[host.name]
  check(c.req and c.req.amount == 10 * GOLD and c.bal == 10 * GOLD, "request open after leaving")
  player.out = {}
  forge(host, player, hs, "pay", 10 * GOLD)
  check(c.req and c.req.amount == 10 * GOLD, "request still 10g after a forged payout: " .. tostring(c.req and c.req.amount))
  check(c.bal == 10 * GOLD, "claim balance still 10g: " .. tostring(c.bal))
  check(c.hostSaysBal and c.hostSaysBal.bal == 0, "the host's signed 0g is kept to show, not adopted")
  local told = false
  for _, l in ipairs(player.out) do if tostring(l):find("saw no such payout") then told = true end end
  check(told, "the player is told")
  forge(host, player, hs, "mpay", 0) -- (nothing left on the host's side: a zero mail note)
  hs.balance = 10 * GOLD
  forge(host, player, hs, "mpay", 5 * GOLD)
  check(c.req and c.req.amount == 10 * GOLD and not c.mailed and c.bal == 10 * GOLD, "a forged mail payout changes nothing either")
  local B = player.ns.Board
  B.CheckMyClaims()
  pump()
  local rec = player.ns.Net.DB().records[player.ns.Net.DB().latest[player.name .. "/owed:" .. host.name]]
  check(rec and rec.body:find("^%d+~%x+~100000~"), "the published claim still shows 10g: " .. tostring(rec and rec.body:sub(1, 40)))
end

print("4. a real payout still books, seated and away")
do
  local host, player, hs = table10()
  local s = player.ns.db.session
  player.ns.RequestCashout("trade", 10 * GOLD)
  pump() run(3) pump()
  T.trade(player, host)
  host.ns.HousePayout(player.name, 4 * GOLD)
  pump()
  T.completeTrade()
  run(3) pump() run(3) pump()
  local c = player.ns.db.myClaims[host.name]
  check(hs.balance == 6 * GOLD and s.balance == 6 * GOLD, "seated: both books at 6g after a 4g payout")
  check(c.req and c.req.amount == 6 * GOLD, "request down to 6g: " .. tostring(c.req and c.req.amount))
  check(c.bal == 6 * GOLD, "claim follows the agreed payout: " .. tostring(c.bal))
  player.ns.EndSession()
  pump() run(3) pump()
  T.trade(player, host)
  host.ns.HousePayout(player.name, 6 * GOLD)
  pump()
  T.completeTrade()
  run(3) pump() run(3) pump()
  check(hs.balance == 0, "away: host booked the 6g payout")
  check(not c.req and c.bal == 0, "away: request closed and claim at 0: " .. tostring(c.req and c.req.amount) .. " / " .. tostring(c.bal))
end

print("test_forgedpay PASSED")
