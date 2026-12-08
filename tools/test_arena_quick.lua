-- Gurubashi Brawl: the rules in the engine, then every feature through the machine.
-- node run.js test_arena_quick.lua
local T = dofile("harness.lua")
local check, pump, run = T.check, T.pump, T.run

local player = T.newClient("Sassy", 300 * 10000)
player.fire("PLAYER_LOGIN")
pump()
local UIp = player.ns.UI
local A = player.ns.ArenaEngine
local function stream(seed) local x = seed return function() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end end
local rng = stream(4242)
local S2, S1, S3 = 2, 1, 3
local FR, FB = A.FIST_R, A.FIST_B

-- a grid where nothing pays: each reel one low symbol, all different
local function blank()
  local g = {}
  for c = 1, 5 do g[c] = {} for r = 1, 4 do g[c][r] = 4 + c end end
  return g
end
local function sumWins(wins) local x = 0 for _, w in ipairs(wins) do x = x + w.x end return x end

print("1. the engine")
do
  local a1, a2 = A.Spin(stream(77)), A.Spin(stream(77))
  check(a1.totalX == a2.totalX and #a1.steps == #a2.steps, "Gurubashi Brawl is deterministic")
  local ns = player.ns
  check(ns.SpinCost("arena", 100, false, "hunt") == 300 and ns.SpinCost("arena", 100, false, "haymaker") == 5000
    and ns.SpinCost("arena", 100, false, "charge") == 25000 and ns.SpinCost("arena", 100, true, "buy") == 11000
    and ns.SpinCost("arena", 100, true, "buy2") == 27500, "modes cost 3x / 50x / 250x, buys 110x / 275x")
  check(#A.LINES == 14 and A.COLS == 5 and A.ROWS == 4, "5 reels of 4, 14 lines")

  -- a blue gauntlet under two Horde champions: wild up to the top, two punches
  local g = blank()
  g[1][1], g[2][1] = S2, S2
  g[3][4], g[3][3], g[3][2], g[3][1] = FB, 7, S2, 4
  local fists = A.FindFists(rng, g, A.Tune.punchW)
  local active, wins, x = A.Resolve(g, fists)
  local f3 = active[3]
  check(f3 and #f3.punches == 2 and f3.mult == f3.punches[1].val + f3.punches[2].val, "a gauntlet in a win punches both Horde champions above it (x" .. (f3 and f3.mult or 0) .. ")")
  local okAll = #wins > 0
  for _, w in ipairs(wins) do if w.mult ~= f3.mult then okAll = false end end
  check(okAll and math.abs(x - #wins * A.PayFor(S2, 3) * f3.mult) < 1e-9, "every line through the wild reel is multiplied (" .. #wins .. " lines)")
  -- its own side is never punched
  local g2 = blank()
  g2[1][1], g2[2][1] = S2, S2
  g2[3][4] = FR
  g2[3][2] = 4 -- a Horde Darkspear Brawler
  local f2 = A.FindFists(rng, g2, A.Tune.punchW)
  check(f2[3] and #f2[3].punches == 0 and f2[3].mult == 1, "a Horde gauntlet doesn't punch its own side (x1)")
  -- wilds are punched too
  local g3 = blank()
  g3[1][1], g3[2][1] = S1, S1
  g3[3][4], g3[3][1] = FR, A.WILD
  local f4 = A.FindFists(rng, g3, A.Tune.punchW)
  check(f4[3] and #f4[3].punches == 1 and f4[3].punches[1].sym == A.WILD, "a wild above a gauntlet is punched")
  -- an idle gauntlet (not in a win) stays put
  local g4 = blank()
  g4[5][4] = FR
  g4[5][1] = S3
  local act4, w4 = A.Resolve(g4, A.FindFists(rng, g4, A.Tune.punchW))
  check(act4[5] == nil and #w4 == 0, "a gauntlet that wouldn't be in a win does nothing")
  -- two gauntlet reels on one line add up
  local g5 = blank()
  g5[1][1] = S2
  g5[2][4], g5[2][1] = FR, S1
  g5[3][4], g5[3][1] = FB, S2
  local fi5 = A.FindFists(rng, g5, A.Tune.punchW)
  local act5, w5 = A.Resolve(g5, fi5)
  local top
  for _, w in ipairs(w5) do if w.line == 1 then top = w end end
  check(act5[2] and act5[3] and top and top.mult == fi5[2].mult + fi5[3].mult, "two gauntlet reels on a line add their multipliers (x" .. (top and top.mult or 0) .. ")")
  -- a line of wilds pays as the top champion
  local g6 = blank()
  for c = 1, 5 do g6[c][2] = A.WILD end
  local w6 = A.EvalLines(g6)
  local wildLine
  for _, w in ipairs(w6) do if w.line == 2 then wildLine = w end end
  check(wildLine and wildLine.sym == S1 and wildLine.n == 5, "five wilds pay as five Stormwind Champions")

  -- forced features
  local save = {}
  for k, v in pairs(A.Tune) do save[k] = v end
  A.Tune.chest, A.Tune.scat = 1, 0
  local jp = A.Spin(stream(5))
  check(jp.totalX == 15000 and jp.capped and jp.steps[3] and jp.steps[3].type == "chests", "three chests pay the 15,000x top win")
  A.Tune.chest, A.Tune.scat = 0, 1
  local gb = A.Spin(stream(6))
  check(gb.steps[2].trigger == 2 and gb.steps[3].type == "bonus" and gb.steps[3].bonus == 2, "4+ Brawl Tokens start the Grand Brawl")
  A.Tune.chest = 0.4
  local ce
  for s = 1, 40 do
    local r = A.Spin(stream(70 + s))
    if r.steps[2].chests > 0 and not r.steps[2].jackpot then ce = r break end
  end
  check(ce and ce.steps[2].chestBonus and ce.steps[3].chest, "a chest with the tokens starts the chest edition")
  for k, v in pairs(save) do A.Tune[k] = v end

  local roarOk, n = true, 0
  local _, spins = A.PlayBonus(stream(8), 1, true)
  for _, sp in ipairs(spins) do
    n = n + 1
    if not (sp.roar and sp.roar >= 2 and sp.roar <= 10 and math.abs(sp.pay - sp.win * sp.roar) < 1e-9) then roarOk = false end
  end
  check(roarOk and n >= 10, "chest edition: every free spin is multiplied by the roar (x2-x10)")

  -- Glory and charges
  local charges, okCharge, okLevel, okGlory = 0, true, true, true
  local extraOk = true
  for seed = 1, 60 do
    local _, sps = A.PlayBonus(stream(1000 + seed), (seed % 2) + 1, false)
    local prev
    for _, sp in ipairs(sps) do
      if sp.kind == "charge" then
        charges = charges + 1
        local own = 0
        for c = 1, 5 do for r = 1, 4 do if sp.grid[c][r] == A.FIST_OF[sp.team] then own = own + 1 end end end
        if own < sp.guaranteed then okCharge = false end
        if prev and (sp.points.red ~= prev.points.red or sp.points.blue ~= prev.points.blue) then okGlory = false end
      else
        local want = sp.scats >= 3 and 4 or sp.scats == 2 and 2 or 0
        if sp.extra ~= want then extraOk = false end
      end
      if sp.level.red > 5 or sp.level.blue > 5 then okLevel = false end
      prev = sp
    end
  end
  check(charges > 0 and okCharge, "a Champion's Charge has at least its level of that side's gauntlets (" .. charges .. " charges)")
  check(okGlory, "gauntlets in a charge earn no Glory")
  check(okLevel, "charge levels stop at 5")
  check(extraOk, "2 tokens +2 spins, 3 or more +4")

  local hayOk, chOk = true, true
  for k = 1, 40 do
    local h = A.Spin(stream(300 + k), nil, nil, "haymaker")
    local sp = h.steps[2]
    local nf = 0
    for _ in pairs(sp.fists) do nf = nf + 1 end
    if nf < 3 or sp.scats > 0 or sp.trigger then hayOk = false end
    local c = A.Spin(stream(400 + k), nil, nil, "charge")
    local cf = 0
    for _ in pairs(c.steps[2].fists) do cf = cf + 1 end
    if cf < 4 or c.steps[2].scats > 0 then chOk = false end
  end
  check(hayOk, "Haymaker spins: 3+ gauntlets, no tokens")
  check(chOk, "Champion's Charge spins: 4+ gauntlets, no tokens")
  check(player.ns.SpinTopX("arena", "buy") == 15000 and player.ns.MaxPayout("arena", 100) == 1500000, "max payout is 15,000x the bet")
end

print("2. through the machine")
UIp:SetGame("arena")
check(UIp.game == "arena" and UIp.arena.stage:IsShown() and not UIp.window:IsShown(), "cabinet switched to Gurubashi Brawl")
check(UIp:SpinOpt() == "base", "spins start in normal mode")
player.ns.db.arenaMode = "haymaker"
check(UIp:SpinOpt() == "haymaker", "the mode button's choice rides on the spin")
player.ns.db.arenaMode = nil
local lcg = stream(2024)
local want = {
  { name = "line win", test = function(res) return res.steps[2].type == "spin" and res.steps[2].win > 0 and #res.steps[2].fired == 0 end },
  { name = "gauntlet with punches", test = function(res) local sp = res.steps[2] for _, c in ipairs(sp.fired or {}) do if #sp.fists[c].punches > 0 then return true end end end },
  { name = "two gauntlet reels", test = function(res) return #(res.steps[2].fired or {}) >= 2 end },
}
local found = {}
for _ = 1, 30000 do
  local res = A.Spin(lcg)
  for w = 1, #want do if not found[w] and want[w].test(res) then found[w] = res end end
  local all = true
  for w = 1, #want do if not found[w] then all = false end end
  if all then break end
end
for _ = 1, 4000 do
  local res = A.Spin(lcg, nil, nil, "hunt")
  if res.steps[3] and res.steps[3].type == "bonus" then
    want[#want + 1] = { name = "free spins from tokens (Bonus Hunt)" }
    found[#want] = res
    break
  end
end
for _, m in ipairs({ "haymaker", "charge", "buy", "buy2" }) do
  want[#want + 1] = { name = m }
  found[#want] = A.Spin(lcg, nil, nil, m)
end
do
  local save = {}
  for k, v in pairs(A.Tune) do save[k] = v end
  A.Tune.chest, A.Tune.scat = 1, 0
  want[#want + 1] = { name = "three chests" }
  found[#want] = A.Spin(stream(11))
  A.Tune.chest, A.Tune.scat = 0.5, 0.75
  for s = 1, 50 do
    local r = A.Spin(stream(20 + s))
    if r.steps[3] and r.steps[3].type == "bonus" and r.steps[3].chest then
      want[#want + 1] = { name = "chest edition" }
      found[#want] = r
      break
    end
  end
  for k, v in pairs(save) do A.Tune[k] = v end
end
for w = 1, #want do
  local res = found[w]
  if res then
    res.game = "arena"
    local slams = T.sounds.slam or 0
    UIp:Play(res, 100, A.Payout(res.totalX, 100), 0)
    for _ = 1, 3000 do if not UIp.playing then break end run(20) end
    check(not UIp.playing, want[w].name .. " played to the end (" .. ("%.1fx"):format(res.totalX) .. ", " .. res.mode .. ")")
    local punched = false
    for _, st in ipairs(res.steps) do
      local list = st.type == "bonus" and st.spins or { st }
      for _, sp in ipairs(list) do
        for _, c in ipairs(sp.fired or {}) do if #sp.fists[c].punches > 0 then punched = true end end
      end
    end
    if punched then check((T.sounds.slam or 0) > slams, "  the punches landed") end
    local f = UIp.arena
    local any = false
    for c = 1, 5 do if f.reelFx[c]:IsShown() and res.steps[#res.steps - 1].type == "bonus" then any = true end end
    if res.steps[#res.steps - 1].type == "bonus" then
      check(f.fs == nil and not f.meters.red:IsShown() and not f.meters.blue:IsShown() and not any and not f.spinning, "  the brawl cleaned up")
    end
  else
    print("  --  no spin found for " .. want[w].name)
  end
end
UIp:ToggleArenaPaytable()
check(UIp.arena.paytable:IsShown(), "paytable opens")
UIp:ToggleArenaPaytable()
UIp:SetGame("kettles")
check(UIp.game == "kettles" and not UIp.arena.stage:IsShown(), "switched back to the kettles")

print("QUICK ARENA TESTS PASSED")
