-- The house: you bank the games with your own gold and seat several players.
--
-- Money rules (all in copper):
--   owed      = every account's balance. That gold belongs to the players, so
--               it is never counted as the house's bankroll.
--   riskable  = your gold minus owed, capped by your bankroll limit if you set one.
--   reserved  = for every spin in flight, the most it could still win
--               (MAX_WIN x bet); the house must be able to pay all of them at once.
--   max bet   = the largest bet whose top win the house can cover on top of
--               everything reserved, and no more than an equal share of the
--               bankroll per seat, so one player can't lock everyone else out.
-- The house checks every spin against these numbers itself; what the player's
-- client believes doesn't matter.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair
local sha256 = ns.sha256
local floor, min, max = math.floor, math.min, math.max

local HH = {} -- handlers: message from a player -> house
ns.HouseHandlers = HH

local function db() return ns.db.house end
local function money(H) return H.fakeMoney or GetMoney() end
local function send(H, target, ...) ns.Send(target, ...) end

-- Sign the account's ledger head and send it to the player (after every SYNC
-- and BAL). The player countersigns it with PSIG; one we never get back is
-- counted. Practice tables don't sign.
local function signHead(H, name, a)
  if H.practice or not a.lh or not F.CanSign() then return end
  if a.psWait and a.psWait ~= a.lc and F.PinnedKey(name) then
    a.unsignedP = (a.unsignedP or 0) + 1
    ns.Log("%s didn't countersign ledger entry %d.", name, a.psWait)
  end
  local text = F.Statement(ns.Me(), name, a.lc, a.lh, a.balance)
  a.stmts = a.stmts or {}
  a.stmts[a.lc] = text
  a.stmts[a.lc - 8] = nil
  a.psWait = a.lc
  send(H, name, "SIG", a.lc, F.SignHex(text))
end

ns.HouseSignHead = signHead -- Pit.lua signs its stake and winnings entries the same way

local function feed(H, fmt, ...)
  local line = fmt:format(...)
  H.feed = H.feed or {}
  table.insert(H.feed, 1, { t = time(), text = line })
  while #H.feed > 60 do table.remove(H.feed) end
  if not H.practice then ns.Fire("HOUSE_FEED", line) end
end

function ns.NewPracticeHouse(fake)
  return { practice = true, fakeMoney = fake, accounts = {}, seats = 1, bankroll = 0, feed = {}, open = true }
end

local function isOpen(H) return H.practice or (ns.db.allowHosting and H.open) end

---------------------------------------------------------------------------
-- Accounts and limits
---------------------------------------------------------------------------

local function account(H, name, create)
  local a = H.accounts[name]
  if not a and create then
    a = { name = name, balance = 0, nonce = 0, levels = {}, spins = 0, wagered = 0, won = 0,
      deposited = 0, withdrawn = 0, created = time() }
    H.accounts[name] = a
  end
  if a and not a.lh then
    -- a new account, or one from before ledgers were chained: start at the
    -- genesis and open with whatever balance is on the books
    a.lh, a.lc = F.LedgerGenesis(H.practice and ns.PRACTICE_HOST or ns.Me(), name), 0
    if a.balance ~= 0 then F.LedgerAppend(a, "open", 0, a.balance, 0) end
  end
  return a
end

-- An account at the real house that money can be traded against.
function ns.HouseAccountFor(name)
  local H = ns.db and ns.db.house
  local a = H and name and H.accounts[name]
  if a and (a.seated or a.balance > 0 or (ns.FreshAgreement and ns.FreshAgreement(H.pendingPayout) and H.pendingPayout.name == name)) then return a end
  return nil
end

-- What players have asked to be paid out (part of HouseOwed, not on top of it).
function ns.HouseAsked(H)
  H = H or db()
  local t = 0
  for _, a in pairs(H.accounts) do if a.cashRequest then t = t + min(a.cashRequest.amount or 0, a.balance) end end
  return t
end

function ns.HouseOwed(H)
  H = H or db()
  local t = 0
  for _, a in pairs(H.accounts) do t = t + a.balance end
  -- stakes in a locked deathroll round are the players' gold too (Pit.lua)
  if ns.PitHeld then t = t + ns.PitHeld(H) end
  return t
end

-- Every spin in flight holds back its game's top win. So does a spin of a seated
-- player that was counted as lost for want of a reveal: they hold the secret and
-- can still send it (a late reveal is paid), so the house can't lend that win to
-- other bets. Once they leave it stops holding (it's paid on their return).
local function reserved(H, except)
  local t = 0
  for _, a in pairs(H.accounts) do
    if a ~= except and a.pending then t = t + ns.SpinTopX(a.pending.game, a.pending.opt) * a.pending.bet end
    if a.seated and a.unrevealed then
      for _, u in pairs(a.unrevealed) do
        if ns.IsGame(u.game) then t = t + ns.SpinTopX(u.game, u.opt) * (u.bet or 0) end
      end
    end
  end
  return t
end

function ns.HouseSeated(H)
  H = H or db()
  local n = 0
  for _, a in pairs(H.accounts) do if a.seated then n = n + 1 end end
  return n
end

function ns.HouseRiskable(H)
  H = H or db()
  local r = money(H) - ns.HouseOwed(H)
  if (H.bankroll or 0) > 0 then r = min(r, H.bankroll) end
  return max(r, 0)
end

-- The gold this seat may have at risk on one spin right now: an equal share of the
-- riskable bankroll, less what other seats' spins in flight hold back. Every game's
-- max bet comes from it (ns.GameMaxFromRisk), so a small house still offers the
-- games with small top wins. Players are sent this figure ("seat risk").
function ns.HouseSeatRisk(H, acct)
  H = H or db()
  local risk = ns.HouseRiskable(H)
  local seats = max(ns.HouseSeated(H), 1)
  if acct and not acct.seated then seats = seats + 1 end
  return max(0, min(floor(risk / seats), risk - reserved(H, acct)))
end

-- Largest bet this seat may place right now on game: its seat risk over the game's own
-- top win. The house's own max bet caps it. With no game: the old "base" (a REF_X top
-- win, no cap), still sent for players on builds before 0.18.5.
function ns.HouseMaxBet(H, acct, game)
  H = H or db()
  local r = ns.HouseSeatRisk(H, acct)
  if not game then return floor(r / (ns.REF_X - 1)) end
  return ns.GameMaxBet(game, r, H.maxBetCap or 0)
end
-- What every limit message carries at its end: base (old clients), then seat risk.
local function limits(H, a) return ns.HouseMaxBet(H, a), ns.HouseSeatRisk(H, a) end
ns.HouseLimits = limits

-- The house holds less gold than it owes its players (it traded, mailed or spent
-- it). Every seated player hears at once, and again when it is covered. A
-- modified client could stay quiet, so this is a courtesy plus a record.
local function checkShort(H)
  if H.practice then return end
  local gold, owed = money(H), ns.HouseOwed(H)
  local short = gold < owed
  if short == (H.short or false) then return end
  H.short = short
  for name, a in pairs(H.accounts) do
    if a.seated then send(H, name, "SHORT", short and 1 or 0, owed) end
  end
  if short then
    ns.Log("HOUSE SHORT: you hold %s but owe your players %s.", ns.Money(gold, true), ns.Money(owed, true))
    ns.Print("|cffff2020Your gold (%s) is below what you owe your players (%s). They have been told.|r", ns.Money(gold), ns.Money(owed))
    feed(H, "Short: holding %s, owing %s", ns.Money(gold), ns.Money(owed))
  else
    ns.Log("House covered again: %s held, %s owed.", ns.Money(gold, true), ns.Money(owed, true))
    feed(H, "Covered again")
  end
end
ns.HouseCheckShort = checkShort

-- Tell seated players when their limit moved enough to matter.
local function updateLimits(H, except)
  checkShort(H)
  for name, a in pairs(H.accounts) do
    if a.seated and a ~= except then
      local r = ns.HouseSeatRisk(H, a)
      local told = a.toldRisk or 0
      if r < told or r > told * 1.1 + 1 then
        a.toldMax, a.toldRisk = limits(H, a)
        send(H, name, "LIM", a.toldMax, H.maxBetCap or 0, a.toldRisk)
      end
    end
  end
end

-- The max-bet setting changed: tell every seated player now.
function ns.HouseLimitsChanged(H)
  H = H or db()
  for name, acct in pairs(H.accounts) do
    if acct.seated then
      acct.toldMax, acct.toldRisk = limits(H, acct)
      send(H, name, "LIM", acct.toldMax, H.maxBetCap or 0, acct.toldRisk)
    end
  end
end

local function startChain(a)
  a.chain = F.BuildChain(ns.CHAIN_LENGTH)
  a.chainPos = 0
end

local function chainHead(a) return a.chain[a.chainPos] end

local function changed(H)
  if not H.practice then ns.Fire("HOUSE_CHANGED") end
end

---------------------------------------------------------------------------
-- Seating
---------------------------------------------------------------------------

function ns.HouseSeat(name, H)
  H = H or db()
  if not isOpen(H) then return send(H, name, "DEC", "the house is closed") end
  local a = account(H, name, true)
  if not a.seated and ns.HouseSeated(H) >= (H.seats or 4) then
    return send(H, name, "DEC", ("the table is full (%d seats)"):format(H.seats or 4))
  end
  if not a.chain or a.chainPos >= ns.CHAIN_LENGTH then startChain(a) end
  local wasSeated = a.seated
  a.seated, a.lastSeen = true, GetTime()
  a.toldMax, a.toldRisk = limits(H, a)
  send(H, name, "ACC", chainHead(a), a.toldMax, a.balance, a.nonce, H.maxBetCap or 0, a.lh or "", a.lc or "", a.toldRisk)
  if not H.practice and F.CanSign() then send(H, name, "KEY", select(2, F.MyKey())) end
  if H.short then send(H, name, "SHORT", 1, ns.HouseOwed(H)) end
  if not wasSeated then
    if not H.practice then
      ns.Log("Seated %s. Balance %s. Seed commitment %s", name, ns.Money(a.balance, true), chainHead(a))
      ns.Print("%s sat down at your house.", ns.ShortName(name))
    end
    feed(H, "%s sat down", ns.ShortName(name))
    updateLimits(H, a)
  end
  changed(H)
end

function ns.HouseUnseat(name, reason, H, quiet)
  H = H or db()
  local a = account(H, name)
  if not a or not a.seated then return end
  a.seated = false
  if a.pending and not a.pending.revealed then
    -- the seed never reached them: refund and keep the seed for next time
    a.balance = a.balance + a.pending.cost
    a.chainPos = a.chainPos - 1
    a.pending = nil
  end
  if not quiet then send(H, name, "KICK", reason or "closed") end
  feed(H, "%s left (%s)", ns.ShortName(name), reason or "left")
  if not H.practice then
    ns.Log("%s left your house (%s). You hold %s of theirs.", name, reason or "", ns.Money(a.balance, true))
    if a.balance > 0 then
      ns.Print("%s left your house. You still hold %s of theirs - pay it by trade or mail from the House tab.",
        ns.ShortName(name), ns.Money(a.balance))
    end
  end
  updateLimits(H)
  changed(H)
end

function ns.SetHouseOpen(open)
  local H = db()
  local s = ns.db.session
  if open and s and not s.practice and (s.seated or (s.balance or 0) > 0) then
    -- no hosting while you play: leave that table (and cash out) first
    ns.Print("|cffff8040You can't open your house while you play at %s's table.|r Cash out and leave it first.", ns.ShortName(s.partner))
    changed(H)
    return
  end
  H.open = open and true or false
  ns.db.allowHosting = H.open
  if not H.open then
    for name, a in pairs(H.accounts) do if a.seated then ns.HouseUnseat(name, "the house closed", H) end end
  end
  ns.Print("Your house is %s.", H.open and "|cff40ff40open|r - players with the addon can ask for a seat" or "|cffff4040closed|r")
  changed(H)
end

-- A spin whose seed went out but whose reveal never came back counts as lost,
-- like walking away from a machine mid-spin. What it needs to settle is kept,
-- so a reveal that turns up later still gets paid (lateSettle).
local function forfeit(H, name, a)
  local p = a.pending
  a.unrevealed = a.unrevealed or {}
  a.unrevealed[p.n] = { seed = p.seed, hashE = p.hashE, game = p.game, bet = p.bet, buy = p.buy, opt = p.opt,
    cost = p.cost, levels = ns.DeepCopy(ns.LevelsFor(a, p.bet, p.game)), t = time() }
  local keys = {}
  for k in pairs(a.unrevealed) do keys[#keys + 1] = k end
  table.sort(keys)
  for i = 1, #keys - 10 do a.unrevealed[keys[i]] = nil end
  a.nonce, a.pending = p.n, nil
  a.spins, a.wagered = (a.spins or 0) + 1, (a.wagered or 0) + p.cost
  F.LedgerAppend(a, "spin", p.n, p.cost, 0)
  if not H.practice then
    ns.Log("Spin %d by %s: no reveal came back in time, bet %s counted as lost. A late reveal is still paid.", p.n, name, ns.Money(p.cost, true))
  end
  if a.chainPos >= ns.CHAIN_LENGTH then
    startChain(a)
    send(H, name, "CHAIN", chainHead(a))
  end
  a.toldMax, a.toldRisk = limits(H, a)
  send(H, name, "SYNC", p.n, a.balance, a.toldMax, a.lh or "", a.lc or "", "lost", a.toldRisk)
  signHead(H, name, a)
  updateLimits(H, a)
  changed(H)
end

-- The reveal for a spin we counted as lost finally arrived: pay what it won.
local function lateSettle(H, name, a, n, secret)
  local u = a.unrevealed and a.unrevealed[tonumber(n)]
  if not u or sha256(secret) ~= u.hashE then return end
  n = tonumber(n)
  a.unrevealed[n] = nil
  local G = ns.Game(u.game)
  local res = G.Spin(F.Stream(u.seed, secret, n), u.levels, u.buy, u.opt)
  local win = G.Payout(res.totalX, u.bet)
  if not H.practice then
    ns.Log("Late reveal for spin %d by %s: it won %s (%.2fx), paid now.", n, name, ns.Money(win, true), res.totalX)
  end
  if win > 0 then
    a.balance, a.won = a.balance + win, (a.won or 0) + win
    F.LedgerAppend(a, "late", 0, win, 0)
    send(H, name, "BAL", a.balance, "late", win, a.lh, a.lc)
    signHead(H, name, a)
    updateLimits(H, a)
    changed(H)
  else
    updateLimits(H) -- the top win it held back is free again
  end
end

function HH.INV(H, name, proto, nonce, n, secret, pk, ver, fp)
  if tonumber(proto) ~= ns.PROTOCOL then
    return send(H, name, "DEC", ("addon version mismatch: the house runs %s - update Bilgewater Casino"):format(ns.BuildName()))
  end
  if not H.practice and fp ~= ns.BuildPrint() then
    ns.Print("%s asked for a seat with a different build (%s); you run %s. Turned away.", ns.ShortName(name), ns.BuildName(ver, fp), ns.BuildName())
    return send(H, name, "DEC", ("different build: you run %s, the house runs %s. You both need the same version"):format(ns.BuildName(ver, fp), ns.BuildName()))
  end
  if pk and pk ~= "" and not H.practice and F.CanSign() then F.PinKey(name, pk) end
  if not isOpen(H) then return send(H, name, "DEC", "not hosting right now") end
  -- they hold a seat or gold of ours at their own house: no playing at each other's at once
  local mySeat = not H.practice and ns.db.session
  if mySeat and not mySeat.practice and mySeat.partner == name and ((mySeat.balance or 0) > 0 or mySeat.seated) then
    return send(H, name, "DEC", "you have this player at your own house: cash them out first (you can't play at each other's houses at once)")
  end
  local a = account(H, name)
  -- recovery: they computed a spin we never heard the end of
  local resend
  n = tonumber(n)
  if a and a.pending then
    local p = a.pending
    local valid = n == p.n and secret and secret ~= "" and sha256(secret) == p.hashE
    if p.dealt and (p.secret or valid) then
      -- a dealt hand they lost on a reload: it stands where it was and settles now
      p.secret = p.secret or secret
      ns.HouseFinishDealt(H, name, a)
    elseif valid then
      HH.REV(H, name, n, secret)
    elseif p.dealt then
      -- no reveal ever came, so no card was dealt and the seed is still unseen: hand the bet back
      if tonumber(nonce) and tonumber(nonce) < p.n then
        a.balance, a.chainPos, a.pending = a.balance + p.cost, a.chainPos - 1, nil
      end
    else
      -- the seed already went out: this spin can't be taken back. Send it again
      -- so they can finish it; if they never do, it's forfeited (idleCheck).
      resend = p.n
    end
  elseif a and n and secret and secret ~= "" then
    lateSettle(H, name, a, n, secret)
  end
  if (a and (a.seated or a.balance > 0)) or H.autoSeat or H.practice then
    ns.HouseSeat(name, H)
    if resend and a.pending and a.pending.n == resend then
      send(H, name, "SEED", a.pending.n, a.pending.seed, limits(H, a))
    end
    return
  end
  if ns.HouseSeated(H) >= (H.seats or 4) then
    return send(H, name, "DEC", ("the table is full (%d seats)"):format(H.seats or 4))
  end
  -- one seat request a player per 15 seconds: a flood of them can't bury the host in popups
  ns.inviteAt = ns.inviteAt or {}
  local now = GetTime()
  if ns.inviteAt[name] and now - ns.inviteAt[name] < 15 then return end
  ns.inviteAt[name] = now
  ns.Fire("INVITE", name)
end

---------------------------------------------------------------------------
-- Spins
---------------------------------------------------------------------------

local function resolve(H, name, a, secret)
  local p = a.pending
  local n, bet = p.n, p.bet
  if sha256(secret) ~= p.hashE then
    ns.Log("Spin %d: %s sent a bad reveal, bet %s forfeited.", n, name, ns.Money(p.cost, true))
    a.nonce, a.pending = n, nil
    F.LedgerAppend(a, "spin", n, p.cost, 0)
    send(H, name, "SYNC", n, a.balance, ns.HouseMaxBet(H, a), a.lh or "", a.lc or "", "lost", ns.HouseSeatRisk(H, a))
    signHead(H, name, a)
    return
  end
  local G = ns.Game(p.game)
  local res = G.Spin(F.Stream(p.seed, secret, n), ns.LevelsFor(a, bet, G.ID), p.buy, p.opt)
  res.game = G.ID
  local win = G.Payout(res.totalX, bet)
  a.levels[ns.LevelsKey(G.ID, bet)] = res.levels
  a.balance = a.balance + win
  a.nonce, a.pending = n, nil
  a.spins, a.wagered, a.won = (a.spins or 0) + 1, (a.wagered or 0) + p.cost, (a.won or 0) + win
  F.LedgerAppend(a, "spin", n, p.cost, win)
  if not H.practice then
    ns.Log("Spin %d by %s (%s%s): bet %s, won %s (%.2fx). Balance %s.", n, name, G.ID, p.buy and ", bought feature" or "",
      ns.Money(p.cost, true), ns.Money(win, true), res.totalX, ns.Money(a.balance, true))
  end
  if win >= p.cost * 20 then
    feed(H, "%s won %s on %s (%.0fx)", ns.ShortName(name), ns.Money(win), ns.GAMES[G.ID].name, res.totalX)
  end
  if a.chainPos >= ns.CHAIN_LENGTH then
    startChain(a)
    send(H, name, "CHAIN", chainHead(a))
  end
  a.toldMax, a.toldRisk = limits(H, a)
  send(H, name, "SYNC", n, a.balance, a.toldMax, a.lh or "", a.lc or "", "", a.toldRisk)
  signHead(H, name, a)
  -- WATCH on My house (Lobby.lua): this client already worked the spin out, so the
  -- host can see it played. A copy, made after the books are written and never read
  -- back: watching can't change a balance, a ledger entry or what was sent.
  local watch = not H.practice and ns.HouseWatching == name and {
    watch = true, seat = name, n = n, game = G.ID, bet = bet, cost = p.cost, buy = p.buy or nil, opt = p.opt,
    totalX = res.totalX, win = win, from = a.balance - win + p.cost, to = a.balance, res = ns.DeepCopy(res),
  } or nil
  if not H.practice then ns.Fire("HOUSE_SPIN", name, res, p.cost, win, watch) end
  updateLimits(H, a)
  changed(H)
end

ns.REJ_MAX, ns.REJ_WINDOW = 8, 10 -- answered turn-downs per player per window (seconds)

function HH.SPIN(H, name, n, bet, hashE, game, buy, opt)
  n, bet = tonumber(n), tonumber(bet)
  buy = buy == "1"
  opt = ns.CleanOpt(game, opt)
  if not n or not bet or not hashE then return end
  local a = account(H, name)
  local function reject(why)
    -- A client that keeps sending spins the house must turn down (a bug, or someone
    -- poking at the protocol) gets an answer for the first few in each 10 seconds; the
    -- rest are turned down without one, so a flood can't make the house whisper a flood
    -- back. A good spin is never held up by this. (audit leftover, 2026-12-08)
    local now = GetTime()
    ns.rejFlood = ns.rejFlood or {}
    local f = ns.rejFlood[name]
    if not f or now - f.at >= ns.REJ_WINDOW then f = { at = now, n = 0 } ns.rejFlood[name] = f end
    f.n = f.n + 1
    if f.n > ns.REJ_MAX then
      if not f.told then
        f.told = true
        ns.Log("%s sent more than %d spins in %d seconds that the house had to turn down (last: %s). Not answering the rest for now.",
          name, ns.REJ_MAX, ns.REJ_WINDOW, why)
      end
      return
    end
    send(H, name, "REJ", n, why)
  end
  if not a then return reject("you have no seat here") end
  if a.dispute and not a.pending then return reject("your books and the house's disagree: play is frozen until you both agree on a correction") end
  local p = a.pending
  if p and p.n == n and p.hashE == hashE then -- they retried; repeat ourselves
    if p.dealt then return end                 -- a dealt hand answers their REV, never with the seed early
    return send(H, name, "SEED", n, p.seed, a.toldMax or 0, a.toldRisk or ns.RiskFromBase(a.toldMax))
  end
  if n == a.nonce then -- already resolved, they missed the sync
    send(H, name, "SYNC", n, a.balance, ns.HouseMaxBet(H, a), a.lh or "", a.lc or "", "", ns.HouseSeatRisk(H, a))
    return signHead(H, name, a)
  end
  if not a.seated then
    if not isOpen(H) then return reject("the house is closed") end
    -- the same rule as INV: only an account with gold here (or auto-seat) sits down
    -- without the host saying yes (audit, 2026-12-09)
    if not (a.balance > 0 or H.autoSeat or H.practice) then return reject("you have no seat here") end
    if ns.HouseSeated(H) >= (H.seats or 4) then return reject("the table is full") end
    ns.HouseSeat(name, H)
  end
  if p then return reject("a spin is still in progress") end
  if n ~= a.nonce + 1 then return reject("out of sync, expected spin " .. (a.nonce + 1)) end
  if not ns.IsGame(game) then return reject("unknown game") end
  if ns.GAMES[game].pvp then return reject("that game is played against other players, not spun") end
  if not ns.IsBet(bet) then return reject("that isn't a stake on the table") end
  local cost = ns.SpinCost(game, bet, buy, opt, ns.LevelsFor(a, bet, game))
  if not cost then return reject("that game has no feature buy") end
  if cost > a.balance then return reject("that costs more than your balance") end
  if bet > ns.MaxBetFor(game, opt, ns.HouseMaxBet(H, a, game)) then
    a.toldMax, a.toldRisk = limits(H, a)
    send(H, name, "LIM", a.toldMax, H.maxBetCap or 0, a.toldRisk)
    return reject("the house can't cover that bet's max win right now")
  end
  a.chainPos = a.chainPos + 1
  local seed = a.chain[a.chainPos]
  a.balance = a.balance - cost
  a.lastSeen = GetTime()
  a.pending = { n = n, bet = bet, hashE = hashE, seed = seed, game = game, buy = buy, opt = opt, cost = cost, revealed = true, at = GetTime() }
  if ns.GAMES[game].dealt then
    -- dealt games: the seed stays hidden until the hand is over; the player's REV comes next
    a.pending.dealt, a.pending.opt = true, ""
    local early = a.earlyRev
    a.earlyRev = nil
    if early and early.n == n then return HH.REV(H, name, n, early.secret) end
    return
  end
  a.earlyRev = nil
  send(H, name, "SEED", n, seed, limits(H, a))
end

-- A dealt game: show the table after the actions so far; when the hand is over,
-- reveal the seed and settle it like any spin.
local function deal(H, name, a)
  local p = a.pending
  local G = ns.Game(p.game)
  local st = G.Play(F.Stream(p.seed, p.secret, p.n), p.opt)
  p.at = GetTime() -- the hand now waits on the player
  send(H, name, "DEAL", p.n, #p.opt, G.Visible(st))
  if st.phase == "done" then
    send(H, name, "SEED", p.n, p.seed, limits(H, a))
    resolve(H, name, a, p.secret)
  end
end

function HH.REV(H, name, n, secret)
  local a = account(H, name)
  local p = a and a.pending
  if a and secret and not p and a.unrevealed and a.unrevealed[tonumber(n) or -1] then
    return lateSettle(H, name, a, n, secret)
  end
  if a and secret and not p and tonumber(n) == a.nonce + 1 then
    -- a dealt hand's reveal can overtake its SPIN: keep it for when the SPIN lands
    a.earlyRev = { n = tonumber(n), secret = secret }
    return
  end
  if not (p and p.n == tonumber(n) and secret) then return end
  if p.dealt then
    if p.secret then return deal(H, name, a) end          -- a repeat: show the table again
    if sha256(secret) ~= p.hashE then return resolve(H, name, a, secret) end -- a bad reveal forfeits
    p.secret = secret
    return deal(H, name, a)
  end
  resolve(H, name, a, secret)
end

-- Settle a dealt hand as it stands (the player rejoined after losing it): any hand still waiting stands.
function ns.HouseFinishDealt(H, name, a)
  local p = a.pending
  send(H, name, "SEED", p.n, p.seed, limits(H, a))
  resolve(H, name, a, p.secret)
end

-- A dealt game's next action. Doubles and splits put down another bet.
function HH.ACT(H, name, n, act)
  local a = account(H, name)
  local p = a and a.pending
  if not (p and p.dealt and p.secret and p.n == tonumber(n)) then return end
  local G = ns.Game(p.game)
  local st = G.Play(F.Stream(p.seed, p.secret, p.n), p.opt)
  act = tostring(act or "")
  if st.phase ~= "act" or not st.legal[act] then return deal(H, name, a) end
  local opt = G.CleanMode(p.opt .. act)
  local cost = ns.SpinCost(p.game, p.bet, false, opt)
  local extra = cost - p.cost
  if extra > a.balance then return deal(H, name, a) end   -- can't cover another bet: show the table again
  a.balance = a.balance - extra
  p.opt, p.cost = opt, cost
  a.lastSeen = GetTime()
  deal(H, name, a)
end

---------------------------------------------------------------------------
-- Money
---------------------------------------------------------------------------

-- A cash-out request (Board.lua B.RequestCashout): the player alone starts or cancels one.
-- Each has an id; we keep the newest and answer each with a signed receipt (CACK), the
-- same one again for a resend, so the player can show we had it.
function HH.CASH(H, name, amount, mode, id)
  local a = account(H, name)
  if not a then return end
  -- no amount means "all of it"; an amount that isn't a plain number is junk, not "all"
  if (amount and amount ~= "" and not tonumber(amount)) or (id and id ~= "" and not tonumber(id)) then return end
  id = tonumber(id)
  amount = tonumber(amount)
  local cr = a.cashRequest
  if id and cr and cr.id and id < cr.id then return end -- an old one, overtaken
  local function receipt(amt)
    if id and F.CanSign() then send(H, name, "CACK", id, amt, F.SignHex(F.CashText(ns.Me(), name, id, amt))) end
  end
  if id and amount == 0 then
    -- cancelled (or, after we were offline, "there is none")
    if cr and (not cr.id or cr.id <= id) then
      a.cashRequest = nil
      feed(H, "%s cancelled their cash-out request", ns.ShortName(name))
      changed(H)
    end
    a.cashSeq = math.max(a.cashSeq or 0, id)
    receipt(0)
    return
  end
  amount = min(amount or a.balance, a.balance)
  if amount <= 0 then return end
  if id and cr and cr.id == id then receipt(min(cr.amount, a.balance)) return end -- a resend: same request
  if id and (a.cashSeq or 0) >= id and not cr then receipt(0) return end -- one we already closed
  a.cashRequest = { amount = amount, mode = (mode == "mail" and ns.TABLE_MAIL) and "mail" or "trade", t = time(), id = id }
  a.cashSeq = math.max(a.cashSeq or 0, id or 0)
  feed(H, "%s asked to cash out %s", ns.ShortName(name), ns.Money(amount))
  receipt(amount)
  ns.Fire("CASHOUT_REQUEST", name, amount, a.cashRequest.mode)
  changed(H)
end

-- A cash-out request that reached us over Bilgewater Net instead of a whisper: the player
-- asked while we were offline, and their claim (signed by the player's own key, Board.lua
-- applyClaim) carries it. Taken as if they'd sent CASH, and our signed receipt goes back
-- both ways: a whisper, and a net record (rcpt:<player>) in case they're offline now.
-- Old or already-closed request ids are ignored, so a replayed claim can't bring one back.
function ns.HouseNetCash(name, amount, id)
  local H = db()
  if not H or H.practice then return end
  local a = H.accounts[name]
  amount, id = tonumber(amount), tonumber(id)
  if not a or not amount or not id or amount <= 0 or id <= 0 then return end
  local cr = a.cashRequest
  if cr and cr.id == id then
    if a.netRcpt == id then return end -- already answered on the net
  elseif (a.cashSeq or 0) >= id then
    return -- one we already had and closed (paid, cancelled or overtaken)
  else
    HH.CASH(H, name, amount, "trade", id)
    cr = a.cashRequest
    if not cr or cr.id ~= id then return end
    ns.Log("Cash-out request #%d from %s reached you through Bilgewater Net (you were offline when they asked).", id, name)
    ns.Print("%s asked to cash out %s while you were offline (it reached you through Bilgewater Net).", ns.ShortName(name), ns.Money(cr.amount))
  end
  if not F.CanSign() or not ns.Net then return end
  local amt = min(cr.amount, a.balance or 0)
  a.netRcpt = id
  ns.Net.Publish("rcpt:" .. name, table.concat({ ("%.0f"):format(id), ("%.0f"):format(amt), F.SignHex(F.CashText(ns.Me(), name, id, amt)) }, "~"), ns.Board.RCPT_TTL)
end

-- Back online: ask everyone who holds a balance here what changed while we were away
-- (a cash-out asked for, or cancelled). Their addons answer with CASH; bounces are quiet.
function ns.HouseCatchUp()
  local H = db()
  if H.practice then return end
  for name, a in pairs(H.accounts) do
    if (a.balance or 0) > 0 or a.cashRequest then send(H, name, "CQ") end
  end
end
ns.On("LOGIN", function() C_Timer.After(8, ns.HouseCatchUp) end)

function HH.MAIL(H, name, amount)
  amount = floor(tonumber(amount) or 0)
  if amount <= 0 then return end
  if not ns.TABLE_MAIL then
    -- only a note: it opens no account (one would let a stranger sit down by SPIN, and it
    -- would count them as a table partner at the message gate) (audit, 2026-12-09)
    -- an older version mailed anyway: it's flagged in the mailbox, never booked
    ns.Log("%s says they mailed you %s (an older version). Table mail is off: not booked.", name, ns.Money(amount, true))
    if not H.practice then
      ns.Print("|cffff8040%s mailed you %s for the table with an older version.|r Table gold only moves by trade now, so it won't be booked. Return the mail to them, or keep it and book it: |cffffd100/bilgewater house received %s %s|r",
        ns.ShortName(name), ns.Money(amount), ns.ShortName(name), ("%.0f"):format(amount))
    end
    return
  end
  local a = account(H, name, true)
  a.mailExpected = (a.mailExpected or 0) + amount
  feed(H, "%s mailed you a %s deposit", ns.ShortName(name), ns.Money(amount))
  if not H.practice then ns.Print("%s mailed you a %s deposit. Collect it at a mailbox.", ns.ShortName(name), ns.Money(amount)) end
  changed(H)
end

-- A player asks what our ledger says (Session.lua ns.SyncCheck). Answered with the
-- signed figure, once every few seconds at most, and not while their spin is out.
function HH.CHK(H, name)
  local a = account(H, name)
  if not a or a.pending or H.practice then return end
  local now = GetTime()
  if a.chkAt and now - a.chkAt < 5 then return end
  a.chkAt = now
  send(H, name, "BAL", a.balance, "chk", 0, a.lh, a.lc)
  signHead(H, name, a)
end

function HH.LEAVE(H, name)
  ns.HouseUnseat(name, "stood up", H, true)
end

function HH.PING(H, name)
  if H.practice or not isOpen(H) or name == ns.Me() then return end
  local games = table.concat(ns.GAME_ORDER, ",")
  local who = account(H, name) or { seated = false }
  send(H, name, "HOST", max(0, (H.seats or 4) - ns.HouseSeated(H)), ns.HouseMaxBet(H, who), games, H.maxBetCap or 0, ns.HouseSeatRisk(H, who))
end

function ns.HousePayout(name, amount)
  local H = db()
  local a = name and account(H, name)
  if not a then return ns.Print("No account for %s.", tostring(name)) end
  amount = min(amount or (a.cashRequest and a.cashRequest.amount) or a.balance, a.balance)
  if amount <= 0 then return ns.Print("You don't owe %s anything.", ns.ShortName(name)) end
  if a.dispute then
    return ns.Print("|cffff4040Your books and %s's disagree|r (yours %s, theirs %s): payouts are frozen until you both agree on a correction.",
      ns.ShortName(name), ns.Money(a.balance), a.dispute.player and ns.Money(a.dispute.player) or "?")
  end
  if GetMoney() < amount then
    return ns.Print("|cffff4040You don't have enough gold to pay %s.|r", ns.Money(amount))
  end
  -- offer it: it counts only once their client accepts (TRA) and the trade moves exactly this
  H.pendingPayout = { name = name, amount = amount, t = GetTime() }
  send(H, name, "TRI", "pay", amount, ns.TradeSig(name, "TRI", "pay", amount))
  -- the gold goes in only once their addon accepts (Session.lua TradeAccepted)
  if not (ns.trade and ns.trade.partner == name) then ns.OpenTrade(name) end
  ns.WatchAnswer(name, "house")
end

-- "Pay next": the oldest cash-out asked for by trade that can be paid now. Books
-- that disagree (a.dispute) are frozen and skipped; so are mail requests. Returns
-- the name, the amount, and how many are waiting in all.
function ns.HouseNextCashout(H)
  H = H or db()
  local best, bestReq, waiting = nil, nil, 0
  for name, a in pairs(H.accounts) do
    local cr = a.cashRequest
    if cr and cr.mode ~= "mail" and not a.dispute and (a.balance or 0) > 0 and (cr.amount or 0) > 0 then
      waiting = waiting + 1
      if not best or (cr.t or 0) < (bestReq.t or 0) or ((cr.t or 0) == (bestReq.t or 0) and name < best) then
        best, bestReq = name, cr
      end
    end
  end
  if not best then return nil, 0, 0 end
  return best, min(bestReq.amount, H.accounts[best].balance), waiting
end

-- The house page's PAY NEXT: offer the next requested cash-out and open the trade.
-- Still an agreed payout (TRI, then their TRA): nothing is paid without their addon.
function ns.HousePayNext()
  local H = db()
  local pp = ns.FreshAgreement and ns.FreshAgreement(H.pendingPayout)
  if pp and ns.trade and ns.trade.partner == pp.name then
    ns.Print("Finish the trade with %s first.", ns.ShortName(pp.name))
    return nil
  end
  local name, amount = ns.HouseNextCashout(H)
  if not name then
    ns.Print("No cash-outs are waiting to be paid by trade.")
    return nil
  end
  ns.Print("Paying %s their %s cash-out.", ns.ShortName(name), ns.Money(amount))
  ns.HousePayout(name, amount)
  return name, amount
end

-- A completed trade with an account holder: delta > 0 means they paid us.
function ns.HouseTradeDone(name, delta)
  local H = db()
  local a = account(H, name, true)
  if delta ~= 0 then
    if delta > 0 then
      a.deposited = (a.deposited or 0) + delta
    else
      a.withdrawn = (a.withdrawn or 0) - delta
    end
    local asked = delta < 0 and (a.cashRequest and "payout they asked for" or "payout the house sent unasked") or "deposit"
    if delta < 0 and a.cashRequest then
      -- a part payout leaves the rest requested
      a.cashRequest.amount = (a.cashRequest.amount or 0) + delta
      if a.cashRequest.amount <= 0 then a.cashRequest = nil end
    end
    if delta < 0 and -delta > a.balance then
      ns.Print("|cffff8040You paid %s %s more than their balance.|r That part is a gift: it isn't on the books.", ns.ShortName(name), ns.Money(-delta - a.balance))
      ns.Log("Overpaid %s by %s (balance was %s).", name, ns.Money(-delta - a.balance, true), ns.Money(a.balance, true))
    end
    a.balance = max(0, a.balance + delta)
    ns.Log("Trade with %s: %s %s. Balance %s.", name, asked,
      ns.Money(math.abs(delta), true), ns.Money(a.balance, true))
    ns.Print("%s %s %s. Their balance: %s", ns.ShortName(name), delta > 0 and "deposited" or "was paid",
      ns.Money(math.abs(delta)), ns.Money(a.balance))
    feed(H, "%s %s %s", ns.ShortName(name), delta > 0 and "deposited" or "was paid", ns.Money(math.abs(delta)))
  end
  H.pendingPayout = nil
  local kind = delta >= 0 and "dep" or "pay"
  if delta ~= 0 then F.LedgerAppend(a, kind, 0, math.abs(delta), 0) end
  send(H, name, "BAL", a.balance, kind, math.abs(delta), a.lh, a.lc)
  signHead(H, name, a)
  updateLimits(H)
  changed(H)
end

-- Gold arrived by mail from this sender (Mail.lua checked the coins landed).
function ns.HouseMailDeposit(name, amount)
  local H = db()
  local a = account(H, name, true)
  a.balance = a.balance + amount
  a.deposited = (a.deposited or 0) + amount
  a.mailExpected = max(0, (a.mailExpected or 0) - amount)
  ns.Log("Mail deposit from %s: %s. Balance %s.", name, ns.Money(amount, true), ns.Money(a.balance, true))
  feed(H, "Collected %s mailed by %s", ns.Money(amount), ns.ShortName(name))
  F.LedgerAppend(a, "mdep", 0, amount, 0)
  send(H, name, "BAL", a.balance, "mdep", amount, a.lh, a.lc)
  signHead(H, name, a)
  updateLimits(H)
  changed(H)
end

-- We mailed this account holder their gold.
function ns.HouseMailPaid(name, amount)
  local H = db()
  local a = account(H, name, true)
  a.balance = max(0, a.balance - amount)
  a.withdrawn = (a.withdrawn or 0) + amount
  local asked = a.cashRequest and "they asked for it" or "sent unasked"
  if a.cashRequest then
    a.cashRequest.amount = a.cashRequest.amount - amount
    if a.cashRequest.amount <= 0 then a.cashRequest = nil end
  end
  ns.Log("Mailed %s to %s (%s). Balance %s.", ns.Money(amount, true), name, asked, ns.Money(a.balance, true))
  feed(H, "Mailed %s to %s", ns.Money(amount), ns.ShortName(name))
  F.LedgerAppend(a, "mpay", 0, amount, 0)
  send(H, name, "BAL", a.balance, "mpay", amount, a.lh, a.lc)
  signHead(H, name, a)
  changed(H)
end

-- The account a typed name means: exact, or by the name without its realm part
-- (an old "Name-" key from before v0.18.2, another case) if exactly one fits.
local function findAccount(H, name)
  local a = name and H.accounts[name]
  if a or not name then return name, a end
  local base, hits = name:gsub("%-.*$", ""), {}
  for k in pairs(H.accounts) do
    if ns.SameName((k:gsub("%-.*$", "")), base) then hits[#hits + 1] = k end
  end
  if #hits == 1 then return hits[1], H.accounts[hits[1]] end
  if #hits > 1 then ns.Print("More than one account fits %s: %s. Type the full name.", name, table.concat(hits, ", ")) return name, nil, true end
  return name, nil
end

-- Settlements (owner, 2026-12-08: no one-sided fixes). When gold moved that the addon
-- didn't book (a trade it didn't count, a deposit during a reload, mail from an old
-- build), the host can't just write it off: /bilgewater house paid|received proposes a
-- correction, the player's own addon shows it with the amount and reason, and only if
-- the player accepts does the balance change (signed, countersigned, like any payout).
-- A rejected one stays on both sides as disputed; an unanswered one stays "waiting" and
-- is offered again whenever the player's addon is heard from.
--   house -> player  ADJ|id|delta|reason     (delta in copper: + credits them, - debits them)
--   player -> house  ADJA|id|delta  accepted  ADJR|id  rejected
--   house -> player  ADJB|id|delta  booked (sent again until acknowledged)
--   player -> house  ADJK|id        the player's addon booked it too: complete
-- (owner, 2026-12-08: nothing is complete until both sides have acknowledged it.)
ns.SETTLE_RESEND = 60

local function settleText(st)
  return (st.delta < 0 and "-" or "+") .. ns.Money(math.abs(st.delta), true)
end
ns.SettleText = settleText

local function offerSettle(H, name, st)
  st.sent = GetTime()
  send(H, name, "ADJ", st.id, st.delta, st.reason)
end

-- Offer again what's still waiting, when we hear from them (House.lua DeliverHouse).
function ns.HouseSettleNudge(H, name)
  local a = H.accounts[name]
  local st = a and a.settle
  if not st or (st.sent and GetTime() - st.sent <= ns.SETTLE_RESEND) then return end
  if st.state == "offered" then offerSettle(H, name, st)
  elseif st.state == "booked" then st.sent = GetTime() send(H, name, "ADJB", st.id, st.delta) end
end

local function proposeSettle(name, delta, reason)
  local H = db()
  local n, a, many = findAccount(H, name)
  if many then return end
  if not a then return ns.Print("No account for %s. They need to sit down at your house first.", tostring(name)) end
  a = account(H, n)
  if delta < 0 then delta = -min(-delta, a.balance) end
  if delta == 0 then return ns.Print("%s's balance is already 0.", ns.ShortName(n)) end
  reason = tostring(reason or ""):gsub("[|~\n]", " "):sub(1, 60)
  if reason == "" then reason = delta < 0 and "gold paid outside the addon" or "gold received outside the addon" end
  H.settleSeq = (H.settleSeq or 0) + 1
  local old = a.settle
  if old and old.state == "offered" then ns.Print("(This replaces the correction you offered before: %s.)", settleText(old)) end
  local st = { id = H.settleSeq, delta = delta, reason = reason, t = time(), state = "offered" }
  a.settle = st
  offerSettle(H, n, st)
  ns.Log("Proposed a correction to %s's balance: %s (%s). Waiting for them to accept.", n, settleText(st), reason)
  ns.Print("Proposed to %s: %s (%s). Nothing changes until their addon accepts; their balance stays %s.",
    ns.ShortName(n), settleText(st), reason, ns.Money(a.balance))
  feed(H, "Proposed %s to %s (%s): waiting for them", settleText(st), ns.ShortName(n), reason)
  changed(H)
end

-- /bilgewater house received <name> <copper> [reason]: gold reached us that wasn't booked.
function ns.HouseRecordReceived(name, amount, reason)
  amount = math.floor(tonumber(amount) or 0)
  if amount <= 0 then return ns.Print("Usage: /bilgewater house received <name> <amount in copper> [reason]  (10000 = 1g)") end
  proposeSettle(name, amount, reason)
end

-- /bilgewater house paid <name> <copper> [reason]: gold went to them that wasn't booked
-- (or was booked when it shouldn't have been).
function ns.HouseRecordPaid(name, amount, reason)
  amount = math.floor(tonumber(amount) or 0)
  if amount <= 0 then return ns.Print("Usage: /bilgewater house paid <name> <amount in copper> [reason]  (10000 = 1g)") end
  proposeSettle(name, -amount, reason)
end

local function applySettle(H, name, a, st)
  if a.pending then
    -- a spin in flight: book it once that's settled
    C_Timer.After(2, function() if a.settle == st and st.state == "accepting" then applySettle(H, name, a, st) end end)
    return
  end
  local amount = math.abs(st.delta)
  local kind
  if st.delta < 0 then
    amount = min(amount, a.balance)
    a.balance = a.balance - amount
    a.withdrawn = (a.withdrawn or 0) + amount
    if a.cashRequest then
      a.cashRequest.amount = (a.cashRequest.amount or 0) - amount
      if a.cashRequest.amount <= 0 then a.cashRequest = nil end
    end
    kind = "pay"
  else
    a.balance = a.balance + amount
    a.deposited = (a.deposited or 0) + amount
    kind = "dep"
  end
  st.state, st.done, st.sent = "booked", time(), GetTime()
  ns.Log("%s accepted the correction %s (%s). Balance %s.", name, settleText(st), st.reason, ns.Money(a.balance, true))
  ns.Print("%s accepted your correction: %s (%s). Booked; their balance: %s. Complete once their addon confirms it.", ns.ShortName(name), settleText(st), st.reason, ns.Money(a.balance))
  feed(H, "%s accepted %s (%s): booked", ns.ShortName(name), settleText(st), st.reason)
  if amount > 0 then F.LedgerAppend(a, kind, 0, amount, 0) end
  send(H, name, "BAL", a.balance, kind, amount, a.lh, a.lc)
  signHead(H, name, a)
  send(H, name, "ADJB", st.id, st.delta)
  updateLimits(H)
  changed(H)
end

-- The player's addon says our books and theirs disagree (Session.lua adopt): freeze.
function HH.DSP(H, name, mine, theirs, why)
  local a = account(H, name)
  if not a then return end
  mine = tonumber(mine)
  local d = a.dispute
  if d and d.player == mine then return end
  a.dispute = { player = mine, house = a.balance, t = time(), why = why }
  if ns.FX and ns.FX.Alert then ns.FX.Alert("warning") end
  ns.Log("DISPUTE: %s's addon says their balance is %s; yours says %s (%s). Frozen until you both agree.", name,
    ns.Money(mine or 0, true), ns.Money(a.balance, true), tostring(why))
  ns.Print("|cffff4040%s's books and yours disagree:|r they have %s, you have %s. Play, deposits and payouts with them are frozen until you both agree on a correction.",
    ns.ShortName(name), ns.Money(mine or 0), ns.Money(a.balance))
  feed(H, "%s: books disagree (%s vs your %s), frozen", ns.ShortName(name), ns.Money(mine or 0), ns.Money(a.balance))
  ns.Fire("DISPUTE_CHANGED", name)
  changed(H)
end

-- They agree again (a correction both accepted).
function HH.DSPX(H, name, theirs)
  local a = H.accounts[name]
  if not a or not a.dispute then return end
  -- only when they now show our figure exactly
  if tonumber(theirs) ~= a.balance then return end
  a.dispute = nil
  feed(H, "%s: books agree again", ns.ShortName(name))
  ns.Fire("DISPUTE_CHANGED", name)
  changed(H)
end

function HH.ADJK(H, name, id)
  local a = account(H, name)
  local st = a and a.settle
  if not st or st.id ~= tonumber(id) or st.state ~= "booked" then return end
  st.state = "complete"
  if a.dispute then
    a.dispute = nil
    feed(H, "%s: books agree again", ns.ShortName(name))
    ns.Fire("DISPUTE_CHANGED", name)
  end
  ns.Log("%s's addon confirmed the correction %s is booked on their side too. Complete.", name, settleText(st))
  feed(H, "Correction %s with %s complete (both sides booked it)", settleText(st), ns.ShortName(name))
  changed(H)
end

function HH.ADJA(H, name, id, delta)
  local a = account(H, name)
  local st = a and a.settle
  if not st or st.state ~= "offered" or st.id ~= tonumber(id) or st.delta ~= tonumber(delta) then return end
  st.state = "accepting"
  applySettle(H, name, a, st)
end

function HH.ADJR(H, name, id)
  local a = account(H, name)
  local st = a and a.settle
  if not st or st.id ~= tonumber(id) or (st.state ~= "offered" and st.state ~= "disputed") then return end
  st.state, st.done = "disputed", time()
  ns.Log("%s rejected the correction %s (%s). Disputed; their balance stays %s.", name, settleText(st), st.reason, ns.Money(a.balance, true))
  ns.Print("|cffff8040%s rejected your correction %s|r (%s). It stays disputed; their balance is still %s.",
    ns.ShortName(name), settleText(st), st.reason, ns.Money(a.balance))
  feed(H, "%s rejected %s (%s): disputed", ns.ShortName(name), settleText(st), st.reason)
  changed(H)
end

-- Forget accounts that are settled (nothing owed, not seated).
function ns.HouseTidy()
  local H = db()
  for name, a in pairs(H.accounts) do
    -- a dispute, or a forfeited spin a late reveal can still win, is a money record: kept (audit, 2026-12-09)
    if not a.seated and a.balance <= 0 and not a.pending and not (a.settle and a.settle.state ~= "complete")
        and not a.dispute and not next(a.unrevealed or {}) then
      -- keep the last proof of where the account stood, to answer a debt claim later (Board.lua)
      if a.lc and a.lh then
        H.proofs = H.proofs or {}
        H.proofs[name] = { lc = a.lc, lh = a.lh, balance = a.balance, psig = a.psig, t = time() }
      end
      H.accounts[name] = nil
    end
  end
  changed(H)
end

---------------------------------------------------------------------------
-- Routing and upkeep
---------------------------------------------------------------------------

-- The player countersigned a statement we signed.
function HH.PSIG(H, name, lc, sig)
  local a = account(H, name)
  lc = tonumber(lc)
  local text = a and lc and a.stmts and a.stmts[lc]
  local pk = F.PinnedKey(name)
  if not text or not pk or H.practice or not F.CanSign() then return end
  if not F.VerifyHex(pk, text, sig) then
    a.badPsig = (a.badPsig or 0) + 1
    ns.Log("%s's countersignature on ledger entry %d doesn't check out.", name, lc)
    return
  end
  if a.psWait == lc then a.psWait = nil end
  a.psig = { lc = lc, text = text, sig = sig, pk = pk, t = time() }
  -- deposits and payouts keep their own receipt: proof the player saw the money move
  local L = a.ledger or {}
  for i = #L, math.max(1, #L - 5), -1 do
    local e = L[i]
    if e.c == lc then
      if e.kind ~= "spin" then
        a.receipts = a.receipts or {}
        table.insert(a.receipts, { lc = lc, kind = e.kind, amount = tonumber(e.a), text = text, sig = sig, t = time() })
        while #a.receipts > 100 do table.remove(a.receipts, 1) end
      end
      break
    end
  end
end

function ns.DeliverHouse(H, sender, args, channel)
  local h = HH[args[1]]
  if not h then return end
  if args[1] ~= "PING" and channel and channel ~= "WHISPER" then return end
  -- their addon is running: offer again a correction still waiting for their answer
  if channel == "WHISPER" and args[1] ~= "ADJA" and args[1] ~= "ADJR" and ns.HouseSettleNudge then ns.HouseSettleNudge(H, sender) end
  h(H, sender, args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9])
end

-- Practice table glue: the pretend house also tracks the pretend deposits.
function ns.PracticeDeposit(copper)
  local H, s = ns.practiceHouse, ns.db.session
  local a = account(H, ns.Me(), true)
  H.fakeMoney = H.fakeMoney + copper
  a.balance = a.balance + copper
  s.balance = s.balance + copper
  F.LedgerAppend(a, "dep", 0, copper, 0)
  if s.lh then F.LedgerAppend(s, "dep", 0, copper, 0) end
  ns.SetSeatLimits(s, limits(H, a))
  ns.Print("Added %s of pretend gold. Balance: %s", ns.Money(copper), ns.Money(s.balance))
  ns.Fire("SESSION_CHANGED")
end

function ns.PracticeCashout()
  local H, s = ns.practiceHouse, ns.db.session
  local a = account(H, ns.Me(), true)
  ns.Print("Cashed out %s of pretend gold.", ns.Money(s.balance))
  if s.balance > 0 then
    F.LedgerAppend(a, "pay", 0, a.balance, 0)
    if s.lh then F.LedgerAppend(s, "pay", 0, s.balance, 0) end
  end
  H.fakeMoney, a.balance, s.balance = H.fakeMoney - a.balance, 0, 0
  ns.SetSeatLimits(s, limits(H, a))
  ns.Fire("SESSION_CHANGED")
end

-- Whispers to someone offline bounce with a system message: free their seat.
local notFound
ns.On("SYSTEM_MESSAGE", function(msg)
  if type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
  notFound = notFound or ("^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
  local who = msg:match(notFound)
  if not who then return end
  local name = ns.FullName(who)
  local a = ns.db.house.accounts[name]
  if a and a.seated then ns.HouseUnseat(name, "went offline", nil, true) end
end)

local lastMoneyNote = 0
ns.On("MONEY_CHANGED", function()
  local H = db()
  if ns.HouseSeated(H) == 0 then return end
  if GetMoney() < ns.HouseOwed(H) and GetTime() - lastMoneyNote > 30 then
    lastMoneyNote = GetTime()
    ns.Print("|cffff2020You now hold less gold than you owe your players (%s). Max bets are zero until you top up.|r",
      ns.Money(ns.HouseOwed(H)))
  end
  updateLimits(H)
  changed(H)
end)

-- Idle seats are released so their share of the bankroll goes back to the table.
-- Spins left hanging don't hold the bankroll forever:
--  * seed sent, no reveal: send the seed again after a minute, count the bet as lost after ten
--  * blackjack hand with no reveal (nothing dealt yet): hand the bet back after ten
--  * blackjack hand waiting on the player's move: it stands after ten
ns.NUDGE_SECONDS, ns.GIVEUP_SECONDS = 60, 600
function ns.HousePendingCheck(H)
  local now = GetTime()
  for name, a in pairs(H.accounts) do
    local p = a.pending
    if p then
      p.at = p.at or now
      local age = now - p.at
      if not p.dealt then
        if age > ns.GIVEUP_SECONDS then
          forfeit(H, name, a)
        elseif age > ns.NUDGE_SECONDS and a.seated and (now - (p.nudged or 0)) > ns.NUDGE_SECONDS then
          p.nudged = now
          send(H, name, "SEED", p.n, p.seed, limits(H, a))
        end
      elseif age > ns.GIVEUP_SECONDS then
        if p.secret then
          if not H.practice then ns.Log("Hand %d by %s: no move for ten minutes, it stands.", p.n, name) end
          ns.HouseFinishDealt(H, name, a)
        else
          a.balance, a.chainPos, a.pending = a.balance + p.cost, a.chainPos - 1, nil
          if not H.practice then ns.Log("Hand %d by %s never started (no reveal came); bet handed back.", p.n, name) end
          updateLimits(H)
          changed(H)
        end
      end
    end
  end
end

local function idleCheck()
  local H = ns.db and ns.db.house
  if H then
    ns.HousePendingCheck(H)
    local limit = (H.idleMinutes or 15) * 60
    for name, a in pairs(H.accounts) do
      if a.seated and not a.pending and GetTime() - (a.lastSeen or 0) > limit then
        ns.HouseUnseat(name, "idle", H)
      end
    end
  end
  C_Timer.After(60, idleCheck)
end

ns.On("LOADED", function()
  local H = db()
  if H.open == nil then H.open = ns.db.allowHosting end
  -- after a reload nobody is seated until they check back in; hanging spins get a fresh clock
  for _, a in pairs(H.accounts) do
    a.seated = false a.toldMax = nil
    if a.pending then a.pending.at = GetTime() end
  end
  C_Timer.After(60, idleCheck)
end)
