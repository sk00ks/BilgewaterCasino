-- Ragnaros's Firelands 1000: game math, on Gates of Olympus 1000's rules.
--
-- 6 columns x 5 rows, PAY ANYWHERE: 8 or more of a symbol anywhere on the grid
-- pay (8-9 / 10-11 / 12+). Every win TUMBLES: the winning symbols burn away, the
-- rest drop and new ones fall in, until no win is left.
-- MOLTEN ORBS (2x-1,000x) can land on any spin. Base game: when a tumble sequence
-- ends with a win, the orbs on the grid add up and multiply that sequence's win.
-- The EYE OF SULFURAS is the scatter: 4 / 5 / 6 anywhere pay 3x / 5x / 100x and start
-- 15 free spins. In the free spins a TOTAL MULTIPLIER builds: every orb that lands
-- in a winning spin adds its value to it, and the total multiplies that spin's
-- win. 3+ eyes in the free spins add 5 more spins.
-- DOUBLE CHANCE costs 1.25x the bet per spin and about doubles the chance of the
-- free spins. The free spins can be bought for 100x the bet. Max win 15,000x.
-- (The "1000" edition of Al'Akir's Four Winds: same grid and features, bigger orbs,
-- a higher top win and rarer, wilder free spins.)
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.FirelandsEngine = G
G.ID = "firelands"
G.NAME = "Ragnaros's Firelands 1000"
ns.RegisterGame(G, {
  name = "Firelands 1000", by = "Ragnaros's",
  icon = { "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", "Interface\\Icons\\Spell_Fire_Incinerate", "Interface\\Icons\\Spell_Fire_Fire" },
  blurb = "The Firelord's throne on a 6x5 pay-anywhere grid: 8+ of a symbol anywhere pays and burns away. Molten Orbs multiply wins up to 1,000x, and in the free spins their values add up into a total multiplier. Top win 15,000x. Double Chance and a feature buy.",
  tagline = "8+ anywhere pays and tumbles. Molten Orbs up to 1,000x add into one big multiplier in free spins.",
  tags = { "pay anywhere", "scatter pays", "tumble", "cascades", "multipliers", "free spins", "bonus buy", "feature buy", "double chance", "ante", "1000",
    "fire", "lava", "molten core", "firelands", "ragnaros", "sulfuras", "elemental", "zeus", "olympus" },
  rtp = "96.50%", volatility = "Very high", maxWin = 15000, color = { 1, 0.45, 0.12 }, buy = true, modes = true,
})
G.MAX_WIN_X = 15000
G.COLS, G.ROWS = 6, 5
G.MIN_COUNT = 8

-- Symbols
local CROWN, GLASS, RING, CHALICE, RED, PURPLE, YELLOW, GREEN, BLUE = 1, 2, 3, 4, 5, 6, 7, 8, 9
local SIGIL, ORB = 10, 11
G.SIGIL, G.ORB = SIGIL, ORB
G.PAYING = { CROWN, GLASS, RING, CHALICE, RED, PURPLE, YELLOW, GREEN, BLUE }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [CROWN] = sym("Sulfuras", "INV_Hammer_Unique_Sulfuras", "INV_Hammer_14", "INV_Hammer_04"),
  [GLASS] = sym("Crown of Destruction", "INV_Crown_15", "INV_Crown_01", "INV_Crown_02", "INV_Helmet_25"),
  [RING] = sym("Band of Sulfuras", "INV_Jewelry_Ring_25", "INV_Jewelry_Ring_15", "INV_Jewelry_Ring_03", "INV_Jewelry_Ring_01"),
  [CHALICE] = sym("Fiery Core", "INV_Elemental_Primal_Fire", "INV_Misc_Gem_Bloodstone_01", "INV_Misc_Orb_05", "Spell_Fire_Fire"),
  [RED] = sym("Fire Ruby", "INV_Misc_Gem_Bloodstone_03", "INV_Misc_Gem_Ruby_01"),
  [PURPLE] = sym("Shadowgem", "INV_Misc_Gem_Amethyst_01", "INV_Misc_Gem_Amethyst_02"),
  [YELLOW] = sym("Citrine", "INV_Misc_Gem_Opal_02", "INV_Misc_Gem_Topaz_01"),
  [GREEN] = sym("Jade", "INV_Misc_Gem_Stone_01", "INV_Misc_Gem_Emerald_01"),
  [BLUE] = sym("Lava Core", "Spell_Nature_Earthquake", "Spell_Fire_Volcano", "INV_Misc_Gem_Sapphire_01"),
  [SIGIL] = sym("Eye of Sulfuras", "INV_Misc_Gem_Pearl_05", "Spell_Fire_SealOfFire", "Spell_Fire_Incinerate"),
  [ORB] = sym("Molten Orb", "Spell_Fire_MoltenBlood", "Spell_Fire_FlameBolt", "Spell_Fire_Fireball02", "Spell_Fire_Fire"),
}

-- Pays x total bet, by count anywhere: 8-9, 10-11, 12+
G.Pays = {
  [CROWN] = { 10, 25, 50 },
  [GLASS] = { 2.5, 10, 25 },
  [RING] = { 2, 5, 15 },
  [CHALICE] = { 1.5, 2, 12 },
  [RED] = { 1, 1.5, 10 },
  [PURPLE] = { 0.8, 1.2, 8 },
  [YELLOW] = { 0.5, 1, 5 },
  [GREEN] = { 0.4, 0.9, 4 },
  [BLUE] = { 0.25, 0.75, 2 },
}
local function payIndex(n)
  if n >= 12 then return 3 elseif n >= 10 then return 2 end
  return 1
end
G.SIGIL_PAYS = { [4] = 3, [5] = 5, [6] = 100 }
G.FREE_SPINS = 15
G.RETRIGGER = 5
G.MAX_FREE_SPINS = 100

-- Molten Orb values: { x, base weight, free-spin weight }
G.ORBS = {
  { 2, 100, 100 }, { 3, 80, 80 }, { 4, 60, 60 }, { 5, 50, 50 }, { 6, 40, 40 }, { 8, 30, 30 },
  { 10, 25, 25 }, { 12, 18, 18 }, { 15, 14, 14 }, { 20, 10, 10 }, { 25, 7, 7 }, { 50, 3, 3 },
  { 100, 1.4, 1.4 }, { 250, 0.45, 0.45 }, { 500, 0.18, 0.18 }, { 1000, 0.07, 0.07 },
}

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  ante = { cost = 1.25, name = "Double Chance", desc = "about twice the chance of the free spins" },
  buy = { cost = 100, name = "Buy Free Spins", buy = true },
}
G.MODE_ORDER = { "base", "ante", "buy" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end

-- Tuned with tools/sim_firelands.lua (2.4M base spins, 1.2M Double Chance spins and
-- 32k buys over 8 seeds) to Gates of Olympus 1000 (96.50%, high volatility, 15,000x):
--   base ~95.5-96.5%: hit rate ~28%, free spins 1 in ~410, averaging ~85-95x
--   Double Chance ~96-97%: free spins 1 in ~200
--   free spins buy ~96% (avg ~96x at 100x)
-- The 1000-version orbs (up to 1,000x) make single runs swing by several percent.
G.Tune = {
  payScale = 1.99,    -- multiplies every symbol pay
  -- symbol weights per cell: crown .. sapphire (base game, free spins)
  w = { 4, 5, 6, 7, 9, 10, 11, 12, 13 },
  fsw = { 4, 5, 6, 7, 9, 10, 11, 12, 13 },
  sigil = 1.33,       -- sigil weight per cell (base)
  anteSigil = 1.65,   -- sigil weight per cell (Double Chance)
  fsSigil = 1.4,      -- sigil weight per cell (free spins)
  orb = 0.17,         -- orb weight per cell (base)
  fsOrb = 1.86,       -- orb weight per cell (free spins)
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function pickOrb(rng, fs)
  local wi = fs and 3 or 2
  local total = 0
  for i = 1, #G.ORBS do total = total + G.ORBS[i][wi] end
  local x = rng() * total
  for i = 1, #G.ORBS do
    x = x - G.ORBS[i][wi]
    if x < 0 then return G.ORBS[i][1] end
  end
  return G.ORBS[#G.ORBS][1]
end

-- One cell: a symbol, plus an orb's value when it is one.
local function drawCell(rng, st)
  local w = st.w
  local total = st.sigilW + st.orbW
  for i = 1, 9 do total = total + w[i] end
  local x = rng() * total
  for i = 1, 9 do
    x = x - w[i]
    if x < 0 then return i end
  end
  x = x - st.sigilW
  if x < 0 then return SIGIL end
  return ORB, pickOrb(rng, st.fs)
end

local function newGrid()
  local g = {}
  for c = 1, G.COLS do g[c] = {} end
  return g
end

local function copyGrid(g)
  local n = newGrid()
  for c = 1, G.COLS do for r = 1, G.ROWS do n[c][r] = g[c][r] end end
  return n
end
G.CopyGrid = copyGrid

local function count(g, s)
  local n = 0
  for c = 1, G.COLS do for r = 1, G.ROWS do if g[c][r] == s then n = n + 1 end end end
  return n
end

-- Every paying symbol with 8+ anywhere: { sym, n, cells, x }
function G.Wins(g)
  local list = {}
  for _, s in ipairs(G.PAYING) do
    local cells = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do if g[c][r] == s then cells[#cells + 1] = { c, r } end end
    end
    if #cells >= G.MIN_COUNT then
      list[#list + 1] = { sym = s, n = #cells, cells = cells, x = G.Pays[s][payIndex(#cells)] * G.Tune.payScale }
    end
  end
  return list
end

local function orbList(g, v)
  local list, sum = {}, 0
  for c = 1, G.COLS do
    for r = 1, G.ROWS do
      if g[c][r] == ORB then
        list[#list + 1] = { c = c, r = r, x = v[c][r] }
        sum = sum + v[c][r]
      end
    end
  end
  return list, sum
end

---------------------------------------------------------------------------
-- One spin: the drop, every tumble, the orbs. Returns the spin's win and its
-- sigil count. st: { w, sigilW, orbW, fs, mult (free spins total multiplier) }
---------------------------------------------------------------------------

local function playSpin(rng, steps, st)
  local g, v = newGrid(), newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do g[c][r], v[c][r] = drawCell(rng, st) end
  end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g), vals = copyGrid(v) }
  local win = 0
  while true do
    local wins = G.Wins(g)
    if #wins == 0 then break end
    local x, removed, gone = 0, {}, {}
    for k = 1, #wins do
      x = x + wins[k].x
      for _, p in ipairs(wins[k].cells) do
        removed[#removed + 1] = p
        gone[p[1] * 10 + p[2]] = true
      end
    end
    win = win + x
    -- tumble: survivors drop, new symbols fall in from the top
    for c = 1, G.COLS do
      local keepS, keepV, nk = {}, {}, 0
      for r = G.ROWS, 1, -1 do
        if not gone[c * 10 + r] then nk = nk + 1 keepS[nk], keepV[nk] = g[c][r], v[c][r] end
      end
      local d = G.ROWS
      for k = 1, nk do g[c][d], v[c][d] = keepS[k], keepV[k] d = d - 1 end
      for r = d, 1, -1 do g[c][r], v[c][r] = drawCell(rng, st) end
    end
    steps[#steps + 1] = { type = "tumble", wins = wins, win = x, total = win, removed = removed, grid = copyGrid(g), vals = copyGrid(v) }
  end
  -- the orbs multiply a winning sequence
  local orbs, sum = orbList(g, v)
  if win > 0 and sum > 0 then
    local m
    if st.fs then
      st.mult = st.mult + sum
      m = st.mult
    else
      m = sum
    end
    steps[#steps + 1] = { type = "orbs", orbs = orbs, sum = sum, mult = m, before = win, win = win * m }
    win = win * m
  end
  return win, count(g, SIGIL)
end

local function freeSpins(rng, steps, spins)
  local T = G.Tune
  local st = { w = T.fsw, sigilW = T.fsSigil, orbW = T.fsOrb, fs = true, mult = 0 }
  local left, played, total = spins, 0, 0
  steps[#steps + 1] = { type = "fs_start", spins = spins }
  while left > 0 and total < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, mult = st.mult }
    local win, sigils = playSpin(rng, steps, st)
    local pay = G.SIGIL_PAYS[min(6, sigils)] or 0
    local add = 0
    if sigils >= 3 then add = max(0, min(G.RETRIGGER, G.MAX_FREE_SPINS - played - left)) end
    left = left + add
    total = total + win + pay
    steps[#steps + 1] = { type = "spin_end", win = win, sigils = sigils, pay = pay, add = add, left = left, mult = st.mult, total = total, fs = true }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played, mult = st.mult }
  return total
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / ante (Double Chance) / buy.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local steps = { { type = "start", mode = mode } }
  local total = 0
  local trigger = false
  if mode == "buy" then
    steps[#steps + 1] = { type = "bought" }
    trigger = true
  else
    local st = { w = T.w, sigilW = mode == "ante" and T.anteSigil or T.sigil, orbW = T.orb }
    local win, sigils = playSpin(rng, steps, st)
    local pay = G.SIGIL_PAYS[min(6, sigils)] or 0
    trigger = sigils >= 4
    total = win + pay
    steps[#steps + 1] = { type = "spin_end", win = win, sigils = sigils, pay = pay, trigger = trigger, total = total }
  end
  if trigger then total = total + freeSpins(rng, steps, G.FREE_SPINS) end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = mode == "buy", mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
