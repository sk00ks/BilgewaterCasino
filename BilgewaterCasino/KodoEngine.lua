-- Mulgore Gold: game math.
--
-- Buffalo Gold's rules. 5 reels x 4 rows, 1024 ways: a symbol pays when it lands on
-- adjacent reels from the left, anywhere on each reel; every combination is a way.
-- The SUNSET is wild on reels 2, 3 and 4.
-- GOLD COINS are the scatter: 3 / 4 / 5 anywhere pay 2x / 10x / 20x the bet and start
-- the STAMPEDE: 8 / 15 / 20 free spins.
-- In the Stampede:
--   * every Sunset wild carries x2 or x3, and the multipliers of a way multiply;
--   * GOLDEN KODO heads land, and each one is collected (up to 15). At 3 / 6 / 9 / 12
--     heads the Prairie Wolf, the Swoop, the Mountain Lion and the Plainstrider turn
--     into Golden Kodo heads for the rest of the round (they pay as kodo, and count);
--   * 2 / 3 / 4 / 5 coins add 5 / 8 / 15 / 20 spins.
-- No bonus buy: a straight Vegas game.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.KodoEngine = G
G.ID = "kodo"
G.NAME = "Mulgore Gold"
ns.RegisterGame(G, {
  name = "Mulgore Gold", by = "Cairne Bloodhoof's",
  icon = { "Interface\\Icons\\Ability_Mount_Kodo_03", "Interface\\Icons\\Ability_Mount_Kodo_01", "Interface\\Icons\\INV_Misc_Coin_17" },
  blurb = "The classic Vegas 1024-ways stampede. 3+ gold coins start the Stampede: Sunset wilds carry x2 and x3 that multiply together, and every Golden Kodo head you collect turns another Mulgore beast to gold.",
  tagline = "1024 ways. Wilds x2 and x3 multiply in the Stampede; Golden Kodo heads turn the herd to gold.",
  tags = { "ways", "1024", "kodo", "buffalo", "tauren", "mulgore", "free spins", "multiplier", "gold", "vegas", "classic", "stampede" },
  rtp = "~96%", volatility = "Medium", maxWin = 5000, color = { 1, 0.75, 0.25 },
})
G.MAX_WIN_X = 5000
G.ROWS = 4

local WILD, COIN, GOLD = 1, 2, 3
local KODO, WOLF, SWOOP, LION, STRIDER = 4, 5, 6, 7, 8
local DRUM, TOTEM, SPEAR, HORN, FEATHER, ARROW = 9, 10, 11, 12, 13, 14
G.WILD, G.COIN, G.GOLD, G.KODO = WILD, COIN, GOLD, KODO

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Sunset over Mulgore", "Spell_Holy_SurgeOfLight", "Spell_Holy_HolyNova"),
  [COIN] = sym("Gold Coin", "INV_Misc_Coin_17", "INV_Misc_Coin_02"),
  [GOLD] = sym("Golden Kodo", "Ability_Mount_KodoSunwalkerElite", "Ability_Mount_Kodo_01"),
  [KODO] = sym("Kodo", "Ability_Mount_Kodo_03", "Ability_Mount_Kodo_02"),
  [WOLF] = sym("Prairie Wolf", "Ability_Hunter_Pet_Wolf", "INV_Misc_Pelt_Wolf_01"),
  [SWOOP] = sym("Swoop", "Ability_Hunter_Pet_Owl", "Ability_Hunter_Pet_Vulture"),
  [LION] = sym("Mountain Lion", "Ability_Hunter_Pet_Cat", "Ability_Druid_Mangle"),
  [STRIDER] = sym("Plainstrider", "Ability_Hunter_Pet_TallStrider", "Ability_Hunter_Pet_Raptor"),
  [DRUM] = sym("War Drum", "INV_Misc_Drum_04", "INV_Misc_Drum_01"),
  [TOTEM] = sym("Totem", "Spell_Shaman_TotemRecall", "Spell_Nature_GuardianWard"),
  [SPEAR] = sym("Spear", "INV_Spear_05", "INV_Spear_02"),
  [HORN] = sym("Horn", "INV_Misc_Horn_01", "INV_Misc_Horn_02"),
  [FEATHER] = sym("Feather", "INV_Feather_02", "INV_Feather_04"),
  [ARROW] = sym("Arrow", "INV_Ammo_Arrow_02", "INV_Ammo_Arrow_01"),
}
G.PAYING = { KODO, WOLF, SWOOP, LION, STRIDER, DRUM, TOTEM, SPEAR, HORN, FEATHER, ARROW }
-- the beasts the Golden Kodo heads turn to gold, in order
G.UPGRADES = { WOLF, SWOOP, LION, STRIDER }
G.UPGRADE_AT = { 3, 6, 9, 12 }
G.MAX_HEADS = 15

-- Pays per way, x the total bet (before Tune.payScale).
G.Pays = {
  [KODO] = { [3] = 0.4, [4] = 1.0, [5] = 3.0 },
  [WOLF] = { [3] = 0.3, [4] = 0.8, [5] = 2.0 },
  [SWOOP] = { [3] = 0.3, [4] = 0.8, [5] = 2.0 },
  [LION] = { [3] = 0.2, [4] = 0.5, [5] = 1.5 },
  [STRIDER] = { [3] = 0.2, [4] = 0.5, [5] = 1.5 },
  [DRUM] = { [3] = 0.1, [4] = 0.25, [5] = 0.6 },
  [TOTEM] = { [3] = 0.1, [4] = 0.25, [5] = 0.6 },
  [SPEAR] = { [3] = 0.1, [4] = 0.2, [5] = 0.5 },
  [HORN] = { [3] = 0.1, [4] = 0.2, [5] = 0.5 },
  [FEATHER] = { [3] = 0.05, [4] = 0.15, [5] = 0.4 },
  [ARROW] = { [3] = 0.05, [4] = 0.15, [5] = 0.4 },
}

G.SCATTER_PAY = { [3] = 2, [4] = 10, [5] = 20 }
G.FREE = { [3] = 8, [4] = 15, [5] = 20 }
G.RETRIGGER = { [2] = 5, [3] = 8, [4] = 15, [5] = 20 }
G.MAX_FREE = 200

G.Tune = {
  -- tools/sim_kodo.lua (6M spins: 97.2% at 0.95, ~95% at 0.935): base ways ~70%, coins ~1%,
  -- Stampede 1 in ~200 (~51x, ~25%), hit rate ~23%. ~96%.
  payScale = 0.945,  -- multiplies every way pay
  coins = 2,         -- coins per base strip, every reel
  fsCoins = 2,       -- coins per free-spin strip
  wilds = 3,         -- wilds per base strip, reels 2-4
  fsWilds = 1,       -- wilds per free-spin strip, reels 2-4
  kodoStacks = 3,    -- stacks of 4 kodo per base strip
  golds = 1,         -- Golden Kodo heads per free-spin strip (singles)
  goldStacks = 0,    -- stacks of 2 Golden Kodo per free-spin strip
  x3 = 0.3,          -- chance a Stampede wild is x3 (else x2)
}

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
      local special = (a[1] == WILD or a[1] == COIN) and (b[1] == WILD or b[1] == COIN)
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
    { KODO, 2, 1 }, { KODO, fs and 1 or T.kodoStacks, 4 },
    { WOLF, 2, 2 }, { SWOOP, 2, 2 }, { LION, 2, 2 }, { STRIDER, 2, 2 },
    { WOLF, 2, 1 }, { SWOOP, 2, 1 }, { LION, 3, 1 }, { STRIDER, 3, 1 },
    { DRUM, 2, 3 }, { TOTEM, 2, 3 }, { SPEAR, 2, 3 }, { HORN, 2, 3 }, { FEATHER, 2, 3 }, { ARROW, 2, 3 },
    { DRUM, 3, 1 }, { TOTEM, 3, 1 }, { SPEAR, 3, 1 }, { HORN, 3, 1 }, { FEATHER, 3, 1 }, { ARROW, 3, 1 },
    { COIN, fs and T.fsCoins or T.coins, 1 },
  }
  if fs then
    list[#list + 1] = { GOLD, T.golds, 1 }
    list[#list + 1] = { GOLD, T.goldStacks, 2 }
  end
  if r >= 2 and r <= 4 then list[#list + 1] = { WILD, fs and T.fsWilds or T.wilds, 1 } end
  return list
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 9100 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 9200 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local ROWS = G.ROWS

local function draw(rng, strips)
  local g, stops = { {}, {}, {}, {}, {} }, {}
  for r = 1, 5 do
    local strip = strips[r]
    local stop = floor(rng() * #strip)
    stops[r] = stop
    for row = 1, ROWS do g[r][row] = strip[(stop + row - 1) % #strip + 1] end
  end
  return g, stops
end

-- The symbol a position pays as: Golden Kodo heads (and beasts turned to gold) pay as kodo.
local function paysAs(s, gold)
  if s == GOLD then return KODO end
  if gold and gold[s] then return KODO end
  return s
end

-- Ways wins. mult[r][row] is a wild's multiplier (Stampede), gold[sym] marks beasts
-- turned to gold. Returns wins and the total.
function G.EvalWays(g, mult, gold)
  local scale = G.Tune.payScale
  local wins, total = {}, 0
  local seen = {}
  for row = 1, ROWS do
    local s = paysAs(g[1][row], gold)
    if G.Pays[s] and not seen[s] then
      seen[s] = true
      local weight, ways, n = 1, 1, 0
      for r = 1, 5 do
        local cnt, w = 0, 0
        for rr = 1, ROWS do
          local x = g[r][rr]
          if paysAs(x, gold) == s then
            cnt, w = cnt + 1, w + 1
          elseif x == WILD then
            cnt, w = cnt + 1, w + ((mult and mult[r] and mult[r][rr]) or 1)
          end
        end
        if cnt == 0 then break end
        n = r
        ways = ways * cnt
        weight = weight * w
      end
      local pay = n >= 3 and G.Pays[s][n]
      if pay then
        local x = pay * scale * weight
        total = total + x
        wins[#wins + 1] = { sym = s, n = n, ways = ways, mult = weight / ways, x = x }
      end
    end
  end
  return wins, total
end

local function countSym(g, sy)
  local n = 0
  for r = 1, 5 do for row = 1, ROWS do if g[r][row] == sy then n = n + 1 end end end
  return n
end

local function tier(n) return n >= 5 and 5 or n end

-- The Stampede.
local function stampede(rng, coins, steps)
  local T = G.Tune
  local left = G.FREE[tier(coins)]
  steps[#steps + 1] = { type = "fs_start", spins = left }
  local total, played, heads = 0, 0, 0
  local gold = {}
  while left > 0 do
    left = left - 1
    played = played + 1
    local g, stops = draw(rng, G.Strips.fs)
    -- beasts already turned to gold show as Golden Kodo heads
    local shown = { {}, {}, {}, {}, {} }
    local mult = { {}, {}, {}, {}, {} }
    local got = 0
    for r = 1, 5 do
      for row = 1, ROWS do
        local s = g[r][row]
        if gold[s] then s = GOLD end
        shown[r][row] = s
        if s == GOLD then got = got + 1 end
        if s == WILD then mult[r][row] = rng() < T.x3 and 3 or 2 end
      end
    end
    local wins, x = G.EvalWays(shown, mult, nil)
    local nc = countSym(shown, COIN)
    local add = 0
    if nc >= 2 then add = math.max(0, math.min(G.RETRIGGER[tier(nc)], G.MAX_FREE - played - left)) end
    left = left + add
    local before = heads
    heads = math.min(G.MAX_HEADS, heads + got)
    local turned = {}
    for k = 1, #G.UPGRADE_AT do
      if before < G.UPGRADE_AT[k] and heads >= G.UPGRADE_AT[k] then
        gold[G.UPGRADES[k]] = true
        turned[#turned + 1] = G.UPGRADES[k]
      end
    end
    total = total + x
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = shown, stops = stops, mult = mult,
      wins = wins, win = x, coins = nc, retrigger = add, got = got, heads = heads, turned = turned, total = total }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played, heads = heads }
  return total
end

function G.NewLevels() return {} end

function G.Spin(rng)
  local steps = {}
  local g, stops = draw(rng, G.Strips.base)
  local wins, x = G.EvalWays(g)
  local nc = countSym(g, COIN)
  local scatter = nc >= 3 and G.SCATTER_PAY[tier(nc)] or 0
  local total = x + scatter
  steps[1] = { type = "spin", grid = g, stops = stops, wins = wins, win = x, coins = nc, scatter = scatter }
  if nc >= 3 then total = total + stampede(rng, nc, steps) end
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
