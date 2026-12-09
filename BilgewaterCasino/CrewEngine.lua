-- Kel'Thuzad's Plague Crew: game math, on Chaos Crew 2's rules (Hacksaw Gaming).
--
-- 5 reels x 5 rows, 19 fixed lines, 3+ of a kind from the left.
-- MR. BIGGLESWORTH is wild and carries a multiplier (x2-x20); several in one win
-- multiply each other.
-- EPIC DROP: at random a base spin turns into one bonus spin with at least 5 skulls
-- and cats on it, and pays what they make.
-- 3 / 4 NAXXRAMAS SIGILS start the BONUS / SUPER BONUS: special reels with a
-- multiplier over each reel (starting at 1x) and 3 respins, reset whenever
-- something lands.
--   Plague Skull: adds 1x-100x to the multiplier above it.
--   Bigglesworth: multiplies the multiplier above it x2-x20.
--   Sticky ones stay and act again every spin. Epic ones act on every reel.
-- At the end every reel multiplier is added up and paid. The Super Bonus starts with
-- at least 7 symbols on its first spin.
-- A FAVOUR OF KEL'THUZAD with the sigils plays the bonus three times and pays the best.
-- Modes: Bonus Hunt (5x, 10x the bonus), Epic Drop spins (200x, 15+ symbols),
-- buys: Bonus 100x, Super 250x, Best of Bonus 200x, Best of Super 500x. Max 20,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.CrewEngine = G
G.ID = "crew"
G.NAME = "Kel'Thuzad's Plague Crew"
ns.RegisterGame(G, {
  name = "Plague Crew", by = "Kel'Thuzad's",
  icon = { "Interface\\Icons\\INV_Pet_Cats_WhiteKitten", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", "Interface\\Icons\\Spell_Shadow_RaiseDead" },
  blurb = "Mr. Bigglesworth runs wild over 19 lines with multipliers up to x20. Epic Drops and the Naxxramas bonus pile skulls and cats onto reel multipliers that add up at the end. Best-of bonuses, bonus hunt and five buys.",
  tagline = "Bigglesworth runs wild with up to x20. Epic Drops and the Naxxramas bonus stack reel multipliers.",
  tags = { "lines", "wild multipliers", "multipliers", "bonus", "bonus game", "respins", "sticky", "bonus buy", "feature buy", "bonus hunt",
    "best of", "epic drop", "cat", "skulls", "undead", "naxxramas", "kel'thuzad", "scourge", "punk" },
  rtp = "96.27%", volatility = "High", maxWin = 20000, color = { 0.55, 0.9, 1 }, buy = true, modes = true,
})
G.MAX_WIN_X = 20000
G.COLS, G.ROWS = 5, 5

-- Symbols
local T1, H1, H2, M1, M2, L1, L2, L3, L4, L5 = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
local WILD, SCAT, BEST = 11, 12, 13
G.WILD, G.SCAT, G.BEST = WILD, SCAT, BEST
G.NPAY = 10

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [T1] = sym("Kel'Thuzad's Phylactery", "INV_Trinket_Naxxramas06", "INV_Misc_Gem_Bloodstone_02", "INV_Trinket_Naxxramas01"),
  [H1] = sym("Plague Cauldron", "INV_Misc_Cauldron_Shadow", "INV_Misc_Cauldron_Nature", "Spell_Shadow_PlagueCloud"),
  [H2] = sym("Frozen Rune", "INV_Misc_Rune_06", "INV_Misc_FrostEmblem_01", "INV_Misc_Rune_01"),
  [M1] = sym("Abomination Hook", "INV_Misc_Bone_07", "INV_Misc_Bone_05", "INV_Misc_Bone_01"),
  [M2] = sym("Ghoul Head", "INV_Misc_Head_Undead_01", "INV_Misc_Head_Undead_02"),
  [L1] = sym("Bone Fragments", "INV_Misc_Bone_03", "INV_Misc_Bone_02"),
  [L2] = sym("Necrotic Rune", "INV_Misc_Rune_04", "INV_Misc_Rune_05"),
  [L3] = sym("Shadow Candle", "INV_Misc_Candle_02", "INV_Misc_Candle_01"),
  [L4] = sym("Scourge Talisman", "INV_Jewelry_Talisman_05", "INV_Jewelry_Talisman_01"),
  [L5] = sym("Abomination Stitches", "INV_Misc_MonsterScales_08", "INV_Misc_MonsterScales_01"),
  [WILD] = sym("Mr. Bigglesworth", "INV_Pet_Cats_WhiteKitten", "INV_Pet_Cats_SilverTabbyCat", "Ability_Hunter_Pet_Cat"),
  [SCAT] = sym("Naxxramas Sigil", "Spell_Shadow_RaiseDead", "Spell_Shadow_DeathCoil", "INV_Misc_Rune_08"),
  [BEST] = sym("Favour of Kel'Thuzad", "INV_Misc_FrostEmblem_01", "Spell_Frost_FrostShock", "INV_Trinket_Naxxramas02"),
}
-- Bonus reel symbols: kind, sticky, epic
G.BonusSyms = {
  skull = sym("Plague Skull", "INV_Misc_Bone_HumanSkull_01", "INV_Misc_Bone_Skull_01"),
  cat = sym("Bigglesworth", "INV_Pet_Cats_SilverTabbyCat", "INV_Pet_Cats_WhiteKitten", "Ability_Hunter_Pet_Cat"),
}

-- Line pays, x bet, for 3 / 4 / 5.
G.Pays = {
  [T1] = { 2, 5, 10 },
  [H1] = { 1, 3, 7.5 }, [H2] = { 1, 3, 7.5 },
  [M1] = { 0.5, 2, 5 }, [M2] = { 0.5, 2, 5 },
}
for s = L1, L5 do G.Pays[s] = { 0.1, 0.5, 2 } end
function G.PayFor(s, n)
  if n < 3 then return 0 end
  return G.Pays[s][n - 2] * G.Tune.payScale
end

-- 19 lines on 5 rows (row per reel).
G.LINES = {
  { 1, 1, 1, 1, 1 }, { 2, 2, 2, 2, 2 }, { 3, 3, 3, 3, 3 }, { 4, 4, 4, 4, 4 }, { 5, 5, 5, 5, 5 },
  { 1, 2, 3, 2, 1 }, { 5, 4, 3, 4, 5 }, { 2, 3, 4, 3, 2 }, { 4, 3, 2, 3, 4 },
  { 1, 2, 3, 4, 5 }, { 5, 4, 3, 2, 1 }, { 3, 2, 1, 2, 3 }, { 3, 4, 5, 4, 3 },
  { 2, 1, 1, 1, 2 }, { 4, 5, 5, 5, 4 }, { 1, 1, 2, 3, 3 }, { 5, 5, 4, 3, 3 },
  { 2, 3, 2, 3, 2 }, { 4, 3, 4, 3, 4 },
}

G.WILD_MULTS = { 2, 3, 4, 5, 10, 20 }
G.SKULL_VALUES = { 1, 2, 3, 4, 5, 10, 15, 20, 25, 50, 100 }
G.CAT_VALUES = { 2, 3, 4, 5, 10, 20 }
G.RESPINS = 3

G.BONUS = {
  { name = "Bonus" },
  { name = "Super Bonus" },
}

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  hunt = { cost = 5, name = "Bonus Hunt" },
  epic = { cost = 200, name = "Epic Drop Spins" },
  buy = { cost = 100, name = "Buy Bonus", buy = 1 },
  buy2 = { cost = 250, name = "Buy Super Bonus", buy = 2 },
  best = { cost = 200, name = "Buy Best of Bonus", buy = 1, best = true },
  best2 = { cost = 500, name = "Buy Best of Super Bonus", buy = 2, best = true },
}
G.MODE_ORDER = { "base", "hunt", "epic", "buy", "buy2", "best", "best2" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end
G.BUY_COST = 100

-- Tuned with tools/sim_crew.lua to Chaos Crew 2 (96.27%, high volatility, 20,000x).
G.Tune = {
  payScale = 1.62,
  w = { 2, 3, 3, 4, 4, 9, 9, 10, 10, 10 },
  wild = 1.2, scat = 0.675, huntScat = 1.85, best = 0.25,
  wildW = { 40, 25, 15, 10, 6, 2 },
  epic = 0.004,              -- chance a base spin becomes an Epic Drop
  -- bonus reels: chance a free cell lands something, and what it is
  land = 0.017, epicLand = 0.63,
  -- landing chance per bonus kind: Bonus, Super, and their best-of versions
  bonusLand = { ["1"] = 0.0172, ["2"] = 0.0210, best1 = 0.0157, best2 = 0.0185 },
  kindW = { skull = 60, cat = 8, sskull = 2, scat = 0.15, eskull = 3, ecat = 0.3, esskull = 0.1, escat = 0.01 },
  skullW = { 30, 22, 15, 10, 8, 6, 3, 2.5, 1.5, 0.6, 0.2 },
  catW = { 40, 25, 15, 10, 6, 2 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function pick(rng, w)
  local total = 0
  for i = 1, #w do total = total + w[i] end
  local x = rng() * total
  for i = 1, #w do
    x = x - w[i]
    if x < 0 then return i end
  end
  return #w
end

local function drawCell(rng, st)
  local w = st.w
  local total = st.wild + st.scat + st.best
  for i = 1, G.NPAY do total = total + w[i] end
  local x = rng() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  x = x - st.wild
  if x < 0 then return WILD end
  x = x - st.scat
  if x < 0 then return SCAT end
  return BEST
end

local function newGrid()
  local g = {}
  for c = 1, G.COLS do g[c] = {} end
  return g
end

local function count(g, s)
  local n = 0
  for c = 1, G.COLS do for r = 1, G.ROWS do if g[c][r] == s then n = n + 1 end end end
  return n
end

-- Line wins: { line, sym, n, mult, x }. A wild-only line pays as the phylactery.
function G.EvalLines(g, mults)
  local wins, total = {}, 0
  for li, line in ipairs(G.LINES) do
    local s
    for c = 1, G.COLS do
      local v = g[c][line[c]]
      if v ~= WILD then s = v break end
    end
    if not s then s = T1 end
    if s <= G.NPAY then
      local n, m = 0, 1
      for c = 1, G.COLS do
        local v = g[c][line[c]]
        if v == s or v == WILD then
          n = n + 1
          if v == WILD then m = m * ((mults and mults[c][line[c]]) or 1) end
        else
          break
        end
      end
      if n >= 3 then
        local x = G.PayFor(s, n) * m
        wins[#wins + 1] = { line = li, sym = s, n = n, mult = m, x = x }
        total = total + x
      end
    end
  end
  return wins, total
end

---------------------------------------------------------------------------
-- The bonus reels. meters start at `start` on every reel; returns the pay and the
-- list of spins for the UI. force: the first spin drops at least that many symbols.
---------------------------------------------------------------------------

local KINDS = { "skull", "cat", "sskull", "scat", "eskull", "ecat", "esskull", "escat" }
local KIND_INFO = {
  skull = { "skull" }, cat = { "cat" },
  sskull = { "skull", sticky = true }, scat = { "cat", sticky = true },
  eskull = { "skull", epic = true }, ecat = { "cat", epic = true },
  esskull = { "skull", sticky = true, epic = true }, escat = { "cat", sticky = true, epic = true },
}
G.KIND_INFO = KIND_INFO

-- plain: only an ordinary skull or cat (the guaranteed drops)
local function drawBonusSym(rng, plain)
  local T = G.Tune
  local w = {}
  for i, k in ipairs(KINDS) do w[i] = (not plain or i <= 2) and T.kindW[k] or 0 end
  local kind = KINDS[pick(rng, w)]
  local info = KIND_INFO[kind]
  local val = info[1] == "skull" and G.SKULL_VALUES[pick(rng, T.skullW)] or G.CAT_VALUES[pick(rng, T.catW)]
  return { kind = kind, base = info[1], sticky = info.sticky, epic = info.epic, val = val }
end

function G.PlayBonus(rng, start, force, maxSpins, land)
  local T = G.Tune
  land = land or T.land
  local meters = {}
  for c = 1, G.COLS do meters[c] = start end
  local sticky = newGrid()
  local spins, left = {}, G.RESPINS
  local first = true
  local played = 0
  while left > 0 and played < (maxSpins or 200) do
    left = left - 1
    played = played + 1
    -- what lands this spin
    local landed = newGrid()
    local nNew = 0
    local free = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if not sticky[c][r] then
          free[#free + 1] = { c, r }
          if rng() < land then landed[c][r] = drawBonusSym(rng) nNew = nNew + 1 end
        end
      end
    end
    if first and force and nNew < force then
      -- top up to the guaranteed count, on free cells in a fixed order
      local open = {}
      for _, p in ipairs(free) do if not landed[p[1]][p[2]] then open[#open + 1] = p end end
      while nNew < force and #open > 0 do
        local k = 1 + floor(rng() * #open)
        local p = table.remove(open, k)
        landed[p[1]][p[2]] = drawBonusSym(rng, true)
        nNew = nNew + 1
      end
    end
    first = false
    -- everything acting this spin: sticky ones from before, plus the new landings
    local acting = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        local b = sticky[c][r] or landed[c][r]
        if b then acting[#acting + 1] = { c, r, b } end
      end
    end
    local before = {}
    for c = 1, G.COLS do before[c] = meters[c] end
    -- skulls add, then cats multiply (reel ones before epic ones)
    for pass = 1, 4 do
      local wantBase = (pass <= 2) and "skull" or "cat"
      local wantEpic = (pass == 2 or pass == 4)
      for _, a in ipairs(acting) do
        local b = a[3]
        if b.base == wantBase and (b.epic and true or false) == wantEpic then
          for c = 1, G.COLS do
            if b.epic or c == a[1] then
              if b.base == "skull" then meters[c] = meters[c] + b.val else meters[c] = meters[c] * b.val end
              meters[c] = min(meters[c], G.MAX_WIN_X)
            end
          end
        end
      end
    end
    -- record, then keep the sticky ones
    local cells = {}
    for _, a in ipairs(acting) do
      local b = a[3]
      cells[#cells + 1] = { a[1], a[2], b.kind, b.val, new = landed[a[1]][a[2]] and true or false }
      if b.sticky then sticky[a[1]][a[2]] = b end
    end
    local m = {}
    for c = 1, G.COLS do m[c] = meters[c] end
    if nNew > 0 then left = G.RESPINS end
    spins[#spins + 1] = { cells = cells, before = before, meters = m, left = left, landed = nNew }
  end
  local pay = 0
  for c = 1, G.COLS do pay = pay + meters[c] end
  return min(pay, G.MAX_WIN_X), spins
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

local function bonusRound(rng, steps, bonus, best)
  local plays = best and 3 or 1
  local results = {}
  local top = 0
  for k = 1, plays do
    local key = (best and "best" or "") .. bonus
    local pay, spins = G.PlayBonus(rng, 1, bonus == 2 and 7 or nil, nil, G.Tune.bonusLand[key])
    results[k] = { pay = pay, spins = spins }
    if pay > top then top = pay end
  end
  steps[#steps + 1] = { type = "bonus", bonus = bonus, best = best, rounds = results, pay = top }
  return top
end

-- mode: base / hunt / epic / buy / buy2 / best / best2.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local M = G.MODES[mode]
  local steps = { { type = "start", mode = mode } }
  local total = 0
  if M.buy then
    steps[#steps + 1] = { type = "bought", bonus = M.buy, best = M.best }
    total = bonusRound(rng, steps, M.buy, M.best)
  else
    local isEpic = mode == "epic" or rng() < T.epic
    if isEpic then
      local pay, spins = G.PlayBonus(rng, 0, mode == "epic" and 15 or 5, 1, mode == "epic" and T.epicLand or T.land)
      steps[#steps + 1] = { type = "epic", pay = pay, spins = spins }
      total = pay
    else
      local st = { w = T.w, wild = T.wild, scat = mode == "hunt" and T.huntScat or T.scat, best = T.best }
      local g, mults = newGrid(), newGrid()
      for c = 1, G.COLS do
        for r = 1, G.ROWS do
          g[c][r] = drawCell(rng, st)
          if g[c][r] == WILD then mults[c][r] = G.WILD_MULTS[pick(rng, T.wildW)] end
        end
      end
      local wins, x = G.EvalLines(g, mults)
      local scats, bests = count(g, SCAT), count(g, BEST)
      local bonus = scats >= 4 and 2 or scats >= 3 and 1 or nil
      local best = bonus and bests > 0 or false
      steps[#steps + 1] = { type = "spin", grid = g, mults = mults, wins = wins, win = x, scats = scats, bests = bests, trigger = bonus, best = best }
      total = x
      if bonus then total = total + bonusRound(rng, steps, bonus, best) end
    end
  end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = M.buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
