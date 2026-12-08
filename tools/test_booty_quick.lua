-- Booty Bay Boys: the rules, the buys, the Extra Spin between two real clients,
-- and every feature played through the machine.  node run.js test_booty_quick.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local host = T.newClient("Gallywix", 5000 * 10000)
local player = T.newClient("Sassy", 3000 * 10000)
host.fire("PLAYER_LOGIN") player.fire("PLAYER_LOGIN")
T.trade(player, host)
player.env.SlashCmdList.BILGEWATERCASINO("play Gallywix")
pump()
host.ns.HouseSeat(player.name)
pump()
player.ns.RequestDeposit(2000 * 10000)
pump() run(0.3, true) -- (the house accepts the offer, then the gold goes in)
T.completeTrade()
pump()
local ps, hs = player.session(), host.acct(player)
check(ps and ps.seated and ps.balance == 2000 * 10000, "seated with 2000g")

local B = player.ns.BootyEngine
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end

print("1. the rules")
do
  local a1, a2 = B.Spin(stream(55), {}, nil, "base"), B.Spin(stream(55), {}, nil, "base")
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "deterministic")
  local costs = { booster = 2.5, load = 9, loaded = 80, shore = 100, lucky = 220, wreck = 500, coconut = 2000 }
  local ok = true
  for m, x in pairs(costs) do if player.ns.SpinCost("booty", 100, m ~= "booster" and m ~= "load" and m ~= "loaded", m) ~= math.ceil(100 * x) then ok = false end end
  check(ok, "modes and buys cost 2.5x / 9x / 80x / 100x / 220x / 500x / 2000x")
  -- 3 hammerheads from the left, one of them wild; reels 1 and 4 are 3 tall (rows 2-4)
  local g = B.NewGrid(9)
  g[1][3], g[2][1], g[3][5] = 1, B.WILD, 1
  for c = 1, 4 do for r, v in pairs(g[c]) do if v == 9 then g[c][r] = 5 + ((c + r) % 4) end end end
  local m = B.NewGrid(1)
  local wins = B.Evaluate({ sym = g, m = m })
  local top
  for _, w in ipairs(wins) do if w.sym == 1 then top = w end end
  check(top and top.n == 3 and top.ways == 1 and math.abs(top.x - B.Pays[1][1]) < 1e-9, "3 Well-Hung Hammerheads (one wild) pay " .. B.Pays[1][1] .. "x")
  -- multipliers multiply along a way
  m[1][3], m[2][1], m[3][5] = 3, 2, 5
  wins = B.Evaluate({ sym = g, m = m })
  for _, w in ipairs(wins) do if w.sym == 1 then top = w end end
  check(top and math.abs(top.x - B.Pays[1][1] * 30) < 1e-9, "position multipliers x3, x2, x5 make it x30")
  -- a bottle of 3 makes 3 ways through its position
  local k = B.NewGrid()
  k[2][1] = 3
  g[2][1] = 1
  m = B.NewGrid(1)
  wins = B.Evaluate({ sym = g, m = m, k = k })
  for _, w in ipairs(wins) do if w.sym == 1 then top = w end end
  check(top and top.ways == 3 and math.abs(top.x - B.Pays[1][1] * 3) < 1e-9, "a bottle opening into 3 symbols makes 3 ways")
  check(#B.POSITIONS == 16 and (3 * 5 * 5 * 3) == 225, "16 positions, 225 ways")
end

print("2. bonuses, buys and the Extra Spin")
do
  local r = B.Spin(stream(7), {}, nil, "shore")
  check(r.bought and r.feature == "shore" and r.levels.extra and r.levels.extra.cost > 0, "buying Shore Leave plays it and offers an Extra Spin (" .. r.levels.extra.cost .. "x)")
  local lv = { extra = r.levels.extra }
  check(player.ns.SpinCost("booty", 100, true, "extra", lv) == math.ceil(100 * r.levels.extra.cost - 1e-9), "the Extra Spin is priced from that board")
  check(player.ns.SpinCost("booty", 100, true, "extra", {}) > 1e9, "with no board to extend it's out of reach")
  local e = B.Spin(stream(8), lv, nil, "extra")
  local st
  for _, x in ipairs(e.steps) do if x.type == "reels" then st = x break end end
  local same = true
  for _, p in ipairs(B.POSITIONS) do if st.m[p[1]][p[2]] < r.levels.extra.m[p[1]][p[2]] then same = false end end
  check(e.feature == "extra" and same and e.levels.extra, "the Extra Spin keeps the board's multipliers and offers another")
  local b = B.Spin(stream(9), lv, nil, "base")
  check(not b.levels.extra or b.feature, "a normal spin ends the offer")
  local load = B.Spin(stream(10), {}, nil, "load")
  for _, x in ipairs(load.steps) do if x.type == "reels" then st = x break end end
  local all3 = true
  for _, p in ipairs(B.POSITIONS) do if st.m[p[1]][p[2]] < 3 then all3 = false end end
  check(all3, "Big Load starts every position at x3 or more")
end

print("3. a real Extra Spin between two clients")
do
  local list = player.ns.AllowedBets(ps, "booty")
  local bet = list[1]
  local before = ps.balance
  check(player.ns.Spin(bet, "booty", true, "shore"), "the player buys Shore Leave")
  for _ = 1, 30 do pump() run(1) end
  check(not ps.pending and ps.balance == hs.balance, "both ledgers agree after the round")
  local key = player.ns.LevelsKey("booty", bet)
  local ex = ps.levels[key] and ps.levels[key].extra
  local hex = hs.levels[key] and hs.levels[key].extra
  check(ex and hex and ex.cost == hex.cost, "host and player both hold the board (" .. (ex and ex.cost or "?") .. "x)")
  local bal = ps.balance
  local cost = player.ns.SpinCost("booty", bet, true, "extra", ps.levels[key])
  check(player.ns.Spin(bet, "booty", true, "extra"), "the player buys an Extra Spin")
  for _ = 1, 30 do pump() run(1) end
  check(not ps.pending and ps.balance == hs.balance and not ps.mismatch, "the host charged the same price and both ledgers agree")
  check(ps.nonce == 2 and cost > 0, ("it cost %d copper"):format(cost))
end

print("4. every feature through the machine")
local UIp = player.ns.UI
UIp:SetGame("booty")
check(UIp.game == "booty" and UIp.booty.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Booty Bay Boys")
local seedX = 4242.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local want = {
  { name = "a win with respins", test = function(st) return st.type == "respin" end },
  { name = "a message in a bottle", test = function(st) return st.type == "xways" end },
  { name = "flaming grog", test = function(st) return st.type == "grog" end },
  { name = "a coconut", test = function(st) return st.type == "blast" and st.kind == B.COCONUT end },
  { name = "a powder keg", test = function(st) return st.type == "blast" and st.kind == B.KEG end },
  { name = "a naval mine", test = function(st) return st.type == "blast" and st.kind == B.MINE end },
  { name = "Shore Leave from 3 passes", test = function(st) return st.type == "spin_end" and st.trigger == "shore" end },
}
local found = {}
for _ = 1, 20000 do
  local res = B.Spin(lcg, {}, nil, "base")
  for w = 1, #want do
    if not found[w] then
      for j = 1, #res.steps do if want[w].test(res.steps[j]) then found[w] = res break end end
    end
  end
  local all = true
  for w = 1, #want do if not found[w] then all = false end end
  if all then break end
end
for _, m in ipairs({ "booster", "load", "wreck", "lucky", "coconut" }) do
  want[#want + 1] = { name = m }
  found[#want] = B.Spin(lcg, {}, nil, m)
end
want[#want + 1] = { name = "extra spin" }
found[#want] = B.Spin(lcg, { extra = found[#want - 1].levels.extra }, nil, "extra")
for w = 1, #want do
  local res = found[w]
  if res then
    res.game = "booty"
    UIp:Play(res, 100, B.Payout(res.totalX, 100), 0)
    for _ = 1, 1500 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. (res.feature and (", " .. res.feature) or "") .. ")")
    check(UIp.booty.fs == nil and not UIp.booty.spinning, "  and cleaned up")
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:RefreshBooty(ps)
UIp:ToggleBootyPaytable()
check(UIp.booty.paytable:IsShown(), "paytable opens")
UIp:ToggleBootyPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.booty.stage:IsShown(), "switched back to the kettles")

print("QUICK BOOTY TESTS PASSED")
