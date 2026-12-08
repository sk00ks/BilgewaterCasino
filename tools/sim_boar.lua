-- Monte Carlo RTP check for BoarEngine.lua, for both bonus picks.
-- node run.js sim_boar.lua [spins] [seed] [buys] [KEY=VALUE ...]
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "BoarEngine.lua"))("BilgewaterCasino", ns)
local G = ns.BoarEngine

local N = tonumber(ARGS[1]) or 200000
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
local BUYS = tonumber(ARGS[3]) or 20000
local rebuild = false
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then
    if k == "LOCK_COST" then G.BUY_COSTS.lock = tonumber(v) elseif k == "FREE_COST" then G.BUY_COSTS.free = tonumber(v) else G.Tune[k] = tonumber(v) rebuild = true end
  end
end
if rebuild then G.BuildStrips() end

for _, pick in ipairs({ "lock", "free" }) do
  local total, hits, base, inst, bonus, trig, capped, maxX, sumSq = 0, 0, 0, 0, 0, 0, 0, 0, 0
  local wheels, fulls, fsSpins, shapesBig, golds, gemLocks, fsLocks = 0, 0, 0, 0, 0, 0, 0
  local buckets = { 1, 5, 20, 100, 500, 1000, 5000 }
  local bh = {}
  local rs, rn, cur = { gems = 0, idols = 0, fs = 0 }, { gems = 0, idols = 0, fs = 0 }, nil
  for i = 1, #buckets do bh[i] = 0 end
  for _ = 1, N do
    local res = G.Spin(rng, nil, nil, pick)
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    for b = 1, #buckets do if x >= buckets[b] then bh[b] = bh[b] + 1 end end
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "spin" then
        base = base + st.win
        inst = inst + st.instant
      elseif st.type == "pick" then
        trig = trig + 1
      elseif st.type == "lock_start" then
        if st.reason == "gems" then gemLocks = gemLocks + 1 elseif st.reason == "fs" then fsLocks = fsLocks + 1 end
        cur = st.reason rn[cur] = rn[cur] + 1
      elseif st.type == "lock_end" then
        bonus = bonus + st.total
        rs[cur] = rs[cur] + st.total
        if st.full then fulls = fulls + 1 end
        for i = 1, #st.shapes do if st.shapes[i].w > 1 then shapesBig = shapesBig + 1 end end
      elseif st.type == "wheel" then
        bonus = bonus + st.x
        rs[cur] = rs[cur] + st.x
        wheels = wheels + 1
      elseif st.type == "fs_end" then
        bonus = bonus + st.total
        fsSpins = fsSpins + st.spins
      end
    end
  end
  local rtp = total / N
  local sd = math.sqrt(sumSq / N - rtp * rtp)
  print(("=== pick %s, %d spins"):format(pick, N))
  print(("RTP              %.2f%%  (+/- %.2f%% at 95%%)"):format(rtp * 100, 196 * sd / math.sqrt(N)))
  print(("  base lines     %.2f%%"):format(base / N * 100))
  print(("  idol instant   %.2f%%"):format(inst / N * 100))
  print(("  bonus          %.2f%%"):format(bonus / N * 100))
  print(("hit frequency    %.2f%%"):format(hits / N * 100))
  print(("idol bonus       1 in %d   gem Hoard Lock 1 in %d   (all bonus wins avg %.1fx per trigger)"):format(trig > 0 and math.floor(N / trig) or 0,
    gemLocks > 0 and math.floor(N / gemLocks) or 0, (trig + gemLocks) > 0 and bonus / (trig + gemLocks) or 0))
  for _, k in ipairs({ "gems", "idols", "fs" }) do
    if rn[k] > 0 then print(("  lock from %-5s avg %.1fx over %d"):format(k, rs[k] / rn[k], rn[k])) end
  end
  if fsLocks > 0 then print(("  Hoard Locks inside free spins: %d"):format(fsLocks)) end
  if pick == "lock" then
    print(("  wheel 1 in %d bonuses, full screen 1 in %d bonuses, fused gems %.2f per bonus"):format(
      wheels > 0 and math.floor(trig / wheels) or 0, fulls > 0 and math.floor(trig / fulls) or 0, trig > 0 and shapesBig / trig or 0))
  else
    print(("  avg %.1f spins"):format(trig > 0 and fsSpins / trig or 0))
  end
  print(("capped           %d   max win %.1fx"):format(capped, maxX))
  for b = 1, #buckets do
    print(("  win >= %5dx   1 in %s"):format(buckets[b], bh[b] > 0 and tostring(math.floor(N / bh[b])) or "-"))
  end
  local bt, bmax, bsq = 0, 0, 0
  for _ = 1, BUYS do
    local res = G.Spin(rng, nil, true, pick)
    bt = bt + res.totalX
    bsq = bsq + res.totalX * res.totalX
    if res.totalX > bmax then bmax = res.totalX end
  end
  local avg = bt / BUYS
  local bsd = math.sqrt(bsq / BUYS - avg * avg)
  print(("bonus buy        avg %.1fx (+/- %.1f)  -> RTP at %dx: %.2f%%   max %.1fx"):format(
    avg, 1.96 * bsd / math.sqrt(BUYS), G.BuyCost(pick), avg / G.BuyCost(pick) * 100, bmax))
end
