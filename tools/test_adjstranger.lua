-- Correction popups (ADJ) only from a host we have had a table with (#29).
--   node run.js test_adjstranger.lua
local T = dofile("harness.lua")
local check, pump = T.check, T.pump
local GOLD = 10000

local host = T.newClient("Grizzle", 1000 * GOLD)
local player = T.newClient("Pitboss", 300 * GOLD)
local stranger = T.newClient("Nobody", 10 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN") stranger.fire("PLAYER_LOGIN")

local function inject(to, from, msg)
  to.queue = to.queue or {}
  table.insert(to.queue, { to.ns.PREFIX, msg, "WHISPER", from.name })
  pump()
end
local function settlePopups(c)
  local n = 0
  for _, p in ipairs(c.popups) do if p.which == "BILGEWATERCASINO_SETTLE" then n = n + 1 end end
  return n
end

print("1. a stranger's correction: logged, no popup, nothing saved")
inject(player, stranger, "ADJ|1|1000000|the house owes you")
check(settlePopups(player) == 0, "no popup for a stranger's +100g")
check(not (player.ns.db.myClaims and player.ns.db.myClaims[stranger.name]), "no claim record made for the stranger")
inject(player, stranger, "ADJ|2|-5000|take it")
check(settlePopups(player) == 0, "no popup for a stranger's -50s either")
check(not player.ns.Board.Holds or player.ns.Board.Holds(stranger.name) == 0, "the stranger holds nothing of ours")

print("2. our seat's host can still propose one")
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "seated")
player.ns.RequestDeposit(10 * GOLD)
pump()
T.completeTrade()
pump()
check(ps.balance == 10 * GOLD and hs.balance == 10 * GOLD, "both books show 10g")
inject(player, host, "ADJ|3|10000|a missed deposit")
check(settlePopups(player) == 1, "popup for our host's correction")
player.ns.SettleAnswer(host.name, false)
pump()

print("3. a host we cashed out from in full (it holds nothing, our claim keeps its signed statement)")
player.ns.EndSession()
pump()
local c = player.ns.db.myClaims and player.ns.db.myClaims[host.name]
check(c and c.sig, "the debt board kept the host's signed statement")
c.bal = 0 -- as after a full cash-out
check(player.ns.Board.Holds(host.name) == 0, "the host holds none of our gold")
inject(player, host, "ADJ|4|10000|you were short-paid")
check(settlePopups(player) == 2, "it can still propose a positive correction")
player.ns.SettleAnswer(host.name, false)
pump()
inject(player, host, "ADJ|5|-10000|nothing to take")
check(settlePopups(player) == 2, "but not a negative one: it holds nothing of ours")

print("ADJ STRANGER TESTS PASSED")
