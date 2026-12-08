-- One house, one player, plus every feature through the machine.  node run.js test_session.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Gallywix", 1000 * 10000) -- 1000g
local player = T.newClient("Sassy", 300 * 10000)   -- 300g
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)

print("1. ask for a seat")
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
check(host.popups[1] and host.popups[1].which == "BILGEWATERCASINO_INVITE", "host is asked to seat a new player")
host.ns.HouseSeat(player.name)
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and hs and hs.seated, "player is seated, house has an account")
check(ps.lastHash == hs.chain[0], "player holds the house's seed commitment")

print("2. deposit 50g through the trade window")
player.ns.RequestDeposit(50 * 10000)
pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
check(T.tradeOpen() and player.tradeMoney == 500000, "trade opened with 50g filled in")
T.completeTrade()
check(ps.balance == 500000 and hs.balance == 500000, "both ledgers show 50g")
check(player.money == 250 * 10000 and host.money == 1050 * 10000, "gold actually moved")
local _, maxBet = player.ns.AllowedBets(ps)
print(("      max bet = %s"):format(player.ns.Money(ps.maxBet, true)))
check(ps.maxBet == math.floor((1050 * 10000 - 500000) / 4999), "max bet covers a 5000x win from the house's own gold")

local seedX = 12345.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local UIp = player.ns.UI
local G = player.ns.CrewEngine
for i = 1, 14 do
  local list = player.ns.AllowedBets(ps, "crew")
  local bet = list[(i % math.min(3, #list)) + 1]
  local mode = (i == 4 and "hunt") or (i == 6 and ps.balance >= bet * 100 and "buy") or "base"
  assert(player.ns.Spin(bet, "crew", mode == "buy", mode), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(90)
end
check(ps.balance == hs.balance, "14 real Plague Crew spins (with bonus hunt and a buy) kept both ledgers equal")
check(player.ns.SpinCost("crew", 100, false, "hunt") == 500 and player.ns.SpinCost("crew", 100, false, "epic") == 20000
  and player.ns.SpinCost("crew", 100, true, "best2") == 50000, "hunt 5x, epic spins 200x, best of super 500x")

print("12. Plague Crew plays through the machine")
UIp:SetGame("crew")
check(UIp.game == "crew" and UIp.crew.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Plague Crew")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77), nil, nil, "best2"), G.Spin(stream(77), nil, nil, "best2")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Plague Crew is deterministic")
  local bst
  for _, st in ipairs(a1.steps) do if st.type == "bonus" then bst = st end end
  local top = 0
  for _, rd in ipairs(bst.rounds) do top = math.max(top, rd.pay) end
  check(#bst.rounds == 3 and bst.pay == top, "best of: three rounds, the best one paid")
  local g, m = {}, {}
  for c = 1, G.COLS do g[c], m[c] = {}, {} for r = 1, G.ROWS do g[c][r] = 6 + ((c * 2 + r) % 5) end end
  g[1][1], g[2][1], g[3][1], g[4][1], g[5][1] = 1, G.WILD, 1, G.WILD, 7
  m[2][1], m[4][1] = 3, 5
  local wins = G.EvalLines(g, m)
  local ok = false
  for _, w in ipairs(wins) do if w.line == 1 and w.n == 4 and w.mult == 15 and math.abs(w.x - G.PayFor(1, 4) * 15) < 1e-9 then ok = true end end
  check(ok, "wild multipliers multiply each other on a line")
  local p, sp = G.PlayBonus(stream(9), 1, 7)
  local n = 0
  for _, e in ipairs(sp[1].cells) do if e.new then n = n + 1 end end
  check(n >= 7, "super bonus: 7+ symbols on the first spin")
  local e = G.Spin(stream(11), nil, nil, "epic")
  local cnt = 0
  for _, st in ipairs(e.steps) do if st.type == "epic" then cnt = #st.spins[1].cells end end
  check(cnt >= 15, "epic drop spins: 15+ symbols")
end
UIp:TogglePaytable()
check(UIp.crew.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
local function has(t) return function(res) for _, st in ipairs(res.steps) do if t(st) then return true end end end end
local wwant = {
  { name = "a line win with a Bigglesworth multiplier", test = has(function(st) if st.type == "spin" then for _, w in ipairs(st.wins) do if w.mult > 1 then return true end end end end) },
  { name = "an epic drop", test = has(function(st) return st.type == "epic" end) },
  { name = "sigils start the bonus", test = has(function(st) return st.type == "spin" and st.trigger end) },
}
local wfound = {}
for _ = 1, 100000 do
  local res = G.Spin(lcg, nil, nil, "hunt")
  for w = 1, #wwant do if not wfound[w] and wwant[w].test(res) then wfound[w] = res end end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "epic", "buy", "buy2", "best" }) do
  wwant[#wwant + 1] = { name = G.MODES[m].name }
  wfound[#wwant] = G.Spin(lcg, nil, nil, m)
end
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "crew"
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(4000)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.crew.bonusState == nil, "  bonus cleaned up")
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.crew.stage:IsShown(), "switched back to the kettles")
print("QUICK CREW TESTS PASSED")
