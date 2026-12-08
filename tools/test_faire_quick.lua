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
local G = player.ns.FaireEngine
for i = 1, 14 do
  local list = player.ns.AllowedBets(ps, "faire")
  local bet = list[(i % math.min(3, #list)) + 1]
  local mode = (i == 4 and "ante") or (i == 6 and ps.balance >= bet * 100 and "buy") or "base"
  local before = ps.balance
  assert(player.ns.Spin(bet, "faire", mode == "buy", mode), "spin " .. i .. " refused")
  pump()
  assert(ps.balance == hs.balance and ps.nonce == hs.nonce, "ledger mismatch at " .. i)
  run(90)
end
check(ps.balance == hs.balance, "14 real Faire Sweets spins (with ante and a buy) kept both ledgers equal")
check(player.ns.SpinCost("faire", 100, false, "ante") == 125 and player.ns.SpinCost("faire", 100, true, "super") == 50000, "ante costs 1.25x, super buy 500x")

print("12. Faire Sweets plays through the machine")
UIp:SetGame("faire")
check(UIp.game == "faire" and UIp.faire.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Faire Sweets")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = G.Spin(stream(77), nil, nil, "super"), G.Spin(stream(77), nil, nil, "super")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Faire Sweets is deterministic")
  local low = true
  for _, st in ipairs(a1.steps) do
    if st.type == "drop" or st.type == "tumble" then
      for c = 1, G.COLS do for r = 1, G.ROWS do if st.grid[c][r] == G.BOMB and st.vals[c][r] < 20 then low = false end end end
    end
  end
  check(low, "super free spins: every firework is 20x or more")
  local base = G.Spin(stream(5), nil, nil, "base")
  local none = true
  for _, st in ipairs(base.steps) do
    if st.type == "drop" then for c = 1, G.COLS do for r = 1, G.ROWS do if st.grid[c][r] == G.BOMB then none = false end end end end
  end
  check(none, "no fireworks in the base game")
end
UIp:TogglePaytable()
check(UIp.faire.paytable:IsShown(), "paytable opens")
UIp:TogglePaytable()
local wwant = {
  { name = "a win that tumbles twice", test = function(res) local n = 0 for _, st in ipairs(res.steps) do if st.type == "tumble" then n = n + 1 end end return n >= 2 end },
  { name = "balloons pay and start free spins", test = function(res) for _, st in ipairs(res.steps) do if st.type == "spin_end" and st.trigger then return true end end end },
  { name = "a free spins retrigger", test = function(res) for _, st in ipairs(res.steps) do if st.type == "spin_end" and (st.add or 0) > 0 then return true end end end },
  { name = "fireworks multiply a win", test = function(res) for _, st in ipairs(res.steps) do if st.type == "bombs" then return true end end end },
}
local wfound = {}
for _ = 1, 200000 do
  local res = G.Spin(lcg, nil, nil, "ante")
  for w = 1, #wwant do if not wfound[w] and wwant[w].test(res) then wfound[w] = res end end
  local all = true
  for w = 1, #wwant do if not wfound[w] then all = false end end
  if all then break end
end
wwant[#wwant + 1] = { name = "bought free spins" }
wfound[#wwant] = G.Spin(lcg, nil, nil, "buy")
wwant[#wwant + 1] = { name = "bought super free spins" }
wfound[#wwant] = G.Spin(lcg, nil, nil, "super")
for w = 1, #wwant do
  local res = wfound[w]
  if res then
    res.game = "faire"
    UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
    run(1500)
    check(not UIp.playing, wwant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.faire.fs == nil, "  free spins cleaned up")
  else
    check(false, "no spin found for " .. wwant[w].name)
  end
end
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.faire.stage:IsShown(), "switched back to the kettles")
print("QUICK FAIRE TESTS PASSED")
