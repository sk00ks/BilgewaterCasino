-- Monte Carlo RTP check for LunarEngine.lua.
-- node run.js sim_lunar.lua [spins] [seed] [KEY=VALUE ...]
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "LunarEngine.lua"))("GallywixEmporium", ns)
local G = ns.LunarEngine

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
local fsN, fsX, fsSpins, jpN, jpX, retr = 0, 0, 0, 0, 0, 0
local jpk = { 0, 0, 0, 0 }
for _ = 1, N do
  local res = G.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  for s = 1, #res.steps do
    local st = res.steps[s]
    if st.jackpot then jpN = jpN + 1 jpX = jpX + st.jpWin jpk[st.jackpot.prize] = jpk[st.jackpot.prize] + 1 end
    if st.type == "spin" then base = base + st.win
    elseif st.type == "fs_start" then fsN = fsN + 1
    elseif st.type == "fs_spin" then if st.retrigger > 0 then retr = retr + 1 end
    elseif st.type == "fs_end" then fsX = fsX + st.total fsSpins = fsSpins + st.spins end
  end
end
local rtp = total / N
local sd = math.sqrt(sumSq / N - rtp * rtp)
print(("=== Lunar Fortunes, %d spins"):format(N))
print(("RTP              %.2f%%  (+/- %.2f%% at 95%%)  sd %.1f"):format(rtp * 100, 196 * sd / math.sqrt(N), sd))
print(("  base ways      %.2f%%"):format(base / N * 100))
print(("  jackpots       %.2f%%  (1 in %.0f; mini %d minor %d major %d grand %d)"):format(jpX / N * 100, N / math.max(1, jpN), jpk[1], jpk[2], jpk[3], jpk[4]))
print(("  free spins     %.2f%%  (1 in %.0f, avg %.1fx, avg %.1f spins, retriggers %d)"):format(fsX / N * 100, N / math.max(1, fsN), fsX / math.max(1, fsN), fsSpins / math.max(1, fsN), retr))
print(("hit frequency    %.2f%%   max %.1fx  capped %d"):format(hits / N * 100, maxX, capped))
