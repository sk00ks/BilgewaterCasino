-- Monte Carlo RTP check for AnubisEngine.lua (Hand of the Anubisath).
-- node run.js sim_anubis.lua [spins] [seed] [buys] [only=base,buy,buy2] [k=v]
local ns = { RegisterGame = function() end }
assert(loadfile("../GallywixEmporium/AnubisEngine.lua"))("GallywixEmporium", ns)
local G = ns.AnubisEngine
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
local MODES, BUYMODES = { "base" }, { "buy", "buy2" }
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) if k == "orbCap" then G.ORB_CAP = tonumber(v) end end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
  local k3, list = ARGS[a]:match("^([%w_]+)=([%d%.]+,[%d%.,]+)$")
  if k3 then local t = {} for x in list:gmatch("[%d%.]+") do t[#t + 1] = tonumber(x) end G.Tune[k3] = t end
  local only = ARGS[a]:match("^only=(.+)$")
  if only then
    MODES, BUYMODES = {}, {}
    for m in only:gmatch("[%w]+") do
      if G.MODES[m].buy then BUYMODES[#BUYMODES + 1] = m else MODES[#MODES + 1] = m end
    end
  end
end
for _, mode in ipairs(MODES) do
  local n = N
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local clWin, uw, jd, nu, nj = 0, 0, 0, 0, 0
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
      if st.type == "fs_start" then inFs = true nu = nu + 1 end
      if not inFs and st.type == "cascade" then clWin = clWin + st.win end
      if st.type == "fs_end" then uw = uw + st.total end
      if st.type == "judgment" then jd = jd + st.pay nj = nj + 1 end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  print(("=== %s, %d spins"):format(mode, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg * 100, 196 * sd / math.sqrt(n), sd))
  print(("  clusters %.2f%%   underworld %.2f%% (1 in %s, avg %.1fx)   judgment %.2f%% (1 in %s, avg %.1fx)"):format(clWin / n * 100,
    uw / n * 100, nu > 0 and math.floor(n / nu) or "-", nu > 0 and uw / nu or 0, jd / n * 100, nj > 0 and math.floor(n / nj) or "-", nj > 0 and jd / nj or 0))
  print(("hit frequency    %.2f%%   max %.1fx  capped %d"):format(hits / n * 100, maxX, capped))
end
for _, mode in ipairs(BUYMODES) do
  local nb = BUYS
  local total, sumSq, maxX, cap, spins = 0, 0, 0, 0, 0
  for _ = 1, nb do
    local res = G.Spin(rng, nil, nil, mode)
    total = total + res.totalX
    sumSq = sumSq + res.totalX ^ 2
    if res.totalX > maxX then maxX = res.totalX end
    if res.capped then cap = cap + 1 end
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "fs_end" then spins = spins + st.spins end
      if st.type == "judgment" then spins = spins + #st.spins end
    end
  end
  local avg = total / nb
  local sd = math.sqrt(math.max(0, sumSq / nb - avg * avg))
  print(("%-5s buy       avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx  capped %d  avg %.1f spins"):format(
    mode, avg, 1.96 * sd / math.sqrt(nb), G.BuyCost(mode), avg / G.BuyCost(mode) * 100, maxX, cap, spins / nb))
end
