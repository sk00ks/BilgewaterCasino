-- RTP check for VaultEngine.lua: exact (every stop of every reel), then a spin check.
-- node run.js sim_vault.lua [spins] [seed] [KEY=VALUE ...]
-- keys: W S B3 B2 B1 A (symbols per strip), X (extra blank stops), with a reel number to set one reel: A1=4
local root = "../GallywixEmporium/"
local ns = { RegisterGame = function() end }
assert(loadfile(root .. "VaultEngine.lua"))("GallywixEmporium", ns)
local G = ns.VaultEngine

local N = tonumber(ARGS[1]) or 200000
local KEY = { X = "blanks", W = G.WILD, S = G.SEVEN, B3 = G.BAR3, B2 = G.BAR2, B1 = G.BAR1, A = G.APPLE }
local rebuild = false
for a = 3, #ARGS do
  local k, r, v = ARGS[a]:match("^(B%d)(%d?)=([%d%.]+)$")
  if not k then k, r, v = ARGS[a]:match("^(%a)(%d?)=([%d%.]+)$") end
  if k then
    local s = KEY[k]
    if s then
      for reel = 1, 3 do
        if r == "" or tonumber(r) == reel then G.Tune.strips[reel][s] = tonumber(v) end
      end
      rebuild = true
    end
  end
end
if rebuild then G.BuildStrips() end

-- exact: the line symbol is uniform over each strip's positions
local exact, hit, combos, three = 0, 0, 0, 0
local byKind = {}
local S1, S2, S3 = G.Strips[1], G.Strips[2], G.Strips[3]
for _, a in ipairs(S1) do
  for _, b in ipairs(S2) do
    for _, c in ipairs(S3) do
      combos = combos + 1
      local best = G.EvalLine({ a, b, c })
      if best then
        local x = math.min(best.x, G.MAX_WIN_X)
        exact = exact + x
        hit = hit + 1
        local key = best.kind .. ":" .. G.Symbols[best.sym].name .. (best.mult > 1 and (" x" .. best.mult) or "")
        byKind[key] = (byKind[key] or 0) + x
        if best.kind == "three" and best.sym == G.WILD then three = three + 1 end
      end
    end
  end
end
print(("=== Ironforge Vault, strips %d / %d / %d stops"):format(#S1, #S2, #S3))
print(("EXACT RTP        %.3f%%   hit frequency %.2f%%   3 Diamonds 1 in %d"):format(exact / combos * 100, hit / combos * 100,
  three > 0 and math.floor(combos / three) or 0))
local keys = {}
for k in pairs(byKind) do keys[#keys + 1] = k end
table.sort(keys, function(x, y) return byKind[x] > byKind[y] end)
for _, k in ipairs(keys) do print(("  %-34s %6.2f%%"):format(k, byKind[k] / combos * 100)) end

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
local total, hits, sumSq, maxX = 0, 0, 0, 0
for _ = 1, N do
  local res = G.Spin(rng)
  local x = res.totalX
  total = total + x
  sumSq = sumSq + x * x
  if x > 0 then hits = hits + 1 end
  if x > maxX then maxX = x end
end
local rtp = total / N
local sd = math.sqrt(sumSq / N - rtp * rtp)
print(("spun %d: RTP %.2f%% (+/- %.2f%%), hits %.2f%%, max %.0fx, sd %.1f"):format(N, rtp * 100, 196 * sd / math.sqrt(N), hits / N * 100, maxX, sd))
