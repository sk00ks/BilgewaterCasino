-- Monte Carlo RTP check for WolfEngine.lua (Wolf Run Eclipse rules).
-- The meters carry over from spin to spin, as they do at one bet size in play.
-- node run.js sim_wolf.lua [spins] [seed] [buys] [KEY=VALUE ...]
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "WolfEngine.lua"))("BilgewaterCasino", ns)
local G = ns.WolfEngine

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
    if k == "BUY_COST" then G.BUY_COST = tonumber(v) else G.Tune[k] = tonumber(v) rebuild = true end
  end
end
if rebuild then G.BuildStrips() end

local levels = G.NewLevels()
local total, hits, base, capped, maxX, sumSq = 0, 0, 0, 0, 0, 0
local feat = {} -- per feature: count, win, spins
local function F(k) feat[k] = feat[k] or { n = 0, win = 0, spins = 0 } return feat[k] end
local wheels, grands, retrig = 0, 0, 0
local meterSum = { mini = 0, minor = 0, major = 0, mega = 0 }
local buckets = { 1, 5, 20, 100, 500, 1000, 5000 }
local bh = {}
for i = 1, #buckets do bh[i] = 0 end
for _ = 1, N do
  local res = G.Spin(rng, levels)
  levels = res.levels
  for k, v in pairs(levels) do meterSum[k] = meterSum[k] + v end
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  for b = 1, #buckets do if x >= buckets[b] then bh[b] = bh[b] + 1 end end
  local cur
  for s = 1, #res.steps do
    local st = res.steps[s]
    if st.type == "spin" then
      base = base + st.win
    elseif st.type == "wheel" then
      wheels = wheels + 1
    elseif st.type == "grand" then
      grands = grands + 1
      F("GRAND").n = F("GRAND").n + 1
      F("GRAND").win = F("GRAND").win + st.win
    elseif st.type == "fs_start" then
      cur = F(st.meter or ("FS5_" .. (st.stacks or 0)))
      cur.n = cur.n + 1
    elseif st.type == "fs_spin" then
      if st.retrigger > 0 then retrig = retrig + 1 end
    elseif st.type == "fs_end" then
      cur.win = cur.win + st.total
      cur.spins = cur.spins + st.spins
    end
  end
end
local rtp = total / N
local sd = math.sqrt(sumSq / N - rtp * rtp)
print(("spins %d"):format(N))
print(("RTP              %.2f%%  (+/- %.2f%% at 95%%)   sd %.1f"):format(rtp * 100, 196 * sd / math.sqrt(N), sd))
print(("  base lines     %.2f%%"):format(base / N * 100))
print(("hit frequency    %.2f%%"):format(hits / N * 100))
print(("wheel            1 in %s   grands %d   retriggers %d"):format(wheels > 0 and math.floor(N / wheels) or "-", grands, retrig))
print(("avg meters       mini %.1f  minor %.1f  major %.1f  mega %.1f"):format(meterSum.mini / N, meterSum.minor / N, meterSum.major / N, meterSum.mega / N))
local order = { "mini", "minor", "major", "mega", "FS5_0", "FS5_1", "FS5_2", "FS5_3", "GRAND" }
for _, k in ipairs(order) do
  local f = feat[k]
  if f and f.n > 0 then
    print(("  %-6s 1 in %-7d avg %7.1fx  avg %5.1f spins   RTP share %.2f%%"):format(k, math.floor(N / f.n), f.win / f.n, f.spins / f.n, f.win / N * 100))
  end
end
print(("capped           %d   max win %.1fx"):format(capped, maxX))
for b = 1, #buckets do
  print(("  win >= %5dx   1 in %s"):format(buckets[b], bh[b] > 0 and tostring(math.floor(N / bh[b])) or "-"))
end

local bt, bmax, bsq = 0, 0, 0
for _ = 1, BUYS do
  local res = G.Spin(rng, levels, true)
  levels = res.levels
  bt = bt + res.totalX
  bsq = bsq + res.totalX * res.totalX
  if res.totalX > bmax then bmax = res.totalX end
end
local avg = bt / BUYS
local bsd = math.sqrt(bsq / BUYS - avg * avg)
print(("bonus buy        avg %.1fx (+/- %.1f)  -> RTP at %dx: %.2f%%   max %.1fx"):format(
  avg, 1.96 * bsd / math.sqrt(BUYS), G.BUY_COST, avg / G.BUY_COST * 100, bmax))
