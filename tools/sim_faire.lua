-- Monte Carlo RTP check for FaireEngine.lua (Faire Sweets).
-- node run.js sim_faire.lua [spins] [seed] [buys] [KEY=VALUE ...]   (w[3]=5 sets one weight)
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "FaireEngine.lua"))("BilgewaterCasino", ns)
local G = ns.FaireEngine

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
local MODES = { "base", "ante" }
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
  if k then G.Tune[k] = tonumber(v) end
  local k2, i, v2 = ARGS[a]:match("^([%w_]+)%[(%d+)%]=([%d%.]+)$")
  if k2 then G.Tune[k2][tonumber(i)] = tonumber(v2) end
  if ARGS[a] == "baseonly" then MODES = { "base" } end
end

for _, mode in ipairs(MODES) do
  local n = mode == "base" and N or math.floor(N / 2)
  local cost = G.BuyCost(mode)
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local tumbleWin, scatPay, fsWin, trig = 0, 0, 0, 0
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
      if st.type == "fs_start" then inFs = true trig = trig + 1 end
      if not inFs and st.type == "tumble" then tumbleWin = tumbleWin + st.win end
      if st.type == "spin_end" and not st.fs then scatPay = scatPay + (st.scatPay or 0) end
      if st.type == "fs_end" then fsWin = fsWin + st.total end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  print(("=== %s (cost %.2fx), %d spins"):format(mode, cost, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg / cost * 100, 196 * sd / math.sqrt(n) / cost, sd))
  print(("  tumbles %.2f%%   balloon pays %.2f%%   free spins %.2f%%"):format(tumbleWin / n / cost * 100, scatPay / n / cost * 100, fsWin / n / cost * 100))
  print(("hit frequency    %.2f%%   free spins 1 in %s (avg %.1fx)   max %.1fx  capped %d"):format(hits / n * 100,
    trig > 0 and math.floor(n / trig) or "-", trig > 0 and fsWin / trig or 0, maxX, capped))
end

for _, mode in ipairs({ "buy", "super" }) do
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
    print(("%-6s buy       avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx  capped %d  avg %.1f spins"):format(
      mode, avg, 1.96 * sd / math.sqrt(nb), G.BuyCost(mode), avg / G.BuyCost(mode) * 100, maxX, cap, spins / nb))
  end
end
