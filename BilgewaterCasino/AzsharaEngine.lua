-- Queen Azshara: game math.
--
-- The original's rules. 5 reels x 3 rows, 20 fixed lines paying left to right.
-- QUEEN AZSHARA is wild on every reel and stands in for everything but the scatter.
-- A win she stands in for pays double. Lines of only Azshara pay her own (top) pays.
-- The WELL OF ETERNITY is the scatter: 2 / 3 / 4 / 5 anywhere pay 2x / 5x / 20x / 100x
-- the bet, and 3 or more start ETERNAL NIGHT: 15 free spins with every win x3.
-- 3 or more Wells in Eternal Night add 15 more spins (up to 180 in all).
-- No bonus buy: a straight Vegas game.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.AzsharaEngine = G
G.ID = "azshara"
G.NAME = "Queen Azshara"
ns.RegisterGame(G, {
  name = "Queen Azshara", by = "Zin-Azshari's",
  icon = { "Interface\\Icons\\Achievement_Boss_Azshara", "Interface\\Icons\\Achievement_Character_Nightelf_Female", "Interface\\Icons\\INV_Crown_02" },
  blurb = "The classic Vegas queen of the reels. Queen Azshara is wild and doubles every win she's in. 3 Wells of Eternity start Eternal Night: 15 free spins with every win tripled, and they come again and again.",
  tagline = "Azshara doubles every win she touches. Eternal Night: 15 free spins, all wins x3.",
  tags = { "lines", "20 lines", "azshara", "queen", "highborne", "night elf", "free spins", "x3", "multiplier", "vegas", "classic", "egypt", "nile" },
  rtp = "~96%", volatility = "Medium", maxWin = 10000, color = { 0.5, 0.75, 1 },
})
G.MAX_WIN_X = 10000
G.ROWS = 3

local WILD, SCAT = 1, 2
local H1, H2, H3, H4 = 3, 4, 5, 6
local L1, L2, L3, L4, L5, L6 = 7, 8, 9, 10, 11, 12
G.WILD, G.SCAT = WILD, SCAT

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Queen Azshara", "Achievement_Boss_Azshara", "Achievement_Character_Nightelf_Female"),
  [SCAT] = sym("Well of Eternity", "Spell_Arcane_Arcane04", "INV_Misc_Orb_02", "Spell_Arcane_PortalDalaran"),
  [H1] = sym("Tidal Crown", "INV_Crown_02", "INV_Crown_01"),
  [H2] = sym("Eye of Azshara", "INV_Misc_Eye_04", "INV_Misc_Gem_Sapphire_02", "INV_Misc_Orb_01"),
  [H3] = sym("Moon Lily", "INV_Misc_Flower_02", "INV_Misc_Herb_19"),
  [H4] = sym("Moon Key", "Spell_Nature_MoonKey", "INV_Misc_Key_03"),
  [L1] = sym("Pearl", "INV_Misc_Gem_Pearl_03", "INV_Misc_Gem_Pearl_02"),
  [L2] = sym("Sea Shell", "INV_Misc_Shell_01", "INV_Misc_Shell_03"),
  [L3] = sym("Highborne Ring", "INV_Jewelry_Ring_03", "INV_Jewelry_Ring_01"),
  [L4] = sym("Arcane Tome", "INV_Misc_Book_08", "INV_Misc_Book_06"),
  [L5] = sym("Scroll", "INV_Scroll_03", "INV_Scroll_02"),
  [L6] = sym("Moonsilk", "INV_Fabric_Silk_02", "INV_Fabric_Silk_01"),
}
G.PAYING = { WILD, H1, H2, H3, H4, L1, L2, L3, L4, L5, L6 }

-- Pays per line in coins of a 20-line bet (x bet = coins / 20, before Tune.payScale).
G.Pays = {
  [WILD] = { [2] = 10, [3] = 200, [4] = 1000, [5] = 10000 },
  [H1] = { [2] = 2, [3] = 25, [4] = 100, [5] = 750 },
  [H2] = { [2] = 2, [3] = 25, [4] = 100, [5] = 750 },
  [H3] = { [3] = 20, [4] = 80, [5] = 400 },
  [H4] = { [3] = 15, [4] = 75, [5] = 250 },
  [L1] = { [3] = 10, [4] = 50, [5] = 125 },
  [L2] = { [3] = 10, [4] = 50, [5] = 125 },
  [L3] = { [3] = 5, [4] = 30, [5] = 100 },
  [L4] = { [3] = 5, [4] = 30, [5] = 100 },
  [L5] = { [3] = 5, [4] = 25, [5] = 100 },
  [L6] = { [2] = 2, [3] = 5, [4] = 25, [5] = 100 },
}
G.LINE_COINS = 20

G.SCATTER_PAY = { [2] = 2, [3] = 5, [4] = 20, [5] = 100 }
G.FREE = 15
G.FS_MULT = 3
G.MAX_FREE = 180

G.Tune = {
  -- tools/sim_azshara.lua (3M spins at 1.04 gave 96.9%): base lines ~62%, Well pays ~14%,
  -- Eternal Night 1 in ~190 (~38x, ~20%), hit rate ~38%. ~96%.
  payScale = 1.03,  -- multiplies every line pay
  wilds = 2,        -- Azsharas per base strip, every reel
  fsWilds = 2,      -- per free-spin strip
  wells = 2,        -- Wells per base strip, every reel
  fsWells = 2,      -- per free-spin strip
  lowExtra = 4,     -- extra copies of each low symbol per strip (longer strips)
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
  return {
    { H1, 2, 1 }, { H2, 2, 1 }, { H3, 3, 1 }, { H4, 3, 1 },
    { H1, 1, 2 }, { H2, 1, 2 },
    { L1, 4 + T.lowExtra, 1 }, { L2, 4 + T.lowExtra, 1 }, { L3, 5 + T.lowExtra, 1 }, { L4, 5 + T.lowExtra, 1 }, { L5, 5 + T.lowExtra, 1 }, { L6, 5 + T.lowExtra, 1 },
    { WILD, fs and T.fsWilds or T.wilds, 1 },
    { SCAT, fs and T.fsWells or T.wells, 1 },
  }
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 9300 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 9400 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

-- Line wins. mult multiplies everything (Eternal Night's x3).
function G.EvalLines(g, mult)
  local scale = G.Tune.payScale / G.LINE_COINS * (mult or 1)
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    -- leading Azsharas
    local nw = 0
    while nw < 5 and g[nw + 1][line[nw + 1]] == WILD do nw = nw + 1 end
    local wildPay = G.Pays[WILD][nw] or 0
    local best, bestSym, bestN, doubled = wildPay, WILD, nw, false
    if nw < 5 then
      local s = g[nw + 1][line[nw + 1]]
      if s ~= SCAT then
        local n = nw + 1
        while n < 5 do
          local x = g[n + 1][line[n + 1]]
          if x == s or x == WILD then n = n + 1 else break end
        end
        local hasWild = nw > 0
        if not hasWild then
          for r = 1, n do if g[r][line[r]] == WILD then hasWild = true end end
        end
        local p = (G.Pays[s][n] or 0) * (hasWild and 2 or 1)
        if p > best then best, bestSym, bestN, doubled = p, s, n, hasWild end
      end
    end
    if best > 0 then
      local x = best * scale
      total = total + x
      wins[#wins + 1] = { line = li, sym = bestSym, n = bestN, x = x, doubled = doubled }
    end
  end
  return wins, total
end

local function draw(rng, strips)
  local g, stops = { {}, {}, {}, {}, {} }, {}
  for r = 1, 5 do
    local strip = strips[r]
    local stop = floor(rng() * #strip)
    stops[r] = stop
    for row = 1, 3 do g[r][row] = strip[(stop + row - 1) % #strip + 1] end
  end
  return g, stops
end

local function countSym(g, sy)
  local n = 0
  for r = 1, 5 do for row = 1, 3 do if g[r][row] == sy then n = n + 1 end end end
  return n
end

local function scatterPay(n) return G.SCATTER_PAY[n >= 5 and 5 or n] or 0 end

local function eternalNight(rng, steps)
  local left = G.FREE
  steps[#steps + 1] = { type = "fs_start", spins = left }
  local total, played = 0, 0
  while left > 0 do
    left = left - 1
    played = played + 1
    local g, stops = draw(rng, G.Strips.fs)
    local wins, x = G.EvalLines(g, G.FS_MULT)
    local wells = countSym(g, SCAT)
    local sc = scatterPay(wells) * G.FS_MULT
    local add = 0
    if wells >= 3 then add = math.max(0, math.min(G.FREE, G.MAX_FREE - played - left)) end
    left = left + add
    total = total + x + sc
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, stops = stops,
      wins = wins, win = x, wells = wells, scatter = sc, retrigger = add, total = total }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

function G.NewLevels() return {} end

function G.Spin(rng)
  local steps = {}
  local g, stops = draw(rng, G.Strips.base)
  local wins, x = G.EvalLines(g)
  local wells = countSym(g, SCAT)
  local sc = scatterPay(wells)
  local total = x + sc
  steps[1] = { type = "spin", grid = g, stops = stops, wins = wins, win = x, wells = wells, scatter = sc }
  if wells >= 3 then total = total + eternalNight(rng, steps) end
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
