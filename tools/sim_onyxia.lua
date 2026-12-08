-- Monte Carlo RTP check for OnyxiaEngine.lua.
-- node run.js sim_onyxia.lua [spins] [seed] [KEY=VALUE ...]
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "OnyxiaEngine.lua"))("GallywixEmporium", ns)
local G = ns.OnyxiaEngine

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
local rebuild = false
for a = 3, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) rebuild = true end
end
if rebuild then G.BuildStrips() end

local total, hits, base, sumSq, maxX, capped = 0, 0, 0, 0, 0, 0
local locks, lockX, fsLocks, fullN, fsN, fsX, fsSpins, fsLines = 0, 0, 0, 0, 0, 0, 0, 0
local jp = { MINI = 0, MINOR = 0, MAJOR = 0 }
local lockCount = 0
local buckets = { 1, 5, 20, 100, 500, 1000, 3000 }
local bh = {}
for i = 1, #buckets do bh[i] = 0 end
local inFs = false
for _ = 1, N do
  local res = G.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  for b = 1, #buckets do if x >= buckets[b] then bh[b] = bh[b] + 1 end end
  inFs = false
  for s = 1, #res.steps do
    local st = res.steps[s]
    if st.type == "spin" then
      base = base + st.win
    elseif st.type == "lock_start" then
      if st.reason == "fs" then fsLocks = fsLocks + 1 else locks = locks + 1 end
    elseif st.type == "lock_end" then
      if not inFs then lockX = lockX + st.total end
      lockCount = lockCount + st.count
      if st.full then fullN = fullN + 1 end
      for _, e in ipairs(st.list) do if e.jp then jp[e.jp] = jp[e.jp] + 1 end end
    elseif st.type == "fs_start" then
      fsN = fsN + 1
      inFs = true
    elseif st.type == "fs_spin" then
      fsLines = fsLines + st.win
    elseif st.type == "fs_end" then
      fsX = fsX + st.total
      fsSpins = fsSpins + st.spins
      inFs = false
    end
  end
end
local rtp = total / N
local sd = math.sqrt(sumSq / N - rtp * rtp)
print(("=== Onyxia's Hoard, %d spins"):format(N))
print(("RTP              %.2f%%  (+/- %.2f%% at 95%%)"):format(rtp * 100, 196 * sd / math.sqrt(N)))
print(("  base lines     %.2f%%"):format(base / N * 100))
print(("  Deep Breath    %.2f%%   1 in %d, avg %.1fx, avg %.1f fireballs"):format(lockX / N * 100,
  locks > 0 and math.floor(N / locks) or 0, locks > 0 and lockX / locks or 0, (locks + fsLocks) > 0 and lockCount / (locks + fsLocks) or 0))
print(("  More Whelps!   %.2f%%   1 in %d, avg %.1fx (lines %.1fx), avg %.1f games, Deep Breaths inside %d"):format(fsX / N * 100,
  fsN > 0 and math.floor(N / fsN) or 0, fsN > 0 and fsX / fsN or 0, fsN > 0 and fsLines / fsN or 0, fsN > 0 and fsSpins / fsN or 0, fsLocks))
print(("hit frequency    %.2f%%"):format(hits / N * 100))
print(("jackpots         MINI 1 in %d  MINOR 1 in %d  MAJOR 1 in %d  GRAND 1 in %d spins"):format(
  jp.MINI > 0 and math.floor(N / jp.MINI) or 0, jp.MINOR > 0 and math.floor(N / jp.MINOR) or 0,
  jp.MAJOR > 0 and math.floor(N / jp.MAJOR) or 0, fullN > 0 and math.floor(N / fullN) or 0))
print(("capped           %d   max win %.1fx"):format(capped, maxX))
for b = 1, #buckets do
  print(("  win >= %5dx   1 in %s"):format(buckets[b], bh[b] > 0 and tostring(math.floor(N / bh[b])) or "-"))
end
