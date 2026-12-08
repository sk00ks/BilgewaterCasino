-- Gallywix's Super Flaming Goblin Gumbo Kettles: slot math.
--
-- Pure Lua, no WoW API calls, so the same file runs in the offline simulator.
-- DETERMINISM RULE: both clients must consume rng() in exactly the same order.
-- Only iterate arrays with numeric for-loops here, never pairs().
--
-- Rules follow the published help file of the game it parodies (rules v9):
--   * 5x3, 243 ways, pays left to right on adjacent reels.
--   * Gallywix WILD lands on reels 2-4 only. When he's part of a win he nudges
--     to cover his whole reel.
--   * Before each spin some positions may be replaced with one paying symbol
--     (a "mystery stack"), and some with random Pot scatters.
--   * Three Pot scatters, each showing a prize or MINI/MINOR/MAJOR:
--       Rocket Fuel  (green)  -> 4 spins instead of 3
--       Hot Sauce    (purple) -> Hot Sauce symbols add their value to every kettle
--       Double Batch (red)    -> the feature is played on 2 grids
--     1-3 Pots MAY trigger the feature, 4+ always do, and exactly 3 of one
--     colour always do. The colours present decide the feature (7 combos).
--   * Stack 'N' Heat (hold & spin): Pots become Gumbo Kettles, more kettles are
--     added to make 3-10. New kettles or sauce reset the spins. If nothing lands
--     in the opening spins, that many spins are given again (once).
--     Before each spin, a full column pays its kettles and clears, lighting the
--     G-R-A-N-D flame above it. All 5 lit on a grid = GRAND (once per grid).
--   * 3+ Goblin Lanterns anywhere spin the Trade Prince Wheel: GRAND, MAJOR or
--     a SUPER feature (full columns pay double).
--   * Any single spin (including features) is capped at 5000x the bet.
local _, ns = ...
ns = ns or {}
local E = {}
ns.Engine = E

local floor = math.floor

E.REELS, E.ROWS, E.CELLS = 5, 3, 15
E.MAX_WIN_X = 5000
E.ID = "kettles"
E.NAME = "Gallywix's Super Flaming Goblin Gumbo Kettles"
ns.RegisterGame(E, {
  name = "Goblin Gumbo Kettles", by = "Gallywix's Super Flaming",
  icon = { "Interface\\Icons\\Achievement_Character_Goblin_Male", "Interface\\Icons\\INV_Misc_Cauldron_Fire", "Interface\\Icons\\INV_Misc_Coin_17" },
  blurb = "Kettles lock in and boil over: hold-and-spin on up to two boards, Hot Sauce boosts, the Trade Prince Wheel and four jackpots up to the GRAND.",
  tagline = "Kettles lock and boil over on up to two boards. Hot Sauce boosts, the Trade Prince Wheel and four jackpots.",
  tags = { "hold and spin", "jackpots", "wheel", "goblin", "kettles", "fire" },
  rtp = "95.6%", volatility = "High", maxWin = 5000, color = { 1, 0.45, 0.1 },
})
-- Fixed jackpots, in multiples of the total bet.
E.JACKPOTS = { MINI = 15, MINOR = 40, MAJOR = 200, GRAND = 1000 }
E.JACKPOT_ORDER = { "MINI", "MINOR", "MAJOR", "GRAND" }

local WILD, GREEN, PURPLE, RED, LANT, KET, SAUCE = 1, 2, 3, 4, 5, 6, 7
local H1, H2, H3, H4, H5 = 8, 9, 10, 11, 12
local L1, L2, L3, L4, L5, L6 = 13, 14, 15, 16, 17, 18
E.WILD, E.GREEN, E.PURPLE, E.RED, E.LANT, E.KET, E.SAUCE = WILD, GREEN, PURPLE, RED, LANT, KET, SAUCE

local I = "Interface\\Icons\\"
-- `icons` lists candidates in order; the UI uses the first one the client has.
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
E.Symbols = {
  [WILD]   = sym("Gallywix",               "Achievement_Goblinhead", "Achievement_Character_Goblin_Male", "INV_Misc_Coin_17", "INV_Misc_Coin_02"),
  [GREEN]  = sym("Rocket Fuel Pot",        "INV_Misc_Cauldron_Nature", "INV_Potion_27", "INV_Potion_06"),
  [PURPLE] = sym("Hot Sauce Pot",          "INV_Misc_Cauldron_Arcane", "INV_Potion_09", "INV_Potion_25"),
  [RED]    = sym("Double Batch Pot",       "INV_Misc_Cauldron_Fire", "INV_Potion_24", "INV_Potion_01"),
  [LANT]   = sym("Goblin Lantern",         "INV_Misc_Lantern_01", "Spell_Fire_FlameShock", "Spell_Fire_Fire"),
  [KET]    = sym("Gumbo Kettle",           "INV_Drink_17", "INV_Misc_Food_15", "INV_Misc_Cauldron_Fire"),
  [SAUCE]  = sym("Hot Sauce",              "INV_Potion_24", "INV_Potion_09", "Spell_Fire_Fire"),
  [H1]     = sym("Trade Prince's Crown",   "INV_Crown_01", "INV_Helmet_49"),
  [H2]     = sym("Goblin Rocket Boots",    "INV_Gizmo_RocketBoot_01"),
  [H3]     = sym("Explosive Sheep",        "Spell_Nature_Polymorph"),
  [H4]     = sym("Goblin Sapper Charge",   "Spell_Fire_SelfDestruct"),
  [H5]     = sym("Goblin Rocket Fuel",     "INV_Cask_02"),
  [L1]     = sym("Goblin Jumper Cables",   "INV_Misc_EngGizmos_10"),
  [L2]     = sym("Iron Grenade",           "INV_Misc_Bomb_01", "INV_Misc_Bomb_08"),
  [L3]     = sym("Goblin Hard Hat",        "INV_Helmet_49", "INV_Helmet_60"),
  [L4]     = sym("Arclight Spanner",       "INV_Misc_Wrench_01"),
  [L5]     = sym("Copper Bolts",           "INV_Misc_Gear_01"),
  [L6]     = sym("Blasting Powder",        "INV_Misc_Powder_Black"),
}
E.POT_SYMS = { GREEN, PURPLE, RED }

-- The three features. `key` is the colour flag used in combos.
E.POTS = {
  { sym = GREEN,  key = "green",  name = "Rocket Fuel",  color = { 0.35, 1, 0.35 }, desc = "4 spins instead of 3" },
  { sym = PURPLE, key = "purple", name = "Hot Sauce",    color = { 0.75, 0.35, 1 }, desc = "Hot Sauce adds its prize to every kettle" },
  { sym = RED,    key = "red",    name = "Double Batch", color = { 1, 0.3, 0.15 },  desc = "played on 2 grids" },
}

E.PAYING = { H1, H2, H3, H4, H5, L1, L2, L3, L4, L5, L6 }

-- Pays in multiples of the TOTAL bet, per way.
E.Pays = {
  [H1] = { [3] = 0.50, [4] = 1.50, [5] = 5.00 },
  [H2] = { [3] = 0.40, [4] = 1.00, [5] = 3.00 },
  [H3] = { [3] = 0.30, [4] = 0.80, [5] = 2.00 },
  [H4] = { [3] = 0.20, [4] = 0.60, [5] = 1.50 },
  [H5] = { [3] = 0.10, [4] = 0.20, [5] = 0.40 },
  [L1] = { [3] = 0.10, [4] = 0.20, [5] = 0.40 },
  [L2] = { [3] = 0.10, [4] = 0.20, [5] = 0.40 },
  [L3] = { [3] = 0.05, [4] = 0.15, [5] = 0.30 },
  [L4] = { [3] = 0.05, [4] = 0.15, [5] = 0.30 },
  [L5] = { [3] = 0.05, [4] = 0.10, [5] = 0.25 },
  [L6] = { [3] = 0.05, [4] = 0.10, [5] = 0.25 },
}

-- Tuning knobs (see tools/sim.lua for the RTP these produce).
E.Tune = {
  payScale = 1.47,      -- multiplies every line pay
  mysteryChance = 0.09, -- chance a spin gets a mystery stack of one symbol
  trigger = { 0.006, 0.045, 0.3 },  -- chance 1 / 2 / 3 mixed Pots trigger
  bunFill = 0.065,      -- per empty cell, per feature spin: a kettle lands
  sauceFill = 0.008,    -- per empty cell, per Hot Sauce spin: a sauce lands
  sameColor = 0.7,      -- chance each extra Pot matches the first one's colour
  bunScale = 0.43,       -- multiplies kettle and sauce prizes that appear during the feature
  lastCol = 0.03,        -- landing-rate multiplier for column 5 (the D of G-R-A-N-D)
  jpKeep = 0.35,         -- chance a jackpot rolled for a feature kettle stays a jackpot
}

local function W(list) -- weight table helper: { value, weight, value, weight, ... }
  local t, total = {}, 0
  for i = 1, #list, 2 do
    total = total + list[i + 1]
    t[#t + 1] = { list[i], total }
  end
  t.total = total
  return t
end
E.W = W

-- Per-cell symbol weights. Outer reels have no wild.
local function reelsFor(wild, lant)
  local base = { H1, 2.4, H2, 3, H3, 3.6, H4, 4.2, H5, 5, L1, 6, L2, 6.5, L3, 7, L4, 7.5, L5, 8, L6, 8.5, LANT, lant }
  local inner = { WILD, wild }
  for i = 1, #base do inner[#inner + 1] = base[i] end
  return { W(base), W(inner), W(inner), W(inner), W(base) }
end
E.BaseReels = reelsFor(2.6, 0.85)

-- Mystery stack: which symbol, and how many positions it takes.
E.MysterySyms = W({ H1, 4, H2, 6, H3, 8, H4, 10, H5, 12, L1, 13, L2, 13, L3, 14, L4, 14, L5, 15, L6, 15 })
E.MysteryCount = W({ 3, 30, 4, 30, 5, 20, 6, 12, 7, 6, 8, 2 })

-- How many Pot scatters get dropped onto the grid before a spin.
E.ScatterCount = W({ 0, 7400, 1, 1900, 2, 520, 3, 85, 4, 20, 5, 5, 6, 1.2 })

-- Prizes. x = multiple of bet, jp = jackpot key.
local function prizes(withMajor, majorW)
  local list = {
    { x = 0.5 }, 300, { x = 1 }, 250, { x = 1.5 }, 170, { x = 2 }, 130, { x = 2.5 }, 90, { x = 3 }, 70,
    { x = 5 }, 45, { x = 7.5 }, 22, { x = 10 }, 12, { x = 12.5 }, 7, { x = 15 }, 5, { x = 17.5 }, 3,
    { x = 22.5 }, 2, { x = 30 }, 1, { x = 0, jp = "MINI" }, 9, { x = 0, jp = "MINOR" }, 2.2,
  }
  if withMajor then list[#list + 1] = { x = 0, jp = "MAJOR" } list[#list + 1] = majorW end
  return W(list)
end
E.ScatterValues = prizes(true, 0.35)
E.BunValues = prizes(true, 0.25)
E.SauceValues = prizes(false)

-- Kettles on the grid when a feature starts.
E.StartBuns = W({ 3, 22, 4, 24, 5, 20, 6, 14, 7, 9, 8, 6, 9, 3, 10, 2 })

-- Colour combos (index = feature id). Names come from E.POTS.
E.COMBOS = {
  { green = true },
  { purple = true },
  { red = true },
  { green = true, purple = true },
  { green = true, red = true },
  { purple = true, red = true },
  { green = true, purple = true, red = true },
}

-- Trade Prince Wheel: "GRAND", "MAJOR" or a combo id (SUPER feature).
E.Wheel = W({ "GRAND", 1, "MAJOR", 8, 1, 20, 2, 20, 3, 20, 4, 9, 5, 9, 6, 9, 7, 4 })
E.WHEEL_SLOTS = { "GRAND", 1, "MAJOR", 2, 4, 3, "MAJOR", 5, 6, 7, "MAJOR", 1, 2, 3 }

---------------------------------------------------------------------------

local function pick(rng, wt)
  local r = rng() * wt.total
  for i = 1, #wt do
    if r < wt[i][2] then return wt[i][1] end
  end
  return wt[#wt][1]
end

local function newValue(rng, t)
  local v = pick(rng, t)
  return { x = v.x, jp = v.jp }
end

-- Prizes on kettles/sauce that appear during the feature, scaled by Tune.bunScale
-- (rounded to 0.1x so they read cleanly). Jackpots are thinned by Tune.jpKeep.
local function featValue(rng, t)
  local v = newValue(rng, t)
  if v.jp and rng() >= E.Tune.jpKeep then v = newValue(rng, t) end
  if v.x and v.x > 0 then v.x = math.max(0.1, floor(v.x * E.Tune.bunScale * 10 + 0.5) / 10) end
  return v
end

local function cellValue(c)
  if not c then return 0 end
  return (c.x or 0) + (c.jp and E.JACKPOTS[c.jp] or 0)
end
E.CellValue = cellValue

function E.ComboName(colors, super)
  local parts = {}
  for i = 1, 3 do
    local pot = E.POTS[i]
    if colors[pot.key] then parts[#parts + 1] = pot.name end
  end
  return (super and "SUPER " or "") .. table.concat(parts, " + ")
end

local function copyGrid(g)
  local out = {}
  for r = 1, 5 do out[r] = { g[r][1], g[r][2], g[r][3] } end
  return out
end

local function copyBoard(b)
  local out = {}
  for i = 1, 15 do
    local c = b[i]
    out[i] = c and { x = c.x, jp = c.jp, sauce = c.sauce } or false
  end
  return out
end

-- Draw `n` distinct cell indices (1..15) from `pool` (an index list, consumed).
local function takeRandom(rng, pool)
  local k = floor(rng() * #pool) + 1
  local v = pool[k]
  pool[k] = pool[#pool]
  pool[#pool] = nil
  return v
end

local function allCells()
  local t = {}
  for i = 1, 15 do t[i] = i end
  return t
end

local function rc(i) return floor((i - 1) / 3) + 1, (i - 1) % 3 + 1 end
E.RC = rc

-- 243 ways evaluation. Returns total (x bet) and a list of winning combos.
function E.EvalWays(g)
  local total, wins = 0, {}
  local scale = E.Tune.payScale
  for p = 1, #E.PAYING do
    local s = E.PAYING[p]
    local ways, n = 1, 0
    for r = 1, 5 do
      local c = 0
      for row = 1, 3 do
        local v = g[r][row]
        if v == s or v == WILD then c = c + 1 end
      end
      if c == 0 then break end
      ways = ways * c
      n = r
    end
    if n >= 3 then
      local x = E.Pays[s][n] * ways * scale
      total = total + x
      wins[#wins + 1] = { sym = s, reels = n, ways = ways, x = x }
    end
  end
  return total, wins
end

---------------------------------------------------------------------------
-- Stack 'N' Heat
---------------------------------------------------------------------------

-- `seed` = list of { i = cellIndex, v = {x, jp} } (Pots that triggered it).
local function stackNHeat(rng, colors, super, seed, steps)
  local T = E.Tune
  local spins = colors.green and 4 or 3
  local nGrids = colors.red and 2 or 1
  local base = {}
  for i = 1, 15 do base[i] = false end
  local count = 0
  local initial = {}
  for k = 1, #seed do
    local c = seed[k]
    base[c.i] = { x = c.v.x, jp = c.v.jp }
    initial[#initial + 1] = c.i
    count = count + 1
  end
  local target = pick(rng, E.StartBuns)
  local pool = {}
  for i = 1, 15 do if not base[i] then pool[#pool + 1] = i end end
  local added = {}
  while count < target and #pool > 0 do
    local i = takeRandom(rng, pool)
    base[i] = featValue(rng, E.BunValues)
    added[#added + 1] = i
    count = count + 1
  end

  local grids = {}
  for gi = 1, nGrids do
    grids[gi] = { board = copyBoard(base), left = spins, lit = { false, false, false, false, false },
      grand = false, won = 0, landedEver = false, extraUsed = false }
  end
  steps[#steps + 1] = { type = "snh_start", colors = colors, super = super, spins = spins, grids = nGrids,
    board = copyBoard(base), initial = initial, added = added }

  local colMult = super and 2 or 1
  while true do
    local active = false
    for gi = 1, nGrids do if grids[gi].left > 0 then active = true end end
    if not active then break end

    -- before the spin: full columns pay and clear
    for gi = 1, nGrids do
      local G = grids[gi]
      if G.left > 0 then
        for col = 1, 5 do
          local a, b, c = (col - 1) * 3 + 1, (col - 1) * 3 + 2, (col - 1) * 3 + 3
          local bd = G.board
          if bd[a] and bd[b] and bd[c] then
            local amount = (cellValue(bd[a]) + cellValue(bd[b]) + cellValue(bd[c])) * colMult
            bd[a], bd[b], bd[c] = false, false, false
            G.won = G.won + amount
            local newLit = not G.lit[col]
            G.lit[col] = true
            local grand = false
            if not G.grand and G.lit[1] and G.lit[2] and G.lit[3] and G.lit[4] and G.lit[5] then
              G.grand, grand = true, true
              G.won = G.won + E.JACKPOTS.GRAND
            end
            steps[#steps + 1] = { type = "snh_collect", grid = gi, col = col, amount = amount, mult = colMult,
              lit = newLit, grand = grand, board = copyBoard(bd), won = G.won }
          end
        end
      end
    end

    -- the spin
    local out = {}
    for gi = 1, nGrids do
      local G = grids[gi]
      local res = { left = G.left, landed = {}, sauce = {}, extra = false }
      if G.left > 0 then
        G.left = G.left - 1
        local bd = G.board
        local sauceP = colors.purple and T.sauceFill or 0
        for i = 1, 15 do
          if not bd[i] then
            local r = rng()
            local cm = i > 12 and T.lastCol or 1 -- the D column fills slowly
            if r < sauceP * cm then
              local v = featValue(rng, E.SauceValues)
              bd[i] = { x = v.x, jp = v.jp, sauce = true }
              res.sauce[#res.sauce + 1] = i
            elseif r < (sauceP + T.bunFill) * cm then
              bd[i] = featValue(rng, E.BunValues)
              res.landed[#res.landed + 1] = i
            end
          end
        end
        res.pre = copyBoard(bd) -- as landed, before any sauce is poured
        -- each sauce adds its prize to every kettle on this grid, then becomes a kettle
        for k = 1, #res.sauce do
          local add = cellValue(bd[res.sauce[k]])
          for i = 1, 15 do
            local c = bd[i]
            if c and not c.sauce then c.x = (c.x or 0) + add end
          end
        end
        for k = 1, #res.sauce do bd[res.sauce[k]].sauce = nil end
        if #res.landed > 0 or #res.sauce > 0 then
          G.left = spins
          G.landedEver = true
        elseif G.left == 0 and not G.landedEver and not G.extraUsed then
          G.left = spins
          G.extraUsed = true
          res.extra = true
        end
        res.board = copyBoard(bd)
        res.spun = true
      else
        res.board = copyBoard(G.board)
      end
      res.left = G.left
      out[gi] = res
    end
    steps[#steps + 1] = { type = "snh_spin", grids = out }
  end

  local total, per = 0, {}
  for gi = 1, nGrids do
    local G = grids[gi]
    local rest = 0
    for i = 1, 15 do rest = rest + cellValue(G.board[i]) end
    per[gi] = { won = G.won, rest = rest, board = copyBoard(G.board), total = G.won + rest, grand = G.grand }
    total = total + G.won + rest
  end
  steps[#steps + 1] = { type = "snh_end", total = total, grids = per }
  return total
end

---------------------------------------------------------------------------
-- One paid spin.
---------------------------------------------------------------------------

function E.NewLevels() return {} end -- kept for the session layer (no persistent state)

-- Returns { steps = {...}, totalX = number, capped = bool, levels = {} }.
function E.Spin(rng)
  local T = E.Tune
  local steps = {}

  -- reels
  local g = {}
  for r = 1, 5 do
    g[r] = {}
    for row = 1, 3 do g[r][row] = pick(rng, E.BaseReels[r]) end
  end

  -- mystery stack: one paying symbol replaces several positions
  local mystery
  if rng() < T.mysteryChance then
    local s = pick(rng, E.MysterySyms)
    local n = pick(rng, E.MysteryCount)
    local pool = allCells()
    mystery = { sym = s, cells = {} }
    for _ = 1, n do
      local i = takeRandom(rng, pool)
      local r, row = rc(i)
      if g[r][row] ~= WILD then
        g[r][row] = s
        mystery.cells[#mystery.cells + 1] = i
      end
    end
  end

  -- Pot scatters with prizes
  local vals = {}
  for r = 1, 5 do vals[r] = {} end
  local nScat = pick(rng, E.ScatterCount)
  if nScat > 0 then
    local pool = allCells()
    local first
    for _ = 1, nScat do
      local i = takeRandom(rng, pool)
      local r, row = rc(i)
      local col
      if first and rng() < T.sameColor then col = first else col = E.POT_SYMS[floor(rng() * 3) + 1] end
      first = first or col
      g[r][row] = col
      vals[r][row] = newValue(rng, E.ScatterValues)
    end
  end

  local orig = copyGrid(g)

  -- ways, then Gallywix nudges to fill his reel if he's part of a win
  local x, wins = E.EvalWays(g)
  local reach = 0
  for k = 1, #wins do if wins[k].reels > reach then reach = wins[k].reels end end
  local expanded = {}
  for r = 2, 4 do
    if r <= reach and (g[r][1] == WILD or g[r][2] == WILD or g[r][3] == WILD) then
      for row = 1, 3 do
        g[r][row] = WILD
      end
      expanded[#expanded + 1] = r
    end
  end
  if #expanded > 0 then x, wins = E.EvalWays(g) end

  -- what's left on screen after the nudge
  local seed, colors, perColor, lanterns = {}, {}, { 0, 0, 0 }, 0
  for r = 1, 5 do
    for row = 1, 3 do
      local s = g[r][row]
      if s == GREEN or s == PURPLE or s == RED then
        local k = s - 1
        perColor[k] = perColor[k] + 1
        colors[E.POTS[k].key] = true
        seed[#seed + 1] = { i = (r - 1) * 3 + row, v = vals[r][row] }
      elseif s == LANT then
        lanterns = lanterns + 1
      end
    end
  end

  local nPots = #seed
  local triggered = false
  if nPots >= 4 or perColor[1] == 3 or perColor[2] == 3 or perColor[3] == 3 then
    triggered = true
  elseif nPots >= 1 then
    triggered = rng() < T.trigger[nPots]
  end

  steps[1] = { type = "spin", grid = g, orig = orig, vals = vals, win = x, wins = wins, expanded = expanded,
    mystery = mystery, pots = nPots, triggered = triggered, lanterns = lanterns }
  local total = x

  if triggered then
    steps[#steps + 1] = { type = "trigger", colors = colors, seed = seed }
    total = total + stackNHeat(rng, colors, false, seed, steps)
  end

  if lanterns >= 3 then
    local res = pick(rng, E.Wheel)
    local slots = {}
    for k = 1, #E.WHEEL_SLOTS do if E.WHEEL_SLOTS[k] == res then slots[#slots + 1] = k end end
    local slot = slots[floor(rng() * #slots) + 1]
    local win = 0
    if res == "GRAND" or res == "MAJOR" then win = E.JACKPOTS[res] end
    steps[#steps + 1] = { type = "wheel", result = res, slot = slot, win = win }
    total = total + win
    if type(res) == "number" then
      local combo = E.COMBOS[res]
      steps[#steps + 1] = { type = "trigger", colors = combo, super = true, seed = {} }
      total = total + stackNHeat(rng, combo, true, {}, steps)
    end
  end

  local capped = false
  if total > E.MAX_WIN_X then
    total, capped = E.MAX_WIN_X, true
  end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

-- Converts a spin's x-bet total into copper.
function E.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end

return E
