-- Fast check of the Plague Crew bonus kinds: node run.js sim_crew_bonus.lua [n] [k=v | t.k=v ...]
local ns = { RegisterGame = function() end }
assert(loadfile("../BilgewaterCasino/CrewEngine.lua"))("BilgewaterCasino", ns)
local G = ns.CrewEngine
local N = tonumber(ARGS[1]) or 20000
for a = 3, #ARGS do
  local t, k, v = ARGS[a]:match("^(%w+)%.(%w+)=([%d%.]+)$")
  if t then G.Tune[t][k] = tonumber(v) else
    local k2, v2 = ARGS[a]:match("^([%w_]+)=([%d%.]+)$")
    if k2 then G.Tune[k2] = tonumber(v2) end
  end
end
local x = tonumber(ARGS[2]) or 777
local function rng() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end
local T = G.Tune
local cfgs = {
  { "bonus", 100, 1, function() return G.PlayBonus(rng, 1, nil, nil, T.bonusLand["1"]) end },
  { "super", 250, 1, function() return G.PlayBonus(rng, 1, 7, nil, T.bonusLand["2"]) end },
  { "best", 200, 3, function() return G.PlayBonus(rng, 1, nil, nil, T.bonusLand.best1) end },
  { "best2", 500, 3, function() return G.PlayBonus(rng, 1, 7, nil, T.bonusLand.best2) end },
  { "epic5", 0, 1, function() return G.PlayBonus(rng, 0, 5, 1, T.land) end },
  { "epic15", 200, 1, function() return G.PlayBonus(rng, 0, 15, 1, T.epicLand) end },
}
for _, cfg in ipairs(cfgs) do
  local sum, sq, mx, spins = 0, 0, 0, 0
  for _ = 1, N do
    local top = 0
    for _ = 1, cfg[3] do
      local p, s = cfg[4]()
      spins = spins + #s
      if p > top then top = p end
    end
    sum = sum + top sq = sq + top * top
    if top > mx then mx = top end
  end
  local avg = sum / N
  local sd = math.sqrt(math.max(0, sq / N - avg * avg))
  print(("%-7s avg %8.1fx (+/- %5.1f)  %s  max %8.1f  spins %.1f"):format(cfg[1], avg, 1.96 * sd / math.sqrt(N),
    cfg[2] > 0 and ("RTP %.1f%%"):format(avg / cfg[2] * 100) or "         ", mx, spins / N / cfg[3]))
end
