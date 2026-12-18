-- Rinling's Darkmoon Drop: game math, on Plinko's rules (a published set of online paytables).
--
-- A ball drops through a triangle of pegs, 8 to 16 rows. At every peg it goes left or
-- right, 50/50, and lands in one of the rows + 1 pockets along the bottom. Each pocket
-- pays a fixed multiplier of the bet: the edges pay the most and are the rarest.
-- The player picks the rows and the risk (Low, Medium or High) before the drop; it is
-- part of the commitment. Every table returns about 99% (worked out exactly below).
-- High risk at 16 rows pays up to 1,000x.
-- MULTI-BALL: a drop can be up to 100 balls at once, each costing the bet. They all
-- come out of the one committed seed stream, ball after ball, so one spin record (and
-- one check) proves every ball; the pay is every ball's pocket added up.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.PlinkoEngine = G
G.ID = "plinko"
G.NAME = "Darkmoon Drop"
ns.RegisterGame(G, {
  name = "Darkmoon Drop", by = "Rinling's",
  icon = { "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01", "Interface\\Icons\\INV_Misc_Orb_05", "Interface\\Icons\\INV_Misc_Bomb_04" },
  blurb = "The Darkmoon Faire's peg board. Drop a ball through 8 to 16 rows of pegs into the pockets below: pick Low, Medium or High risk, up to 1,000x on the edges.",
  tagline = "Drop the ball: 8-16 rows, Low to High risk, up to 1,000x.",
  tags = { "table", "plinko", "pachinko", "pegs", "ball", "drop", "darkmoon", "faire", "carnival", "rinling", "crypto", "originals" },
  rtp = "99%", volatility = "Your pick", maxWin = 1000, color = { 0.75, 0.4, 1 }, modes = true, table = true,
})
G.MAX_WIN_X = 1000
G.ROWS_MIN, G.ROWS_MAX = 8, 16
G.RISKS = { "L", "M", "H" }
G.RISK_NAME = { L = "Low", M = "Medium", H = "High" }
G.DEFAULT = "12M"
G.BALLS = { 1, 5, 10, 25, 50, 100 } -- the steps the BALLS button goes through
G.BALLS_MAX = 100

-- Pocket multipliers, left edge to the middle (the right half mirrors it).
local HALF = {
  [8] = { L = { 5.6, 2.1, 1.1, 1, 0.5 }, M = { 13, 3, 1.3, 0.7, 0.4 }, H = { 29, 4, 1.5, 0.3, 0.2 } },
  [9] = { L = { 5.6, 2, 1.6, 1, 0.7 }, M = { 18, 4, 1.7, 0.9, 0.5 }, H = { 43, 7, 2, 0.6, 0.2 } },
  [10] = { L = { 8.9, 3, 1.4, 1.1, 1, 0.5 }, M = { 22, 5, 2, 1.4, 0.6, 0.4 }, H = { 76, 10, 3, 0.9, 0.3, 0.2 } },
  [11] = { L = { 8.4, 3, 1.9, 1.3, 1, 0.7 }, M = { 24, 6, 3, 1.8, 0.7, 0.5 }, H = { 120, 14, 5.2, 1.4, 0.4, 0.2 } },
  [12] = { L = { 10, 3, 1.6, 1.4, 1.1, 1, 0.5 }, M = { 33, 11, 4, 2, 1.1, 0.6, 0.3 }, H = { 170, 24, 8.1, 2, 0.7, 0.2, 0.2 } },
  [13] = { L = { 8.1, 4, 3, 1.9, 1.2, 0.9, 0.7 }, M = { 43, 13, 6, 3, 1.3, 0.7, 0.4 }, H = { 260, 37, 11, 4, 1, 0.2, 0.2 } },
  [14] = { L = { 7.1, 4, 1.9, 1.4, 1.3, 1.1, 1, 0.5 }, M = { 58, 15, 7, 4, 1.9, 1, 0.5, 0.2 }, H = { 420, 56, 18, 5, 1.9, 0.3, 0.2, 0.2 } },
  [15] = { L = { 15, 8, 3, 2, 1.5, 1.1, 1, 0.7 }, M = { 88, 18, 11, 5, 3, 1.3, 0.5, 0.3 }, H = { 620, 83, 27, 8, 3, 0.5, 0.2, 0.2 } },
  [16] = { L = { 16, 9, 2, 1.4, 1.4, 1.2, 1.1, 1, 0.5 }, M = { 110, 41, 10, 5, 3, 1.5, 1, 0.5, 0.3 }, H = { 1000, 130, 26, 9, 4, 2, 0.2, 0.2, 0.2 } },
}

-- G.TABLE[rows][risk][pocket], pockets 0..rows (stored at index pocket + 1)
G.TABLE = {}
for rows, byRisk in pairs(HALF) do
  G.TABLE[rows] = {}
  for risk, half in pairs(byRisk) do
    local t = {}
    for k = 0, rows do t[k + 1] = half[math.min(k, rows - k) + 1] end
    G.TABLE[rows][risk] = t
  end
end

-- the chance of each pocket (binomial) and each table's exact return
local function choose(n, k)
  local r = 1
  for i = 1, k do r = r * (n - k + i) / i end
  return r
end
G.CHANCE, G.RETURN = {}, {}
for rows = G.ROWS_MIN, G.ROWS_MAX do
  G.CHANCE[rows] = {}
  for k = 0, rows do G.CHANCE[rows][k + 1] = choose(rows, k) / 2 ^ rows end
  G.RETURN[rows] = {}
  for _, risk in ipairs(G.RISKS) do
    local e = 0
    for k = 0, rows do e = e + G.TABLE[rows][risk][k + 1] * G.CHANCE[rows][k + 1] end
    G.RETURN[rows][risk] = e
  end
end

-- A setting: "<rows><risk>", e.g. "16H", and for several balls "<rows><risk>x<balls>",
-- e.g. "16Hx25". One ball never carries the x, so old records read the same.
function G.CleanMode(opt)
  opt = tostring(opt or "")
  local rows, risk, balls = opt:match("^(%d+)([LMH])x(%d+)$")
  if not rows then rows, risk = opt:match("^(%d+)([LMH])$") end
  rows, balls = tonumber(rows), floor(tonumber(balls) or 1)
  if not (rows and G.TABLE[rows] and G.TABLE[rows][risk]) then return G.DEFAULT end
  if balls < 1 then balls = 1 elseif balls > G.BALLS_MAX then balls = G.BALLS_MAX end
  return balls > 1 and (rows .. risk .. "x" .. balls) or (rows .. risk)
end
-- each ball costs the bet
function G.BuyCost(opt) return select(3, G.Setting(opt)) end

-- rows, risk, balls
function G.Setting(opt)
  local clean = G.CleanMode(opt)
  local rows, risk = clean:match("^(%d+)(%a)")
  return tonumber(rows), risk, tonumber(clean:match("x(%d+)$")) or 1
end

function G.Label(opt)
  local rows, risk, balls = G.Setting(opt)
  return ("%d rows, %s risk%s"):format(rows, G.RISK_NAME[risk], balls > 1 and (", " .. balls .. " balls") or "")
end

-- The most one drop can pay, x the bet per ball: every ball in an edge pocket. Above
-- the game's 1,000x the house sizes the per-ball bet down to match (as roulette chips).
function G.MaxWinX(opt)
  local rows, risk, balls = G.Setting(opt)
  if balls == 1 then return G.MAX_WIN_X end
  return balls * G.TABLE[rows][risk][1]
end

function G.NewLevels() return {} end

local function dropOne(rng, rows, risk)
  local path, pocket = {}, 0
  for r = 1, rows do
    local right = rng() < 0.5
    path[r] = right and 1 or 0
    if right then pocket = pocket + 1 end
  end
  return path, pocket, G.TABLE[rows][risk][pocket + 1]
end

function G.Spin(rng, _, _, opt)
  local setting = G.CleanMode(opt)
  local rows, risk, balls = G.Setting(setting)
  if balls == 1 then
    local path, pocket, x = dropOne(rng, rows, risk)
    local steps = {
      { type = "drop", setting = setting, rows = rows, risk = risk, path = path, pocket = pocket, win = x },
      { type = "done", total = x, capped = false },
    }
    return { steps = steps, totalX = x, capped = false, levels = {}, mode = setting }
  end
  -- several balls, one after another from the same stream
  local drops, total, counts = {}, 0, {}
  for b = 1, balls do
    local path, pocket, x = dropOne(rng, rows, risk)
    drops[b] = { path = path, pocket = pocket, win = x }
    counts[pocket + 1] = (counts[pocket + 1] or 0) + 1
    total = total + x
  end
  -- whole hundredths, so the sum reads the same on every PC
  total = floor(total * 100 + 0.5) / 100
  local steps = {
    { type = "drops", setting = setting, rows = rows, risk = risk, balls = balls, drops = drops, counts = counts, win = total },
    { type = "done", total = total, capped = false },
  }
  return { steps = steps, totalX = total, capped = false, levels = {}, mode = setting }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
