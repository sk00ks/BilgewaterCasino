-- Monte Carlo RTP check for ArenaEngine.lua (Gurubashi Brawl).
-- node run.js sim_arena.lua [spins] [seed] [buys] [key=value ...] [only=base,hunt,...]
local root = "../BilgewaterCasino/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "ArenaEngine.lua"))("BilgewaterCasino", ns)
local G = ns.ArenaEngine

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
local MODES = { "base", "hunt", "haymaker", "charge" }
local BUYMODES = { "buy", "buy2" }
for a = 4, #ARGS do
  local k, v = ARGS[a]:match("^([%w_]+)=([%d%.,]+)$")
  if k then
    local t, sub = k:match("^(%a+)_(%w+)$")
    if v:find(",") then
      local list = {}
      for x in v:gmatch("[^,]+") do list[#list + 1] = tonumber(x) end
      G.Tune[k] = list
    elseif t and type(G.Tune[t]) == "table" then
      G.Tune[t][sub] = tonumber(v)
    else
      G.Tune[k] = tonumber(v)
    end
  end
  local only = ARGS[a]:match("^only=(.+)$")
  if only then
    MODES, BUYMODES = {}, {}
    for m in only:gmatch("[%w]+") do
      if G.MODES[m].buy then BUYMODES[#BUYMODES + 1] = m else MODES[#MODES + 1] = m end
    end
  end
end

for _, mode in ipairs(MODES) do
  local n = mode == "base" and N or math.floor(N / (mode == "charge" and 50 or mode == "haymaker" and 20 or 3))
  local cost = G.BuyCost(mode)
  local total, hits, sumSq, maxX, capped = 0, 0, 0, 0, 0
  local lineWin, bonusWin, jackpots, fired = 0, 0, 0, 0
  local trig, by, chestB = { 0, 0 }, { 0, 0 }, 0
  for _ = 1, n do
    local res = G.Spin(rng, nil, nil, mode)
    local x = res.totalX
    total = total + x
    sumSq = sumSq + x * x
    if x > 0 then hits = hits + 1 end
    if x > maxX then maxX = x end
    if res.capped then capped = capped + 1 end
    for s = 1, #res.steps do
      local st = res.steps[s]
      if st.type == "spin" then lineWin = lineWin + st.win fired = fired + #st.fired end
      if st.type == "chests" then jackpots = jackpots + 1 end
      if st.type == "bonus" then
        bonusWin = bonusWin + st.pay
        trig[st.bonus] = trig[st.bonus] + 1
        by[st.bonus] = by[st.bonus] + st.pay
        if st.chest then chestB = chestB + 1 end
      end
    end
  end
  local avg = total / n
  local sd = math.sqrt(math.max(0, sumSq / n - avg * avg))
  print(("=== %s (cost %.0fx), %d spins"):format(mode, cost, n))
  print(("RTP              %.2f%%  (+/- %.2f%%)  sd %.1f"):format(avg / cost * 100, 196 * sd / math.sqrt(n) / cost, sd))
  print(("  lines %.2f%%   bonus %.2f%%   3 chests %d (%.2f%%)   gauntlets fired/spin %.3f"):format(lineWin / n / cost * 100,
    bonusWin / n / cost * 100, jackpots, jackpots * G.MAX_WIN_X / n / cost * 100, fired / n))
  print(("hit frequency    %.2f%%   max %.1fx  capped %d   chest editions %d"):format(hits / n * 100, maxX, capped, chestB))
  for b = 1, 2 do
    print(("  %-12s 1 in %-8s avg %.1fx"):format(G.BONUS[b].name, trig[b] > 0 and math.floor(n / trig[b]) or "-", trig[b] > 0 and by[b] / trig[b] or 0))
  end
end

for _, mode in ipairs(BUYMODES) do
  local nb = BUYS
  local total, sumSq, maxX, cap, charges = 0, 0, 0, 0, 0
  for _ = 1, nb do
    local res = G.Spin(rng, nil, nil, mode)
    total = total + res.totalX
    sumSq = sumSq + res.totalX ^ 2
    if res.totalX > maxX then maxX = res.totalX end
    if res.capped then cap = cap + 1 end
    for _, st in ipairs(res.steps) do
      if st.type == "bonus" then for _, sp in ipairs(st.spins) do if sp.kind == "charge" then charges = charges + 1 end end end
    end
  end
  local avg = total / nb
  local sd = math.sqrt(math.max(0, sumSq / nb - avg * avg))
  print(("%-5s buy       avg %.1fx (+/- %.1f) -> RTP at %dx: %.2f%%   max %.1fx  capped %d   charges/bonus %.2f"):format(
    mode, avg, 1.96 * sd / math.sqrt(nb), G.BuyCost(mode), avg / G.BuyCost(mode) * 100, maxX, cap, charges / nb))
end
