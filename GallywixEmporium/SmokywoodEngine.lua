-- Greatfather Winter's Smokywood Sweets 1000: game math, on Sugar Rush 1000's rules.
--
-- 7 columns x 7 rows, CLUSTER PAYS: 5+ matching sweets touching up, down, left or
-- right pay. Every win TUMBLES: the winning sweets are unwrapped, the rest drop and
-- new ones fall in, until no win is left.
-- ORNAMENT SPOTS: when a winning sweet is unwrapped its spot is marked. The next win
-- on a marked spot lights a x2 ornament there, and every win after that doubles it,
-- up to x1024. A cluster's win is multiplied by its ornaments added together. In the
-- base game the spots clear after each spin.
-- WINTER VEIL BELLS are the scatter: 3 / 4 / 5 / 6 / 7+ start 10 / 12 / 15 / 20 /
-- 30 free spins, where the marked spots and ornaments STAY for the whole round. 3+
-- bells in the free spins add spins on the same table. The free spins can be
-- bought for 100x the bet; SUPER FREE SPINS (500x) start with every spot lit at x2.
-- Max win 25,000x. (The "1000" edition of the Hallow's Treats grid.)
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.SmokywoodEngine = G
G.ID = "smokywood"
G.NAME = "Greatfather Winter's Smokywood Sweets 1000"
ns.RegisterGame(G, {
  name = "Smokywood Sweets 1000", by = "Greatfather Winter's",
  icon = { "Interface\\Icons\\INV_Holiday_Christmas_Present_01", "Interface\\Icons\\INV_Misc_Gift_01", "Interface\\Icons\\INV_Food_ChristmasFruitcake_01" },
  blurb = "Winter Veil sweets on a 7x7 cluster grid: wins tumble, unwrapped sweets mark their spot, and every win on a marked spot lights and doubles an ornament multiplier up to x1024. In the free spins the ornaments stay all round. Top win 25,000x. Feature buy and Super Free Spins.",
  tagline = "Tumbling 7x7 clusters. Every winning spot lights an ornament multiplier that doubles up to x1024.",
  tags = { "cluster pays", "tumble", "cascades", "multipliers", "multiplier spots", "free spins", "bonus buy", "feature buy",
    "super free spins", "1000", "candy", "sweets", "sugar", "smokywood", "winter veil", "christmas", "greatfather winter", "presents", "bell", "snow" },
  rtp = "96.50%", volatility = "Very high", maxWin = 25000, color = { 0.9, 0.2, 0.25 }, buy = true, modes = true,
})
G.MAX_WIN_X = 25000
G.COLS, G.ROWS = 7, 7
G.MIN_CLUSTER = 5
G.MAX_ORNAMENT = 1024

-- Symbols
local P1, P2, P3, P4, P5, P6, P7 = 1, 2, 3, 4, 5, 6, 7
local BELL = 8
G.BELL = BELL
G.PAYING = { P1, P2, P3, P4, P5, P6, P7 }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [P1] = sym("Greatfather's Gift", "INV_Holiday_Christmas_Present_01", "INV_Misc_Gift_05", "INV_Misc_Gem_Ruby_01"),
  [P2] = sym("Smokywood Fruitcake", "INV_Food_ChristmasFruitcake_01", "INV_Misc_Food_25", "INV_Misc_Gem_Topaz_01"),
  [P3] = sym("Gaily Wrapped Present", "INV_Holiday_Christmas_Present_02", "INV_Misc_Gift_02", "INV_Misc_Gem_Emerald_01"),
  [P4] = sym("Festive Wrapping", "INV_Holiday_Christmas_Wrapping_01", "INV_Misc_GiftWrap_01", "INV_Misc_Gem_Amethyst_01"),
  [P5] = sym("Ticking Present", "INV_Holiday_Christmas_Present_03", "INV_Misc_Gift_03", "INV_Misc_Gem_Sapphire_01"),
  [P6] = sym("Snowball", "INV_Ammo_Snowball", "INV_Misc_Gem_Pearl_04", "INV_Misc_Gem_Diamond_01"),
  [P7] = sym("Candy Wrapping", "INV_Misc_GiftWrap_02", "INV_Misc_Gift_04", "INV_Misc_Gem_Pearl_05"),
  [BELL] = sym("Winter Veil Bell", "Achievement_WorldEvent_Mistletoe", "INV_Misc_Bell_01", "INV_Holiday_Christmas_Wrapping_03"),
}

-- Cluster pays, x total bet, by size: 5, 6, 7, 8, 9, 10-11, 12-14, 15+
G.Pays = {
  [P1] = { 1, 1.5, 1.75, 2, 2.5, 5, 15, 150 },
  [P2] = { 0.75, 1, 1.25, 1.5, 2, 3, 10, 100 },
  [P3] = { 0.5, 0.75, 1, 1.25, 1.5, 2.5, 7.5, 60 },
  [P4] = { 0.4, 0.5, 0.75, 1, 1.25, 2, 5, 40 },
  [P5] = { 0.3, 0.4, 0.5, 0.75, 1, 1.5, 3, 30 },
  [P6] = { 0.25, 0.3, 0.4, 0.5, 0.75, 1.25, 2.5, 25 },
  [P7] = { 0.2, 0.25, 0.3, 0.4, 0.5, 1, 2, 20 },
}
local function payIndex(n)
  if n >= 15 then return 8 elseif n >= 12 then return 7 elseif n >= 10 then return 6 end
  return n - 4
end
G.FREE_SPINS = { [3] = 10, [4] = 12, [5] = 15, [6] = 20, [7] = 30 }
G.MAX_FREE_SPINS = 150
function G.FreeSpinsFor(n) return G.FREE_SPINS[min(7, n)] or 0 end

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  buy = { cost = 100, name = "Buy Free Spins", buy = true },
  super = { cost = 500, name = "Buy Super Free Spins", buy = true, desc = "every spot starts lit at x2" },
}
G.MODE_ORDER = { "base", "buy", "super" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end

-- Tuned with tools/sim_smokywood.lua (900k spins and ~60k buys of each kind over 6 seeds)
-- to Sugar Rush 1000 (96.50%, high volatility, 25,000x):
--   base ~94-97%: hit rate ~32%, free spins 1 in ~400
--   free spins buy ~95-96%; Super Free Spins ~95%
-- The x1,024 ornaments snowball: runs of 6,000 buys swing +-10%, and the free spins
-- move a lot on the last two sweet weights (fsw, superFsw), so change them in small steps.
G.Tune = {
  payScale = 4.18,    -- multiplies every cluster pay
  -- sweet weights per cell (base game, free spins)
  w = { 6, 8, 9, 10, 11, 12, 13 },
  fsw = { 5, 6, 7, 8, 9, 15.2, 17.85 },
  superFsw = { 5, 6, 7, 8, 9, 14.6, 16.83 },   -- the Super Free Spins (every spot starts at x2)
  bell = 0.36,     -- bell weight per cell (base)
  fsBell = 0.42,   -- bell weight per cell (free spins)
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function drawCell(rng, w, pw)
  local total = pw
  for i = 1, 7 do total = total + w[i] end
  local x = rng() * total
  for i = 1, 7 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return BELL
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

-- Clusters of 5+ sweets, orthogonally connected: { sym, n, cells, base, mult, x }.
-- spots[c][r]: nil (clear), 0 (marked) or a ornament (2..128).
function G.Clusters(g, spots)
  local seen = newGrid()
  local list = {}
  for c = 1, G.COLS do
    for r = 1, G.ROWS do
      local s = g[c][r]
      if s and s <= 7 and not seen[c][r] then
        local cells, stack = {}, { { c, r } }
        seen[c][r] = true
        while #stack > 0 do
          local p = table.remove(stack)
          cells[#cells + 1] = p
          local pc, pr = p[1], p[2]
          local nb = { { pc - 1, pr }, { pc + 1, pr }, { pc, pr - 1 }, { pc, pr + 1 } }
          for k = 1, 4 do
            local nc, nr = nb[k][1], nb[k][2]
            if nc >= 1 and nc <= G.COLS and nr >= 1 and nr <= G.ROWS and not seen[nc][nr] and g[nc][nr] == s then
              seen[nc][nr] = true
              stack[#stack + 1] = { nc, nr }
            end
          end
        end
        if #cells >= G.MIN_CLUSTER then
          table.sort(cells, function(a, b) return a[1] * 10 + a[2] < b[1] * 10 + b[2] end)
          local base = G.Pays[s][payIndex(#cells)] * G.Tune.payScale
          local mult = 0
          for _, p in ipairs(cells) do
            local v = spots and spots[p[1]][p[2]]
            if v and v > 0 then mult = mult + v end
          end
          list[#list + 1] = { sym = s, n = #cells, cells = cells, base = base, mult = mult, x = mult > 0 and base * mult or base }
        end
      end
    end
  end
  return list
end

---------------------------------------------------------------------------
-- One spin: the drop and every tumble. spots carry over in the free spins.
-- st: { w, pw, spots }. Returns the spin's win and its bell count.
---------------------------------------------------------------------------

local function playSpin(rng, steps, st)
  local g = newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do g[c][r] = drawCell(rng, st.w, st.pw) end
  end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g) }
  local spots = st.spots
  local win = 0
  while true do
    local clusters = G.Clusters(g, spots)
    if #clusters == 0 then break end
    local x, removed, gone, changed = 0, {}, {}, {}
    for k = 1, #clusters do
      x = x + clusters[k].x
      for _, p in ipairs(clusters[k].cells) do
        removed[#removed + 1] = p
        gone[p[1] * 10 + p[2]] = true
      end
    end
    -- unwrapped sweets mark their spots; marked spots light or double their ornament
    for _, p in ipairs(removed) do
      local v = spots[p[1]][p[2]]
      local nv = (v == nil and 0) or (v == 0 and 2) or min(G.MAX_ORNAMENT, v * 2)
      spots[p[1]][p[2]] = nv
      changed[#changed + 1] = { p[1], p[2], nv }
    end
    win = win + x
    -- tumble
    for c = 1, G.COLS do
      local keep, nk = {}, 0
      for r = G.ROWS, 1, -1 do
        if not gone[c * 10 + r] then nk = nk + 1 keep[nk] = g[c][r] end
      end
      local d = G.ROWS
      for k = 1, nk do g[c][d] = keep[k] d = d - 1 end
      for r = d, 1, -1 do g[c][r] = drawCell(rng, st.w, st.pw) end
    end
    steps[#steps + 1] = { type = "tumble", clusters = clusters, win = x, total = win, removed = removed, spots = changed, grid = copyGrid(g) }
  end
  return win, count(g, BELL)
end

local function freeSpins(rng, steps, spins, super)
  local T = G.Tune
  local st = { w = super and T.superFsw or T.fsw, pw = T.fsBell, spots = newGrid() }
  if super then for c = 1, G.COLS do for r = 1, G.ROWS do st.spots[c][r] = 2 end end end
  local left, played, total = spins, 0, 0
  steps[#steps + 1] = { type = "fs_start", spins = spins, super = super or nil }
  while left > 0 and total < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left }
    local win, bells = playSpin(rng, steps, st)
    local add = 0
    if bells >= 3 then add = max(0, min(G.FreeSpinsFor(bells), G.MAX_FREE_SPINS - played - left)) end
    left = left + add
    total = total + win
    steps[#steps + 1] = { type = "spin_end", win = win, bells = bells, add = add, left = left, total = total, fs = true }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / buy / super.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local steps = { { type = "start", mode = mode } }
  local total, spins = 0, 0
  if mode == "buy" or mode == "super" then
    steps[#steps + 1] = { type = "bought" }
    spins = G.FREE_SPINS[3]
  else
    local win, bells = playSpin(rng, steps, { w = T.w, pw = T.bell, spots = newGrid() })
    spins = bells >= 3 and G.FreeSpinsFor(bells) or 0
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, bells = bells, trigger = spins > 0, spins = spins, total = total }
  end
  if spins > 0 then total = total + freeSpins(rng, steps, spins, mode == "super") end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = mode ~= "base", mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
