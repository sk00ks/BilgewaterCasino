-- Busy-house rehearsal: a pretend house inside this client with 4 to 40 bot seats
-- spinning against it, to watch max bets, the gold held back for spins in flight
-- and both sides' checks under load before real friends fill a table.
--
-- The house side is the real house code (House.lua's handlers on a practice house),
-- so every SPIN, SEED, REV, SYNC, LIM and refusal goes through what a real table
-- runs. Each bot is a small player client: it commits a secret, checks the house's
-- seed against its commitment, works the spin out itself and compares its balance
-- with the house's. Messages to and from bots never leave this client (they loop
-- through a local queue like the practice table's), no gold moves, and the real
-- house (ns.db.house) and your seat are never touched.
--
-- The idea of a bot simulator comes from Gamble Mate (MIT, Copyright (c) 2026
-- Gamble Mate Contributors); none of its code is used.
local ADDON, ns = ...
local F = ns.Fair
local sha256 = ns.sha256
local floor, min, max, random = math.floor, math.min, math.max, math.random

local Sim = { MIN_BOTS = 4, MAX_BOTS = 40 }
ns.Sim = Sim

local NAMES = { "Grizzle", "Fizzbolt", "Noggle", "Sprocket", "Zazzle", "Kibble", "Wizzle", "Blix", "Gazlo", "Tinka",
  "Rivet", "Boggs", "Sparkle", "Fuse", "Nixxa", "Cogsworth", "Pinch", "Widget", "Dazzle", "Gimble" }
-- Names no real character can have (a space and brackets), so a bot can't be mistaken for a player.
local function botName(i) return ("%s %02d (bot)"):format(NAMES[(i - 1) % #NAMES + 1], i) end

local function split(msg) return { strsplit("|", msg) } end

---------------------------------------------------------------------------
-- The local wire: house -> bot and bot -> house, each message a moment later
---------------------------------------------------------------------------
local queue = {}
local function deliver(fn, delay)
  C_Timer.After(delay or (0.05 + random() * 0.15), fn)
end

-- Messages the house code sends to a bot name are caught here instead of whispered.
local realSend = ns.Send
function ns.Send(target, ...)
  local run = Sim.run
  local b = run and run.bots[target]
  if b then
    local args = split(table.concat({ ... }, "|"))
    deliver(function() if Sim.run == run then Sim.BotReceive(run, b, args) end end)
    return
  end
  return realSend(target, ...)
end

local function toHouse(run, b, ...)
  local args = split(table.concat({ ... }, "|"))
  deliver(function()
    if Sim.run ~= run then return end
    local p = b.pending
    if args[1] == "SPIN" and p and p.probe and p.n == tonumber(args[2]) then
      -- a probe for more than the limit: is it over what the house allows at the moment
      -- it reads it? (the same sum HH.SPIN checks; the limit moves as other spins settle)
      local a = run.H.accounts[b.name]
      p.over = a and p.bet > ns.MaxBetFor(p.game, p.opt, ns.HouseMaxBet(run.H, a, p.game)) or false
      if p.over then run.st.overTried = run.st.overTried + 1 end
    end
    ns.DeliverHouse(run.H, b.name, args)
  end)
end

---------------------------------------------------------------------------
-- What the run measures
---------------------------------------------------------------------------
local function newStats()
  return { spins = 0, wagered = 0, won = 0, biggestWin = 0, biggestX = 0, biggestBet = 0,
    seedOK = 0, seedBad = 0, balOK = 0, balBad = 0, lost = 0, refused = 0, reasons = {},
    overTried = 0, overTaken = 0, uncovered = 0, maxHeld = 0, deposits = 0, cashouts = 0, joins = 0, leaves = 0,
    fair = {} }
end

-- Every spin in flight holds back its top win (the same sum as House.lua's reserve).
function Sim.Held(H)
  local t = 0
  for _, a in pairs(H.accounts) do
    if a.pending then t = t + ns.SpinTopX(a.pending.game, a.pending.opt) * a.pending.bet end
    if a.seated and a.unrevealed then
      for _, u in pairs(a.unrevealed) do if ns.IsGame(u.game) then t = t + ns.SpinTopX(u.game, u.opt) * (u.bet or 0) end end
    end
  end
  return t
end

-- The promise the max bets make: if every spin in flight hit its top win at once,
-- the house could still pay everyone. Checked after every spin the house takes.
local function checkCover(run)
  local H = run.H
  local held = Sim.Held(H)
  run.st.maxHeld = max(run.st.maxHeld, held)
  if H.fakeMoney < ns.HouseOwed(H) + held then
    run.st.uncovered = run.st.uncovered + 1
    if run.st.uncovered <= 3 then
      ns.Log("Rehearsal: the house could not cover every spin in flight (holds %s, owes %s, in flight up to %s).",
        ns.Money(H.fakeMoney, true), ns.Money(ns.HouseOwed(H), true), ns.Money(held, true))
    end
  end
end

---------------------------------------------------------------------------
-- A bot: a minimal player client
---------------------------------------------------------------------------
local BH = {} -- messages from the house to a bot

function BH.ACC(run, b, head, maxBet, balance, nonce, cap, lh, lc, risk)
  b.lastHash, b.cap = head, tonumber(cap) or 0
  b.balance, b.nonce = tonumber(balance) or 0, tonumber(nonce) or 0
  ns.SetSeatLimits(b, maxBet, risk)
  b.seated, b.pending = true, nil
end

function BH.SEED(run, b, n, seed, maxBet, risk)
  n = tonumber(n)
  local p = b.pending
  if not p or p.n ~= n or p.seed then return end
  local st = run.st
  if not F.VerifyLink(seed, p.commit) then
    st.seedBad = st.seedBad + 1
    st.fair[#st.fair + 1] = ("%s spin %d: seed doesn't match the commitment"):format(b.name, n)
  else
    st.seedOK = st.seedOK + 1
  end
  b.lastHash, p.seed = seed, seed
  toHouse(run, b, "REV", n, p.secret)
  local G = ns.Game(p.game)
  local key = ns.LevelsKey(G.ID, p.bet)
  local res = G.Spin(F.Stream(seed, p.secret, n), ns.LevelsFor(b, p.bet, G.ID), p.buy, p.opt)
  local win = G.Payout(res.totalX, p.bet)
  b.levels[key] = res.levels
  p.expect, p.win = b.balance - p.cost + win, win
  ns.SetSeatLimits(b, maxBet, risk)
  checkCover(run)
end

function BH.SYNC(run, b, n, balance, maxBet, lh, lc, lost, risk)
  n, balance = tonumber(n), tonumber(balance)
  local p = b.pending
  ns.SetSeatLimits(b, maxBet, risk)
  if not p or p.n ~= n then
    b.balance, b.nonce = balance or b.balance, n or b.nonce
    return
  end
  local st = run.st
  if lost == "lost" then
    st.lost = st.lost + 1
  elseif p.expect and balance == p.expect then
    st.balOK = st.balOK + 1
  else
    st.balBad = st.balBad + 1
    st.fair[#st.fair + 1] = ("%s spin %d: house says %s, bot worked out %s"):format(b.name, n,
      ns.Money(balance or 0, true), ns.Money(p.expect or 0, true))
  end
  st.spins, st.wagered, st.won = st.spins + 1, st.wagered + p.cost, st.won + (p.win or 0)
  if p.over then st.overTaken = st.overTaken + 1 end
  if (p.win or 0) > st.biggestWin then st.biggestWin, st.biggestX = p.win, (p.win or 0) / p.bet end
  st.biggestBet = max(st.biggestBet, p.bet)
  b.balance, b.nonce, b.pending = balance, n, nil
end

function BH.REJ(run, b, n, why)
  local p = b.pending
  if not p or p.n ~= tonumber(n) then return end
  local st = run.st
  st.refused = st.refused + 1
  why = why or "?"
  st.reasons[why] = (st.reasons[why] or 0) + 1
  b.pending = nil
end

function BH.LIM(run, b, maxBet, cap, risk)
  b.cap = tonumber(cap) or b.cap
  ns.SetSeatLimits(b, maxBet, risk)
end

function BH.CHAIN(run, b, head) if not b.pending and head and #head == 64 then b.lastHash = head end end
function BH.DEC(run, b) b.seated = false end
function BH.KICK(run, b) b.seated = false end
function BH.BAL(run, b, balance) b.balance = tonumber(balance) or b.balance end

function Sim.BotReceive(run, b, args)
  local h = BH[args[1]]
  if h then h(run, b, args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9]) end
end

-- Games a bot plays: every machine except dealt hands (they need moves).
local function botGames()
  local list = {}
  for _, id in ipairs(ns.GAME_ORDER) do
    local meta = ns.GAMES[id]
    if meta and not meta.dealt then list[#list + 1] = id end
  end
  return list
end

-- A pretend deposit, booked on the house's books like the practice table's.
local function deposit(run, b, copper)
  local H = run.H
  local a = H.accounts[b.name]
  if not a then return end
  H.fakeMoney = H.fakeMoney + copper
  a.balance = a.balance + copper
  a.deposited = (a.deposited or 0) + copper
  F.LedgerAppend(a, "dep", 0, copper, 0)
  b.balance = b.balance + copper
  run.st.deposits = run.st.deposits + copper
end

-- Cash out and stand up: the house pays the pretend gold back and frees the seat.
local function leave(run, b)
  local H = run.H
  local a = H.accounts[b.name]
  if a and a.balance > 0 then
    F.LedgerAppend(a, "pay", 0, a.balance, 0)
    H.fakeMoney = H.fakeMoney - a.balance
    run.st.cashouts = run.st.cashouts + a.balance
    a.balance = 0
  end
  b.balance, b.seated, b.gone = 0, false, true
  run.st.leaves = run.st.leaves + 1
  toHouse(run, b, "LEAVE")
end

local function newBot(run)
  run.made = run.made + 1
  local b = { name = botName(run.made), balance = 0, nonce = 0, levels = {}, maxBet = 0, cap = 0,
    -- a third of the bots always bet the most they may: they lean on the max-bet sums
    greedy = random() < 0.34 }
  run.bots[b.name] = b
  run.order[#run.order + 1] = b
  run.st.joins = run.st.joins + 1
  toHouse(run, b, "INV", ns.PROTOCOL, 0)
  return b
end

-- One bot's turn: top up, leave, or spin.
local function botTurn(run, b)
  if b.gone or b.pending or not b.seated then return end
  local H = run.H
  if b.balance == 0 and not b.funded then
    b.funded = true
    return deposit(run, b, (random(5, 50) * 10) * run.unit)
  end
  local games = run.games
  local game = games[random(#games)]
  local bets = ns.AllowedBets(b, game, "")
  if #bets == 0 then
    -- broke at this house (or it can't cover even the smallest stake for this game)
    if b.balance < ns.BET_LADDER[1] * 10 then
      if random() < 0.5 then return deposit(run, b, random(5, 30) * 10 * run.unit) end
      return leave(run, b)
    end
    return
  end
  local bet = b.greedy and bets[#bets] or bets[random(#bets)]
  local over = false
  -- now and then, ask for one step above the limit: the house must turn it down
  if random() < 0.03 then
    local ladder = ns.BET_LADDER
    for i = 1, #ladder do if ladder[i] == bets[#bets] and ladder[i + 1] then bet, over = ladder[i + 1], true break end end
  end
  local meta = ns.GAMES[game]
  local G = ns.Game(game)
  local buy = not over and not meta.modes and (G.BuyCost or G.BUY_COST) and random() < 0.05 or false
  local opt = ns.CleanOpt(game, "")
  local cost = ns.SpinCost(game, bet, buy, opt, ns.LevelsFor(b, bet, game))
  if not cost or cost > b.balance then buy = false cost = ns.SpinCost(game, bet, false, opt, ns.LevelsFor(b, bet, game)) end
  if not cost or cost > b.balance then return end
  local secret = F.NewSecret()
  b.pending = { n = b.nonce + 1, bet = bet, secret = secret, hashE = sha256(secret), game = game, buy = buy,
    opt = opt, cost = cost, commit = b.lastHash, probe = over, at = GetTime() }
  toHouse(run, b, "SPIN", b.pending.n, bet, b.pending.hashE, game, buy and 1 or 0, opt)
end

---------------------------------------------------------------------------
-- Running it
---------------------------------------------------------------------------
-- opts: bots (4-40), bank (gold), rate (spins a second over the whole table), cap (max-bet copper, 0 = auto)
function Sim.Start(opts)
  opts = opts or {}
  if Sim.run then Sim.Stop() end
  local n = max(Sim.MIN_BOTS, min(Sim.MAX_BOTS, floor(tonumber(opts.bots) or 8)))
  local H = ns.NewPracticeHouse(floor((tonumber(opts.bank) or 20000) * 10000))
  H.seats, H.maxBetCap, H.rehearsal = n, tonumber(opts.cap) or 0, true
  local run = { H = H, bots = {}, order = {}, made = 0, size = n, rate = max(1, tonumber(opts.rate) or 10),
    unit = tonumber(opts.unit) or 10000, st = newStats(), started = GetTime(), startMoney = H.fakeMoney,
    games = botGames(), credit = 0 }
  Sim.run = run
  for _ = 1, n do newBot(run) end
  local function tick()
    if Sim.run ~= run then return end
    if not run.paused then
      -- keep the table full: a bot that left is replaced by a new one
      local seated = 0
      for _, b in ipairs(run.order) do if not b.gone then seated = seated + 1 end end
      for _ = seated + 1, run.size do newBot(run) end
      -- spend this tick's share of the spin rate on bots chosen at random
      run.credit = min(run.credit + run.rate * 0.1, run.rate)
      local live = {}
      for _, b in ipairs(run.order) do if not b.gone and b.seated and not b.pending then live[#live + 1] = b end end
      while run.credit >= 1 and #live > 0 do
        local i = random(#live)
        botTurn(run, live[i])
        table.remove(live, i)
        run.credit = run.credit - 1
      end
      -- forget bots that left long ago (keeps 40-seat runs small)
      if #run.order > run.size * 3 then
        local keep = {}
        for _, b in ipairs(run.order) do if not b.gone then keep[#keep + 1] = b else run.bots[b.name] = nil end end
        run.order = keep
      end
    end
    checkCover(run)
    C_Timer.After(0.1, tick)
  end
  C_Timer.After(0.1, tick)
  ns.Print("Rehearsal started: %d bot seats at a pretend house with %s. Nothing is sent to anyone and no gold moves.", n, ns.Money(H.fakeMoney))
  return run
end

function Sim.Stop()
  local run = Sim.run
  if not run then return end
  Sim.run = nil
  ns.Print("Rehearsal stopped. %s", Sim.Summary(run))
  return run
end

function Sim.SetSize(n) local run = Sim.run if run then run.size = max(Sim.MIN_BOTS, min(Sim.MAX_BOTS, n)) run.H.seats = run.size end end
function Sim.SetRate(r) local run = Sim.run if run then run.rate = max(1, min(60, r)) end end

-- The house's numbers right now.
function Sim.HouseNow(run)
  local H = run.H
  local seated = ns.HouseSeated(H)
  return { gold = H.fakeMoney, owed = ns.HouseOwed(H), riskable = ns.HouseRiskable(H), held = Sim.Held(H),
    seated = seated, seatRisk = ns.HouseSeatRisk(H, { seated = seated > 0 }),
    net = run.st.wagered - run.st.won }
end

-- One line for chat and the log.
function Sim.Summary(run)
  local st = run.st
  local problems = st.seedBad + st.balBad + st.uncovered + st.overTaken
  return ("%d spins, house net %s, biggest win %s (%.0fx). Checks: %d seeds and %d balances matched, %s."):format(
    st.spins, ns.Money(st.wagered - st.won, true), ns.Money(st.biggestWin, true), st.biggestX, st.seedOK, st.balOK,
    problems == 0 and "no problems" or ("|cffff4040%d PROBLEMS|r (see the rehearsal window)"):format(problems))
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local win
local function fs(parent, size, font)
  local t = parent:CreateFontString(nil, "OVERLAY")
  t:SetFont(font or "Fonts\\FRIZQT__.TTF", size or 11, "")
  t:SetJustifyH("LEFT")
  return t
end
local function button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 90, 22)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local SIZES = { 4, 8, 12, 16, 20, 30, 40 }
local BANKS = { 1000, 5000, 20000, 100000 }

local function build()
  local f = CreateFrame("Frame", "GallywixEmporiumRehearsal", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(420, 360)
  f:SetPoint("CENTER", 300, 0)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if not f.SetBackdrop and Mixin then Mixin(f, BackdropTemplateMixin) end
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 24, tile = true, tileSize = 32,
      insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
  end
  if UISpecialFrames then tinsert(UISpecialFrames, "GallywixEmporiumRehearsal") end
  local title = fs(f, 17, "Fonts\\MORPHEUS.TTF")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cfff2c14eBusy house rehearsal|r")
  local sub = fs(f, 10)
  sub:SetPoint("TOP", 0, -36)
  sub:SetText("|cffaaaaaaBots at a pretend house in your client. No gold moves, nothing is sent.|r")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  f.sizeI, f.bankI, f.rate = 2, 3, 10
  local function label(key, x, y, get, choices, fmt, onSet)
    local l = fs(f, 11)
    l:SetPoint("TOPLEFT", x, y)
    local v = fs(f, 11)
    v:SetPoint("TOPLEFT", x + 100, y)
    local minus = button(f, "-", 22, function() f[key] = max(1, f[key] - 1) if onSet then onSet() end f.Refresh() end)
    minus:SetPoint("TOPLEFT", x + 150, y + 4)
    local plus = button(f, "+", 22, function() f[key] = min(#choices, f[key] + 1) if onSet then onSet() end f.Refresh() end)
    plus:SetPoint("TOPLEFT", x + 174, y + 4)
    return function() l:SetText(get) v:SetText(fmt(choices[f[key]])) end
  end
  local RATES = { 2, 5, 10, 20, 40 }
  f.rateI = 3
  local showSize = label("sizeI", 20, -62, "Bot seats", SIZES, function(n) return tostring(n) end, function() Sim.SetSize(SIZES[f.sizeI]) end)
  local showBank = label("bankI", 20, -86, "House gold", BANKS, function(g) return ns.ShortGold and ns.ShortGold(g * 10000) or (g .. "g") end)
  local showRate = label("rateI", 20, -110, "Spins/sec", RATES, function(r) return tostring(r) end, function() Sim.SetRate(RATES[f.rateI]) end)

  f.go = button(f, "START", 90, function()
    if Sim.run then Sim.Stop() else Sim.Start({ bots = SIZES[f.sizeI], bank = BANKS[f.bankI], rate = RATES[f.rateI] }) end
    f.Refresh()
  end)
  f.go:SetPoint("TOPRIGHT", -20, -60)
  f.pause = button(f, "PAUSE", 90, function() if Sim.run then Sim.run.paused = not Sim.run.paused end f.Refresh() end)
  f.pause:SetPoint("TOPRIGHT", -20, -86)

  f.body = fs(f, 11, "Fonts\\ARIALN.TTF")
  f.body:SetPoint("TOPLEFT", 20, -140)
  f.body:SetWidth(380)
  f.body:SetSpacing(2)

  function f.Refresh()
    showSize() showBank() showRate()
    local run = Sim.run
    f.go:SetText(run and "STOP" or "START")
    f.pause:SetEnabled(run and true or false)
    f.pause:SetText(run and run.paused and "RESUME" or "PAUSE")
    run = run or f.last
    if not run then
      f.body:SetText("|cffccccccPress START. A third of the bots always bet their max, a few ask for more than the house allows, and bots that go broke leave and are replaced.|r")
      return
    end
    f.last = run
    local st, h = run.st, Sim.HouseNow(run)
    local secs = max(1, GetTime() - run.started)
    local reasons = {}
    for why, k in pairs(st.reasons) do reasons[#reasons + 1] = { why, k } end
    table.sort(reasons, function(a, b) return a[2] > b[2] end)
    local rlines = {}
    for i = 1, min(3, #reasons) do rlines[#rlines + 1] = ("    %d x %s"):format(reasons[i][2], reasons[i][1]) end
    local function okbad(okN, badN, what)
      return badN == 0 and ("|cff80ff80%d %s ok|r"):format(okN, what) or ("|cffff4040%d %s FAILED|r (%d ok)"):format(badN, what, okN)
    end
    local lines = {
      ("|cffffd100Table|r  %d seated of %d   %d joined, %d left   %d spins (%.1f/s)"):format(h.seated, run.size, st.joins, st.leaves, st.spins, st.spins / secs),
      ("|cffffd100House|r  holds %s   owes players %s   can risk %s"):format(ns.Money(h.gold), ns.Money(h.owed), ns.Money(h.riskable)),
      ("        in flight now %s   most ever %s   seat risk %s"):format(ns.Money(h.held), ns.Money(st.maxHeld), ns.Money(h.seatRisk)),
      ("        net from bets %s   biggest win %s (%.0fx)   biggest bet %s"):format(ns.Money(h.net), ns.Money(st.biggestWin), st.biggestX, ns.Money(st.biggestBet)),
      "",
      ("|cffffd100Checks|r  %s   %s"):format(okbad(st.seedOK, st.seedBad, "seeds"), okbad(st.balOK, st.balBad, "balances")),
      st.uncovered == 0 and "        |cff80ff80the house could always cover every spin in flight|r"
        or ("        |cffff4040%d times the house could NOT cover every spin in flight|r"):format(st.uncovered),
      ("        over-limit bets: %d asked, %s"):format(st.overTried, st.overTaken == 0 and "|cff80ff80all turned down|r" or ("|cffff4040%d TAKEN|r"):format(st.overTaken)),
      ("        turned down: %d   counted lost: %d"):format(st.refused, st.lost),
    }
    for _, l in ipairs(rlines) do lines[#lines + 1] = l end
    if #st.fair > 0 then lines[#lines + 1] = "|cffff4040" .. st.fair[#st.fair] .. "|r" end
    f.body:SetText(table.concat(lines, "\n"))
  end
  local acc = 0
  f:SetScript("OnUpdate", function(_, dt) acc = acc + dt if acc > 0.5 then acc = 0 f.Refresh() end end)
  return f
end

function Sim.Toggle()
  win = win or build()
  if win:IsShown() then win:Hide() else win:Show() win.Refresh() end
end
