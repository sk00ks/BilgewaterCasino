-- Short John Mithril's Gurubashi Brawl: game math, on the rules of Fist of
-- Destruction's Megamultiplier edition (Hacksaw Gaming), reskinned: Horde (red)
-- against Alliance (blue) in the Gurubashi Arena.
--
-- 5 reels x 4 rows, 14 fixed lines, 3+ of a kind from the left. A wild-only line
-- pays as the top champion.
-- GAUNTLETS (Horde red or Alliance blue, one per reel at most) turn into a wild
-- reel from where they land up to the top, but only if that makes them part of a
-- win. On the way up each one punches every champion of the other team, and every
-- wild, above it: each punch adds a multiplier (2x-200x) to that wild reel. A win
-- through several gauntlet reels adds their multipliers together.
-- 3 MITHRIL CHESTS (reels 1, 3 and 5 only) pay the top win, 15,000x, at once.
-- 3 / 4 BRAWL TOKENS start ARENA BRAWL / GRAND BRAWL: 10 free spins. Each team has
-- Glory: every punch a team's gauntlet lands is a point, and 3 points win that team
-- a CHAMPION'S CHARGE respin with at least as many of its gauntlets as its Glory
-- level (3 in Arena Brawl, 4 in Grand Brawl, rising by one each charge up to 5).
-- Gauntlets in a charge don't earn Glory. 2 tokens +2 spins, 3+ tokens +4.
-- A chest landing with the tokens makes it the CHEST edition: every free spin's
-- total is multiplied by the crowd's roar, a new x2-x10 each spin.
-- Modes: Bonus Hunt (3x, 5x the bonus chance), Haymaker spins (50x, 3+ gauntlets,
-- no tokens), Champion's Charge spins (250x, 4+ gauntlets, no tokens).
-- Buys: Arena Brawl 110x, Grand Brawl 275x. Max 15,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.ArenaEngine = G
G.ID = "arena"
G.NAME = "Short John Mithril's Gurubashi Brawl"
ns.RegisterGame(G, {
  name = "Gurubashi Brawl", by = "Short John Mithril's",
  icon = { "Interface\\Icons\\INV_Gauntlets_10", "Interface\\Icons\\INV_Gauntlets_04", "Interface\\Icons\\INV_Box_02" },
  blurb = "Horde and Alliance champions slug it out in the Gurubashi Arena. Gauntlets rise into wild reels and punch the other team for 2x to 200x. Earn Glory for Champion's Charges in the free spins, and if Short John's chest shows up the crowd's roar multiplies every spin. Three chests pay the 15,000x top win.",
  tagline = "Gauntlets punch up wild reels with 2x-200x. Three chests pay 15,000x.",
  tags = { "lines", "wild reels", "expanding wilds", "multipliers", "free spins", "respins", "bonus buy", "feature buy", "bonus hunt",
    "arena", "gurubashi", "stranglethorn", "horde", "alliance", "pvp", "fight", "fist", "gauntlet", "chest", "short john mithril", "brawl" },
  rtp = "96.23%", volatility = "High", maxWin = 15000, color = { 0.95, 0.75, 0.25 }, buy = true, modes = true,
})
G.MAX_WIN_X = 15000
G.COLS, G.ROWS = 5, 4

-- Symbols: four champions (two per team), five lows, then the specials.
local S1, S2, S3, S4, L1, L2, L3, L4, L5 = 1, 2, 3, 4, 5, 6, 7, 8, 9
local WILD, SCAT, CHEST, FIST_R, FIST_B = 10, 11, 12, 13, 14
G.WILD, G.SCAT, G.CHEST, G.FIST_R, G.FIST_B = WILD, SCAT, CHEST, FIST_R, FIST_B
G.NPAY = 9
-- whose side each champion and gauntlet is on
G.TEAM = { [S1] = "blue", [S2] = "red", [S3] = "blue", [S4] = "red", [FIST_R] = "red", [FIST_B] = "blue" }
G.FIST_OF = { red = FIST_R, blue = FIST_B }
G.TEAMS = { "red", "blue" }
G.TEAM_NAME = { red = "Horde", blue = "Alliance" }

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [S1] = sym("Stormwind Champion", "INV_Helmet_03", "INV_Sword_27", "INV_Shield_06"),
  [S2] = sym("Orgrimmar Gladiator", "INV_Helmet_08", "INV_Axe_09", "INV_Axe_02"),
  [S3] = sym("Ironforge Pit Fighter", "INV_Helmet_23", "INV_Hammer_09", "INV_Hammer_04"),
  [S4] = sym("Darkspear Brawler", "INV_Misc_Head_Troll_01", "INV_Weapon_ShortBlade_05", "INV_Spear_04"),
  [L1] = sym("Gurubashi Gold", "INV_Misc_Coin_02", "INV_Misc_Coin_01"),
  [L2] = sym("Arena Grog", "INV_Drink_05", "INV_Drink_04"),
  [L3] = sym("Bandages", "INV_Misc_Bandage_15", "INV_Misc_Bandage_12"),
  [L4] = sym("Battered Shield", "INV_Shield_09", "INV_Shield_04"),
  [L5] = sym("Rusty Dagger", "INV_Weapon_ShortBlade_01", "INV_Weapon_ShortBlade_02"),
  [WILD] = sym("Gurubashi Idol", "INV_Misc_Idol_03", "INV_Misc_Idol_02", "INV_Misc_Idol_01"),
  [SCAT] = sym("Brawl Token", "INV_Misc_Token_PvP01", "INV_Misc_Coin_17", "INV_Misc_Coin_04", "INV_Misc_Coin_03"),
  [CHEST] = sym("Short John's Chest", "INV_Misc_TreasureChest02b", "INV_Box_02", "INV_Box_03", "INV_Box_01"),
  [FIST_R] = sym("Horde Gauntlet", "INV_Gauntlets_10", "INV_Gauntlets_04", "Ability_Warrior_PunishingBlow"),
  [FIST_B] = sym("Alliance Gauntlet", "INV_Gauntlets_26", "INV_Gauntlets_19", "Ability_Warrior_ShieldBash"),
}

-- Line pays, x bet, for 3 / 4 / 5 (the top champion's 5 pays 10x, a low's 2x).
G.Pays = {
  [S1] = { 1, 3, 10 }, [S2] = { 0.8, 2.5, 8 }, [S3] = { 0.6, 2, 6 }, [S4] = { 0.5, 1.5, 5 },
}
for s = L1, L5 do G.Pays[s] = { 0.1, 0.5, 2 } end
function G.PayFor(s, n)
  if n < 3 then return 0 end
  return G.Pays[s][n - 2] * G.Tune.payScale
end

-- 14 lines on 4 rows (row per reel, 1 = top).
G.LINES = {
  { 1, 1, 1, 1, 1 }, { 2, 2, 2, 2, 2 }, { 3, 3, 3, 3, 3 }, { 4, 4, 4, 4, 4 },
  { 1, 2, 3, 2, 1 }, { 4, 3, 2, 3, 4 }, { 2, 3, 4, 3, 2 }, { 3, 2, 1, 2, 3 },
  { 1, 1, 2, 1, 1 }, { 4, 4, 3, 4, 4 }, { 2, 1, 1, 1, 2 }, { 3, 4, 4, 4, 3 },
  { 1, 2, 2, 2, 1 }, { 4, 3, 3, 3, 4 },
}

G.PUNCH_VALUES = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 50, 100, 200 }
G.ROAR_VALUES = { 2, 3, 4, 5, 6, 7, 8, 9, 10 }
G.FREE_SPINS = 10
G.CHEST_REELS = { [1] = true, [3] = true, [5] = true }

G.BONUS = {
  { name = "Arena Brawl", level = 3 },
  { name = "Grand Brawl", level = 4 },
}

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  hunt = { cost = 3, name = "Bonus Hunt" },
  haymaker = { cost = 50, name = "Haymaker Spins", fists = 3 },
  charge = { cost = 250, name = "Champion's Charge Spins", fists = 4 },
  buy = { cost = 110, name = "Buy Arena Brawl", buy = 1 },
  buy2 = { cost = 275, name = "Buy Grand Brawl", buy = 2 },
}
G.MODE_ORDER = { "base", "hunt", "haymaker", "charge", "buy", "buy2" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end
G.BUY_COST = 110

-- Tuned with tools/sim_arena.lua to the original: base 96.23%, Bonus Hunt 96.26%,
-- Haymaker 96.32%, Charge 96.29%, Arena Brawl buy 96.25%, Grand Brawl buy 96.27%.
G.Tune = {
  payScale = 0.32,
  w = { 5, 5, 6, 6, 8, 8, 8, 8, 8 },     -- S1..S4, L1..L5 (base reels)
  fsW = { 6, 6, 7, 7, 7, 7, 7, 7, 7 },    -- free spin reels
  wild = 1.55,
  fist = 0.10,       -- chance a reel has a gauntlet (base)
  fsFist = 0.3,      -- ...in the free spins
  fsWild = 2,        -- wild weight in the free spins (wilds get punched: Glory)
  scat = 0.076,      -- chance a reel has a token (base); hunt multiplies it
  huntScat = 1.737,
  fsScat = 0.035,    -- ...in the free spins (retriggers)
  chest = 0.01,      -- chance a chest reel (1, 3, 5) has a chest
  punchW = { 30, 22, 16, 12, 8, 6, 5, 4, 4, 3, 2, 1.2, 0.4, 0.1, 0.03 },
  -- wild weight on the Haymaker / Champion's Charge spins (base reels otherwise)
  modeWild = { haymaker = 2.1, charge = 3.47 },
  roarW = { 30, 20, 15, 10, 8, 6, 5, 3, 2 },
  -- how often the big punches (15x and up) come, per kind of spin
  -- (c3 / c4 / c5: a Champion's Charge with that many gauntlets guaranteed)
  big = { base = 1, hunt = 1, haymaker = 200, charge = 400, free = 0.45, c3 = 18, c4 = 120, c5 = 200 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function pick(rng, w)
  local total = 0
  for i = 1, #w do total = total + w[i] end
  local x = rng() * total
  for i = 1, #w do
    x = x - w[i]
    if x < 0 then return i end
  end
  return #w
end

local function newGrid()
  local g = {}
  for c = 1, G.COLS do g[c] = {} end
  return g
end

-- a plain cell: a paying symbol or a wild
local function drawCell(rng, wild, w)
  local T = G.Tune
  wild, w = wild or T.wild, w or T.w
  local total = wild
  for i = 1, G.NPAY do total = total + w[i] end
  local x = rng() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  return WILD
end

-- A grid. opts: fist (chance per reel), scat, chest, force (at least that many
-- gauntlets), team (forced gauntlets are this team's; nil = either).
function G.DrawGrid(rng, opts)
  local g = newGrid()
  for c = 1, G.COLS do for r = 1, G.ROWS do g[c][r] = drawCell(rng, opts.wild, opts.w) end end
  local used = newGrid()
  local function place(c, s)
    local free = {}
    for r = 1, G.ROWS do if not used[c][r] then free[#free + 1] = r end end
    if #free == 0 then return end
    local r = free[1 + floor(rng() * #free)]
    g[c][r], used[c][r] = s, true
  end
  -- one token per reel at most, chests on reels 1/3/5, one gauntlet per reel at most
  for c = 1, G.COLS do
    if (opts.scat or 0) > 0 and rng() < opts.scat then place(c, SCAT) end
    if G.CHEST_REELS[c] and (opts.chest or 0) > 0 and rng() < opts.chest then place(c, CHEST) end
  end
  local fists = {}
  for c = 1, G.COLS do
    if (opts.fist or 0) > 0 and rng() < opts.fist then
      fists[c] = true
      place(c, rng() < 0.5 and FIST_R or FIST_B)
    end
  end
  if opts.force then
    local have = 0
    for c = 1, G.COLS do if fists[c] then have = have + 1 end end
    local open = {}
    for c = 1, G.COLS do if not fists[c] then open[#open + 1] = c end end
    while have < opts.force and #open > 0 do
      local c = table.remove(open, 1 + floor(rng() * #open))
      fists[c] = true
      place(c, G.FIST_OF[opts.team or (rng() < 0.5 and "red" or "blue")])
      have = have + 1
    end
    -- a forced team's charge: every gauntlet on the grid is that team's
    if opts.team then
      for c = 1, G.COLS do for r = 1, G.ROWS do
        if g[c][r] == FIST_R or g[c][r] == FIST_B then g[c][r] = G.FIST_OF[opts.team] end
      end end
    end
  end
  return g
end

local function countSym(g, s)
  local n = 0
  for c = 1, G.COLS do for r = 1, G.ROWS do if g[c][r] == s then n = n + 1 end end end
  return n
end
G.Count = countSym

-- Where each reel's gauntlet is, and what it would punch on the way up. The punch
-- values are drawn here, in a fixed order, whether or not the gauntlet ends up active.
function G.FindFists(rng, g, punchW)
  local fists = {}
  for c = 1, G.COLS do
    for r = 1, G.ROWS do
      local s = g[c][r]
      if s == FIST_R or s == FIST_B then
        local team = G.TEAM[s]
        local punches, mult = {}, 0
        for rr = r - 1, 1, -1 do
          local v = g[c][rr]
          if v == WILD or (G.TEAM[v] and G.TEAM[v] ~= team and v <= G.NPAY) then
            local val = G.PUNCH_VALUES[pick(rng, punchW)]
            punches[#punches + 1] = { row = rr, sym = v, val = val }
            mult = mult + val
          end
        end
        fists[c] = { reel = c, row = r, team = team, punches = punches, mult = mult > 0 and mult or 1 }
        break
      end
    end
  end
  return fists
end

-- Line wins with the given gauntlets active: { line, sym, n, mult, fists = {reels}, x }.
function G.EvalLines(g, active)
  local function isWild(c, r)
    if g[c][r] == WILD then return true end
    local f = active and active[c]
    return f and r <= f.row or false
  end
  local wins, total = {}, 0
  for li, line in ipairs(G.LINES) do
    local s
    for c = 1, G.COLS do
      if not isWild(c, line[c]) then s = g[c][line[c]] break end
    end
    if not s then s = S1 end
    if s <= G.NPAY then
      local n, used = 0, {}
      for c = 1, G.COLS do
        local r = line[c]
        if g[c][r] == s or isWild(c, r) then
          n = n + 1
          local f = active and active[c]
          if f and r <= f.row then used[#used + 1] = c end
        else
          break
        end
      end
      if n >= 3 then
        local m = 0
        for _, c in ipairs(used) do m = m + active[c].mult end
        if m == 0 then m = 1 end
        local x = G.PayFor(s, n) * m
        wins[#wins + 1] = { line = li, sym = s, n = n, mult = m, fists = used, x = x }
        total = total + x
      end
    end
  end
  return wins, total
end

-- Which gauntlets fire: only those whose wild reel ends up in a win. Starts with all
-- of them and drops the idle ones until nothing changes.
function G.Resolve(g, fists)
  local active = {}
  for c, f in pairs(fists) do active[c] = f end
  for _ = 1, G.COLS + 1 do
    local wins = G.EvalLines(g, active)
    local inWin = {}
    for _, w in ipairs(wins) do for _, c in ipairs(w.fists) do inWin[c] = true end end
    local changed = false
    for c in pairs(active) do
      if not inWin[c] then active[c] = nil changed = true end
    end
    if not changed then
      local _, x = G.EvalLines(g, active)
      return active, wins, x
    end
  end
  local wins, x = G.EvalLines(g, active)
  return active, wins, x
end

-- One spin of the grid: draw, find the gauntlets, see which fire, pay.
local function playGrid(rng, opts, punchW)
  local g = G.DrawGrid(rng, opts)
  local fists = G.FindFists(rng, g, punchW)
  local active, wins, x = G.Resolve(g, fists)
  -- what was punched, for Glory (only gauntlets that fired punch anyone)
  local glory = { red = 0, blue = 0 }
  for _, f in pairs(active) do glory[f.team] = glory[f.team] + #f.punches end
  local fired = {}
  for c = 1, G.COLS do if active[c] then fired[#fired + 1] = c end end
  return { grid = g, fists = fists, fired = fired, wins = wins, win = x, glory = glory,
    scats = countSym(g, SCAT), chests = countSym(g, CHEST) }
end

---------------------------------------------------------------------------
-- The free spins
---------------------------------------------------------------------------

local function punchW(kind)
  local T = G.Tune
  local k = T.big[kind] or 1
  local w = {}
  for i, v in ipairs(T.punchW) do w[i] = i >= 10 and v * k or v end
  return w
end

-- bonus: 1 Arena Brawl, 2 Grand Brawl; chest: the chest edition (the crowd's roar).
function G.PlayBonus(rng, bonus, chest)
  local T = G.Tune
  local level = { red = G.BONUS[bonus].level, blue = G.BONUS[bonus].level }
  local points = { red = 0, blue = 0 }
  local left, played = G.FREE_SPINS, 0
  local spins, total = {}, 0
  local pw = punchW("free")
  local function finish(sp)
    if chest then
      sp.roar = G.ROAR_VALUES[pick(rng, T.roarW)]
      sp.pay = sp.win * sp.roar
    else
      sp.pay = sp.win
    end
    total = total + sp.pay
    spins[#spins + 1] = sp
  end
  while left > 0 and played < 300 do
    left = left - 1
    played = played + 1
    local sp = playGrid(rng, { fist = T.fsFist, scat = T.fsScat, wild = T.fsWild, w = T.fsW }, pw)
    sp.kind = "free"
    sp.extra = sp.scats >= 3 and 4 or sp.scats == 2 and 2 or 0
    left = left + sp.extra
    -- Glory: each punch is a point for that team; 3 points win a Champion's Charge
    local charges = {}
    for _, team in ipairs(G.TEAMS) do
      points[team] = points[team] + sp.glory[team]
      while points[team] >= 3 do
        points[team] = points[team] - 3
        charges[#charges + 1] = { team = team, fists = level[team] }
        level[team] = min(5, level[team] + 1)
      end
    end
    sp.points = { red = points.red, blue = points.blue }
    sp.level = { red = level.red, blue = level.blue }
    sp.left = left
    finish(sp)
    for _, ch in ipairs(charges) do
      local rs = playGrid(rng, { fist = T.fsFist, force = ch.fists, team = ch.team, wild = T.fsWild, w = T.fsW }, punchW("c" .. ch.fists))
      rs.kind = "charge"
      rs.team, rs.guaranteed = ch.team, ch.fists
      rs.points = { red = points.red, blue = points.blue }
      rs.level = { red = level.red, blue = level.blue }
      rs.left = left
      finish(rs)
    end
    if total >= G.MAX_WIN_X then break end
  end
  return min(total, G.MAX_WIN_X), spins
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / hunt / haymaker / charge / buy / buy2.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local M = G.MODES[mode]
  local steps = { { type = "start", mode = mode } }
  local total = 0
  if M.buy then
    steps[#steps + 1] = { type = "bought", bonus = M.buy }
    local pay, spins = G.PlayBonus(rng, M.buy, false)
    steps[#steps + 1] = { type = "bonus", bonus = M.buy, chest = false, spins = spins, pay = pay }
    total = pay
  else
    local opts
    if M.fists then
      opts = { fist = T.fist, force = M.fists, wild = T.modeWild[mode] }
    else
      opts = { fist = T.fist, scat = T.scat * (mode == "hunt" and T.huntScat or 1), chest = T.chest }
    end
    local sp = playGrid(rng, opts, punchW(mode))
    sp.type = "spin"
    local bonus = sp.scats >= 4 and 2 or sp.scats >= 3 and 1 or nil
    sp.trigger = bonus
    sp.jackpot = sp.chests >= 3
    sp.chestBonus = bonus and sp.chests > 0 or false
    steps[#steps + 1] = sp
    total = sp.win
    if sp.jackpot then
      steps[#steps + 1] = { type = "chests", pay = G.MAX_WIN_X }
      total = G.MAX_WIN_X
    elseif bonus then
      local pay, spins = G.PlayBonus(rng, bonus, sp.chestBonus)
      steps[#steps + 1] = { type = "bonus", bonus = bonus, chest = sp.chestBonus, spins = spins, pay = pay }
      total = total + pay
    end
  end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = M.buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
