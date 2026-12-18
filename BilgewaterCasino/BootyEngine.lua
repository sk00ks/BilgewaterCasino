-- Booty Bay Boys: Fully Loaded: game math, on the original's rules.
--
-- 4 reels of 3-5-5-3 rows, 225 ways, 3 or 4 of a kind from the leftmost reel.
-- WILD (the Tramp Stamp Anchor) stands in for every paying symbol.
-- MESSAGE IN A BOTTLE (expanding ways): turns into 2 to 4 of one paying symbol; every bottle
--   on a spin reveals the same symbol.
-- FLAMING GROG (molotov): turns wild and sets its whole reel ablaze with Hot Spots.
-- Every position carries a multiplier (1x to start). A way's multiplier is its
--   positions' multipliers multiplied together.
-- WIN RESPINS: wins pay, then only the winning positions respin. Each winning
--   position's multiplier goes up +1, or +2 on a Hot Spot, and one new Hot Spot
--   lights at random. It goes on while there are wins.
-- HOT SPOTS also light at random as a spin lands (+1 position multiplier each).
-- BOMBS land on spins with no win and go off in order:
--   COCONUT adds +5 to +100 to its position; DYNAMITE (KEG) clears its row and column;
--   NAVAL MINE clears every low symbol. Cleared positions get +1 (+2 on a Hot Spot)
--   and refill, which can start win respins.
-- 3 SHORE LEAVE passes start SHORE LEAVE (5 spins); 4 start SHIPWRECKED & LOADED
--   (7 spins, more Hot Spots). The triggering spin's multipliers and Hot Spots come
--   along and stay for the whole round. After a round an EXTRA SPIN can be bought
--   with the board as it stands; its price comes from that board.
-- RIDING THE KRAKEN: a win of 20,000x ends the round.
-- Buys: Pump It Up 2.5x a spin, Big Load 9x (positions start at 3x), Bigger
--   Load 80x (6x), Shore Leave 100x, Lucky Dip 220x, Shipwrecked & Loaded 500x,
--   Coconut Cream 2000x. The Extra Spin is "Sloppy Seconds".
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.BootyEngine = G
G.ID = "booty"
G.NAME = "Booty Bay Boys: Fully Loaded"
ns.RegisterGame(G, {
  name = "Booty Bay Boys", by = "Fully Loaded",
  icon = { "Interface\\Icons\\INV_Misc_Bandana_01", "Interface\\Icons\\INV_Misc_Bandana_02", "Interface\\Icons\\INV_Drink_04" },
  blurb = "The Bloodsail boys have been at sea a long, long time, and Booty Bay is their first port in months. 225 ways, win respins that keep on coming, Hot Spots that make every position swell, hairy coconuts, big sticks of dynamite, and two bonus rounds where the board stays fully loaded. Ride the Kraken for 20,000x.",
  tagline = "They keep coming, and every position keeps swelling. Ride the Kraken for 20,000x.",
  tags = { "ways", "225 ways", "respins", "win respins", "multipliers", "xways", "wilds", "bombs", "free spins", "bonus buy",
    "feature buy", "pirates", "sailors", "booty bay", "bloodsail", "seamen", "semen", "loads", "kraken", "coconut", "innuendo" },
  rtp = "96.04%", volatility = "High", maxWin = 20000, color = { 0.95, 0.45, 0.6 }, buy = true, modes = true,
})
G.MAX_WIN_X = 20000
G.COLS, G.ROWS = 4, 5
G.HEIGHT = { 3, 5, 5, 3 }
G.TOP = { 2, 1, 1, 2 } -- the first row each reel uses (reels 1 and 4 sit in the middle)

-- symbols: 1-4 high, 5-9 low, then the specials
local WILD, XWAYS, GROG, PASS, COCONUT, KEG, MINE = 10, 11, 12, 13, 14, 15, 16
G.WILD, G.XWAYS, G.GROG, G.PASS, G.COCONUT, G.KEG, G.MINE = WILD, XWAYS, GROG, PASS, COCONUT, KEG, MINE
G.PAYING = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }
G.LOW = { [5] = true, [6] = true, [7] = true, [8] = true, [9] = true }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [1] = sym("Well-Hung Hammerhead", "INV_Misc_Fish_35", "INV_Misc_Fish_23"),
  [2] = sym("Oiled-Up Deckhand", "Achievement_Character_Human_Male", "INV_Shirt_12"),
  [3] = sym("Long John's Spyglass", "INV_Misc_Spyglass_02", "INV_Misc_Spyglass_01"),
  [4] = sym("Grabby Squid", "INV_Misc_Fish_13", "INV_Misc_Fish_10"),
  [5] = sym("Cream Rum", "INV_Drink_12", "INV_Drink_10"),
  [6] = sym("Pearl Necklace", "INV_Jewelry_Necklace_10", "INV_Misc_Gem_Pearl_02"),
  [7] = sym("Moist Clam", "INV_Misc_Shell_02", "INV_Misc_Shell_01"),
  [8] = sym("Sailor's Sausage", "INV_Misc_Food_53", "INV_Misc_Food_66"),
  [9] = sym("Loose Doubloon", "INV_Misc_Coin_04", "INV_Misc_Coin_01", "INV_Misc_Coin_17"),
  [WILD] = sym("Tramp Stamp Anchor", "INV_Misc_Anchor", "INV_Misc_Ticket_Tarot_Stack_01"),
  [XWAYS] = sym("Message in a Bottle", "INV_Drink_06", "INV_Drink_10"),
  [GROG] = sym("Flaming Grog", "INV_Drink_22", "Spell_Fire_Fire"),
  [PASS] = sym("Shore Leave Pass", "INV_Misc_Ticket_Darkmoon_01", "INV_Letter_15"),
  [COCONUT] = sym("Hairy Coconut", "INV_Misc_Food_02", "INV_Misc_Food_33"),
  [KEG] = sym("Big Stick of Dynamite", "INV_Misc_Bomb_07", "INV_Misc_Bomb_06"),
  [MINE] = sym("Naval Mine", "INV_Misc_Bomb_02", "INV_Misc_Bomb_01"),
}

-- pays for 3 / 4 of a kind, x total bet per way (the original's paytable)
G.Pays = {
  [1] = { 0.2, 0.4 },
  [2] = { 0.15, 0.25 },
  [3] = { 0.1, 0.15 },
  [4] = { 0.1, 0.15 },
  [5] = { 0.05, 0.05 }, [6] = { 0.05, 0.05 }, [7] = { 0.05, 0.05 }, [8] = { 0.05, 0.05 }, [9] = { 0.05, 0.05 },
}

G.SHORE_SPINS, G.WRECK_SPINS = 5, 7
G.COCONUTS = { { 5, 40 }, { 10, 30 }, { 15, 15 }, { 20, 10 }, { 100, 1.2 } }
G.FEATURES = {
  shore = { name = "Shore Leave", spins = G.SHORE_SPINS },
  wreck = { name = "Shipwrecked & Loaded", spins = G.WRECK_SPINS },
}

-- Modes: what a spin costs (x bet). Extra Spin is priced from the board (G.ExtraCost).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  booster = { cost = 2.5, name = "Pump It Up", short = "PUMPED" },
  load = { cost = 9, name = "Big Load", short = "BIG LOAD", start = 3 },
  loaded = { cost = 80, name = "Bigger Load", short = "BIGGER LOAD", start = 6 },
  shore = { cost = 100, name = "Buy Shore Leave", short = "SHORE LEAVE", buy = true, feature = "shore" },
  lucky = { cost = 220, name = "Lucky Dip", short = "LUCKY DIP", buy = true, feature = "lucky" },
  wreck = { cost = 500, name = "Buy Shipwrecked & Loaded", short = "SHIPWRECKED", buy = true, feature = "wreck" },
  coconut = { cost = 2000, name = "Coconut Cream", short = "COCONUT CREAM", buy = true, feature = "coconut" },
  extra = { cost = 0, name = "Sloppy Seconds", short = "SLOPPY SECONDS", buy = true, feature = "extra" },
}
G.MODE_ORDER = { "base", "booster", "load", "loaded", "shore", "lucky", "wreck", "coconut" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m, levels)
  m = G.CleanMode(m)
  if m == "extra" then
    local ex = levels and levels.extra
    return ex and ex.cost or 1e9 -- nothing to extend: priced out of reach
  end
  return G.MODES[m].cost
end

-- Tuned with tools/sim_booty.lua to the original (96.04%, high, 20,000x, hit rate ~20%,
-- bonus 1 in ~263; buys 96%).
G.Tune = {
  -- symbol weights per position: 1-9, WILD, XWAYS, GROG
  w = { 3, 3.5, 4, 4, 7, 7, 7.5, 7.5, 8, 0.75, 0.4, 0.16 },
  stack = 0.58,        -- chance a position repeats the symbol above it (reel stacks)
  xways = { { 2, 50 }, { 3, 33 }, { 4, 17 } }, -- how many symbols a bottle becomes
  hotBase = 0.004,     -- chance per position of a Hot Spot as a base spin lands
  -- each bonus: Hot Spot chance per position as a spin lands, reel stacking, bomb chance
  shore = { hot = 0.065, stack = 0.82, bomb = 0.3 },
  wreck = { hot = 0.14, stack = 0.72, bomb = 0.35 },
  coconut = { hot = 0.12, stack = 0.7, bomb = 0.35, coconuts = 2 },
  pass = 0.104,        -- chance per reel of a Shore Leave pass (base)
  boost = 1.8,        -- Bonus Booster: pass chance times this
  bomb = 0.09,         -- chance a spin with no win drops bombs
  bombKinds = { { COCONUT, 45 }, { KEG, 35 }, { MINE, 20 } },
  bombMore = 0.3,      -- chance of each extra bomb (up to 3)
  loadHot = 0.004,     -- Hot Spot chance on Big Load spins
  loadedHot = 0.004,   -- ... on Bigger Load spins
  loadStack = 0.81,   -- reel stacking on Big Load spins
  loadedStack = 0.9,  -- ... on Bigger Load spins
  luckyWreck = 0.31,   -- Lucky Draw: chance it's Shipwrecked & Loaded
  buyHot = { shore = 7, wreck = 7 }, -- Hot Spots already lit when a round is bought
  extraA = 0.0197,     -- Extra Spin price: extraA * BoardLoad ^ extraB (fitted)
  extraB = 0.766,
}

---------------------------------------------------------------------------
-- The board
---------------------------------------------------------------------------

local function valid(c, r) return r >= G.TOP[c] and r < G.TOP[c] + G.HEIGHT[c] end
G.Valid = valid

local function newGrid(v)
  local g = {}
  for c = 1, G.COLS do
    g[c] = {}
    if v ~= nil then for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do g[c][r] = v end end
  end
  return g
end
G.NewGrid = newGrid

local function copyGrid(g)
  local n = newGrid()
  for c = 1, G.COLS do for r, v in pairs(g[c]) do n[c][r] = v end end
  return n
end
G.CopyGrid = copyGrid

local function positions()
  local list = {}
  for c = 1, G.COLS do for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do list[#list + 1] = { c, r } end end
  return list
end
local ALL = positions()
G.POSITIONS = ALL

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
  for i = 1, #w do total = total + w[i] end
  local x = rng() * total
  for i = 1, #w do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 9
end

-- Ways for one grid. b: { sym = grid, k = grid of how many symbols a revealed bottle
-- holds, m = grid of position multipliers }.
-- Returns the wins ({ sym, n, ways, x, cells }) and their total.
function G.Evaluate(b)
  local wins, total = {}, 0
  for _, s in ipairs(G.PAYING) do
    local count, extra, cells = {}, {}, {}
    local n = 0
    for c = 1, G.COLS do
      local cnt, ex = 0, 0
      for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
        local x = b.sym[c][r]
        if x == s or x == WILD then
          local k = (b.k and b.k[c][r]) or 1
          cnt = cnt + k
          ex = ex + k * (b.m and b.m[c][r] or 1)
          cells[#cells + 1] = { c, r }
        end
      end
      if cnt == 0 then break end
      count[c], extra[c] = cnt, ex
      n = c
    end
    if n >= 3 then
      -- every way pays its positions' multipliers multiplied together; summed over
      -- all ways that's the product, reel by reel, of each reel's multiplier sum
      local ways, prod = 1, 1
      for c = 1, n do ways, prod = ways * count[c], prod * extra[c] end
      local pay = G.Pays[s][n - 2]
      local x = pay * prod
      -- only the cells on the winning reels
      local inWin = {}
      for _, p in ipairs(cells) do if p[1] <= n then inWin[#inWin + 1] = p end end
      wins[#wins + 1] = { sym = s, n = n, ways = ways, x = x, mult = prod / ways, cells = inWin }
      total = total + x
    end
  end
  return wins, total
end

-- One full spin on a board: land, reveal, set alight, win respins, bombs.
-- st: { m = multipliers, hot = Hot Spots (persist in a bonus), o = options }
--   o: { w, hot = chance per position of a new Hot Spot as it lands, pass = per-reel
--        pass chance or nil, bombs = true, coconuts = forced coconuts }
-- Returns the spin's win and how many passes landed.
local function playSpin(rng, steps, st, o)
  local T = G.Tune
  local m, hot = st.m, st.hot
  local b = { sym = newGrid(), k = newGrid(), m = m }
  -- each reel lands like a strip: symbols come in stacks
  for c = 1, G.COLS do
    local prev
    for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
      local x
      if prev and prev <= 9 and rng() < (o.stack or T.stack) then x = prev else x = drawCell(rng, o.w) end
      b.sym[c][r] = x
      prev = x
    end
  end
  local passes = 0
  if o.pass then
    for c = 1, G.COLS do
      if rng() < o.pass then
        local r = G.TOP[c] + floor(rng() * G.HEIGHT[c])
        b.sym[c][r] = PASS
        passes = passes + 1
      end
    end
  end
  -- Hot Spots light as the reels land
  local lit = {}
  if o.hot and o.hot > 0 then
    for _, p in ipairs(ALL) do
      if not hot[p[1]][p[2]] and rng() < o.hot then
        hot[p[1]][p[2]] = true
        m[p[1]][p[2]] = m[p[1]][p[2]] + 1
        lit[#lit + 1] = { p[1], p[2], m[p[1]][p[2]] }
      end
    end
  end
  steps[#steps + 1] = { type = "reels", grid = copyGrid(b.sym), m = copyGrid(m), hot = copyGrid(hot), lit = lit, passes = passes }

  local revealed -- the one symbol every bottle on this spin turns into
  local function settle(cellsChanged)
    -- bottles open, grog burns
    local opened, burned = {}, {}
    for _, p in ipairs(cellsChanged) do
      local c, r = p[1], p[2]
      local x = b.sym[c][r]
      if x == XWAYS then
        revealed = revealed or G.PAYING[1 + floor(rng() * #G.PAYING)]
        b.sym[c][r] = revealed
        b.k[c][r] = pick(rng, T.xways)
        opened[#opened + 1] = { c, r, b.k[c][r] }
      elseif x == GROG then
        b.sym[c][r] = WILD
        burned[#burned + 1] = { c, r }
      end
    end
    if #opened > 0 then steps[#steps + 1] = { type = "xways", sym = revealed, cells = opened } end
    if #burned > 0 then
      local fire = {}
      for _, p in ipairs(burned) do
        local c = p[1]
        for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
          if not hot[c][r] then
            hot[c][r] = true
            m[c][r] = m[c][r] + 1
            fire[#fire + 1] = { c, r, m[c][r] }
          end
        end
      end
      steps[#steps + 1] = { type = "grog", cells = burned, fire = fire }
    end
  end
  settle(ALL)

  local total, bombed, rounds = 0, false, 0
  while true do
    local wins, win = G.Evaluate(b)
    if #wins > 0 then
      rounds = rounds + 1
      total = total + win
      steps[#steps + 1] = { type = "wins", wins = wins, win = win, total = total }
      if st.cap and st.cap() + total >= G.MAX_WIN_X then break end
      -- the winning positions go up, a new Hot Spot lights, and they respin
      local seen, ups = {}, {}
      for _, w in ipairs(wins) do
        for _, p in ipairs(w.cells) do
          local key = p[1] * 10 + p[2]
          if not seen[key] then
            seen[key] = true
            m[p[1]][p[2]] = m[p[1]][p[2]] + (hot[p[1]][p[2]] and 2 or 1)
            ups[#ups + 1] = { p[1], p[2], m[p[1]][p[2]] }
          end
        end
      end
      local free = {}
      for _, p in ipairs(ALL) do if not hot[p[1]][p[2]] then free[#free + 1] = p end end
      local newHot
      if #free > 0 then
        local p = free[1 + floor(rng() * #free)]
        hot[p[1]][p[2]] = true
        m[p[1]][p[2]] = m[p[1]][p[2]] + 1
        newHot = { p[1], p[2], m[p[1]][p[2]] }
      end
      steps[#steps + 1] = { type = "pump", cells = ups, hot = newHot }
      for _, p in ipairs(ups) do
        b.sym[p[1]][p[2]] = drawCell(rng, o.w)
        b.k[p[1]][p[2]] = nil
      end
      steps[#steps + 1] = { type = "respin", cells = ups, grid = copyGrid(b.sym) }
      settle(ups)
    else
      -- no win: bombs may drop (once a spin), clear positions and refill them
      local nb = 0
      if not bombed then
        if o.coconuts and o.coconuts > 0 then nb = o.coconuts
        elseif o.bombs and rng() < (o.bomb or T.bomb) then
          nb = 1
          while nb < 3 and rng() < T.bombMore do nb = nb + 1 end
        end
      end
      if nb == 0 then break end
      bombed = true
      local order, used = {}, {}
      for i = 1, nb do
        local p
        repeat p = ALL[1 + floor(rng() * #ALL)] until not used[p[1] * 10 + p[2]]
        used[p[1] * 10 + p[2]] = true
        local kind = (o.coconuts and o.coconuts > 0) and COCONUT or pick(rng, T.bombKinds)
        order[i] = { c = p[1], r = p[2], kind = kind }
        b.sym[p[1]][p[2]] = kind
      end
      steps[#steps + 1] = { type = "bombs", grid = copyGrid(b.sym), bombs = order }
      local cleared, list = {}, {}
      local function clear(c, r)
        local key = c * 10 + r
        if cleared[key] or not valid(c, r) then return end
        cleared[key] = true
        list[#list + 1] = { c, r }
      end
      for _, bo in ipairs(order) do
        local blast = { type = "blast", c = bo.c, r = bo.r, kind = bo.kind }
        local before = #list
        if bo.kind == COCONUT then
          blast.add = pick(rng, G.COCONUTS)
          m[bo.c][bo.r] = m[bo.c][bo.r] + blast.add
          clear(bo.c, bo.r)
        elseif bo.kind == KEG then
          for c = 1, G.COLS do clear(c, bo.r) end
          for r = G.TOP[bo.c], G.TOP[bo.c] + G.HEIGHT[bo.c] - 1 do clear(bo.c, r) end
        else
          clear(bo.c, bo.r)
          for _, p in ipairs(ALL) do if G.LOW[b.sym[p[1]][p[2]]] then clear(p[1], p[2]) end end
        end
        blast.cells = {}
        for i = before + 1, #list do blast.cells[#blast.cells + 1] = list[i] end
        steps[#steps + 1] = blast
      end
      -- every cleared position goes up, then refills
      local ups = {}
      for _, p in ipairs(list) do
        local c, r = p[1], p[2]
        m[c][r] = m[c][r] + (hot[c][r] and 2 or 1)
        ups[#ups + 1] = { c, r, m[c][r] }
        b.sym[c][r] = drawCell(rng, o.w)
        b.k[c][r] = nil
      end
      steps[#steps + 1] = { type = "pump", cells = ups, bombs = true }
      steps[#steps + 1] = { type = "respin", cells = ups, grid = copyGrid(b.sym) }
      settle(ups)
    end
  end
  -- passes count where they stand at the end (a respin can't take them away: they
  -- never win, so they never respin; a bomb clearing one takes it)
  local final = 0
  for _, p in ipairs(ALL) do if b.sym[p[1]][p[2]] == PASS then final = final + 1 end end
  return total, final
end

---------------------------------------------------------------------------
-- Bonus rounds
---------------------------------------------------------------------------

local function freshState(start)
  return { m = newGrid(start or 1), hot = newGrid() }
end

local function bonusWeights(T) return T.w end

-- How loaded a board is: ways pay the product of their positions' multipliers, so
-- what a spin is worth grows with the product of each reel's multiplier sum (reel 4
-- only counts when a way reaches it). A clean board is 3 x 5 x 5 x 2 = 150.
function G.BoardLoad(st)
  local S = {}
  for c = 1, G.COLS do
    local s = 0
    for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do s = s + st.m[c][r] end
    S[c] = s
  end
  return S[1] * S[2] * S[3] * (1 + S[4] / 3)
end

-- The Extra Spin price (x bet): what one more spin on this board is worth, from a
-- fit over simulated boards (tools/sim_booty.lua fit), at the game's 96% return.
-- A closed form, so both clients agree on it.
function G.ExtraCost(st)
  local T = G.Tune
  local x = T.extraA * G.BoardLoad(st) ^ T.extraB / 0.9604
  return floor(x * 10 + 0.5) / 10
end

-- A bonus round: spins with the board's multipliers and Hot Spots kept throughout.
local function bonusRound(rng, steps, feature, st, spins, prof, startTotal)
  local total = 0
  st.cap = function() return (startTotal or 0) + total end
  steps[#steps + 1] = { type = "fs_start", feature = feature, spins = spins, m = copyGrid(st.m), hot = copyGrid(st.hot) }
  for n = 1, spins do
    steps[#steps + 1] = { type = "fs_spin", feature = feature, n = n, left = spins - n }
    local win = playSpin(rng, steps, st, { w = bonusWeights(G.Tune), hot = prof.hot, stack = prof.stack, bomb = prof.bomb, bombs = true, coconuts = prof.coconuts })
    total = total + win
    steps[#steps + 1] = { type = "spin_end", win = win, total = total, fs = true }
    if (startTotal or 0) + total >= G.MAX_WIN_X then break end
  end
  st.cap = nil
  steps[#steps + 1] = { type = "fs_end", feature = feature, total = total, spins = spins }
  return total
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / booster / load / loaded (spins), shore / lucky / wreck / coconut (buys),
-- extra (one more spin on the board a bonus round left; needs levels.extra).
function G.Spin(rng, levels, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local M = G.MODES[mode]
  local steps = { { type = "start", mode = mode } }
  local total, feature, st = 0, nil, nil
  local outLevels = {}
  if mode == "extra" then
    local ex = levels and levels.extra
    st = ex and { m = copyGrid(ex.m), hot = copyGrid(ex.hot) } or freshState()
    feature = "extra"
    steps[#steps + 1] = { type = "bought", feature = "extra", m = copyGrid(st.m), hot = copyGrid(st.hot) }
    st.cap = function() return total end
    local prof = T[ex and ex.feature or "shore"] or T.shore
    local win = playSpin(rng, steps, st, { w = bonusWeights(T), hot = prof.hot, stack = prof.stack, bomb = prof.bomb, bombs = true })
    st.cap = nil
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, total = total, fs = true }
    outLevels.extra = { m = st.m, hot = st.hot, feature = ex and ex.feature or "shore", cost = G.ExtraCost(st) }
  elseif M.buy then
    feature = M.feature
    if feature == "lucky" then feature = rng() < T.luckyWreck and "wreck" or "shore" end
    if feature == "coconut" then feature = "wreck" end
    steps[#steps + 1] = { type = "bought", feature = feature, lucky = mode == "lucky", coconut = mode == "coconut" }
    st = freshState()
    -- a bought round starts the way a triggering spin would leave it: Hot Spots lit
    local lit = {}
    local want = (mode == "coconut" and 0) or (T.buyHot[feature] or 0)
    local free = {}
    for _, p in ipairs(ALL) do free[#free + 1] = p end
    for i = 1, min(want, #free) do
      local j = i + floor(rng() * (#free - i + 1))
      free[i], free[j] = free[j], free[i]
      local c, r = free[i][1], free[i][2]
      st.hot[c][r] = true
      st.m[c][r] = st.m[c][r] + 1
      lit[#lit + 1] = { c, r, st.m[c][r] }
    end
    if #lit > 0 then steps[#steps + 1] = { type = "prelit", cells = lit } end
    total = bonusRound(rng, steps, feature, st, feature == "wreck" and G.WRECK_SPINS or G.SHORE_SPINS,
      mode == "coconut" and T.coconut or T[feature], 0)
  else
    st = freshState(M.start)
    local pass = T.pass * (mode == "booster" and T.boost or 1)
    st.cap = function() return 0 end
    local win, passes = playSpin(rng, steps, st, { w = T.w, hot = (mode == "loaded" and T.loadedHot) or (mode == "load" and T.loadHot) or T.hotBase, stack = (mode == "loaded" and T.loadedStack) or (mode == "load" and T.loadStack) or nil, pass = pass, bombs = true })
    st.cap = nil
    total = win
    if passes >= 4 then feature = "wreck" elseif passes >= 3 then feature = "shore" end
    steps[#steps + 1] = { type = "spin_end", win = win, passes = passes, trigger = feature, total = total }
    if feature and total < G.MAX_WIN_X then
      total = total + bonusRound(rng, steps, feature, st, feature == "wreck" and G.WRECK_SPINS or G.SHORE_SPINS, T[feature], total)
    end
  end
  if feature and feature ~= "extra" then
    outLevels.extra = { m = st.m, hot = st.hot, feature = feature, cost = G.ExtraCost(st) }
  end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  if capped then outLevels.extra = nil end -- Riding the Kraken ends it all
  if outLevels.extra then steps[#steps + 1] = { type = "extra_offer", cost = outLevels.extra.cost } end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = outLevels, bought = M.buy or false, mode = mode, feature = feature }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
