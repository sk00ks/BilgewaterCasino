-- Monte Carlo RTP check for BootyEngine.lua.
-- node run.js sim_booty.lua [spins] [seed] [buys] [modes] [KEY=VALUE ...]
--   modes: comma list of modes to run as buys/feature spins (default: all), or "none"
--   w[3]=5 sets one weight, hotBase=0.03 sets one value
--   spins 0 and modes "fit" estimates what an Extra Spin is worth on boards that bonus
--   rounds leave behind, against the price G.ExtraCost gives
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "BootyEngine.lua"))("GallywixEmporium", ns)
local G = ns.BootyEngine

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
local MODES = ARGS[4] or "all"
for a = 5, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
  local k3, f, v3 = ARGS[a]:match("^([%w_]+)%.([%w_]+)=([%d%.]+)$")
  if k3 then G.Tune[k3][f] = tonumber(v3) end
end

if N > 0 then
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local baseWin, bonusWin, nShore, nWreck, respins, bombs = 0, 0, 0, 0, 0, 0
  for _ = 1, N do
    local res = G.Spin(rng, {}, false, "base")
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    for _, st in ipairs(res.steps) do
      if st.type == "spin_end" and not st.fs then baseWin = baseWin + st.win end
      if st.type == "fs_end" then
        bonusWin = bonusWin + st.total
        if st.feature == "shore" then nShore = nShore + 1 else nWreck = nWreck + 1 end
      end
      if st.type == "respin" then respins = respins + 1 end
      if st.type == "bombs" then bombs = bombs + 1 end
    end
  end
  local avg = total / N
  local sd = math.sqrt(math.max(0, sumSq / N - avg * avg))
  print(("=== base, %d spins"):format(N))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg * 100, 196 * sd / math.sqrt(N), sd))
  print(("  base %.2f%%   bonus %.2f%%"):format(baseWin / N * 100, bonusWin / N * 100))
  print(("hit frequency    %.2f%%   max %.1fx  capped %d"):format(hits / N * 100, maxX, capped))
  local nb = nShore + nWreck
  print(("  bonus 1 in %s  (shore leave 1 in %s, shipwrecked 1 in %s)  avg %.1fx"):format(nb > 0 and math.floor(N / nb) or "-",
    nShore > 0 and math.floor(N / nShore) or "-", nWreck > 0 and math.floor(N / nWreck) or "-", nb > 0 and bonusWin / nb or 0))
  print(("  respins %.3f a spin, bombs 1 in %s"):format(respins / N, bombs > 0 and math.floor(N / bombs) or "-"))
  print(("RAW base %d %.6f %.6f %d %d %.6f %.6f %d"):format(N, total, sumSq, hits, nb, bonusWin, baseWin, nWreck))
end

if MODES == "natural" then
  -- only the bonus rounds the base game triggers: what they pay (x bet)
  local want, got, t, sq, spins = tonumber(ARGS[3]) or 100, 0, 0, 0, 0
  while got < want do
    local res = G.Spin(rng, {}, false, "base")
    spins = spins + 1
    for _, st in ipairs(res.steps) do
      if st.type == "fs_end" then
        got = got + 1
        t, sq = t + st.total, sq + st.total ^ 2
      end
    end
  end
  print(("RAW natural %d %.6f %.6f %d 1"):format(got, t, sq, spins))
  return
end

if MODES == "fit" then
  -- boards left by bonus rounds: what one more spin pays on them, against the price
  local rows = {}
  local SAMPLES = tonumber(ARGS[3]) or 200
  local PER = 400
  local sumEv, sumCost = 0, 0
  for i = 1, SAMPLES do
    local res = G.Spin(rng, {}, false, i % 3 == 0 and "wreck" or "shore")
    local ex = res.levels.extra
    if ex then
      local t = 0
      for _ = 1, PER do
        local r2 = G.Spin(rng, { extra = ex }, false, "extra")
        t = t + r2.totalX
      end
      local ev = t / PER
      local sum, hot = 0, 0
      for _, p in ipairs(G.POSITIONS) do
        sum = sum + ex.m[p[1]][p[2]] - 1
        if ex.hot[p[1]][p[2]] then hot = hot + 1 end
      end
      rows[#rows + 1] = { avg = sum / #G.POSITIONS, hot = hot, ev = ev, cost = ex.cost, load = G.BoardLoad(ex) }
      sumEv, sumCost = sumEv + ev, sumCost + ex.cost
    end
  end
  table.sort(rows, function(a, b) return a.avg < b.avg end)
  for i = 1, #rows, math.max(1, math.floor(#rows / 25)) do
    local r = rows[i]
    print(("avg +%.2f  hot %2d   worth %7.2fx   price %7.1fx   rtp %.0f%%"):format(r.avg, r.hot, r.ev, r.cost, r.ev / r.cost * 100))
  end
  print(("overall: worth %.2fx a spin on average, priced %.2fx -> RTP %.2f%%"):format(sumEv / #rows, sumCost / #rows, sumEv / sumCost * 100))
  -- least squares on logs: worth = A * load ^ B
  local n, sx, sy, sxx, sxy = 0, 0, 0, 0, 0
  for _, r in ipairs(rows) do
    if r.ev > 0 then
      local x, y = math.log(r.load), math.log(r.ev)
      n, sx, sy, sxx, sxy = n + 1, sx + x, sy + y, sxx + x * x, sxy + x * y
    end
  end
  local Bf = (n * sxy - sx * sy) / (n * sxx - sx * sx)
  local Af = math.exp((sy - Bf * sx) / n)
  -- the log fit aims at the median; scale A so the fitted prices return what the boards are worth
  local fitSum = 0
  for _, r in ipairs(rows) do fitSum = fitSum + Af * r.load ^ Bf end
  Af = Af * sumEv / fitSum
  print(("fit: extraA = %.6g  extraB = %.4f"):format(Af, Bf))
  return
end

if BUYS > 0 and MODES ~= "none" then
  local list = {}
  if MODES == "all" then
    for _, m in ipairs(G.MODE_ORDER) do if m ~= "base" then list[#list + 1] = m end end
  else
    for m in MODES:gmatch("[^,]+") do list[#list + 1] = m end
  end
  for _, mode in ipairs(list) do
    local t, sq, mx, hits = 0, 0, 0, 0
    for _ = 1, BUYS do
      local res = G.Spin(rng, {}, false, mode)
      t = t + res.totalX
      sq = sq + res.totalX ^ 2
      if res.totalX > mx then mx = res.totalX end
      if res.feature then hits = hits + 1 end
    end
    local a = t / BUYS
    local d = math.sqrt(math.max(0, sq / BUYS - a * a))
    local cost = G.BuyCost(mode)
    print(("RAW %s %d %.6f %.6f %d %g"):format(mode, BUYS, t, sq, hits, cost))
    print(("%-8s avg %8.2fx (+/- %.2f) -> RTP at %gx: %.2f%% (+/- %.2f)  max %.1fx  bonus 1 in %s"):format(mode, a, 1.96 * d / math.sqrt(BUYS), cost,
      a / cost * 100, 196 * d / math.sqrt(BUYS) / cost, mx, hits > 0 and ("%.0f"):format(BUYS / hits) or "-"))
  end
end
