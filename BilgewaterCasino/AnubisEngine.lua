-- Ahn'Qiraj's Hand of the Anubisath: game math, on Hand of Anubis's rules (Hacksaw).
--
-- 5 columns x 6 rows, CLUSTER PAYS: 5 or more touching up/down/left/right pay, and
-- every win cascades (the winning symbols go, the rest drop, new ones fall in).
-- Two SOUL ORBS (one Red, one Blue; never two of a colour on the screen) are wild. They carry a multiplier (starting at x1) for every cluster
-- they're in, stay on the screen through the cascades and grow after each win:
--   the Red Orb by +1 for every symbol in the clusters it's part of,
--   the Blue Orb by +1 for every cluster it's part of.
-- Several orbs in one cluster multiply each other. Everything resets every spin.
-- QIRAJI IDOLS (scatter), counted over a whole cascade sequence:
--   3 = THE UNDERWORLD: 10 free spins with a multiplier under every column. Each
--       cluster adds its symbols to the multipliers of the columns they sit in.
--       Anubisath Skulls multiply their column x2-x10. A column only counts once a
--       Green Orb lands in it (+3 spins). A spin's wins are multiplied by the sum
--       of the active column multipliers.
--   4+ = JUDGMENT: 3 respins on blank reels. Skulls add 1x-100x to their column,
--       Anubisath Skulls multiply it x2-x10, Epic ones act on every column. Ice
--       blocks bank a column's multiplier; a Crusher smashes the ice in its column
--       and keeps it all. Anything landing resets the respins. Everything is paid.
-- Buys: the Underworld 129x, Judgment 200x. Max win 10,000x.
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max
local unpack = unpack or table.unpack

local G = {}
ns.AnubisEngine = G
G.ID = "anubis"
G.NAME = "Ahn'Qiraj's Hand of the Anubisath"
ns.RegisterGame(G, {
  name = "Hand of the Anubisath", by = "Ahn'Qiraj's",
  icon = { "Interface\\Icons\\INV_Misc_AhnQirajTrinket_01", "Interface\\Icons\\INV_Misc_Idol_03", "Interface\\Icons\\Spell_Shadow_SoulGem" },
  blurb = "Qiraji treasures on a 5x6 cluster-pays grid with cascades. Red and Blue Soul Orbs grow their multipliers with every win. The Underworld's column multipliers and the Judgment hold-and-win. Two feature buys.",
  tagline = "5x6 cluster cascades. Soul Orbs grow with every win; the Underworld and Judgment await.",
  tags = { "cluster pays", "cascades", "tumble", "wild multipliers", "multipliers", "free spins", "hold and win", "respins",
    "bonus buy", "feature buy", "egypt", "ahn'qiraj", "qiraji", "anubisath", "c'thun", "desert" },
  rtp = "96.24%", volatility = "High", maxWin = 10000, color = { 0.95, 0.75, 0.3 }, buy = true, modes = true,
})
G.MAX_WIN_X = 10000
G.COLS, G.ROWS = 5, 6
G.MIN_WIN = 5

-- Symbols
local H1, H2, H3, H4, H5, L1, L2, L3, L4, L5 = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
local RED, BLUE, SCAT, SKULL, GREEN = 11, 12, 13, 14, 15
G.RED, G.BLUE, G.SCAT, G.SKULL, G.GREEN = RED, BLUE, SCAT, SKULL, GREEN
G.NPAY = 10

local I = "Interface\\Icons\\"
local function sym(name, ...)
  local icons = {}
  for i = 1, select("#", ...) do icons[i] = I .. select(i, ...) end
  return { name = name, icon = icons[1], icons = icons }
end
G.Symbols = {
  [H1] = sym("Qiraji Lord's Insignia", "INV_Misc_AhnQirajTrinket_01", "INV_Misc_AhnQirajTrinket_02"),
  [H2] = sym("Sandworm Ring", "INV_Jewelry_Ring_AhnQiraj_04", "INV_Jewelry_Ring_AhnQiraj_01"),
  [H3] = sym("Qiraji Idol of War", "INV_QirajIdol_War", "INV_Misc_Idol_02", "INV_Misc_Idol_01"),
  [H4] = sym("Eye of C'Thun", "INV_Misc_Eye_01", "Spell_Holy_MindVision"),
  [H5] = sym("Gold Scarab", "INV_Scarab_Gold", "INV_Scarab_Bronze"),
  [L1] = sym("Ivory Scarab", "INV_Scarab_Ivory", "INV_Scarab_Bone"),
  [L2] = sym("Crystal Scarab", "INV_Scarab_Crystal", "INV_Scarab_Silver"),
  [L3] = sym("Clay Scarab", "INV_Scarab_Clay", "INV_Scarab_Stone"),
  [L4] = sym("Stone Scarab", "INV_Scarab_Stone", "INV_Scarab_Clay"),
  [L5] = sym("Silver Scarab", "INV_Scarab_Silver", "INV_Scarab_Crystal"),
  [RED] = sym("Red Soul Orb", "INV_Misc_Gem_BloodGem_01", "INV_Misc_Gem_Ruby_02", "Spell_Shadow_SoulGem", "INV_Misc_Orb_05"),
  [BLUE] = sym("Blue Soul Orb", "INV_Misc_Orb_01", "INV_Misc_Gem_Sapphire_02", "INV_Misc_Orb_03"),
  [SCAT] = sym("Qiraji Idol", "INV_QirajIdol_Sun", "INV_Misc_Idol_03", "INV_Misc_QirajiCrystal_05", "INV_Misc_Idol_05"),
  [SKULL] = sym("Anubisath Skull", "INV_Misc_Bone_TaurenSkull_01", "INV_Misc_Bone_OrcSkull_01"),
  [GREEN] = sym("Green Soul Orb", "INV_Misc_QirajiCrystal_04", "INV_Misc_Gem_Emerald_02", "INV_Misc_Orb_04"),
}
G.JudgeSyms = {
  skull = sym("Qiraji Skull", "INV_Misc_Bone_Skull_01", "INV_Misc_Bone_HumanSkull_01"),
  anubis = sym("Anubisath Skull", "INV_Misc_Bone_TaurenSkull_01", "INV_Misc_Bone_OrcSkull_01"),
  ice = sym("Ice Block", "Spell_Frost_IceShard", "Spell_Frost_FrostBlast"),
  crusher = sym("Obsidian Crusher", "Ability_Warrior_Shockwave", "INV_Misc_QirajiCrystal_01"),
}

-- Cluster pays, x bet, by size 5, 6, 7, 8, 9, 10, 11+.
-- Hand of Anubis's paytable gives 5 and 11+; the sizes between are filled in.
G.Pays = {
  [H1] = { 1, 1.5, 2.5, 5, 10, 25, 60 },
  [H2] = { 0.5, 1, 2, 4, 8, 15, 40 },
  [H3] = { 0.5, 1, 2, 4, 8, 15, 40 },
  [H4] = { 0.3, 0.5, 1, 2, 4, 8, 20 },
  [H5] = { 0.3, 0.5, 1, 2, 4, 8, 20 },
}
for s = L1, L5 do G.Pays[s] = { 0.1, 0.2, 0.4, 0.8, 1.5, 4, 15 } end
function G.PayFor(s, n)
  if n < G.MIN_WIN then return 0 end
  return G.Pays[s][min(7, n - 4)] * G.Tune.payScale
end

G.FREE_SPINS = 10
G.ORB_CAP = 9999 -- display safety only; a win is capped at MAX_WIN anyway
G.ACTIVATE_SPINS = 3
G.SKULL_MULTS = { 2, 3, 4, 5, 10 }
G.JUDGE_ADD = { 1, 2, 3, 4, 5, 10, 15, 20, 25, 50, 100 }
G.RESPINS = 3

G.MODES = {
  base = { cost = 1, name = "Spin" },
  buy = { cost = 129, name = "Buy the Underworld", buy = 1 },
  buy2 = { cost = 200, name = "Buy Judgment", buy = 2 },
}
G.MODE_ORDER = { "base", "buy", "buy2" }
function G.CleanMode(m) return G.MODES[m] and m or "base" end
function G.BuyCost(m) return G.MODES[G.CleanMode(m)].cost end
G.BUY_COST = 129

-- Tuned with tools/sim_anubis.lua to Hand of Anubis (96.24%, high volatility, 10,000x).
G.Tune = {
  payScale = 1,
  w = { 0.6, 0.6, 0.8, 0.8, 1, 22, 24, 25, 26, 28 },
  red = 0.45, blue = 0.52, scat = 1.14,
  refillRed = 0.05, refillBlue = 0.05,               -- orbs dropping into a cascade
  fsw = { 0.6, 0.6, 0.8, 0.8, 1, 22, 24, 25, 26, 28 },
  fsRed = 0.45, fsBlue = 0.52, fsScat = 0, fsRefillRed = 0.05, fsRefillBlue = 0.05, skull = 0.35, green = 0.545,
  skullW = { 40, 25, 15, 12, 8 },
  -- Judgment: chance a free cell lands something, and what
  land = 0.0257,
  kindW = { skull = 60, eskull = 5, anubis = 10, eanubis = 1, ice = 5, crusher = 2 },
  addW = { 30, 22, 15, 10, 8, 6, 3, 2.5, 1.5, 0.6, 0.2 },
  mulW = { 40, 25, 15, 12, 8 },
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

local function drawCell(rng, st)
  local w = st.w
  local total = st.red + st.blue + st.scat + st.skull + st.green
  for i = 1, G.NPAY do total = total + w[i] end
  local x = rng() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  x = x - st.red if x < 0 then return RED end
  x = x - st.blue if x < 0 then return BLUE end
  x = x - st.scat if x < 0 then return SCAT end
  x = x - st.skull if x < 0 then return SKULL end
  return GREEN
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

local function isOrb(s) return s == RED or s == BLUE end

-- Clusters: { sym, n, cells, orbs = {{c,r}...}, mult, x } (orbs join any cluster).
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
function G.Clusters(g, om)
  local list = {}
  for s = 1, G.NPAY do
    local seen = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if g[c][r] == s and not seen[c * 10 + r] then
          local cells, orbs, stack = {}, {}, { { c, r } }
          seen[c * 10 + r] = true
          while #stack > 0 do
            local p = table.remove(stack)
            cells[#cells + 1] = p
            if isOrb(g[p[1]][p[2]]) then orbs[#orbs + 1] = p end
            for _, d in ipairs(DIRS) do
              local x, y = p[1] + d[1], p[2] + d[2]
              if x >= 1 and x <= G.COLS and y >= 1 and y <= G.ROWS and not seen[x * 10 + y]
                and (g[x][y] == s or isOrb(g[x][y])) then
                seen[x * 10 + y] = true
                stack[#stack + 1] = { x, y }
              end
            end
          end
          if #cells >= G.MIN_WIN then
            table.sort(cells, function(a, b) return a[1] * 10 + a[2] < b[1] * 10 + b[2] end)
            table.sort(orbs, function(a, b) return a[1] * 10 + a[2] < b[1] * 10 + b[2] end)
            local m = 1
            for _, o in ipairs(orbs) do m = m * ((om and om[o[1]][o[2]]) or 1) end
            list[#list + 1] = { sym = s, n = #cells, cells = cells, orbs = orbs, mult = m, x = G.PayFor(s, #cells) * m }
          end
        end
      end
    end
  end
  return list
end

---------------------------------------------------------------------------
-- One spin: drop and cascades. In the Underworld (fs) clusters feed the column
-- multipliers; skulls and green orbs act when the cascades end.
---------------------------------------------------------------------------

local function playSpin(rng, steps, st, fs)
  local g, om, ou = newGrid(), newGrid(), newGrid()
  -- there is one Red and one Blue Soul Orb: while one is on the screen, it can't land again
  local function fill(c, r, refill)
    local s = drawCell(rng, refill and st.refill or st)
    while (s == RED or s == BLUE) and count(g, s) > 0 do s = drawCell(rng, refill and st.refill or st) end
    g[c][r] = s
    om[c][r] = isOrb(s) and 1 or nil
    ou[c][r] = isOrb(s) and 0 or nil
  end
  for c = 1, G.COLS do for r = 1, G.ROWS do fill(c, r) end end
  steps[#steps + 1] = { type = "drop", grid = copyGrid(g), om = copyGrid(om) }
  local win = 0
  while true do
    local wins = G.Clusters(g, om)
    if #wins == 0 then break end
    local x, gone, removed, spent = 0, {}, {}, {}
    local grow = {}
    for k = 1, #wins do
      local w = wins[k]
      x = x + w.x
      for _, p in ipairs(w.cells) do
        local key = p[1] * 10 + p[2]
        if not isOrb(g[p[1]][p[2]]) and not gone[key] then gone[key] = true removed[#removed + 1] = p end
      end
      for _, o in ipairs(w.orbs) do
        local key = o[1] * 10 + o[2]
        grow[key] = (grow[key] or 0) + (g[o[1]][o[2]] == RED and w.n or 1)
      end
      if fs then
        for _, p in ipairs(w.cells) do fs.meters[p[1]] = min(fs.meters[p[1]] + 1, G.MAX_WIN_X) end
      end
    end
    -- orbs grow after paying
    local orbs = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        local add = grow[c * 10 + r]
        if add then
          om[c][r] = min(om[c][r] + add, G.ORB_CAP)
          orbs[#orbs + 1] = { c, r, om[c][r] }
        end
      end
    end
    win = win + x
    for c = 1, G.COLS do
      local keep, km, ku, nk = {}, {}, {}, 0
      for r = G.ROWS, 1, -1 do
        if not gone[c * 10 + r] then nk = nk + 1 keep[nk] = g[c][r] km[nk] = om[c][r] ku[nk] = ou[c][r] end
      end
      local d = G.ROWS
      for k = 1, nk do g[c][d] = keep[k] om[c][d] = km[k] ou[c][d] = ku[k] d = d - 1 end
      for r = d, 1, -1 do fill(c, r, true) end
    end
    steps[#steps + 1] = { type = "cascade", wins = wins, win = x, total = win, removed = removed, orbs = orbs, spent = spent,
      grid = copyGrid(g), om = copyGrid(om), meters = fs and { unpack(fs.meters) } or nil }
    if win >= G.MAX_WIN_X then break end
  end
  local mult, add = 1, 0
  if fs then
    local skulls, greens = {}, {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if g[c][r] == SKULL then
          local m = G.SKULL_MULTS[pick(rng, G.Tune.skullW)]
          fs.meters[c] = min(fs.meters[c] * m, G.MAX_WIN_X)
          skulls[#skulls + 1] = { c, r, m }
        elseif g[c][r] == GREEN and not fs.active[c] then
          fs.active[c] = true
          add = add + G.ACTIVATE_SPINS
          greens[#greens + 1] = { c, r }
        end
      end
    end
    local sum = 0
    for c = 1, G.COLS do if fs.active[c] then sum = sum + fs.meters[c] end end
    if sum > 1 then mult = sum end
    local lineWin = win
    if win > 0 and mult > 1 then win = win * mult end
    if #skulls > 0 or #greens > 0 or (lineWin > 0 and mult > 1) then
      steps[#steps + 1] = { type = "under", skulls = skulls, greens = greens, meters = { unpack(fs.meters) },
        active = { unpack(fs.active) }, mult = mult, before = lineWin, win = win, add = add }
    end
  end
  return win, count(g, SCAT), add
end

local function underworld(rng, steps, total)
  local T = G.Tune
  local st = { w = T.fsw, red = T.fsRed, blue = T.fsBlue, scat = T.fsScat, skull = T.skull, green = T.green }
  st.refill = setmetatable({ w = T.fsRefillW or T.fsw, red = T.fsRefillRed, blue = T.fsRefillBlue }, { __index = st })
  local fs = { meters = { 0, 0, 0, 0, 0 }, active = { false, false, false, false, false } }
  local left, played, sum = G.FREE_SPINS, 0, 0
  steps[#steps + 1] = { type = "fs_start", spins = left }
  while left > 0 and total + sum < G.MAX_WIN_X do
    left = left - 1
    played = played + 1
    steps[#steps + 1] = { type = "fs_spin", n = played, left = left }
    local win, _, add = playSpin(rng, steps, st, fs)
    left = left + add
    sum = sum + win
    steps[#steps + 1] = { type = "spin_end", win = win, add = add, left = left, total = total + sum, fs = true }
  end
  steps[#steps + 1] = { type = "fs_end", total = sum, spins = played }
  return sum
end

---------------------------------------------------------------------------
-- Judgment: the hold and win.
---------------------------------------------------------------------------

local JKINDS = { "skull", "eskull", "anubis", "eanubis", "ice", "crusher" }
function G.Judgment(rng)
  local T = G.Tune
  local meters = { 0, 0, 0, 0, 0 }
  local held = newGrid()          -- ice blocks / crushers stay: { kind, val }
  local spins, left = {}, G.RESPINS
  while left > 0 and #spins < 200 do
    left = left - 1
    local cells, nNew = {}, 0
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        if not held[c][r] and rng() < T.land then
          local w = {}
          for i, k in ipairs(JKINDS) do w[i] = T.kindW[k] end
          local kind = JKINDS[pick(rng, w)]
          local val
          if kind == "skull" or kind == "eskull" then val = G.JUDGE_ADD[pick(rng, T.addW)]
          elseif kind == "anubis" or kind == "eanubis" then val = G.SKULL_MULTS[pick(rng, T.mulW)]
          else val = 0 end
          cells[#cells + 1] = { c, r, kind, val }
          nNew = nNew + 1
        end
      end
    end
    -- order: skulls add, epic skulls add, anubis multiply, epic anubis multiply, ice banks, crushers smash
    local acts = {}
    for pass, want in ipairs({ "skull", "eskull", "anubis", "eanubis", "ice", "crusher" }) do
      for _, e in ipairs(cells) do
        if e[3] == want then
          if want == "skull" then meters[e[1]] = meters[e[1]] + e[4]
          elseif want == "eskull" then for c = 1, G.COLS do meters[c] = meters[c] + e[4] end
          elseif want == "anubis" then meters[e[1]] = meters[e[1]] * e[4]
          elseif want == "eanubis" then for c = 1, G.COLS do meters[c] = meters[c] * e[4] end
          elseif want == "ice" then
            e[4] = meters[e[1]]
            meters[e[1]] = 0
            held[e[1]][e[2]] = { kind = "ice", val = e[4] }
          else
            -- the crusher takes every ice block in its column
            local got = 0
            for r = 1, G.ROWS do
              local h = held[e[1]][r]
              if h and h.kind == "ice" then got = got + h.val held[e[1]][r] = nil end
            end
            e[4] = got
            held[e[1]][e[2]] = { kind = "crusher", val = got }
          end
          for c = 1, G.COLS do meters[c] = min(meters[c], G.MAX_WIN_X) end
          acts[#acts + 1] = e
        end
      end
    end
    if nNew > 0 then left = G.RESPINS end
    local hold = {}
    for c = 1, G.COLS do
      for r = 1, G.ROWS do
        local h = held[c][r]
        if h then hold[#hold + 1] = { c, r, h.kind, h.val } end
      end
    end
    spins[#spins + 1] = { cells = acts, meters = { unpack(meters) }, held = hold, left = left, landed = nNew }
  end
  local pay = 0
  for c = 1, G.COLS do pay = pay + meters[c] end
  for c = 1, G.COLS do for r = 1, G.ROWS do if held[c][r] then pay = pay + held[c][r].val end end end
  return min(pay, G.MAX_WIN_X), spins
end

---------------------------------------------------------------------------

function G.NewLevels() return {} end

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
    local st = { w = T.w, red = T.red, blue = T.blue, scat = T.scat, skull = 0, green = 0 }
    st.refill = setmetatable({ w = T.refillW or T.w, red = T.refillRed, blue = T.refillBlue }, { __index = st })
    local win, scats = playSpin(rng, steps, st, nil)
    bonus = scats >= 4 and 2 or scats == 3 and 1 or nil
    total = win
    steps[#steps + 1] = { type = "spin_end", win = win, scats = scats, trigger = bonus, total = total }
  end
  if bonus == 1 then
    total = total + underworld(rng, steps, total)
  elseif bonus == 2 then
    local pay, spins = G.Judgment(rng)
    steps[#steps + 1] = { type = "judgment", pay = pay, spins = spins }
    total = total + pay
  end
  local capped = false
  if total >= G.MAX_WIN_X then total, capped = G.MAX_WIN_X, true end
  steps[#steps + 1] = { type = "done", total = total, capped = capped }
  return { steps = steps, totalX = total, capped = capped, levels = {}, bought = M.buy and true or false, mode = mode }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
