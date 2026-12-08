-- Ironforge Vault: game math.
--
-- Double Diamond's rules. 3 reels, 1 line across the middle, classic stepper strips
-- with a blank between every symbol.
-- The AZEROTHIAN DIAMOND is wild for everything. One in a win doubles it, two make it
-- x4, and three Diamonds pay the top award (1000x).
-- Pays, x the bet: 3 Rubies 80, 3 Gold Bars 40, 3 Mithril Bars 25, 3 Copper Bars 10,
-- any 3 bars 5. Apples count anywhere on the line: 3 pay 10, 2 pay 5, 1 pays 2.
-- No features, no bonus buy: a straight Vegas reel game.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.VaultEngine = G
G.ID = "vault"
G.NAME = "Ironforge Vault"
ns.RegisterGame(G, {
  name = "Ironforge Vault", by = "The Ironforge Mint's",
  icon = { "Interface\\Icons\\INV_Misc_Gem_Diamond_02", "Interface\\Icons\\INV_Ingot_03", "Interface\\Icons\\INV_Misc_Gem_Diamond_01" },
  blurb = "The old three-reel classic. One line, real bars and blanks. The Azerothian Diamond is wild and doubles a win; two make it x4, and three Diamonds open the vault for 1000x.",
  tagline = "3 reels, 1 line. Diamond wilds double, two make x4. Three Diamonds pay 1000x.",
  tags = { "classic", "3 reel", "1 line", "bars", "diamond", "ironforge", "dwarf", "vegas", "multiplier", "x4", "old school" },
  rtp = "~96%", volatility = "Medium", maxWin = 1000, color = { 0.75, 0.9, 1 },
})
G.MAX_WIN_X = 1000
G.REELS = 3
G.ROWS = 3
G.LINE_ROW = 2

local WILD, SEVEN, BAR3, BAR2, BAR1, APPLE, BLANK = 1, 2, 3, 4, 5, 6, 7
G.WILD, G.SEVEN, G.BAR3, G.BAR2, G.BAR1, G.APPLE, G.BLANK = WILD, SEVEN, BAR3, BAR2, BAR1, APPLE, BLANK

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Azerothian Diamond", "INV_Misc_Gem_Diamond_02", "INV_Misc_Gem_Diamond_01"),
  [SEVEN] = sym("Lucky Ruby", "INV_Misc_Gem_Ruby_02", "INV_Misc_Gem_Ruby_03"),
  [BAR3] = sym("Gold Bar", "INV_Ingot_03", "INV_Ingot_05"),
  [BAR2] = sym("Mithril Bar", "INV_Ingot_Mithril", "INV_Ingot_04"),
  [BAR1] = sym("Copper Bar", "INV_Ingot_02", "INV_Ingot_09"),
  [APPLE] = sym("Tirisfal Apple", "INV_Misc_Food_19", "INV_Misc_Food_42"),
  [BLANK] = { name = "Blank", icons = {} },
}
G.BAR_LABEL = { [BAR3] = "3 BAR", [BAR2] = "2 BAR", [BAR1] = "1 BAR" }

-- Pays x the bet (one line, so the line bet is the bet).
G.Pays = {
  [WILD] = 1000,  -- three Diamonds
  [SEVEN] = 80,
  [BAR3] = 40,
  [BAR2] = 25,
  [BAR1] = 10,
}
G.ANY_BAR = 5
G.APPLE_PAY = { [1] = 2, [2] = 5, [3] = 10 }
G.PAYTABLE = {  -- for the paytable screen, top to bottom
  { label = "3 Diamonds", syms = { WILD, WILD, WILD }, x = 1000 },
  { label = "3 Lucky Rubies", syms = { SEVEN, SEVEN, SEVEN }, x = 80 },
  { label = "3 Gold Bars", syms = { BAR3, BAR3, BAR3 }, x = 40 },
  { label = "3 Mithril Bars", syms = { BAR2, BAR2, BAR2 }, x = 25 },
  { label = "3 Copper Bars", syms = { BAR1, BAR1, BAR1 }, x = 10 },
  { label = "3 Apples", syms = { APPLE, APPLE, APPLE }, x = 10 },
  { label = "Any 3 bars", syms = { BAR3, BAR1, BAR2 }, x = 5 },
  { label = "Any 2 Apples", syms = { APPLE, APPLE }, x = 5 },
  { label = "Any Apple", syms = { APPLE }, x = 2 },
}

-- Symbols per reel strip (each followed by a blank). Real steppers weight each reel
-- differently: apples crowd reel 1, Diamonds thin out to the right.
G.Tune = {
  -- tools/sim_vault.lua enumerates every stop (exact RTP), then spins a check.
  -- Exact: 96.13%, hit frequency 22.2%, 3 Diamonds 1 in ~62,000. blanks = extra blank stops.
  strips = {
    { [WILD] = 1, [SEVEN] = 2, [BAR3] = 3, [BAR2] = 4, [BAR1] = 5, [APPLE] = 4, blanks = 5 },
    { [WILD] = 1, [SEVEN] = 2, [BAR3] = 3, [BAR2] = 4, [BAR1] = 5, [APPLE] = 2, blanks = 4 },
    { [WILD] = 1, [SEVEN] = 2, [BAR3] = 3, [BAR2] = 4, [BAR1] = 5, [APPLE] = 2, blanks = 4 },
  },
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

local ORDER = { WILD, SEVEN, BAR3, BAR2, BAR1, APPLE }

local function buildStrip(counts, seed)
  local syms = {}
  for _, s in ipairs(ORDER) do
    for _ = 1, counts[s] or 0 do syms[#syms + 1] = s end
  end
  local rnd = shuffleSeed(seed)
  for i = #syms, 2, -1 do
    local j = floor(rnd() * i) + 1
    syms[i], syms[j] = syms[j], syms[i]
  end
  -- keep twins apart where we can
  for pass = 1, 4 do
    for i = 1, #syms do
      local n = i % #syms + 1
      if syms[i] == syms[n] then
        local k = (i + 2 + pass) % #syms + 1
        syms[n], syms[k] = syms[k], syms[n]
      end
    end
  end
  -- extra blank stops (a virtual reel's weighting): a second blank after every k-th symbol
  local extra = counts.blanks or 0
  local every = extra > 0 and #syms / extra or 0
  local strip, nextAt, added = {}, every, 0
  for i = 1, #syms do
    strip[#strip + 1] = syms[i]
    strip[#strip + 1] = BLANK
    if extra > 0 and added < extra and i >= nextAt then
      strip[#strip + 1] = BLANK
      added = added + 1
      nextAt = nextAt + every
    end
  end
  return strip
end

function G.BuildStrips()
  G.Strips = {}
  for r = 1, G.REELS do G.Strips[r] = buildStrip(G.Tune.strips[r], 9700 + r) end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local BARS = { [BAR3] = true, [BAR2] = true, [BAR1] = true }

-- line = { s1, s2, s3 }. Returns the best pay: { x, kind, sym, wilds, mult } or nil.
function G.EvalLine(line)
  local wilds, apples = 0, 0
  for r = 1, 3 do
    if line[r] == WILD then wilds = wilds + 1 elseif line[r] == APPLE then apples = apples + 1 end
  end
  if wilds == 3 then return { x = G.Pays[WILD], kind = "three", sym = WILD, wilds = 3, mult = 1 } end
  local mult = wilds == 2 and 4 or (wilds == 1 and 2 or 1)
  local best
  local function try(x, kind, s)
    x = x * mult
    if x > 0 and (not best or x > best.x) then best = { x = x, kind = kind, sym = s, wilds = wilds, mult = mult } end
  end
  -- three of a kind (wilds stand in)
  local target
  local same, allBars = true, true
  for r = 1, 3 do
    local s = line[r]
    if s ~= WILD then
      if not target then target = s elseif s ~= target then same = false end
      if not BARS[s] then allBars = false end
    end
  end
  if same and target and G.Pays[target] then try(G.Pays[target], "three", target) end
  if allBars then try(G.ANY_BAR, "anybar", BAR1) end
  -- apples count anywhere on the line; Diamonds stand in once an apple is there
  if apples > 0 then try(G.APPLE_PAY[math.min(3, apples + wilds)], "apple", APPLE) end
  return best
end

local function draw(rng)
  local g, stops = {}, {}
  for r = 1, G.REELS do
    local strip = G.Strips[r]
    local stop = floor(rng() * #strip)
    stops[r] = stop
    g[r] = {}
    for row = 1, G.ROWS do g[r][row] = strip[(stop + row - 1) % #strip + 1] end
  end
  return g, stops
end

function G.NewLevels() return {} end

function G.Spin(rng)
  local g, stops = draw(rng)
  local line = { g[1][G.LINE_ROW], g[2][G.LINE_ROW], g[3][G.LINE_ROW] }
  local best = G.EvalLine(line)
  local total = best and best.x or 0
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  local steps = {
    { type = "spin", grid = g, stops = stops, line = line, best = best, win = total },
    { type = "done", total = total, capped = capped },
  }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
