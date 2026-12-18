-- Onyxia's Hoard: game math.
--
-- The original's rules. 5 reels x 3 rows, 25 fixed lines. Onyxia is wild on reels 2-5.
-- FIREBALLS land on every reel, each carrying a prize: an amount (x bet) or the MINI or
-- MINOR jackpot.
-- 6+ fireballs start DEEP BREATH (hold and spin): the fireballs lock and the other
-- spots respin. 3 respins, and every new fireball locks and resets them to 3. When
-- the respins run out, every locked fireball pays its prize. Fill all 15 spots for the
-- GRAND. In Deep Breath a fireball can also carry the MAJOR.
-- 3 ONYXIAN EGGS (reels 2, 3 and 4) start MORE WHELPS!: 6 free games on reels with the
-- low symbols taken off. 3 eggs again add 6 more; 6+ fireballs start Deep Breath and the
-- free games carry on after it.
-- No bonus buy: a straight Vegas game.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.OnyxiaEngine = G
G.ID = "onyxia"
G.NAME = "Onyxia's Hoard"
ns.RegisterGame(G, {
  name = "Onyxia's Hoard", by = "Lady Katrana's",
  icon = { "Interface\\Icons\\Achievement_Boss_Onyxia", "Interface\\Icons\\INV_Misc_Head_Dragon_Black", "Interface\\Icons\\Spell_Fire_FlameBolt" },
  blurb = "The classic Vegas hold and spin. Fireballs carry prizes and jackpots: 6 or more start Deep Breath, where every new fireball locks and resets your 3 respins. Fill all 15 spots for the GRAND. 3 Onyxian Eggs hatch More Whelps!: free games with the low symbols gone.",
  tagline = "6+ fireballs start Deep Breath: 3 respins that reset, four jackpots, GRAND on a full screen.",
  tags = { "hold and spin", "lock it", "dragon", "onyxia", "fireball", "free games", "free spins", "jackpots", "grand", "vegas", "classic", "link" },
  rtp = "~96%", volatility = "High", maxWin = 5000, color = { 1, 0.45, 0.1 },
})
G.MAX_WIN_X = 5000
G.ROWS = 3

local WILD, FIRE, SCAT = 1, 2, 3
local H1, H2, H3, H4 = 4, 5, 6, 7
local L1, L2, L3, L4, L5 = 8, 9, 10, 11, 12
G.WILD, G.FIRE, G.SCAT = WILD, FIRE, SCAT

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Onyxia", "Achievement_Boss_Onyxia", "INV_Misc_Head_Dragon_Black", "INV_Misc_Head_Dragon_01"),
  [FIRE] = sym("Fireball", "Spell_Fire_FlameBolt", "Spell_Fire_Fireball02", "Spell_Fire_Fireball"),
  [SCAT] = sym("Onyxian Egg", "INV_Egg_02", "INV_Egg_01", "INV_Misc_Orb_05"),
  [H1] = sym("Quel'Serrar", "INV_Sword_39", "INV_Sword_40", "INV_Sword_01"),
  [H2] = sym("Drakefire Amulet", "INV_Jewelry_Talisman_11", "INV_Jewelry_Amulet_01"),
  [H3] = sym("Onyxia Scale Cloak", "INV_Misc_Cape_18", "INV_Misc_MonsterScales_05"),
  [H4] = sym("Whelp Scale", "INV_Misc_MonsterScales_15", "INV_Misc_MonsterScales_05"),
  [L1] = sym("Hoard Gold", "INV_Misc_Coin_06", "INV_Misc_Coin_01", "INV_Misc_Coin_02"),
  [L2] = sym("Ruby", "INV_Misc_Gem_Ruby_01", "INV_Misc_Gem_Ruby_02"),
  [L3] = sym("Sapphire", "INV_Misc_Gem_Sapphire_01", "INV_Misc_Gem_Sapphire_02"),
  [L4] = sym("Emerald", "INV_Misc_Gem_Emerald_01", "INV_Misc_Gem_Emerald_02"),
  [L5] = sym("Amethyst", "INV_Misc_Gem_AmethystRough_03", "INV_Misc_Gem_Amethyst_01", "INV_Misc_Gem_Amethyst_02"),
}
G.PAYING = { H1, H2, H3, H4, L1, L2, L3, L4, L5 }
G.LOWS = { L1, L2, L3, L4, L5 }

-- Pays per line, as x the total bet (before Tune.payScale).
G.Pays = {
  [H1] = { [3] = 0.4, [4] = 2.0, [5] = 10 },
  [H2] = { [3] = 0.3, [4] = 1.2, [5] = 6 },
  [H3] = { [3] = 0.25, [4] = 0.8, [5] = 4 },
  [H4] = { [3] = 0.2, [4] = 0.6, [5] = 3 },
  [L1] = { [3] = 0.08, [4] = 0.25, [5] = 1.5 },
  [L2] = { [3] = 0.08, [4] = 0.25, [5] = 1.5 },
  [L3] = { [3] = 0.06, [4] = 0.2, [5] = 1.2 },
  [L4] = { [3] = 0.06, [4] = 0.2, [5] = 1.2 },
  [L5] = { [3] = 0.05, [4] = 0.15, [5] = 1.0 },
}

-- The jackpots, x bet. The GRAND is only for filling all 15 spots.
G.JACKPOTS = { MINI = 10, MINOR = 30, MAJOR = 300, GRAND = 3000 }
G.JACKPOT_ORDER = { "GRAND", "MAJOR", "MINOR", "MINI" }

-- What a fireball carries: { x bet or jackpot key, weight on the reels, weight in Deep Breath }
G.PRIZES = {
  { 0.5, 30, 26 }, { 1, 26, 24 }, { 1.5, 14, 14 }, { 2, 12, 12 }, { 3, 8, 9 },
  { 5, 5, 6 }, { 8, 2.5, 3 }, { 10, 1.5, 2 },
  { "MINI", 2, 2.4 }, { "MINOR", 0.5, 0.7 }, { "MAJOR", 0, 0.05 },
}

G.TRIGGER = 6     -- fireballs that start Deep Breath
G.RESPINS = 3     -- respins, reset by every new fireball
G.FREE = 6        -- free games for 3 eggs (and again on a retrigger)
G.MAX_FREE = 60

G.Tune = {
  -- tools/sim_onyxia.lua (3M spins): base lines ~52%, Deep Breath 1 in ~132 (~38x,
  -- ~29%), More Whelps! 1 in ~500 (~65x, ~13%), GRAND 1 in ~160,000 (~2%). ~96%.
  payScale = 6.5,   -- multiplies every line pay
  fires = 3,        -- single fireballs per base strip, every reel
  fireStacks = 1,   -- stacks of 3 fireballs per base strip
  fsFires = 2,      -- single fireballs per free-game strip
  fsFireStacks = 1, -- stacks of 3 per free-game strip
  eggs = 3,         -- eggs per base strip, reels 2-4
  fsEggs = 2,       -- eggs per free-game strip, reels 2-4
  wilds = 3,        -- wilds per strip, reels 2-5
  fsWilds = 3,      -- wilds per free-game strip, reels 2-5
  lockP = 0.045,    -- Deep Breath: chance an empty spot lands a fireball each respin
  prizeScale = 2.4, -- multiplies every amount prize (not the jackpots)
}

---------------------------------------------------------------------------
-- Lines: every path across the 3 rows that moves at most one row per reel,
-- flattest first. The first 25 are the game's lines.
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
  for i = 1, 25 do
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
      local special = (a[1] == WILD or a[1] == SCAT or a[1] == FIRE) and (b[1] == WILD or b[1] == SCAT or b[1] == FIRE)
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
    { H1, 1, 3 }, { H2, 1, 3 }, { H3, 1, 2 }, { H4, 1, 2 },
    { H1, 2, 1 }, { H2, 2, 1 }, { H3, 3, 1 }, { H4, 3, 1 },
    { FIRE, fs and T.fsFires or T.fires, 1 },
    { FIRE, fs and T.fsFireStacks or T.fireStacks, 3 },
  }
  if not fs then
    -- More Whelps! takes the low symbols off the reels
    for _, s in ipairs(G.LOWS) do
      list[#list + 1] = { s, 2, 2 }
      list[#list + 1] = { s, 4, 1 }
    end
  end
  if r >= 2 and r <= 4 then list[#list + 1] = { SCAT, fs and T.fsEggs or T.eggs, 1 } end
  if r >= 2 then list[#list + 1] = { WILD, fs and T.fsWilds or T.wilds, 1 } end
  return list
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 7000 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 8000 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local function newGrid() return { {}, {}, {}, {}, {} } end

function G.EvalLines(g)
  local scale = G.Tune.payScale
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    local first = g[1][line[1]]
    if G.Pays[first] then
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

local function pickW(rng, tbl, wi)
  local total = 0
  for i = 1, #tbl do total = total + tbl[i][wi] end
  local x = rng() * total
  for i = 1, #tbl do
    x = x - tbl[i][wi]
    if x < 0 and tbl[i][wi] > 0 then return tbl[i] end
  end
  return tbl[#tbl]
end

-- A fireball's prize: { x = amount x bet, jp = jackpot key or nil }
local function prize(rng, inLock)
  local p = pickW(rng, G.PRIZES, inLock and 3 or 2)
  local v = p[1]
  if type(v) == "string" then return { x = G.JACKPOTS[v], jp = v } end
  return { x = v * G.Tune.prizeScale }
end
G.Prize = prize

-- Fireballs on screen in reel/row order, each with its prize.
local function findFires(rng, g)
  local list = {}
  for r = 1, 5 do
    for row = 1, 3 do
      if g[r][row] == FIRE then
        local p = prize(rng, false)
        list[#list + 1] = { r = r, row = row, x = p.x, jp = p.jp }
      end
    end
  end
  return list
end

local function countSym(g, sy)
  local n = 0
  for r = 1, 5 do for row = 1, 3 do if g[r][row] == sy then n = n + 1 end end end
  return n
end

-- Deep Breath: hold and spin with 3 respins that reset on every new fireball.
local function deepBreath(rng, fires, steps, reason)
  local T = G.Tune
  local locked = {}
  for r = 1, 5 do locked[r] = {} end
  local count = 0
  local start = {}
  for i = 1, #fires do
    local e = fires[i]
    locked[e.r][e.row] = e
    count = count + 1
    start[#start + 1] = { r = e.r, row = e.row, x = e.x, jp = e.jp }
  end
  steps[#steps + 1] = { type = "lock_start", locked = start, spins = G.RESPINS, reason = reason }
  local left, n, full = G.RESPINS, 0, false
  while left > 0 and not full do
    n = n + 1
    left = left - 1
    local new = {}
    for r = 1, 5 do
      for row = 1, 3 do
        if not locked[r][row] and rng() < T.lockP then
          local p = prize(rng, true)
          local e = { r = r, row = row, x = p.x, jp = p.jp }
          locked[r][row] = e
          count = count + 1
          new[#new + 1] = e
        end
      end
    end
    if #new > 0 then left = G.RESPINS end
    full = count >= 15
    if full then left = 0 end
    steps[#steps + 1] = { type = "lock_spin", n = n, left = left, new = new, count = count, full = full }
  end
  -- collect, reel by reel
  local total, list = 0, {}
  for r = 1, 5 do
    for row = 1, 3 do
      local e = locked[r][row]
      if e then
        total = total + e.x
        list[#list + 1] = { r = r, row = row, x = e.x, jp = e.jp }
      end
    end
  end
  if full then total = total + G.JACKPOTS.GRAND end
  steps[#steps + 1] = { type = "lock_end", list = list, total = total, full = full, count = count, grand = full and G.JACKPOTS.GRAND or 0 }
  return total
end

local function freeGames(rng, steps)
  local left = G.FREE
  steps[#steps + 1] = { type = "fs_start", spins = left }
  local total, played = 0, 0
  while left > 0 do
    left = left - 1
    played = played + 1
    local g, stops = draw(rng, G.Strips.fs)
    local eggs = countSym(g, SCAT)
    local fires = findFires(rng, g)
    local wins, x = G.EvalLines(g)
    local add = 0
    if eggs >= 3 then add = math.max(0, math.min(G.FREE, G.MAX_FREE - played - left)) end
    left = left + add
    total = total + x
    local lock = #fires >= G.TRIGGER
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, stops = stops,
      wins = wins, win = x, eggs = eggs, fires = fires, lock = lock, retrigger = add, total = total }
    if lock then
      total = total + deepBreath(rng, fires, steps, "fs")
      steps[#steps + 1] = { type = "fs_resume", n = played, left = left, total = total }
    end
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

function G.NewLevels() return {} end

function G.Spin(rng)
  local steps = {}
  local g, stops = draw(rng, G.Strips.base)
  local wins, x = G.EvalLines(g)
  local fires = findFires(rng, g)
  local eggs = countSym(g, SCAT)
  local lock = #fires >= G.TRIGGER
  local total = x
  steps[1] = { type = "spin", grid = g, stops = stops, wins = wins, win = x, fires = fires, eggs = eggs, lock = lock }
  if lock then total = total + deepBreath(rng, fires, steps, "fires") end
  if eggs >= 3 then total = total + freeGames(rng, steps) end
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
