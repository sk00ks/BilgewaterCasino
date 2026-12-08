-- Charlga's Blood Hoard: game math.
--
-- Piggy Bankin' Super Lock's rules. 5 reels x 3 rows, 20 fixed lines.
-- Bristleback Tusk is wild on reels 2-5.
-- RAZORFEN IDOLS are the scatter: 3 / 4 / 5 pay 2x / 15x / 100x the bet and open
-- the Blood Hoard, where the player's chosen bonus plays:
--   HOARD LOCK  - a guaranteed lock of at least 6 Blood Gems, then 5 / 7 / 10
--                 respins.
--   FREE SPINS  - 10 / 15 / 25 spins with line and idol pays doubled. A tusk on a
--                 reel nudges to fill it; 3+ idols add 10 / 15 / 25 spins; 6+ Blood
--                 Gems start a Hoard Lock inside the free spins (not doubled).
-- BLOOD GEMS land on every reel. 6+ in the base game start the HOARD LOCK straight
-- away with 5 respins, whatever was picked.
-- The Hoard Lock: the gems lock, and every gem that lands locks too. At the end,
-- touching gems fuse into bigger gems (2x2, 2x3, 3x2, 3x3) that crack open for
-- bigger prizes. Fill all 15 spots for the GRAND. A golden Heart of Agamaggan gem
-- earns a spin of the Thornwheel jackpots.
-- The bonus is picked BEFORE the spin (it's part of what the player commits to),
-- so nobody can see the result and then choose the better branch. Either bonus
-- can also be bought (BuyCost(pick) x bet). Both pay back about 96%.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.BoarEngine = G
G.ID = "boars"
G.NAME = "Charlga's Blood Hoard"
ns.RegisterGame(G, {
  name = "Blood Hoard", by = "Charlga Razorflank's",
  icon = { "Interface\\Icons\\INV_Misc_Head_Quillboar_01", "Interface\\Icons\\Ability_Hunter_Pet_Boar", "Interface\\Icons\\INV_Misc_Gem_Bloodstone_01" },
  blurb = "Razorfen Kraul's blood gems: 6+ gems start the Hoard Lock (gems lock, fuse into giant gems and crack open, golden gems spin the Thornwheel jackpots). 3+ Razorfen Idols pay on the spot and open your pick: a guaranteed Hoard Lock, or Free Spins at double wins with nudging wilds. Feature buy available.",
  tagline = "Blood gems lock, fuse and crack in the Hoard Lock. Idols open a pick of bonuses and the Thornwheel jackpots.",
  tags = { "hold and spin", "lock it", "idol", "scatter", "free spins", "bonus buy", "feature buy", "jackpots", "wheel", "quilboar", "boar", "pig", "piggy", "gems", "blood", "razorfen" },
  rtp = "96.02%", volatility = "Medium", maxWin = 10000, color = { 0.85, 0.15, 0.2 }, buy = true, pick = true,
})
G.MAX_WIN_X = 10000
G.ROWS = 3
-- Price of a bought bonus, x bet, per pick (tuned with tools/sim_boar.lua so each
-- returns about 96%: the bought Hoard Lock averages ~52.5x, bought free spins ~48.7x).
G.BUY_COSTS = { lock = 55, free = 51 }
function G.BuyCost(pick) return G.BUY_COSTS[pick == "free" and "free" or "lock"] end
G.BUY_COST = G.BUY_COSTS.lock

local WILD, GEM, SCAT = 1, 2, 11
local H1, H2, H3, H4 = 3, 4, 5, 6
local L1, L2, L3, L4 = 7, 8, 9, 10
G.WILD, G.GEM, G.SCAT = WILD, GEM, SCAT

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Bristleback Tusk", "INV_Misc_Horn_04", "INV_Misc_Horn_01", "INV_Misc_Bone_09"),
  [GEM] = sym("Blood Gem", "INV_Misc_Gem_Bloodstone_01", "INV_Misc_Gem_Ruby_02", "INV_Misc_Gem_Ruby_01"),
  [SCAT] = sym("Razorfen Idol", "INV_Misc_Idol_02", "INV_Misc_Idol_03", "INV_Misc_Idol_01"),
  [H1] = sym("Charlga Razorflank", "INV_Misc_Head_Quillboar_01", "Ability_Hunter_Pet_Boar", "Spell_Nature_Thorns"),
  [H2] = sym("Agathelos the Raging", "Ability_Hunter_Pet_Boar", "Ability_Druid_ChallangingRoar", "Ability_Hunter_Pet_Bear"),
  [H3] = sym("Thornweaver", "Spell_Nature_Thorns", "Spell_Nature_Entangle", "INV_Misc_Root_01"),
  [H4] = sym("Razorfen Spear", "INV_Spear_02", "INV_Spear_01", "INV_Spear_04"),
  [L1] = sym("Bone Fetish", "INV_Misc_Bone_ElfSkull_01", "INV_Misc_Bone_HumanSkull_01"),
  [L2] = sym("Kraul Mushroom", "INV_Mushroom_11", "INV_Mushroom_02"),
  [L3] = sym("Bramble Vine", "Spell_Nature_StrangleVines", "INV_Misc_Root_01"),
  [L4] = sym("Quill", "INV_Feather_04", "INV_Feather_02"),
}
G.GOLD_GEM = { I .. "INV_Misc_Gem_Topaz_01", I .. "INV_Misc_Gem_Topaz_02", I .. "INV_Misc_Gem_Diamond_01" }
G.PAYING = { H1, H2, H3, H4, L1, L2, L3, L4 }

-- Pays per line, as x the total bet.
G.Pays = {
  [H1] = { [3] = 0.5, [4] = 2.5, [5] = 12.5 },
  [H2] = { [3] = 0.4, [4] = 1.5, [5] = 7.5 },
  [H3] = { [3] = 0.3, [4] = 1.0, [5] = 5.0 },
  [H4] = { [3] = 0.25, [4] = 0.75, [5] = 4.0 },
  [L1] = { [3] = 0.1, [4] = 0.3, [5] = 2.5 },
  [L2] = { [3] = 0.1, [4] = 0.3, [5] = 2.5 },
  [L3] = { [3] = 0.08, [4] = 0.25, [5] = 2.0 },
  [L4] = { [3] = 0.08, [4] = 0.25, [5] = 2.0 },
}

-- 3 / 4 / 5 idols
G.INSTANT = { [3] = 2, [4] = 15, [5] = 100 }
G.RESPINS = { [3] = 5, [4] = 7, [5] = 10 }
G.FREE = { [3] = 10, [4] = 15, [5] = 25 }
G.FS_MULT = 2
G.MAX_FREE_SPINS = 100
G.FULL_X = 2000 -- filling all 15 spots in Hoard Lock
G.GEM_TRIGGER = 6 -- Blood Gems that start a Hoard Lock by themselves
G.GEM_RESPINS = 5 -- respins for a Hoard Lock started by gems
G.LOCK_START = 6  -- a Hoard Lock picked from idols (or bought) starts with at least this many gems

-- Fused gem sizes, biggest first: { reels wide, rows tall, prize table }
-- prize tables: { x, weight }
G.SHAPES = {
  { w = 3, h = 3, name = "COLOSSAL", prizes = { { 25, 30 }, { 40, 30 }, { 50, 20 }, { 75, 12 }, { 100, 8 } } },
  { w = 2, h = 3, name = "GIANT", prizes = { { 10, 30 }, { 15, 30 }, { 20, 20 }, { 30, 12 }, { 50, 8 } } },
  { w = 3, h = 2, name = "GIANT", prizes = { { 10, 30 }, { 15, 30 }, { 20, 20 }, { 30, 12 }, { 50, 8 } } },
  { w = 2, h = 2, name = "BIG", prizes = { { 5, 30 }, { 8, 30 }, { 10, 20 }, { 15, 12 }, { 25, 8 } } },
  { w = 1, h = 1, name = "", prizes = { { 0.5, 30 }, { 1, 30 }, { 2, 20 }, { 3, 10 }, { 5, 7 }, { 10, 3 } } },
}

-- Thornwheel: { key, x, weight }
G.WHEEL = {
  { "MINI", 10, 40 }, { "MINOR", 25, 30 }, { "MAJOR", 100, 18 }, { "MAXI", 500, 9 }, { "GRAND", 2000, 3 },
}

G.Tune = {
  -- tools/sim_boar.lua: base lines ~48.5%, idol pays ~1.3%, hit rate ~17%.
  -- 6+ gem Hoard Lock 1 in ~270 (avg ~55x, ~21%); idol bonus 1 in ~205
  -- (picked lock ~55x, free spins ~49x, ~25%). Both picks ~96%.
  payScale = 4.0,    -- multiplies every line pay
  gems = 1,          -- gems per base strip, every reel
  gemStacks = 1,     -- stacks of 3 gems per base strip
  fsGemStacks = 1,   -- stacks of 3 gems per free-spin strip
  idols = 2,         -- idols per base strip, every reel
  fsIdols = 1,       -- idols per free-spin strip
  wildSingles = 3,   -- wilds per strip, reels 2-5
  golden = 0.015,    -- chance a gem is the golden Heart (one at most on screen)
  lockP = 0.13,      -- Hoard Lock: chance an empty spot lands a gem each respin
  lockGold = 0.004,  -- Hoard Lock: chance a newly locked gem is golden
  fsGems = 2,        -- gems per free-spin strip
  fsWilds = 4,       -- wilds per free-spin strip, reels 2-5
  prizeScale = 1.35, -- multiplies every fused-gem prize
}

---------------------------------------------------------------------------
-- Lines: every path across the 3 rows that moves at most one row per reel,
-- flattest first. The first 20 are the game's lines.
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
    for row = 1, 3 do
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
  for i = 1, 20 do
    local p = all[i]
    lines[i] = { p[1], p[2], p[3], p[4], p[5] }
  end
  return lines
end
G.LINES = buildLines()

---------------------------------------------------------------------------
-- Reel strips (fixed recipe, fixed shuffle: identical on every client)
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

local function recipeFor(r, fs)
  local T = G.Tune
  local list = {
    { H1, 1, 3 }, { H2, 1, 3 }, { H3, 2, 2 }, { H4, 2, 2 },
    { L1, 3, 2 }, { L2, 3, 2 }, { L3, 3, 2 }, { L4, 3, 2 },
    { H1, 2, 1 }, { H2, 2, 1 }, { H3, 3, 1 }, { H4, 3, 1 },
    { L1, 4, 1 }, { L2, 4, 1 }, { L3, 4, 1 }, { L4, 4, 1 },
    { GEM, fs and T.fsGems or T.gems, 1 },
    { GEM, fs and T.fsGemStacks or T.gemStacks, 3 },
    { SCAT, fs and T.fsIdols or T.idols, 1 },
  }
  if r >= 2 then list[#list + 1] = { WILD, fs and T.fsWilds or T.wildSingles, 1 } end
  return list
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 5000 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 6000 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local function newGrid() return { {}, {}, {}, {}, {} } end
local function copyGrid(g)
  local c = newGrid()
  for r = 1, 5 do for row = 1, 3 do c[r][row] = g[r][row] end end
  return c
end

function G.EvalLines(g)
  local scale = G.Tune.payScale
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    local first = g[1][line[1]]
    if first ~= GEM and first ~= WILD and first ~= SCAT then
      local n = 1
      for r = 2, 5 do
        local s = g[r][line[r]]
        if s == first or s == WILD then n = n + 1 else break end
      end
      local pay = n >= 3 and G.Pays[first][n]
      if pay then
        local x = pay * scale
        total = total + x
        wins[#wins + 1] = { line = li, sym = first, n = n, x = x }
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
    for row = 1, 3 do g[r][row] = strip[(stop + row - 1) % #strip + 1] end
  end
  return g, stops
end

-- Gems on screen in reel/row order; at most one is the golden Heart.
local function findGems(rng, g, goldChance)
  local list, gold = {}, false
  for r = 1, 5 do
    for row = 1, 3 do
      if g[r][row] == GEM then
        local isGold = false
        if not gold and rng() < goldChance then isGold, gold = true, true end
        list[#list + 1] = { r = r, row = row, gold = isGold }
      end
    end
  end
  return list
end

local function tier(n) return n >= 5 and 5 or n end

local function pickW(rng, tbl, wi)
  local total = 0
  for i = 1, #tbl do total = total + tbl[i][wi] end
  local x = rng() * total
  for i = 1, #tbl do
    x = x - tbl[i][wi]
    if x < 0 then return tbl[i] end
  end
  return tbl[#tbl]
end

-- Biggest rectangles first, scanning reel by reel, top to bottom.
function G.Fuse(locked)
  local used = {}
  for r = 1, 5 do used[r] = {} end
  local shapes = {}
  for si = 1, #G.SHAPES do
    local S = G.SHAPES[si]
    for r = 1, 6 - S.w do
      for row = 1, 4 - S.h do
        local ok = true
        for dr = 0, S.w - 1 do
          for dy = 0, S.h - 1 do
            if not locked[r + dr][row + dy] or used[r + dr][row + dy] then ok = false end
          end
        end
        if ok then
          local gold = false
          for dr = 0, S.w - 1 do
            for dy = 0, S.h - 1 do
              used[r + dr][row + dy] = true
              if locked[r + dr][row + dy].gold then gold = true end
            end
          end
          shapes[#shapes + 1] = { r = r, row = row, w = S.w, h = S.h, shape = si, gold = gold }
        end
      end
    end
  end
  return shapes
end

local function countSym(g, sy)
  local n = 0
  for r = 1, 5 do for row = 1, 3 do if g[r][row] == sy then n = n + 1 end end end
  return n
end

-- A guaranteed lock: top the gems up to n with random empty spots.
local function topUp(rng, gems, n, goldChance)
  local taken, gold = {}, false
  for i = 1, #gems do
    taken[(gems[i].r - 1) * 3 + gems[i].row] = true
    if gems[i].gold then gold = true end
  end
  local guard = 0
  while #gems < n and guard < 200 do
    guard = guard + 1
    local k = floor(rng() * 15) + 1
    if not taken[k] then
      taken[k] = true
      local isGold = false
      if not gold and rng() < goldChance then isGold, gold = true, true end
      gems[#gems + 1] = { r = floor((k - 1) / 3) + 1, row = (k - 1) % 3 + 1, gold = isGold, added = true }
    end
  end
  return gems
end

local function hoardLock(rng, gems, steps, spins, reason)
  local T = G.Tune
  local locked = {}
  for r = 1, 5 do locked[r] = {} end
  local count, gold = 0, false
  local start = {}
  for i = 1, #gems do
    local e = gems[i]
    locked[e.r][e.row] = { gold = e.gold }
    if e.gold then gold = true end
    count = count + 1
    start[#start + 1] = { r = e.r, row = e.row, gold = e.gold, added = e.added }
  end
  steps[#steps + 1] = { type = "lock_start", locked = start, spins = spins, reason = reason }
  local full = false
  for n = 1, spins do
    local new = {}
    for r = 1, 5 do
      for row = 1, 3 do
        if not locked[r][row] and rng() < T.lockP then
          local isGold = false
          if not gold and rng() < T.lockGold then isGold, gold = true, true end
          locked[r][row] = { gold = isGold }
          count = count + 1
          new[#new + 1] = { r = r, row = row, gold = isGold }
        end
      end
    end
    full = count >= 15
    steps[#steps + 1] = { type = "lock_spin", n = n, left = full and 0 or (spins - n), new = new, count = count, full = full }
    if full then break end
  end
  local shapes = G.Fuse(locked)
  local total = 0
  for i = 1, #shapes do
    local s = shapes[i]
    local p = pickW(rng, G.SHAPES[s.shape].prizes, 2)
    s.x = p[1] * T.prizeScale
    total = total + s.x
  end
  if full then total = total + G.FULL_X end
  steps[#steps + 1] = { type = "lock_end", shapes = shapes, total = total, full = full, count = count }
  if gold then
    local w = pickW(rng, G.WHEEL, 3)
    total = total + w[2]
    steps[#steps + 1] = { type = "wheel", result = w[1], x = w[2] }
  end
  return total
end

-- A tusk on a reel nudges to fill it (free spins).
local function nudge(g)
  local reels = {}
  for r = 2, 5 do
    local wilds = 0
    for row = 1, 3 do if g[r][row] == WILD then wilds = wilds + 1 end end
    if wilds > 0 and wilds < 3 then
      reels[#reels + 1] = r
      for row = 1, 3 do g[r][row] = WILD end
    end
  end
  return reels
end

local function freeSpins(rng, count, steps)
  local T = G.Tune
  local M = G.FS_MULT
  local left = G.FREE[tier(count)]
  steps[#steps + 1] = { type = "fs_start", spins = left }
  local total, played = 0, 0
  while left > 0 do
    left = left - 1
    played = played + 1
    local g, stops = draw(rng, G.Strips.fs)
    local orig = copyGrid(g)
    local idols = countSym(g, SCAT)
    local gems = findGems(rng, g, T.golden)
    local nudged = nudge(g)
    local wins, x = G.EvalLines(g)
    x = x * M
    for i = 1, #wins do wins[i].x = wins[i].x * M end
    local add, instant = 0, 0
    if idols >= 3 then
      instant = G.INSTANT[tier(idols)] * M
      add = math.max(0, math.min(G.FREE[tier(idols)], G.MAX_FREE_SPINS - played - left))
    end
    left = left + add
    total = total + x + instant
    local lock = #gems >= G.GEM_TRIGGER
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, orig = orig, stops = stops, nudged = nudged,
      wins = wins, win = x, idols = idols, gems = gems, lock = lock, retrigger = add, instant = instant, total = total }
    if lock then
      -- Hoard Lock prizes inside free spins aren't doubled
      total = total + hoardLock(rng, gems, steps, G.GEM_RESPINS, "fs")
      steps[#steps + 1] = { type = "fs_resume", n = played, left = left, total = total }
    end
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

function G.NewLevels() return {} end

-- pick: "lock" (default) or "free": what 3+ idols open. buy: go straight to it.
function G.Spin(rng, _, buy, pick)
  local T = G.Tune
  pick = pick == "free" and "free" or "lock"
  local steps = {}
  local total = 0
  local gems

  if buy then
    -- three gems on three different spots, chosen from the stream
    local spots = {}
    for i = 1, 15 do spots[i] = i end
    gems = {}
    for k = 1, 3 do
      local j = k + floor(rng() * (16 - k))
      spots[k], spots[j] = spots[j], spots[k]
      local s = spots[k] - 1
      gems[k] = { r = floor(s / 3) + 1, row = s % 3 + 1, gold = false }
    end
    steps[1] = { type = "pick", choice = pick, count = 3, instant = 0, bought = true }
    if pick == "lock" then
      total = hoardLock(rng, topUp(rng, {}, G.LOCK_START, T.golden), steps, G.RESPINS[3], "idols")
    else
      total = freeSpins(rng, 3, steps)
    end
  else
    local g, stops = draw(rng, G.Strips.base)
    local wins, x = G.EvalLines(g)
    gems = findGems(rng, g, T.golden)
    local idols = countSym(g, SCAT)
    local instant = idols >= 3 and G.INSTANT[tier(idols)] or 0
    local gemLock = #gems >= G.GEM_TRIGGER
    total = x + instant
    steps[1] = { type = "spin", grid = g, stops = stops, wins = wins, win = x, gems = gems, idols = idols, instant = instant, lock = gemLock }
    -- 6+ Blood Gems: the Hoard Lock, straight away
    if gemLock then total = total + hoardLock(rng, gems, steps, G.GEM_RESPINS, "gems") end
    -- 3+ idols: the picked bonus
    if idols >= 3 then
      steps[#steps + 1] = { type = "pick", choice = pick, count = idols, instant = instant }
      if pick == "lock" then
        local start = {}
        for i = 1, #gems do start[i] = { r = gems[i].r, row = gems[i].row, gold = gems[i].gold } end
        total = total + hoardLock(rng, topUp(rng, start, G.LOCK_START, T.golden), steps, G.RESPINS[tier(idols)], "idols")
      else
        total = total + freeSpins(rng, idols, steps)
      end
    end
  end

  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = buy and true or false, pick = pick }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
