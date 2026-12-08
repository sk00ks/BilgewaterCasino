-- Monte Carlo RTP check for SmokywoodEngine.lua.
-- node run.js sim_winds.lua [spins] [seed] [buys] [KEY=VALUE ...]   (w[3]=5 sets one weight)
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "SmokywoodEngine.lua"))("GallywixEmporium", ns)
local G = ns.SmokywoodEngine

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
local BUYS = tonumber(ARGS[3]) or 2000
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
end

for _, mode in ipairs({ "base" }) do
  local n = mode == "base" and N or math.floor(N / 2)
  local cost = G.BuyCost(mode)
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local tumbleWin, orbBoost, sigilPay, fsWin, trig = 0, 0, 0, 0, 0
  for _ = 1, n do
    local res = G.Spin(rng, nil, nil, mode)
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    local inFs = false
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "fs_start" then inFs = true trig = trig + 1 end
      if not inFs then
        if st.type == "tumble" then tumbleWin = tumbleWin + st.win end
        if st.type == "tumble" then for _, cl in ipairs(st.clusters) do orbBoost = orbBoost + cl.x - cl.base end end
      end
      if st.type == "fs_end" then fsWin = fsWin + st.total end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  print(("=== %s (cost %.2fx), %d spins"):format(mode, cost, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg / cost * 100, 196 * sd / math.sqrt(n) / cost, sd))
  print(("  tumbles %.2f%% (ornaments %.2f%%)   free spins %.2f%%"):format(tumbleWin / n / cost * 100, orbBoost / n / cost * 100, fsWin / n / cost * 100))
  print(("hit frequency    %.2f%%   free spins 1 in %s (avg %.1fx)   max %.1fx  capped %d"):format(hits / n * 100,
    trig > 0 and math.floor(n / trig) or "-", trig > 0 and fsWin / trig or 0, maxX, capped))
end

for _, bm in ipairs({ "buy", "super" }) do
  local n = bm == "super" and math.max(1, math.floor(BUYS / 2)) or BUYS
  if BUYS > 0 then
    local total, sumSq, maxX, spins = 0, 0, 0, 0
    for _ = 1, n do
      local res = G.Spin(rng, nil, nil, bm)
      total = total + res.totalX
      sumSq = sumSq + res.totalX ^ 2
      if res.totalX > maxX then maxX = res.totalX end
      for s = 1, #res.steps do if res.steps[s].type == "fs_end" then spins = spins + res.steps[s].spins end end
    end
    local avg = total / n
    local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
    print(("%-16s avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx   avg %.1f spins"):format(bm == "super" and "super buy" or "bonus buy",
      avg, 1.96 * sd / math.sqrt(n), G.BuyCost(bm), avg / G.BuyCost(bm) * 100, maxX, spins / n))
  end
end
