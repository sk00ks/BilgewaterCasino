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
print("15. Most Wanted plays through the machine")
local Wa = player.ns.WantedEngine
UIp:SetGame("wanted")
check(UIp.game == "wanted" and UIp.wanted.stage:IsShown() and not UIp.window:IsShown() and not UIp.treats.stage:IsShown(), "cabinet switched to Most Wanted")
do
  local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
  local a1, a2 = Wa.Spin(stream(55)), Wa.Spin(stream(55))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Most Wanted is deterministic")
  for _, m in ipairs({ "heist", "duel", "dead" }) do
    local b = Wa.Spin(stream(55), nil, nil, m)
    check(b.bought and b.feature == m and b.steps[3].type == "fs_start" and b.steps[3].feature == m, "buying the " .. m .. " starts it")
  end
  check(player.ns.SpinCost("wanted", 100, true, "heist") == 8000 and player.ns.SpinCost("wanted", 100, true, "duel") == 20000
    and player.ns.SpinCost("wanted", 100, true, "dead") == 40000, "the buys cost 80x / 200x / 400x")
  -- a line pays from the left; a wild stands in
  local Bl = 7
  local g = {}
  for c = 1, 5 do g[c] = {} for r = 1, 5 do g[c][r] = ((c * 2 + r * 3) % 4) + 6 end end
  g[1][1], g[2][1], g[3][1], g[4][1], g[5][1] = 1, Wa.WILD, 1, 2, 2
  local wins = Wa.Evaluate(g)
  local three = false
  for _, w in ipairs(wins) do if w.line == 1 and w.sym == 1 and w.n == 3 then three = math.abs(w.x - Wa.Pays[1][1] * Wa.Tune.payScale) < 1e-9 end end
  check(three, "3 blunderbusses (one of them wild) pay on the top line")
  -- a duel symbol in a win fills its reel and multiplies the line
  g[2][1] = Wa.VS
  local w2, _, ex = Wa.Evaluate(g, stream(9))
  local top
  for _, w in ipairs(w2) do if w.line == 1 then top = w end end
  check(#ex >= 1 and ex[1].c == 2 and top and top.mult == ex[1].mult and math.abs(top.x - top.base * ex[1].mult) < 1e-9, "a duel in a win turns its reel wild and multiplies the line (x" .. (ex[1] and ex[1].mult or 0) .. ")")
  -- two duel reels on a line add up
  g[3][1] = Wa.VS
  local w3, _, ex3 = Wa.Evaluate(g, stream(9))
  local top3
  for _, w in ipairs(w3) do if w.line == 1 then top3 = w end end
  check(#ex3 == 2 and top3 and top3.mult == ex3[1].mult + ex3[2].mult, "two duel reels on one line add their multipliers")
end
local wawant = {
  { name = "line win", test = function(st) return st.type == "wins" end },
  { name = "duel reel", test = function(st) return st.type == "expand" end },
  { name = "two duel reels", test = function(st, res) local n = 0 for _, x in ipairs(res.steps) do if x.type == "expand" and not x.fs then n = n + 1 end end return n >= 2 and st.type == "expand" end },
  { name = "a bonus from 3 symbols", test = function(st) return st.type == "spin_end" and st.trigger ~= nil end },
}
local wafound = {}
for k = 1, 20000 do
  local res = Wa.Spin(lcg)
  for w = 1, #wawant do
    if not wafound[w] then
      for j = 1, #res.steps do
        if wawant[w].test(res.steps[j], res) then wafound[w] = res break end
      end
    end
  end
  local all = true
  for w = 1, #wawant do if not wafound[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "heist", "duel", "dead" }) do
  wawant[#wawant + 1] = { name = "bought " .. m }
  wafound[#wawant] = Wa.Spin(lcg, nil, nil, m)
end
for w = 1, #wawant do
  local res = wafound[w]
  if res then
    res.game = "wanted"
    local shots, cards = T.sounds.whistle or 0, T.sounds.card or 0
    UIp:Play(res, 100, Wa.Payout(res.totalX, 100), 0)
    for _ = 1, 800 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, wawant[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. (res.feature and (", " .. res.feature) or "") .. ")")
    local duels, collects = 0, 0
    for k = 1, #res.steps do
      if res.steps[k].type == "expand" then duels = duels + 1 end
      if res.steps[k].type == "collect" and #res.steps[k].got > 0 then collects = collects + 1 end
    end
    if duels > 0 then check((T.sounds.whistle or 0) > shots, "  the duels were called out (" .. duels .. ")") end
    if collects > 0 then check((T.sounds.card or 0) > cards, "  the Dead Man's Hand dealt its cards (" .. collects .. " respins)") end
    if res.feature then
      local anyReel = false
      for c = 1, 5 do if UIp.wanted.reelFx[c]:IsShown() then anyReel = true end end
      check(UIp.wanted.fs == nil and UIp.wanted.sticky == nil and not anyReel and not UIp.wanted.spinning, "  the bonus cleaned up")
    end
  else
    print("  --  no spin found for " .. wawant[w].name)
  end
end
UIp:ToggleWantedPaytable()
check(UIp.wanted.paytable:IsShown(), "paytable opens")
UIp:ToggleWantedPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.wanted.stage:IsShown(), "switched back to the kettles")

print("QUICK WANTED TESTS PASSED")
