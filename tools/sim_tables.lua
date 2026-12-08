-- RTP check for the table games: exact returns, then spins through each engine.
-- node run.js sim_tables.lua [spins per bet] [seed]
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
for _, f in ipairs({ "RouletteEngine.lua", "KenoEngine.lua", "DiceEngine.lua", "PlinkoEngine.lua" }) do
  assert(loadfile(root .. f))("GallywixEmporium", ns)
end
local R, K, D, P = ns.RouletteEngine, ns.KenoEngine, ns.DiceEngine, ns.PlinkoEngine
local N = tonumber(ARGS[1]) or 100000

local m1, m2 = 4294967087, 4294944443
local s10, s11, s12 = 12345, 12345, tonumber(ARGS[2]) or 12345
local s20, s21, s22 = 12345, 12345, 12345
local function rng()
  local p1 = (1403580 * s11 - 810728 * s10) % m1
  s10, s11, s12 = s11, s12, p1
  local p2 = (527612 * s22 - 1370589 * s20) % m2
  s20, s21, s22 = s21, s22, p2
  return ((p1 - p2) % m1) / m1
end
local function spin(G, opt, n)
  local tot, hits, sq = 0, 0, 0
  for _ = 1, n do
    local x = G.Spin(rng, nil, false, opt).totalX / (G.BuyCost and G.BuyCost(opt) or 1) -- per bet staked
    tot, sq = tot + x, sq + x * x
    if x > 0 then hits = hits + 1 end
  end
  local m = tot / n
  return m, hits / n, 1.96 * math.sqrt(math.max(0, sq / n - m * m) / n)
end
local function row(name, exact, n)
  local G, opt = n[1], n[2]
  local m, h, ci = spin(G, opt, N)
  print(("  %-24s exact %6.2f%%   spun %6.2f%% +/- %5.2f%%   hits %5.1f%%"):format(name, exact * 100, m * 100, ci * 100, h * 100))
end

print(("=== Steamwheedle Roulette (%d spins per bet)"):format(N))
for _, bet in ipairs({ "red", "black", "odd", "even", "low", "high", "d1", "d2", "d3", "c1", "c2", "c3", "n0", "n17", "n36" }) do
  local ex = 0
  for _, n in ipairs(R.WHEEL) do ex = ex + R.Pays(bet, n) end
  row(R.BetLabel(bet), ex / #R.WHEEL, { R, bet })
end
-- several chips a spin: each chip is its own bet, so the return stays 36/37
for _, set in ipairs({ "red,n17", "black,n17,d2", "n1,n2,n3,n4,n5,n6,n7,n8,n9,n10", "red,black", "d1,d2,d3,c1,c2,c3,low,high,odd,even" }) do
  row(#R.Spots(set) .. " chips: " .. set:sub(1, 13), 36 / 37, { R, set })
end

print("=== Tinker Town Keno")
local function C(n, k)
  if k < 0 or k > n then return 0 end
  local r = 1
  for i = 1, k do r = r * (n - k + i) / i end
  return r
end
local all = C(80, 20)
for spots = 1, 10 do
  local marks = {}
  for i = 1, spots do marks[i] = i * 7 end
  local ex = 0
  for c = 0, spots do ex = ex + C(spots, c) * C(80 - spots, 20 - c) / all * (K.PAYS[spots][c] or 0) end
  row(spots .. " spots", ex, { K, table.concat(marks, ".") })
end

print("=== Grim Guzzler Dice")
for _, call in ipairs({ "o50", "u50", "o90", "u10", "o97", "u4", "d100", "d1000", "d10000" }) do
  local chance, pays = D.Odds(call)
  row(("%s (%.4f, %.3fx)"):format(D.CallLabel(call), chance, pays), chance * pays, { D, call })
end

print("=== Darkmoon Drop (Plinko)")
for rows = P.ROWS_MIN, P.ROWS_MAX do
  for _, risk in ipairs(P.RISKS) do
    row(("%d rows, %s"):format(rows, P.RISK_NAME[risk]), P.RETURN[rows][risk], { P, rows .. risk })
  end
end
