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
check(host.ns.TradeWatch.Count(player.name) == 1 and host.ns.TradeWatch.Tag(player.name):find("flagged by you"), "flagged by you next to the player's name")
check(f.pcmd == "TRA" and f.pkind == "pay" and f.pamt == 3 * GOLD and f.psig and #f.psig == 128, "the flag carries the player's signed acceptance of the payout")
check(host.ns.TradeWatch.Proven({ who = f.who, rep = f.rep, t = f.t, pcmd = f.pcmd, pkind = f.pkind, pamt = f.pamt, pt = f.pt, psig = f.psig }), "the proof checks out under the player's key")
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
  check(TWh.Count(player.name) == 1, "a reporter claiming 100000 flags with no proof of a trade adds nothing")
  -- a stranger who copies a real proof: it was signed to the house, not to them
  local f1 = flags(host)[1]
  local stolen = table.concat({ 1, "fake2", f1.t, "open", "player", "pay", 0, 0, 0, 0, 0, "online", 0, "Somebody",
    f1.pcmd, f1.pkind, f1.pamt, f1.pt, f1.psig }, "~")
  host.ns.Net.kinds["flag:" .. player.name]({ kind = "flag:" .. player.name, body = stolen, origin = "Liar-Realm", seq = 2 })
  check(TWh.Count(player.name) == 1, "a proof signed to someone else doesn't count")
  local forged = stolen:gsub(f1.psig, string.rep("ab", 64))
  host.ns.Net.kinds["flag:" .. player.name]({ kind = "flag:" .. player.name, body = forged, origin = "Liar-Realm", seq = 3 })
  check(TWh.Count(player.name) == 1, "a forged signature doesn't count")
  host.ns.Net.kinds["flag:" .. player.name]({ kind = "flag:" .. player.name, body = body, origin = player.name, seq = 1 })
  check(TWh.Count(player.name) == 1, "the subject's own record doesn't count against them")
  check(host.ns.TradeWatch.Tag(player.name) == " |cffff8040(flagged by you)|r", "the tag names only proven reporters")
  host.env.SlashCmdList.BILGEWATERCASINO("flags " .. player.short)
  check(said(host, "not counted"), "/bilgewater flags lists the unproven report as not counted")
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

print("7. the flagged player answers; the answer shows beside the flag")
do
  for _, x in ipairs(flags(host)) do x.toSend, x.sentAt = true, nil end
  host.ns.TradeWatch.Deliver(player.name)
  pump() run(2)
  local about = player.ns.TradeWatch.db().about
  check(#about > 0 and about[#about].rep == host.name, "the player holds the house's flag about them")
  player.env.SlashCmdList.BILGEWATERCASINO("flags answer " .. host.short .. " my game crashed, I paid it back")
  check(said(player, "answer to .* posted"), "the answer is posted")
  local r
  for _, x in pairs(player.ns.db.net.records) do if x.kind == "flagre:" .. host.name then r = x end end
  check(r and r.origin == player.name, "a signed flagre record from the player")
  host.ns.Net.kinds[r.kind](r)
  local fl = host.ns.TradeWatch.db().mine
  table.sort(fl, function(x, y) return x.t < y.t end)
  check(host.ns.TradeWatch.Describe(fl[#fl]):find("answers: \"my game crashed, I paid it back\""), "the house sees the answer beside its flag")
  local seen = false
  for _, x in ipairs(about) do if player.ns.TradeWatch.Describe(x):find("You answered") then seen = true end end
  check(seen, "the player sees it too")
  player.env.SlashCmdList.BILGEWATERCASINO("flags answer Nobody Atall hi")
  check(said(player, "Nobody by that name has flagged you"), "can't answer someone who never flagged you")
end

print("8. Net copies of unproven flags and answers stay bounded; proven ones stay (#82)")
do
  local TWh, d = host.ns.TradeWatch, host.ns.TradeWatch.db()
  local kinds = host.ns.Net.kinds
  local function flagFrom(origin, who, extra)
    local body = table.concat({ 1, "x", host.ns.Board.Now(), "open", "player", "dep", 0, 0, 0, 0, 0, "self", 0, "Somebody" }, "~")
    if extra then body = body .. "~" .. extra end
    kinds["flag:" .. who]({ kind = "flag:" .. who, body = body, origin = origin, seq = 1 })
  end
  local function count(origin)
    local n = 0
    for _, list in pairs(d.net) do for o in pairs(list) do if not origin or o == origin then n = n + 1 end end end
    return n
  end
  -- a proven copy: the house's own flag about the player, carrying the player's signed trade offer
  local f1 = flags(host)[1]
  flagFrom(host.name, player.name, table.concat({ f1.pcmd, f1.pkind, f1.pamt, f1.pt, f1.psig }, "~"))
  local proven = d.net[player.name] and d.net[player.name][host.name]
  check(proven and TWh.Proven(proven), "a flag with the player's own signed trade offer is proven")
  for i = 1, 30 do flagFrom("Spammer-Realm", "Madeup" .. i) run(1) end
  check(count("Spammer-Realm") == TWh.NET_PER_ORIGIN, "one reporter keeps at most " .. TWh.NET_PER_ORIGIN .. " unproven flags (" .. count("Spammer-Realm") .. ")")
  check(d.net.Madeup30 and d.net.Madeup30["Spammer-Realm"] and not d.net.Madeup1, "the oldest went first")
  -- an unproven copy that outlived its Net record goes at the next prune
  d.net.Madeup30["Spammer-Realm"].seen = host.ns.Board.Now() - TWh.TTL - 1
  flagFrom("Other-Realm", "Someone")
  check(not d.net.Madeup30, "an unproven flag older than the Net record's life is dropped")
  -- many reporters: the total stays capped, and the proven flag survives
  for o = 1, 55 do for i = 1, 20 do flagFrom("Sock" .. o .. "-Realm", "Name" .. o .. "x" .. i) end end
  check(count() <= TWh.NET_MAX + 1, "saved copies stay capped (" .. count() .. ")")
  check(d.net[player.name] and d.net[player.name][host.name] == proven, "the proven flag is never dropped")
  -- answers: one player answering made-up reporters
  for i = 1, 30 do
    kinds["flagre:Rep" .. i]({ kind = "flagre:Rep" .. i, body = "ab~sorry", origin = "Chatty-Realm", seq = i })
  end
  local n = 0
  for _ in pairs(d.answers["Chatty-Realm"] or {}) do n = n + 1 end
  check(n == TWh.ANSWERS_PER_ORIGIN, "one player keeps at most " .. TWh.ANSWERS_PER_ORIGIN .. " answers (" .. n .. ")")
  for o = 1, 55 do for i = 1, 20 do
    kinds["flagre:Rep" .. i]({ kind = "flagre:Rep" .. i, body = "ab~sorry", origin = "Ans" .. o .. "-Realm", seq = i })
  end end
  n = 0
  for _, list in pairs(d.answers) do for _ in pairs(list) do n = n + 1 end end
  check(n <= TWh.ANSWERS_MAX, "answers stay capped in all (" .. n .. ")")
end

print("PASSED test_tradewatch")
