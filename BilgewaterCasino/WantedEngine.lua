-- Westfall's Most Wanted: game math, on Wanted Dead or a Wild's rules.
--
-- 5 reels x 5 rows, 15 fixed paylines, 3+ of a kind from the leftmost reel pay.
-- WILDS stand in for every paying symbol.
-- DUEL REELS: a VS symbol (reels 2-4) that is part of a win expands to fill its
-- reel, turns it wild and reveals a multiplier from x2 to x100. Several duel reels
-- on one winning line add their multipliers together, then multiply the line.
-- Three bonus symbols, 3+ of one kind anywhere start its bonus:
--   DEEPRUN HEIST (Great Train Robbery): 10 free spins, every wild that lands
--     sticks for the rest of the round.
--   DUEL AT SENTINEL HILL (Duel at Dawn): 10 free spins, duel symbols land far more
--     often.
--   DEAD MAN'S HAND: 3 respins collecting wilds (up to 20) and multipliers (up to
--     x31); every new one resets the respins to 3. Then 3 showdown spins: the
--     collected wilds are dealt onto the grid and every win is multiplied.
-- Each bonus can be bought: 80x / 200x / 400x. Max win 12,500x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.WantedEngine = G
G.ID = "wanted"
G.NAME = "Westfall's Most Wanted"
ns.RegisterGame(G, {
  name = "Most Wanted", by = "Westfall's",
  icon = { "Interface\\Icons\\INV_Misc_Bandana_03", "Interface\\Icons\\INV_Misc_Note_01", "Interface\\Icons\\INV_Misc_Bag_10" },
  blurb = "The Defias on a 5x5, 15-line board: duel reels turn wild with multipliers up to x100, a sticky-wild Deeprun Heist, a Duel at Sentinel Hill and the Dead Man's Hand showdown. Every bonus can be bought.",
  tagline = "Duel reels turn wild with up to x100. Three bounty bonuses and the Dead Man's Hand showdown.",
  tags = { "paylines", "lines", "wilds", "sticky wilds", "expanding wilds", "wild reels", "duel", "vs", "multipliers", "free spins",
    "bonus buy", "feature buy", "hold and win", "western", "outlaw", "bandit", "defias", "westfall", "vancleef", "wanted" },
  rtp = "96.38%", volatility = "High", maxWin = 12500, color = { 0.85, 0.3, 0.2 }, buy = true, modes = true,
})
G.MAX_WIN_X = 12500
G.COLS, G.ROWS = 5, 5
G.MAX_WILDS = 20
G.MAX_MULT = 31

-- symbols: 1-5 high, 6-10 low, then the specials
local WILD, VS, HEIST, DUEL, DEAD = 11, 12, 13, 14, 15
G.WILD, G.VS, G.HEIST, G.DUEL, G.DEAD = WILD, VS, HEIST, DUEL, DEAD
G.PAYING = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [1] = sym("Defias Blunderbuss", "INV_Weapon_Rifle_01", "INV_Weapon_Rifle_02", "INV_Misc_Gem_Ruby_01"),
  [2] = sym("Westfall Moonshine", "INV_Drink_07", "INV_Drink_04", "INV_Drink_05", "INV_Potion_01"),
  [3] = sym("Sack of Stolen Gold", "INV_Misc_Bag_10", "INV_Misc_Coin_02", "INV_Misc_Bag_07"),
  [4] = sym("Defias Bandit", "INV_Misc_Bandana_01", "INV_Misc_Bandana_03", "Ability_Rogue_Disguise", "INV_Misc_Head_Human_01"),
  [5] = sym("Harvest Golem Skull", "Ability_Mount_MechaStrider", "INV_Misc_Gear_02", "INV_Misc_Bone_ElfSkull_01"),
  [6] = sym("Gold Coin", "INV_Misc_Coin_18", "INV_Misc_Coin_01", "INV_Misc_Coin_02"),
  [7] = sym("Silver Coin", "INV_Misc_Coin_03", "INV_Misc_Coin_04"),
  [8] = sym("Copper Coin", "INV_Misc_Coin_05", "INV_Misc_Coin_06"),
  [9] = sym("Westfall Stew", "INV_Misc_Bowl_01", "INV_Misc_Food_15", "INV_Misc_Food_02"),
  [10] = sym("Westfall Wheat", "INV_Misc_Herb_11", "INV_Misc_Herb_07"),
  [WILD] = sym("Wanted Poster", "INV_Misc_Note_01", "INV_Misc_Note_02", "INV_Scroll_03"),
  [VS] = sym("Duel", "Ability_DualWield", "Ability_Warrior_Challange", "INV_Sword_04"),
  [HEIST] = sym("Deeprun Heist", "INV_Gizmo_02", "INV_Misc_Gear_01", "Trade_Engineering"),
  [DUEL] = sym("Duel at Sentinel Hill", "Ability_Warrior_Challange", "INV_Sword_04", "Ability_Parry"),
  [DEAD] = sym("Dead Man's Hand", "INV_Misc_Ticket_Tarot_Stack_01", "Spell_Shadow_DeathPact", "INV_Misc_Bone_HumanSkull_01"),
}

-- pays for 3 / 4 / 5 of a kind (x bet, before payScale)
G.Pays = {
  [1] = { 2, 10, 20 },
  [2] = { 1, 5, 10 },
  [3] = { 1, 5, 10 },
  [4] = { 0.5, 2.5, 5 },
  [5] = { 0.5, 2.5, 5 },
  [6] = { 0.1, 0.5, 1 },
  [7] = { 0.1, 0.5, 1 },
  [8] = { 0.1, 0.5, 1 },
  [9] = { 0.1, 0.5, 1 },
  [10] = { 0.1, 0.5, 1 },
  [WILD] = { 2, 10, 20 },
}

-- 15 lines: the row on each reel (1 = top)
G.LINES = {
  { 1, 1, 1, 1, 1 }, { 2, 2, 2, 2, 2 }, { 3, 3, 3, 3, 3 }, { 4, 4, 4, 4, 4 }, { 5, 5, 5, 5, 5 },
  { 1, 2, 3, 2, 1 }, { 5, 4, 3, 4, 5 }, { 2, 3, 4, 3, 2 }, { 4, 3, 2, 3, 4 }, { 2, 1, 1, 1, 2 },
  { 4, 5, 5, 5, 4 }, { 3, 2, 1, 2, 3 }, { 3, 4, 5, 4, 3 }, { 1, 2, 2, 2, 1 }, { 5, 4, 4, 4, 5 },
}

G.FREE_SPINS = 10
G.SHOWDOWN_SPINS = 3
G.RESPINS = 3
G.FEATURES = {
  heist = { name = "Deeprun Heist", sym = HEIST },
  duel = { name = "Duel at Sentinel Hill", sym = DUEL },
  dead = { name = "Dead Man's Hand", sym = DEAD },
}

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  heist = { cost = 80, name = "Buy the Deeprun Heist", buy = true, feature = "heist" },
  duel = { cost = 200, name = "Buy the Duel at Sentinel Hill", buy = true, feature = "duel" },
  dead = { cost = 400, name = "Buy the Dead Man's Hand", buy = true, feature = "dead" },
}
G.MODE_ORDER = { "base", "heist", "duel", "dead" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end

-- duel multipliers: { value, weight }
G.VS_MULTS = { { 2, 30 }, { 3, 22 }, { 4, 16 }, { 5, 12 }, { 10, 8 }, { 15, 5 }, { 20, 3.5 }, { 25, 2 }, { 50, 1 }, { 100, 0.5 } }
-- Dead Man's Hand multiplier coins: { +value, weight }
G.DMH_MULTS = { { 1, 60 }, { 2, 25 }, { 3, 10 }, { 5, 5 } }

-- Tuned with tools/sim_wanted.lua to Wanted Dead or a Wild (96.38%, high, 12,500x;
-- buys 80x / 200x / 400x at 96.27% / 96.33% / 96.43%), 1.9M spins and 72k buys over 24 seeds:
--   base ~96.5% (two 960k-spin runs: 95.0% and 98.0%; the 12,500x tail swings):
--     lines ~61% (duel reels ~44%), heist ~14.5%, duel ~11.5%, dead ~9%; hit rate ~22%
--     heist 1 in ~520, duel 1 in ~1,700, dead man's hand 1 in ~3,800
--   buys average 77x / 192x / 384x (96.3% / 95.8% / 95.8%)
G.Tune = {
  payScale = 1.8,
  -- symbol weights per cell: 1-10 then WILD
  w = { 4, 5, 5, 7, 7, 11, 11, 12, 12, 12, 0.9 },
  vs = 0.0346,        -- chance per reel (2-4) of a duel symbol, base game and heist
  duelVs = 0.241,     -- in the Duel at Sentinel Hill
  heistWild = 2.75,   -- wild weight in the Deeprun Heist
  bonus = { heist = 0.06, duel = 0.04, dead = 0.03 }, -- chance per reel of each bonus symbol
  dmhWild = 0.0268,   -- chance per cell per respin of a wild coin
  dmhMult = 0.017,    -- ... of a multiplier coin
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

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

local function pick(rng, list)
  local total = 0
  for i = 1, #list do total = total + list[i][2] end
  local x = rng() * total
  for i = 1, #list do
    x = x - list[i][2]
    if x < 0 then return list[i][1] end
  end
  return list[#list][1]
end

local function drawCell(rng, w)
  local total = 0
  for i = 1, 11 do total = total + w[i] end
  local x = rng() * total
  for i = 1, 11 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 10
end

local function isWild(s) return s == WILD or s == VS end

-- One line: the leftmost run and its pay. reels[c] = multiplier of an expanded duel
-- reel (its cells are wild). Returns n, sym, base pay, multiplier sum, duel cells.
local function lineWin(g, reels, line)
  local s, n = nil, 0
  local wildRun = 0
  for c = 1, G.COLS do
    local x = reels[c] and WILD or g[c][line[c]]
    if isWild(x) then
      n = n + 1
      if s == nil then wildRun = n end
    elseif x <= 10 and (s == nil or s == x) then
      s = s or x
      n = n + 1
    else
      break
    end
  end
  local best, bs, bn = 0, nil, 0
  if s and n >= 3 then best, bs, bn = G.Pays[s][n - 2], s, n end
  if wildRun >= 3 and G.Pays[WILD][wildRun - 2] > best then best, bs, bn = G.Pays[WILD][wildRun - 2], WILD, wildRun end
  if best <= 0 then return 0 end
  local mult, duels = 0, nil
  for c = 1, bn do
    if reels[c] then mult = mult + reels[c] end
    if g[c][line[c]] == VS and not reels[c] then
      duels = duels or {}
      duels[#duels + 1] = c
    end
  end
  return bn, bs, best * G.Tune.payScale, mult, duels
end

-- Evaluate a grid: duel symbols in wins expand (and may make new wins), until
-- nothing changes. Returns the wins, their total, and the expansions in order.
function G.Evaluate(g, rng)
  local reels, expands = {}, {}
  while true do
    local grew = false
    for li = 1, #G.LINES do
      local n, _, _, _, duels = lineWin(g, reels, G.LINES[li])
      if n > 0 and duels then
        for _, c in ipairs(duels) do
          if not reels[c] then
            reels[c] = rng and pick(rng, G.VS_MULTS) or 2
            expands[#expands + 1] = { c = c, mult = reels[c] }
            grew = true
          end
        end
      end
    end
    if not grew then break end
  end
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local n, s, pay, mult = lineWin(g, reels, G.LINES[li])
    if n > 0 then
      local x = pay * max(1, mult)
      wins[#wins + 1] = { line = li, sym = s, n = n, base = pay, mult = mult, x = x }
      total = total + x
    end
  end
  return wins, total, expands
end

-- Fill a grid. o: { w, vs, bonus (per-reel chances or nil), sticky (grid of wilds) }
local function fill(rng, o)
  local g = newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do g[c][r] = drawCell(rng, o.w) end
  end
  if o.vs > 0 then
    for c = 2, 4 do
      if rng() < o.vs then g[c][1 + floor(rng() * G.ROWS)] = VS end
    end
  end
  if o.bonus then
    for c = 1, G.COLS do
      local x = rng()
      local kind
      if x < o.bonus.heist then kind = HEIST
      elseif x < o.bonus.heist + o.bonus.duel then kind = DUEL
      elseif x < o.bonus.heist + o.bonus.duel + o.bonus.dead then kind = DEAD end
      if kind then
        local r = 1 + floor(rng() * G.ROWS)
        if g[c][r] ~= VS then g[c][r] = kind end
      end
    end
  end
  if o.sticky then
    for c = 1, G.COLS do for r = 1, G.ROWS do if o.sticky[c][r] then g[c][r] = WILD end end end
  end
  return g
end

-- one spin on the reels: steps reels, expand..., wins
local function playSpin(rng, steps, o, mult)
  local g = fill(rng, o)
  steps[#steps + 1] = { type = "reels", grid = copyGrid(g) }
  local wins, win, expands = G.Evaluate(g, rng)
  for _, e in ipairs(expands) do steps[#steps + 1] = { type = "expand", c = e.c, mult = e.mult } end
  if mult and mult > 1 then
    for _, w in ipairs(wins) do w.x = w.x * mult end
    win = win * mult
  end
  if #wins > 0 then steps[#steps + 1] = { type = "wins", wins = wins, win = win, mult = mult } end
  return win, g
end

local function countBonus(g)
  local n = { heist = 0, duel = 0, dead = 0 }
  for c = 1, G.COLS do
    for r = 1, G.ROWS do
      local s = g[c][r]
      if s == HEIST then n.heist = n.heist + 1 elseif s == DUEL then n.duel = n.duel + 1 elseif s == DEAD then n.dead = n.dead + 1 end
    end
  end
  return n
end
G.CountBonus = countBonus

---------------------------------------------------------------------------
-- The bonuses
---------------------------------------------------------------------------

local function freeSpins(rng, steps, feature)
  local T = G.Tune
  local total = 0
  local sticky = feature == "heist" and newGrid() or nil
  local w = T.w
  if feature == "heist" then
    w = {}
    for i = 1, 11 do w[i] = T.w[i] end
    w[11] = T.heistWild
  end
  steps[#steps + 1] = { type = "fs_start", feature = feature, spins = G.FREE_SPINS }
  for n = 1, G.FREE_SPINS do
    steps[#steps + 1] = { type = "fs_spin", feature = feature, n = n, left = G.FREE_SPINS - n }
    local win, g = playSpin(rng, steps, { w = w, vs = feature == "duel" and T.duelVs or T.vs, sticky = sticky })
    local stuck
    if sticky then
      for c = 1, G.COLS do
        for r = 1, G.ROWS do
          if g[c][r] == WILD and not sticky[c][r] then
            sticky[c][r] = true
            stuck = stuck or {}
            stuck[#stuck + 1] = { c, r }
          end
        end
      end
    end
    total = total + win
    steps[#steps + 1] = { type = "spin_end", win = win, total = total, fs = true, stuck = stuck }
    if total >= G.MAX_WIN_X then break end
  end
  steps[#steps + 1] = { type = "fs_end", feature = feature, total = total, spins = G.FREE_SPINS }
  return total
end

local function deadMansHand(rng, steps)
  local T = G.Tune
  local taken = newGrid()
  local wilds, mult, left = 0, 1, G.RESPINS
  steps[#steps + 1] = { type = "fs_start", feature = "dead", spins = G.RESPINS }
  local n = 0
  while left > 0 do
    n = n + 1
    left = left - 1
    local got = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if not taken[c][r] then
          local x = rng()
          if x < T.dmhWild then
            if wilds < G.MAX_WILDS then
              wilds = wilds + 1
              taken[c][r] = true
              got[#got + 1] = { c, r, "wild" }
            end
          elseif x < T.dmhWild + T.dmhMult then
            if mult < G.MAX_MULT then
              local v = min(pick(rng, G.DMH_MULTS), G.MAX_MULT - mult)
              mult = mult + v
              taken[c][r] = true
              got[#got + 1] = { c, r, v }
            end
          end
        end
      end
    end
    if #got > 0 then left = G.RESPINS end
    steps[#steps + 1] = { type = "collect", n = n, got = got, wilds = wilds, mult = mult, left = left }
    if wilds >= G.MAX_WILDS and mult >= G.MAX_MULT then break end
  end
  steps[#steps + 1] = { type = "showdown", wilds = wilds, mult = mult, spins = G.SHOWDOWN_SPINS }
  local total = 0
  for s = 1, G.SHOWDOWN_SPINS do
    steps[#steps + 1] = { type = "fs_spin", feature = "dead", n = s, left = G.SHOWDOWN_SPINS - s }
    -- deal the collected wilds onto random cells
    local cells = {}
    for c = 1, G.COLS do for r = 1, G.ROWS do cells[#cells + 1] = { c, r } end end
    local placed = newGrid()
    for k = 1, min(wilds, #cells) do
      local j = k + floor(rng() * (#cells - k + 1))
      cells[k], cells[j] = cells[j], cells[k]
      placed[cells[k][1]][cells[k][2]] = true
    end
    local win = playSpin(rng, steps, { w = T.w, vs = 0, sticky = placed }, mult)
    total = total + win
    steps[#steps + 1] = { type = "spin_end", win = win, total = total, fs = true }
    if total >= G.MAX_WIN_X then break end
  end
  steps[#steps + 1] = { type = "fs_end", feature = "dead", total = total, spins = G.SHOWDOWN_SPINS, wilds = wilds, mult = mult }
  return total
end

local function bonus(rng, steps, feature)
  if feature == "dead" then return deadMansHand(rng, steps) end
  return freeSpins(rng, steps, feature)
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / heist / duel / dead (the last three buy that bonus).
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local steps = { { type = "start", mode = mode } }
  local total, feature = 0, nil
  if G.MODES[mode].buy then
    feature = G.MODES[mode].feature
    steps[#steps + 1] = { type = "bought", feature = feature }
  else
    local win, g = playSpin(rng, steps, { w = T.w, vs = T.vs, bonus = T.bonus })
    local n = countBonus(g)
    if n.dead >= 3 then feature = "dead" elseif n.duel >= 3 then feature = "duel" elseif n.heist >= 3 then feature = "heist" end
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, bonus = n, trigger = feature, total = total }
  end
  if feature then total = total + bonus(rng, steps, feature) end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = G.MODES[mode].buy or false, mode = mode, feature = feature }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
