-- Monte Carlo RTP check for WantedEngine.lua.
-- node run.js sim_wanted.lua [spins] [seed] [buys] [KEY=VALUE ...]
--   w[3]=5 sets one weight, bonus.heist=0.05 sets one bonus chance
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "WantedEngine.lua"))("BilgewaterCasino", ns)
local G = ns.WantedEngine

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
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
  local k3, f, v3 = ARGS[a]:match("^([%w_]+)%.([%w_]+)=([%d%.]+)$")
  if k3 then G.Tune[k3][f] = tonumber(v3) end
end

local n = N
local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
local lineWin, vsBoost, vsHits = 0, 0, 0
local feat = { heist = { n = 0, x = 0 }, duel = { n = 0, x = 0 }, dead = { n = 0, x = 0 } }
for _ = 1, n do
  local res = G.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
  if res.capped then capped = capped + 1 end
  local inFs = false
  for s = 1, #res.steps do
    local st = res.steps[s]
    if st.type == "fs_start" then inFs = true end
    if not inFs and st.type == "wins" then
      lineWin = lineWin + st.win
      for _, w in ipairs(st.wins) do vsBoost = vsBoost + w.x - w.base end
    end
    if not inFs and st.type == "expand" then vsHits = vsHits + 1 end
    if st.type == "fs_end" then feat[st.feature].n = feat[st.feature].n + 1 feat[st.feature].x = feat[st.feature].x + st.total end
  end
end
local avg = total / n
local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
print(("=== base, %d spins"):format(n))
print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg * 100, 196 * sd / math.sqrt(n), sd))
print(("  lines %.2f%% (duel reels %.2f%%, 1 in %s)   heist %.2f%%  duel %.2f%%  dead %.2f%%"):format(lineWin / n * 100, vsBoost / n * 100,
  vsHits > 0 and math.floor(n / vsHits) or "-", feat.heist.x / n * 100, feat.duel.x / n * 100, feat.dead.x / n * 100))
print(("hit frequency    %.2f%%   max %.1fx  capped %d"):format(hits / n * 100, maxX, capped))
for _, k in ipairs({ "heist", "duel", "dead" }) do
  local f = feat[k]
  print(("  %-6s 1 in %s  avg %.1fx"):format(k, f.n > 0 and math.floor(n / f.n) or "-", f.n > 0 and f.x / f.n or 0))
end

if BUYS > 0 then
  for _, mode in ipairs({ "heist", "duel", "dead" }) do
    local t, sq, mx = 0, 0, 0
    for _ = 1, BUYS do
      local res = G.Spin(rng, nil, nil, mode)
      t = t + res.totalX
      sq = sq + res.totalX ^ 2
      if res.totalX > mx then mx = res.totalX end
    end
    local a = t / BUYS
    local d = math.sqrt(math.max(0, sq / BUYS - a * a))
    print(("buy %-6s avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx"):format(mode, a, 1.96 * d / math.sqrt(BUYS), G.BuyCost(mode),
      a / G.BuyCost(mode) * 100, mx))
  end
end
