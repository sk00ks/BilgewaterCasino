-- Genn Greymane's Gilneas Moonrage: game math. The house's own design (it was the
-- first Spirit Wolves, before that game moved to the original's rules).
--
-- 5 reels x 4 rows, 50 fixed lines, left to right. Every symbol sits on the reel
-- strips in tall stacks. The Worgen is wild (stacked, reels 2-4). A Moonrage Howl
-- can turn a whole reel wild. 3 Gilnean Sigils (reels 2-4) start 10 free spins;
-- each sigil carries a blessing that adds a modifier for the round:
--   Bloodfang - wild stacks on the free-spin strips are twice as tall
--   Greymane  - a reel that ends fully wild stays wild for the next 2 spins
--   Elune     - 2 sigils also retrigger (+5 spins)
--   Goldrinn  - one Moonrage Howl reel on every free spin
-- 3 sigils during the free spins add 10 more (up to 60). The free spins can also
-- be bought (BUY_COST x bet).
--
-- Spin() is deterministic: given the same rng stream it returns the same result
-- on both clients, so everything below iterates arrays and draws rng() in a fixed order.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.WorgenEngine = G
G.ID = "worgen"
G.NAME = "Genn Greymane's Gilneas Moonrage"
ns.RegisterGame(G, {
  name = "Gilneas Moonrage", by = "Genn Greymane's",
  icon = { "Interface\\Icons\\Ability_Worgen_Darkflight", "Interface\\Icons\\Ability_Mount_BlackDireWolf" },
  blurb = "50 lines of cursed Gilneas, every symbol stacked. The Moonrage Howl turns whole reels into worgen. 3 Gilnean Sigils start 10 free spins, each sigil adding a pack blessing: taller wilds, sticky wild reels, easier retriggers or a howl every spin. Feature buy available.",
  tagline = "50 stacked lines. The Howl turns whole reels worgen, and sigils bless your 10 free spins.",
  tags = { "free spins", "bonus buy", "feature buy", "stacked wilds", "wild reels", "modifiers", "worgen", "gilneas", "wolf", "moon", "lines" },
  rtp = "96.0%", volatility = "High", maxWin = 5000, color = { 0.55, 0.75, 0.5 }, buy = true,
})
G.MAX_WIN_X = 5000
G.ROWS = 4
G.NLINES = 50
G.BUY_COST = 285 -- price of a bought feature, x bet (tuned with tools/sim_worgen.lua)

local WILD, SCAT = 1, 2
local H1, H2, H3, H4 = 3, 4, 5, 6
local L1, L2, L3, L4 = 7, 8, 9, 10
G.WILD, G.SCAT = WILD, SCAT

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Worgen", "Ability_Worgen_Darkflight", "Ability_Mount_BlackDireWolf", "Ability_Druid_Rake"),
  [SCAT] = sym("Gilnean Sigil", "Achievement_Zone_Gilneas_01", "INV_Misc_Tabard_Gilneas", "Spell_Holy_SealOfWrath"),
  [H1] = sym("Genn Greymane", "Achievement_Win_Gilneas", "INV_Helm_Armor_GilneanNoble_B_01", "INV_Misc_Head_Human_01"),
  [H2] = sym("Bloodfang Alpha", "Ability_Mount_BlackDireWolf", "Ability_Hunter_Pet_Wolf"),
  [H3] = sym("Gilnean Blunderbuss", "INV_Weapon_Rifle_02", "INV_Weapon_Rifle_01"),
  [H4] = sym("Greymane Wall Banner", "INV_Misc_Tabard_Gilneas", "INV_BannerPVP_02", "INV_Misc_Banner_01"),
  [L1] = sym("Silver Bullet", "INV_Ammo_Bullet_01", "INV_Ammo_Bullet_02"),
  [L2] = sym("Wolfsbane", "INV_Misc_Herb_10", "INV_Misc_Herb_07"),
  [L3] = sym("Fortified Brandy", "INV_Drink_28_GilneanFortifiedBrandy", "INV_Drink_04"),
  [L4] = sym("Lamplighter's Lantern", "INV_Misc_Trinket6oih_LanternA1", "INV_Misc_Lantern_01", "Spell_Fire_Fire"),
}
G.PAYING = { H1, H2, H3, H4, L1, L2, L3, L4 }

G.ELEMENTS = {
  { key = "bloodfang", name = "Bloodfang", color = { 1, 0.3, 0.2 }, desc = "wild stacks twice as tall" },
  { key = "greymane", name = "Greymane", color = { 0.75, 0.78, 0.85 }, desc = "full wild reels stick for 2 spins" },
  { key = "elune", name = "Elune", color = { 0.6, 0.75, 1 }, desc = "2 sigils retrigger +5 spins" },
  { key = "goldrinn", name = "Goldrinn", color = { 1, 0.85, 0.35 }, desc = "a Moonrage Howl reel every spin" },
}

-- Pays per line, as x the total bet.
G.PayTable = {
  [H1] = { [3] = 0.2, [4] = 0.6, [5] = 2.0 },
  [H2] = { [3] = 0.16, [4] = 0.4, [5] = 1.2 },
  [H3] = { [3] = 0.12, [4] = 0.3, [5] = 0.8 },
  [H4] = { [3] = 0.1, [4] = 0.24, [5] = 0.6 },
  [L1] = { [3] = 0.04, [4] = 0.1, [5] = 0.3 },
  [L2] = { [3] = 0.04, [4] = 0.1, [5] = 0.3 },
  [L3] = { [3] = 0.03, [4] = 0.08, [5] = 0.24 },
  [L4] = { [3] = 0.03, [4] = 0.08, [5] = 0.24 },
}

G.Tune = {
  payScale = 4.1,   -- multiplies every line pay
  howl = 0.025,     -- base game: chance of a Moonrage Howl reel
  fsHowl = 0.06,    -- free spins without Goldrinn: chance of a howl reel
  scatters = 3,     -- sigils per strip on reels 2-4
  fsScatters = 2,   -- sigils per strip during free spins
  wildStacks = 2,   -- wild stacks per strip, reels 2-4 (base game)
  fsWildStacks = 3, -- wild stacks per strip during free spins
}

G.FREE_SPINS = 10
G.RETRIGGER = 10
G.ELUNE_RETRIGGER = 5
G.MAX_FREE_SPINS = 60

function G.Pays(s, n)
  local p = G.PayTable[s]
  return p and p[n] and p[n] * G.Tune.payScale
end

---------------------------------------------------------------------------
-- Lines: every path across the 4 rows that moves at most one row per reel,
-- flattest first. The first 50 are the game's lines.
---------------------------------------------------------------------------

local function buildLines()
  local all = {}
  local function rec(path)
    if #path == 5 then
      local p = { path[1], path[2], path[3], path[4], path[5] }
      local moves, turns = 0, 0
      for c = 2, 5 do moves = moves + math.abs(p[c] - p[c - 1]) end
      for c = 3, 5 do
        local a, b = p[c - 1] - p[c - 2], p[c] - p[c - 1]
        if a ~= 0 and b ~= 0 and a ~= b then turns = turns + 1 end
      end
      p.key = moves * 100000 + turns * 10000 + p[1] * 1000 + p[2] * 100 + p[3] * 10 + p[4] + p[5] * 0.1
      all[#all + 1] = p
      return
    end
    local last = path[#path]
    for row = 1, 4 do
      if not last or math.abs(row - last) <= 1 then
        path[#path + 1] = row
        rec(path)
        path[#path] = nil
      end
    end
  end
  rec({})
  table.sort(all, function(a, b) return a.key < b.key end)
  local lines = {}
  for i = 1, G.NLINES do
    local p = all[i]
    lines[i] = { p[1], p[2], p[3], p[4], p[5] }
  end
  return lines
end
G.LINES = buildLines()

---------------------------------------------------------------------------
-- Reel strips. Built once from a fixed recipe and a fixed shuffle, so every
-- client has identical strips.
---------------------------------------------------------------------------

local function shuffleSeed(n)
  local s = n
  return function()
    -- The strips were tuned in the test harness, whose Lua has 32-bit integers: there
    -- s * 16807 wraps around. WoW's Lua doesn't wrap, so until this fix the game built
    -- other strips than the tuned ones (Worgen paid ~170%). Wrap as the harness does,
    -- so every client builds the strips the RTP was measured on.
    local p = (s * 16807) % 4294967296
    if p >= 2147483648 then p = p - 4294967296 end
    s = p % 2147483647
    return s / 2147483647
  end
end

-- recipe: list of { sym, stacks, height }
local function buildStrip(recipe, seed)
  local segs = {}
  for i = 1, #recipe do
    local e = recipe[i]
    for _ = 1, e[2] do segs[#segs + 1] = { e[1], e[3] } end
  end
  local rnd = shuffleSeed(seed)
  for i = #segs, 2, -1 do
    local j = floor(rnd() * i) + 1
    segs[i], segs[j] = segs[j], segs[i]
  end
  -- keep wilds and sigils from touching each other or themselves
  for pass = 1, 4 do
    for i = 1, #segs do
      local a, b = segs[i], segs[i % #segs + 1]
      local special = (a[1] == WILD or a[1] == SCAT) and (b[1] == WILD or b[1] == SCAT)
      if special or a[1] == b[1] then
        local k = (i + 2 + pass) % #segs + 1
        segs[i % #segs + 1], segs[k] = segs[k], segs[i % #segs + 1]
      end
    end
  end
  local strip = {}
  for i = 1, #segs do
    for _ = 1, segs[i][2] do strip[#strip + 1] = segs[i][1] end
  end
  return strip
end

local function recipeFor(r, fs, blood)
  local T = G.Tune
  local inner = r >= 2 and r <= 4
  local list = {
    { H1, 2, 4 }, { H2, 2, 4 }, { H3, 3, 3 }, { H4, 3, 3 },
    { L1, 4, 3 }, { L2, 4, 3 }, { L3, 5, 3 }, { L4, 5, 3 },
    { H1, 2, 1 }, { H2, 2, 1 }, { H3, 2, 1 }, { H4, 2, 1 },
    { L1, 3, 1 }, { L2, 3, 1 }, { L3, 3, 1 }, { L4, 3, 1 },
  }
  if inner then
    local stacks = fs and T.fsWildStacks or T.wildStacks
    list[#list + 1] = { WILD, stacks, blood and 8 or 4 }
    list[#list + 1] = { SCAT, fs and T.fsScatters or T.scatters, 1 }
  end
  return list
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {}, blood = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false, false), 1000 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true, false), 2000 + r)
    G.Strips.blood[r] = buildStrip(recipeFor(r, true, true), 3000 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local function newGrid() return { {}, {}, {}, {}, {} } end

local function copyGrid(g)
  local c = newGrid()
  for r = 1, 5 do for row = 1, 4 do c[r][row] = g[r][row] end end
  return c
end

local function fullWild(g, r)
  for row = 1, 4 do if g[r][row] ~= WILD then return false end end
  return true
end
G.FullWild = fullWild

-- Left-to-right line wins; the Worgen completes lines but never starts them on
-- reel 1 (it isn't on reel 1's strip), and pays nothing by itself.
function G.EvalLines(g)
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    local first = g[1][line[1]]
    if first ~= SCAT and first ~= WILD then
      local n = 1
      for r = 2, 5 do
        local s = g[r][line[r]]
        if s == first or s == WILD then n = n + 1 else break end
      end
      local pay = n >= 3 and G.Pays(first, n)
      if pay then
        total = total + pay
        wins[#wins + 1] = { line = li, sym = first, n = n, x = pay }
      end
    end
  end
  return wins, total
end

local function draw(rng, strips)
  local g, stops = newGrid(), {}
  for r = 1, 5 do
    local strip = strips[r]
    local stop = floor(rng() * #strip)
    stops[r] = stop
    for row = 1, 4 do g[r][row] = strip[(stop + row - 1) % #strip + 1] end
  end
  return g, stops
end

-- Sigils on reels 2-4, each with a blessing drawn in reel/row order.
local function sigils(rng, g)
  local list = {}
  for r = 2, 4 do
    for row = 1, 4 do
      if g[r][row] == SCAT then
        list[#list + 1] = { r = r, row = row, elem = floor(rng() * 4) + 1 }
      end
    end
  end
  return list
end

local function addElems(set, list)
  local new = {}
  for i = 1, #list do
    local e = list[i].elem
    if not set[e] then
      set[e] = true
      new[#new + 1] = e
    end
  end
  return new
end

local function howlReel(rng) return floor(rng() * 4) + 2 end -- reels 2-5

local function applyHowl(g, r)
  for row = 1, 4 do g[r][row] = WILD end
end

local function freeSpins(rng, elems, steps)
  local T = G.Tune
  local total, played, left = 0, 0, G.FREE_SPINS
  local sticky = { 0, 0, 0, 0, 0 }
  while left > 0 do
    left = left - 1
    played = played + 1
    local strips = elems[1] and G.Strips.blood or G.Strips.fs
    local g, stops = draw(rng, strips)
    local orig = copyGrid(g)
    local howl
    if elems[4] then
      howl = howlReel(rng)
    elseif rng() < T.fsHowl then
      howl = howlReel(rng)
    end
    if howl then applyHowl(g, howl) end
    local held = {}
    for r = 2, 5 do
      if sticky[r] > 0 then
        applyHowl(g, r)
        held[#held + 1] = r
        sticky[r] = sticky[r] - 1
      end
    end
    if elems[2] then
      for r = 2, 5 do
        if fullWild(g, r) and sticky[r] == 0 then sticky[r] = 2 end
      end
    end
    local wins, x = G.EvalLines(g)
    local found = sigils(rng, g)
    local newElems = addElems(elems, found)
    local add = 0
    if #found >= 3 then
      add = G.RETRIGGER
    elseif #found == 2 and elems[3] then
      add = G.ELUNE_RETRIGGER
    end
    add = max(0, min(add, G.MAX_FREE_SPINS - played - left))
    left = left + add
    local stuck = {}
    for r = 2, 5 do if sticky[r] > 0 then stuck[#stuck + 1] = r end end
    total = total + x
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, orig = orig, stops = stops,
      howl = howl, held = held, stuck = stuck, wins = wins, win = x, totems = found, retrigger = add,
      newElems = newElems, total = total }
    if total >= G.MAX_WIN_X then break end
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

function G.NewLevels() return {} end

-- buy: the player paid BUY_COST x bet to go straight to the free spins.
function G.Spin(rng, _, buy)
  local T = G.Tune
  local steps = {}
  local total = 0
  local elems = {}

  if buy then
    local list = {}
    for k = 1, 3 do list[k] = { elem = floor(rng() * 4) + 1 } end
    local newElems = addElems(elems, list)
    steps[1] = { type = "fs_start", spins = G.FREE_SPINS, totems = list, elems = newElems, bought = true }
    total = freeSpins(rng, elems, steps)
  else
    local g, stops = draw(rng, G.Strips.base)
    local orig = copyGrid(g)
    local howl
    if rng() < T.howl then
      howl = howlReel(rng)
      applyHowl(g, howl)
    end
    local wins, x = G.EvalLines(g)
    local found = sigils(rng, g)
    total = x
    steps[1] = { type = "spin", grid = g, orig = orig, stops = stops, howl = howl, wins = wins, win = x, totems = found }
    if #found >= 3 then
      local newElems = addElems(elems, found)
      steps[2] = { type = "fs_start", spins = G.FREE_SPINS, totems = found, elems = newElems }
      total = total + freeSpins(rng, elems, steps)
    end
  end

  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = buy and true or false }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
