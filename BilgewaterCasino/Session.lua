-- Player side of a table, the wire protocol, and the trade helper.
--
-- Roles: the HOUSE (House.lua) banks the games with its own gold and can seat
-- several players at once. A PLAYER sits at one house at a time, deposits gold
-- by trade or mail, and spins against it.
--
-- Wire protocol v6 (addon messages over WHISPER, fields joined by "|").
-- Commands are unique per direction, so one client can be a player at
-- someone's table and run its own house at the same time.
--   P->H INV|proto|nonce|n|e|pk|ver|fp  sit down (or come back); n/e = last reveal, for recovery;
--        pk = the player's signing key (hex); ver/fp = addon version and build fingerprint
--        (ns.BuildPrint): the house turns away a different build
--   H->P KEY|pk                  the host's signing key, sent after ACC
--   H->P SIG|lc|sig              host's signature on the account after ledger entry lc
--        (statement: see F.Statement), sent after every SYNC and BAL
--   P->H PSIG|lc|sig             the player countersigns the same statement when it agrees
--   H->P ACC|head|max|bal|nonce|cap|lh|lc  seated; head = current end of the host's seed chain,
--        lh/lc = head and length of the ledger chain (see Fair.lua)
--   H->P DEC|reason              not seated
--   P->H SPIN|n|bet|hashE|game|buy|opt  spin n; player commits to sha256(e); buy=1 buys the feature;
--        opt = the bonus picked in advance (Blood Hoard: "lock" or "free")
--   H->P SEED|n|seed|max         host reveals its next seed  (or REJ|n|reason)
--   P->H REV|n|e                 player reveals e; both sides now compute spin n
--   H->P SYNC|n|bal|max|lh|lc    host's ledger after spin n (and its chain head)
--   Dealt games (Blackjack: meta.dealt) change the order so the player can't see ahead:
--   P->H SPIN, then at once REV|n|e (no SEED comes first). The house answers
--   H->P DEAL|n|used|table       the table after the first `used` actions (G.Visible: the hole card hidden)
--   P->H ACT|n|a                 the player's next action (H, S, D, P); a double or split costs one more bet
--   H->P SEED|n|seed|max         once the hand is over; the player replays every DEAL against it, then SYNC
--   H->P CHAIN|head              new seed chain once the old one is used up
--   H->P BAL|bal|kind|amount|lh|lc  ledger after money moved (dep, pay, mdep, mpay)
--   H->P LIM|max                 your max bet changed
--   H->P SHORT|1/0|owed          the house holds less gold than it owes its players (1), or covers it again (0)
--   P->H CASH|amount|mode        pay me out (mode: trade or mail)
--   P->H MAIL|amount             I mailed you a deposit
--   P->H LEAVE                   standing up (the account stays open)
--   H->P KICK|reason             your seat was closed (the account stays open)
--   P->H CHK                     balance check: what does your ledger say? (answered with BAL|bal|chk|0|lh|lc and a SIG)
--   Money only moves on the books by agreement (owner, 2026-12-08). Before gold changes hands
--   the giver offers it and the receiver's client accepts; a trade or mail with no accepted
--   offer, or for another amount, is a private one and isn't booked at either table:
--   *->* TRI|kind|amount          offer: dep (trade deposit), pay (trade payout), mdep (mail deposit), mpay (mail payout)
--   *->* TRA|kind|amount          accepted (sent only when the receiver has a table with the giver)
--   P->* PING                    any houses open? (guild / group only)
--   H->P HOST|free|max|games     a house answering PING
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair
local sha256 = ns.sha256
local floor = math.floor

ns.callbacks = {}
function ns.On(event, fn)
  ns.callbacks[event] = ns.callbacks[event] or {}
  table.insert(ns.callbacks[event], fn)
end
function ns.Fire(event, ...)
  local list = ns.callbacks[event]
  if not list then return end
  for i = 1, #list do list[i](...) end
end

local function S() return ns.db and ns.db.session end

-- Practice mode: a pretend house runs inside this client. Messages to it (and
-- its replies) loop back locally after a short delay instead of being whispered,
-- so the full protocol, seed checks and ledgers still run, but no gold moves.
ns.PRACTICE_HOST = "Gallywix (Practice)"
ns.playerHandlers = {}
local playerHandlers = ns.playerHandlers

local function split(msg) return { strsplit("|", msg) } end

-- The practice table's pretend wire: messages arrive 0.15s later, always in the order sent
-- (timers due at the same moment don't promise an order, so they go through one queue).
local wire = {}
local function wireSend(fn)
  wire[#wire + 1] = fn
  C_Timer.After(0.15, function()
    local f = table.remove(wire, 1)
    if f then f() end
  end)
end

function ns.Send(target, ...)
  local msg = table.concat({ ... }, "|")
  local house = ns.practiceHouse
  if house then
    if target == ns.PRACTICE_HOST then
      wireSend(function()
        if ns.practiceHouse == house then ns.DeliverHouse(house, ns.Me(), split(msg)) end
      end)
      return
    elseif target == ns.Me() then
      wireSend(function()
        local s = S()
        local a = split(msg)
        local h = playerHandlers[a[1]]
        if s and s.practice and h then h(s, a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]) end
      end)
      return
    end
  end
  ns.SendRaw(msg, "WHISPER", target)
end
local send = ns.Send
-- TRI/TRA carry the sender's signature (TradeWatch.lua fills this in; older clients ignore it)
ns.TradeSig = ns.TradeSig or function() end
ns.TradeProof = ns.TradeProof or function() end

-- What a spin costs: the bet, or the feature price when it's bought.
-- levels: the per-bet state both sides keep (a price can depend on it, like
-- Booty Bay Boys' Extra Spin after a bonus round).
function ns.SpinCost(game, bet, buy, opt, levels)
  local G = ns.Game(game)
  local meta = ns.GAMES[game]
  if meta and meta.modes then
    -- feature spins and bonus buys are modes: each has its own price per spin
    return math.ceil(bet * G.BuyCost(opt, levels) - 1e-9) -- whole coppers (Double Chance is 1.25x)
  end
  if buy then
    local price = G.BuyCost and G.BuyCost(opt) or G.BUY_COST
    if not price then return nil end
    return bet * price
  end
  return bet
end

-- A game's in-advance bonus pick, cleaned to a value it accepts ("" when it has none).
function ns.CleanOpt(game, opt)
  local meta = ns.GAMES[game]
  if meta and meta.modes then return ns.Game(game).CleanMode(opt) end
  if not (meta and meta.pick) then return "" end
  return opt == "free" and "free" or "lock"
end

-- Persistent per-bet state (the Spirit Wolves meters), kept per game and bet size.
function ns.LevelsKey(game, bet) return tostring(game or ns.GAME_ORDER[1]) .. ":" .. tostring(bet) end
function ns.LevelsFor(acct, bet, game)
  local key = ns.LevelsKey(game, bet)
  acct.levels = acct.levels or {}
  acct.levels[key] = acct.levels[key] or ns.Game(game).NewLevels()
  return acct.levels[key]
end
local levelsFor = ns.LevelsFor

-- Bets this player may make: the house's limit for this seat and their balance.
-- game: which machine (its top win and stake range matter); defaults to the first game.
function ns.AllowedBets(s, game, opt)
  game = ns.IsGame(game) and game or ns.GAME_ORDER[1]
  local maxBet = math.min(ns.MaxBetFor(game, opt, ns.SeatGameMax(s, game)), s.balance or 0)
  local list, cut = {}, false
  local bets = ns.BET_LADDER
  for i = 1, #bets do
    -- several roulette chips, Plinko balls or a mode's price cost more than one bet:
    -- only offer what the balance pays for, so MAX BET never picks a refused spin
    local b = bets[i]
    if b <= maxBet then
      local cost = (opt and opt ~= "") and ns.SpinCost(game, b, false, opt, ns.LevelsFor(s, b, game)) or b
      if not cost or cost <= (s.balance or 0) then list[#list + 1] = b else cut = true end
    end
  end
  if cut then maxBet = list[#list] or 0 end
  return list, maxBet
end

local function newSession(partner)
  local s = { role = "player", partner = partner, balance = 0, nonce = 0, levels = {}, maxBet = 0,
    verified = true, started = time(), mailSent = {} }
  ns.db.session = s
  return s
end

local function endSession(reason)
  local s = S()
  if not s then return end
  ns.Log("Left %s's table (%s). Balance there: %s.", s.partner, reason or "", ns.Money(s.balance, true))
  ns.db.session = nil
  ns.Fire("SESSION_CHANGED")
end

---------------------------------------------------------------------------
-- Joining
---------------------------------------------------------------------------

function ns.StartPractice(bankGold)
  if S() then return ns.Print("You're already at a table. Leave it first.") end
  ns.practiceHouse = ns.NewPracticeHouse(floor((bankGold or 5000) * 10000))
  local s = newSession(ns.PRACTICE_HOST)
  s.practice = true
  ns.Print("Practice table: the house has %s of pretend gold. Deposit pretend gold and spin. No real gold moves.",
    ns.Money(ns.practiceHouse.fakeMoney))
  send(ns.PRACTICE_HOST, "INV", ns.PROTOCOL, 0)
  ns.Fire("SESSION_CHANGED")
end

function ns.Invite(host)
  host = ns.FullName(host)
  if not host then return ns.Print("Usage: /bilgewater play <name>  (or target them)") end
  if host == ns.Me() then return ns.Print("You can't play at your own house. Try /bilgewater practice.") end
  -- no hosting while you play (owner, 2026-12-08): gold you take to another table
  -- could leave you holding less than you owe your own players
  local H = ns.db.house
  local seatedHere = ns.HouseSeated(H)
  local owed = ns.HouseOwed(H)
  if seatedHere > 0 or owed > 0 then
    return ns.Print("|cffff8040You're hosting:|r %s. Pay your players out and stand them up before you sit at someone else's table.",
      owed > 0 and ("you owe your players " .. ns.Money(owed)) or (seatedHere .. " player" .. (seatedHere == 1 and " is" or "s are") .. " seated"))
  end
  if H.open then
    ns.SetHouseOpen(false)
    ns.Print("Your house is closed while you play at someone else's table.")
  end
  local s = S()
  if s and s.partner ~= host then return ns.Print("You're already at %s's table. Leave it first.", ns.ShortName(s.partner)) end
  ns.inviteTo = host
  send(host, "INV", ns.PROTOCOL, s and s.nonce or "", "", "", F.CanSign() and select(2, F.MyKey()) or "", ns.VERSION, ns.BuildPrint())
  ns.Print("Asked %s for a seat. They need the addon too.", ns.DisplayName(host))
end

-- After a reload or relog: sit back down where we were, and hand over the last
-- reveal in case the host never got it.
function ns.Resume()
  local s = S()
  if not s or s.practice then return end
  local r = s.lastReveal or {}
  ns.inviteTo = s.partner
  send(s.partner, "INV", ns.PROTOCOL, s.nonce, r.n or "", r.e or "", F.CanSign() and select(2, F.MyKey()) or "", ns.VERSION, ns.BuildPrint())
end

function ns.FindHosts()
  ns.hostsFound = {}
  local sent = false
  if IsInGuild and IsInGuild() then ns.SendRaw("PING", "GUILD") sent = true end
  if IsInRaid and IsInRaid() then ns.SendRaw("PING", "RAID") sent = true
  elseif GetNumGroupMembers and GetNumGroupMembers() > 0 then ns.SendRaw("PING", "PARTY") sent = true end
  ns.Fire("HOSTS_CHANGED")
  return sent
end

---------------------------------------------------------------------------
-- Spinning
---------------------------------------------------------------------------

-- opt: the bonus picked in advance, for games that offer a choice (part of the commitment).
function ns.Spin(bet, game, buy, opt)
  local s = S()
  if not s or not s.seated or s.pending or not s.verified then return false end
  if s.dispute then return false, "your books and the house's disagree: play is frozen until you both agree on a correction" end
  -- the Deathroll is player against player, played through the pit (Pit.lua), never spun
  local gm = ns.GAMES[game]
  if gm and gm.pvp then return false, "the Deathroll is played at the pit (open or join a round), not spun" end
  local c = s.cancelled
  if c and c.n == s.nonce + 1 then
    -- a spin we gave up on may have reached the house: finish that one first
    s.pending, s.cancelled = c, nil
    ns.RetrySpin()
    return false, "your last spin is still being settled - it finishes first"
  end
  s.cancelled = nil
  game = ns.IsGame(game) and game or ns.GAME_ORDER[1]
  opt = ns.CleanOpt(game, opt)
  local cost = ns.SpinCost(game, bet, buy, opt, levelsFor(s, bet, game))
  if not cost then return false, "this game has no feature buy" end
  if cost > s.balance then return false, "not enough balance for that" end
  if not ns.IsBet(bet) then return false, "that isn't a stake on the table" end
  if bet > ns.SeatGameMax(s, game) then return false, "bet too high for this house" end
  if bet > ns.MaxBetFor(game, opt, ns.SeatGameMax(s, game)) then
    return false, "those chips could win more than this house covers: lower the bet or take some chips off"
  end
  local secret = F.NewSecret()
  -- commit: the seed this spin must use is the one behind the hash we hold now. Nothing the
  -- host sends later (a new chain, a re-seat) can swap it mid-spin.
  s.pending = { n = s.nonce + 1, bet = bet, secret = secret, hashE = sha256(secret), sent = GetTime(),
    game = game, buy = buy and true or false, cost = cost, opt = opt, commit = s.lastHash }
  send(s.partner, "SPIN", s.pending.n, bet, s.pending.hashE, game, buy and 1 or 0, opt)
  if ns.GAMES[game].dealt then
    -- the house's seed is already fixed in its chain; it deals from seed + e and shows its seed at the end
    s.pending.dealt, s.pending.deals = true, {}
    s.lastReveal = { n = s.pending.n, e = secret }
    send(s.partner, "REV", s.pending.n, secret)
  end
  ns.Fire("SPIN_SENT", s.pending)
  return true
end

-- A dealt game's next action (Blackjack: H, S, D or P). Returns true if it was sent.
function ns.DealtAct(a)
  local s = S()
  local p = s and s.pending
  if not p or not p.dealt or p.seed or p.acting or not p.table then return false end
  local v = p.table
  if not v.at or not v.legal[a] then return false end
  local G = ns.Game(p.game)
  local opt = G.CleanMode(p.opt .. a)
  local cost = ns.SpinCost(p.game, p.bet, false, opt)
  if cost > s.balance then return false, "not enough balance to put another bet down" end
  p.opt, p.cost, p.acting = opt, cost, true
  send(s.partner, "ACT", p.n, a)
  ns.Fire("DEALT_ACT", p, a)
  local n, used = p.n, #opt
  C_Timer.After(ns.STALL_SECONDS, function() ns.CheckStall(n, used) end)
  return true
end

-- A house that goes quiet mid-hand (maybe because the next card loses it money)
-- can't be forced to deal, but it's noted: in the log and on its record with you.
ns.STALL_SECONDS = 120
function ns.CheckStall(n, used)
  local s = S()
  local p = s and s.pending
  if not (p and p.n == n and p.dealt and p.acting and #p.opt == used and not p.seed) then return end
  if p.stalled then return end
  p.stalled = true
  ns.Log("STALL: %s went quiet for %d seconds in the middle of hand %d.", s.partner, ns.STALL_SECONDS, n)
  ns.Print("|cffffd040%s has gone quiet in the middle of your hand.|r It's noted on their record with you. Your last signed balance still stands.",
    ns.ShortName(s.partner))
  local st = not s.practice and ns.HostStat(s.partner)
  if st then st.stalls, st.lastStall = (st.stalls or 0) + 1, time() end
  ns.Fire("SESSION_CHANGED")
end

-- Re-send the in-flight spin if the host never answered.
function ns.RetrySpin()
  local s = S()
  if s and s.pending and not s.pending.seed then
    s.pending.sent = GetTime()
    local p = s.pending
    if p.dealt and p.table then return end -- cards are out: the hand waits on the player
    send(s.partner, "SPIN", p.n, p.bet, p.hashE, p.game, p.buy and 1 or 0, p.dealt and "" or (p.opt or ""))
    if p.dealt then send(s.partner, "REV", p.n, p.secret) end
  end
end

function ns.CancelSpin()
  local s = S()
  if s and s.pending and not s.pending.seed and not s.pending.table then
    -- the house may still have it: keep it, so a late seed (or our next click) finishes it
    if not s.pending.dealt then s.cancelled = s.pending end
    s.pending = nil
    ns.Fire("SESSION_CHANGED")
  end
end

---------------------------------------------------------------------------
-- Messages from the house
---------------------------------------------------------------------------

-- The host's ledger chain disagrees with ours: someone's history changed.
-- Both heads go in the log; we carry on from the host's so later entries
-- still compare, and the fault stays on record.
local function chainFault(s, lh, lc, what)
  s.chainFaults = s.chainFaults or {}
  table.insert(s.chainFaults, { t = time(), what = what, mine = s.lh, mineC = s.lc, theirs = lh, theirsC = lc })
  ns.Print("|cffff4040Ledger history mismatch %s:|r %s's record of your account no longer matches yours. Both are in /bilgewater log.",
    what, ns.ShortName(s.partner))
  ns.Log("LEDGER CHAIN MISMATCH %s with %s: host entry %s head %s, yours entry %s head %s.", what, s.partner,
    tostring(lc), tostring(lh), tostring(s.lc), tostring(s.lh))
  s.lh, s.lc = lh, lc
  ns.Fire("LEDGER_FAULT", what)
end

-- Append the entry the host just announced (count lc), then compare heads.
-- Old or repeated announcements are ignored; a gap means we missed some.
local function chainStep(s, lh, lc, what, kind, ref, a, b)
  lc = tonumber(lc)
  if not lh or not lc or not s.lh then return end
  if lc <= s.lc then return end
  if lc > s.lc + 1 then return chainFault(s, lh, lc, what .. " (missed " .. (lc - s.lc - 1) .. " entries)") end
  F.LedgerAppend(s, kind, ref, a, b)
  if s.lh ~= lh then chainFault(s, lh, lc, what) end
end

-- What we know about a host from our own dealings: when we first played
-- there, what we've put in, and what they've paid back.
local function hostStat(host)
  if not host or host == ns.PRACTICE_HOST then return nil end
  local st = ns.db.hostStats[host]
  if not st then
    st = { first = time(), deposited = 0, paid = 0, payouts = 0 }
    ns.db.hostStats[host] = st
  end
  return st
end
ns.HostStat = hostStat

function playerHandlers.ACC(s, head, maxBet, balance, nonce, cap, lh, lc, risk)
  if not s.practice then hostStat(s.partner) end
  s.cap = tonumber(cap) or 0
  balance, nonce = tonumber(balance) or 0, tonumber(nonce) or 0
  local resumed = s.seated ~= nil or s.nonce > 0 or s.balance > 0
  local asked = ns.inviteTo == s.partner
  -- a spin still in flight survives a re-seat: the house has taken its bet, we take it when it settles
  local p = s.pending
  local keep = p and p.n > nonce
  local mine = s.balance
  if keep then balance = balance + (p.cost or 0) end
  if resumed and (balance ~= mine or nonce ~= s.nonce) then
    ns.Log("%s %s: host has balance %s at spin %d, you had %s at spin %d.", asked and "Rejoined" or "Re-seated without asking by",
      s.partner, ns.Money(balance, true), nonce, ns.Money(mine, true), s.nonce)
    if balance ~= mine then
      -- spins we missed explain it: take their result. Anything else is a disagreement.
      if nonce > s.nonce and (p or s.cancelled or s.lastReveal) then ns.SyncFollow(s, balance, asked and "on rejoining" or "re-seated")
      else ns.SyncAdopt(s, balance, asked and "on rejoining" or "re-seated") end
      local st = not s.practice and hostStat(s.partner)
      if st and not asked then st.reseats = (st.reseats or 0) + 1 end
    end
  end
  if p and not keep then
    -- the house settled this spin while we weren't listening
    if not p.dealt and not p.seed and p.commit and F.VerifyLink(head, p.commit) then
      -- it counted the spin as lost before we saw the seed: reveal now so a win is paid late
      s.lastReveal = { n = p.n, e = p.secret }
      send(s.partner, "REV", p.n, p.secret)
    end
    ns.Log("Spin %d was settled by %s while you were away.", p.n, s.partner)
  end
  if s.lastHash and head ~= s.lastHash then
    ns.Log("Host %s is on a new seed chain: %s", s.partner, tostring(head))
  end
  lc = tonumber(lc)
  if lh and lc then
    if not s.lh then
      -- first time at this house (or first since ledgers were chained): start from theirs
      s.lh, s.lc = lh, lc
      ns.Log("Ledger chain with %s starts at entry %d: %s", s.partner, lc, lh)
    elseif lc < s.lc or (lc == s.lc and lh ~= s.lh) then
      chainFault(s, lh, lc, "on rejoining")
    elseif lc > s.lc then
      -- we were away while entries were added (a reply we never got): note it and catch up
      ns.Log("Rejoined %s: their ledger has %d entries you didn't see. Head now %s.", s.partner, lc - s.lc, lh)
      s.lh, s.lc = lh, lc
    end
  end
  s.lastHash, s.balance, s.nonce = head, balance, nonce
  ns.SetSeatLimits(s, tonumber(maxBet) or 0, risk)
  s.seated, s.mismatch, s.standReason, s.hostOffline = true, nil, nil, nil
  if not keep then s.pending = nil end
  ns.inviteTo = nil
  if not resumed then
    ns.Log("Sat down at %s's house. Seed commitment %s", s.partner, tostring(head))
    if not s.practice then ns.Print("%s seated you. Deposit gold to start spinning.", ns.ShortName(s.partner)) end
  end
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.DEC(s, reason)
  ns.Print("%s didn't seat you: %s", ns.ShortName(s.partner), reason or "")
  if s.balance <= 0 and s.nonce == 0 then endSession("not seated") return end
  s.seated, s.standReason = false, "the house didn't seat you" .. (reason and reason ~= "" and (": " .. reason) or "")
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.SEED(s, n, seed, maxBet, risk)
  n = tonumber(n)
  local p = s.pending
  if not p and s.cancelled and s.cancelled.n == n then
    -- the spin we gave up on did reach the house: play it out now
    p, s.pending, s.cancelled = s.cancelled, s.cancelled, nil
  end
  if not p then
    -- the house sent this spin's seed again: our reveal never reached it
    local r = s.lastReveal
    if r and r.n == n and r.e then send(s.partner, "REV", n, r.e) end
    return
  end
  if p.n ~= n or p.seed then return end
  local commit = p.commit or s.lastHash
  if not F.VerifyLink(seed, commit) then
    s.verified = false
    ns.Log("FAIRNESS FAILURE on spin %d with host %s: seed %s does not hash to %s", n, s.partner, tostring(seed), tostring(commit))
    ns.Print("|cffff2020FAIRNESS CHECK FAILED. The host's seed doesn't match their commitment. Stop playing and cash out.|r")
    ns.Fire("FAIRNESS", false)
    return
  end
  s.lastHash = seed
  p.seed = seed
  s.lastReveal = { n = n, e = p.secret }
  if p.dealt then
    -- every card the house showed must be what seed + e deal for the actions at the time
    local G = ns.Game(p.game)
    for _, d in ipairs(p.deals or {}) do
      local want = G.Visible(G.Play(F.Stream(seed, p.secret, n), p.opt:sub(1, d.used)))
      if want ~= d.table then
        s.verified = false
        ns.Log("FAIRNESS FAILURE on hand %d with host %s: dealt %s after %d actions, seed says %s", n, s.partner, d.table, d.used, want)
        ns.Print("|cffff2020FAIRNESS CHECK FAILED. The house dealt cards its seed doesn't give. Stop playing and cash out.|r")
        ns.Fire("FAIRNESS", false)
        break
      end
    end
  else
    send(s.partner, "REV", n, p.secret)
  end

  local bet = p.bet
  local G = ns.Game(p.game)
  local key = ns.LevelsKey(G.ID, bet)
  local before = ns.DeepCopy(levelsFor(s, bet, G.ID))
  local res = G.Spin(F.Stream(seed, p.secret, n), levelsFor(s, bet, G.ID), p.buy, p.opt)
  res.game = G.ID
  local win = G.Payout(res.totalX, bet)
  s.levels[key] = res.levels
  local balanceBefore = s.balance
  s.balance = s.balance - p.cost + win
  s.localAt = GetTime()
  s.nonce, s.pending = n, nil
  -- what's needed to undo this if the house says our reveal never arrived (SYNC "lost")
  s.lastSpin = { n = n, cost = p.cost, win = win, key = key, before = before, dealt = p.dealt }
  ns.SetSeatLimits(s, maxBet, risk)
  -- Outcome first, then what changed, so a glance at History shows every result; the
  -- spin number and seed (to check it by hand) come last.
  -- WIN = a profit, HIT = paid something but less than the stake, PUSH = stake back, LOSS = nothing
  local outcome = win > p.cost and "|cff40e040WIN|r " or win == p.cost and "|cffd0d0d0PUSH|r"
    or win > 0 and "|cffffc040HIT|r " or "|cffff5050LOSS|r"
  local meta = ns.GAMES[G.ID]
  ns.Log("%s  %s: bet %s, paid %s%s|r (%.2fx). Balance %s -> %s.  Spin %d at %s%s, seed %s verified.", outcome,
    meta and meta.name or G.ID, ns.Money(p.cost, true), ns.PayColor and ns.PayColor(win, p.cost) or "", ns.Money(win, true), p.cost > 0 and win / p.cost or 0, ns.Money(balanceBefore, true),
    ns.Money(s.balance, true), n, s.partner, p.buy and ", bought feature" or "", seed)
  -- everything needed to work this spin out again later (History > Spin checker)
  if ns.RecordSpin then
    ns.RecordSpin({ host = s.partner, practice = s.practice or nil, n = n, game = G.ID, bet = bet, cost = p.cost, buy = p.buy or nil,
      opt = p.opt, seed = seed, secret = p.secret, commit = commit, levels = before, totalX = res.totalX, win = win,
      from = balanceBefore, to = s.balance })
  end
  ns.Fire("SPIN_RESULT", res, bet, win, n)
end

-- A dealt game: the table after `used` of our actions. Kept, to be checked against the seed.
function playerHandlers.DEAL(s, n, used, tbl)
  n, used = tonumber(n), tonumber(used)
  local p = s.pending
  if not p or not p.dealt or p.n ~= n or p.seed or not used then return end
  local v = ns.Game(p.game).ParseVisible(tbl)
  if not v then return end
  p.deals = p.deals or {}
  local last = p.deals[#p.deals]
  if last and last.used == used and last.table == tbl then
    -- the same table again while we wait on an action: the house turned it down
    -- (it couldn't cover the extra bet), so take the action back and ask again
    if p.acting and used < #p.opt then
      p.opt = p.opt:sub(1, used)
      p.cost = ns.SpinCost(p.game, p.bet, false, p.opt)
      p.acting = false
      ns.Print("The house turned that down; the hand is still yours to play.")
      ns.Fire("DEALT", p, v)
    end
    return -- a repeat
  end
  if used ~= #p.opt then return end -- an old answer
  p.deals[#p.deals + 1] = { used = used, table = tbl }
  p.table, p.acting = v, false
  ns.Fire("DEALT", p, v)
end

function playerHandlers.REJ(s, n, reason)
  if s.pending and s.pending.n == tonumber(n) then s.pending = nil end
  ns.Print("Host rejected the spin: %s", reason or "?")
  ns.Fire("SESSION_CHANGED")
end

---------------------------------------------------------------------------
-- Balance sync (v0.18.7). The house's ledger is the one it signs and pays from, so
-- the balance shown here follows it. Our own count is kept as the check: when the
-- two disagree once things are quiet (no spin in flight, no trade open), we ask the
-- house again (CHK), and if it still disagrees we take its figure, say so loudly,
-- and keep both in the log and on the My table page. Before this, a mismatch was
-- printed once and the client went on showing its own number until a /reload.
---------------------------------------------------------------------------
ns.SYNC_SETTLE = 3      -- seconds to let messages in flight land before checking
ns.SYNC_EVERY = 120     -- a check while seated (or stood up with gold there)
ns.DRIFT_SHOW = 1800    -- the warning stays on the page this long

local function quiet(s)
  local c = s.cancelled
  return not s.pending and not (c and GetTime() - (c.sent or 0) < 900) and not (ns.trade and ns.trade.partner == s.partner)
end

-- Ask the house for its figure (it answers with BAL ... chk). Not while a spin is out.
function ns.SyncCheck(why)
  local s = S()
  if not s or s.practice or not quiet(s) then return false end
  s.chkAsked = { t = GetTime(), why = why or "check", at = s.localAt or 0 }
  send(s.partner, "CHK")
  return true
end

-- The two books disagree (owner, 2026-12-08, "option C"): neither figure wins. The
-- account freezes on both sides (no spins, deposits or payouts between them) until a
-- correction both accept brings them together (ns.SettleBooked clears it). Both figures
-- are kept and shown; the dispute resolver (Dispute.lua) works from them.
--   player -> house  DSP|mine|theirs|why     DSPX  (cleared)
local function adopt(s, bal, why)
  local mine = s.balance
  if bal == mine then s.mismatch = nil return end
  s.mismatch = nil
  local d = s.dispute
  if d and d.mine == mine and d.host == bal then return end -- already frozen on these figures
  s.dispute = { mine = mine, host = bal, t = time(), why = why }
  local hs = s.hostSig
  local signed = hs and hs.bal == bal and hs.lc == s.lc
  s.drift = { mine = mine, host = bal, t = time(), why = why, signed = signed or nil, frozen = true }
  s.drifts = s.drifts or {}
  table.insert(s.drifts, s.drift)
  while #s.drifts > 20 do table.remove(s.drifts, 1) end
  send(s.partner, "DSP", mine, bal, (tostring(why or ""):gsub("[|~]", " ")))
  if ns.FX and ns.FX.Alert then ns.FX.Alert("warning") end
  ns.Print("|cffff4040Your books and %s's disagree (%s):|r their ledger says %s, yours says %s. Play, deposits and payouts with them are frozen until you both agree on a correction (the resolver, or a proposal you both accept).",
    ns.ShortName(s.partner), why, ns.Money(bal), ns.Money(mine))
  ns.Log("DISPUTE with %s (%s): host ledger %s at entry %s, this client %s. Frozen until both agree.", s.partner, why,
    ns.Money(bal, true), tostring(s.lc), ns.Money(mine, true))
  ns.Fire("BALANCE_DRIFT", s)
  ns.Fire("DISPUTE_CHANGED", s.partner)
  ns.Fire("SESSION_CHANGED")
end
ns.SyncAdopt = adopt

-- Spins this client missed (a reload or relog with spins in flight): the house settled
-- them from secrets both committed to, so its figure is the result of those spins, not a
-- disagreement. Take it, say so, keep both figures in the log.
local function follow(s, bal, why)
  local mine = s.balance
  if bal == mine then return end
  s.balance = bal
  s.drift = { mine = mine, host = bal, t = time(), why = why }
  s.drifts = s.drifts or {}
  table.insert(s.drifts, s.drift)
  while #s.drifts > 20 do table.remove(s.drifts, 1) end
  ns.Print("|cffffd040%s settled spins you missed (%s):|r balance %s (you had %s).", ns.ShortName(s.partner), why, ns.Money(bal), ns.Money(mine))
  ns.Log("Spins settled while away from %s (%s): host %s, this client had %s. Took the result of those spins.", s.partner, why,
    ns.Money(bal, true), ns.Money(mine, true))
  ns.Fire("BALANCE_DRIFT", s)
end
ns.SyncFollow = follow

-- The house booked the trade payout this client was holding as waiting: take it off now.
function ns.BookPayWait(s)
  local pw = s.payWait
  if not pw then return end
  s.payWait = nil
  s.balance = math.max(0, s.balance - pw.amount)
  s.localAt = GetTime()
  if s.mismatch == s.balance then s.mismatch = nil end
  ns.Log("Trade with %s: payout %s booked by the house. Balance %s.", s.partner, ns.Money(pw.amount, true), ns.Money(s.balance, true))
  ns.Print("Paid out %s. Balance: %s", ns.Money(pw.amount), ns.Money(s.balance))
  if not s.practice then
    local c = ns.db.myClaims and ns.db.myClaims[s.partner]
    if c then c.payOK = nil end -- used up: it can't vouch for a later payout
    if ns.Board then ns.Board.Paid(s.partner, pw.amount) end
    -- the house's statement for it may have been checked before our "Trade complete": the
    -- debt board's copy takes it now that both books agree
    if s.hostSig and s.hostSig.bal == s.balance then ns.Fire("HOST_SIGNED", s) end
  end
end

-- The house announced a balance. If it isn't ours, look again once things settle.
local function compare(s, balance, what)
  if not balance then return end
  s.hostView = { bal = balance, lc = s.lc, t = GetTime(), what = what }
  if balance == s.balance then s.mismatch = nil return end
  -- right after a spin both sides have settled the same spin and nothing else (whispers
  -- arrive in order), unless a trade of ours is still on its way to their books
  s.mismatch = balance -- shown as "checking" until it settles one way or the other
  ns.Log("Balance differs %s with %s: host %s, this client %s. Checking again.", what, s.partner, ns.Money(balance, true), ns.Money(s.balance, true))
  local token = {}
  s.settleToken = token
  C_Timer.After(ns.SYNC_SETTLE, function()
    if ns.db.session ~= s or s.settleToken ~= token then return end
    if s.mismatch and not ns.SyncCheck(what) then
      -- busy: the next spin's SYNC or the periodic check will settle it
    end
  end)
end

-- The house's answer to CHK.
local function checked(s, balance, lh, lc)
  lc = tonumber(lc)
  if lh and lc and s.lh then
    if lc > s.lc then
      ns.Log("Balance check with %s: their ledger has %d entries this client didn't see. Head now %s.", s.partner, lc - s.lc, lh)
      s.lh, s.lc = lh, lc
    elseif lc == s.lc and lh ~= s.lh then
      chainFault(s, lh, lc, "on a balance check")
    end
  elseif lh and lc and not s.lh then
    s.lh, s.lc = lh, lc
  end
  local ask = s.chkAsked
  s.chkAsked = nil
  -- something moved on our side since we asked: the answer may be from before it
  if not quiet(s) or (ask and (s.localAt or 0) > ask.at) then return end
  s.lastChecked = time()
  local pw = s.payWait
  if pw and balance == s.balance - pw.amount then
    ns.BookPayWait(s) -- booked by the house; its BAL went missing
  elseif pw and balance == s.balance and not pw.told then
    -- the house hasn't booked the payout (it never heard this client accept): the gold is
    -- in your bags, and your balance there stays what the house says until the host books it
    pw.told = true
    ns.Log("%s hasn't booked the %s trade payout: its ledger still says %s. Showing the house's figure.", s.partner,
      ns.Money(pw.amount, true), ns.Money(balance, true))
    ns.Print("|cffff8040%s's books don't show the %s payout yet|r (their addon may not have heard yours accept). Your balance shows what the house says, %s, until the host books it.",
      ns.ShortName(s.partner), ns.Money(pw.amount), ns.Money(balance))
  end
  if balance ~= s.balance then
    adopt(s, balance, ask and ask.why or "check")
  else
    s.mismatch = nil
    -- both books show the same figure again (spins we missed settled, say): open again
    if s.dispute then ns.DisputeClear(s.partner, ns.Me(), "both books show " .. ns.Money(balance, true)) end
  end
end

-- Remember what the host just announced, to check the signature that follows.
-- An earlier announcement that never got its signature is counted.
local function noteAnn(s, lc, lh, balance, kind)
  lc = tonumber(lc)
  if s.practice or not lc or not lh or not F.CanSign() then return end
  if s.ann and s.ann.lc == lc then return end
  if s.sigWait and F.PinnedKey(s.partner) then
    s.unsigned = (s.unsigned or 0) + 1
    if s.unsigned == 1 then
      ns.Print("|cffffd040%s didn't sign your balance after ledger entry %d.|r Unsigned entries are counted in /bilgewater log.", ns.ShortName(s.partner), s.sigWait)
    end
    ns.Log("%s didn't sign ledger entry %d (%d unsigned so far).", s.partner, s.sigWait, s.unsigned)
  end
  s.ann = { lc = lc, lh = lh, bal = tonumber(balance), kind = kind }
  s.sigWait = lc
end

function playerHandlers.KEY(s, pk)
  if s.practice or not F.CanSign() then return end
  F.PinKey(s.partner, pk)
end

-- The host signed the account as it announced it. Check it, keep it as a
-- receipt, and countersign if our own ledger says the same.
local function checkSig(s, lc, sig, ann)
  local pk = F.PinnedKey(s.partner)
  if ns.db.session ~= s or not pk then return end
  local text = F.Statement(s.partner, ns.Me(), ann.lc, ann.lh, ann.bal)
  if not F.VerifyHex(pk, text, sig) then
    s.sigFaults = s.sigFaults or {}
    table.insert(s.sigFaults, { t = time(), lc = lc, sig = sig })
    if #s.sigFaults == 1 then
      ns.Print("|cffff4040%s's signature on your balance doesn't check out.|r It's in /bilgewater log.", ns.ShortName(s.partner))
    end
    ns.Log("BAD SIGNATURE from %s on ledger entry %d: %s", s.partner, lc, tostring(sig))
    return
  end
  s.sigWait = nil
  s.hostSig = { lc = lc, lh = ann.lh, bal = ann.bal, sig = sig, t = time() }
  local st = not s.practice and hostStat(s.partner)
  if st then st.signed = (st.signed or 0) + 1 end
  ns.Fire("HOST_SIGNED", s)
  if ann.kind and ann.kind ~= "spin" and ann.kind ~= "chk" then
    s.receipts = s.receipts or {}
    table.insert(s.receipts, { lc = lc, kind = ann.kind, bal = ann.bal, text = text, sig = sig, t = time() })
    while #s.receipts > 100 do table.remove(s.receipts, 1) end
  end
  if s.lc == lc and s.lh == ann.lh and s.balance == ann.bal then
    send(s.partner, "PSIG", lc, F.SignHex(text))
  end
end

function playerHandlers.SIG(s, lc, sig)
  if s.practice or not F.CanSign() then return end
  lc = tonumber(lc)
  local ann = s.ann
  if not ann or ann.lc ~= lc then return end
  -- checked once the reels are under way (about 20 ms of work), against the
  -- statement as it was announced
  F.WhenQuiet(function() checkSig(s, lc, sig, ann) end)
end

function playerHandlers.SYNC(s, n, balance, maxBet, lh, lc, lost, risk)
  n = tonumber(n)
  ns.SetSeatLimits(s, maxBet, risk)
  if lost == "lost" then
    -- the house counted this spin as lost: our reveal never reached it (or it was bad)
    local ls, p = s.lastSpin, s.pending
    if not p and s.cancelled and s.cancelled.n == n then p, s.cancelled = s.cancelled, nil end
    if ls and ls.n == n and n == s.nonce and not ls.lost then
      -- we already played it out: undo our win, then send the reveal again so it's paid late
      ls.lost = true
      s.balance = s.balance - ls.win
      if ls.key and ls.before then s.levels[ls.key] = ls.before end
      chainStep(s, lh, lc, "after spin " .. n, "spin", n, ls.cost, 0)
      ns.Log("%s says your reveal for spin %d never arrived and counted the bet as lost. Sent it again: a win is paid late.", s.partner, n)
      local r = s.lastReveal
      if r and r.n == n and r.e then send(s.partner, "REV", n, r.e) end
    elseif p and p.n == n and not p.seed then
      -- we never saw the seed, so nothing was played: the bet is gone, the reveal goes in late
      s.balance = s.balance - p.cost
      s.nonce, s.pending = n, nil
      s.lastSpin = { n = n, cost = p.cost, win = 0, lost = true }
      chainStep(s, lh, lc, "after spin " .. n, "spin", n, p.cost, 0)
      ns.Log("%s counted spin %d as lost before you saw its seed. Sent your reveal: a win is paid late.", s.partner, n)
      if not p.dealt then
        s.lastReveal = { n = n, e = p.secret }
        send(s.partner, "REV", n, p.secret)
      end
    end
  end
  if n == s.nonce then
    local ls = s.lastSpin
    if lost == "lost" then
      -- already stepped above
    elseif ls and ls.n == n then
      chainStep(s, lh, lc, "after spin " .. n, "spin", n, ls.cost, ls.lost and 0 or ls.win)
    elseif lh and tonumber(lc) and s.lh and tonumber(lc) > s.lc then
      chainFault(s, lh, tonumber(lc), "after spin " .. n .. " (you never computed it)")
    end
    compare(s, tonumber(balance), "after spin " .. n)
    noteAnn(s, lc, lh, balance, "spin")
    ns.CheckAutoCashout(s)
  end
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.CHAIN(s, head)
  if s.pending then
    -- a spin or hand is under way: its seed is already pinned. A new chain now could only
    -- be an attempt to swap it, so it's refused and noted.
    ns.Log("Host %s tried to start a new seed chain in the middle of spin %d. Ignored.", s.partner, s.pending.n)
    return
  end
  if head and #head == 64 then
    s.lastHash = head
    ns.Log("Host %s started a new seed chain: %s", s.partner, head)
  end
end

-- Money moved outside a trade we saw ourselves (mail), or a trade check.
function playerHandlers.BAL(s, balance, kind, amount, lh, lc)
  balance, amount = tonumber(balance), tonumber(amount) or 0
  if kind == "chk" then
    if not balance then return end
    checked(s, balance, lh, lc)
    noteAnn(s, lc, lh, balance, "chk")
    ns.Fire("SESSION_CHANGED")
    return
  end
  if amount ~= 0 and (kind == "dep" or kind == "pay" or kind == "mdep" or kind == "mpay" or kind == "late" or kind == "pits" or kind == "pitb" or kind == "pitw") then
    chainStep(s, lh, lc, "after " .. kind, kind, 0, amount, 0)
  end
  local cl = not s.practice and ns.db.myClaims and ns.db.myClaims[s.partner]
  local adj = cl and cl.settle
  if adj and adj.state == "accepted" and not adj.booked and (kind == "pay" or kind == "dep") and amount == math.abs(adj.delta)
      and (kind == "pay") == (adj.delta < 0) then
    -- the correction we accepted (ns.SettleAnswer), now booked and signed by the house
    adj.booked = true
    adj.state = "complete"
    send(s.partner, "ADJK", adj.id)
    if kind == "pay" and s.payWait and s.payWait.amount == amount then s.payWait = nil end -- the trade it corrects
    if kind == "pay" and not s.practice and ns.Board then ns.Board.Paid(s.partner, amount) end
    if s.dispute then
      s.balance = balance or math.max(0, s.dispute.host + adj.delta) -- the figure both just agreed to
      s.dispute = nil
      send(s.partner, "DSPX", s.balance)
      ns.Print("|cff40ff40Your books and %s's agree again.|r Play is open.", ns.ShortName(s.partner))
      ns.Fire("DISPUTE_CHANGED", s.partner)
    else
      s.balance = math.max(0, s.balance + adj.delta)
    end
    ns.Log("%s booked the correction you accepted: %s (%s). Balance %s.", s.partner, ns.SettleText(adj), adj.reason, ns.Money(s.balance, true))
    ns.Print("Correction booked: %s. Balance: %s", ns.SettleText(adj), ns.Money(s.balance))
  elseif kind == "pits" or kind == "pitb" or kind == "pitw" then
    -- a Gadgetzan Deathroll stake, rail bet or winnings (Pit.lua checks it against the round)
    s.balance = kind ~= "pitw" and math.max(0, s.balance - amount) or (s.balance + amount)
    s.localAt = GetTime()
    if ns.PitLedger and amount ~= 0 then ns.PitLedger(s, kind, amount) end
  elseif kind == "late" then
    s.balance = s.balance + amount
    ns.Log("%s paid %s for a spin whose reveal reached it late. Balance %s.", s.partner, ns.Money(amount, true), ns.Money(s.balance, true))
    ns.Print("A spin that got lost in transit was settled late: you won %s.", ns.Money(amount))
  elseif kind == "mdep" then
    s.balance = s.balance + amount
    if s.mailSent[1] then table.remove(s.mailSent, 1) end
    ns.Log("Mailed deposit of %s collected by %s. Balance %s.", ns.Money(amount, true), s.partner, ns.Money(s.balance, true))
    ns.Print("Your mailed %s reached the house. Balance: %s", ns.Money(amount), ns.Money(s.balance))
  elseif kind == "pay" then
    -- the house booked a trade payout: the one this client is holding as waiting, or one
    -- whose "Trade complete" hasn't reached this client yet (it books on arrival)
    if s.payWait and s.payWait.amount == amount then ns.BookPayWait(s)
    elseif not s.practice then s.payEarly = { amount = amount, t = GetTime() } end
  elseif kind == "mpay" and not ns.TABLE_MAIL then
    -- table mail is off: no mail payout was ever agreed, so nothing is taken off. The
    -- house's lower figure then shows as a disagreement (security audit, 2026-12-18)
    ns.Log("%s says it mailed you %s, but table mail is off and you agreed no mail payout. Not booked.", s.partner, ns.Money(amount, true))
    ns.Print("|cffff8040%s says it mailed you %s.|r Table gold only moves by trade, so it isn't taken off your balance.", ns.ShortName(s.partner), ns.Money(amount))
  elseif kind == "mpay" then
    s.balance = math.max(0, s.balance - amount)
    if not s.practice then ns.Fire("MAIL_PAID_TO_ME", s.partner, amount) end
    if not s.practice and ns.Board then ns.Board.Paid(s.partner, amount) end
    ns.Log("%s mailed you %s. Balance %s.", s.partner, ns.Money(amount, true), ns.Money(s.balance, true))
    ns.Print("%s mailed you %s. Check your mailbox (mail with gold can take up to an hour).", ns.ShortName(s.partner), ns.Money(amount))
  end
  compare(s, balance, "after " .. (kind == "mdep" and "mail deposit" or kind == "mpay" and "mail payout" or kind == "late" and "late settlement" or (kind == "pits" or kind == "pitb" or kind == "pitw") and "deathroll" or "trade"))
  if amount ~= 0 then noteAnn(s, lc, lh, balance, kind) end
  local st = not s.practice and amount ~= 0 and hostStat(s.partner)
  -- (a cash-out request goes down only for a payout this client saw: ns.BookPayWait for an
  -- agreed trade, the correction branch above, or a mail payout when table mail is on)
  if st then
    if kind == "dep" or kind == "mdep" then st.deposited = (st.deposited or 0) + amount end
    if kind == "pay" or kind == "mpay" then
      st.paid, st.payouts, st.lastPaid = (st.paid or 0) + amount, (st.payouts or 0) + 1, time()
    end
  end
  if s.autoCashed and s.balance < (ns.db.protect.autoCashout or 0) then s.autoCashed = nil end
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.LIM(s, maxBet, cap, risk)
  ns.SetSeatLimits(s, maxBet, risk)
  s.cap = tonumber(cap) or s.cap
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.SHORT(s, flag, owed)
  local short = flag == "1"
  if short == (s.hostShort or false) then return end
  s.hostShort = short
  s.shortEvents = s.shortEvents or {}
  table.insert(s.shortEvents, { t = time(), short = short, owed = tonumber(owed) })
  if short then
    ns.Print("|cffff2020Warning: %s now holds less gold than they owe their players (%s owed in total).|r Consider cashing out.",
      ns.ShortName(s.partner), ns.Money(tonumber(owed) or 0))
    ns.Log("HOST SHORT: %s reports holding less gold than the %s they owe their players.", s.partner, ns.Money(tonumber(owed) or 0, true))
  else
    ns.Print("%s covers what they owe again.", ns.ShortName(s.partner))
    ns.Log("Host %s covers their players again.", s.partner)
  end
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.KICK(s, reason)
  s.seated = false
  s.standReason = reason == "idle" and "the house stood you up for being idle" or (reason and reason ~= "" and reason) or "the house closed your seat"
  -- a spin still out when the seat closed: the house keeps it and settles it (SEED again on a
  -- rejoin, or SYNC "lost" after ten minutes), so keep it too, to take its bet when it lands
  local p = s.pending
  if p and not p.seed and not p.dealt then s.cancelled = p end
  s.pending = nil
  ns.Print("%s closed your seat (%s).%s", ns.ShortName(s.partner), reason or "",
    s.balance > 0 and (" They still hold " .. ns.Money(s.balance) .. " of yours; it's in your log.") or "")
  if s.balance <= 0 and not s.cancelled then endSession("seat closed") return end
  -- stood up with gold there: it stays as your balance with them. Cash-out is manual
  -- only (owner, 2026-12-08): nothing is requested for you.
  ns.Fire("SESSION_CHANGED")
end

function playerHandlers.HOST(_, free, maxBet, games, cap, risk, sender)
  ns.hostsFound = ns.hostsFound or {}
  maxBet = tonumber(maxBet) or 0
  ns.hostsFound[sender] = { free = tonumber(free) or 0, maxBet = maxBet, risk = tonumber(risk) or ns.RiskFromBase(maxBet),
    games = games or "", cap = tonumber(cap) or 0, seen = GetTime() }
  ns.Fire("HOSTS_CHANGED")
end

---------------------------------------------------------------------------
-- Money in and out
---------------------------------------------------------------------------

function ns.RequestDeposit(copper)
  local s = S()
  if not s then return end
  if copper <= 0 then return ns.Print("Enter an amount to deposit.") end
  if s.practice then
    ns.PracticeDeposit(copper)
    return
  end
  if copper > GetMoney() then return ns.Print("You don't have that much gold.") end
  if copper ~= math.floor(copper) then return ns.Print("Deposits are whole coppers.") end
  if s.dispute then return ns.Print("|cffff4040Your books and %s's disagree:|r deposits are frozen until you both agree on a correction.", ns.ShortName(s.partner)) end
  -- offer it: the house's client accepts (TRA) and only then does the trade count at either table
  s.pendingDeposit = { amount = copper, t = GetTime() }
  send(s.partner, "TRI", "dep", copper, ns.TradeSig(s.partner, "TRI", "dep", copper))
  -- the gold goes in only once the house's addon accepts (TradeAccepted)
  if not (ns.trade and ns.trade.partner == s.partner) then ns.OpenTrade(s.partner) end
  ns.WatchAnswer(s.partner, "player")
end

-- Reasons to think twice before leaving more gold with this host, or nil.
-- Only a warning: the player decides.
function ns.DepositWarning(copper)
  local s = S()
  if not s or s.practice or not copper or copper <= 0 then return nil end
  local p, st = ns.db.protect, ns.db.hostStats[s.partner]
  local name = ns.ShortName(s.partner)
  local total = (s.balance or 0) + copper
  local lines = {}
  local newHost = not st or (st.payouts or 0) == 0 or time() - (st.first or 0) < 3 * 86400
  local limit = newHost and p.newWarnAt or p.warnAt
  if limit and limit > 0 and total > limit then
    lines[#lines + 1] = ("You'd have %s with %s%s."):format(ns.Money(total), name,
      newHost and ((st and (st.payouts or 0) > 0) and ", whom you only met recently" or ", who hasn't paid you out before") or "")
  end
  if s.hostShort then lines[#lines + 1] = name .. " reported holding less gold than they owe their players." end
  if s.chainFaults or s.sigFaults then lines[#lines + 1] = name .. "'s ledger or signatures didn't check out this session (see /bilgewater log)." end
  if (s.unsigned or 0) > 0 then lines[#lines + 1] = name .. " left some of your balance unsigned." end
  local pin = ns.db.pins and ns.db.pins[s.partner]
  if pin and pin.guidChanges then lines[#lines + 1] = name .. " is a remade character: the old one's history doesn't count." end
  if #lines == 0 then return nil end
  return table.concat(lines, "\n")
end

-- Deposit buttons go through here: a warning shows first, then fn(copper) on Accept.
function ns.ConfirmDeposit(copper, fn)
  local warn = ns.DepositWarning(copper)
  if not warn then return fn(copper) end
  local d = StaticPopup_Show("BILGEWATERCASINO_DEPOSIT_WARN", warn, ns.Money(copper))
  if d then d.data = { copper = copper, fn = fn } end
end

StaticPopupDialogs["BILGEWATERCASINO_DEPOSIT_WARN"] = {
  text = "|cffffd040Before you deposit:|r\n\n%s\n\nDeposit %s anyway?",
  button1 = "Deposit",
  button2 = "Cancel",
  OnAccept = function(self, data) if data then data.fn(data.copper) end end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Auto cash-out point: once the balance reaches the player's amount, stop autospin and
-- say so. It doesn't ask the host for anything: cash-out is manual only (owner, 2026-12-08).
function ns.CheckAutoCashout(s)
  local at = ns.db.protect.autoCashout or 0
  if s.practice or at <= 0 or s.autoCashed or s.pending or (s.balance or 0) < at then return end
  s.autoCashed = true
  ns.Fire("AUTO_CASHOUT")
  ns.Print("|cff40ff40Cash-out point:|r your balance reached %s. Autospin stopped; press CASH OUT to ask for it.", ns.Money(at))
end

-- A character's permanent ID, when the game shows us one (target, group, trade).
function ns.SeeUnit(unit)
  if not UnitGUID or not UnitIsPlayer or not UnitIsPlayer(unit) then return end
  local name = ns.FullName(ns.UnitFull(unit))
  local guid = UnitGUID(unit)
  if name and guid and name ~= ns.Me() then F.PinGuid(name, guid) end
end

-- Cash out at the table we're seated at (Board.lua B.RequestCashout does the work, and
-- works the same unseated). amount: nil = everything they hold of ours.
function ns.RequestCashout(mode, amount)
  local s = S()
  if not s then return end
  if s.balance <= 0 then return ns.Print("Your balance is empty.") end
  if s.practice then
    ns.PracticeCashout()
    return
  end
  -- ask for what the host has signed for; if our own ledger says otherwise, say so
  local held = s.balance
  local hs = s.hostSig
  if hs and hs.bal and hs.bal ~= s.balance and hs.lc and s.lc and hs.lc >= s.lc then
    ns.Print("|cffff4040%s's signed ledger says %s, yours says %s.|r Asking for at most their %s; the difference is in /bilgewater log.",
      ns.ShortName(s.partner), ns.Money(hs.bal), ns.Money(s.balance), ns.Money(hs.bal))
    ns.Log("Cash-out: %s signed %s at entry %d; this client's ledger says %s.", s.partner, ns.Money(hs.bal, true), hs.lc, ns.Money(s.balance, true))
    held = hs.bal
  end
  s.cashAsked = s.balance
  ns.Board.RequestCashout(s.partner, math.min(tonumber(amount) or held, held), mode)
end

function ns.EndSession()
  local s = S()
  if not s then return end
  if s.practice then
    ns.practiceHouse = nil
    endSession("practice over")
    return
  end
  if s.balance > 0 then
    ns.Print("You're leaving %s of yours with %s. Your account stays open: come back with /bilgewater play %s.",
      ns.Money(s.balance), ns.ShortName(s.partner), ns.ShortName(s.partner))
    -- it stays as a balance with them; cash-out is manual only (owner, 2026-12-08)
    ns.Print("To be paid out, use CASH OUT (My table or the Debt board), or /bilgewater cashout %s. You can ask any time, seated or not.", ns.ShortName(s.partner))
  end
  send(s.partner, "LEAVE")
  endSession("you left")
end

---------------------------------------------------------------------------
-- Routing
---------------------------------------------------------------------------

-- Who counts as a table partner for the message gate (Core.lua): our host, whoever we
-- asked to seat us, and everyone with an account (or a kept proof) at our house.
table.insert(ns.PartnerChecks, function(name)
  local d = ns.db
  if not d then return false end
  local s = d.session
  if s and s.partner == name then return true end
  if ns.inviteTo and ns.SameName(ns.inviteTo, name) then return true end
  local H = d.house
  return H ~= nil and ((H.accounts and H.accounts[name] ~= nil) or (H.proofs and H.proofs[name] ~= nil))
end)

local function onAddonMessage(prefix, text, channel, sender)
  if prefix ~= ns.PREFIX then return end
  -- Anyone can send anything: a string within the client's own limit, from a named sender
  -- (security audit, 2026-12-08). Bilgewater Net reassembles its long records itself (Net.lua NX).
  if type(text) ~= "string" or #text > ns.MAX_WIRE or type(sender) ~= "string" or sender == "" then return end
  sender = ns.FullName(sender)
  if not sender then return end
  if sender == ns.Me() and channel ~= "WHISPER" then return end -- our own PING echoed back
  local args = split(text)
  local cmd = args[1]
  if ns.Board and ns.Board.Heard then ns.Board.Heard(sender) end
  if cmd == "CACK" then
    if channel ~= "WHISPER" then return end
    return ns.Board.CashAck(sender, args[2], args[3], args[4])
  end
  if cmd == "CQ" then
    if channel ~= "WHISPER" then return end
    return ns.Board.AnswerQuery(sender)
  end
  if cmd == "ADJ" then
    if channel ~= "WHISPER" or sender == ns.Me() then return end
    return ns.SettleOffer(sender, args[2], args[3], args[4])
  end
  if cmd == "ADJB" then
    if channel ~= "WHISPER" or sender == ns.Me() then return end
    return ns.SettleBooked(sender, args[2], args[3])
  end
  if cmd == "TRI" or cmd == "TRA" then
    if channel ~= "WHISPER" or sender == ns.Me() then return end
    if cmd == "TRI" then ns.TradeOffer(sender, args[2], args[3]) else ns.TradeAccepted(sender, args[2], args[3]) end
    -- their signature on it: what a trade flag about them shows as proof of the trade
    ns.TradeProof(sender, cmd, args[2], args[3], args[4], args[5])
    return
  end
  do
    -- anything from a host we lost (their net sync at login, say) means they're back:
    -- sit straight back down instead of waiting out the offline pause
    local s = S()
    if s and not s.practice and s.partner == sender and s.hostOffline then
      s.hostOffline, s.offlineTold = nil, nil
      if s.seated == nil and cmd ~= "ACC" and cmd ~= "DEC" then
        ns.Print("%s is back. Sitting back down.", ns.ShortName(s.partner))
        C_Timer.After(1, ns.Resume)
      end
      ns.Fire("SESSION_CHANGED")
    end
  end
  if ns.NetHandlers and ns.NetHandlers[cmd] then return ns.NetDeliver(sender, text, channel) end
  if ns.HouseHandlers[cmd] then
    ns.DeliverHouse(ns.db.house, sender, args, channel)
    return
  end
  local h = playerHandlers[cmd]
  if not h then return end
  -- a house only ever whispers its players: anything for a seat over guild or group is refused
  if channel and channel ~= "WHISPER" then return end
  if cmd == "HOST" then return h(nil, args[2], args[3], args[4], args[5], args[6], sender) end
  local s = S()
  if s and s.partner == sender then s.hostOffline = nil end
  if not s or s.partner ~= sender then
    -- a host we've left still tells us about payouts: the debt board keeps track
    if (cmd == "BAL" or cmd == "SIG") and ns.Board then return ns.Board.AwayMessage(sender, cmd, args[2], args[3], args[4], args[5], args[6]) end
    if cmd == "DEC" and ns.SameName(ns.inviteTo, sender) then
      ns.inviteTo = nil
      ns.Print("%s didn't seat you: %s", ns.ShortName(sender), args[2] or "")
      return
    end
    if cmd ~= "ACC" or not ns.SameName(ns.inviteTo, sender) or s then return end
    s = newSession(sender)
  end
  h(s, args[2], args[3], args[4], args[5], args[6], args[7], args[8], args[9])
end

---------------------------------------------------------------------------
-- Trade helper
---------------------------------------------------------------------------

-- Agreed transfers (owner, 2026-12-08). Gold that changes hands between two players
-- is booked at a table only when both clients agreed on it first, over addon messages:
-- the giver offers it (TRI|kind|amount), the receiver's client accepts (TRA|kind|amount),
-- and the trade then has to move exactly that amount, one way, with no items. Anything
-- else between the same two players (a gift, a sale, the wrong amount, an offer nobody
-- accepted) is a private trade: neither table books it, and both say so.
--   dep  player -> house, by trade       pay  house -> player, by trade
--   mdep player -> house, by mail        mpay house -> player, by mail (Mail.lua)
ns.AGREE_SECONDS = 300

-- An agreement still in date (they're kept only for this login: a reload drops them).
local function fresh(x) return type(x) == "table" and x.t and GetTime() - x.t < ns.AGREE_SECONDS and x or nil end
ns.FreshAgreement = fresh

-- Offers from others that we accepted: ns.tradeIntent[sender][kind] = { amount, t }
ns.tradeIntent = {}
local function intentOf(partner, kind)
  local i = ns.tradeIntent[partner]
  return i and fresh(i[kind])
end
ns.IntentOf = intentOf

-- Does this player hold our gold at a table (or we theirs)? Only then do we take offers.
-- (Board.Holds gives a number, and 0 is true in Lua: it must be compared, or every
-- character counts as our host.)
local function myHost(name)
  local s = S()
  if s and not s.practice and s.partner == name then return true end
  return ns.Board and ns.Board.Holds and (ns.Board.Holds(name) or 0) > 0 or false
end

-- A host we have had a table with: our seat's host, one that holds our gold, or one whose
-- signed statement we keep on the debt board (we cashed out from them in full). Only such
-- a host may propose a correction to our balance (#29).
local function knownHost(name)
  if myHost(name) then return true end
  local c = ns.db.myClaims and ns.db.myClaims[name]
  return c ~= nil and c.sig ~= nil
end
local strangerAdj = {} -- name -> GetTime() of the last ignored correction we logged

-- An offer arrived. Accept it if it's for a table we have with them.
function ns.TradeOffer(sender, kind, amount)
  amount = tonumber(amount)
  -- whole coppers, below the gold cap (2^31 - 1 copper)
  if not amount or amount <= 0 or amount ~= math.floor(amount) or amount > 2147483647 then return end
  local ok
  if (kind == "mdep" or kind == "mpay") and not ns.TABLE_MAIL then
    ns.Log("%s offered to %s %s by mail (an older version). Table mail is off: not accepted.", sender, kind == "mdep" and "deposit" or "pay you", ns.Money(amount, true))
    return
  end
  if kind == "dep" or kind == "mdep" then
    -- a deposit at our house: they need an account here (seated, or gold with us)
    ok = ns.HouseAccountFor(sender) ~= nil
  elseif kind == "pay" or kind == "mpay" then
    -- a payout from their house: we must be their player, and not be paid more than we hold
    local s = S()
    local held = (s and not s.practice and s.partner == sender and s.balance) or (ns.Board and ns.Board.Holds and ns.Board.Holds(sender)) or 0
    ok = myHost(sender) and amount <= math.max(held, 0)
    if myHost(sender) and not ok then
      ns.Log("%s offered a %s payout of %s, more than this client says they hold (%s). Not accepted.", sender, kind == "pay" and "trade" or "mail",
        ns.Money(amount, true), ns.Money(held, true))
    end
  else
    return
  end
  if not ok then return end
  -- a disputed account moves no gold until the books agree again (option C)
  local sd = S()
  local houseSide = (kind == "dep" or kind == "mdep") and ns.db.house.accounts[sender]
  if (houseSide and houseSide.dispute) or (not houseSide and sd and sd.partner == sender and sd.dispute) then
    ns.Log("%s offered a %s while your books disagree: not accepted until a correction is agreed.", sender, kind)
    return
  end
  ns.tradeIntent[sender] = ns.tradeIntent[sender] or {}
  ns.tradeIntent[sender][kind] = { amount = amount, t = GetTime() }
  if kind == "pay" and ns.db.myClaims then
    -- kept across a reload or logout: if the trade finishes while our addon is off, the
    -- host's receipt for the smaller request matches this, and we know we agreed to it
    local c = ns.db.myClaims[sender] or {}
    ns.db.myClaims[sender] = c
    c.payOK = { amount = amount, t = ns.Board.Now() }
  end
  send(sender, "TRA", kind, amount, ns.TradeSig(sender, "TRA", kind, amount))
  if kind == "dep" and ns.FX and ns.FX.Alert then ns.FX.Alert("ready") end -- a deposit is coming: look up
  if ns.trade and ns.trade.partner == sender then ns.Fire("TRADE_SHOW", (kind == "dep" or kind == "mdep") and "house" or "player", sender) end
  if kind == "mpay" then ns.Log("%s offered to mail you %s; accepted.", sender, ns.Money(amount, true)) end
end

-- Our offer was accepted.
function ns.TradeAccepted(sender, kind, amount)
  amount = tonumber(amount)
  local s, H = S(), ns.db.house
  if kind == "dep" then
    local pd = s and s.partner == sender and fresh(s.pendingDeposit)
    if pd and pd.amount == amount then
      pd.acked = true
      ns.FillTrade(sender, amount)
      ns.Fire("SESSION_CHANGED")
    end
  elseif kind == "pay" then
    local pp = fresh(H.pendingPayout)
    if pp and pp.name == sender and pp.amount == amount then
      pp.acked = true
      ns.FillTrade(sender, amount)
      ns.Fire("HOUSE_CHANGED")
    end
  elseif kind == "mpay" and ns.MailOfferAccepted then
    ns.MailOfferAccepted(sender, amount)
  end
  -- the trade window's note says "accepted" now
  if ns.trade and ns.trade.partner == sender then ns.Fire("TRADE_SHOW", kind == "dep" and "player" or "house", sender) end
end

-- A host proposes a correction to our balance with them (House.lua proposeSettle). We
-- show it with the amount and reason; nothing changes unless we accept. Our answer goes
-- back to the host, and the record stays with our claims on that host (Debt board page).
StaticPopupDialogs["BILGEWATERCASINO_SETTLE"] = {
  text = "%s",
  button1 = "Accept",
  button2 = "Reject",
  OnAccept = function(_, data) if data then ns.SettleAnswer(data, true) end end,
  OnCancel = function(_, data, reason) if data and reason == "clicked" then ns.SettleAnswer(data, false) end end,
  timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
}

local function heldBy(host)
  local s = S()
  if s and not s.practice and s.partner == host then return s.balance or 0 end
  return ns.Board and ns.Board.Holds and ns.Board.Holds(host) or 0
end

function ns.SettleOffer(sender, id, delta, reason)
  id, delta = tonumber(id), tonumber(delta)
  if not id or not delta or delta == 0 or delta ~= math.floor(delta) then return end
  local held = heldBy(sender)
  local sd = S()
  local disp = sd and not sd.practice and sd.partner == sender and sd.dispute
  if disp then held = disp.host end -- the correction is to the house's figure
  if not knownHost(sender) then
    -- a stranger: no popup (it would read like free gold), one log line a minute at most
    local now = GetTime()
    if not strangerAdj[sender] or now - strangerAdj[sender] > 60 then
      if strangerAdj.n and strangerAdj.n > 200 then strangerAdj = {} end -- keep it small
      strangerAdj.n = (strangerAdj.n or 0) + 1
      strangerAdj[sender] = now
      ns.Log("%s sent a balance correction, but you have no table or debt board record with them: ignored.", sender)
    end
    return
  end
  if not myHost(sender) and delta < 0 then return end -- they hold nothing of ours to correct
  ns.db.myClaims = ns.db.myClaims or {}
  local c = ns.db.myClaims[sender] or {}
  ns.db.myClaims[sender] = c
  local old = c.settle
  if old and old.id == id and old.state ~= "offered" then
    -- we already answered this one (our answer may have been lost): say it again
    if old.state == "accepted" then send(sender, "ADJA", id, delta) else send(sender, "ADJR", id) end
    return
  end
  reason = tostring(reason or ""):sub(1, 60)
  c.settle = { id = id, delta = delta, reason = reason, t = time(), state = "offered" }
  local after = math.max(0, held + delta)
  ns.Log("%s proposes a correction to your balance: %s (%s). %s -> %s if you accept.", sender,
    ns.SettleText(c.settle), reason, ns.Money(held, true), ns.Money(after, true))
  ns.Print("|cffffd100%s proposes a correction to your balance with them:|r %s (%s). Accept or reject it in the popup.",
    ns.ShortName(sender), ns.SettleText(c.settle), reason)
  local txt = ((disp and ("|cffff4040Your books disagree: theirs says " .. ns.Money(disp.host) .. ", yours " .. ns.Money(disp.mine) .. ".|r\n\n") or "")
    .. "%s proposes a correction to your balance with them:\n\n|cffffd100%s|r  (%s)\n\nYour balance there: %s -> %s.\n\nAccept only if that's right. If you reject it, nothing changes and it stays disputed on both sides.")
    :format(ns.ShortName(sender), ns.SettleText(c.settle), reason, ns.Money(held), ns.Money(after))
  -- a correction the dispute resolver worked out the same way on this side is taken
  -- without asking (Dispute.lua); anything else waits for the player
  if ns.DisputeAutoAccept and ns.DisputeAutoAccept(sender, c.settle) then return ns.SettleAnswer(sender, true) end
  local dialog = StaticPopup_Show("BILGEWATERCASINO_SETTLE", txt)
  if dialog then dialog.data = sender end
  ns.Fire("BOARD_CHANGED", sender)
end

-- The dispute freeze, for both sides (and the dispute resolver).
function ns.DisputeOpen(house, player)
  if house == ns.Me() then
    local a = ns.db.house.accounts[player]
    return a and a.dispute ~= nil or false
  end
  local s = S()
  if s and not s.practice and s.partner == house and s.dispute then return true end
  return false
end
function ns.DisputeMark(house, player, why)
  if house == ns.Me() then
    local a = ns.db.house.accounts[player]
    if a and not a.dispute then
      a.dispute = { t = time(), why = why or "marked", house = a.balance }
      send(player, "DSP", 0, a.balance, "the house: " .. tostring(why or ""):gsub("[|~]", " "))
      ns.Fire("HOUSE_CHANGED") ns.Fire("DISPUTE_CHANGED", player)
    end
    return
  end
  local s = S()
  if s and s.partner == house and not s.dispute then
    s.dispute = { mine = s.balance, host = (s.hostView and s.hostView.bal) or s.balance, t = time(), why = why or "marked" }
    send(house, "DSP", s.dispute.mine, s.dispute.host, tostring(why or ""):gsub("[|~]", " "))
    ns.Fire("SESSION_CHANGED") ns.Fire("DISPUTE_CHANGED", house)
  end
end
function ns.DisputeClear(house, player, why)
  if house == ns.Me() then
    local a = ns.db.house.accounts[player]
    if a and a.dispute then
      a.dispute = nil
      ns.Log("Dispute with %s cleared (%s).", player, why or "")
      ns.Fire("HOUSE_CHANGED") ns.Fire("DISPUTE_CHANGED", player)
    end
    return
  end
  local s = S()
  if s and s.partner == house and s.dispute then
    s.dispute = nil
    send(house, "DSPX", s.balance)
    ns.Log("Dispute with %s cleared (%s).", house, why or "")
    ns.Print("|cff40ff40Your books and %s's agree again|r (%s). Play is open.", ns.ShortName(house), why or "")
    ns.Fire("SESSION_CHANGED") ns.Fire("DISPUTE_CHANGED", house)
  end
end

-- The house says it booked the correction we accepted. If our side hasn't booked it yet
-- (we were away from the table: the debt board follows its signed statement), book it
-- now, then acknowledge: only then is it complete on both sides.
function ns.SettleBooked(host, id, delta)
  local c = ns.db.myClaims and ns.db.myClaims[host]
  local st = c and c.settle
  id, delta = tonumber(id), tonumber(delta)
  if not st or st.id ~= id or st.delta ~= delta then return end
  if st.state == "accepted" and not st.booked then
    st.booked = true
    local s = S()
    if s and not s.practice and s.partner == host then
      if s.dispute then
        -- a correction to a disputed account brings ours to the house's figure after it
        s.balance = math.max(0, s.dispute.host + delta)
      else
        s.balance = math.max(0, s.balance + delta)
      end
      if delta < 0 and s.payWait and s.payWait.amount == -delta then s.payWait = nil end
      ns.Fire("SESSION_CHANGED")
    end
    if delta < 0 and ns.Board then ns.Board.Paid(host, -delta) end
    ns.Log("%s booked the correction you accepted: %s (%s).", host, ns.SettleText(st), st.reason)
    ns.Print("Correction with %s booked: %s.", ns.ShortName(host), ns.SettleText(st))
  end
  if st.booked or st.state == "complete" then
    st.state = "complete"
    send(host, "ADJK", id)
    local s = S()
    if s and s.partner == host and s.dispute then ns.DisputeClear(host, ns.Me(), "a correction you both accepted") end
    ns.Fire("BOARD_CHANGED", host)
  end
end

-- yes: accept the host's correction (the balance follows when its signed BAL arrives).
function ns.SettleAnswer(host, yes)
  local c = ns.db.myClaims and ns.db.myClaims[host]
  local st = c and c.settle
  if not st or st.state ~= "offered" then return end
  st.state, st.done = yes and "accepted" or "disputed", time()
  if yes then send(host, "ADJA", st.id, st.delta) else send(host, "ADJR", st.id) end
  ns.Log("You %s %s's correction %s (%s).", yes and "accepted" or "rejected", host, ns.SettleText(st), st.reason)
  ns.Print("You %s %s's correction %s.%s", yes and "accepted" or "rejected", ns.ShortName(host), ns.SettleText(st),
    yes and "" or " It stays disputed; your balance there is unchanged.")
  ns.Fire("BOARD_CHANGED", host)
end

-- An offer the other addon hasn't answered within a few seconds: the trade note says so,
-- plainly (their addon is off, out of date, or they're not running it).
ns.ANSWER_SECONDS = 4
function ns.WatchAnswer(partner, role)
  C_Timer.After(ns.ANSWER_SECONDS + 0.5, function()
    if ns.trade and ns.trade.partner == partner then ns.Fire("TRADE_SHOW", role, partner) end
  end)
end

local function unitFor(name)
  if UnitExists("target") and ns.FullName(ns.UnitFull("target")) == name then return "target" end
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  local kind = IsInRaid and IsInRaid() and "raid" or "party"
  for i = 1, n do
    local u = kind .. i
    if UnitExists(u) and ns.FullName(ns.UnitFull(u)) == name then return u end
  end
  return nil
end

-- Opens a trade with name if they're targeted or in the group and close enough.
-- Returns true when the trade was asked for.
function ns.OpenTrade(name)
  local unit = unitFor(name)
  if not unit then
    ns.Print("Target %s (or group with them) and click again, or open a trade with them yourself.", ns.ShortName(name))
    return false
  end
  -- out of trade range the client just does nothing: say why instead
  -- (index 2 is trade distance)
  if CheckInteractDistance then
    local ok, near = pcall(CheckInteractDistance, unit, 2)
    if ok and not near then
      ns.Print("%s is too far away to trade. Move closer and click again.", ns.ShortName(name))
      return false
    end
  end
  InitiateTrade(unit)
  return true
end

-- Put the agreed gold in the trade window. It goes in a moment after the window opens
-- (the gold box may not take it inside TRADE_SHOW) and only if the same trade with the
-- same partner is still open; then it's read back. If the client didn't take it, the
-- trade note says to enter it by hand and offers REFILL. Never accepts the trade, and
-- never types over an amount the player already put in themselves (force: REFILL).
ns.FILL_DELAY = 0.15
ns.tradeSeq = 0
function ns.FillTrade(partner, amount, force)
  local t = ns.trade
  if not (t and t.partner == partner and amount and amount > 0) then return end
  t.fillWant, t.fillOK, t.fillHave = amount, nil, nil
  local seq = t.seq
  C_Timer.After(ns.FILL_DELAY, function()
    local cur = ns.trade
    if cur ~= t or cur.seq ~= seq or cur.partner ~= partner or cur.fillWant ~= amount then return end
    local have = (GetPlayerTradeMoney and GetPlayerTradeMoney()) or 0
    if SetTradeMoney and (force or have == 0) then pcall(SetTradeMoney, amount) end
    ns.CheckTradeFill()
  end)
end

-- Compare the gold on our side of the trade with what was agreed (and refresh the note).
function ns.CheckTradeFill()
  local t = ns.trade
  if not t then return end
  t.playerMoney = (GetPlayerTradeMoney and GetPlayerTradeMoney()) or 0
  t.targetMoney = (GetTargetTradeMoney and GetTargetTradeMoney()) or 0
  if t.fillWant then
    t.fillHave = t.playerMoney
    local ok = t.fillHave == t.fillWant
    if t.fillOK ~= false and not ok then
      ns.Log("Trade with %s: the gold box shows %s, the agreed amount is %s.", t.partner, ns.Money(t.fillHave, true), ns.Money(t.fillWant, true))
    end
    t.fillOK = ok
  end
  ns.Fire("TRADE_FILL", t)
end

-- The note's REFILL button: try the agreed amount again.
function ns.RefillTrade()
  local t = ns.trade
  if t and t.fillWant then ns.FillTrade(t.partner, t.fillWant, true) end
end

local function snapshotTrade()
  local t = ns.trade
  if not t then return end
  t.playerMoney = GetPlayerTradeMoney() or 0
  t.targetMoney = GetTargetTradeMoney() or 0
  -- gold traded alongside items is a purchase, not a deposit or payout
  t.items = false
  for i = 1, 6 do
    if (GetTradePlayerItemLink and GetTradePlayerItemLink(i)) or (GetTradeTargetItemLink and GetTradeTargetItemLink(i)) then
      t.items = true
      break
    end
  end
end
ns.SnapshotTrade = snapshotTrade

-- The agreements that cover a trade with partner, as they stand now.
local function agreementsWith(partner)
  local s, H = S(), ns.db.house
  local seat = s and not s.practice and s.partner == partner and s or nil
  local pd = seat and fresh(seat.pendingDeposit) or nil
  local pp = fresh(H.pendingPayout)
  if pp and pp.name ~= partner then pp = nil end
  return seat, pd, pp, intentOf(partner, "dep"), intentOf(partner, "pay")
end

local function onTradeShow()
  local partner = ns.FullName(ns.UnitFull("NPC"))
  ns.trade = nil
  if not partner then return end
  local seat, pd, pp, inDep, inPay = agreementsWith(partner)
  local acct = ns.HouseAccountFor(partner)
  if not (seat or acct or pd or pp or inDep or inPay or myHost(partner)) then return end
  ns.tradeSeq = ns.tradeSeq + 1
  ns.trade = { partner = partner, playerMoney = 0, targetMoney = 0, seq = ns.tradeSeq }
  -- fill in the gold only for an offer the other addon has accepted
  if pd and pd.acked then ns.FillTrade(partner, pd.amount) elseif pp and pp.acked then ns.FillTrade(partner, pp.amount) end
  local role = (pp or (acct and not seat)) and "house" or "player"
  ns.Fire("TRADE_SHOW", role, partner)
  if (pd and not pd.acked) or (pp and not pp.acked) then ns.WatchAnswer(partner, role) end
end

-- A trade window closed without completing. A DEPOSIT or PAY OUT offer covers one trade
-- window: once that window is cancelled the offer is gone, on both clients, so a later
-- ordinary trade between the same two players can't be booked on the strength of it
-- (owner, 2026-12-08: gold counts only when both addons agreed on that exact trade).
-- Mail offers (mdep/mpay) are left alone.
local function dropAgreements(partner)
  local s, H = S(), ns.db.house
  local seat = s and not s.practice and s.partner == partner and s or nil
  local pd = seat and fresh(seat.pendingDeposit)
  local pp = fresh(H.pendingPayout)
  if pp and pp.name ~= partner then pp = nil end
  if seat then seat.pendingDeposit = nil end
  if H.pendingPayout and H.pendingPayout.name == partner then H.pendingPayout = nil end
  local i = ns.tradeIntent[partner]
  if i then i.dep, i.pay = nil, nil end
  if pd or pp then
    ns.Print("Trade with %s cancelled, so the %s of %s is called off. Press %s again to retry.", ns.ShortName(partner),
      pd and "deposit" or "payout", ns.Money(pd and pd.amount or pp.amount), pd and "DEPOSIT" or "PAY OUT")
    ns.Fire(pd and "SESSION_CHANGED" or "HOUSE_CHANGED")
  end
end

-- Say plainly that a trade wasn't booked, and why.
local function notBooked(t, why, hint)
  ns.Log("Trade with %s NOT booked at any table (%s): you gave %s, got %s.", t.partner, why,
    ns.Money(t.playerMoney, true), ns.Money(t.targetMoney, true))
  ns.Print("|cffff8040That trade with %s wasn't counted at the table:|r %s. %s", ns.ShortName(t.partner), why,
    hint or "If it was meant for the table, trade the gold back and use DEPOSIT, CASH OUT or PAY OUT, then accept the trade the addon fills in.")
  ns.Fire("TRADE_UNBOOKED", t.partner, why)
end

local function tradeComplete()
  local t = ns.trade
  if not t then return end
  ns.trade = nil
  local seat, pd, pp, inDep, inPay = agreementsWith(t.partner)
  -- every agreement with this partner is used up by the trade, booked or not
  local s, H = S(), ns.db.house
  if seat then seat.pendingDeposit = nil end
  if pp then H.pendingPayout = nil end
  ns.tradeIntent[t.partner] = nil
  local gave, got = t.playerMoney or 0, t.targetMoney or 0
  if gave == 0 and got == 0 then return end
  local any = pd or pp or inDep or inPay
  if t.items then
    if any then notBooked(t, "it had items in it", "Trade the gold on its own to move it to or from the table.")
    else ns.Log("Trade with %s had items in it: a private trade, not booked.", t.partner) end
    return
  end
  if gave > 0 and got > 0 then return notBooked(t, "gold went both ways in one trade") end
  local amount = gave > 0 and gave or got
  -- what we agreed, for gold going this way
  local kind, agreed, acked
  if gave > 0 then
    if pd then kind, agreed, acked = "player dep", pd.amount, pd.acked
    elseif pp then kind, agreed, acked = "house pay", pp.amount, pp.acked end
  else
    if inDep then kind, agreed, acked = "house dep", inDep.amount, true
    elseif inPay then kind, agreed, acked = "player pay", inPay.amount, true end
  end
  if not kind then
    if any or seat or ns.HouseAccountFor(t.partner) then
      return notBooked(t, ("no %s was set up for gold going this way, so it's a private trade"):format(gave > 0 and "deposit or payout" or "deposit or payout"))
    end
    return
  end
  local short = (kind == "player dep" or kind == "house dep") and "dep" or "pay"
  t.tt = { kind = short, agreed = false, booked = false, role = kind:match("^house") and "house" or "player" }
  if not acked then
    local who = kind == "house pay" and "the player's" or "the house's"
    return notBooked(t, who .. " addon never accepted the offer (out of date, or not running?)",
      kind == "house pay" and ("If you meant it as their payout, type |cffffd100/bilgewater house paid " .. ns.ShortName(t.partner) .. " " .. amount .. "|r to propose booking it. It counts only if they accept.") or nil)
  end
  if amount ~= agreed then
    return notBooked(t, ("the agreed amount was %s but %s moved"):format(ns.Money(agreed), ns.Money(amount)))
  end
  t.tt.agreed = true
  t.tt.booked = kind ~= "player pay" -- (a payout to us counts once the house books it)
  if kind == "player pay" then
    -- this client saw the agreed payout go through: only that lets a host's later "paid"
    -- figure lower what we hold with it (Board.lua AwayMessage, CashAck; audit 2026-12-18)
    local c = ns.db.myClaims and ns.db.myClaims[t.partner]
    if c and c.payOK and c.payOK.amount == amount then c.payOK.traded = true end
  end
  if kind == "house dep" then return ns.HouseTradeDone(t.partner, amount) end
  if kind == "house pay" then return ns.HouseTradeDone(t.partner, -amount) end
  -- our own seat (or a host that still holds our gold after we left)
  if not seat then
    ns.Log("Trade payout of %s from %s (you'd left their table): their signed balance follows.", ns.Money(amount, true), t.partner)
    ns.Print("%s paid you %s.", ns.ShortName(t.partner), ns.Money(amount))
    return
  end
  if kind == "player pay" then
    -- A payout counts when the house books it (its BAL "pay" follows at once). If the
    -- house never heard us accept, it doesn't book it, so this client mustn't either: until
    -- then the PAY OUT is shown as waiting, not taken off (audit leftover, 2026-12-08).
    seat.payWait = { amount = amount, t = GetTime() }
    seat.localAt, seat.tradeAt = GetTime(), GetTime()
    local early = seat.payEarly
    seat.payEarly = nil
    if early and early.amount == amount and GetTime() - early.t < 30 then
      ns.BookPayWait(seat) -- the house's BAL got here before our own "Trade complete"
    else
      ns.Log("Trade with %s: payout of %s received; waiting for the house to book it.", seat.partner, ns.Money(amount, true))
      ns.Print("Received %s from %s. Waiting for the house to book the payout.", ns.Money(amount), ns.ShortName(seat.partner))
    end
    C_Timer.After(5, function() if ns.db.session == seat then ns.SyncCheck("after a trade") end end)
    ns.Fire("SESSION_CHANGED")
    return
  end
  local delta = amount
  seat.balance = math.max(0, seat.balance + delta)
  seat.localAt, seat.tradeAt = GetTime(), GetTime()
  ns.Log("Trade with %s: %s %s. Balance %s.", seat.partner, delta > 0 and "deposit" or "payout",
    ns.Money(amount, true), ns.Money(seat.balance, true))
  ns.Print("%s %s. Balance: %s", delta > 0 and "Deposited" or "Paid out", ns.Money(amount), ns.Money(seat.balance))
  -- the house's BAL should say the same; ask anyway once it has had time to book it
  C_Timer.After(5, function() if ns.db.session == seat then ns.SyncCheck("after a trade") end end)
  ns.Fire("SESSION_CHANGED")
end

-- Every finished trade with a table partner, booked or not, for the dispute resolver
-- (Dispute.lua): ns.Fire("TABLE_TRADE", partner, { role = "house"|"player" (ours),
-- kind = "dep"|"pay"|"private", amount, agreed, booked, gave, got, t }).
local function onTradeComplete()
  local t = ns.trade
  if not t then return end
  tradeComplete()
  local gave, got = t.playerMoney or 0, t.targetMoney or 0
  if gave == 0 and got == 0 then return end
  local s = S()
  local tt = t.tt or { kind = "private", agreed = false, booked = false,
    role = (s and not s.practice and s.partner == t.partner) and "player" or (ns.db.house.accounts[t.partner] and "house" or "player") }
  tt.amount, tt.gave, tt.got, tt.t = gave > 0 and gave or got, gave, got, time()
  ns.Fire("TABLE_TRADE", t.partner, tt)
end

-- A trade that finishes while the HOUSE is reloading (audit leftover, 2026-12-08). The
-- reload drops the trade window and every accepted offer (they live for this login only),
-- so the house never saw "Trade complete" and booked nothing, while the player's client
-- booked it. On the way out we note our gold, the open trade and the agreements in force;
-- on the way back in, if our gold moved by exactly one agreed amount with the partner whose
-- trade window was open, that trade went through: book it, as it would have been. Anything
-- less certain is not booked: the host is shown the exact command to book it by hand.
function ns.NoteAtLogout()
  local H = ns.db and ns.db.house
  if not H or H.practice then return end
  local t = ns.trade
  local r = { t = time(), money = GetMoney(), deps = {} }
  if t then r.trade = { partner = t.partner, items = t.items or nil } end
  for name, i in pairs(ns.tradeIntent) do
    local d = fresh(i.dep)
    if d then r.deps[#r.deps + 1] = { name = name, amount = d.amount } end
  end
  local pp = fresh(H.pendingPayout)
  if pp and pp.acked then r.pay = { name = pp.name, amount = pp.amount } end
  if r.trade or #r.deps > 0 or r.pay then H.atLogout = r else H.atLogout = nil end
end

function ns.CheckReloadTrade()
  local H = ns.db and ns.db.house
  local r = H and H.atLogout
  if not r then return end
  H.atLogout = nil
  if type(r.t) ~= "number" or type(r.money) ~= "number" or time() - r.t > ns.AGREE_SECONDS then return end
  local delta = GetMoney() - r.money
  if delta == 0 then return end
  local hits = {}
  if delta > 0 then
    for _, d in ipairs(r.deps or {}) do if d.amount == delta then hits[#hits + 1] = { name = d.name, delta = delta } end end
  elseif r.pay and r.pay.amount == -delta then
    hits[1] = { name = r.pay.name, delta = delta }
  end
  local hit = #hits == 1 and hits[1]
  local function cmd(name, d)
    return ("|cffffd100/bilgewater house %s %s %d|r"):format(d > 0 and "received" or "paid", ns.ShortName(name), math.abs(d))
  end
  if hit and r.trade and r.trade.partner == hit.name and not r.trade.items and H.accounts[hit.name] then
    ns.Log("A trade with %s finished while this client was reloading: gold moved by exactly the agreed %s %s. Booked.",
      hit.name, hit.delta > 0 and "deposit of" or "payout of", ns.Money(math.abs(hit.delta), true))
    ns.Print("A trade with %s finished while you were reloading (exactly the agreed %s). Booked now.", ns.ShortName(hit.name),
      ns.Money(math.abs(hit.delta)))
    ns.HouseTradeDone(hit.name, hit.delta)
    ns.Fire("TABLE_TRADE", hit.name, { role = "house", kind = hit.delta > 0 and "dep" or "pay", amount = math.abs(hit.delta), agreed = true, booked = true,
      gave = hit.delta < 0 and -hit.delta or 0, got = hit.delta > 0 and hit.delta or 0, t = time(), reload = true })
    return
  end
  -- not sure enough to book it: say what we saw, and how to book it if it was a table trade
  local lines = {}
  for _, h in ipairs(hits) do lines[#lines + 1] = cmd(h.name, h.delta) end
  if #lines == 0 then
    -- what actually moved, against whoever had an offer open for gold going that way
    if delta > 0 then for _, d in ipairs(r.deps or {}) do lines[#lines + 1] = cmd(d.name, delta) end
    elseif r.pay then lines[#lines + 1] = cmd(r.pay.name, delta) end
  end
  if #lines == 0 then return end -- only a trade window with no agreement: a private trade
  ns.Log("Gold changed by %s%s while this client was reloading, with a table offer open. Not booked (%s).",
    delta > 0 and "+" or "-", ns.Money(math.abs(delta), true),
    hit and "the trade window wasn't open with them" or "it isn't exactly one agreed amount")
  ns.Print("|cffff8040Your gold changed by %s%s while you were reloading, with a table offer open.|r It wasn't booked. If a table trade went through, propose booking it (they must accept): %s",
    delta > 0 and "+" or "-", ns.Money(math.abs(delta)), table.concat(lines, "  or  "))
end

-- Every two minutes: seated (or stood up with gold there), check the balance with the
-- house; still waiting for a seat after a reload, ask again. A house that is offline
-- (our whisper bounced) is left alone for ten minutes, so chat doesn't fill with bounces.
ns.OFFLINE_RETRY = 600
function ns.SyncTick()
  local s = S()
  if s and not s.practice and not (s.hostOffline and GetTime() - s.hostOffline < ns.OFFLINE_RETRY) then
    s.hostOffline = nil
    if s.seated or (s.seated == false and (s.balance or 0) > 0) then
      ns.SyncCheck("regular check")
    elseif s.seated == nil then
      ns.Resume()
    end
  end
  C_Timer.After(ns.SYNC_EVERY, ns.SyncTick)
end

-- Records are per character (Core.lua ns.PER_CHAR). A renamed character (same GUID, new
-- name) takes its records along, with a warning: players know it by the old name, and
-- its statements are signed with the name, so they should settle up under the old one.
function ns.CheckCharacter()
  local db = BilgewaterCasinoDB
  local c = ns.CharRecord()
  local me = ns.Me()
  local guid = UnitGUID and UnitGUID("player")
  if guid and c.guid == nil then
    local empty = not c.session and not next(c.house.accounts) and not next(c.myClaims or {})
    for name, o in pairs(db.chars or {}) do
      if name ~= me and o.guid == guid and empty then
        for k in pairs(ns.PER_CHAR) do c[k] = o[k] end
        db.chars[name] = nil
        ns.Print("|cffff8040This character was %s.|r Its house and table records came along, but players and hosts know it by the old name: settle balances with them before playing on.", name)
        ns.Log("Renamed from %s: records moved to %s.", name, me)
        break
      end
    end
    c.guid = guid
  end
  for _, note in ipairs(db.charNotes or {}) do ns.Print("|cffffd040%s|r", note) ns.Log("%s", note) end
  db.charNotes = nil
end

-- Our whisper to the house bounced: it's offline.
local bounce
ns.On("SYSTEM_MESSAGE", function(msg)
  local s = S()
  if not s or s.practice or type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
  bounce = bounce or ("^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
  local who = msg:match(bounce)
  if who and ns.SameName(ns.FullName(who), s.partner) then
    if not s.hostOffline then ns.Log("%s is offline (a message to them bounced).", s.partner) end
    if not s.offlineTold then -- once a spell offline (the retry every ten minutes stays quiet)
      s.offlineTold = true
      ns.Print("%s is offline. Your seat and your %s balance there are kept: you'll sit back down when they log in.",
        ns.ShortName(s.partner), ns.Money(s.balance or 0))
    end
    s.hostOffline = GetTime()
    s.chkAsked = nil
    ns.Fire("SESSION_CHANGED")
  end
end)

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_ADDON", "TRADE_SHOW", "TRADE_CLOSED", "TRADE_MONEY_CHANGED",
  "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE", "PLAYER_MONEY", "CHAT_MSG_SYSTEM", "PLAYER_TARGET_CHANGED",
  "GROUP_ROSTER_UPDATE", "UPDATE_MOUSEOVER_UNIT", "PLAYER_LOGOUT" }) do
  frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "ADDON_LOADED" and a1 == ADDON then
    ns.InitDB()
    C_ChatInfo.RegisterAddonMessagePrefix(ns.PREFIX)
    local s = S()
    if s and s.practice then -- the pretend house doesn't survive a reload
      ns.db.session, s = nil, nil
    end
    local cut = s and ((s.pending and not s.pending.dealt and s.pending) or s.cancelled)
    if cut then
      -- a spin the reload cut off: its reveal goes with our rejoin, so the house can settle it
      s.lastReveal = { n = cut.n, e = cut.secret }
      s.cancelled = nil
    end
    -- offers to trade or mail are for this login only; the clock below starts again
    if s then s.payWait = nil s.payEarly = nil end
    if s then s.pending = nil s.seated = nil s.pendingDeposit = nil s.localAt = 0 s.tradeAt = nil s.chkAsked = nil s.settleToken = nil s.offlineTold = nil end
    if ns.db.house then ns.db.house.pendingPayout = nil end
    ns.Fire("LOADED")
  elseif event == "PLAYER_LOGIN" then
    -- Before v0.20.0 the addon was "Gallywix's Emporium" (folder GallywixEmporium, and before
    -- v0.15.4 GallywixKettles). An old copy still installed would load beside this one and
    -- answer the same /casino command: switch it off and ask the player to delete it.
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local disable = (C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn
    for _, oldName in ipairs({ "GallywixEmporium", "GallywixKettles" }) do
      if isLoaded and ADDON ~= oldName and isLoaded(oldName) then
        if disable then pcall(disable, oldName) end
        ns.Print("|cffff4040An old copy (the %s folder) is still installed.|r It's switched off now: delete that folder from Interface\\AddOns and type /reload.", oldName)
      end
    end
    ns.CheckCharacter()
    -- once gold has settled after the login, look for a trade our reload missed
    C_Timer.After(2, ns.CheckReloadTrade)
    C_Timer.After(5, ns.Resume)
    C_Timer.After(ns.SYNC_EVERY, ns.SyncTick)
    ns.Fire("LOGIN")
  elseif event == "CHAT_MSG_ADDON" then
    -- the per-sender gate (Core.lua ns.Admit) may hold it for a moment, never drops a partner's
    if a1 == ns.PREFIX and ns.Admit(a1, a2, a3, a4, onAddonMessage) then onAddonMessage(a1, a2, a3, a4) end
  elseif event == "TRADE_SHOW" then
    ns.SeeUnit("NPC")
    onTradeShow()
  elseif event == "PLAYER_TARGET_CHANGED" then
    ns.SeeUnit("target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    ns.SeeUnit("mouseover")
  elseif event == "GROUP_ROSTER_UPDATE" then
    local raid = IsInRaid and IsInRaid()
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do ns.SeeUnit((raid and "raid" or "party") .. i) end
  elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
    snapshotTrade()
    if event == "TRADE_MONEY_CHANGED" then ns.CheckTradeFill() end
  elseif event == "UI_INFO_MESSAGE" then
    local msg = type(a1) == "string" and a1 or a2
    if msg == ERR_TRADE_COMPLETE then onTradeComplete() end
  elseif event == "TRADE_CLOSED" then
    ns.Fire("TRADE_CLOSED")
    -- The "trade complete" message can arrive just after the window closes. If it still
    -- hasn't by then, the trade was cancelled and its offers die with it.
    local t = ns.trade
    C_Timer.After(2, function()
      if t and ns.trade == t then
        ns.trade = nil
        dropAgreements(t.partner)
      end
    end)
  elseif event == "PLAYER_MONEY" then
    ns.Fire("MONEY_CHANGED")
  elseif event == "PLAYER_LOGOUT" then
    ns.NoteAtLogout()
  elseif event == "CHAT_MSG_SYSTEM" then
    ns.Fire("SYSTEM_MESSAGE", a1)
  end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

-- /bilgewater is the main command; /casino is a short alias.
SLASH_BILGEWATERCASINO1, SLASH_BILGEWATERCASINO2 = "/bilgewater", "/casino"
SlashCmdList.BILGEWATERCASINO = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "rotate-key" or cmd == "rotatekey" then
    return ns.Keys and ns.Keys.Command(rest)
  end
  if cmd == "icons" then
    -- which symbols fall back from their first-choice icon on this client
    if not GetFileIDFromPath then return ns.Print("This client can't check icon files.") end
    local function has(p) return GetFileIDFromPath(p) or GetFileIDFromPath(p .. ".blp") end
    local short, none, total = {}, {}, 0
    for _, id in ipairs(ns.GAME_ORDER) do
      local G = ns.GAMES[id].engine
      for _, t in ipairs({ G.Symbols, G.BonusSyms, G.JudgeSyms }) do
        for _, s in pairs(t or {}) do
          local list = type(s) == "table" and s.icons
          if list then
            total = total + 1
            if not has(list[1]) then
              local alt
              for i = 2, #list do if has(list[i]) then alt = list[i] break end end
              local line = ("%s %s: %s -> %s"):format(id, s.name or "?", (list[1]:gsub("^.*\\", "")), alt and (alt:gsub("^.*\\", "")) or "NONE")
              if alt then short[#short + 1] = line else none[#none + 1] = line end
            end
          end
        end
      end
    end
    ns.Print(("Icons: %d symbols, %d use a fallback, %d have none."):format(total, #short, #none))
    for _, l in ipairs(none) do ns.Print("|cffff4040" .. l .. "|r") end
    for _, l in ipairs(short) do ns.Print(l) end
    return
  end
  if cmd == "sigmem" then
    -- how much memory signing really keeps, and what one sign / verify costs
    if not F.CanSign() then return ns.Print("Signing isn't loaded (a full client restart loads it).") end
    local function mem() collectgarbage("collect") UpdateAddOnMemoryUsage() return GetAddOnMemoryUsage(ADDON) end
    local before = mem()
    local t0 = debugprofilestop()
    local _, pk = F.MyKey()
    local sig = F.SignHex("BILGEWATER-SIGMEM")
    local t1 = debugprofilestop()
    local ok = F.VerifyHex(pk, "BILGEWATER-SIGMEM", sig)
    local t2 = debugprofilestop()
    local k0 = collectgarbage("count")
    for _ = 1, 5 do F.VerifyHex(pk, "BILGEWATER-SIGMEM", sig) end
    local garbage = (collectgarbage("count") - k0) / 5
    local after = mem()
    ns.Print("Signing memory: addon %.0f KB kept after a full collect (was %.0f). Sign %.1f ms, verify %.1f ms (%s), %.0f KB garbage per verify.",
      after, before, t1 - t0, t2 - t1, ok and "ok" or "FAILED", garbage)
    return
  end
  if cmd == "play" or cmd == "join" then
    local name = rest ~= "" and rest or (UnitIsPlayer("target") and ns.UnitFull("target"))
    ns.Invite(name)
  elseif cmd == "practice" or cmd == "test" then
    ns.StartPractice(tonumber(rest))
    ns.Fire("TOGGLE_UI", true)
  elseif cmd == "leave" or cmd == "end" then
    ns.EndSession()
  elseif cmd == "house" or cmd == "host" then
    if rest == "open" or rest == "on" then ns.SetHouseOpen(true)
    elseif rest == "close" or rest == "off" then ns.SetHouseOpen(false)
    elseif rest:match("^paid%s") then
      -- /bilgewater house paid <name> <copper> [reason]: propose taking gold off their balance
      -- (a payout the addon didn't count, a deposit it shouldn't have). They must accept it.
      local name, amt, why = rest:match("^paid%s+(.-)%s+(%d+)%s*(.-)$")
      if name then ns.HouseRecordPaid(ns.FullName(name), tonumber(amt), why)
      else ns.Print("Usage: /bilgewater house paid <name> <amount in copper> [reason]  (10000 = 1g). They must accept it.") end
    elseif rest:match("^received%s") then
      -- /bilgewater house received <name> <copper> [reason]: propose crediting a deposit that
      -- reached you but wasn't booked. They must accept it.
      local name, amt, why = rest:match("^received%s+(.-)%s+(%d+)%s*(.-)$")
      if name then ns.HouseRecordReceived(ns.FullName(name), tonumber(amt), why)
      else ns.Print("Usage: /bilgewater house received <name> <amount in copper> [reason]  (10000 = 1g). They must accept it.") end
    else ns.Fire("TOGGLE_MENU", "house") end
  elseif cmd == "payout" then
    -- names can be two words ("First Last"): the amount, if any, is the trailing number
    local name, amt = rest:match("^(.-)%s+(%d+)$")
    if not name then name, amt = rest:match("^(.-)%s*$"), "" end
    if name == "" then name = nil end
    if name then ns.HousePayout(ns.FullName(name), tonumber(amt)) else ns.Fire("TOGGLE_MENU", "house") end
  elseif cmd == "voices" then
    ns.db.noVoice = rest:lower() == "off"
    ns.Print("Voice lines are %s.", ns.db.noVoice and "off" or "on")
  elseif cmd == "version" or cmd == "ver" then
    ns.Print("Bilgewater Casino %s, protocol %d. Players and houses need the same build to sit together.", ns.BuildName(), ns.PROTOCOL)
  elseif cmd == "bug" or cmd == "report" then
    ns.ShowBugReport(rest)
  elseif cmd == "stats" then
    ns.Fire("TOGGLE_MENU", rest:lower():match("^house") and "hstats" or "stats", true)
  elseif cmd == "safe" or cmd == "trust" then
    ns.Fire("TOGGLE_MENU", "trust", true)
  elseif cmd == "verify" or cmd == "check" then
    ns.VerifyCommand(rest)
  elseif cmd == "flags" or cmd == "warnings" then
    if ns.TradeWatch then ns.TradeWatch.Slash(rest) end
  elseif cmd == "log" then
    local h = ns.db.history
    for i = math.max(1, #h - 15), #h do DEFAULT_CHAT_FRAME:AddMessage(h[i]) end
  elseif cmd == "menu" or cmd == "games" then
    ns.Fire("TOGGLE_MENU", cmd == "games" and "games" or nil)
  elseif cmd == "" or cmd == "show" then
    ns.Fire("TOGGLE_UI")
  else
    ns.Print("/bilgewater - the machine  |  /bilgewater menu - games, tables, your house, history and settings  |  /bilgewater safe - Is it safe?")
    ns.Print("/bilgewater play <name> - sit at someone's house  |  /bilgewater practice [house gold] - pretend gold  |  /bilgewater leave - your balance stays there")
    ns.Print("/bilgewater cashout [host] [copper] - ask for your gold back (seated or not)  |  /bilgewater cashout cancel <host>  |  /bilgewater debts  |  /bilgewater dispute <name> - compare books  |  /bilgewater flags [name] - mid-trade warnings")
    ns.Print("/bilgewater house open|close  |  /bilgewater house paid|received <name> <copper> [reason] - offer a correction they must accept  |  /bilgewater payout <name> [copper]  |  /bilgewater pit rake <0-3> - deathroll rake")
    ns.Print("/bilgewater net  |  /bilgewater chat <text>  |  /bilgewater netchat on|off  |  /bilgewater stats [house]  |  /bilgewater verify [n] - re-check a spin  |  /bilgewater log  |  /bilgewater voices on|off  |  /bilgewater bug [what happened]  |  /bilgewater version")
    ns.Print("/bilgewater rotate-key - a new signing key, handed over by the old one  |  /bilgewater rotate-key revoke - your key may have leaked  |  /bilgewater deny - records under an old key you did not sign")
  end
end
