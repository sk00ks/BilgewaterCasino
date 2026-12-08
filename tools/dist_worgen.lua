local ns = { RegisterGame = function() end }
assert(loadfile("../GallywixEmporium/WorgenEngine.lua"))("GallywixEmporium", ns)
local G = ns.WorgenEngine
local seed = tonumber(ARGS[1]) or 7
local x = seed * 7919.0
local function rng() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end
local N = tonumber(ARGS[2]) or 20000
local v, sum = {}, 0
for i = 1, N do local r = G.Spin(rng, nil, true) v[i] = r.totalX sum = sum + r.totalX end
table.sort(v)
local function pct(p) return v[math.max(1, math.floor(N * p))] end
local back, half = 0, 0
for i = 1, N do if v[i] >= G.BUY_COST then back = back + 1 end if v[i] >= G.BUY_COST / 2 then half = half + 1 end end
print(("buys %d  cost %dx  avg %.1fx  RTP %.1f%%"):format(N, G.BUY_COST, sum / N, sum / N / G.BUY_COST * 100))
print(("median %.0fx  p10 %.0fx  p25 %.0fx  p75 %.0fx  p90 %.0fx  p99 %.0fx  max %.0fx"):format(pct(0.5), pct(0.1), pct(0.25), pct(0.75), pct(0.9), pct(0.99), v[N]))
print(("pays back the cost: 1 in %.1f buys;  pays at least half back: 1 in %.1f"):format(N / back, N / half))
