-- Steamwheedle Roulette: game math.
--
-- European roulette: one zero, 37 pockets, the standard layout and pays.
-- Up to 10 chips a spin, one per spot, placed before the spin (they're part of
-- the commitment). Each chip is one bet; the spin pays the sum:
--   straight up on a number (0-36)  pays 35 to 1 (36x back)
--   red / black, odd / even, 1-18 / 19-36  pay 1 to 1 (2x back)
--   a dozen or a column  pays 2 to 1 (3x back)
-- Zero loses every outside bet. Every bet returns 97.3% (36/37): the real game's
-- house edge, nothing hidden to tune.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.RouletteEngine = G
G.ID = "roulette"
G.NAME = "Steamwheedle Roulette"
ns.RegisterGame(G, {
  name = "Steamwheedle Roulette", by = "Gazlowe's",
  icon = { "Interface\\Icons\\INV_Misc_Coin_02", "Interface\\Icons\\INV_Gizmo_02", "Interface\\Icons\\INV_Misc_Coin_01" },
  blurb = "European roulette at a goblin table. One zero, the real layout and the real pays: a number pays 35 to 1, red or black even money, a dozen or a column 2 to 1.",
  tagline = "Single-zero roulette. Pick your spot, spin the wheel.",
  tags = { "table", "roulette", "wheel", "european", "single zero", "red", "black", "goblin", "steamwheedle", "classic" },
  rtp = "97.3%", volatility = "Your pick", maxWin = 36, color = { 0.9, 0.2, 0.2 }, modes = true, table = true,
})
G.MAX_WIN_X = 36

-- The European wheel, clockwise from zero.
G.WHEEL = { 0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26 }
G.RED = {}
for _, n in ipairs({ 1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36 }) do G.RED[n] = true end
function G.Color(n)
  if n == 0 then return "green" end
  return G.RED[n] and "red" or "black"
end

-- Outside bets: key -> label, total return x, does n win?
G.OUTSIDE = {
  red = { label = "Red", x = 2, win = function(n) return G.RED[n] == true end },
  black = { label = "Black", x = 2, win = function(n) return n > 0 and not G.RED[n] end },
  odd = { label = "Odd", x = 2, win = function(n) return n % 2 == 1 end },
  even = { label = "Even", x = 2, win = function(n) return n > 0 and n % 2 == 0 end },
  low = { label = "1 to 18", x = 2, win = function(n) return n >= 1 and n <= 18 end },
  high = { label = "19 to 36", x = 2, win = function(n) return n >= 19 end },
  d1 = { label = "1st 12", x = 3, win = function(n) return n >= 1 and n <= 12 end },
  d2 = { label = "2nd 12", x = 3, win = function(n) return n >= 13 and n <= 24 end },
  d3 = { label = "3rd 12", x = 3, win = function(n) return n >= 25 end },
  c1 = { label = "Column 1", x = 3, win = function(n) return n > 0 and n % 3 == 1 end },
  c2 = { label = "Column 2", x = 3, win = function(n) return n > 0 and n % 3 == 2 end },
  c3 = { label = "Column 3", x = 3, win = function(n) return n > 0 and n % 3 == 0 end },
}
G.OUTSIDE_ORDER = { "red", "black", "odd", "even", "low", "high", "d1", "d2", "d3", "c1", "c2", "c3" }

G.MAX_CHIPS = 10
-- One spot: "red" ... "c3", or "n0" ... "n36" (nil if it isn't one).
function G.CleanSpot(key)
  key = tostring(key or "")
  if G.OUTSIDE[key] then return key end
  local n = tonumber(key:match("^n(%d%d?)$"))
  if n and n >= 0 and n <= 36 then return "n" .. n end
end
-- Where the chips are, in a fixed order: up to MAX_CHIPS spots, comma separated
-- ("red,n17,d2"). Repeats are dropped; nothing valid means one chip on red.
local ORDER = {}
for i, k in ipairs(G.OUTSIDE_ORDER) do ORDER[k] = i end
for n = 0, 36 do ORDER["n" .. n] = 100 + n end
function G.Spots(opt)
  local list, seen = {}, {}
  for part in tostring(opt or ""):gmatch("[^,]+") do
    local k = G.CleanSpot(part)
    if k and not seen[k] then
      seen[k] = true
      list[#list + 1] = k
    end
  end
  table.sort(list, function(a, b) return ORDER[a] < ORDER[b] end)
  while #list > G.MAX_CHIPS do table.remove(list) end
  if #list == 0 then list[1] = "red" end
  return list
end
function G.CleanMode(opt) return table.concat(G.Spots(opt), ",") end
-- Every chip costs one bet.
function G.BuyCost(opt) return #G.Spots(opt) end

function G.BetLabel(bet)
  local o = G.OUTSIDE[bet]
  if o then return o.label end
  return "Number " .. (bet:match("^n(%d+)$") or "?")
end

-- Total return (x the bet) for a bet when the ball lands on n.
function G.Pays(bet, n)
  local o = G.OUTSIDE[bet]
  if o then return o.win(n) and o.x or 0 end
  local k = tonumber(bet:match("^n(%d+)$"))
  return k == n and 36 or 0
end
function G.BetX(bet)
  local o = G.OUTSIDE[bet]
  return o and o.x or 36
end

-- The most these chips can pay on one number, x the bet per chip. The house
-- sizes the per-chip bet so this never tops a single chip's 36x at its max bet.
function G.MaxWinX(opt)
  local spots, best = G.Spots(opt), 0
  for n = 0, 36 do
    local t = 0
    for _, k in ipairs(spots) do t = t + G.Pays(k, n) end
    if t > best then best = t end
  end
  return best
end

function G.NewLevels() return {} end

function G.Spin(rng, _, _, opt)
  local spots = G.Spots(opt)
  local pocket = floor(rng() * #G.WHEEL) + 1
  local n = G.WHEEL[pocket]
  local x, wins = 0, {}
  for _, k in ipairs(spots) do
    local p = G.Pays(k, n)
    if p > 0 then wins[#wins + 1] = { bet = k, x = p } end
    x = x + p
  end
  -- bet: the chips as one string; wins: each winning chip and what it pays
  local steps = {
    { type = "spin", pocket = pocket, n = n, color = G.Color(n), bet = table.concat(spots, ","), spots = spots, wins = wins, win = x },
    { type = "done", total = x, capped = false },
  }
  return { steps = steps, totalX = x, capped = false, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
