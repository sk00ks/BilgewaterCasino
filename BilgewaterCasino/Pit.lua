-- Gadgetzan Deathroll at a house: the wire, the house's side and the player's side.
--
-- Fairness: a group commit-reveal. No client decides a roll, the house's included.
--   1. A seated player OPENs a round (mode, start, stake, seats) and others JOIN. Each sends
--      the hash of a fresh secret as it sits down (its commitment).
--   2. When the opener starts it (or the seats fill), the house LOCKs it: it books each stake
--      out of that player's balance (ledger entry "pits", signed and countersigned like any
--      entry), then sends everyone every seat's commitment and its signature over the round's
--      terms (G.LockText). Each client checks the signature and that its own commitment is in
--      it; only then does it reveal its secret, to the house alone.
--   3. When every secret is in (or after REVEAL_SECONDS), the house sends them all out. Every
--      client checks each one against its commitment and plays the round itself
--      (PitEngine.Play over the hash of the round id and all secrets): same secrets, same rolls.
--   4. The house books each winner's share (ledger entry "pitw"). Each player's client checks
--      that entry against the payout it worked out itself; a wrong or missing one is flagged
--      as a dispute (and frozen once the money code's freeze is there: ns.DisputeMark).
-- A seat whose secret never comes in cancels the round (#72): nobody rolls, its stake is shared
-- among the seats that revealed, who also get their own back. So walking away costs a seat its
-- stake and can never get anyone a second, different round. The house relays the secrets only
-- once all are in, so no player sees another's before sending its own.
--
-- Wire (own prefix, BWPIT, so older clients never see it). P = a seated player, H = the house.
--   P->H Q                                   what's on at the pit?
--   P->H OPEN|mode|start|stake|seats|commit|rules   open a round and sit in it
--   P->H JOIN|rid|commit|rules                sit in the open round
--   P->H LEAVE|rid                            stand up (only before it locks)
--   P->H GO|rid                               the opener starts it (2 or more seated)
--   P->H REV|rid|secret                       my secret, after the lock checked out
--   P->H BET|rid|seatName|amount|rules        a rail bet on a seat (Last Man only, not seated in the round)
--   H->P T|rid|state|mode|start|stake|rake|seats|opener|names|houseRake|rules   the pit as it stands (state none/open/locked/done);
--                                            houseRake: the rake the next round opens with
-- rules: P.RULES, the version of the round rules. 2 (2026-12-10, #72): a missing secret cancels
-- the round. Older clients send and show none (1: it re-rolled). A house plays only with
-- players on its rules, and a player only at a house on theirs, so nobody can be paid by
-- rules their client doesn't check.
--   H->P NO|reason                            an OPEN/JOIN/GO turned down
--   H->P LS|rid|i|name|commit                 seat i's commitment (before LOCK)
--   H->P RB|rid|bets|pool|mySeat|myAmount      the rail so far, and this player's own bet
--   H->P LB|rid|k|name|seat|amount            rail bet k as locked (before LOCK)
--   H->P LOCK|rid|n|sig|nbets                 the round is locked: n seats, nbets rail bets; sig over G.LockText
--   H->P RV|rid|i|secret                      seat i's secret (before DONE)
--   H->P DONE|rid|sig                         every secret sent; sig over G.ResultText
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F, G = ns.Fair, ns.PitEngine
local sha256 = ns.sha256
local floor = math.floor

local P = {}
ns.Pit = P
P.PREFIX = "BWPIT"
P.REVEAL_SECONDS = 60   -- after the lock, a secret not in by then cancels the round
P.OPEN_SECONDS = 600    -- an open round nobody starts is closed (nothing was booked yet)
P.PAY_SECONDS = 20      -- a winner's client waits this long for its payout entry before flagging it
P.RULES = 2             -- round rules version (see the wire notes above)
local OLD_RULES = "Deathroll rules changed: a missed reveal now cancels the round. Update Bilgewater Casino to play here."
local OLD_HOUSE = "This house runs the older Deathroll rules (a missed reveal re-rolled the round). Ask the host to update Bilgewater Casino."

---------------------------------------------------------------------------
-- The wire
---------------------------------------------------------------------------

local out, pumping = {}, false
local function rawSend(msg, to)
  local target = ns.WhisperTarget and ns.WhisperTarget(to) or to
  if type(target) == "string" and ns.whisperedAt then ns.whisperedAt[target:lower()] = GetTime() end
  local r = select(-1, C_ChatInfo.SendAddonMessage(P.PREFIX, msg, "WHISPER", target))
  return r ~= 3 and r ~= false -- 3: throttled
end
local function pump()
  local n = 0
  while out[1] and n < 10 do
    if not rawSend(out[1][1], out[1][2]) then break end
    table.remove(out, 1)
    n = n + 1
  end
  if out[1] then C_Timer.After(0.25, pump) else pumping = false end
end
local function clean(v) return (tostring(v == nil and "" or v):gsub("[|\n]", "/")) end
local function psend(to, ...)
  local parts = { ... }
  for i = 1, select("#", ...) do parts[i] = clean(parts[i]) end
  out[#out + 1] = { table.concat(parts, "|"):sub(1, 255), to }
  if not pumping then pumping = true pump() end
end
P.Send = psend

local function isHex(s, len) return type(s) == "string" and #s == len and not s:find("[^0-9a-f]") end
local function money(c) return ns.Money(c, true) end

---------------------------------------------------------------------------
-- The house's side
---------------------------------------------------------------------------

local function house() return ns.db and ns.db.house end
function P.HouseState(H)
  H = H or house()
  if not H then return nil end
  H.pit = H.pit or {}
  local st = H.pit
  st.rake = G.CleanRake(st.rake)
  st.n = st.n or 0
  st.past = st.past or {}
  return st
end

-- Gold the house holds for a locked round: the stakes, out of the players' balances but not
-- yet paid back. It belongs to the players, so it counts as owed (House.lua HouseOwed).
function ns.PitHeld(H)
  local st = H and H.pit
  local r = st and st.round
  if not r or r.state ~= "locked" then return 0 end
  local t = r.stake * #r.seats
  for _, b in ipairs(r.rail or {}) do t = t + b.amount end
  return t
end

local function seatOf(r, name)
  for i, s in ipairs(r.seats) do if s.name == name then return i, s end end
end
local function railOf(r, name)
  for k, b in ipairs(r.rail or {}) do if b.name == name then return k, b end end
end

-- Has a round's clock run out? GetTime() is the computer's uptime: it starts again from 0
-- when the computer restarts, so a round saved before a restart would never run out by it
-- alone and its stakes would stay held. The computer's clock (time(), saved with the
-- round) covers that case (#57).
local function overdue(at, t, secs)
  local now = GetTime()
  if at and (now - at > secs or now < at) then return true end
  return t ~= nil and time() - t > secs
end
P.Overdue = overdue

-- Everyone who should hear about the pit: the table's seated players and the round's seats.
local function audience(H, r)
  local list, seen = {}, {}
  for name, a in pairs(H.accounts) do if a.seated then list[#list + 1] = name seen[name] = true end end
  for _, s in ipairs(r and r.seats or {}) do if not seen[s.name] then list[#list + 1] = s.name seen[s.name] = true end end
  table.sort(list)
  return list
end

local function names(r)
  local t = {}
  for i, s in ipairs(r.seats) do t[i] = s.name end
  return table.concat(t, ",")
end

local function tableMsg(H, to)
  local st = P.HouseState(H)
  local r = st.round
  if not r then return psend(to, "T", "", "none", "", "", "", st.rake, "", "", "", st.rake, P.RULES) end
  psend(to, "T", r.id, r.state, r.mode, r.start, r.stake, r.rake, r.max, r.opener or "", names(r), st.rake, P.RULES)
end

local function broadcast(H)
  local st = P.HouseState(H)
  for _, name in ipairs(audience(H, st.round)) do tableMsg(H, name) end
  if ns.Fire then ns.Fire("PIT_CHANGED") end
end
P.HouseBroadcast = broadcast

local HP = {} -- handlers: player -> house
P.HouseHandlers = HP

local function acct(H, name)
  local a = H.accounts[name]
  if a and a.seated then return a end
end

function HP.Q(H, name)
  if not acct(H, name) then return end
  tableMsg(H, name)
  -- a seat that reloaded mid-round: send the lock (and the result) again
  local r = P.HouseState(H).round
  -- (a rail bettor too: its client checks its payout against the lock and result, #57)
  local inIt = r and (seatOf(r, name) or railOf(r, name))
  if inIt and (r.state == "locked" or r.state == "done") then P.SendLock(H, r, name) end
  if inIt and r.state == "done" then P.SendResult(H, r, name) end
end

local function refuse(name, why) psend(name, "NO", why) end

local function canStake(H, a, stake)
  if not ns.IsBet(stake) then return "that isn't a stake on the table" end
  if (H.maxBetCap or 0) > 0 and stake > H.maxBetCap then return "that's over the house's max bet (" .. money(H.maxBetCap) .. ")" end
  if a.pending then return "finish your spin first" end
  if a.dispute then return "your books and the house's disagree: settle that first (/bilgewater dispute)" end
  if a.balance < stake then return "your balance here is less than the stake" end
end

local function newRules(v) return (tonumber(v) or 1) >= P.RULES end

function HP.OPEN(H, name, mode, start, stake, seats, commit, rules)
  local a = acct(H, name)
  if not a then return end
  if not newRules(rules) then return refuse(name, OLD_RULES) end
  local st = P.HouseState(H)
  if st.round and (st.round.state == "open" or st.round.state == "locked") then return refuse(name, "a round is already open") end
  stake, start, seats = tonumber(stake), tonumber(start), tonumber(seats)
  if not G.IsMode(mode) or not G.IsStart(start) then return refuse(name, "unknown mode or start") end
  if not isHex(commit, 64) then return refuse(name, "bad commitment") end
  local why = canStake(H, a, stake)
  if why then return refuse(name, why) end
  seats = math.max(G.MIN_SEATS, math.min(G.MAX_SEATS, floor(seats or 2)))
  st.n = st.n + 1
  local rid = st.n .. "-" .. F.NewSecret():sub(1, 8)
  st.round = { id = rid, n = st.n, mode = mode, start = start, stake = stake, rake = st.rake, max = seats,
    opener = name, state = "open", at = GetTime(), t = time(), seats = { { name = name, commit = commit } } }
  ns.Log("Deathroll round %s opened by %s: %s from %d, stake %s, %d seats, rake %d%%.", rid, name, G.MODE_NAME[mode], start,
    money(stake), seats, st.rake)
  broadcast(H)
  if seats == 1 then P.HouseLock(H) end
end

function HP.JOIN(H, name, rid, commit, rules)
  local a = acct(H, name)
  if not a then return end
  if not newRules(rules) then return refuse(name, OLD_RULES) end
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "open" then return refuse(name, "that round isn't open any more") end
  if seatOf(r, name) then return tableMsg(H, name) end
  if not isHex(commit, 64) then return refuse(name, "bad commitment") end
  if #r.seats >= r.max then return refuse(name, "the round is full") end
  local why = canStake(H, a, r.stake)
  if why then return refuse(name, why) end
  r.seats[#r.seats + 1] = { name = name, commit = commit }
  if r.bets and r.bets[name] then r.bets[name] = nil end -- a seat can't also bet from the rail
  broadcast(H)
  if #r.seats >= r.max then P.HouseLock(H) end
end

function HP.LEAVE(H, name, rid)
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "open" then return end
  local i = seatOf(r, name)
  if not i then return end
  table.remove(r.seats, i)
  if #r.seats == 0 then
    r.state = "closed"
    P.HouseState(H).round = nil
  elseif r.opener == name then
    r.opener = r.seats[1].name
  end
  broadcast(H)
end

-- The rail: what's been bet, and each listener's own bet.
local function railMsg(H, r, to)
  local n, pool = 0, 0
  for _, b in pairs(r.bets or {}) do n, pool = n + 1, pool + b.amount end
  local mine = r.bets and r.bets[to]
  psend(to, "RB", r.id, n, pool, mine and mine.seat or "", mine and mine.amount or 0)
end
local function railBroadcast(H, r)
  for _, name in ipairs(audience(H, r)) do railMsg(H, r, name) end
end

function HP.BET(H, name, rid, seatName, amount, rules)
  local a = acct(H, name)
  if not a then return end
  if not newRules(rules) then return refuse(name, OLD_RULES) end
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "open" then return refuse(name, "bets are closed: the round isn't open") end
  if not G.RAIL_MODES[r.mode] then return refuse(name, "rail bets are for Last Man Standing rounds") end
  if seatOf(r, name) then return refuse(name, "you're playing in this round") end
  if not seatOf(r, seatName) then return refuse(name, "that player isn't in the round") end
  amount = tonumber(amount)
  local why = canStake(H, a, amount)
  if why then return refuse(name, why) end
  r.bets = r.bets or {}
  r.bets[name] = { name = name, seat = seatName, amount = amount }
  railBroadcast(H, r)
end

function HP.GO(H, name, rid)
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "open" then return end
  if r.opener ~= name then return refuse(name, "only the player who opened it can start it") end
  if #r.seats < G.MIN_SEATS then return refuse(name, "it needs at least two players") end
  P.HouseLock(H)
end

-- Send a seat the lock: every commitment, then the signature.
function P.SendLock(H, r, to)
  for i, s in ipairs(r.seats) do psend(to, "LS", r.id, i, s.name, s.commit) end
  for k, b in ipairs(r.rail or {}) do psend(to, "LB", r.id, k, b.name, b.seat, b.amount) end
  psend(to, "LOCK", r.id, #r.seats, r.lockSig or "", #(r.rail or {}))
end

function P.SendResult(H, r, to)
  for i, s in ipairs(r.seats) do
    if r.reveals[s.name] then psend(to, "RV", r.id, i, r.reveals[s.name]) end
  end
  psend(to, "DONE", r.id, r.resultSig or "")
end

local function book(H, name, kind, amount)
  local a = H.accounts[name]
  if not a or amount <= 0 then return end
  if kind == "pits" or kind == "pitb" then a.balance = a.balance - amount else a.balance = a.balance + amount end
  F.LedgerAppend(a, kind, 0, amount, 0)
  ns.Send(name, "BAL", a.balance, kind, amount, a.lh, a.lc)
  if ns.HouseSignHead then ns.HouseSignHead(H, name, a) end
end

-- Lock the open round: check every seat can still pay, book the stakes, send the lock.
function P.HouseLock(H)
  local st = P.HouseState(H)
  local r = st.round
  if not r or r.state ~= "open" then return end
  for i = #r.seats, 1, -1 do
    local s = r.seats[i]
    local a = acct(H, s.name)
    local why = not a and "you're not seated at the table" or canStake(H, a, r.stake)
    if why then
      table.remove(r.seats, i)
      refuse(s.name, "dropped from the round: " .. why)
    end
  end
  if #r.seats == 0 then st.round = nil return broadcast(H) end
  if r.opener and not seatOf(r, r.opener) then r.opener = r.seats[1].name end
  if #r.seats < G.MIN_SEATS then return broadcast(H) end
  -- the rail: bets on a seat still in it, from players who can still pay, in name order
  r.rail = {}
  for name, b in pairs(r.bets or {}) do
    local i = seatOf(r, b.seat)
    local a = acct(H, name)
    local why = not i and "the player you backed left the round" or not a and "you're not seated at the table" or canStake(H, a, b.amount)
    if why then refuse(name, "rail bet dropped: " .. why)
    else r.rail[#r.rail + 1] = { name = name, seat = i, amount = b.amount } end
  end
  G.SortBets(r.rail)
  r.state, r.lockAt, r.lockT, r.reveals = "locked", GetTime(), time(), {}
  r.lockText = G.LockText(H.practice and ns.PRACTICE_HOST or ns.Me(), r.id, r.mode, r.start, r.stake, r.rake, r.seats, r.rail)
  r.lockHash = sha256(r.lockText)
  r.lockSig = (not H.practice and F.CanSign()) and F.SignHex(r.lockText) or ""
  for _, s in ipairs(r.seats) do book(H, s.name, "pits", r.stake) end
  for _, b in ipairs(r.rail) do book(H, b.name, "pitb", b.amount) end
  ns.Log("Deathroll round %s locked: %d players at %s (pot %s). Lock %s", r.id, #r.seats, money(r.stake), money(r.stake * #r.seats), r.lockHash)
  broadcast(H)
  for _, name in ipairs(audience(H, r)) do P.SendLock(H, r, name) end
  local id = r.id
  C_Timer.After(P.REVEAL_SECONDS, function()
    local cur = P.HouseState(H).round
    if cur and cur.id == id and cur.state == "locked" then P.HouseFinish(H) end
  end)
  if ns.HouseLimitsChanged then ns.HouseLimitsChanged(H) end
end

function HP.REV(H, name, rid, secret)
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "locked" then return end
  local i, s = seatOf(r, name)
  if not i or r.reveals[name] then return end
  if type(secret) ~= "string" or G.Commit(secret) ~= s.commit then
    ns.Log("Deathroll round %s: %s sent a secret that doesn't match their commitment. Counted as walked away.", rid, name)
    return
  end
  r.reveals[name] = secret
  for _, x in ipairs(r.seats) do if not r.reveals[x.name] then return end end
  P.HouseFinish(H)
end

-- Every secret is in (or the time is up): play it, pay it, tell everyone.
function P.HouseFinish(H)
  local st = P.HouseState(H)
  local r = st.round
  if not r or r.state ~= "locked" then return end
  local secrets, alive = {}, {}
  for i, s in ipairs(r.seats) do
    secrets[i] = r.reveals[s.name] or false
    alive[i] = secrets[i] and true or false
  end
  local seed = G.Seed(r.id, secrets)
  local res = G.Play(F.Stream(seed, r.id, 1), #r.seats, r.mode, r.start, alive)
  local pays, rake = G.Settle(r.stake, #r.seats, res, r.rake)
  local railPays, railRake = G.SettleRail(r.rail or {}, res, r.rake)
  r.state, r.pays, r.rakeTaken, r.seed, r.railPays = "done", pays, rake + railRake, seed, railPays
  r.resultText = G.ResultText(H.practice and ns.PRACTICE_HOST or ns.Me(), r.id, r.lockHash, pays, rake, railPays, railRake)
  r.resultSig = (not H.practice and F.CanSign()) and F.SignHex(r.resultText) or ""
  -- everyone gets the secrets first, so each client has the result before its payout entry
  for _, name in ipairs(audience(H, r)) do P.SendResult(H, r, name) end
  local line = {}
  for i, s in ipairs(r.seats) do
    if pays[i] > 0 then book(H, s.name, "pitw", pays[i]) end
    line[#line + 1] = ("%s %s%s"):format(s.name, pays[i] > 0 and ("+" .. money(pays[i])) or "out", r.reveals[s.name] and "" or " (no reveal)")
  end
  for k, b in ipairs(r.rail or {}) do
    if railPays[k] > 0 then book(H, b.name, "pitw", railPays[k]) end
    line[#line + 1] = ("rail %s %s"):format(b.name, railPays[k] > 0 and ("+" .. money(railPays[k])) or "lost")
  end
  rake = rake + railRake
  ns.Log("Deathroll round %s %s: %s. Rake %s. Seed %s", r.id, res.cancel and "cancelled (a secret never came in)" or "settled",
    table.concat(line, ", "), money(rake), seed)
  st.past[#st.past + 1] = r
  while #st.past > 20 do table.remove(st.past, 1) end
  st.rakeTotal = (st.rakeTotal or 0) + rake
  st.round = r -- stays on show as "done" until someone opens the next one
  broadcast(H)
  if ns.HouseLimitsChanged then ns.HouseLimitsChanged(H) end
end

-- The house's rake: 0 to 3% of each pot, shown on the table before anyone sits. A change
-- applies to rounds opened after it; a round keeps the rake it was opened (and signed) with.
function P.SetRake(pct)
  local st = P.HouseState()
  st.rake = G.CleanRake(pct)
  ns.Print("Deathroll rake: %d%% of each pot (rounds opened from now on).", st.rake)
  broadcast(house())
end

-- An open round nobody starts closes on its own; nothing was booked yet.
local function tidy()
  local H = house()
  local st = H and P.HouseState(H)
  local r = st and st.round
  if r and r.state == "open" and overdue(r.at or 0, r.t, P.OPEN_SECONDS) then
    st.round = nil
    broadcast(H)
  end
  -- a round locked before a reload settles now (its reveal clock started over)
  if r and r.state == "locked" and overdue(r.lockAt or 0, r.lockT, P.REVEAL_SECONDS) then P.HouseFinish(H) end
  C_Timer.After(30, tidy)
end

---------------------------------------------------------------------------
-- The player's side
---------------------------------------------------------------------------

-- P.view: the pit at the house we sit at, as the house last told us.
-- { host, id, state, mode, start, stake, rake, max, opener, names = {}, lock = { seats }, reveals = {}, result }
P.view = nil

local function seat() return ns.db and ns.db.session end
local function myHost()
  local s = seat()
  return s and not s.practice and s.partner or nil
end

local function secrets()
  ns.db.pitSecrets = ns.db.pitSecrets or {}
  return ns.db.pitSecrets
end
local function secretKey(host, rid) return (ns.Me() or "?") .. "|" .. host .. "|" .. rid end
local function mySecret(host, rid, make)
  local k = secretKey(host, rid)
  local t = secrets()
  if not t[k] and make then
    t[k] = { s = F.NewSecret(), t = time() }
    -- keep the last 30
    local keys = {}
    for key, v in pairs(t) do keys[#keys + 1] = { key, v.t or 0 } end
    table.sort(keys, function(a, b) return a[2] < b[2] end)
    for i = 1, #keys - 30 do t[keys[i][1]] = nil end
  end
  return t[k] and t[k].s
end

local function changed() if ns.Fire then ns.Fire("PIT_CHANGED") end end

-- My records of rounds (per character): kept for the history and the checks.
local function history()
  ns.db.pitRounds = ns.db.pitRounds or {}
  local me = ns.Me() or "?"
  ns.db.pitRounds[me] = ns.db.pitRounds[me] or {}
  return ns.db.pitRounds[me]
end

-- File a round in the history: the record we already have for it if the lock came again
-- (after a /reload the house sends it once more), else a new one (#57).
local function record(host, rid, rec)
  local h = history()
  for i = #h, 1, -1 do
    local x = h[i]
    if x.host == host and x.id == rid then return x end
  end
  h[#h + 1] = rec
  while #h > 100 do table.remove(h, 1) end
  return rec
end

local function flag(v, why)
  v.fault = why
  v.faults = v.faults or {}
  v.faults[#v.faults + 1] = why
  ns.Print("|cffff4040Deathroll round %s at %s:|r %s", tostring(v.id), ns.ShortName(v.host), why)
  ns.Log("DEATHROLL DISPUTE round %s with %s: %s", tostring(v.id), tostring(v.host), why)
  -- only a round we have gold in freezes our books with the house; a round we only watched is logged
  if ns.DisputeMark and (v.mySeat or v.mine or v.myRail or v.myBet) then ns.DisputeMark(v.host, ns.Me(), "deathroll round " .. tostring(v.id) .. ": " .. why) end
  changed()
end

-- Missed reveals (owner, 2026-12-10, #72): every round this client checked itself that was
-- cancelled because a secret never came in. Counted per character and per house, from what
-- this client saw first-hand (its own lock and result checks), never from anyone's report:
-- a character whose secrets keep going missing, or a house whose rounds keep getting
-- cancelled, is worth a second look. "Didn't come in" can also mean the house held it back.
local function missedDb()
  ns.db.pitMissed = ns.db.pitMissed or {}
  local m = ns.db.pitMissed
  m.players, m.houses, m.seen = m.players or {}, m.houses or {}, m.seen or {}
  return m
end
function P.Missed(name)
  local e = ns.db and ns.db.pitMissed and ns.db.pitMissed.players and ns.db.pitMissed.players[name]
  return e and e.n or 0
end
function P.MissedAt(host)
  local e = ns.db and ns.db.pitMissed and ns.db.pitMissed.houses and ns.db.pitMissed.houses[host]
  return e and e.n or 0
end
local function countMissed(v, missing)
  local m = missedDb()
  local key = v.host .. "|" .. tostring(v.id)
  if m.seen[key] then return false end -- (the same round again after a /reload)
  m.seen[key] = time()
  local keys = {}
  for k, t in pairs(m.seen) do keys[#keys + 1] = { k, t } end
  if #keys > 200 then
    table.sort(keys, function(a, b) return a[2] < b[2] end)
    for i = 1, #keys - 200 do m.seen[keys[i][1]] = nil end
  end
  local h = m.houses[v.host] or { n = 0 }
  h.n, h.t = h.n + 1, time()
  m.houses[v.host] = h
  for _, name in ipairs(missing) do
    if name ~= ns.Me() then
      local e = m.players[name] or { n = 0 }
      e.n, e.t = e.n + 1, time()
      m.players[name] = e
    end
  end
  return true
end

-- The table's warnings, once per round: seats whose secrets went missing before, and a house
-- whose rounds keep getting cancelled.
local warned = {}
function P.WarnTable(v)
  if not v or not v.host then return end
  local hk = "house|" .. v.host
  local nh = P.MissedAt(v.host)
  if nh >= 2 and not warned[hk] then
    warned[hk] = true
    ns.Print("|cffffa040Deathroll:|r %d round%s you saw at %s %s cancelled because a player's secret never came in.",
      nh, nh == 1 and "" or "s", ns.ShortName(v.host), nh == 1 and "was" or "were")
  end
  for _, name in ipairs(v.names or {}) do
    local n = P.Missed(name)
    local k = v.host .. "|" .. tostring(v.id) .. "|" .. name
    if n > 0 and name ~= ns.Me() and not warned[k] then
      warned[k] = true
      ns.Print("|cffffa040Deathroll:|r %s's secret didn't come in for %d round%s you saw (those rounds were cancelled).",
        ns.ShortName(name), n, n == 1 and "" or "s")
    end
  end
end

local PH = {} -- handlers: house -> player
P.PlayerHandlers = PH

function PH.T(host, rid, state, mode, start, stake, rake, max, opener, list, houseRake, rules)
  local v = P.view
  rules = tonumber(rules) or 1
  if state == "none" or rid == "" then
    P.view = { host = host, state = "none", rake = tonumber(rake) or 0, houseRake = tonumber(rake) or 0, rules = rules }
    P.WarnTable(P.view)
    return changed()
  end
  if not v or v.host ~= host or v.id ~= rid then
    v = { host = host, id = rid, reveals = {}, ls = {} }
    P.view = v
  end
  v.state, v.mode, v.start, v.stake, v.rake, v.max, v.opener = state, mode, tonumber(start), tonumber(stake), tonumber(rake) or 0, tonumber(max), opener
  v.names = {}
  for n in (list or ""):gmatch("[^,]+") do v.names[#v.names + 1] = n end
  v.mine = false
  for i, n in ipairs(v.names) do if n == ns.Me() then v.mine = i end end
  v.houseRake = tonumber(houseRake) or v.rake
  v.rules = rules
  P.WarnTable(v)
  changed()
end

function PH.NO(host, why)
  ns.Print("Deathroll: %s", tostring(why))
  P.lastNo = { why = why, t = GetTime() }
  changed()
end

function PH.LS(host, rid, i, name, commit)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or v.lock then return end
  i = tonumber(i)
  if not i or i ~= floor(i) or i < 1 or i > G.MAX_SEATS or not isHex(commit, 64) or not F.ValidName(name) then return end
  v.ls[i] = { name = name, commit = commit }
end

-- The lock: check the house's signature over the terms we saw and every commitment, and that
-- ours is there. Then (and only then) send our secret.
function PH.RB(host, rid, n, pool, seatName, amount)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid then return end
  v.railCount, v.railPool = tonumber(n) or 0, tonumber(pool) or 0
  amount = tonumber(amount) or 0
  v.myBet = amount > 0 and { seat = seatName, amount = amount } or nil
  changed()
end

function PH.LB(host, rid, k, name, seat, amount)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or v.lock then return end
  k, seat, amount = tonumber(k), tonumber(seat), tonumber(amount)
  -- whole numbers only: a seat of 0 or 1.5 would break the lock text (%d) on this client (#57)
  if not k or k ~= floor(k) or k < 1 or k > 200 or not seat or seat ~= floor(seat) or seat < 1 or seat > G.MAX_SEATS
    or not amount or amount ~= floor(amount) or amount <= 0 or not F.ValidName(name) then return end
  v.lb = v.lb or {}
  v.lb[k] = { name = name, seat = seat, amount = amount }
end

function PH.LOCK(host, rid, n, sig, nb)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or v.lock then return end
  n = tonumber(n)
  if not n or n < G.MIN_SEATS or n > G.MAX_SEATS then return end
  local seats = {}
  for i = 1, n do
    if not v.ls[i] then return flag(v, "the lock is missing seat " .. i) end
    seats[i] = v.ls[i]
  end
  local rail = {}
  for k = 1, tonumber(nb) or 0 do
    local b = v.lb and v.lb[k]
    if not b or b.seat > n then return flag(v, "the lock is missing rail bet " .. k) end
    rail[k] = b
  end
  G.SortBets(rail)
  v.lock, v.rail = seats, rail
  v.myRail = nil
  for k, b in ipairs(rail) do if b.name == ns.Me() then v.myRail = k end end
  if v.myBet and not v.myRail then
    flag(v, "your rail bet isn't in the locked round")
  elseif v.myRail and v.myBet and rail[v.myRail].amount ~= v.myBet.amount then
    flag(v, "the house locked a different rail bet from the one it confirmed")
  end
  v.lockText = G.LockText(host, rid, v.mode, v.start, v.stake, v.rake, seats, rail)
  v.lockHash = sha256(v.lockText)
  v.mySeat = nil
  for i, s in ipairs(seats) do if s.name == ns.Me() then v.mySeat = i end end
  local pk = F.CanSign() and F.PinnedKey(host)
  if pk then
    if not F.VerifyHex(pk, v.lockText, sig) then
      v.withheld = true
      flag(v, "the house's signature on the round's terms doesn't check out. Your secret was not sent.")
      return
    end
    v.lockSig = sig
  end
  if v.mySeat then
    local secret = mySecret(host, rid)
    if not secret then
      v.withheld = true
      flag(v, "you're in the lock but this client has no secret for the round (it may have been made on another computer)")
      return
    end
    if G.Commit(secret) ~= seats[v.mySeat].commit then
      v.withheld = true
      flag(v, "the house locked the round with a commitment that isn't yours. Your secret was not sent.")
      return
    end
    P.Send(host, "REV", rid, secret)
    v.rec = record(host, rid, { host = host, id = rid, mode = v.mode, start = v.start, stake = v.stake, rake = v.rake, seats = #seats,
      seat = v.mySeat, lockHash = v.lockHash, t = time() })
  elseif v.myRail then
    v.rec = record(host, rid, { host = host, id = rid, mode = v.mode, start = v.start, stake = rail[v.myRail].amount, rake = v.rake, seats = #seats,
      rail = rail[v.myRail].seat, lockHash = v.lockHash, t = time() })
  end
  if ns.Fire then ns.Fire("PIT_LOCKED", v) end
  changed()
end

function PH.RV(host, rid, i, secret)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or not v.lock or v.result then return end
  i = tonumber(i)
  local s = i and v.lock[i]
  if not s then return end
  if G.Commit(secret) ~= s.commit then
    return flag(v, ("the house sent a secret for %s that doesn't match their commitment"):format(ns.ShortName(s.name)))
  end
  v.reveals[i] = secret
end

-- Every secret is in: play the round here, from the secrets alone, and expect our payout.
function PH.DONE(host, rid, sig)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or not v.lock or v.result then return end
  local n = #v.lock
  local list, alive = {}, {}
  for i = 1, n do list[i] = v.reveals[i] or false alive[i] = list[i] and true or false end
  -- our own secret counts even if the house left it out
  if v.mySeat and not list[v.mySeat] and not v.withheld then
    return flag(v, "the house played the round without your secret, which it had")
  end
  local seed = G.Seed(rid, list)
  local res = G.Play(F.Stream(seed, rid, 1), n, v.mode, v.start, alive)
  local pays, rake = G.Settle(v.stake, n, res, v.rake)
  local railPays, railRake = G.SettleRail(v.rail or {}, res, v.rake)
  v.result = { res = res, pays = pays, rake = rake, seed = seed, railPays = railPays, railRake = railRake }
  local pk = F.CanSign() and F.PinnedKey(host)
  if pk and sig ~= "" then
    local text = G.ResultText(host, rid, v.lockHash, pays, rake, railPays, railRake)
    if not F.VerifyHex(pk, text, sig) then
      flag(v, "the house signed a different result from the one the secrets give")
    else
      v.resultSig = sig
    end
  end
  if res.cancel then
    local missing = {}
    for i = 1, n do if not list[i] then missing[#missing + 1] = v.lock[i].name end end
    local new = countMissed(v, missing)
    local who = {}
    for k, name in ipairs(missing) do who[k] = name == ns.Me() and "you" or ns.ShortName(name) end
    if new then ns.Print("|cffffa040Deathroll round at %s cancelled:|r %s didn't reveal (or the house didn't pass it on). Every seat that revealed got its stake back plus a share of the missing stake%s.",
      ns.ShortName(host), table.concat(who, ", "), #missing == 1 and "" or "s") end
  end
  local want = v.mySeat and pays[v.mySeat] or v.myRail and railPays[v.myRail] or nil
  -- the result came again after a /reload, and we checked its payout entry before it: done
  if want and v.rec and v.rec.booked and v.rec.pay == want then
    v.paid, v.expect = want, want -- (no PIT_RESULT: the round was shown and announced already)
    return changed()
  end
  if v.rec and want then
    v.rec.pay, v.rec.rake, v.rec.seed, v.rec.resultSig = want, rake + railRake, seed, v.resultSig
    v.rec.won = want > 0 and not res.cancel
    v.rec.cancelled = res.cancel or nil
  end
  -- the payout entry: maybe it overtook this message; else wait for it
  if want then
    v.expect = want
    if v.early then
      local got = v.early
      v.early = nil
      P.CheckPayout(v, got)
    elseif want > 0 then
      C_Timer.After(P.PAY_SECONDS, function()
        if P.view == v and not v.paid and not v.fault then
          flag(v, ("you won %s, but the house hasn't booked it"):format(money(want)))
        end
      end)
    end
  end
  if ns.Fire then ns.Fire("PIT_RESULT", v) end
  changed()
end

function P.CheckPayout(v, amount)
  v.paid = amount
  if v.expect ~= amount then
    flag(v, ("the house booked %s as your winnings; the round pays you %s"):format(money(amount), money(v.expect or 0)))
  elseif v.rec then
    v.rec.booked = true
  end
end

-- Session.lua calls this for every "pits" (stake) and "pitw" (winnings) entry the house
-- announces. The entry is booked either way (the ledger follows the house, as for every
-- entry); a wrong one is flagged here.
function ns.PitLedger(s, kind, amount)
  local v = P.view
  if s.practice then return end
  if not v or v.host ~= s.partner then
    return flag({ host = s.partner, id = "?", mine = true }, ("the house booked %s %s for a deathroll round this client doesn't know"):format(kind == "pits" and "a stake of" or "winnings of", money(amount)))
  end
  if kind == "pits" then
    if v.staked then return flag(v, "the house booked your stake twice") end
    v.staked = amount
    if not v.mine or amount ~= v.stake then
      flag(v, ("the house booked a stake of %s; the round's stake is %s%s"):format(money(amount), money(v.stake or 0), v.mine and "" or " and you're not in it"))
    end
  elseif kind == "pitb" then
    if v.betBooked then return flag(v, "the house booked your rail bet twice") end
    v.betBooked = amount
    if not v.myBet or v.myBet.amount ~= amount then
      flag(v, ("the house booked a rail bet of %s; %s"):format(money(amount), v.myBet and ("you bet " .. money(v.myBet.amount)) or "you made none"))
    end
  elseif kind == "pitw" then
    if v.paid then return flag(v, "the house booked your winnings twice") end
    if not v.result then v.early = amount v.paid = amount return end
    P.CheckPayout(v, amount)
  end
  changed()
end

-- Things the UI calls.
function P.Ask()
  local host = myHost()
  if host then P.Send(host, "Q") end
end

local function oldHouse()
  local v = P.view
  if v and v.host == myHost() and (v.rules or 1) < P.RULES then
    ns.Print("Deathroll: %s", OLD_HOUSE)
    return true
  end
end

function P.Open(mode, start, stake, seats)
  local host = myHost()
  if not host then return false, "Sit at a house's table first." end
  if oldHouse() then return false, OLD_HOUSE end
  local rid = "new"
  -- the round id isn't known yet: the secret is filed under the next id when T arrives
  local secret = F.NewSecret()
  P.pendingOpen = { host = host, secret = secret, t = GetTime() }
  P.Send(host, "OPEN", mode, start, stake, seats, G.Commit(secret), P.RULES)
  return true
end

function P.Join()
  local v = P.view
  if not v or v.state ~= "open" then return false, "No round is open." end
  if oldHouse() then return false, OLD_HOUSE end
  local secret = mySecret(v.host, v.id, true)
  P.Send(v.host, "JOIN", v.id, G.Commit(secret), P.RULES)
  return true
end

function P.Leave()
  local v = P.view
  if v and v.state == "open" and v.mine then P.Send(v.host, "LEAVE", v.id) end
end

-- Back a seat from the rail (Last Man rounds you're not playing in).
function P.Bet(seatName, amount)
  local v = P.view
  if not v or v.state ~= "open" then return false, "No round is open." end
  if v.mine then return false, "You're playing in this round." end
  if oldHouse() then return false, OLD_HOUSE end
  P.Send(v.host, "BET", v.id, seatName, amount, P.RULES)
  return true
end

function P.Go()
  local v = P.view
  if v and v.state == "open" and v.opener == ns.Me() then P.Send(v.host, "GO", v.id) end
end

-- The round I opened: file my secret under its id as soon as the house names it.
ns.On("PIT_CHANGED", function()
  local po, v = P.pendingOpen, P.view
  if po and v and v.host == po.host and v.id and v.opener == ns.Me() and v.mine == 1 and v.state == "open" then
    local t = secrets()
    local k = secretKey(v.host, v.id)
    if not t[k] then t[k] = { s = po.secret, t = time() } end
    P.pendingOpen = nil
  end
end)

---------------------------------------------------------------------------
-- Messages in
---------------------------------------------------------------------------

function P.OnMessage(prefix, text, channel, sender)
  if prefix ~= P.PREFIX or channel ~= "WHISPER" or type(text) ~= "string" or #text > ns.MAX_WIRE then return end
  sender = ns.FullName(sender)
  if not sender then return end
  local a = { strsplit("|", text) }
  local cmd = a[1]
  if HP[cmd] then
    local H = house()
    if H and sender ~= ns.Me() then HP[cmd](H, sender, a[2], a[3], a[4], a[5], a[6], a[7], a[8]) end
    return
  end
  if PH[cmd] then
    -- only from the house we sit at
    local s = seat()
    if not s or s.practice or s.partner ~= sender then return end
    PH[cmd](sender, a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12])
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(P.PREFIX) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
  if prefix == P.PREFIX and ns.Admit(prefix, text, channel, sender, P.OnMessage) then P.OnMessage(prefix, text, channel, sender) end
end)

ns.On("LOADED", function() C_Timer.After(30, tidy) end)
-- after a login or /reload: ask the house we sit at what's on, so a round we are in (or
-- backed from the rail) is checked to the end (HP.Q sends its lock and result again, #57)
ns.On("LOGIN", function() C_Timer.After(10, P.Ask) end)

-- /bilgewater pit            what's on at the pit
-- /bilgewater pit rake 0-3   your house's rake (default 0%)
local slash = SlashCmdList.BILGEWATERCASINO
SlashCmdList.BILGEWATERCASINO = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  if (cmd or ""):lower() ~= "pit" and (cmd or ""):lower() ~= "deathroll" then return slash(input) end
  local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
  if sub == "rake" then
    if arg == "" then ns.Print("Your deathroll rake: %d%% (0 to %d). /bilgewater pit rake <0-%d>", P.HouseState().rake, G.RAKE_MAX, G.RAKE_MAX) return end
    return P.SetRake(tonumber(arg))
  end
  local v = P.view
  local st = P.HouseState()
  if st and st.round then
    local r = st.round
    ns.Print("Your house's deathroll: round %s, %s, %s, %d of %d seated, rake %d%%.", r.id, r.state, money(r.stake), #r.seats, r.max, r.rake)
  elseif st then
    ns.Print("Your house's deathroll: no round open. Rake %d%%. Rake taken so far: %s.", st.rake, money(st.rakeTotal or 0))
  end
  if v and v.host then
    ns.Print("At %s's table: %s.", ns.ShortName(v.host), v.state == "none" and "no round open" or (v.state .. ", " .. (v.stake and money(v.stake) or "")))
    if (v.rules or 1) < P.RULES then ns.Print("  %s", OLD_HOUSE) end
    local nh = P.MissedAt(v.host)
    if nh > 0 then ns.Print("  Rounds you saw there cancelled by a missing secret: %d.", nh) end
  end
  if ns.UI and ns.UI.SetGame then ns.UI:SetGame("pit") end
end
