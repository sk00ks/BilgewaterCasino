-- Nat Pagle's Big Splash: game math, on Big Bass Splash's rules.
--
-- 5 reels x 3 rows, 10 fixed lines, left to right. Nat Pagle is wild.
-- STRANGLETHORN FISH carry a cash value (2x to 1,000x the bet). In the base game
-- they just swim by; 3 / 4 / 5 TACKLE BOXES (scatter) start 10 / 15 / 20 free spins.
-- If only 2 boxes land, a hook may yank a reel to bring in a third.
-- Before the free spins start, random modifiers may be added: more fish, more Nat
-- Pagles, no small fish, extra spins, or starting a level up.
-- In the free spins every Nat Pagle that lands COLLECTS every fish on the screen.
-- Every 4th Nat Pagle retriggers: +10 spins and the collected values are
-- multiplied x2, then x3, then x10. Fish but no Nat: dynamite may drop one in.
-- Nat but no fish: a bazooka may turn symbols into fish.
-- The free spins can be bought for 100x the bet. Max win 5,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.BassEngine = G
G.ID = "bass"
G.NAME = "Nat Pagle's Big Splash"
ns.RegisterGame(G, {
  name = "Big Splash", by = "Nat Pagle's",
  icon = { "Interface\\Icons\\INV_Fishingpole_02", "Interface\\Icons\\Trade_Fishing" },
  blurb = "Stranglethorn fishing on 10 lines: fish carry cash prizes, Tackle Boxes start free spins where every Nat Pagle reels in all the fish on screen. Every 4th Nat levels up the catch x2, x3, x10. Random hooks, dynamite and bazookas. Feature buy available.",
  tagline = "Fish carry cash prizes. In free spins every Nat Pagle reels them in, levelling up to x10.",
  tags = { "free spins", "bonus buy", "feature buy", "money symbols", "collect", "fishing", "fisherman", "fish", "multipliers",
    "modifiers", "retrigger", "lines", "stranglethorn", "nat pagle" },
  rtp = "96.71%", volatility = "High", maxWin = 5000, color = { 0.3, 0.75, 1 }, buy = true,
})
G.MAX_WIN_X = 5000
G.ROWS = 3
G.BUY_COST = 100 -- price of the bought free spins, x bet

local WILD, SCAT, FISH = 1, 2, 3
local H1, H2, H3, H4 = 4, 5, 6, 7
local L1, L2, L3, L4, L5 = 8, 9, 10, 11, 12
G.WILD, G.SCAT, G.FISH = WILD, SCAT, FISH
G.PAYING = { H1, H2, H3, H4, L1, L2, L3, L4, L5 }
G.NSYM = 12

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [WILD] = sym("Nat Pagle", "INV_Misc_Head_Human_01", "Achievement_Profession_Fishing_NatPagle", "INV_Fishingpole_02"),
  [SCAT] = sym("Tackle Box", "INV_Crate_05", "INV_Box_01", "INV_Misc_Bag_10"),
  [FISH] = sym("Stranglethorn Fish", "INV_Misc_Fish_02", "INV_Misc_Fish_14", "INV_Misc_Fish_01"),
  [H1] = sym("Arcanite Fishing Pole", "INV_Fishingpole_01", "INV_Fishingpole_02"),
  [H2] = sym("Mr. Pinchy", "INV_Misc_Fish_05", "INV_Misc_MonsterClaw_03"),
  [H3] = sym("Fishing Bobber", "INV_Misc_Orb_03", "INV_Fishingpole_02"),
  [H4] = sym("Pagle's Hat", "INV_Helmet_31", "INV_Misc_Bandana_01"),
  [L1] = sym("Bright Baubles", "INV_Misc_Orb_02", "INV_Misc_Gem_Pearl_04"),
  [L2] = sym("Aquadynamic Lure", "Trade_Fishing", "INV_Misc_Gear_01"),
  [L3] = sym("Nightcrawlers", "INV_Misc_MonsterTail_03", "INV_Misc_MonsterTail_01"),
  [L4] = sym("Shiny Bauble", "INV_Misc_Gem_Variety_01", "INV_Jewelry_Ring_01"),
  [L5] = sym("Fishing Line", "INV_Misc_Rope_01", "INV_Fabric_Linen_01"),
}

-- Line pays, x line bet (bet / 10); scaled by payScale.
G.LinePays = {
  [WILD] = { [2] = 1, [3] = 5, [4] = 50, [5] = 200 },
  [H1] = { [2] = 0.5, [3] = 5, [4] = 50, [5] = 200 },
  [H2] = { [3] = 3, [4] = 15, [5] = 100 },
  [H3] = { [3] = 2, [4] = 10, [5] = 50 },
  [H4] = { [3] = 2, [4] = 10, [5] = 50 },
  [L1] = { [3] = 1, [4] = 5, [5] = 20 },
  [L2] = { [3] = 1, [4] = 5, [5] = 20 },
  [L3] = { [3] = 0.5, [4] = 2.5, [5] = 10 },
  [L4] = { [3] = 0.5, [4] = 2.5, [5] = 10 },
  [L5] = { [3] = 0.5, [4] = 2.5, [5] = 10 },
}
function G.Pays(s, n)
  local p = G.LinePays[s]
  return p and p[n] and p[n] * G.Tune.payScale / 10
end

-- Fish values, x bet, and their weights (base / free spins).
G.FISH_VALUES = { 2, 5, 10, 15, 20, 25, 50, 100, 250, 1000 }
G.LEVEL_MULT = { 1, 2, 3, 10 }
G.FREE_SPINS = { [3] = 10, [4] = 15, [5] = 20 }
G.RETRIGGER = 10
G.WILDS_PER_LEVEL = 4

G.MODS = {
  { key = "fish", name = "More Fish" },
  { key = "wilds", name = "More Nat Pagles" },
  { key = "big", name = "Bigger Fish" },
  { key = "spins", name = "Extra Spins" },
  { key = "level", name = "Head Start" },
}

-- 10 lines on 3 rows.
G.LINES = {
  { 2, 2, 2, 2, 2 }, { 1, 1, 1, 1, 1 }, { 3, 3, 3, 3, 3 }, { 1, 2, 3, 2, 1 }, { 3, 2, 1, 2, 3 },
  { 2, 1, 1, 1, 2 }, { 2, 3, 3, 3, 2 }, { 1, 1, 2, 3, 3 }, { 3, 3, 2, 1, 1 }, { 2, 3, 2, 1, 2 },
}

-- Tuned with tools/sim_bass.lua to Big Bass Splash (96.71%, high volatility, 5,000x).
G.Tune = {
  payScale = 21,     -- multiplies every line pay
  -- symbol weights per cell: WILD, SCAT, FISH, H1..H4, L1..L5
  w = { 0.6, 1.12, 3, 2, 3, 4, 4, 10, 10, 12, 12, 12 },
  fsw = { 0.54, 0.9, 3.3, 2, 3, 4, 4, 7, 7, 8, 8, 8 },
  fishW = { 300, 200, 120, 60, 40, 30, 12, 4, 1, 0.15 },
  hook = 0.12,      -- 2 boxes in the base game: chance a hook pulls in a third
  modChance = 0.3,  -- each modifier's chance before the free spins
  moreFish = 1.6,   -- More Fish: fish weight x
  moreWilds = 1.7,  -- More Nat Pagles: wild weight x
  dynamite = 0.15,  -- fish but no Nat: chance one drops in
  bazooka = 0.15,   -- Nat but no fish: chance fish appear
}

---------------------------------------------------------------------------

local function pick(rng, w, n)
  local total = 0
  for i = 1, n do total = total + w[i] end
  local x = rng() * total
  for i = 1, n do
    x = x - w[i]
    if x < 0 then return i end
  end
  return n
end

local function fishValue(rng, big)
  local w = G.Tune.fishW
  local lo = big and 2 or 1 -- Bigger Fish: no 2x fish
  local total = 0
  for i = lo, #w do total = total + w[i] end
  local x = rng() * total
  for i = lo, #w do
    x = x - w[i]
    if x < 0 then return G.FISH_VALUES[i] end
  end
  return G.FISH_VALUES[#w]
end
G.FishValue = fishValue

local function newGrid() return { {}, {}, {}, {}, {} } end

-- st: { w (weights), big }
local function draw(rng, st)
  local g, vals = newGrid(), newGrid()
  for r = 1, 5 do
    for row = 1, 3 do
      local s = pick(rng, st.w, G.NSYM)
      if s == WILD and r == 1 then s = H4 end -- no Nat Pagle on reel 1
      g[r][row] = s
      if s == FISH then vals[r][row] = fishValue(rng, st.big) end
    end
  end
  return g, vals
end

function G.EvalLines(g)
  local wins, total = {}, 0
  for li = 1, #G.LINES do
    local line = G.LINES[li]
    local first = g[1][line[1]]
    if first ~= SCAT and first ~= FISH then
      -- a leading run of wilds pays as wild, or as the first symbol after it
      local target = first
      local n = 1
      for r = 2, 5 do
        local s = g[r][line[r]]
        if target == WILD and s ~= WILD and s ~= SCAT and s ~= FISH then target = s end
        if s == target or s == WILD then n = n + 1 else break end
      end
      local pay = G.Pays(target, n)
      if target ~= first then
        -- compare with paying the wilds alone
        local nw = 0
        for r = 1, 5 do if g[r][line[r]] == WILD then nw = nw + 1 else break end end
        local wp = G.Pays(WILD, nw)
        if wp and (not pay or wp > pay) then pay, target, n = wp, WILD, nw end
      end
      if pay then
        total = total + pay
        wins[#wins + 1] = { line = li, sym = target, n = n, x = pay }
      end
    end
  end
  return wins, total
end

local function count(g, s)
  local n, cells = 0, {}
  for r = 1, 5 do for row = 1, 3 do if g[r][row] == s then n = n + 1 cells[#cells + 1] = { r, row } end end end
  return n, cells
end

---------------------------------------------------------------------------

local function freeSpins(rng, steps, spins, mods)
  local T = G.Tune
  local w = {}
  for i = 1, G.NSYM do w[i] = T.fsw[i] end
  if mods.fish then w[FISH] = w[FISH] * T.moreFish end
  if mods.wilds then w[WILD] = w[WILD] * T.moreWilds end
  local st = { w = w, big = mods.big }
  local level = mods.level and 2 or 1
  local wilds = mods.level and G.WILDS_PER_LEVEL or 0
  local left, played, total = spins, 0, 0
  steps[#steps + 1] = { type = "fs_start", spins = spins, mods = mods, level = level, wilds = wilds }
  while left > 0 and total < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    local g, vals = draw(rng, st)
    local nW, nF = count(g, WILD), count(g, FISH)
    local event
    if nF > 0 and nW == 0 and rng() < T.dynamite then
      -- dynamite: a Nat Pagle lands on a random non-fish spot of reels 2-5
      local spots = {}
      for r = 2, 5 do for row = 1, 3 do if g[r][row] ~= FISH then spots[#spots + 1] = { r, row } end end end
      if #spots > 0 then
        local p = spots[floor(rng() * #spots) + 1]
        g[p[1]][p[2]] = WILD
        event = { kind = "dynamite", cells = { p } }
      end
    elseif nW > 0 and nF == 0 and rng() < T.bazooka then
      -- bazooka: 2-5 symbols (not Nats) turn into fish
      local spots = {}
      for r = 1, 5 do for row = 1, 3 do if g[r][row] ~= WILD then spots[#spots + 1] = { r, row } end end end
      local k = 2 + floor(rng() * 4)
      local cells = {}
      for _ = 1, min(k, #spots) do
        local idx = floor(rng() * #spots) + 1
        local p = table.remove(spots, idx)
        g[p[1]][p[2]] = FISH
        vals[p[1]][p[2]] = fishValue(rng, st.big)
        cells[#cells + 1] = p
      end
      event = { kind = "bazooka", cells = cells }
    end
    local wins, x = G.EvalLines(g)
    nW = count(g, WILD)
    local fishSum = 0
    for r = 1, 5 do for row = 1, 3 do if g[r][row] == FISH then fishSum = fishSum + vals[r][row] end end end
    local collect = 0
    local mult = G.LEVEL_MULT[level]
    if nW > 0 and fishSum > 0 then collect = nW * fishSum * mult end
    -- Nat Pagles count towards the next level
    local add, levelUp = 0, false
    local before = wilds
    wilds = wilds + nW
    while level < #G.LEVEL_MULT and wilds >= level * G.WILDS_PER_LEVEL do
      level = level + 1
      add = add + G.RETRIGGER
      levelUp = true
    end
    left = left + add
    local win = x + collect
    total = total + win
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, grid = g, vals = vals, event = event, wins = wins, lineWin = x,
      wildsHere = nW, fishSum = fishSum, mult = mult, collect = collect, win = win, wildsBefore = before, wilds = wilds,
      level = level, retrigger = add, levelUp = levelUp, total = total }
  end
  steps[#steps + 1] = { type = "fs_end", total = total, spins = played, level = level }
  return total
end

function G.NewLevels() return {} end

-- buy: straight to 10 free spins (modifiers still roll).
function G.Spin(rng, _, buy)
  local T = G.Tune
  local steps = {}
  local total, nS = 0, 0
  if buy then
    nS = 3
    steps[1] = { type = "bought" }
  else
    local g, vals = draw(rng, { w = T.w })
    local hook
    nS = count(g, SCAT)
    if nS == 2 and rng() < T.hook then
      -- the hook pulls a reel without a box until one shows
      local reels = {}
      for r = 1, 5 do
        local has = false
        for row = 1, 3 do if g[r][row] == SCAT then has = true end end
        if not has then reels[#reels + 1] = r end
      end
      local r = reels[floor(rng() * #reels) + 1]
      local row = floor(rng() * 3) + 1
      if g[r][row] == FISH then vals[r][row] = nil end
      g[r][row] = SCAT
      hook = { r = r, row = row }
      nS = 3
    end
    local wins, x = G.EvalLines(g)
    total = x
    local _, scells = count(g, SCAT)
    steps[1] = { type = "spin", grid = g, vals = vals, wins = wins, win = x, scats = nS, scells = scells, hook = hook, trigger = nS >= 3 }
  end
  if nS >= 3 then
    local spins = G.FREE_SPINS[min(5, nS)]
    local mods, list = {}, {}
    for _, m in ipairs(G.MODS) do
      if rng() < T.modChance then
        mods[m.key] = true
        list[#list + 1] = m.key
      end
    end
    local extra = 0
    if mods.spins then
      extra = ({ 2, 3, 5 })[floor(rng() * 3) + 1]
      spins = spins + extra
    end
    mods.list, mods.extra = list, extra
    steps[#steps + 1] = { type = "mods", mods = mods, spins = spins }
    total = total + freeSpins(rng, steps, spins, mods)
  end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = buy and true or false }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
