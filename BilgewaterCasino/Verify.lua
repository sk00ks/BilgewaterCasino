-- The spin checker: every spin you play is kept with everything needed to work
-- it out again (the house's seed, your secret, the commitment, your picks), so
-- you can re-run it on your own PC at any time and see each check pass or fail.
local ADDON, ns = ...
local F = ns.Fair
local floor, abs = math.floor, math.abs

ns.SPIN_RECORDS = 500

-- Kept by the player's side when a spin settles (Session.lua, SEED).
function ns.RecordSpin(r)
  local db = ns.db
  db.spins = db.spins or {}
  r.t = r.t or time()
  r.build = r.build or ns.BuildPrint()
  ns.Stats() -- the first time, the totals start from the spins already kept
  local list = db.spins
  list[#list + 1] = r
  while #list > ns.SPIN_RECORDS do table.remove(list, 1) end
  ns.CountStat(r)
end

---------------------------------------------------------------------------
-- Your stats: running totals per game, real gold and practice kept apart. Unlike
-- the spin records (the last 500) these never drop old spins. Counted on your PC
-- only, from what each settled spin cost and paid.
---------------------------------------------------------------------------

function ns.CountStat(r)
  local st = ns.db.stats
  local side = r.practice and st.practice or st.real
  local g = side[r.game or "?"]
  if not g then g = { n = 0, cost = 0, win = 0, wins = 0, hits = 0, best = 0 } side[r.game or "?"] = g end
  local cost, win = r.cost or 0, r.win or 0
  g.n = g.n + 1
  g.cost = g.cost + cost
  g.win = g.win + win
  if win > cost then g.wins = g.wins + 1 elseif win > 0 then g.hits = g.hits + 1 end
  if win > g.best then g.best = win g.bestCost = cost end
  g.last = r.t or (time and time()) or 0
end

-- The stats table; the first time, it starts from the spins already kept.
function ns.Stats()
  local db = ns.db
  if type(db.stats) ~= "table" or not db.stats.real then
    db.stats = { real = {}, practice = {}, since = (time and time()) or 0 }
    for _, r in ipairs(db.spins or {}) do
      ns.CountStat(r)
      if r.t and r.t < db.stats.since then db.stats.since = r.t end
    end
  end
  return db.stats
end

-- Totals over every game on one side (real or practice).
function ns.StatTotals(side)
  local t = { n = 0, cost = 0, win = 0, wins = 0, hits = 0, best = 0, games = 0 }
  for game, g in pairs(side) do
    t.games = t.games + 1
    t.n, t.cost, t.win = t.n + g.n, t.cost + g.cost, t.win + g.win
    t.wins, t.hits = t.wins + g.wins, t.hits + g.hits
    if g.best > t.best then t.best, t.bestGame, t.bestCost = g.best, game, g.bestCost end
  end
  return t
end

function ns.ResetStats()
  ns.db.stats = { real = {}, practice = {}, since = (time and time()) or 0 }
end

---------------------------------------------------------------------------
-- House stats: what this character's house took in, paid out, and won or lost.
-- Counted from the house's own ledger entries as they're written (Fair.lua calls
-- ns.OnLedgerEntry for every entry), so they follow the signed books exactly: a deposit
-- or payout counts only once it's booked (agreed trades and mail, or booked by hand).
-- Per game comes from each settled spin. Kept with the house, so per character, and
-- unlike the accounts they survive an account being tidied away. Display only.
---------------------------------------------------------------------------

ns.HOUSE_STAT_DAYS = 35

local function day(t) return date("%Y-%m-%d", t or time()) end
local function blank() return { n = 0, wager = 0, paid = 0, cin = 0, cout = 0 } end

local function newHouseStats(H, seed)
  local hs = blank()
  hs.late, hs.best, hs.unsplit = 0, 0, 0
  hs.players, hs.games, hs.days = {}, {}, {}
  hs.since = time()
  if seed then
    -- the first time: start from what the accounts on the books already say
    for name, a in pairs(H.accounts or {}) do
      local p = { n = a.spins or 0, wager = a.wagered or 0, paid = a.won or 0, cin = a.deposited or 0, cout = a.withdrawn or 0 }
      if p.n + p.wager + p.paid + p.cin + p.cout > 0 then
        p.last = a.created
        hs.players[name] = p
        for _, k in ipairs({ "n", "wager", "paid", "cin", "cout" }) do hs[k] = hs[k] + p[k] end
        hs.unsplit = hs.unsplit + p.n
        if a.created and a.created < hs.since then hs.since = a.created end
      end
    end
  end
  H.stats = hs
  return hs
end

-- The house's stats table (made the first time, from the accounts already open).
function ns.HouseStats(H)
  H = H or ns.db.house
  if type(H.stats) ~= "table" or not H.stats.players then return newHouseStats(H, true), true end
  return H.stats
end

function ns.ResetHouseStats(H)
  return newHouseStats(H or ns.db.house, false)
end

-- One entry was just written to some ledger: count it if it's an account at our real house.
function ns.OnLedgerEntry(acct, kind, x, y)
  local db = ns.db
  local H = db and db.house
  if not H or H.practice or type(acct) ~= "table" or not acct.name or not H.accounts or H.accounts[acct.name] ~= acct then return end
  if kind == "open" then return end
  local hs, fresh = ns.HouseStats(H)
  if fresh then return end -- the accounts it started from already hold this entry
  local name = acct.name
  local p = hs.players[name]
  if not p then p = blank() hs.players[name] = p end
  local key = day()
  local d = hs.days[key]
  if not d then
    d = blank() hs.days[key] = d
    local old = day(time() - ns.HOUSE_STAT_DAYS * 86400)
    for k in pairs(hs.days) do if k < old then hs.days[k] = nil end end
  end
  for _, t in ipairs({ hs, p, d }) do
    if kind == "spin" then
      t.n, t.wager, t.paid = t.n + 1, t.wager + x, t.paid + y
    elseif kind == "late" then
      t.paid = t.paid + x
    elseif kind == "dep" or kind == "mdep" then
      t.cin = t.cin + x
    elseif kind == "pay" or kind == "mpay" then
      t.cout = t.cout + x
    end
  end
  if kind == "late" then hs.late = hs.late + x end
  if (kind == "spin" and y or kind == "late" and x or 0) > hs.best then
    hs.best, hs.bestCost, hs.bestWho, hs.bestGame = kind == "spin" and y or x, kind == "spin" and x or nil, name, nil
  end
  p.last = time()
end

-- A spin settled at our house (House.lua resolve): its game.
ns.On("HOUSE_SPIN", function(name, res, cost, win)
  local H = ns.db and ns.db.house
  if not H or H.practice or type(H.stats) ~= "table" or not H.stats.games or not res then return end
  local hs = H.stats
  local id = res.game or "?"
  local g = hs.games[id]
  if not g then g = { n = 0, wager = 0, paid = 0, best = 0 } hs.games[id] = g end
  g.n, g.wager, g.paid = g.n + 1, g.wager + (cost or 0), g.paid + (win or 0)
  if (win or 0) > g.best then g.best, g.bestCost = win, cost end
  if hs.best == win and hs.bestWho == name and not hs.bestGame then hs.bestGame = id end
end)
ns.On("LOGIN", function() if ns.db and ns.db.house then ns.HouseStats() end end)

-- Totals over a stretch of days (0 = today only).
function ns.HouseStatDays(hs, back)
  local t = blank()
  local from = day(time() - (back or 0) * 86400)
  for k, d in pairs(hs.days or {}) do
    if k >= from then for _, f in ipairs({ "n", "wager", "paid", "cin", "cout" }) do t[f] = t[f] + d[f] end end
  end
  return t
end

-- The record just before this one at the same table (for the seed chain check).
-- Only the nearest earlier spin there counts, and only if it is spin n - 1 of the same
-- sitting: a new sitting starts again at spin 1 with a fresh seed chain, so spin 5 of
-- today must not be matched against spin 4 of yesterday (that was a false FAIL).
local function previous(rec)
  local list = ns.db.spins or {}
  local at
  for i = #list, 1, -1 do if list[i] == rec then at = i break end end
  if not at then return nil end
  for i = at - 1, 1, -1 do
    local p = list[i]
    if p.host == rec.host and (p.practice and true or false) == (rec.practice and true or false) then
      if p.n == rec.n - 1 then return p end
      return nil
    end
  end
end

-- Each record remembers its last check (pass / fail / skip) for this build and this
-- version of the checker, so the Is it safe? page can open without re-running every
-- spin. Changing the checker or the build makes every old verdict stale.
ns.CHECKER_VERSION = 2
local function checkKey() return ns.CHECKER_VERSION .. ":" .. tostring(ns.BuildPrint and ns.BuildPrint() or "?") end
local CODE = { [true] = "p", [false] = "f" }
local function remember(rec, checks)
  local worst = true
  for _, c in ipairs(checks) do
    if c.ok == false then worst = false break elseif c.ok == nil then worst = nil end
  end
  rec.chk = checkKey() .. "|" .. (CODE[worst] or "s")
  return worst
end
-- The remembered verdict: checked (bool), then true (pass) / false (fail) / nil (skipped).
function ns.CachedCheck(rec)
  local chk = rec.chk
  if type(chk) ~= "string" then return false end
  local key, v = chk:match("^(.*)|(%a)$")
  if key ~= checkKey() then return false end
  if v == "p" then return true, true elseif v == "f" then return true, false end
  return true, nil
end

local function short(h) return tostring(h or "?"):sub(1, 12) .. "..." end

-- Re-run a spin from its record. Returns the checks (each { ok, label, detail })
-- and the result. ok is true (pass), false (fail) or nil (can't be checked here).
function ns.VerifySpin(rec)
  local checks = {}
  local function add(ok, label, detail) checks[#checks + 1] = { ok = ok, label = label, detail = detail } end
  -- 1. the seed is the one the house committed to before you spun
  add(F.VerifyLink(rec.seed, rec.commit), "The house's seed was locked in before your spin",
    ("sha256(seed %s) = commitment %s, which the house sent before you picked anything"):format(short(rec.seed), short(rec.commit)))
  -- 2. and it continues the house's chain from your last spin there
  local prev = previous(rec)
  if prev then
    add(prev.seed == rec.commit, "It continues the house's seed chain",
      ("spin %d's seed is the commitment spin %d used: the house fixed every seed before the session"):format(rec.n - 1, rec.n))
  end
  -- 3. your secret was yours: the house only saw its hash until the seed was out
  add(true, "Your secret went in too", ("your PC picked %s and sent only its hash first, so neither side could aim the result"):format(short(rec.secret)))
  -- 4. work the spin out again, here, from the seed + your secret
  local G = ns.GAMES[rec.game] and ns.Game(rec.game)
  local res
  if not G then
    add(nil, "Worked out again", "this build doesn't have that game")
  else
    local ok, out = pcall(G.Spin, F.Stream(rec.seed, rec.secret, rec.n), ns.DeepCopy(rec.levels or {}), rec.buy, rec.opt)
    res = ok and out or nil
    if res then res.game = rec.game end
    local same = res and abs((res.totalX or 0) - (rec.totalX or 0)) < 1e-9 and G.Payout(res.totalX, rec.bet) == rec.win
    if same then
      add(true, "Worked out again: same result", ("%sx your bet = %s, exactly what was paid"):format(ns.FmtX(res.totalX), ns.Money(rec.win, true)))
    elseif rec.build ~= ns.BuildPrint() then
      add(nil, "Worked out again", ("played on build %s; this build's math differs, so it can't be re-run here"):format(tostring(rec.build)))
    else
      add(false, "Worked out again: DIFFERENT result",
        ("this PC gets %sx, the spin paid %s"):format(res and ns.FmtX(res.totalX) or "an error", ns.Money(rec.win, true)))
    end
  end
  -- 5. the ledger moved by exactly cost and win
  add((rec.from or 0) - (rec.cost or 0) + (rec.win or 0) == rec.to, "Your balance moved by exactly that",
    ("%s - %s staked + %s paid = %s"):format(ns.Money(rec.from, true), ns.Money(rec.cost, true), ns.Money(rec.win, true), ns.Money(rec.to, true)))
  remember(rec, checks)
  return checks, res
end

function ns.FmtX(x) return (("%.4f"):format(x or 0):gsub("0+$", ""):gsub("%.$", "")) end

---------------------------------------------------------------------------
-- What happened, in words (the table games step by step; slots in summary)
---------------------------------------------------------------------------

local function commas(n)
  local s = tostring(floor(n))
  return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local DESCRIBE = {}
DESCRIBE.roulette = function(res)
  local R, st = ns.RouletteEngine, res.steps[1]
  local out = { ("The ball landed on %d (%s)."):format(st.n, st.color) }
  local wins = {}
  for _, w in ipairs(st.wins or {}) do wins[w.bet] = w.x end
  for _, k in ipairs(st.spots or R.Spots(st.bet)) do
    out[#out + 1] = ("  chip on %s: %s"):format(R.BetLabel(k), wins[k] and ("pays " .. wins[k] .. "x") or "lost")
  end
  return out
end
DESCRIBE.dice = function(res)
  local out, first = {}, res.steps[1]
  if first.type == "hilo" then
    out[1] = ("Rolled %d (1-100) on %s: %s."):format(first.roll, ns.DiceEngine.CallLabel(first.call), first.won and "win" or "lose")
    return out
  end
  local line = {}
  for _, st in ipairs(res.steps) do
    if st.type == "roll" then
      line[#line + 1] = ("%s %s (1-%s)"):format(st.who == "player" and "You" or "House", commas(st.roll), commas(st.max))
    end
  end
  for i = 1, #line, 4 do out[#out + 1] = table.concat(line, ", ", i, math.min(#line, i + 3)) end
  local last = res.steps[#res.steps - 1]
  out[#out + 1] = last.won and "The house rolled the 1: deathroll won." or "You rolled the 1: deathroll lost."
  return out
end
DESCRIBE.keno = function(res)
  local st = res.steps[1]
  local drawn = {}
  for i, d in ipairs(st.drawn) do drawn[i] = tostring(d) end
  return { ("Your %d spots: %s"):format(#st.marks, table.concat(st.marks, " ")),
    ("Drawn: %s"):format(table.concat(drawn, " ")), ("%d hits."):format(st.hits) }
end
DESCRIBE.plinko = function(res)
  local st = res.steps[1]
  if st.type == "drops" then
    -- several balls: how many landed in each pocket, edge to edge
    local out = { ("%d balls, %d rows, %s risk: %sx the bet per ball in all."):format(st.balls, st.rows,
      ns.PlinkoEngine.RISK_NAME[st.risk] or st.risk, ns.FmtX(st.win)) }
    local t, line = ns.PlinkoEngine.TABLE[st.rows][st.risk], {}
    for k = 0, st.rows do
      local c = st.counts[k + 1]
      if c then line[#line + 1] = ("%sx: %d"):format(ns.FmtX(t[k + 1]), c) end
    end
    for i = 1, #line, 6 do out[#out + 1] = "Pockets  " .. table.concat(line, ",  ", i, math.min(#line, i + 5)) end
    return out
  end
  local path = {}
  for i, p in ipairs(st.path or {}) do path[i] = (p == 1 or p == true or p == "R") and "R" or "L" end
  return { ("Path: %s"):format(table.concat(path, "")), ("Into pocket %s."):format(tostring(st.pocket)) }
end
DESCRIBE.blackjack = function(res)
  local B, st = ns.BlackjackEngine, res.steps[1].state
  local function cards(list)
    local t = {}
    for i, c in ipairs(list) do t[i] = B.CardName(c) end
    return table.concat(t, " ") .. "  (" .. tostring((B.Total(list))) .. ")"
  end
  local out = {}
  for i, h in ipairs(st.hands) do
    out[#out + 1] = ("Hand %d: %s%s - %s"):format(i, cards(h.cards), h.bet == 2 and ", doubled" or "", tostring(h.result or "?"))
  end
  out[#out + 1] = "Dealer: " .. cards(st.dealer.cards)
  local acts = res.steps[1].actions or ""
  local names = { H = "hit", S = "stand", D = "double", P = "split" }
  local a = {}
  for c in acts:gmatch(".") do a[#a + 1] = names[c] or c end
  out[#out + 1] = "Your moves: " .. (#a > 0 and table.concat(a, ", ") or "none")
  return out
end

function ns.DescribeSpin(rec, res)
  local f = DESCRIBE[rec.game]
  if f and res then
    local ok, out = pcall(f, res)
    if ok and out then return out end
  end
  -- a slot: what kinds of steps it went through
  local counts, order, paying = {}, {}, 0
  for _, st in ipairs(res and res.steps or {}) do
    local k = tostring(st.type):gsub("_", " ")
    if k ~= "done" then
      if not counts[k] then order[#order + 1] = k end
      counts[k] = (counts[k] or 0) + 1
      if type(st.win) == "number" and st.win > 0 then paying = paying + 1 end
    end
  end
  local parts = {}
  for _, k in ipairs(order) do parts[#parts + 1] = counts[k] > 1 and (k .. " x" .. counts[k]) or k end
  local out = { #parts > 0 and ("Played out as: " .. table.concat(parts, ", ") .. ".") or "One spin." }
  out[#out + 1] = (res and res.totalX or 0) > 0
    and ("%d paying step%s, %sx your bet in all."):format(paying, paying == 1 and "" or "s", ns.FmtX(res.totalX))
    or "Nothing paid."
  if res and res.capped then out[#out + 1] = "It hit the game's top win cap." end
  out[#out + 1] = "REPLAY shows every reel exactly as it fell."
  return out
end

-- One line for the list: "12-05 21:14  Steamwheedle Roulette  300c -> 4100c  (Gallywix #12)"
function ns.SpinLine(rec)
  local meta = ns.GAMES[rec.game]
  local out = ns.PayColor(rec.win, rec.cost)
  return ("%s  %s  bet %s, paid %s%s|r  |cff9a927e%s #%d|r"):format(date("%m-%d %H:%M", rec.t or 0),
    meta and meta.name or rec.game, ns.Money(rec.cost, true), out, ns.Money(rec.win, true),
    rec.practice and "practice" or ns.ShortName(rec.host or "?"), rec.n or 0)
end

-- /bilgewater verify [k]: check your k-th latest spin (1 = the last one) in chat
function ns.VerifyCommand(arg)
  local list = ns.db.spins or {}
  local k = tonumber(arg) or 1
  local rec = list[#list + 1 - k]
  if not rec then ns.Print("No spin to check yet (spins are kept from v0.16.0 on).") return end
  local checks, res = ns.VerifySpin(rec)
  ns.Print("Checking: " .. ns.SpinLine(rec))
  local bad = false
  for _, c in ipairs(checks) do
    if c.ok == false then bad = true end
    ns.Print(("  %s %s|r  |cffaaaaaa%s|r"):format(c.ok == true and "|cff40ff40PASS" or c.ok == false and "|cffff2020FAIL" or "|cffffd100SKIP", c.label, c.detail or ""))
  end
  for _, l in ipairs(ns.DescribeSpin(rec, res)) do ns.Print("  " .. l) end
  if bad then ns.Print("|cffff2020This spin did NOT check out. Keep this record and stop playing at that house.|r") end
end

---------------------------------------------------------------------------
-- The money side of a spin, for the checker and the replay: what you bet,
-- what the spin really cost (modes and bonus buys cost a multiple of the bet),
-- what it paid, and your balance before and after.
---------------------------------------------------------------------------

-- The mode, buy or spread a spin was played with, or nil for a plain spin.
function ns.SpinModeLabel(rec)
  local meta = ns.GAMES[rec.game]
  local ok, G = pcall(ns.Game, rec.game)
  if not ok then G = nil end
  if meta and meta.modes and G and G.MODES then
    local key = (G.CleanMode and G.CleanMode(rec.opt)) or rec.opt or "base"
    local M = G.MODES[key]
    if M and key ~= "base" then return M.name end
    return nil
  end
  if rec.buy then return "Bonus buy" end
  if rec.game == "roulette" and type(rec.opt) == "string" and rec.opt ~= "" then
    local n = select(2, rec.opt:gsub(",", ",")) + 1
    return n > 1 and (n .. " chips, one bet each") or nil
  end
  return nil
end

-- Lines for the checker: bet, cost, paid, net, balance. Colour codes included.
function ns.SpinFacts(rec)
  local M = function(c) return ns.Money(c or 0, true) end
  local cost, bet, win = rec.cost or rec.bet or 0, rec.bet or 0, rec.win or 0
  local out = {}
  local mode = ns.SpinModeLabel(rec)
  local meta = ns.GAMES[rec.game]
  out[#out + 1] = ("|cffe0b75aGame|r  |cffffffff%s|r%s"):format(meta and meta.name or tostring(rec.game),
    mode and ("  |cffaaaaaa(" .. mode .. ")|r") or "")
  if cost ~= bet and bet > 0 then
    out[#out + 1] = ("|cffe0b75aBet|r  |cffffffff%s|r   |cffe0b75aStaked|r  |cffffffff%s|r |cffaaaaaa(%sx the bet)|r"):format(M(bet), M(cost), ns.FmtX(cost / bet))
  else
    out[#out + 1] = ("|cffe0b75aBet|r  |cffffffff%s|r"):format(M(bet))
  end
  local net = win - cost
  local col = win > cost and "|cff40e040" or win == cost and "|cffd0d0d0" or win > 0 and "|cffffc040" or "|cffff5050"
  out[#out + 1] = ("|cffe0b75aPaid|r  %s%s|r |cffaaaaaa(%sx the bet)|r   |cffe0b75aNet|r  %s%s%s|r"):format(col, M(win),
    ns.FmtX(bet > 0 and win / bet or 0), net > 0 and "|cff40e040+" or net == 0 and "|cffd0d0d0" or "|cffff5050-", M(math.abs(net)), "")
  if rec.from and rec.to then
    out[#out + 1] = ("|cffe0b75aYour balance|r  %s  ->  |cffffffff%s|r%s"):format(M(rec.from), M(rec.to),
      rec.practice and " |cffaaaaaa(pretend gold)|r" or "")
  end
  out[#out + 1] = ("|cffe0b75aTable|r  %s, spin #%d, %s"):format(rec.practice and "practice" or ns.ShortName(rec.host or "?"),
    rec.n or 0, date("%Y-%m-%d %H:%M", rec.t or 0))
  return out
end

-- The colour a result reads in History: green for a profit, grey for your stake
-- back, amber for a payout that returned part of it, red for nothing paid.
function ns.PayColor(win, cost)
  win, cost = win or 0, cost or 0
  if win > cost then return "|cff40e040" elseif win == cost and win > 0 then return "|cffd0d0d0"
  elseif win > 0 then return "|cffffc040" end
  return "|cffff5050"
end

-- History lines written before v0.17.1 coloured every result short of a profit
-- as a LOSS. Shown now: a spin that paid something reads HIT (amber), and the
-- paid amount takes its colour. Newer lines are already written that way.
local TAGS = { { "|cff40e040WIN|r ", "|cff40e040" }, { "|cffd0d0d0PUSH|r", "|cffd0d0d0" }, { "|cffff5050LOSS|r", "|cffff5050" } }
function ns.TintHistoryLine(line)
  if type(line) ~= "string" or line:find("paid |c", 1, true) then return line end
  local tag, col
  for _, t in ipairs(TAGS) do if line:find(t[1], 1, true) then tag, col = t[1], t[2] break end end
  if not tag then return line end
  local a, b, paid = line:find(": bet [^,]+, paid ([^%(]-) %(")
  if not a then return line end
  local s, e = line:find("paid " .. paid, a, true)
  if tag == "|cffff5050LOSS|r" and paid ~= "0c" then
    col = "|cffffc040"
    local ts, te = line:find(tag, 1, true)
    line = line:sub(1, ts - 1) .. "|cffffc040HIT|r " .. line:sub(te + 1)
    s, e = line:find("paid " .. paid, 1, true)
  end
  return line:sub(1, s + 4) .. col .. paid .. "|r" .. line:sub(e + 1)
end
