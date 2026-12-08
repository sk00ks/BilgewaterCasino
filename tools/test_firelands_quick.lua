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
print("13. Firelands 1000 plays through the machine")
local Wn = player.ns.FirelandsEngine
UIp:SetGame("firelands")
check(UIp.game == "firelands" and UIp.firelands.stage:IsShown() and not UIp.window:IsShown() and not UIp.fish.stage:IsShown(), "cabinet switched to Firelands 1000")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Wn.Spin(stream(91)), Wn.Spin(stream(91))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Firelands 1000 is deterministic")
  local b1 = Wn.Spin(stream(91), nil, nil, "buy")
  check(b1.bought and b1.steps[3].type == "fs_start" and b1.steps[3].spins == 15, "a buy starts 15 free spins")
  check(player.ns.SpinCost("firelands", 100, false, "ante") == 125 and player.ns.SpinCost("firelands", 1, false, "ante") == 2
    and player.ns.SpinCost("firelands", 100, true, "buy") == 10000, "Double Chance costs 1.25x (rounded up to a whole copper), the buy 100x")
  -- pay anywhere: 8+ anywhere pays, 7 doesn't
  local g = {}
  for c = 1, 6 do g[c] = {} for r = 1, 5 do g[c][r] = ((c + r) % 4) + 6 end end
  for _, p in ipairs({ { 1, 1 }, { 3, 2 }, { 6, 5 }, { 2, 4 }, { 5, 1 }, { 4, 3 }, { 1, 5 } }) do g[p[1]][p[2]] = 1 end
  local w7 = Wn.Wins(g)
  local crown7 = false
  for _, w in ipairs(w7) do if w.sym == 1 then crown7 = true end end
  g[6][1] = 1
  local crown8 = false
  for _, w in ipairs(Wn.Wins(g)) do if w.sym == 1 and w.n == 8 then crown8 = w.x == Wn.Pays[1][1] * Wn.Tune.payScale end end
  check(not crown7 and crown8, "8 crowns anywhere pay (scattered, not touching), 7 don't")
end
UIp:SetFirelandsMode("ante")
check(player.ns.db.firelandsMode == "ante" and UIp:SpinOpt() == "ante", "Double Chance is remembered")
UIp:SetFirelandsMode("base")
local wwant2 = {
  { name = "tumble win", test = function(st) return st.type == "tumble" end },
  { name = "three tumbles in a row", test = function(st) return st.type == "tumble" and st.total > st.win * 2.5 end },
  { name = "Molten Orbs multiply a base win", test = function(st) return st.type == "orbs" and #st.orbs >= 2 end },
  { name = "free spins from 4 sigils", test = function(st) return st.type == "fs_start" end },
  { name = "free spins retrigger", test = function(st) return st.type == "spin_end" and st.fs and st.add > 0 end },
  { name = "total multiplier x20+", test = function(st) return st.type == "orbs" and st.mult >= 20 and st.mult > st.sum end },
}
local wfound2 = {}
for k = 1, 20000 do
  local res = Wn.Spin(lcg, nil, nil, (k % 3 == 0) and "ante" or "base")
  for w = 1, #wwant2 do
    if not wfound2[w] then
      for j = 1, #res.steps do
        if wwant2[w].test(res.steps[j]) then wfound2[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wwant2 do if not wfound2[w] then all = false end end
  if all then break end
end
wwant2[#wwant2 + 1] = { name = "bought free spins" }
wfound2[#wwant2] = Wn.Spin(lcg, nil, nil, "buy")
for w = 1, #wwant2 do
  local res = wfound2[w]
  if res then
    res.game = "firelands"
    local gusts, thunder = T.sounds.lava or 0, T.sounds.eruption or 0
    UIp:Play(res, 100, Wn.Payout(res.totalX, 100), 0)
    for _ = 1, 400 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, wwant2[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local orbSteps, fsSpins = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "orbs" then orbSteps = orbSteps + 1 end
      if res.steps[k].type == "fs_spin" then fsSpins = fsSpins + 1 end
    end
    if orbSteps > 0 then check((T.sounds.eruption or 0) > thunder, "  the orbs erupted (" .. orbSteps .. ")") end
    if fsSpins > 0 then
      check((T.sounds.lava or 0) - gusts >= fsSpins, "  every free spin poured in a new grid (" .. fsSpins .. ")")
      check(UIp.firelands.fs == nil and not UIp.firelands.spinning and not UIp.firelands.big:IsShown(), "  free spins cleaned up")
    end
  else
    print("  --  no spin found for " .. wwant2[w].name)
  end
end
check((T.sounds.tumble or 0) > 0 and (T.sounds.orb_land or 0) > 0, "tumbles and orbs sounded")
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.firelands.stage:IsShown(), "switched back to the kettles")

print("QUICK FIRELANDS TESTS PASSED")
