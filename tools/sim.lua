-- Monte Carlo RTP check for Engine.lua.  node run.js sim.lua [spins] [seed]
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "Libs/sha256.lua"))("BilgewaterCasino", ns)
assert(loadfile(root .. "Fair.lua"))("BilgewaterCasino", ns)
assert(loadfile(root .. "Engine.lua"))("BilgewaterCasino", ns)
local E = ns.Engine

local N = tonumber(ARGS[1]) or 200000
-- MRG32k3a (L'Ecuyer). fengari's math.random shows correlated draws, so don't use it.
local m1, m2 = 4294967087, 4294944443
local s10, s11, s12 = 12345, 12345, tonumber(ARGS[2]) or 12345
local s20, s21, s22 = 12345, 12345, 12345
local floor = math.floor
local function rng()
  local p1 = (1403580 * s11 - 810728 * s10) % m1
  s10, s11, s12 = s11, s12, p1
  local p2 = (527612 * s22 - 1370589 * s20) % m2
  s20, s21, s22 = s21, s22, p2
  local z = (p1 - p2) % m1
  return z / m1
end
-- Tuning overrides from the command line: KEY=VALUE (e.g. bunFill=0.03 payScale=1.1)
for a = 3, #ARGS do
  local k, v = ARGS[a]:match("^(%w+)=([%d%.]+)$")
  if k then E.Tune[k] = tonumber(v) end
end

local total, hits = 0, 0
local base, snhWin, wheelWin = 0, 0, 0
local trig, superTrig, wheels, capped, maxX = 0, 0, 0, 0, 0
local grands, majors, expands, mysteries = 0, 0, 0, 0
local fSpins, fCols, fMaxSpins, fLong = 0, 0, 0, 0
local curSpins = 0
local byCombo, comboWin = {}, {}
for c = 1, 7 do byCombo[c], comboWin[c] = 0, 0 end
local buckets = { 1, 10, 50, 100, 500, 1000, 5000 }
local bucketHits = {}
for i = 1, #buckets do bucketHits[i] = 0 end
local sumSq = 0

local function comboId(c)
  for k = 1, 7 do
    local t = E.COMBOS[k]
    if (t.green or false) == (c.green or false) and (t.purple or false) == (c.purple or false) and (t.red or false) == (c.red or false) then return k end
  end
end

for i = 1, N do
  local res = E.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  for b = 1, #buckets do if x >= buckets[b] then bucketHits[b] = bucketHits[b] + 1 end end
  local combo
  for s = 1, #res.steps do
    local st = res.steps[s]
    if st.type == "spin" then
      base = base + st.win
      if #st.expanded > 0 then expands = expands + 1 end
      if st.mystery then mysteries = mysteries + 1 end
    elseif st.type == "trigger" then
      combo = comboId(st.colors)
      if st.super then superTrig = superTrig + 1 else trig = trig + 1 end
      byCombo[combo] = byCombo[combo] + 1
    elseif st.type == "snh_spin" then
      curSpins = curSpins + 1
    elseif st.type == "snh_collect" then
      fCols = fCols + 1
    elseif st.type == "snh_end" then
      fSpins = fSpins + curSpins
      if curSpins > fMaxSpins then fMaxSpins = curSpins end
      if curSpins >= 15 then fLong = fLong + 1 end
      curSpins = 0
      snhWin = snhWin + st.total
      comboWin[combo] = comboWin[combo] + st.total
      for g = 1, #st.grids do if st.grids[g].grand then grands = grands + 1 end end
      for g = 1, #st.grids do end
    elseif st.type == "wheel" then
      wheels = wheels + 1
      wheelWin = wheelWin + st.win
    end
  end
end

local mean = total / N
local sd = math.sqrt(sumSq / N - mean * mean)
local function pct(x) return ("%.2f%%"):format(100 * x / N) end
local function oneIn(c) return c > 0 and ("1 in %d"):format(math.floor(N / c + 0.5)) or "never" end

print(("spins            %d"):format(N))
print(("RTP              %.2f%%  (+/- %.2f%% at 95%%)"):format(mean * 100, 196 * sd / math.sqrt(N)))
print(("  base ways      %s"):format(pct(base)))
print(("  stack n heat   %s"):format(pct(snhWin)))
print(("  wheel jackpots %s"):format(pct(wheelWin)))
print(("hit frequency    %s"):format(pct(hits)))
print(("feature          %s   (super via wheel %s)"):format(oneIn(trig), oneIn(superTrig)))
print(("lantern wheel    %s"):format(oneIn(wheels)))
print(("wild nudges      %s   mystery stacks %s"):format(oneIn(expands), oneIn(mysteries)))
print(("grand jackpots   %s"):format(oneIn(grands)))
local names = { "Fuel", "Sauce", "Double", "Fuel+Sauce", "Fuel+Double", "Sauce+Double", "All 3" }
for c = 1, 7 do
  print(("  %-13s %-12s avg %.1fx"):format(names[c], oneIn(byCombo[c]), byCombo[c] > 0 and comboWin[c] / byCombo[c] or 0))
end
print(("avg feature win  %.1fx"):format((trig + superTrig) > 0 and snhWin / (trig + superTrig) or 0))
local nf = math.max(1, trig + superTrig)
print(("feature length   avg %.1f spins, longest %d, 15+ spins %.1f%%, columns cleared avg %.2f"):format(fSpins / nf, fMaxSpins, 100 * fLong / nf, fCols / nf))
print(("capped at 5000x  %d"):format(capped))
print(("max win          %.1fx"):format(maxX))
print(("volatility (SD)  %.1f"):format(sd))
for b = 1, #buckets do
  print(("  win >= %5dx   %s"):format(buckets[b], oneIn(bucketHits[b])))
end
