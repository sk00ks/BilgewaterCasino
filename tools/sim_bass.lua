-- Monte Carlo RTP check for BassEngine.lua (Big Splash).
-- node run.js sim_bass.lua [spins] [seed] [buys] [KEY=VALUE ...]   (w[3]=5 sets one weight)
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "BassEngine.lua"))("BilgewaterCasino", ns)
local G = ns.BassEngine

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
local BUYS = tonumber(ARGS[3]) or 5000
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then if k == "BUY_COST" then G.BUY_COST = tonumber(v) else G.Tune[k] = tonumber(v) end end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
end

local total, hits, sumSq, maxX, capped, base, fsWin, trig, hooks, lvl, spinsT = 0, 0, 0, 0, 0, 0, 0, 0, 0, { 0, 0, 0, 0 }, 0
local buckets = { 1, 5, 20, 100, 500, 1000, 5000 }
local bh = {}
for i = 1, #buckets do bh[i] = 0 end
for _ = 1, N do
  local res = G.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  for b = 1, #buckets do if x >= buckets[b] then bh[b] = bh[b] + 1 end end
  for _, st in ipairs(res.steps) do
    if st.type == "spin" then base = base + st.win if st.hook then hooks = hooks + 1 end
    elseif st.type == "fs_start" then trig = trig + 1
    elseif st.type == "fs_end" then fsWin = fsWin + st.total lvl[st.level] = lvl[st.level] + 1 spinsT = spinsT + st.spins end
  end
end
local rtp = total / N
local sd = math.sqrt(sumSq / N - rtp * rtp)
print(("spins %d"):format(N))
print(("RTP              %.2f%%  (+/- %.2f%%)   sd %.1f"):format(rtp * 100, 196 * sd / math.sqrt(N), sd))
print(("  base lines     %.2f%%   free spins %.2f%%"):format(base / N * 100, fsWin / N * 100))
print(("hit frequency    %.2f%%"):format(hits / N * 100))
print(("free spins       1 in %d (hooks %d), avg %.1fx, avg %.1f spins, ended at level 1/2/3/4: %d/%d/%d/%d"):format(
  trig > 0 and math.floor(N / trig) or 0, hooks, trig > 0 and fsWin / trig or 0, trig > 0 and spinsT / trig or 0, lvl[1], lvl[2], lvl[3], lvl[4]))
print(("capped           %d   max win %.1fx"):format(capped, maxX))
for b = 1, #buckets do print(("  win >= %5dx   1 in %s"):format(buckets[b], bh[b] > 0 and tostring(math.floor(N / bh[b])) or "-")) end
local bt, bsq, bmax = 0, 0, 0
for _ = 1, BUYS do
  local res = G.Spin(rng, nil, true)
  bt = bt + res.totalX
  bsq = bsq + res.totalX ^ 2
  if res.totalX > bmax then bmax = res.totalX end
end
local avg = bt / BUYS
local bsd = math.sqrt(bsq / BUYS - avg * avg)
print(("bonus buy        avg %.1fx (+/- %.1f)  -> RTP at %dx: %.2f%%   max %.1fx"):format(avg, 1.96 * bsd / math.sqrt(BUYS), G.BUY_COST, avg / G.BUY_COST * 100, bmax))
