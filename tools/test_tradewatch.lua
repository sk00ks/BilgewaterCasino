-- A warning flag when an addon goes quiet or offline in the middle of a table trade.
-- node run.js test_tradewatch.lua
-- (owner, 2026-12-08: "a special warning flag should be attached to the debt record if
-- either player's addon is closed in the middle of a transaction ... and whether the
-- player went offline when this happened".)
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end
local function flags(c) return c.ns.TradeWatch.db().mine end
local function last(c) local m = flags(c) return m[#m] end

local host = T.newClient("Grizzle", 100 * GOLD)
local player = T.newClient("Pitboss", 50 * GOLD)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
run(20)
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
pump()
host.ns.HouseSeat(player.name)
pump()
local hs = host.acct(player)

print("1. an agreed deposit with both addons running: no flag")
player.ns.RequestDeposit(10 * GOLD)
pump()
run(5)
T.completeTrade()
run(40)
check(hs.balance == 10 * GOLD, "deposited 10g")
check(#flags(host) == 0 and #flags(player) == 0, "no warnings on either side")
check(host.ns.TradeWatch.Count(player.name) == 0, "no flag count")

print("2. the player's addon accepts a payout, then goes silent; the trade goes through")
player.ns.Board.RequestCashout(host.name, 3 * GOLD)
pump()
T.trade(host, player)
host.ns.HousePayout(player.name, 3 * GOLD)
pump()
check(host.house().pendingPayout and host.house().pendingPayout.acked, "the player's addon accepted the 3g payout")
player.addonOff = true
T.completeTrade()
run(30)
local f = last(host)
check(f and f.who == player.name and f.rep == host.name, "the house flagged the player")
check(f.done == 1 and f.phase == "done" and f.gave == 3 * GOLD, "evidence: the trade went through, the house gave 3g")
check(f.kind == "pay" and f.agreed == 3 * GOLD, "evidence: an agreed 3g payout")
check(f.off == "online", "the player's character stayed online (whispers didn't bounce): addon silent")
check(f.sig and f.sig ~= "" and host.ns.Fair.VerifyHex(select(2, host.ns.Fair.MyKey()), host.ns.TradeWatch.FlagText(f), f.sig), "the report is signed")
check(said(host, "Trade warning"), "the host is told")
check(host.ns.TradeWatch.Count(player.name) == 1 and host.ns.TradeWatch.Tag(player.name):find("flagged by 1"), "flagged by 1 next to the player's name")
check(#flags(host) == 1, "one flag, not one a second")
local held = false
for _, r in pairs(host.ns.db.net and host.ns.db.net.records or {}) do if r.kind == "flag:" .. player.name then held = true end end
check(held, "a signed flag record is on Bilgewater Net")
check(host.ns.TradeWatch.Line(player.name), "My house shows the warning line")

print("3. the player's addon comes back: it receives the flag, labelled as the house's report")
player.addonOff = false
-- (the harness keeps running a client whose addon is "off", and it noticed the house go
-- quiet: a real switched-off addon sees nothing, so forget what it wrote meanwhile)
player.ns.db.tradeFlags = nil
for k in pairs(player.ns.TradeWatch.watches) do player.ns.TradeWatch.watches[k] = nil end
run(6)
player.env.C_ChatInfo.SendAddonMessage("BWTRADEW", "P|idle", "WHISPER", host.name)
pump() run(2) pump()
local about = player.ns.TradeWatch.db().about
check(#about == 1 and about[1].rep == host.name and about[1].id == f.id, "the player has the house's flag about them")
check(said(player, "recorded a trade warning about you"), "the player is told")
check(f.toSend == nil and f.delivered, "the house knows it was delivered")
check(player.ns.TradeWatch.Line(host.name):find("Grizzle.s report"), "My table shows it as the house's report")
local between = player.ns.TradeWatch.Between(host.name, player.name)
check(#between >= 1 and between[1].id == f.id, "the dispute window can read it (TradeWatch.Between)")

print("4. the player goes offline with the trade window open: flagged as offline")
T.trade(host, player)
player.ns.RequestDeposit(2 * GOLD)
pump()
check(T.tradeOpen(), "trade window open")
player.offline, player.addonOff = true, true -- (logged out: nothing comes from them, whispers to them bounce)
T.closeTrade()
host.tradeMoney, player.tradeMoney = 0, 0
host.fire("TRADE_CLOSED")
run(30)
f = last(host)
check(#flags(host) == 2 and f.who == player.name, "a second flag")
check(f.done == 0 and f.off == "offline", "no gold moved, and the player went offline")
check(host.ns.TradeWatch.Count(player.name) == 1, "two flags from one reporter still count once")
-- a Net record's own total is only its reporter's claim: it can't inflate the count (2026-12-09)
do
  local TWh = host.ns.TradeWatch
  local body = table.concat({ 100000, "fake1", host.ns.Board.Now(), "open", "player", "dep", 0, 0, 0, 0, 0, "self", 0, "Somebody" }, "~")
  host.ns.Net.kinds["flag:" .. player.name]({ kind = "flag:" .. player.name, body = body, origin = "Liar-Realm", seq = 1 })
  check(TWh.Count(player.name) == 2, "a reporter claiming 100000 flags adds one reporter, not 100000")
  host.ns.Net.kinds["flag:" .. player.name]({ kind = "flag:" .. player.name, body = body, origin = player.name, seq = 1 })
  check(TWh.Count(player.name) == 2, "the subject's own record doesn't count against them")
  host.ns.db.tradeFlags.net[player.name]["Liar-Realm"] = nil
  host.ns.db.tradeFlags.net[player.name][player.name] = nil
end
player.offline, player.addonOff = false, false
player.ns.db.tradeFlags = nil
for k in pairs(player.ns.TradeWatch.watches) do player.ns.TradeWatch.watches[k] = nil end

print("5. our own addon reloaded mid-trade: we report it ourselves")
player.ns.db.tradeWatchLive = { partner = host.name, t = player.ns.Board.Now(), kind = "dep", agreed = 1 * GOLD, role = "player" }
player.ns.Fire("LOGIN")
run(2) pump()
f = last(player)
check(f and f.who == player.name and f.off == "self" and f.phase == "reload", "a self-report")

print("6. a partner on an older version (never answered a ping) is never flagged")
local old = T.newClient("Oldie", 50 * GOLD)
old.fire("PLAYER_LOGIN")
old.addonOff = true
local n = #flags(host)
host.ns.db.house.accounts[old.name] = { name = old.name, balance = 0 }
T.trade(host, old)
host.env.InitiateTrade()
run(30)
T.closeTrade() host.fire("TRADE_CLOSED") run(30)
check(#flags(host) == n, "no flag for a client that never had the watch")

print("PASSED test_tradewatch")
