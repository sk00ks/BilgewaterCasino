-- Ravenholdt's Golden Heist: game math, on Le Bandit's rules (Hacksaw Gaming).
--
-- 6 columns x 5 rows, CLUSTER PAYS: 5 or more of a symbol touching up/down/left/right
-- pay. The Wanted Poster is wild. SUPER CASCADES: a win removes its symbols AND every
-- other symbol of that kind; that kind stops dropping for the rest of the spin.
-- Every winning position becomes a GOLDEN SQUARE. If a PRISMATIC SHARD (the rainbow)
-- is on the screen when the cascades end, every golden square turns into a copper,
-- silver or gold coin (0.2x-500x), a Lucky Rabbit's Foot (x2-x10 to the coins and
-- strongboxes next to it; feet side by side add up) or a Ravenholdt Strongbox, which
-- collects everything on the screen; then the other squares reveal again, until no
-- new strongbox lands.
-- 3 / 4 / 5 Stolen Maps start the three heists:
--   Luck of the Rogue (8 spins): golden squares stay until a shard cashes them.
--   All That Glitters (12 spins): golden squares stay for the whole heist.
--   The Prismatic Vault (12 spins): squares stay, a shard every spin, no copper.
-- Buys: Bonus Hunt (3x, 5x the maps), Prismatic Spins (50x, a shard every spin),
-- Luck of the Rogue (100x), All That Glitters (250x). Max win 10,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

local G = {}
ns.HeistEngine = G
G.ID = "heist"
G.NAME = "Ravenholdt's Golden Heist"
ns.RegisterGame(G, {
  name = "Golden Heist", by = "Ravenholdt's",
  icon = { "Interface\\Icons\\INV_Misc_Coin_01", "Interface\\Icons\\INV_Misc_Bandana_03", "Interface\\Icons\\Ability_Stealth" },
  blurb = "A rogue's 6x5 cluster-pays heist: Super Cascades leave golden squares, and a Prismatic Shard turns them into coins, lucky charms and strongboxes that collect it all. Three heists, bonus hunt and four buys.",
  tagline = "Super cascades leave golden squares; a Prismatic Shard cracks them into coins, charms and strongboxes.",
  tags = { "cluster pays", "cascades", "tumble", "super cascades", "golden squares", "coins", "collect", "money collect", "multipliers",
    "free spins", "bonus buy", "feature buy", "bonus hunt", "ante bet", "rogue", "thief", "bandit", "heist", "ravenholdt", "rainbow", "gold" },
  rtp = "96.34%", volatility = "Medium", maxWin = 10000, color = { 0.95, 0.78, 0.25 }, buy = true, modes = true,
})
G.MAX_WIN_X = 10000
G.COLS, G.ROWS = 6, 5
G.MIN_WIN = 5

-- Symbols
local H1, H2, H3, H4, H5, L1, L2, L3, L4, L5 = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
local WILD, SCAT, RAIN = 11, 12, 13
G.WILD, G.SCAT, G.RAIN = WILD, SCAT, RAIN
G.NPAY = 10

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [H1] = sym("Master Thief's Mask", "INV_Misc_Bandana_03", "INV_Misc_Bandana_01", "INV_Helmet_29"),
  [H2] = sym("Booty Bay Rum", "INV_Drink_10", "INV_Drink_04", "INV_Drink_03", "INV_Drink_05"),
  [H3] = sym("Stormwind Loaf", "INV_Misc_Food_11", "INV_Misc_Food_09", "INV_Misc_Food_08"),
  [H4] = sym("Dalaran Sharp", "INV_Misc_Food_03", "INV_Misc_Food_02", "INV_Misc_Food_01"),
  [H5] = sym("Hunter's Snare", "Ability_Ensnare", "INV_Misc_Bomb_05", "INV_Misc_Bomb_01"),
  [L1] = sym("Thieves' Lockpick", "INV_Misc_Key_03", "INV_Misc_Key_04", "INV_Misc_Key_01"),
  [L2] = sym("Throwing Dagger", "INV_Weapon_ShortBlade_05", "INV_Weapon_ShortBlade_01", "INV_Weapon_ShortBlade_02"),
  [L3] = sym("Blinding Powder", "INV_Misc_Powder_Purple", "INV_Misc_Dust_02", "INV_Misc_Dust_01"),
  [L4] = sym("Instant Poison", "INV_Potion_19", "INV_Potion_18", "INV_Potion_17"),
  [L5] = sym("Pickpocketed Purse", "INV_Misc_Bag_11", "INV_Misc_Bag_10", "INV_Misc_Bag_07"),
  [WILD] = sym("Wanted Poster", "INV_Misc_Note_06", "INV_Misc_Note_01", "INV_Scroll_03"),
  [SCAT] = sym("Stolen Map", "INV_Misc_Map_01", "INV_Scroll_05", "INV_Misc_Note_02"),
  [RAIN] = sym("Prismatic Shard", "INV_Enchant_ShardPrismaticLarge", "INV_Enchant_PrismaticSphere", "INV_Misc_Gem_Pearl_05"),
}
-- What golden squares turn into
G.Reveal = {
  copper = sym("Copper Coin", "INV_Misc_Coin_05", "INV_Misc_Coin_06"),
  silver = sym("Silver Coin", "INV_Misc_Coin_03", "INV_Misc_Coin_04"),
  gold = sym("Gold Coin", "INV_Misc_Coin_01", "INV_Misc_Coin_02"),
  charm = sym("Lucky Rabbit's Foot", "INV_Misc_Rabbit", "INV_Misc_Rabbit_2", "INV_Misc_Foot_Kodo"),
  chest = sym("Ravenholdt Strongbox", "INV_Box_02", "INV_Misc_OrnateBox", "INV_Box_04"),
}

-- Cluster pays, x bet, by size 5, 6, 7, 8, 9, 10, 11, 12, 13+.
-- Le Bandit's paytable gives 5 and 13+; the sizes between are filled in geometrically.
G.Pays = {
  [H1] = { 1, 1.5, 2.5, 4, 6, 10, 20, 40, 100 },
  [H2] = { 0.5, 0.8, 1.2, 2, 3, 5, 10, 20, 50 },
  [H3] = { 0.5, 0.8, 1.2, 2, 3, 5, 10, 20, 50 },
  [H4] = { 0.3, 0.5, 0.8, 1.2, 2, 3, 6, 12, 25 },
  [H5] = { 0.3, 0.5, 0.8, 1.2, 2, 3, 6, 12, 25 },
}
for s = L1, L5 do G.Pays[s] = { 0.1, 0.2, 0.3, 0.5, 0.8, 1.2, 2.5, 5, 15 } end
function G.PayFor(s, n)
  if n < G.MIN_WIN then return 0 end
  return G.Pays[s][min(9, n - 4)] * G.Tune.payScale
end

G.COPPER = { 0.2, 0.5, 1, 2, 3, 4 }
G.SILVER = { 5, 10, 15, 20 }
G.GOLD = { 25, 50, 100, 250, 500 }
G.CHARM = { 2, 3, 4, 5, 10 }
G.MAX_ROUNDS = 6 -- strongbox re-reveals per shard

-- The heists
G.BONUS = {
  { name = "Luck of the Rogue", spins = 8 },
  { name = "All That Glitters", spins = 12 },
  { name = "The Prismatic Vault", spins = 12 },
}
G.RETRIGGER = { [2] = 2, [3] = 4 }

-- Modes: what a spin costs (x bet).
G.MODES = {
  base = { cost = 1, name = "Spin" },
  hunt = { cost = 3, name = "Bonus Hunt" },
  prism = { cost = 50, name = "Prismatic Spins" },
  buy = { cost = 100, name = "Buy Luck of the Rogue", buy = 1 },
  buy2 = { cost = 250, name = "Buy All That Glitters", buy = 2 },
}
G.MODE_ORDER = { "base", "hunt", "prism", "buy", "buy2" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end
G.BUY_COST = 100

-- Tuned with tools/sim_heist.lua to Le Bandit (96.34%, medium volatility, 10,000x).
G.Tune = {
  payScale = 0.8,
  w = { 3, 4, 4, 5, 5, 20, 20, 21, 21, 22 },  -- paying symbol weights per cell
  wild = 2.5, prismWild = 2.77,
  scat = 0.95, huntScat = 1.93, fsScat = 0.45,
  rain = 0.0064, fsRain = { 0.152, 0.178, 0 },
  -- reveal: kind weights (copper, silver, gold, charm, chest)
  rev = { 25, 60, 7, 10, 1.2 },
  vaultRev = { 0, 60, 0.8, 5, 0.5 },
  copperW = { 45, 30, 14, 6, 3, 2 },
  silverW = { 40, 30, 18, 12 },
  goldW = { 60, 25, 10, 4, 1 },
  charmW = { 40, 25, 15, 12, 8 },
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function pick(rng, w, lo)
  lo = lo or 1
  local total = 0
  for i = lo, #w do total = total + w[i] end
  local x = rng() * total
  for i = lo, #w do
    x = x - w[i]
    if x < 0 then return i end
  end
  return #w
end

-- Special symbols keep their odds as kinds are banned: a draw that lands on a
-- banned kind is drawn again from the kinds still dropping.
local function drawCell(rng, st)
  local w, banned = st.w, st.banned
  local pay, open = 0, 0
  for i = 1, G.NPAY do
    pay = pay + w[i]
    if not banned[i] then open = open + w[i] end
  end
  local x = rng() * (pay + st.wild + st.scat + st.rain)
  if x < pay then
    if open <= 0 then
      for i = 1, G.NPAY do banned[i] = nil end
      open = pay
    end
    x = rng() * open
    for i = 1, G.NPAY do
      if not banned[i] then
        x = x - w[i]
        if x < 0 then return i end
      end
    end
    return G.NPAY
  end
  x = x - pay - st.wild
  if x < 0 then return WILD end
  x = x - st.scat
  if x < 0 then return SCAT end
  return RAIN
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

local function goldList(gold)
  local list = {}
  for c = 1, G.COLS do for r = 1, G.ROWS do if gold[c][r] then list[#list + 1] = { c, r } end end end
  return list
end

-- Clusters: { sym, n, cells, x } for every group of 5+ touching (wilds join any group).
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
function G.Clusters(g)
  local list = {}
  for s = 1, G.NPAY do
    local seen = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if g[c][r] == s and not seen[c * 10 + r] then
          local cells, stack, real = {}, { { c, r } }, 0
          seen[c * 10 + r] = true
          while #stack > 0 do
            local p = table.remove(stack)
            cells[#cells + 1] = p
            if g[p[1]][p[2]] == s then real = real + 1 end
            for _, d in ipairs(DIRS) do
              local x, y = p[1] + d[1], p[2] + d[2]
              if x >= 1 and x <= G.COLS and y >= 1 and y <= G.ROWS and not seen[x * 10 + y]
                and (g[x][y] == s or g[x][y] == WILD) then
                seen[x * 10 + y] = true
                stack[#stack + 1] = { x, y }
              end
            end
          end
          if #cells >= G.MIN_WIN then
            table.sort(cells, function(a, b) return a[1] * 10 + a[2] < b[1] * 10 + b[2] end)
            list[#list + 1] = { sym = s, n = #cells, cells = cells, x = G.PayFor(s, #cells) }
          end
        end
      end
    end
  end
  return list
end

---------------------------------------------------------------------------
-- The shard: golden squares reveal, charms multiply, strongboxes collect.
-- Returns the pay and a list of rounds for the UI.
---------------------------------------------------------------------------

local function revealOne(rng, vault)
  local T = G.Tune
  local k = pick(rng, vault and T.vaultRev or T.rev)
  if k == 1 then return "copper", G.COPPER[pick(rng, T.copperW)] end
  if k == 2 then return "silver", G.SILVER[pick(rng, T.silverW)] end
  if k == 3 then return "gold", G.GOLD[pick(rng, T.goldW)] end
  if k == 4 then return "charm", G.CHARM[pick(rng, T.charmW)] end
  return "chest", 0
end

local function charmMult(board, c, r)
  local m = 0
  for dc = -1, 1 do
    for dr = -1, 1 do
      local b = board[(c + dc) * 10 + r + dr]
      if (dc ~= 0 or dr ~= 0) and b and b.kind == "charm" then m = m + b.val end
    end
  end
  return max(1, m)
end

function G.Cash(rng, cells, vault)
  local chests, rounds = {}, {}  -- chests[key] = value of a strongbox that has collected
  for _ = 1, G.MAX_ROUNDS do
    local board, round, newChests = {}, { cells = {} }, {}
    for _, p in ipairs(cells) do
      local key = p[1] * 10 + p[2]
      if chests[key] then
        board[key] = { kind = "chest", val = chests[key], old = true }
      else
        local kind, val = revealOne(rng, vault)
        board[key] = { kind = kind, val = val, base = val }
        if kind == "chest" then newChests[#newChests + 1] = p end
      end
    end
    -- charms multiply the coins next to them
    for _, p in ipairs(cells) do
      local b = board[p[1] * 10 + p[2]]
      if b.kind == "copper" or b.kind == "silver" or b.kind == "gold" then b.val = b.val * charmMult(board, p[1], p[2]) end
    end
    for _, p in ipairs(cells) do
      local b = board[p[1] * 10 + p[2]]
      round.cells[#round.cells + 1] = { p[1], p[2], b.kind, b.val, b.base }
    end
    rounds[#rounds + 1] = round
    if #newChests == 0 then
      local pay = 0
      for _, b in pairs(board) do
        if b.kind ~= "charm" then pay = pay + b.val end
      end
      round.pay = pay
      return pay, rounds
    end
    -- the first new strongbox collects every coin and strongbox on the screen
    local sum = 0
    for _, b in pairs(board) do
      if b.kind ~= "charm" then sum = sum + b.val end
    end
    local p = newChests[1]
    local val = sum * charmMult(board, p[1], p[2])
    val = min(val, G.MAX_WIN_X)
    chests = { [p[1] * 10 + p[2]] = val }
    round.collect = { p[1], p[2], val, sum }
    if val >= G.MAX_WIN_X then break end
  end
  local pay = 0
  for _, v in pairs(chests) do pay = pay + v end
  return pay, rounds
end

---------------------------------------------------------------------------
-- One spin: the drop and every super cascade, then the shard.
-- gold: the golden squares (kept by the caller between free spins).
---------------------------------------------------------------------------

local function playSpin(rng, steps, st, gold)
  st.banned = {}
  local g = newGrid()
  for c = 1, G.COLS do
    for r = 1, G.ROWS do g[c][r] = drawCell(rng, st) end
  end
  if st.prism and count(g, RAIN) == 0 then
    local spots = {}
    for c = 1, G.COLS do for r = 1, G.ROWS do if g[c][r] ~= SCAT then spots[#spots + 1] = { c, r } end end end
    local p = spots[1 + floor(rng() * #spots)]
    g[p[1]][p[2]] = RAIN
  end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g), gold = goldList(gold) }
  local win = 0
  while true do
    local wins = G.Clusters(g)
    if #wins == 0 then break end
    local x, removed, gone, golds, kinds = 0, {}, {}, {}, {}
    for k = 1, #wins do
      x = x + wins[k].x
      kinds[wins[k].sym] = true
      for _, p in ipairs(wins[k].cells) do
        local key = p[1] * 10 + p[2]
        if not gone[key] then gone[key] = true removed[#removed + 1] = p end
        if not gold[p[1]][p[2]] then gold[p[1]][p[2]] = true golds[#golds + 1] = p end
      end
    end
    -- super cascade: every other symbol of a winning kind goes too, and stops dropping
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        local key = c * 10 + r
        if not gone[key] and kinds[g[c][r]] then gone[key] = true removed[#removed + 1] = { c, r } end
      end
    end
    for s in pairs(kinds) do st.banned[s] = true end
    win = win + x
    for c = 1, G.COLS do
      local keep, nk = {}, 0
      for r = G.ROWS, 1, -1 do
        if not gone[c * 10 + r] then nk = nk + 1 keep[nk] = g[c][r] end
      end
      local d = G.ROWS
      for k = 1, nk do g[c][d] = keep[k] d = d - 1 end
      for r = d, 1, -1 do g[c][r] = drawCell(rng, st) end
    end
    steps[#steps + 1] = { type = "cascade", wins = wins, win = x, total = win, removed = removed, golds = golds, grid = copyGrid(g) }
  end
  local rains = count(g, RAIN)
  local cashed = false
  if rains > 0 then
    local cells = goldList(gold)
    if #cells > 0 then
      local pay, rounds = G.Cash(rng, cells, st.vault)
      win = win + pay
      cashed = true
      steps[#steps + 1] = { type = "shard", rounds = rounds, pay = pay, total = win, cells = cells }
    end
  end
  return win, count(g, SCAT), cashed
end

local function clearGold(gold)
  for c = 1, G.COLS do for r = 1, G.ROWS do gold[c][r] = nil end end
end

local function freeSpins(rng, steps, bonus, total)
  local T = G.Tune
  local spins = G.BONUS[bonus].spins
  local gold = newGrid()
  local left, played, fsTotal = spins, 0, 0
  steps[#steps + 1] = { type = "fs_start", bonus = bonus, spins = spins }
  while left > 0 and total + fsTotal < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left, bonus = bonus }
    local st = { w = T.w, wild = T.wild, scat = T.fsScat, rain = T.fsRain[bonus], prism = bonus == 3, vault = bonus == 3 }
    local win, scats, cashed = playSpin(rng, steps, st, gold)
    if bonus == 1 and cashed then clearGold(gold) end
    local add, upgrade = 0, nil
    if bonus == 1 and scats >= 4 then
      bonus, upgrade, add = 2, 2, 4
    elseif scats >= 2 then
      add = G.RETRIGGER[min(3, scats)]
    end
    left = left + add
    fsTotal = fsTotal + win
    steps[#steps + 1] = { type = "spin_end", win = win, scats = scats, add = add, upgrade = upgrade, left = left, total = total + fsTotal, fs = true, bonus = bonus }
  end
  steps[#steps + 1] = { type = "fs_end", total = fsTotal, spins = played, bonus = bonus }
  return fsTotal
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

-- mode: base / hunt / prism / buy / buy2.
function G.Spin(rng, _, _, mode)
  local T = G.Tune
  mode = G.CleanMode(mode)
  local M = G.MODES[mode]
  local steps = { { type = "start", mode = mode } }
  local total, bonus = 0, nil
  if M.buy then
    bonus = M.buy
    steps[#steps + 1] = { type = "bought", bonus = bonus }
  else
    local st = { w = T.w, wild = mode == "prism" and T.prismWild or T.wild, scat = mode == "hunt" and T.huntScat or T.scat, rain = T.rain, prism = mode == "prism" }
    local win, scats = playSpin(rng, steps, st, newGrid())
    bonus = scats >= 5 and 3 or scats >= 3 and scats - 2 or nil
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, scats = scats, trigger = bonus, total = total }
  end
  if bonus then total = total + freeSpins(rng, steps, bonus, total) end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = M.buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
