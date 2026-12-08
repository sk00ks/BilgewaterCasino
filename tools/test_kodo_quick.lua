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
print("16. Mulgore Gold plays through the machine")
local K = player.ns.KodoEngine
UIp:SetGame("kodo")
check(UIp.game == "kodo" and UIp.kodo.stage:IsShown() and not UIp.window:IsShown() and not UIp.onyxia.stage:IsShown(), "cabinet switched to Mulgore Gold")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = K.Spin(stream(55)), K.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Mulgore Gold is deterministic")
  -- ways: 2 kodo on reel 1, a wild and a kodo on reel 2, 1 kodo on reel 3 = 2 x 2 x 1 = 4 ways
  local g = {}
  for r = 1, 5 do g[r] = { 9, 10, 11, 12 } end
  g[1][1], g[1][2] = K.KODO, K.KODO
  g[2][1], g[2][3] = K.WILD, K.KODO
  g[3][4] = K.KODO
  local wins = K.EvalWays(g)
  local kw
  for _, w in ipairs(wins) do if w.sym == K.KODO then kw = w end end
  check(kw and kw.n == 3 and kw.ways == 4 and math.abs(kw.x - 4 * K.Pays[K.KODO][3] * K.Tune.payScale) < 1e-9, "4 ways of 3 kodo pay 4 times")
  -- in the Stampede the wild's x3 multiplies its ways
  local mult = { {}, { [1] = 3 }, {}, {}, {} }
  local w2 = K.EvalWays(g, mult)
  for _, w in ipairs(w2) do if w.sym == K.KODO then kw = w end end
  check(math.abs(kw.x - (2 * (3 + 1) * 1) * K.Pays[K.KODO][3] * K.Tune.payScale) < 1e-9, "a x3 wild multiplies the ways through it")
  -- a Golden Kodo pays as kodo
  g[3][4] = K.GOLD
  local w3 = K.EvalWays(g)
  kw = nil
  for _, w in ipairs(w3) do if w.sym == K.KODO then kw = w end end
  check(kw and kw.n == 3, "a Golden Kodo head pays as kodo")
end
-- the Stampede: heads collect, beasts turn at 3 / 6 / 9 / 12
do
  local found
  for k = 1, 20000 do
    local res = K.Spin(stream(3000 + k))
    for _, st in ipairs(res.steps) do if st.type == "fs_spin" and #st.turned > 0 then found = res break end end
    if found then break end
  end
  check(found ~= nil, "found a Stampede where a beast turns to gold")
  local ok, turnedAt, gold = true, {}, {}
  for _, st in ipairs(found.steps) do
    if st.type == "fs_spin" then
      for r = 1, 5 do for row = 1, 4 do if gold[st.grid[r][row]] then ok = false end end end
      for _, b in ipairs(st.turned) do gold[b] = true turnedAt[#turnedAt + 1] = st.heads end
    end
  end
  check(ok and turnedAt[1] >= 3, "beasts turn at 3 heads and then always show as Golden Kodo")
end
local want = {
  { name = "way win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "Stampede", test = function(st) return st.type == "fs_start" end },
  { name = "a beast turning gold", test = function(st) return st.type == "fs_spin" and #st.turned > 0 end },
}
local found = {}
for k = 1, 60000 do
  local res = K.Spin(lcg)
  for w = 1, #want do
    if not found[w] then
      for j = 1, #res.steps do
        if want[w].test(res.steps[j], res) then found[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #want do if not found[w] then all = false end end
  if all then break end
end
for w = 1, #want do
  local res = found[w]
  if res then
    res.game = "kodo"
    UIp:Play(res, 100, K.Payout(res.totalX, 100), 0)
    for _ = 1, 3000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.kodo.fs == nil, "  the bonus cleaned up")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleKodoPaytable()
check(UIp.kodo.paytable:IsShown(), "paytable opens")
UIp:ToggleKodoPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.kodo.stage:IsShown(), "switched back to the kettles")

print("QUICK KODO TESTS PASSED")
