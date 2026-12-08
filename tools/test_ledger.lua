-- Hash-chained ledgers: host and player keep the same chain, and any edit to
-- either side's history is caught on the next message.
-- node run.js test_ledger.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run
local GOLD = 10000

local house = T.newClient("Hobart", 2000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
for _, x in ipairs(T.list) do x.guild = true x.fire("PLAYER_LOGIN") end
local H = house.house()
local HN = house.ns
local F = HN.Fair
H.autoSeat = true
H.seats = 2

local function same()
  local s, acct = a.session(), house.acct(a)
  return s.lh == acct.lh and s.lc == acct.lc, s, acct
end
local function spins(k)
  for _ = 1, k do
    local list = a.ns.AllowedBets(a.session(), "kettles")
    assert(a.ns.Spin(list[#list], "kettles"), "spin refused")
    pump()
  end
end

print("1. a new seat starts both sides on the same chain")
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
local ok, s, acct = same()
check(ok and s.lc == 0, "same genesis head, no entries yet")
check(acct.lh == F.LedgerGenesis("Hobart", "Sassy") or acct.lh == F.LedgerGenesis(HN.Me(), a.ns.Me()), "genesis is derived from both names")

print("2. deposits and spins keep the chains identical")
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
T.completeTrade()
pump()
ok, s, acct = same()
check(ok and s.lc == 1, "deposit is entry 1 on both sides")
spins(40)
ok, s, acct = same()
check(ok and s.lc == 41, "40 spins later: 41 entries, same head")
check(not s.chainFaults, "no faults flagged")
check(s.balance == acct.balance, "balances agree too")

print("3. replayed announcements are ignored")
local lc = s.lc
house.ns.Send(a.ns.Me(), "SYNC", s.nonce, acct.balance, acct.toldMax, acct.lh, acct.lc)
pump()
check(a.session().lc == lc and not a.session().chainFaults, "a repeated SYNC adds nothing")

print("4. the host rewrites a past spin: caught on the next spin")
do
  -- rebuild the host's chain as if spin entry 10 had paid one copper more
  local L = acct.ledger
  local h, c = F.LedgerGenesis(H.practice and HN.PRACTICE_HOST or HN.Me(), a.ns.Me()), 0
  local fake = { lh = h, lc = 0 }
  for _, e in ipairs(L) do
    F.LedgerAppend(fake, e.kind, e.ref, e.a, (e.c == 10) and tostring(tonumber(e.b) + 1) or e.b)
  end
  acct.lh, acct.lc = fake.lh, fake.lc
  check(acct.lh ~= a.session().lh, "the doctored chain has a different head")
  spins(1)
  local faults = a.session().chainFaults
  check(faults and #faults == 1, "player flags a ledger history mismatch")
  check(faults and faults[1].theirs ~= faults[1].mine, "both heads are on record")
  check(a.out[#a.out]:find("mismatch") or table.concat(a.out, "\n"):find("Ledger history mismatch"), "and is told in chat")
end

print("5. after a fault both sides carry on in step")
a.session().chainFaults = nil
spins(5)
ok = same()
check(ok and not a.session().chainFaults, "next 5 spins agree again")

print("6. the player edits their own history: caught on the next spin")
do
  a.session().lh = F.LedgerNext(a.session().lh, 1, "spin", "1", "1", "999999")
  spins(1)
  check(a.session().chainFaults and #a.session().chainFaults == 1, "the player's own client flags it")
end

print("7. cash-out by trade is chained")
a.session().chainFaults = nil
do
  local before = a.session().lc
  a.ns.RequestCashout("trade")
  pump()
  T.trade(house, a)
  HN.HousePayout(a.ns.Me(), house.acct(a).balance)
  T.completeTrade()
  pump()
  ok, s = same()
  check(ok and s.lc == before + 1 and s.balance == 0, "payout is one more entry, heads equal, balance 0")
  check(not s.chainFaults, "no faults")
end

print("8. the host drops below what it owes: seated players are warned")
do
  T.trade(a, house)
  a.ns.RequestDeposit(200 * GOLD)
  T.completeTrade()
  pump()
  local keep = house.money
  house.money = 150 * GOLD -- the host traded or mailed most of its gold away
  house.fire("PLAYER_MONEY")
  pump()
  check(a.session().hostShort == true, "player flagged: the house is short")
  check(table.concat(a.out, "\n"):find("holds less gold than they owe"), "player told in chat")
  check(H.short == true, "host knows too")
  house.money = keep
  house.fire("PLAYER_MONEY")
  pump()
  check(a.session().hostShort == false and #a.session().shortEvents == 2, "covered again: cleared, both events on record")
end

print("9. practice tables chain too")
do
  local p = T.newClient("Nib", 100 * GOLD)
  p.fire("PLAYER_LOGIN")
  p.env.SlashCmdList.BILGEWATERCASINO("practice")
  run(1)
  p.ns.RequestDeposit(50 * GOLD)
  for i = 1, 20 do
    local list = p.ns.AllowedBets(p.session(), "wolves")
    local ps = p.session()
    local okS, why = p.ns.Spin(list[1], "wolves") -- the smallest stake, so the deposit lasts 20 spins
    assert(okS, ("practice spin %d refused: %s seated=%s pend=%s ver=%s bal=%s bets=%d"):format(i, tostring(why), tostring(ps.seated), tostring(ps.pending), tostring(ps.verified), tostring(ps.balance), #list))
    run(1)
  end
  local ps = p.session()
  local pa = p.ns.practiceHouse.accounts[p.ns.Me()]
  check(ps.lh == pa.lh and ps.lc == 21 and not ps.chainFaults, "deposit + 20 spins: same 21-entry chain")
end

print("ALL LEDGER TESTS PASSED")
