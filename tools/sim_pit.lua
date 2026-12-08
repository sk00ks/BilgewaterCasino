-- Gadgetzan Deathroll simulator: is every seat's chance fair, how long do rounds run,
-- and what does each player get back (100% of stakes less the house's rake)?
--   node run.js sim_pit.lua [rounds per setting]
-- There is no house edge to tune: the pot is the players' stakes. What matters is that no
-- seat (first to sit, last to sit, the opener) has an edge. Expected: each of n seats wins
-- Last Man about 1/n of the time and is Sudden Death's loser about 1/n of the time.
local ns = {}
local function load(f) assert(loadfile("../BilgewaterCasino/" .. f))("BilgewaterCasino", ns) end
load("Libs/sha256.lua")
ns.RegisterGame = function() end
load("Fair.lua")
load("PitEngine.lua")
local G, F = ns.PitEngine, ns.Fair
local N = tonumber(ARGS and ARGS[1]) or 400

local worst = 0
for _, mode in ipairs({ "last", "sudden" }) do
  for _, start in ipairs({ 100, 1000 }) do
    for _, n in ipairs({ 2, 3, 5, 8 }) do
      local hits, opens, rolls = {}, {}, 0
      for i = 1, n do hits[i], opens[i] = 0, 0 end
      for k = 1, N do
        local rid = ("%s-%d-%d-%d"):format(mode, start, n, k)
        local res = G.Play(F.Stream(G.Seed(rid, { tostring(k) }), rid, 1), n, mode, start)
        rolls = rolls + res.rolls
        opens[res.opener] = opens[res.opener] + 1
        for i = 1, n do
          if (mode == "last" and res.winners[i]) or (mode == "sudden" and res.losers[i]) then hits[i] = hits[i] + 1 end
        end
      end
      local line, sd = {}, math.sqrt(N * (1 / n) * (1 - 1 / n))
      for i = 1, n do
        local z = (hits[i] - N / n) / sd
        worst = math.max(worst, math.abs(z))
        line[#line + 1] = ("%.1f%%"):format(100 * hits[i] / N)
      end
      print(("%-6s from %-5d %d seats: %s by seat (fair %.1f%%), %.1f rolls a round"):format(mode, start, n,
        table.concat(line, " "), 100 / n, rolls / N))
    end
  end
end
for _, rake in ipairs({ 0, 1, 2, 3 }) do
  local pay, cut, pot = G.Settle(10000, 4, { winners = { [1] = true } }, rake)
  print(("rake %d%%: 4 x 1g pot, winner takes %s, house %s -> players get back %.1f%% of what they stake"):format(rake,
    pay[1], cut, 100 * (pot - cut) / pot))
end
print(("largest seat deviation: %.2f standard deviations (above ~4 would mean a seat has an edge)"):format(worst))
assert(worst < 4.5, "a seat has an edge")
print("sim_pit PASSED")
