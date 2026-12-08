-- Silas Darkmoon's Faire Sweets: game math, on Sweet Bonanza 1000's rules.
--
-- 6 columns x 5 rows, SCATTER PAYS: 8 or more of the same sweet anywhere on the
-- screen pay. Every win TUMBLES: the winning sweets vanish, the rest drop and new
-- ones fall in, until no win is left.
-- DARKMOON BALLOONS are the scatter: 4 / 5 / 6+ pay 3x / 5x / 100x the bet and
-- start 10 free spins. 3+ balloons in the free spins add 5 more.
-- In the free spins DARKMOON FIREWORKS land with a multiplier of 2x to 1,000x. They
-- stay through the tumbles; if the tumbles won anything, every firework on the
-- screen is added together and multiplies that spin's win.
-- Ante bet (1.25x the bet) doubles the balloons. Free spins can be bought for 100x,
-- or Super Free Spins (every firework at least 20x) for 500x. Max win 25,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.FaireEngine = G
G.ID = "faire"
G.NAME = "Silas Darkmoon's Faire Sweets"
ns.RegisterGame(G, {
  name = "Faire Sweets", by = "Silas Darkmoon's",
  icon = { "Interface\\Icons\\INV_Misc_Ticket_Tarot_Madness", "Interface\\Icons\\INV_Misc_Food_19", "Interface\\Icons\\INV_Misc_Gem_Ruby_02" },
  blurb = "Darkmoon Faire sweets on a 6x5 scatter-pays grid: 8 or more anywhere pay, and every win tumbles. Balloons start free spins where Darkmoon Fireworks multiply wins by up to 1,000x. Ante bet, feature buy and super buy.",
  tagline = "Pay anywhere on a tumbling 6x5 grid. Fireworks multiply free-spin wins up to 1,000x.",
  tags = { "scatter pays", "pay anywhere", "tumble", "cascades", "multipliers", "multiplier bombs", "free spins", "bonus buy", "feature buy",
    "ante bet", "super buy", "candy", "sweets", "fruit", "darkmoon faire", "carnival", "fireworks" },
  rtp = "96.53%", volatility = "Very High", maxWin = 25000, color = { 0.85, 0.35, 0.9 }, buy = true, modes = true,
})
G.MAX_WIN_X = 25000
G.COLS, G.ROWS = 6, 5
G.MIN_WIN = 8

-- Symbols
local H1, H2, H3, H4, L1, L2, L3, L4, L5 = 1, 2, 3, 4, 5, 6, 7, 8, 9
local SCAT, BOMB = 10, 11
G.SCAT, G.BOMB = SCAT, BOMB
G.PAYING = { H1, H2, H3, H4, L1, L2, L3, L4, L5 }
G.NPAY = 9

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [H1] = sym("Prize Heart", "INV_ValentinesCandy", "INV_Misc_Gem_Ruby_02", "INV_Misc_Gem_Ruby_01"),
  [H2] = sym("Amethyst Drop", "INV_Misc_Gem_Amethyst_02", "INV_Misc_Gem_Amethyst_01"),
  [H3] = sym("Peridot Drop", "INV_Misc_Gem_Emerald_02", "INV_Misc_Gem_Emerald_01"),
  [H4] = sym("Sapphire Drop", "INV_Misc_Gem_Sapphire_02", "INV_Misc_Gem_Sapphire_01"),
  [L1] = sym("Tel'Abim Apple", "INV_Misc_Food_19", "INV_Misc_Food_22"),
  [L2] = sym("Moonberry", "INV_Misc_Food_40", "INV_Misc_Food_41", "INV_Misc_Food_24", "INV_Misc_Herb_10"),
  [L3] = sym("Darkmoon Melon", "INV_Misc_Food_45", "INV_Misc_Food_22", "INV_Misc_Food_21"),
  [L4] = sym("Faire Grapes", "INV_Misc_Food_58", "INV_Misc_Food_57"),
  [L5] = sym("Tel'Abim Banana", "INV_Misc_Food_24", "INV_Misc_Food_23"),
  [SCAT] = sym("Darkmoon Balloon", "INV_Misc_Balloon_01", "INV_Misc_Ticket_Tarot_Madness", "INV_Misc_Ticket_Darkmoon_01", "INV_Misc_Orb_02"),
  [BOMB] = sym("Darkmoon Firework", "INV_Misc_MissileSmall_Red", "INV_Misc_Bomb_04", "Spell_Fire_Fireball"),
}

-- Scatter pays, x total bet, by count: 8-9, 10-11, 12+
G.Pays = {
  [H1] = { 10, 25, 50 },
  [H2] = { 2.5, 10, 25 },
  [H3] = { 2, 5, 15 },
  [H4] = { 1.5, 2, 12 },
  [L1] = { 1, 1.5, 10 },
  [L2] = { 0.8, 1.2, 8 },
  [L3] = { 0.5, 1, 5 },
  [L4] = { 0.4, 0.9, 4 },
  [L5] = { 0.25, 0.75, 2 },
}
G.SCAT_PAYS = { [4] = 3, [5] = 5, [6] = 100 }
function G.ScatPay(n) return n >= 4 and G.SCAT_PAYS[min(6, n)] or 0 end
local function payIndex(n)
  if n >= 12 then return 3 elseif n >= 10 then return 2 end
  return 1
end
function G.PayFor(s, n)
  if n < G.MIN_WIN then return 0 end
  return G.Pays[s][payIndex(n)] * G.Tune.payScale
end
G.FREE_SPINS = 10
G.RETRIGGER = 5

-- Firework multipliers and their weights (super free spins skip everything under 20x).
G.BOMB_VALUES = { 2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25, 50, 100, 250, 500, 1000 }

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  ante = { cost = 1.25, name = "Ante Bet" },
  buy = { cost = 100, name = "Buy Free Spins", buy = true },
  super = { cost = 500, name = "Buy Super Free Spins", buy = true },
}
G.MODE_ORDER = { "base", "ante", "buy", "super" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end

-- Tuned with tools/sim_faire.lua to Sweet Bonanza 1000 (96.53%, very high volatility, 25,000x).
G.Tune = {
  payScale = 2.72,     -- multiplies every sweet pay
  w = { 3, 5, 6, 7, 9, 10, 11, 12, 13 },  -- sweet weights per cell (base game)
  fsw = { 3, 5, 6, 7, 9, 10, 14, 18, 24 }, -- sweet weights per cell (free spins)
  scat = 1.25,         -- balloon weight per cell (base)
  anteScat = 1.59,     -- balloon weight per cell (ante bet; 2026-12-05: was 1.55, ante paid ~4 points under base)
  fsScat = 0.6,        -- balloon weight per cell (free spins)
  bomb = 1.65,         -- firework weight per cell (free spins)
  superBomb = 1.25,    -- firework weight per cell (super free spins)
  bombW = { 300, 220, 160, 120, 90, 70, 55, 40, 30, 22, 15, 6, 3, 1, 0.4, 0.15 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function drawCell(rng, st)
  local w = st.w
  local total = st.scat + st.bomb
  for i = 1, G.NPAY do total = total + w[i] end
  local x = rng() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  x = x - st.scat
  if x < 0 then return SCAT end
  return BOMB
end

local function drawBomb(rng, super)
  local bw = G.Tune.bombW
  local lo = super and 10 or 1 -- index of 20x
  local total = 0
  for i = lo, #bw do total = total + bw[i] end
  local x = rng() * total
  for i = lo, #bw do
    x = x - bw[i]
    if x < 0 then return G.BOMB_VALUES[i] end
  end
  return G.BOMB_VALUES[#bw]
end
G.DrawBomb = drawBomb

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

-- a cell: draw it, and give a firework its value (vals[c][r])
local function fill(rng, st, g, vals, c, r)
  local s = drawCell(rng, st)
  g[c][r] = s
  vals[c][r] = s == BOMB and drawBomb(rng, st.super) or nil
end

-- Wins: { sym, n, cells, x } for every sweet with 8+ on the screen.
function G.Wins(g)
  local list = {}
  for s = 1, G.NPAY do
    local cells = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if g[c][r] == s then cells[#cells + 1] = { c, r } end
      end
    end
    if #cells >= G.MIN_WIN then
      list[#list + 1] = { sym = s, n = #cells, cells = cells, x = G.PayFor(s, #cells) }
    end
  end
  return list
end

---------------------------------------------------------------------------
-- One spin: the drop and every tumble. Returns the spin's win (fireworks and
-- balloon pay included) and its balloon count.
---------------------------------------------------------------------------

local function playSpin(rng, steps, st)
  local g, vals = newGrid(), newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do fill(rng, st, g, vals, c, r) end
  end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g), vals = copyGrid(vals) }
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
    for c = 1, G.COLS do
      local keep, kv, nk = {}, {}, 0
      for r = G.ROWS, 1, -1 do
        if not gone[c * 10 + r] then nk = nk + 1 keep[nk] = g[c][r] kv[nk] = vals[c][r] end
      end
      local d = G.ROWS
      for k = 1, nk do g[c][d] = keep[k] vals[c][d] = kv[k] d = d - 1 end
      for r = d, 1, -1 do fill(rng, st, g, vals, c, r) end
    end
    steps[#steps + 1] = { type = "tumble", wins = wins, win = x, total = win, removed = removed, grid = copyGrid(g), vals = copyGrid(vals) }
  end
  -- fireworks multiply the tumbles' win
  local mult, bombs = 0, {}
  if win > 0 then
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if g[c][r] == BOMB then
          mult = mult + vals[c][r]
          bombs[#bombs + 1] = { c, r, vals[c][r] }
        end
      end
    end
  end
  local lineWin = win
  if mult > 0 then
    win = win * mult
    steps[#steps + 1] = { type = "bombs", bombs = bombs, mult = mult, before = lineWin, win = win }
  end
  local scats = count(g, SCAT)
  local sp = st.fs and 0 or G.ScatPay(scats)
  win = win + sp
  return win, scats, sp
end

local function freeSpins(rng, steps, spins, super)
  local T = G.Tune
  local st = { w = T.fsw, scat = T.fsScat, bomb = super and T.superBomb or T.bomb, super = super, fs = true }
  local left, played, total = spins, 0, 0
  steps[#steps + 1] = { type = "fs_start", spins = spins, super = super }
  while left > 0 and total < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left }
    local win, scats = playSpin(rng, steps, st)
    local add = scats >= 3 and G.RETRIGGER or 0
    left = left + add
    total = total + win
    steps[#steps + 1] = { type = "spin_end", win = win, scats = scats, add = add, left = left, total = total, fs = true }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / ante / buy / super.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local steps = { { type = "start", mode = mode } }
  local total, spins = 0, 0
  if G.MODES[mode].buy then
    steps[#steps + 1] = { type = "bought" }
    spins = G.FREE_SPINS
  else
    local st = { w = T.w, scat = mode == "ante" and T.anteScat or T.scat, bomb = 0 }
    local win, scats, sp = playSpin(rng, steps, st)
    spins = scats >= 4 and G.FREE_SPINS or 0
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, scats = scats, scatPay = sp, trigger = spins > 0, spins = spins, total = total }
  end
  if spins > 0 then total = total + freeSpins(rng, steps, spins, mode == "super") end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = G.MODES[mode].buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
