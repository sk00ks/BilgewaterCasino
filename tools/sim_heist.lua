-- Monte Carlo RTP check for HeistEngine.lua (Golden Heist).
-- node run.js sim_heist.lua [spins] [seed] [buys] [KEY=VALUE ...] [baseonly]   (w[3]=5 sets one weight)
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "HeistEngine.lua"))("GallywixEmporium", ns)
local G = ns.HeistEngine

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
local MODES = { "base", "hunt", "prism" }
local BUYMODES = { "buy", "buy2" }
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
  if ARGS[a] == "baseonly" then MODES = { "base" } BUYMODES = {} end
  if ARGS[a] == "buyonly" then MODES = {} end
  local only = ARGS[a]:match("^only=(.+)$")
  if only then
    MODES, BUYMODES = {}, {}
    for m in only:gmatch("[%w]+") do
      if G.MODES[m].buy then BUYMODES[#BUYMODES + 1] = m else MODES[#MODES + 1] = m end
    end
  end
end

for _, mode in ipairs(MODES) do
  local n = mode == "base" and N or math.floor(N / (mode == "prism" and 5 or 4))
  local cost = G.BuyCost(mode)
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local clusterWin, shardWin, fsWin, trig, shards = 0, 0, 0, { 0, 0, 0 }, 0
  local fsBy = { 0, 0, 0 }
  for _ = 1, n do
    local res = G.Spin(rng, nil, nil, mode)
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    local inFs, b = false, nil
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "fs_start" then inFs = true b = st.bonus trig[b] = trig[b] + 1 end
      if not inFs and st.type == "cascade" then clusterWin = clusterWin + st.win end
      if not inFs and st.type == "shard" then shardWin = shardWin + st.pay shards = shards + 1 end
      if st.type == "fs_end" then fsWin = fsWin + st.total fsBy[b] = fsBy[b] + st.total end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  local nt = trig[1] + trig[2] + trig[3]
  print(("=== %s (cost %.0fx), %d spins"):format(mode, cost, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg / cost * 100, 196 * sd / math.sqrt(n) / cost, sd))
  print(("  clusters %.2f%%   shards %.2f%% (1 in %s)   heists %.2f%%"):format(clusterWin / n / cost * 100, shardWin / n / cost * 100,
    shards > 0 and math.floor(n / shards) or "-", fsWin / n / cost * 100))
  print(("hit frequency    %.2f%%   heists 1 in %s   max %.1fx  capped %d"):format(hits / n * 100, nt > 0 and math.floor(n / nt) or "-", maxX, capped))
  for b = 1, 3 do
    print(("  %-20s 1 in %-8s avg %.1fx"):format(G.BONUS[b].name, trig[b] > 0 and math.floor(n / trig[b]) or "-", trig[b] > 0 and fsBy[b] / trig[b] or 0))
  end
end

for _, mode in ipairs(BUYMODES) do
  local nb = mode == "buy" and BUYS or math.floor(BUYS / 2)
  if nb > 0 then
    local total, sumSq, maxX, spins, cap = 0, 0, 0, 0, 0
    for _ = 1, nb do
      local res = G.Spin(rng, nil, nil, mode)
      total = total + res.totalX
      sumSq = sumSq + res.totalX ^ 2
      if res.totalX > maxX then maxX = res.totalX end
      if res.capped then cap = cap + 1 end
      for s = 1, #res.steps do if res.steps[s].type == "fs_end" then spins = spins + res.steps[s].spins end end
    end
    local avg = total / nb
    local sd = math.sqrt(math.max(0, sumSq / nb - avg * avg))
    print(("%-5s buy       avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx  capped %d  avg %.1f spins"):format(
      mode, avg, 1.96 * sd / math.sqrt(nb), G.BuyCost(mode), avg / G.BuyCost(mode) * 100, maxX, cap, spins / nb))
  end
end
