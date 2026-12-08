-- Drek'thar's Spirit Wolves: game math, on Wolf Run Eclipse's rules.
--
-- 5 reels x 4 rows, 40 fixed lines, left to right. Every symbol sits on the
-- reel strips in tall stacks, the Howling Wolf wild included.
-- Spirit Totems land on reels 2 and 3; on reel 4 land the four moons (Mini,
-- Minor, Major, Mega) and the Spirit Wheel. Every moon that lands adds a spin to
-- its own meter (up to 250). The meters are kept per bet size between spins.
-- A totem on reel 2 AND on reel 3 with a moon on reel 4 plays that moon's meter
-- as free spins (the meter then resets: Mini 5, Minor 6, Major 7, Mega 100).
-- Free spins come with guaranteed wild stacks; a totem on reels 2 and 3 with a
-- full wild reel 4 adds 10 more (up to 300 a round).
-- Totems with the Spirit Wheel spin it: a meter's free spins, 5 free spins with
-- 0-3 wild stacks a spin, or the 5,000x Grand.
-- The wheel can also be bought (BUY_COST x bet), which Wolf Run Eclipse doesn't offer.
--
-- Spin() is deterministic: given the same rng stream and meters it returns the
-- same result on both clients, so everything below draws rng() in a fixed order.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.WolfEngine = G
G.ID = "wolves"
G.NAME = "Drek'thar's Spirit Wolves"
ns.RegisterGame(G, {
  name = "Spirit Wolves", by = "Drek'thar's",
  icon = { "Interface\\Icons\\Spell_Nature_SpiritWolf", "Interface\\Icons\\Ability_Mount_WhiteDireWolf" },
  blurb = "40 lines under a Frostwolf eclipse, every symbol stacked. Moons on reel 4 fill four free-spin meters that stay with your bet; Spirit Totems on reels 2 and 3 cash one in, with guaranteed wild stacks. The Spirit Wheel spins for meters, wild-stacked spins or the 5,000x Grand.",
  tagline = "40 stacked lines. Moons fill meters that stay with your bet; Spirit Totems cash them in for wild free spins.",
  tags = { "free spins", "bonus buy", "feature buy", "stacked wilds", "meters", "wheel", "persistent", "wolf", "shaman", "totems", "frostwolf", "orc", "lines" },
  rtp = "96.46%", volatility = "High", maxWin = 5000, color = { 0.35, 0.65, 1 }, buy = true,
})
G.MAX_WIN_X = 5000
G.ROWS = 4
G.NLINES = 40
G.BUY_COST = 58 -- price of a bought Spirit Wheel spin, x bet (tuned with tools/sim_wolf.lua)

local WILD, SCAT = 1, 2
local H1, H2, H3, H4 = 3, 4, 5, 6
local L1, L2, L3, L4 = 7, 8, 9, 10
local MINI, MINOR, MAJOR, MEGA, WHEEL = 11, 12, 13, 14, 15
G.WILD, G.SCAT = WILD, SCAT
G.MINI, G.MINOR, G.MAJOR, G.MEGA, G.WHEEL = MINI, MINOR, MAJOR, MEGA, WHEEL

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Howling Wolf", "Spell_Nature_SpiritWolf", "Ability_Hunter_Pet_Wolf"),
  [SCAT] = sym("Spirit Totem", "Spell_Totem_WardOfDraining", "INV_Misc_Idol_03", "Spell_Nature_Purge"),
  [H1] = sym("Drek'thar", "Achievement_Character_Orc_Male", "INV_Misc_Head_Orc_01", "Spell_Nature_BloodLust"),
  [H2] = sym("Frostwolf", "Ability_Mount_WhiteDireWolf", "Ability_Mount_WhiteTiger", "Ability_Hunter_Pet_Wolf"),
  [H3] = sym("Staff of Drek'thar", "INV_Staff_13", "INV_Staff_08", "INV_Staff_06"),
  [H4] = sym("Frostwolf Banner", "INV_BannerPVP_01", "INV_Misc_Banner_01"),
  [L1] = sym("Fire Totem", "Spell_Fire_SearingTotem", "Spell_Fire_Fire"),
  [L2] = sym("Earth Totem", "Spell_Nature_StoneSkinTotem", "Spell_Nature_EarthBindTotem"),
  [L3] = sym("Water Totem", "Spell_Nature_ManaRegenTotem", "INV_Spear_04"),
  [L4] = sym("Air Totem", "Spell_Nature_Windfury", "Spell_Nature_GroundingTotem"),
  [MINI] = sym("Crescent Moon", "Spell_Nature_MoonGlow", "Spell_Nature_StarFall"),
  [MINOR] = sym("Half Moon", "Spell_Nature_StarFall", "Spell_Arcane_StarFire"),
  [MAJOR] = sym("Full Moon", "Spell_Arcane_StarFire", "INV_Misc_Gem_Pearl_08"),
  [MEGA] = sym("Blood Moon", "INV_Misc_Orb_05", "INV_Misc_Gem_Ruby_01"),
  [WHEEL] = sym("Spirit Wheel", "Spell_Nature_Purge", "INV_Misc_Orb_03"),
}
G.PAYING = { WILD, H1, H2, H3, H4, L1, L2, L3, L4 }

-- The four meters, in display order.
G.METERS = {
  { sym = MINI, key = "mini", name = "MINI", start = 5, color = { 0.55, 0.85, 1 } },
  { sym = MINOR, key = "minor", name = "MINOR", start = 6, color = { 0.5, 1, 0.6 } },
  { sym = MAJOR, key = "major", name = "MAJOR", start = 7, color = { 1, 0.82, 0.2 } },
  { sym = MEGA, key = "mega", name = "MEGA", start = 100, color = { 1, 0.3, 0.25 } },
}
local METER_OF = {}
for _, m in ipairs(G.METERS) do METER_OF[m.sym] = m G.METERS[m.key] = m end
G.METER_OF = METER_OF
G.METER_MAX = 250
G.MAX_FREE_SPINS = 300
G.RETRIGGER = 10

-- The Spirit Wheel, clockwise from the top.
G.WHEEL_SLOTS = { "MINI", "FS5", "MINOR", "FS5_1", "MAJOR", "FS5_2", "GRAND", "FS5_3", "MINI", "FS5", "MEGA", "FS5_1" }
G.GRAND_X = 5000

-- Pays per line, as x the LINE bet (40 lines: divide by 40 for x total bet).
G.LinePays = {
  [WILD] = { [3] = 50, [4] = 150, [5] = 500 },
  [H1] = { [3] = 20, [4] = 75, [5] = 250 },
  [H2] = { [3] = 20, [4] = 75, [5] = 250 },
  [H3] = { [3] = 15, [4] = 50, [5] = 200 },
  [H4] = { [3] = 15, [4] = 50, [5] = 200 },
  [L1] = { [3] = 5, [4] = 30, [5] = 150 },
  [L2] = { [3] = 5, [4] = 30, [5] = 150 },
  [L3] = { [3] = 5, [4] = 20, [5] = 100 },
  [L4] = { [3] = 5, [4] = 20, [5] = 100 },
}

G.Tune = {
  payScale = 0.47,     -- multiplies every line pay
  wildStacks = 2,      -- wild stacks per strip (base game)
  fsWildStacks = 2,    -- wild stacks per strip during free spins
  singles = 1,         -- single (unstacked) copies of each symbol per strip
  totemChance = 0.32,  -- a Spirit Totem lands on reel 2 (and, separately, on reel 3)
  fsTotemChance = 0.2, -- the same during free spins (for the retrigger)
  moonChance = 0.08,   -- something lands on reel 4: a moon or the wheel
  -- what lands on reel 4: mini, minor, major, mega, wheel
  wMini = 40, wMinor = 30, wMajor = 20, wMega = 1.2, wWheel = 9,
  -- guaranteed wild stacks on each meter free spin: 1, 2 or 3 reels
  st1 = 85, st2 = 13, st3 = 2,
  -- the wheel: weight of each result (shared by its slots)
  gGrand = 0.4, gMega = 4, gMajor = 14, gMinor = 18, gMini = 22, gFs5 = 20, gFs5_1 = 16, gFs5_2 = 10, gFs5_3 = 5,
}

function G.Pays(s, n)
  local p = G.LinePays[s]
  return p and p[n] and p[n] * G.Tune.payScale / G.NLINES
end

---------------------------------------------------------------------------
-- Lines: every path across the 4 rows that moves at most one row per reel,
-- flattest first. The first 40 are the game's lines.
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
-- Reel strips: paying symbols and wilds in stacks, built once from a fixed
-- recipe and shuffle. Totems, moons and the wheel land on top of them.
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
      if a[1] == b[1] then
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
    { H1, 2, 4 }, { H2, 2, 4 }, { H3, 2, 4 }, { H4, 3, 4 },
    { L1, 3, 4 }, { L2, 3, 4 }, { L3, 3, 4 }, { L4, 3, 4 },
    { H1, T.singles, 1 }, { H2, T.singles, 1 }, { H3, T.singles, 1 }, { H4, T.singles, 1 },
    { L1, T.singles, 1 }, { L2, T.singles, 1 }, { L3, T.singles, 1 }, { L4, T.singles, 1 },
    { WILD, fs and T.fsWildStacks or T.wildStacks, 4 },
  }
end

function G.BuildStrips()
  G.Strips = { base = {}, fs = {} }
  for r = 1, 5 do
    G.Strips.base[r] = buildStrip(recipeFor(r, false), 1000 + r)
    G.Strips.fs[r] = buildStrip(recipeFor(r, true), 2000 + r)
  end
end
G.BuildStrips()

---------------------------------------------------------------------------
-- Evaluation
---------------------------------------------------------------------------

local SPECIAL = { [SCAT] = true, [MINI] = true, [MINOR] = true, [MAJOR] = true, [MEGA] = true, [WHEEL] = true }
G.SPECIAL = SPECIAL

local function newGrid() return { {}, {}, {}, {}, {} } end

function G.FullWild(g, r)
  for row = 1, 4 do if g[r][row] ~= WILD then return false end end
  return true
end

-- Left-to-right line wins. A line of leading wilds pays as wilds, or as the
-- symbol they complete, whichever is more. Totems, moons and the wheel don't pay.
function G.EvalLines(g)
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    local nw = 0
    while nw < 5 and g[nw + 1][line[nw + 1]] == WILD do nw = nw + 1 end
    local best, bestSym, bestN = 0, nil, 0
    if nw >= 3 then best, bestSym, bestN = G.Pays(WILD, nw), WILD, nw end
    local first = nw < 5 and g[nw + 1][line[nw + 1]]
    if first and not SPECIAL[first] then
      local n = nw + 1
      for r = n + 1, 5 do
        local s = g[r][line[r]]
        if s == first or s == WILD then n = n + 1 else break end
      end
      local pay = n >= 3 and G.Pays(first, n)
      if pay and pay > best then best, bestSym, bestN = pay, first, n end
    end
    if bestSym then
      total = total + best
      wins[#wins + 1] = { line = li, sym = bestSym, n = bestN, x = best }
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

-- A totem may land on reels 2 and 3. Returns the list of { r, row }.
local function placeTotems(rng, g, chance)
  local list = {}
  for r = 2, 3 do
    local hit = rng() < chance
    local row = floor(rng() * 4) + 1
    if hit then
      g[r][row] = SCAT
      list[#list + 1] = { r = r, row = row }
    end
  end
  return list
end

local function pickMoon(rng)
  local T = G.Tune
  local w = { T.wMini, T.wMinor, T.wMajor, T.wMega, T.wWheel }
  local syms = { MINI, MINOR, MAJOR, MEGA, WHEEL }
  local sum = 0
  for i = 1, 5 do sum = sum + w[i] end
  local x = rng() * sum
  for i = 1, 5 do
    x = x - w[i]
    if x < 0 then return syms[i] end
  end
  return WHEEL
end

-- Make k distinct reels fully wild (the guaranteed stacks); returns their list.
local function forceStacks(rng, g, k)
  local pool, out = { 1, 2, 3, 4, 5 }, {}
  for _ = 1, k do
    local j = floor(rng() * #pool) + 1
    local r = table.remove(pool, j)
    out[#out + 1] = r
    for row = 1, 4 do g[r][row] = WILD end
  end
  table.sort(out)
  return out
end

local function stackCount(rng)
  local T = G.Tune
  local x = rng() * (T.st1 + T.st2 + T.st3)
  if x < T.st1 then return 1 end
  if x < T.st1 + T.st2 then return 2 end
  return 3
end

-- spins: how many; stacks: fixed wild stacks a spin (nil = the meter's 1-3 roll);
-- plain: the "standard" five (base strips, no guaranteed stacks).
local function freeSpins(rng, spins, stacks, plain, steps)
  local T = G.Tune
  local total, played, left = 0, 0, spins
  while left > 0 do
    left = left - 1
    played = played + 1
    local g, stops = draw(rng, plain and G.Strips.base or G.Strips.fs)
    local k = stacks or stackCount(rng)
    local forced = (k > 0) and forceStacks(rng, g, k) or {}
    local found = placeTotems(rng, g, T.fsTotemChance)
    local wins, x = G.EvalLines(g)
    local add = 0
    if #found == 2 and G.FullWild(g, 4) then
      add = max(0, min(G.RETRIGGER, G.MAX_FREE_SPINS - played - left))
    end
    left = left + add
    total = total + x
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, stops = stops,
      wins = wins, win = x, totems = found, stacks = forced, retrigger = add, total = total }
    if total >= G.MAX_WIN_X then break end
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played }
  return total
end

local function copyLevels(levels)
  local out = {}
  for _, m in ipairs(G.METERS) do
    local v = levels and tonumber(levels[m.key])
    out[m.key] = (v and v >= m.start) and min(G.METER_MAX, floor(v)) or m.start
  end
  return out
end

function G.NewLevels() return copyLevels(nil) end

local function wheelResult(rng)
  local T = G.Tune
  local wt = { GRAND = T.gGrand, MEGA = T.gMega, MAJOR = T.gMajor, MINOR = T.gMinor, MINI = T.gMini,
    FS5 = T.gFs5, FS5_1 = T.gFs5_1, FS5_2 = T.gFs5_2, FS5_3 = T.gFs5_3 }
  local count = {}
  for _, r in ipairs(G.WHEEL_SLOTS) do count[r] = (count[r] or 0) + 1 end
  local sum = 0
  for _, r in ipairs(G.WHEEL_SLOTS) do sum = sum + wt[r] / count[r] end
  local x = rng() * sum
  for k, r in ipairs(G.WHEEL_SLOTS) do
    x = x - wt[r] / count[r]
    if x < 0 then return k, r end
  end
  return #G.WHEEL_SLOTS, G.WHEEL_SLOTS[#G.WHEEL_SLOTS]
end

-- Spin the wheel and play what it gives. Returns the win (x bet).
local function playWheel(rng, levels, steps)
  local slot, result = wheelResult(rng)
  steps[#steps + 1] = { type = "wheel", slot = slot, result = result }
  if result == "GRAND" then
    steps[#steps + 1] = { type = "grand", win = G.GRAND_X }
    return G.GRAND_X
  end
  local m = G.METERS[result:lower()]
  if m then
    local spins = levels[m.key]
    levels[m.key] = m.start
    steps[#steps + 1] = { type = "fs_start", meter = m.key, spins = spins, levels = copyLevels(levels) }
    return freeSpins(rng, spins, nil, false, steps)
  end
  local k = tonumber(result:match("FS5_(%d)")) or 0
  steps[#steps + 1] = { type = "fs_start", spins = 5, stacks = k, plain = k == 0 }
  return freeSpins(rng, 5, k, k == 0, steps)
end

-- levels: this bet's meters (kept between spins); buy: a bought Spirit Wheel spin.
function G.Spin(rng, levels, buy)
  local T = G.Tune
  levels = copyLevels(levels)
  local steps = {}
  local total = 0

  if buy then
    steps[1] = { type = "bought" }
    total = playWheel(rng, levels, steps)
  else
    local g, stops = draw(rng, G.Strips.base)
    local found = placeTotems(rng, g, T.totemChance)
    local moon, moonRow
    if rng() < T.moonChance then
      moon = pickMoon(rng)
      moonRow = floor(rng() * 4) + 1
      g[4][moonRow] = moon
    end
    local wins, x = G.EvalLines(g)
    total = x
    local m = moon and METER_OF[moon]
    if m then levels[m.key] = min(G.METER_MAX, levels[m.key] + 1) end
    local triggered = #found == 2 and moon ~= nil
    steps[1] = { type = "spin", grid = g, stops = stops, wins = wins, win = x, totems = found,
      moon = moon and { r = 4, row = moonRow, sym = moon } or nil, levels = copyLevels(levels), trigger = triggered }
    if triggered then
      if moon == WHEEL then
        total = total + playWheel(rng, levels, steps)
      else
        local spins = levels[m.key]
        levels[m.key] = m.start
        steps[#steps + 1] = { type = "fs_start", meter = m.key, spins = spins, levels = copyLevels(levels) }
        total = total + freeSpins(rng, spins, nil, false, steps)
      end
    end
  end

  local capped = false
  if total > G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped, levels = copyLevels(levels) }
  return { steps = steps, totalX = total, capped = capped, levels = levels, bought = buy and true or false }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
