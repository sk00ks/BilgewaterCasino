-- Gadgetzan Deathroll: player vs player at one house, 2 to 8 seats, commit-reveal,
-- stakes and winnings on each player's signed ledger, checked by every client.
--   node run.js test_pit_quick.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local function said(c, pat)
  for i = #c.out, 1, -1 do if tostring(c.out[i]):find(pat) then return c.out[i] end end
end

local host = T.newClient("Grizzle", 1000 * GOLD)
host.fire("PLAYER_LOGIN")
local G, HP = host.ns.PitEngine, host.ns.Pit

print("0. the engine")
do
  -- settle: the pot less the rake goes to the winners, odd coppers to the first
  local pay, rake, pot = G.Settle(100, 3, { winners = { [2] = true, [3] = true } }, 3)
  check(pot == 300 and rake == 9 and pay[1] == 0 and pay[2] == 146 and pay[3] == 145, "3 x 1s, 3% rake, two winners split 291c")
  pay, rake = G.Settle(5000, 2, { winners = { [1] = true } }, 0)
  check(pay[1] == 10000 and pay[2] == 0 and rake == 0, "heads-up, no rake: the winner gets 2x")
  pay = G.Settle(77, 4, { void = true }, 3)
  check(pay[1] == 77 and pay[4] == 77, "a void round refunds every stake")
  -- many rounds: every one terminates, Last Man has one winner, Sudden Death one loser
  local F = host.ns.Fair
  local firstOut, wins = {}, {}
  for k = 1, 400 do
    local n = 2 + k % 7
    local mode = k % 2 == 0 and "last" or "sudden"
    local res = G.Play(F.Stream(("%064x"):format(k), "r" .. k, 1), n, mode, G.STARTS[1 + k % 3])
    local w, l = 0, 0
    for i = 1, n do if res.winners[i] then w = w + 1 end if res.losers[i] then l = l + 1 end end
    assert(w + l == n, "every seat ends up winner or loser")
    if mode == "last" then assert(w == 1, "last man: one winner") else assert(l == 1, "sudden death: one loser") end
    if n == 2 and mode == "last" then for i = 1, 2 do if res.winners[i] then wins[i] = (wins[i] or 0) + 1 end end end
    local p, r = G.Settle(100, n, res, k % 4)
    local sum = r
    for i = 1, n do sum = sum + p[i] end
    assert(sum == 100 * n, "payouts plus rake are the pot")
  end
  check(true, "400 rounds of 2-8 seats: one winner (last man) / one loser (sudden), payouts + rake = pot")
  -- the same secrets give the same rolls; a different one gives different rolls
  local a = G.Play(F.Stream(G.Seed("1-x", { "a", "b", "c" }), "1-x", 1), 3, "last", 1000)
  local b = G.Play(F.Stream(G.Seed("1-x", { "a", "b", "c" }), "1-x", 1), 3, "last", 1000)
  local c = G.Play(F.Stream(G.Seed("1-x", { "a", "b", "d" }), "1-x", 1), 3, "last", 1000)
  check(#a.steps == #b.steps and a.steps[2].roll == b.steps[2].roll, "same secrets, same round")
  check(#a.steps ~= #c.steps or a.steps[2].roll ~= c.steps[2].roll or a.opener ~= c.opener, "one secret changed, another round")
  -- a seat that never revealed cancels the round: no roll, the others get their stake back
  -- plus a share of the missing one (#72)
  local w = G.Play(F.Stream("ab", "x", 1), 3, "last", 100, { true, false, true })
  check(w.cancel and w.rolls == 0 and w.losers[2] and not w.winners[1] and w.steps[#w.steps].type == "cancel", "a seat that never revealed cancels the round, nobody rolls")
  local cp, cr = G.Settle(100, 3, w, 3)
  check(cp[1] == 150 and cp[2] == 0 and cp[3] == 150 and cr == 0, "3 x 1s, one missing: the other two get 1s 50c each, no rake")
  local w2 = G.Play(F.Stream("ab", "x", 1), 4, "sudden", 100, { true, false, false, true })
  cp = G.Settle(101, 4, w2, 0)
  check(cp[1] == 202 and cp[4] == 202 and cp[2] == 0 and cp[3] == 0, "two missing of four: the 202c split evenly")
  cp = G.Settle(100, 4, G.Play(F.Stream("ab", "x", 1), 4, "last", 100, { true, false, true, true }), 0)
  check(cp[1] == 134 and cp[3] == 133 and cp[4] == 133, "an odd copper goes to the first seat in order")
  local rp, rr = G.SettleRail({ { name = "a", seat = 1, amount = 500 }, { name = "b", seat = 3, amount = 70 } }, w, 3)
  check(rp[1] == 500 and rp[2] == 70 and rr == 0, "rail bets on a cancelled round are handed back, no rake")
  local solo = G.Play(F.Stream("ab", "x", 1), 2, "sudden", 100, { false, true })
  cp = G.Settle(100, 2, solo, 3)
  check(solo.cancel and solo.rolls == 0 and cp[2] == 200 and cp[1] == 0, "heads-up and the other never revealed: you get both stakes, no roll, no rake")
end

-- seat n players at the house with 20g each
local players = {}
local function seatPlayer(name)
  local p = T.newClient(name, 300 * GOLD)
  p.fire("PLAYER_LOGIN")
  T.trade(p, host)
  p.env.SlashCmdList.BILGEWATERCASINO("play Grizzle")
  pump()
  host.ns.HouseSeat(p.name)
  pump()
  p.ns.RequestDeposit(20 * GOLD)
  pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
  T.completeTrade()
  pump()
  check(p.session().balance == 20 * GOLD and host.acct(p).balance == 20 * GOLD, name .. " seated with 20g on both books")
  players[#players + 1] = p
  return p
end
host.house().seats = 8

local a1 = seatPlayer("Pitboss")
local a2 = seatPlayer("Sprocket")

local function view(p) return p.ns.Pit.view end
local function bal(p) return p.session().balance, host.acct(p).balance end

print("1. heads-up Last Man Standing, no rake: the winner gets 2x, both books agree")
a1.ns.Pit.Ask() a2.ns.Pit.Ask()
pump()
check(view(a1) and view(a1).state == "none" and view(a1).rake == 0, "the table shows no round, rake 0%")
check(a1.ns.Pit.Open("last", 100, 1 * GOLD, 2), "Pitboss opens a 1g round for two")
pump()
check(view(a2).state == "open" and view(a2).opener == a1.name and view(a2).stake == GOLD, "Sprocket sees it open")
check(view(a1).mine == 1, "Pitboss is in seat 1")
local held0 = host.ns.HouseOwed()
a2.ns.Pit.Join()
pump()
-- full (2 of 2): it locked itself, everyone revealed, it played and paid
local v1, v2 = view(a1), view(a2)
check(v1.lock and v2.lock and #v1.lock == 2, "locked with two seats; both clients checked the lock")
check(v1.result and v2.result, "both clients played the round from the secrets")
local w = v1.result.res.winners[1] and a1 or a2
local l = w == a1 and a2 or a1
check(v1.result.pays[1] == v2.result.pays[1] and v1.result.pays[2] == v2.result.pays[2], "both clients agree on the result")
local wb, whb = bal(w)
local lb, lhb = bal(l)
check(wb == 21 * GOLD and whb == 21 * GOLD, "the winner is up 1g on both books (2x the stake back)")
check(lb == 19 * GOLD and lhb == 19 * GOLD, "the loser is down 1g on both books")
check(w.session().lh == host.acct(w).lh and l.session().lh == host.acct(l).lh, "ledger chains match on both seats")
check(not v1.fault and not v2.fault, "no dispute")
check(host.ns.HouseOwed() == held0, "nothing held for the round any more; the house's owed is unchanged")
check(w.session().hostSig and w.session().hostSig.lc == w.session().lc, "the house signed the winner's balance after the payout")
local rec = w.ns.db.pitRounds[w.ns.Me()]
check(rec and rec[#rec].won and rec[#rec].booked, "the winner's own record: won, payout booked")

print("2. three seats, Sudden Death, 3% rake: one loser, the other two split the pot less the rake")
local a3 = seatPlayer("Fizzlebang")
host.env.SlashCmdList.BILGEWATERCASINO("pit rake 3")
pump()
check(view(a1).houseRake == 3, "the table shows the new rake for the next round")
local before = {}
for _, p in ipairs({ a1, a2, a3 }) do before[p] = p.session().balance end
check(a2.ns.Pit.Open("sudden", 1000, 50 * 100, 3), "Sprocket opens a 50s Sudden Death round for three")
pump()
check(view(a3).state == "open" and view(a3).rake == 3, "Fizzlebang sees it, with the 3% rake on show before sitting")
a1.ns.Pit.Join()
pump()
check(not view(a1).lock, "two of three: still open")
-- the opener can start early, but here the third fills it
a3.ns.Pit.Join()
pump()
local v = view(a3)
check(v.result, "locked, revealed and played")
local losers, sum = 0, 0
for i = 1, 3 do if v.result.res.losers[i] then losers = losers + 1 end end
check(losers == 1, "one loser")
check(v.result.rake == 450, "rake 3% of 1g 50s = 45s")
for _, p in ipairs({ a1, a2, a3 }) do
  local b, hb = bal(p)
  check(b == hb, p.short .. ": both books agree (" .. b .. ")")
  sum = sum + (b - before[p])
end
check(sum == -450, "the players together are down exactly the rake")
check(host.ns.Pit.HouseState().rakeTotal == 450, "the house has the rake on its record")

print("3. eight seats, Last Man Standing: one winner takes the pot")
host.env.SlashCmdList.BILGEWATERCASINO("pit rake 0")
for _, n in ipairs({ "Gizmo", "Nixxa", "Rivvet", "Kezzle", "Boomer" }) do seatPlayer(n) end
check(#players == 8, "eight players seated")
for _, p in ipairs(players) do before[p] = p.session().balance end
players[1].ns.Pit.Open("last", 10000, 2 * GOLD, 8)
pump()
for i = 2, 8 do players[i].ns.Pit.Join() pump() end
v = view(players[5])
check(v.result and #v.lock == 8, "eight seats locked and played")
local winners = 0
for i = 1, 8 do if v.result.res.winners[i] then winners = winners + 1 end end
check(winners == 1, "one winner")
local outs = 0
for _, st in ipairs(v.result.res.steps) do if st.type == "out" then outs = outs + 1 end end
check(outs == 7, "seven players went out one at a time")
sum = 0
for _, p in ipairs(players) do
  local b, hb = bal(p)
  assert(b == hb, p.short .. " books differ")
  assert(not view(p).fault, p.short .. " flagged a fault: " .. tostring(view(p).fault))
  sum = sum + (b - before[p])
  if b - before[p] > 0 then check(b - before[p] == 14 * GOLD, p.short .. " won 16g back on a 2g stake (+14g)") end
end
check(sum == 0, "no rake: the players' total is unchanged")

print("3b. rail bets: three watchers back seats in a 3-seat Last Man round; the winner's backers share the pool")
for _, p in ipairs(players) do before[p] = p.session().balance end
local p4, p5, p6, p7 = players[4], players[5], players[6], players[7]
a1.ns.Pit.Open("last", 100, GOLD, 3)
pump()
a2.ns.Pit.Join() pump()
a3.ns.Pit.Join() pump() -- full: it locks at once, so bet before the third seat
check(view(a1).result, "(that one locked before anyone bet)")
for _, p in ipairs(players) do before[p] = p.session().balance end
a1.ns.Pit.Open("last", 100, GOLD, 3)
pump()
a2.ns.Pit.Join() pump()
check(p4.ns.Pit.Bet(a1.name, GOLD), "Gizmo backs Pitboss for 1g")
check(p5.ns.Pit.Bet(a2.name, 2 * GOLD), "Nixxa backs Sprocket for 2g")
check(p6.ns.Pit.Bet(a1.name, GOLD), "Rivvet backs Pitboss for 1g")
check(p7.ns.Pit.Bet(a3.name, GOLD), "Kezzle backs Fizzlebang (not seated yet) for 1g")
pump()
check(said(p7, "isn't in the round"), "a bet on someone not in the round is refused")
check(view(p4).myBet and view(p4).myBet.amount == GOLD and view(p4).railPool == 4 * GOLD, "the house confirms Gizmo's bet; the pool is 4g")
check(not a1.ns.Pit.Bet(a2.name, GOLD), "a player in the round can't bet from the rail")
-- the third seat goes in by hand so Kezzle can back it before it fills
host.ns.Pit.HouseState().round.max = 4
host.ns.Pit.HouseBroadcast(host.house())
pump()
a3.ns.Pit.Join() pump()
p7.ns.Pit.Bet(a3.name, GOLD) pump()
a1.ns.Pit.Go() pump()
v = view(p4)
check(v.result and #v.rail == 4, "locked with four rail bets, played")
local winSeat
for i = 1, 3 do if v.result.res.winners[i] then winSeat = i end end
local function gain(p) return p.session().balance - before[p] end
for _, p in ipairs({ p4, p5, p6, p7 }) do
  local b, hb = bal(p)
  assert(b == hb, p.short .. " books differ")
  assert(not view(p).fault, p.short .. ": " .. tostring(view(p).fault))
end
if winSeat == 1 then
  check(gain(p4) == 15000 and gain(p6) == 15000 and gain(p5) == -2 * GOLD and gain(p7) == -GOLD, "Pitboss won: his two backers split the 5g pool (+1.5g each)")
elseif winSeat == 2 then
  check(gain(p5) == 3 * GOLD and gain(p4) == -GOLD and gain(p7) == -GOLD, "Sprocket won: Nixxa takes the 5g pool (+3g)")
else
  check(gain(p7) == 4 * GOLD and gain(p5) == -2 * GOLD, "Fizzlebang won: Kezzle takes the 5g pool (+4g)")
end
sum = 0
for _, p in ipairs(players) do sum = sum + gain(p) end
check(sum == 0, "no rake: every copper went back to the players")
local G2 = host.ns.PitEngine
local rp, rc = G2.SettleRail(G2.SortBets({ { name = "b", seat = 1, amount = 300 }, { name = "a", seat = 1, amount = 100 }, { name = "c", seat = 2, amount = 601 } }), { winners = { [1] = true } }, 3)
check(rc == 30 and rp[1] + rp[2] == 971 and rp[3] == 0 and rp[1] == 243, "rail with 3% rake: 1001c pool, 30c rake, backers split 971c 1:3")
a2.ns.Pit.Open("sudden", 100, GOLD, 3)
pump()
p4.ns.Pit.Bet(a2.name, GOLD)
pump()
check(said(p4, "Last Man Standing"), "no rail bets on Sudden Death")
a2.ns.Pit.Leave()
pump()

print("4. the opener starts a 3-of-8 round early; a seat that never reveals cancels it and its stake is shared out")
for _, p in ipairs(players) do before[p] = p.session().balance end
a1.ns.Pit.Open("last", 100, GOLD, 8)
pump()
a2.ns.Pit.Join() pump()
a3.ns.Pit.Join() pump()
-- Fizzlebang's client goes quiet before it can reveal
local deliver = T.deliverOne
T.deliverOne = function(x)
  if x == host and x.queue and x.queue[1] and x.queue[1][1] == "BWPIT" and x.queue[1][2]:match("^REV|") and x.queue[1][4] == a3.name then
    table.remove(x.queue, 1) return true
  end
  return deliver(x)
end
a2.ns.Pit.Send(host.name, "GO", view(a2).id) -- not the opener: refused
pump()
check(said(a2, "only the player who opened it"), "only the opener can start it")
a1.ns.Pit.Go()
pump()
check(view(a1).lock and not view(a1).result, "locked; waiting on a reveal")
check(host.ns.HouseOwed() > 0 and host.ns.PitHeld(host.house()) == 3 * GOLD, "the 3g pot counts as owed while it's held")
run(host.ns.Pit.REVEAL_SECONDS + 1)
T.deliverOne = deliver
v = view(a1)
check(v.result and v.result.res.cancel and v.result.res.losers[3] and v.result.res.rolls == 0, "after a minute it's cancelled without a roll")
check(bal(a3) == before[a3] - GOLD, "Fizzlebang lost the 1g stake")
check(bal(a1) == before[a1] + GOLD / 2 and bal(a2) == before[a2] + GOLD / 2, "Pitboss and Sprocket got their stakes back plus 50s each")
check(not view(a1).fault and not view(a2).fault, "no fault: both clients worked out the same cancellation")
check(a1.ns.Pit.Missed(a3.name) == 1 and a1.ns.Pit.MissedAt(host.name) == 1, "Pitboss's client counts Fizzlebang's missing secret, and the house's cancelled round")
check(said(a1, "cancelled"), "and says the round was cancelled")

print("5. a house that books the wrong winnings is caught by the player's client")
for _, p in ipairs(players) do before[p] = p.session().balance end
local HPH = host.ns.Pit.HouseHandlers
-- a tampered house: tells the winner it booked 1c less than the round pays
local realSend = host.ns.Send
host.ns.Send = function(to, cmd, bal, kind, amount, ...)
  if cmd == "BAL" and kind == "pitw" then amount = amount - 1 end
  return realSend(to, cmd, bal, kind, amount, ...)
end
a1.ns.Pit.Open("last", 100, GOLD, 2)
pump()
a2.ns.Pit.Join()
pump()
host.ns.Send = realSend
local wv = view(a1).result.res.winners[1] and view(a1) or view(a2)
check(wv.fault and wv.fault:find("booked"), "the winner's client flags it: " .. tostring(wv.fault))
local wc = wv == view(a1) and a1 or a2
check(wc.ns.DisputeOpen(host.name, wc.name) and host.ns.DisputeOpen(host.name, wc.name), "and the pair is frozen on both sides (Option C)")
a1.ns.Pit.Open("last", 100, GOLD, 2)
pump()
check(wc ~= a1 or said(a1, "disagree"), "a frozen player can't stake another round")
wc.session().balance = host.acct(wc).balance -- (the books put right by hand for the next part)
wc.ns.DisputeClear(host.name, wc.name, "test") host.ns.DisputeClear(host.name, wc.name, "test")
if wc ~= a1 then a1.ns.Pit.Leave() end
pump()
run(host.ns.Pit.OPEN_SECONDS + 31)

print("6. a house that locks a round with a commitment that isn't the player's: the secret stays home")
local realLock = host.ns.Pit.SendLock
host.ns.Pit.SendLock = function(H, r, to)
  if r.seats[2] then r.seats[2].commit = ("f"):rep(64) end
  return realLock(H, r, to)
end
a1.ns.Pit.Open("last", 100, GOLD, 2)
pump()
a2.ns.Pit.Join()
pump()
host.ns.Pit.SendLock = realLock
check(view(a2).fault and view(a2).fault:find("Your secret was not sent"), "Sprocket refuses to reveal: " .. tostring(view(a2).fault))
run(host.ns.Pit.REVEAL_SECONDS + 1)
check(a2.ns.DisputeOpen(host.name, a2.name), "Sprocket's client froze the pair")
for _, p in ipairs({ a1, a2 }) do
  p.session().balance = host.acct(p).balance
  p.ns.DisputeClear(host.name, p.name, "test") host.ns.DisputeClear(host.name, p.name, "test")
end
for _, p in ipairs(players) do if p ~= a1 and p ~= a2 then assert(not p.ns.DisputeOpen(host.name, p.name), p.short .. " only watched, but froze") end end
pump()
-- and one that swaps it before signing: the signature checks out, the commitment doesn't
local realLockFn = host.ns.Pit.HouseLock
host.ns.Pit.HouseLock = function(H)
  local r = host.ns.Pit.HouseState(H).round
  if r and r.seats[2] then r.seats[2].commit = ("e"):rep(64) end
  return realLockFn(H)
end
a1.ns.Pit.Open("last", 100, GOLD, 2)
pump()
a2.ns.Pit.Join()
pump()
host.ns.Pit.HouseLock = realLockFn
print("      " .. table.concat(view(a2).faults or {}, " / "))
check(view(a2).faults and view(a2).faults[1]:find("isn't yours"), "re-signed with a swapped commitment: " .. tostring(view(a2).faults and view(a2).faults[1]))
run(host.ns.Pit.REVEAL_SECONDS + 1)
for _, p in ipairs({ a1, a2 }) do
  p.session().balance = host.acct(p).balance
  p.ns.DisputeClear(host.name, p.name, "test") host.ns.DisputeClear(host.name, p.name, "test")
end
for _, p in ipairs(players) do if p ~= a1 and p ~= a2 then assert(not p.ns.DisputeOpen(host.name, p.name), p.short .. " only watched, but froze") end end
check(view(a2).result and view(a2).result.res.losers[2], "Sprocket never revealed and is out: the house can't play their seat with a secret it made up")

print("7. turned away: a stake over the balance, a spin of the PvP game")
check(a1.ns.Pit.Open("last", 100, 1000000, 2), "sent")
pump()
check(said(a1, "less than the stake"), "a 100g stake on a ~20g balance is refused")
local ok = a1.ns.Spin(GOLD, "pit")
pump()
check(not ok or said(a1, "not spun") or said(a1, "against other players"), "a SPIN of the deathroll is refused")

print("8. the cabinet: OPEN / JOIN / START on the big button, and the round plays out on both screens")
local U1, U2 = a1.ns.UI, a2.ns.UI
for _ = 1, 60 do if not U1.playing and not U2.playing then break end run(1) end -- (a round from above may still be playing)
U1:SetGame("pit") U2:SetGame("pit")
U1.frame:Show() U2.frame:Show()
check(U1.game == "pit" and U1.pit.stage:IsShown(), "the pit is on the cabinet")
U1:Refresh()
check(U1.spinButton.label:GetText():find("OPEN"), "Pitboss sees OPEN (" .. U1.spinButton.label:GetText() .. ")")
U1:PitPick({ mode = "sudden", start = 100, seats = 3 })
U1:OnSpinClicked()
pump()
U2:Refresh()
check(U2.spinButton.label:GetText():find("JOIN"), "Sprocket sees JOIN")
check(U2.pit.header.mid:GetText():find("Sudden Death") and U2.pit.header.mid:GetText():find("rake 0%%"), "the header shows the terms and the rake")
U2:OnSpinClicked()
pump()
U1:Refresh()
check(U1.spinButton.label:GetText():find("START"), "two of three seated: the opener sees START")
U1:OnSpinClicked()
pump()
check(U1.playing and U2.playing, "the round plays on both screens")
for _ = 1, 400 do if not U1.playing and not U2.playing then break end run(1) end
check(not U1.playing and not U2.playing, "played to the end")
U1:TogglePitPaytable()
check(U1.pit.paytable:IsShown() and U1.pit.paytable.rules:GetText():find("SUDDEN DEATH"), "the rules page opens")
U1:TogglePitPaytable()

print("9. the practice table: ROLL plays a round against goblin bots, nothing booked")
local solo = T.newClient("Loner", 100 * GOLD)
solo.fire("PLAYER_LOGIN")
solo.env.SlashCmdList.BILGEWATERCASINO("practice")
pump() run(2)
local US = solo.ns.UI
US:SetGame("pit") US.frame:Show()
local sb = solo.session() and solo.session().balance
US:PitPick({ seats = 8, mode = "last", start = 10000 })
US:Refresh()
check(US.spinButton.label:GetText():find("ROLL"), "practice shows ROLL")
US:OnSpinClicked()
check(US.playing and US.pit.practice and #US.pit.practice.lock == 8, "an 8-seat practice round plays")
for _ = 1, 600 do if not US.playing then break end run(1) end
check(not US.playing, "played to the end")
check(not sb or solo.session().balance == sb, "practice: the balance didn't move")

print("test_pit_quick PASSED")
