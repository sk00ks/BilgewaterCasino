-- The Elders' Lunar Fortunes: game math, on the original's rules.
--
-- 5 reels x 3 rows, 243 ways: a symbol pays when it lands on adjacent reels from the
-- left, anywhere on each reel; every combination is a way.
-- The LUCKY MOONKIN is wild on reels 2 to 5.
-- Played at the full bet, so all five GOLD symbols (Coin of Ancestry, Lunar Lantern,
-- Red Envelope, Festival Rocket, Star of Elune) are live and all four jackpots can be won.
-- THE MOONKIN JACKPOT: whenever a Lucky Moonkin lands, the jackpot pick may start.
-- Twelve coins hide three each of GRAND, MAJOR, MINOR and MINI; coins turn over until
-- three match, and that jackpot is won (Mini 5x, Minor 20x, Major 100x, Grand 1,000x).
-- The jackpots are fixed here (no progressive pool between players).
-- ELUNE'S GONGS land on reels 1, 2 and 3: three of them start 10 free spins, played on
-- reels with only the gold symbols, the Moonkin and the gongs. Three more add 10.
-- No bonus buy: a straight Vegas game.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.LunarEngine = G
G.ID = "lunar"
G.NAME = "The Elders' Lunar Fortunes"
ns.RegisterGame(G, {
  name = "Lunar Fortunes", by = "The Elders'",
  icon = { "Interface\\Icons\\INV_Misc_LuckyMoneyEnvelope", "Interface\\Icons\\INV_Misc_ElvenCoins", "Interface\\Icons\\Ability_Druid_ImprovedMoonkinForm" },
  blurb = "Lunar Festival luck on 243 ways. Every Lucky Moonkin can start the jackpot pick: match three coins for the Mini, Minor, Major or the 1,000x Grand. Three of Elune's Gongs start free spins on reels of nothing but gold.",
  tagline = "243 ways. Any Moonkin can start the jackpot pick; three gongs start free spins on all-gold reels.",
  tags = { "ways", "243", "jackpot", "jackpots", "grand", "pick", "free spins", "gold", "lunar festival", "moonkin", "elders", "fortune", "luck",
    "red envelope", "lantern", "vegas", "classic", "88" },
  rtp = "~96%", volatility = "Medium", maxWin = 2500, color = { 0.95, 0.25, 0.15 },
})
G.MAX_WIN_X = 2500
G.ROWS = 3

local WILD, GONG = 1, 2
local COIN, LANTERN, ENVELOPE, ROCKET, STAR = 3, 4, 5, 6, 7
local JADE, RUBY, SAPPH, TOPAZ, AMETH, PEARL = 8, 9, 10, 11, 12, 13
G.WILD, G.GONG = WILD, GONG
G.GOLDS = { COIN, LANTERN, ENVELOPE, ROCKET, STAR }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Lucky Moonkin", "Ability_Druid_ImprovedMoonkinForm", "Spell_Nature_ForceOfNature", "Spell_Nature_StarFall"),
  [GONG] = sym("Elune's Gong", "Spell_Holy_ElunesGrace", "INV_Misc_Bell_01", "Spell_Holy_HolyNova"),
  [COIN] = sym("Coin of Ancestry", "INV_Misc_ElvenCoins", "INV_Misc_Coin_17", "INV_Misc_Coin_02"),
  [LANTERN] = sym("Lunar Lantern", "INV_Misc_Trinket6oih_LanternB1", "INV_Misc_Lantern_01", "INV_Misc_Orb_05", "Spell_Fire_Fire"),
  [ENVELOPE] = sym("Red Envelope", "INV_Misc_LuckyMoneyEnvelope", "INV_Letter_04", "INV_Letter_01"),
  [ROCKET] = sym("Festival Rocket", "INV_Misc_MissileLargeCluster_Red", "INV_Misc_MissileSmall_Red", "INV_Misc_MissileLarge_Red", "Spell_Fire_Fireball02"),
  [STAR] = sym("Star of Elune", "INV_Jewelcrafting_StarOfElune_01", "Spell_Arcane_StarFire", "INV_Misc_Gem_Diamond_02"),
  [JADE] = sym("Jade", "INV_Misc_Gem_Stone_01", "INV_Misc_Gem_Emerald_02"),
  [RUBY] = sym("Ruby", "INV_Misc_Gem_Bloodstone_02", "INV_Misc_Gem_Ruby_01"),
  [SAPPH] = sym("Sapphire", "INV_Misc_Gem_Crystal_02", "INV_Misc_Gem_Sapphire_01"),
  [TOPAZ] = sym("Topaz", "INV_Misc_Gem_Opal_03", "INV_Misc_Gem_Topaz_02"),
  [AMETH] = sym("Amethyst", "INV_Misc_Gem_AmethystRough_01", "INV_Misc_Gem_Amethyst_02", "INV_Misc_Gem_Amethyst_01"),
  [PEARL] = sym("Pearl", "INV_Misc_Gem_Pearl_04", "INV_Misc_Gem_Pearl_05"),
}
G.PAYING = { COIN, LANTERN, ENVELOPE, ROCKET, STAR, JADE, RUBY, SAPPH, TOPAZ, AMETH, PEARL }

-- Pays per way, x the total bet (before Tune.payScale).
G.Pays = {
  [COIN] = { [3] = 0.5, [4] = 1.5, [5] = 5 },
  [LANTERN] = { [3] = 0.4, [4] = 1.0, [5] = 3 },
  [ENVELOPE] = { [3] = 0.3, [4] = 0.8, [5] = 2.5 },
  [ROCKET] = { [3] = 0.25, [4] = 0.6, [5] = 2 },
  [STAR] = { [3] = 0.2, [4] = 0.5, [5] = 1.5 },
  [JADE] = { [3] = 0.1, [4] = 0.25, [5] = 0.6 },
  [RUBY] = { [3] = 0.1, [4] = 0.25, [5] = 0.6 },
  [SAPPH] = { [3] = 0.08, [4] = 0.2, [5] = 0.5 },
  [TOPAZ] = { [3] = 0.08, [4] = 0.2, [5] = 0.5 },
  [AMETH] = { [3] = 0.05, [4] = 0.15, [5] = 0.4 },
  [PEARL] = { [3] = 0.05, [4] = 0.15, [5] = 0.4 },
}

G.FREE_SPINS = 10
G.RETRIGGER = 10
G.MAX_FREE = 100

-- The jackpots: x the bet, and how often each is the one matched.
G.JACKPOTS = {
  { key = "mini", name = "MINI", x = 5, color = { 0.4, 0.85, 1 } },
  { key = "minor", name = "MINOR", x = 20, color = { 0.4, 1, 0.5 } },
  { key = "major", name = "MAJOR", x = 100, color = { 0.8, 0.45, 1 } },
  { key = "grand", name = "GRAND", x = 1000, color = { 1, 0.3, 0.2 } },
}

-- Tuned with tools/sim_lunar.lua (1.8M spins over 6 seeds) to the original (~96%, medium):
--   ~95.8%: ways ~57%, jackpots ~13% (a pick 1 in ~133 spins), free spins ~26%
--   (1 in ~300, averaging ~80x); hit rate ~21%. Grand about 1 in 30,000 spins.
G.Tune = {
  payScale = 3.9,     -- multiplies every way pay
  gongs = 2,          -- gongs per base strip, reels 1-3
  fsGongs = 2,        -- gongs per free-spin strip, reels 1-3
  wilds = 2,          -- wilds per base strip, reels 2-5
  fsWilds = 1,        -- wilds per free-spin strip, reels 2-5
  jpChance = 0.022,   -- chance a spin with a Moonkin starts the jackpot pick
  jpWeights = { 70, 25, 4.6, 0.4 },  -- mini, minor, major, grand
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
      local special = (a[1] == WILD or a[1] == GONG) and (b[1] == WILD or b[1] == GONG)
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
    { COIN, 2, 1 }, { COIN, 1, 3 }, { LANTERN, 3, 1 }, { LANTERN, 1, 2 }, { ENVELOPE, 3, 1 }, { ENVELOPE, 1, 2 },
    { ROCKET, 4, 1 }, { ROCKET, 1, 2 }, { STAR, 4, 1 }, { STAR, 1, 2 },
  }
  if not fs then
    local lows = { { JADE, 3, 1 }, { JADE, 1, 2 }, { RUBY, 3, 1 }, { RUBY, 1, 2 }, { SAPPH, 4, 1 }, { SAPPH, 1, 2 },
      { TOPAZ, 4, 1 }, { TOPAZ, 1, 2 }, { AMETH, 4, 1 }, { AMETH, 1, 2 }, { PEARL, 4, 1 }, { PEARL, 1, 2 } }
    for _, e in ipairs(lows) do list[#list + 1] = e end
  end
  if r <= 3 then list[#list + 1] = { GONG, fs and T.fsGongs or T.gongs, 1 } end
  if r >= 2 then list[#list + 1] = { WILD, fs and T.fsWilds or T.wilds, 1 } end
  return list
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 8800 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 8900 + r)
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

-- Ways wins: { sym, n, ways, x }, and the total.
function G.EvalWays(g)
  local scale = G.Tune.payScale
  local wins, total = {}, 0
  local seen = {}
  for row = 1, ROWS do
    local s = g[1][row]
    if G.Pays[s] and not seen[s] then
      seen[s] = true
      local ways, n = 1, 0
      for r = 1, 5 do
        local cnt = 0
        for rr = 1, ROWS do
          local x = g[r][rr]
          if x == s or x == WILD then cnt = cnt + 1 end
        end
        if cnt == 0 then break end
        n = r
        ways = ways * cnt
      end
      local pay = n >= 3 and G.Pays[s][n]
      if pay then
        local x = pay * scale * ways
        total = total + x
        wins[#wins + 1] = { sym = s, n = n, ways = ways, mult = 1, x = x }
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

-- The jackpot pick: which jackpot, then the order the twelve coins turn over
-- (three of each; the won one reaches three first). Returns { prize, x, picks }.
function G.Pick(rng)
  local W = G.Tune.jpWeights
  local total = 0
  for k = 1, 4 do total = total + W[k] end
  local roll, prize = rng() * total, 4
  for k = 1, 4 do
    roll = roll - W[k]
    if roll < 0 then prize = k break end
  end
  local left, got, picks = { 3, 3, 3, 3 }, { 0, 0, 0, 0 }, {}
  while got[prize] < 3 do
    -- any coin still face down may turn, but no other jackpot may reach three
    local can, n = {}, 0
    for k = 1, 4 do
      local room = (k == prize) and left[k] or min(left[k], 2 - got[k])
      if room > 0 then can[#can + 1] = { k, room } n = n + room end
    end
    local x = rng() * n
    local pick = can[#can][1]
    for _, c in ipairs(can) do
      x = x - c[2]
      if x < 0 then pick = c[1] break end
    end
    left[pick], got[pick] = left[pick] - 1, got[pick] + 1
    picks[#picks + 1] = pick
  end
  return { prize = prize, x = G.JACKPOTS[prize].x, picks = picks }
end

-- One spin on the given strips: the grid, its ways wins, the gongs, maybe the jackpot pick.
local function oneSpin(rng, strips)
  local g, stops = draw(rng, strips)
  local wins, x = G.EvalWays(g)
  local gongs = countSym(g, GONG)
  local jp
  if countSym(g, WILD) > 0 and rng() < G.Tune.jpChance then jp = G.Pick(rng) end
  return { grid = g, stops = stops, wins = wins, win = x, gongs = gongs, jackpot = jp, jpWin = jp and jp.x or 0 }
end

local function freeSpins(rng, steps)
  local left = G.FREE_SPINS
  steps[#steps + 1] = { type = "fs_start", spins = left }
  local total, played = 0, 0
  while left > 0 and total < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    local st = oneSpin(rng, G.Strips.fs)
    local add = 0
    if st.gongs >= 3 then add = max(0, min(G.RETRIGGER, G.MAX_FREE - played - left)) end
    left = left + add
    total = total + st.win + st.jpWin
    st.type, st.n, st.left, st.retrigger, st.total = "fs_spin", played, left, add, total
    steps[#steps + 1] = st
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

function G.NewLevels() return {} end

function G.Spin(rng)
  local steps = {}
  local st = oneSpin(rng, G.Strips.base)
  st.type = "spin"
  steps[1] = st
  local total = st.win + st.jpWin
  if st.gongs >= 3 then total = total + freeSpins(rng, steps) end
  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
