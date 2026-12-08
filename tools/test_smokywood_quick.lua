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
print("14. Smokywood Sweets 1000 plays through the machine")
local Tr = player.ns.SmokywoodEngine
UIp:SetGame("smokywood")
check(UIp.game == "smokywood" and UIp.smokywood.stage:IsShown() and not UIp.window:IsShown() and not UIp.winds.stage:IsShown(), "cabinet switched to Smokywood Sweets 1000")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Tr.Spin(stream(77)), Tr.Spin(stream(77))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Smokywood Sweets 1000 is deterministic")
  local b1 = Tr.Spin(stream(77), nil, nil, "buy")
  check(b1.bought and b1.steps[3].type == "fs_start" and b1.steps[3].spins == 10, "a buy starts 10 free spins")
  check(player.ns.SpinCost("smokywood", 100, true, "buy") == 10000 and player.ns.SpinCost("smokywood", 100, false, "base") == 100, "the buy costs 100x")
  check(Tr.FreeSpinsFor(3) == 10 and Tr.FreeSpinsFor(5) == 15 and Tr.FreeSpinsFor(9) == 30, "3 / 5 / 7+ bells give 10 / 15 / 30 spins")
  -- clusters touch up, down, left or right; diagonals don't count
  local g = {}
  for c = 1, 7 do g[c] = {} for r = 1, 7 do g[c][r] = ((c * 3 + r * 5) % 4) + 4 end end
  for _, p in ipairs({ { 1, 1 }, { 2, 2 }, { 3, 3 }, { 4, 4 }, { 5, 5 } }) do g[p[1]][p[2]] = 1 end
  local diag = false
  for _, cl in ipairs(Tr.Clusters(g, nil)) do if cl.sym == 1 then diag = true end end
  for _, p in ipairs({ { 1, 1 }, { 2, 1 }, { 3, 1 }, { 3, 2 }, { 3, 3 } }) do g[p[1]][p[2]] = 1 end
  local five, multed = false, false
  for _, cl in ipairs(Tr.Clusters(g, nil)) do if cl.sym == 1 and cl.n >= 5 and cl.mult == 0 then five = true end end
  -- ornaments under a cluster add up and multiply it
  local spots = {}
  for c = 1, 7 do spots[c] = {} end
  spots[1][1], spots[2][1] = 2, 8
  for _, cl in ipairs(Tr.Clusters(g, spots)) do
    if cl.sym == 1 then multed = cl.mult == 10 and math.abs(cl.x - cl.base * 10) < 1e-9 end
  end
  check(not diag and five, "5 touching sweets pay, 5 on a diagonal don't")
  check(multed, "a x2 and a x8 ornament under a cluster multiply it by x10")
end
local twant = {
  { name = "tumble win", test = function(st) return st.type == "tumble" end },
  { name = "three tumbles in a row", test = function(st) return st.type == "tumble" and st.total > st.win * 2.5 end },
  { name = "a ornament multiplies a base win", test = function(st) if st.type ~= "tumble" then return false end for _, cl in ipairs(st.clusters) do if cl.mult > 0 then return true end end end },
  { name = "free spins from 3+ bells", test = function(st) return st.type == "fs_start" end },
  { name = "free spins retrigger", test = function(st) return st.type == "spin_end" and st.fs and st.add > 0 end },
  { name = "ornaments x16+ in the free spins", test = function(st) if st.type ~= "tumble" then return false end for _, cl in ipairs(st.clusters) do if cl.mult >= 16 then return true end end end },
}
local tfound = {}
for k = 1, 20000 do
  local res = Tr.Spin(lcg)
  for w = 1, #twant do
    if not tfound[w] then
      for j = 1, #res.steps do
        if twant[w].test(res.steps[j]) then tfound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #twant do if not tfound[w] then all = false end end
  if all then break end
end
twant[#twant + 1] = { name = "bought free spins" }
tfound[#twant] = Tr.Spin(lcg, nil, nil, "buy")
do
  -- Super Free Spins: every spot starts lit at x2
  local sup, okSup, sawFs = Tr.Spin(lcg, nil, nil, "super"), true, false
  check(sup.bought and sup.mode == "super" and Tr.BuyCost("super") == 500, "Super Free Spins cost 500x and are a bought spin")
  for _, st in ipairs(sup.steps) do
    if st.type == "fs_start" then sawFs = st.super == true end
    if st.type == "tumble" and sawFs then
      for _, cl in ipairs(st.clusters) do if cl.mult < 2 * cl.n then okSup = false end end
    end
  end
  check(sawFs and okSup, "every spot in the Super Free Spins counts at least x2")
  twant[#twant + 1] = { name = "Super Free Spins" }
  tfound[#twant] = sup
end
for w = 1, #twant do
  local res = tfound[w]
  if res then
    res.game = "smokywood"
    local chomps = T.sounds.chomp or 0
    UIp:Play(res, 100, Tr.Payout(res.totalX, 100), 0)
    for _ = 1, 600 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, twant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local tumbles, fsSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "tumble" then tumbles = tumbles + 1 end
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
    end
    if tumbles > 0 then check((T.sounds.chomp or 0) - chomps >= tumbles, "  every win was unwrapped (" .. tumbles .. ")") end
    if fsSpins > 0 then
      local lit = 0
      for c = 1, 7 do for r = 1, 7 do if UIp.smokywood.spots[c][r].v ~= nil then lit = lit + 1 end end end
      check(UIp.smokywood.fs == nil and not UIp.smokywood.spinning and not UIp.smokywood.big:IsShown() and lit == 0, "  free spins cleaned up, the spots cleared")
    end
  else
    print("  --  no spin found for " .. twant[w].name)
  end
end
UIp:ToggleSmokywoodPaytable()
check(UIp.smokywood.paytable:IsShown(), "paytable opens")
UIp:ToggleSmokywoodPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.smokywood.stage:IsShown(), "switched back to the kettles")

print("QUICK SMOKYWOOD TESTS PASSED")
