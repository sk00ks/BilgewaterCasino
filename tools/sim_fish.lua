-- Monte Carlo RTP check for FishEngine.lua, every mode.
-- node run.js sim_fish.lua [spins] [seed] [modes] [KEY=VALUE ...]
--   modes: comma list (default base,lure,pearl,epic,shallows,tide)
--   spins for paid modes are scaled down by cost (min 300)
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "FishEngine.lua"))("BilgewaterCasino", ns)
local G = ns.FishEngine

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
local modes = {}
for m in (ARGS[3] or "base,lure,pearl,epic,shallows,tide"):gmatch("[^,]+") do modes[#modes + 1] = m end
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
end

for _, mode in ipairs(modes) do
  local cost = G.BuyCost(mode)
  local n = cost == 1 and N or math.max(300, math.floor(N / cost * (cost >= 50 and 8 or 1)))
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local clusterWin, revealWin, bonusWin, reveals, pearls, epics = 0, 0, 0, 0, 0, 0
  local trig = { shallows = 0, tide = 0, depths = 0 }
  local bsum = { shallows = 0, tide = 0, depths = 0 }
  local spinsSum, levelSum = 0, 0
  local buckets = { 1, 10, 100, 1000, 5000, 15000 }
  local bh = {}
  for i = 1, #buckets do bh[i] = 0 end
  for _ = 1, n do
    local res = G.Spin(rng, nil, nil, mode)
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    for b = 1, #buckets do if x >= buckets[b] * cost then bh[b] = bh[b] + 1 end end
    local inBonus = false
    local lastLevel = 0
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "bonus_start" then inBonus = true trig[st.kind] = trig[st.kind] + 1 end
      if st.type == "drop" and st.pearl and not inBonus then pearls = pearls + 1 if st.pearl.epic then epics = epics + 1 end end
      if not inBonus then
        if st.type == "cascade" then clusterWin = clusterWin + st.win end
        if st.type == "reveal" then revealWin = revealWin + st.total reveals = reveals + 1 end
      end
      if st.type == "fs_after" then lastLevel = st.level end
      if st.type == "bonus_end" then
        bonusWin = bonusWin + st.total
        bsum[st.kind] = bsum[st.kind] + st.total
        spinsSum = spinsSum + st.spins
        levelSum = levelSum + lastLevel
      end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  local nb = trig.shallows + trig.tide + trig.depths
  print(("=== %s (cost %dx), %d spins"):format(mode, cost, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)   sd %.1f (per unit cost %.2f)"):format(avg / cost * 100,
    196 * sd / math.sqrt(n) / cost, sd, sd / cost))
  if not G.MODES[mode].buy then
    print(("  clusters %.2f%%   golden reveals %.2f%%   bonuses %.2f%%"):format(clusterWin / n / cost * 100,
      revealWin / n / cost * 100, bonusWin / n / cost * 100))
    print(("hit frequency    %.2f%%   pearls 1 in %.1f (epic 1 in %s), reveals paying 1 in %.1f"):format(hits / n * 100,
      pearls > 0 and n / pearls or 0, epics > 0 and tostring(math.floor(n / epics)) or "-", reveals > 0 and n / reveals or 0))
  end
  for _, k in ipairs({ "shallows", "tide", "depths" }) do
    if trig[k] > 0 then
      print(("  %-9s 1 in %-7d avg %.1fx"):format(k, math.floor(n / trig[k]), bsum[k] / trig[k]))
    end
  end
  if nb > 0 then print(("  bonus avg %.1f spins, ends at meter level %.2f"):format(spinsSum / nb, levelSum / nb)) end
  print(("max %.1fx  capped %d"):format(maxX, capped))
  local parts = {}
  for b = 1, #buckets do parts[#parts + 1] = (">=%dx: 1 in %s"):format(buckets[b], bh[b] > 0 and tostring(math.floor(n / bh[b])) or "-") end
  print("  (wins vs cost) " .. table.concat(parts, "  "))
end
