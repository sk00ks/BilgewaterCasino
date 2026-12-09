-- Old Murk-Eye's Rainbow Catch: game math, on Le Fisherman's rules.
--
-- 6 columns x 5 rows, cluster pays: 5+ matching symbols touching up/down/left/
-- right pay. Every win is a SUPER CASCADE: every symbol of the winning kind
-- leaves the whole grid, the rest drop and new ones fall in. Each emptied spot
-- turns into a GOLDEN SHOAL. When a RAINBOW PEARL is on the grid after the
-- cascades, every golden shoal opens:
--   coins       copper 0.2-4x, silver 5-20x, gold 25-100x, sea diamond 150-500x
--   kelp charm  (green) multiplies the coins and nets next to it, 2-20x
--   golden kelp multiplies every coin and net on the grid, 2-20x
--   (multipliers on the same coin add up: a 3x and a 5x make 8x)
--   murloc net  collects the coins next to it
-- A rare EPIC PEARL turns the whole grid golden first.
-- 3 / 4 / 5 Fin Tokens start 10 free spins:
--   MURKY SHALLOWS  (3) golden shoals stay until a pearl opens them
--   STICKY TIDE     (4) golden shoals stay for the whole bonus, open on every
--                       pearl, and coins are worth at least 1x
--   ABYSSAL DEPTHS  (5, base game only) Sticky Tide with the meter full
-- In the bonuses the MRRGL METER fills with Fin Tokens: every 5 is a level and
-- +5 spins. Level 1: the pearl opens as a kelp charm too; 2: as a net; 3: as
-- golden kelp; 4: a pearl lands on every spin (and opens as a kelp charm).
-- Feature spins (paid every spin) and bonus buys are offered at the original's
-- prices. Max win 15,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.FishEngine = G
G.ID = "murlocs"
G.NAME = "Old Murk-Eye's Rainbow Catch"
ns.RegisterGame(G, {
  name = "Rainbow Catch", by = "Old Murk-Eye's",
  icon = { "Interface\\Icons\\INV_Misc_Head_Murloc_01", "Interface\\Icons\\INV_Misc_Fish_02", "Interface\\Icons\\INV_Fishingpole_02" },
  blurb = "Murloc fishing on a 6x5 cluster grid: super cascades leave golden shoals, and a Rainbow Pearl opens them into coins, kelp multipliers and murloc nets. Three free-spin bonuses with the Mrrgl Meter, feature spins and bonus buys.",
  tagline = "Cluster cascades leave golden shoals; a Rainbow Pearl turns them into coins, multipliers and nets.",
  tags = { "cluster pays", "cascades", "tumble", "free spins", "bonus buy", "feature buy", "feature spins", "multipliers", "coins", "murloc", "fish", "fishing", "rainbow", "pearl", "sea" },
  rtp = "96.33%", volatility = "Medium", maxWin = 15000, color = { 0.2, 0.8, 0.75 }, buy = true, modes = true,
})
G.MAX_WIN_X = 15000
G.COLS, G.ROWS = 6, 5
G.MIN_CLUSTER = 5

-- Symbols
local P1, P2, P3, P4, P5 = 1, 2, 3, 4, 5
local L1, L2, L3, L4, L5 = 6, 7, 8, 9, 10
local FIN, PEARL = 11, 12
G.FIN, G.PEARL = FIN, PEARL
G.PAYING = { P1, P2, P3, P4, P5, L1, L2, L3, L4, L5 }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [P1] = sym("Golden Mrgl-fish", "INV_Misc_Fish_03", "INV_Misc_Fish_31", "INV_Misc_Fish_02", "INV_Misc_Fish_01"),
  [P2] = sym("Murloc Spear", "INV_Spear_03", "INV_Spear_02", "INV_Spear_01"),
  [P3] = sym("Giant Clam", "INV_Misc_Shell_03", "INV_Misc_Shell_02", "INV_Misc_Shell_01"),
  [P4] = sym("Fishing Bobber", "INV_Misc_RunedOrb_01", "INV_Misc_Orb_03", "INV_Fishingpole_02"),
  [P5] = sym("Murloc Fin Cap", "INV_Helmet_15", "INV_Helmet_09", "INV_Misc_Bandana_01"),
  [L1] = sym("Black Pearl", "INV_Misc_Gem_Pearl_01", "INV_Misc_Gem_Pearl_07"),
  [L2] = sym("Crawler Claw", "INV_Misc_MonsterClaw_03", "INV_Misc_MonsterClaw_04"),
  [L3] = sym("Kelp", "INV_Misc_Herb_04", "INV_Misc_Herb_10"),
  [L4] = sym("Spiral Shell", "INV_Misc_Shell_04", "INV_Misc_Shell_01"),
  [L5] = sym("Bait Worm", "INV_Misc_MonsterTail_06", "INV_Misc_MonsterTail_03", "INV_Misc_MonsterTail_01"),
  [FIN] = sym("Fin Token", "INV_Misc_Coin_19", "INV_Misc_Coin_16", "INV_Misc_Coin_02"),
  [PEARL] = sym("Rainbow Pearl", "INV_Misc_Gem_Pearl_08", "INV_Misc_Gem_Pearl_03", "INV_Misc_Gem_Pearl_02"),
}

-- Cluster pays, x total bet, by cluster size: 5, 6, 7, 8-9, 10-11, 12+
G.Pays = {
  [P1] = { 1, 1.5, 2, 5, 20, 100 },
  [P2] = { 0.5, 1, 1.5, 2.5, 10, 50 },
  [P3] = { 0.5, 1, 1.5, 2.5, 10, 50 },
  [P4] = { 0.3, 0.5, 0.7, 1, 5, 25 },
  [P5] = { 0.3, 0.5, 0.7, 1, 5, 25 },
  [L1] = { 0.1, 0.2, 0.3, 0.5, 2, 10 },
  [L2] = { 0.1, 0.2, 0.3, 0.5, 2, 10 },
  [L3] = { 0.1, 0.2, 0.3, 0.5, 2, 10 },
  [L4] = { 0.1, 0.2, 0.3, 0.5, 2, 10 },
  [L5] = { 0.1, 0.2, 0.3, 0.5, 2, 10 },
}
local function payIndex(n)
  if n >= 12 then return 6 elseif n >= 10 then return 5 elseif n >= 8 then return 4 end
  return n - 4
end

-- What a golden shoal opens into. Coins: { tier, { x, weight }... }
G.COINS = {
  { name = "COPPER", color = { 0.85, 0.5, 0.25 }, values = { { 0.2, 30 }, { 0.5, 30 }, { 1, 20 }, { 2, 10 }, { 3, 6 }, { 4, 4 } } },
  { name = "SILVER", color = { 0.8, 0.85, 0.95 }, values = { { 5, 45 }, { 10, 30 }, { 15, 15 }, { 20, 10 } } },
  { name = "GOLD", color = { 1, 0.82, 0.25 }, values = { { 25, 55 }, { 50, 30 }, { 100, 15 } } },
  { name = "SEA DIAMOND", color = { 0.5, 0.95, 1 }, values = { { 150, 60 }, { 250, 30 }, { 500, 10 } } },
}
G.MULTS = { { 2, 50 }, { 3, 25 }, { 4, 10 }, { 5, 8 }, { 10, 5 }, { 20, 2 } }

-- Modes: what a spin costs (x bet). Feature spins pay every spin; buys start a bonus.
G.MODES = {
  base = { cost = 1, name = "Spin" },
  lure = { cost = 3, name = "Lure Spins", desc = "about 5x the chance of a bonus" },
  pearl = { cost = 50, name = "Pearl Spins", desc = "a Rainbow Pearl on every spin, coins worth 1x or more" },
  epic = { cost = 500, name = "Epic Pearl Spins", desc = "an Epic Pearl on every spin, coins worth 1x or more" },
  shallows = { cost = 60, name = "Buy Murky Shallows", buy = true, bonus = "shallows" },
  tide = { cost = 250, name = "Buy Sticky Tide", buy = true, bonus = "tide" },
}
G.MODE_ORDER = { "base", "lure", "pearl", "epic", "shallows", "tide" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end

G.BONUS = {
  shallows = { name = "MURKY SHALLOWS", spins = 10 },
  tide = { name = "STICKY TIDE", spins = 10 },
  depths = { name = "ABYSSAL DEPTHS", spins = 10 },
}
G.METER_STEP = 5   -- Fin Tokens per meter level
G.METER_SPINS = 5  -- spins added per level
G.METER_MAX = 4

-- Tuned with tools/sim_fish.lua (about 1M spins per mode over 14 seeds) to Le
-- Fisherman's published returns:
--   base ~96.3% (clusters ~55%, pearl reveals ~20%, bonuses ~20%), hit rate ~44%,
--     Murky Shallows 1 in ~380, Sticky Tide 1 in ~6,000, Abyssal Depths 1 in ~80,000
--   Lure ~96.3% (bonus 1 in ~70, about 5x as often: clusters + reveals ~56%,
--     bonuses ~40%), Pearl ~96.1-96.9%, Epic ~95.3-96.3%,
--   Murky Shallows buy ~96.0% (avg ~58x), Sticky Tide buy ~96-97% (avg ~245x)
-- The bonuses dominate the variance, so single runs move a few percent either way.
G.Tune = {
  payScale = 1.82,    -- multiplies every cluster pay
  coinScale = 1.0,    -- coin values, base game
  shallowsCoin = 0.75, tideCoin = 0.832, pearlCoin = 0.407, epicCoin = 0.212, -- coin values per mode
  -- symbol weights per cell (base game, free spins)
  w = { 2, 3, 3, 4, 4, 30, 27, 24, 8, 6 },
  fin = 0.8,          -- Fin Token weight (base)
  fsFin = 1.6,        -- Fin Token weight (bonuses)
  lureFin = 1.5,      -- Fin Token weight on Lure Spins (bonus about 5x as often)
  lurePay = 2.41,     -- Lure Spins: cluster pays multiplied by this
  lureCoin = 2.41,    -- Lure Spins: coin values
  pearl = 0.013,      -- chance of a Rainbow Pearl on a base spin
  fsPearl = 0.2,      -- chance of a pearl on a free spin (meter below 4)
  epic = 0.02,        -- chance a pearl is an Epic Pearl
  pearlEpic = 0.03,   -- Pearl Spins: chance the pearl is epic
  minGolden = 3,      -- Pearl Spins: a pearl always opens at least this many shoals
  -- what a golden shoal opens into: copper, silver, gold, diamond coin, kelp charm, golden kelp, net
  open = { 80, 6, 0.4, 0.02, 6, 0.4, 4 },
  shallowsOpen = { 80, 6, 0.4, 0.02, 6, 0.4, 4 },
  tideOpen = { 80, 6, 0.4, 0.02, 6, 0.4, 4 },
  fsw = { 2, 3, 3, 4, 4, 18, 17, 16, 14, 12 }, -- symbol weights in the bonuses
  pearlOpen = { 60, 20, 3, 0.2, 8, 1.5, 6 },
  epicOpen = { 50, 25, 6, 0.6, 8, 1.5, 6 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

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

local function drawSym(rng, finW, w)
  w = w or G.Tune.w
  local total = finW
  for i = 1, 10 do total = total + w[i] end
  local x = rng() * total
  for i = 1, 10 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return FIN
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

-- Clusters of 5+ paying symbols, orthogonally connected.
function G.Clusters(g, boost)
  local seen = newGrid()
  local list = {}
  for c = 1, G.COLS do
    for r = 1, G.ROWS do
      local s = g[c][r]
      if s and s <= 10 and not seen[c][r] then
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
          list[#list + 1] = { sym = s, cells = cells, n = #cells, x = G.Pays[s][payIndex(#cells)] * G.Tune.payScale * (boost or 1) }
        end
      end
    end
  end
  return list
end

---------------------------------------------------------------------------
-- One round: drop, super cascades, then the pearl opens the golden shoals.
-- st: round state { golden = grid of true, finW, pearlChance, epicChance,
--   minCoin, openW, level, forcePearl, forceEpic }
---------------------------------------------------------------------------

local function openShoal(rng, openW, minCoin, scale)
  local tbl = {}
  for i = 1, 7 do tbl[i] = { i, openW[i] } end
  local k = pickW(rng, tbl, 2)[1]
  if k <= 4 then
    local v = pickW(rng, G.COINS[k].values, 2)[1] * (scale or 1)
    v = floor(v * 10 + 0.5) / 10
    if v < 0.1 then v = 0.1 end
    if v < minCoin then v = minCoin end
    return { kind = "coin", tier = k, x = v }
  elseif k == 5 then
    return { kind = "kelp", m = pickW(rng, G.MULTS, 2)[1] }
  elseif k == 6 then
    return { kind = "gold", m = pickW(rng, G.MULTS, 2)[1] }
  end
  return { kind = "net", x = 0 }
end

-- Resolve opened shoals: kelp charms multiply neighbours, golden kelp everything
-- (multipliers on one coin add up), then nets collect their neighbours.
-- Returns the total and a log for the UI.
local function resolve(items, pos)
  local log = {}
  local function at(c, r) return pos[c] and pos[c][r] end
  for i = 1, #items do items[i].mult = 0 end
  -- kelp charms (8 neighbours)
  for i = 1, #items do
    local it = items[i]
    if it.kind == "kelp" then
      local hit = {}
      for dc = -1, 1 do
        for dr = -1, 1 do
          local o = at(it.c + dc, it.r + dr)
          if o and o ~= it and (o.kind == "coin" or o.kind == "net") then
            o.mult = o.mult + it.m
            hit[#hit + 1] = o.id
          end
        end
      end
      log[#log + 1] = { type = "kelp", id = it.id, m = it.m, hit = hit }
    end
  end
  -- golden kelp (everything)
  for i = 1, #items do
    local it = items[i]
    if it.kind == "gold" then
      local hit = {}
      for j = 1, #items do
        local o = items[j]
        if o.kind == "coin" or o.kind == "net" then
          o.mult = o.mult + it.m
          hit[#hit + 1] = o.id
        end
      end
      log[#log + 1] = { type = "gold", id = it.id, m = it.m, hit = hit }
    end
  end
  for i = 1, #items do
    local it = items[i]
    if it.kind == "coin" and it.mult > 0 then it.x = it.x * it.mult end
  end
  -- nets collect the coins around them
  for i = 1, #items do
    local it = items[i]
    if it.kind == "net" then
      local got, sum = {}, 0
      for dc = -1, 1 do
        for dr = -1, 1 do
          local o = at(it.c + dc, it.r + dr)
          if o and o.kind == "coin" and o.x > 0 then
            sum = sum + o.x
            got[#got + 1] = o.id
            o.x = 0
          end
        end
      end
      it.x = sum * math.max(1, it.mult)
      log[#log + 1] = { type = "net", id = it.id, got = got, x = it.x }
    end
  end
  local total = 0
  for i = 1, #items do
    local it = items[i]
    if it.kind == "coin" or it.kind == "net" then total = total + it.x end
  end
  return total, log
end

-- The pearl's own spot opens as something extra once the meter is up.
local function pearlRole(rng, level)
  if level == 1 or level >= 4 then return { kind = "kelp", m = pickW(rng, G.MULTS, 2)[1], pearl = true } end
  if level == 2 then return { kind = "net", x = 0, pearl = true } end
  if level == 3 then return { kind = "gold", m = pickW(rng, G.MULTS, 2)[1], pearl = true } end
end

local function playRound(rng, steps, st)
  local T = G.Tune
  local g = newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do g[c][r] = drawSym(rng, st.finW, st.w) end
  end
  -- the pearl (if any) lands on a spot that isn't a Fin Token
  local pearl
  local hasPearl = st.forcePearl or rng() < st.pearlChance
  if hasPearl then
    local k = floor(rng() * G.COLS * G.ROWS)
    local pc, pr = floor(k / G.ROWS) + 1, k % G.ROWS + 1
    g[pc][pr] = PEARL
    pearl = { c = pc, r = pr, epic = st.forceEpic or rng() < st.epicChance }
  end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g), pearl = pearl }

  local win = 0
  local golden = st.golden
  while true do
    local clusters = G.Clusters(g, st.payBoost)
    if #clusters == 0 then break end
    local kinds, x = {}, 0
    local newGold = {}
    for i = 1, #clusters do
      local cl = clusters[i]
      kinds[cl.sym] = true
      x = x + cl.x
      -- the winning cluster leaves golden shoals behind
      for k = 1, #cl.cells do
        local p = cl.cells[k]
        if not golden[p[1]][p[2]] then golden[p[1]][p[2]] = true newGold[#newGold + 1] = { p[1], p[2] } end
      end
    end
    -- super cascade: every symbol of a winning kind leaves the grid
    local removed = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if kinds[g[c][r]] then
          removed[#removed + 1] = { c, r }
          g[c][r] = nil
        end
      end
    end
    -- gravity, then refill from the top
    local fills = {}
    for c = 1, G.COLS do
      local col = {}
      for r = G.ROWS, 1, -1 do if g[c][r] then col[#col + 1] = g[c][r] end end
      local r = G.ROWS
      for k = 1, #col do g[c][r] = col[k] r = r - 1 end
      fills[c] = r
      for rr = r, 1, -1 do g[c][rr] = drawSym(rng, st.finW, st.w) end
      for rr = r + 1, G.ROWS do
        if g[c][rr] == PEARL and pearl then pearl.c, pearl.r = c, rr end
      end
    end
    win = win + x
    steps[#steps + 1] = { type = "cascade", clusters = clusters, removed = removed, golden = newGold, fills = fills,
      grid = copyGrid(g), win = x, pearl = pearl and { c = pearl.c, r = pearl.r, epic = pearl.epic } }
  end

  local fins = 0
  for c = 1, G.COLS do for r = 1, G.ROWS do if g[c][r] == FIN then fins = fins + 1 end end end

  -- the pearl opens the golden shoals
  local reveal = 0
  if pearl then
    if pearl.epic then
      for c = 1, G.COLS do for r = 1, G.ROWS do golden[c][r] = true end end
    elseif st.minGolden then
      -- Pearl Spins guarantee something to open: top up with random spots
      local have = 0
      for c = 1, G.COLS do for r = 1, G.ROWS do if golden[c][r] then have = have + 1 end end end
      local tries = 0
      while have < st.minGolden and tries < 60 do
        tries = tries + 1
        local k = floor(rng() * G.COLS * G.ROWS)
        local c, r = floor(k / G.ROWS) + 1, k % G.ROWS + 1
        if not golden[c][r] and not (c == pearl.c and r == pearl.r) then golden[c][r] = true have = have + 1 end
      end
    end
    local items, pos = {}, {}
    for c = 1, G.COLS do
      pos[c] = {}
      for r = 1, G.ROWS do
        local it
        if c == pearl.c and r == pearl.r then
          it = st.level and st.level > 0 and pearlRole(rng, st.level) or nil
        elseif golden[c][r] then
          it = openShoal(rng, st.openW, st.minCoin, st.coinScale)
        end
        if it then
          it.c, it.r, it.id = c, r, #items + 1
          items[#items + 1] = it
          pos[c][r] = it
        end
      end
    end
    if #items > 0 then
      local opened = {}
      for i = 1, #items do
        local it = items[i]
        opened[i] = { c = it.c, r = it.r, kind = it.kind, tier = it.tier, x = it.x, m = it.m, pearl = it.pearl }
      end
      local total, log = resolve(items, pos)
      local final = {}
      for i = 1, #items do final[i] = items[i].x or 0 end
      reveal = total
      steps[#steps + 1] = { type = "reveal", epic = pearl.epic, pearl = { c = pearl.c, r = pearl.r }, items = opened,
        log = log, final = final, total = total }
    end
    if st.clearOnOpen then
      for c = 1, G.COLS do for r = 1, G.ROWS do golden[c][r] = nil end end
    end
  end
  return win + reveal, fins, g
end

local function newGolden()
  local g = {}
  for c = 1, G.COLS do g[c] = {} end
  return g
end

---------------------------------------------------------------------------
-- Bonuses
---------------------------------------------------------------------------

local function bonus(rng, kind, steps)
  local T = G.Tune
  local B = G.BONUS[kind]
  local level = kind == "depths" and G.METER_MAX or 0
  local meter = 0
  local left = B.spins
  local golden = newGolden()
  local total, played = 0, 0
  steps[#steps + 1] = { type = "bonus_start", kind = kind, spins = left, level = level }
  while left > 0 do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, level = level, meter = meter }
    local st = {
      golden = golden, finW = kind == "depths" and 0 or T.fsFin, pearlChance = T.fsPearl, epicChance = T.epic,
      minCoin = kind == "shallows" and 0 or 1, openW = kind == "shallows" and T.shallowsOpen or T.tideOpen, level = level,
      w = T.fsw, coinScale = kind == "shallows" and T.shallowsCoin or T.tideCoin,
      forcePearl = level >= 4, clearOnOpen = kind == "shallows",
    }
    local x, fins = playRound(rng, steps, st)
    total = total + x
    local add, up = 0, 0
    if fins > 0 and level < G.METER_MAX then
      meter = meter + fins
      while meter >= G.METER_STEP and level < G.METER_MAX do
        meter = meter - G.METER_STEP
        level = level + 1
        up = up + 1
        add = add + G.METER_SPINS
      end
      if level >= G.METER_MAX then meter = 0 end
    end
    left = left + add
    steps[#steps + 1] = { type = "fs_after", n = played, left = left, fins = fins, meter = meter, level = level,
      levelUp = up, add = add, win = x, total = total }
  end
  steps[#steps + 1] = { type = "bonus_end", kind = kind, total = total, spins = played }
  return total
end

---------------------------------------------------------------------------
-- A spin
---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / lure / pearl / epic (feature spins) or shallows / tide (bonus buys).
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local M = G.MODES[mode]
  local steps = { { type = "start", mode = mode } }
  local total = 0
  if M.buy then
    total = bonus(rng, M.bonus, steps)
  else
    local st = {
      golden = newGolden(), finW = mode == "lure" and T.lureFin or T.fin, pearlChance = T.pearl,
      epicChance = mode == "pearl" and T.pearlEpic or T.epic,
      minCoin = (mode == "pearl" or mode == "epic") and 1 or 0,
      openW = (mode == "pearl" and T.pearlOpen) or (mode == "epic" and T.epicOpen) or T.open, level = 0,
      forcePearl = mode == "pearl" or mode == "epic", forceEpic = mode == "epic", clearOnOpen = true,
      minGolden = mode == "pearl" and T.minGolden or nil,
      coinScale = (mode == "pearl" and T.pearlCoin) or (mode == "epic" and T.epicCoin) or (mode == "lure" and T.lureCoin) or T.coinScale,
      payBoost = mode == "lure" and T.lurePay or nil,
    }
    local x, fins = playRound(rng, steps, st)
    total = x
    steps[#steps + 1] = { type = "base_end", win = x, fins = fins }
    if fins >= 3 then
      local kind = fins >= 5 and "depths" or (fins == 4 and "tide" or "shallows")
      total = total + bonus(rng, kind, steps)
    end
  end
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = M.buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
