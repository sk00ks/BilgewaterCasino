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
print("16. Lunar Fortunes plays through the machine")
local L = player.ns.LunarEngine
UIp:SetGame("lunar")
check(UIp.game == "lunar" and UIp.lunar.stage:IsShown() and not UIp.window:IsShown() and not UIp.kodo.stage:IsShown(), "cabinet switched to Lunar Fortunes")
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
do
  local a1, a2 = L.Spin(stream(55)), L.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Lunar Fortunes is deterministic")
  -- ways: 2 coins on reel 1, a Moonkin and a coin on reel 2, 1 coin on reel 3 = 2 x 2 x 1 = 4 ways
  local g = {}
  for r = 1, 5 do g[r] = { 9, 10, 11 } end
  g[1][1], g[1][2] = L.GOLDS[1], L.GOLDS[1]
  g[2][1], g[2][3] = L.WILD, L.GOLDS[1]
  g[3][2] = L.GOLDS[1]
  local wins = L.EvalWays(g)
  local cw
  for _, w in ipairs(wins) do if w.sym == L.GOLDS[1] then cw = w end end
  check(cw and cw.n == 3 and cw.ways == 4 and math.abs(cw.x - 4 * L.Pays[L.GOLDS[1]][3] * L.Tune.payScale) < 1e-9, "4 ways of 3 coins pay 4 times")
  -- the Moonkin never sits on reel 1, the gongs only on reels 1-3
  local okW, okG = true, true
  for _, set in ipairs({ L.Strips.base, L.Strips.fs }) do
    for _, s in ipairs(set[1]) do if s == L.WILD then okW = false end end
    for r = 4, 5 do for _, s in ipairs(set[r]) do if s == L.GONG then okG = false end end end
  end
  check(okW and okG, "Moonkin on reels 2-5 only, gongs on reels 1-3 only")
  -- free-spin reels carry no low symbols
  local low = false
  for r = 1, 5 do for _, s in ipairs(L.Strips.fs[r]) do if s >= 8 then low = true end end end
  check(not low, "free-spin reels hold only gold symbols, Moonkin and gongs")
end
-- the jackpot pick: three of a kind ends it, nothing else reaches three
do
  local okAll, seen, rs = true, {}, stream(424242)
  for k = 1, 3000 do
    local p = L.Pick(rs)
    local got = { 0, 0, 0, 0 }
    for idx, t in ipairs(p.picks) do
      got[t] = got[t] + 1
      if got[t] >= 3 and idx ~= #p.picks then okAll = false end
    end
    if got[p.prize] ~= 3 or p.picks[#p.picks] ~= p.prize or #p.picks > 9 or p.x ~= L.JACKPOTS[p.prize].x then okAll = false end
    for t = 1, 4 do if got[t] > 3 then okAll = false end end
    seen[p.prize] = true
  end
  check(okAll, "every pick ends on the third match, with no other jackpot at three")
  check(seen[1] and seen[2] and seen[3], "the pick lands Mini, Minor and Major")
end
local want = {
  { name = "way win", test = function(st) return st.type == "spin" and st.win > 0 end },
  { name = "jackpot pick", test = function(st) return st.jackpot ~= nil end },
  { name = "free spins", test = function(st) return st.type == "fs_start" end },
  { name = "a retrigger", test = function(st) return st.type == "fs_spin" and (st.retrigger or 0) > 0 end },
}
local found = {}
for k = 1, 80000 do
  local res = L.Spin(lcg)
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
    res.game = "lunar"
    UIp:Play(res, 100, L.Payout(res.totalX, 100), 0)
    for _ = 1, 3000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(UIp.lunar.fs == nil and not UIp.lunar.pick:IsShown(), "  the bonus cleaned up")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleLunarPaytable()
check(UIp.lunar.paytable:IsShown(), "paytable opens")
UIp:ToggleLunarPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.lunar.stage:IsShown(), "switched back to the kettles")

print("QUICK LUNAR TESTS PASSED")
