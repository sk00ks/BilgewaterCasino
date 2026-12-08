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
-- A seat that never reveals is out before the first roll and its stake stays in the pot, so
-- walking away from a round costs exactly what losing it does. The house relays the secrets
-- only once all are in, so no player sees another's before sending its own.
--
-- Wire (own prefix, GWPIT, so older clients never see it). P = a seated player, H = the house.
--   P->H Q                                   what's on at the pit?
--   P->H OPEN|mode|start|stake|seats|commit   open a round and sit in it
--   P->H JOIN|rid|commit                      sit in the open round
--   P->H LEAVE|rid                            stand up (only before it locks)
--   P->H GO|rid                               the opener starts it (2 or more seated)
--   P->H REV|rid|secret                       my secret, after the lock checked out
--   H->P T|rid|state|mode|start|stake|rake|seats|opener|names|houseRake   the pit as it stands (state none/open/locked/done);
--                                            houseRake: the rake the next round opens with
--   H->P NO|reason                            an OPEN/JOIN/GO turned down
--   H->P LS|rid|i|name|commit                 seat i's commitment (before LOCK)
--   H->P LOCK|rid|n|sig                       the round is locked: n seats; sig over G.LockText
--   H->P RV|rid|i|secret                      seat i's secret (before DONE)
--   H->P DONE|rid|sig                         every secret sent; sig over G.ResultText
local ADDON, ns = ...
local F, G = ns.Fair, ns.PitEngine
local sha256 = ns.sha256
local floor = math.floor

local P = {}
ns.Pit = P
P.PREFIX = "GWPIT"
P.REVEAL_SECONDS = 60   -- after the lock, a secret not in by then is counted as walked away
P.OPEN_SECONDS = 600    -- an open round nobody starts is closed (nothing was booked yet)
P.PAY_SECONDS = 20      -- a winner's client waits this long for its payout entry before flagging it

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
  return r.stake * #r.seats
end

local function seatOf(r, name)
  for i, s in ipairs(r.seats) do if s.name == name then return i, s end end
end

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
  if not r then return psend(to, "T", "", "none", "", "", "", st.rake, "", "", "") end
  psend(to, "T", r.id, r.state, r.mode, r.start, r.stake, r.rake, r.max, r.opener or "", names(r), st.rake)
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
  if r and (r.state == "locked" or r.state == "done") and seatOf(r, name) then P.SendLock(H, r, name) end
  if r and r.state == "done" and seatOf(r, name) then P.SendResult(H, r, name) end
end

local function refuse(name, why) psend(name, "NO", why) end

local function canStake(H, a, stake)
  if not ns.IsBet(stake) then return "that isn't a stake on the table" end
  if (H.maxBetCap or 0) > 0 and stake > H.maxBetCap then return "that's over the house's max bet (" .. money(H.maxBetCap) .. ")" end
  if a.pending then return "finish your spin first" end
  if a.dispute then return "your books and the house's disagree: settle that first (/gallywix dispute)" end
  if a.balance < stake then return "your balance here is less than the stake" end
end

function HP.OPEN(H, name, mode, start, stake, seats, commit)
  local a = acct(H, name)
  if not a then return end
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

function HP.JOIN(H, name, rid, commit)
  local a = acct(H, name)
  if not a then return end
  local r = P.HouseState(H).round
  if not r or r.id ~= rid or r.state ~= "open" then return refuse(name, "that round isn't open any more") end
  if seatOf(r, name) then return tableMsg(H, name) end
  if not isHex(commit, 64) then return refuse(name, "bad commitment") end
  if #r.seats >= r.max then return refuse(name, "the round is full") end
  local why = canStake(H, a, r.stake)
  if why then return refuse(name, why) end
  r.seats[#r.seats + 1] = { name = name, commit = commit }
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
  psend(to, "LOCK", r.id, #r.seats, r.lockSig or "")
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
  if kind == "pits" then a.balance = a.balance - amount else a.balance = a.balance + amount end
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
  r.state, r.lockAt, r.reveals = "locked", GetTime(), {}
  r.lockText = G.LockText(H.practice and ns.PRACTICE_HOST or ns.Me(), r.id, r.mode, r.start, r.stake, r.rake, r.seats)
  r.lockHash = sha256(r.lockText)
  r.lockSig = (not H.practice and F.CanSign()) and F.SignHex(r.lockText) or ""
  for _, s in ipairs(r.seats) do book(H, s.name, "pits", r.stake) end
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
  r.state, r.pays, r.rakeTaken, r.seed = "done", pays, rake, seed
  r.resultText = G.ResultText(H.practice and ns.PRACTICE_HOST or ns.Me(), r.id, r.lockHash, pays, rake)
  r.resultSig = (not H.practice and F.CanSign()) and F.SignHex(r.resultText) or ""
  -- everyone gets the secrets first, so each client has the result before its payout entry
  for _, name in ipairs(audience(H, r)) do P.SendResult(H, r, name) end
  local line = {}
  for i, s in ipairs(r.seats) do
    if pays[i] > 0 then book(H, s.name, "pitw", pays[i]) end
    line[#line + 1] = ("%s %s%s"):format(s.name, pays[i] > 0 and ("+" .. money(pays[i])) or "out", r.reveals[s.name] and "" or " (no reveal)")
  end
  ns.Log("Deathroll round %s settled: %s. Rake %s. Seed %s", r.id, table.concat(line, ", "), money(rake), seed)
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
  if r and r.state == "open" and GetTime() - (r.at or 0) > P.OPEN_SECONDS then
    st.round = nil
    broadcast(H)
  end
  -- a round locked before a reload settles now (its reveal clock started over)
  if r and r.state == "locked" and GetTime() - (r.lockAt or 0) > P.REVEAL_SECONDS then P.HouseFinish(H) end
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

local function flag(v, why)
  v.fault = why
  v.faults = v.faults or {}
  v.faults[#v.faults + 1] = why
  ns.Print("|cffff4040Deathroll round %s at %s:|r %s", tostring(v.id), ns.ShortName(v.host), why)
  ns.Log("DEATHROLL DISPUTE round %s with %s: %s", tostring(v.id), tostring(v.host), why)
  -- only a round we have gold in freezes our books with the house; a round we only watched is logged
  if ns.DisputeMark and (v.mySeat or v.mine) then ns.DisputeMark(v.host, ns.Me(), "deathroll round " .. tostring(v.id) .. ": " .. why) end
  changed()
end

local PH = {} -- handlers: house -> player
P.PlayerHandlers = PH

function PH.T(host, rid, state, mode, start, stake, rake, max, opener, list, houseRake)
  local v = P.view
  if state == "none" or rid == "" then
    P.view = { host = host, state = "none", rake = tonumber(rake) or 0, houseRake = tonumber(rake) or 0 }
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
  if not i or i < 1 or i > G.MAX_SEATS or not isHex(commit, 64) or not F.ValidName(name) then return end
  v.ls[i] = { name = name, commit = commit }
end

-- The lock: check the house's signature over the terms we saw and every commitment, and that
-- ours is there. Then (and only then) send our secret.
function PH.LOCK(host, rid, n, sig)
  local v = P.view
  if not v or v.host ~= host or v.id ~= rid or v.lock then return end
  n = tonumber(n)
  if not n or n < G.MIN_SEATS or n > G.MAX_SEATS then return end
  local seats = {}
  for i = 1, n do
    if not v.ls[i] then return flag(v, "the lock is missing seat " .. i) end
    seats[i] = v.ls[i]
  end
  v.lock = seats
  v.lockText = G.LockText(host, rid, v.mode, v.start, v.stake, v.rake, seats)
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
    local h = history()
    h[#h + 1] = { host = host, id = rid, mode = v.mode, start = v.start, stake = v.stake, rake = v.rake, seats = #seats,
      seat = v.mySeat, lockHash = v.lockHash, t = time() }
    while #h > 100 do table.remove(h, 1) end
    v.rec = h[#h]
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
  v.result = { res = res, pays = pays, rake = rake, seed = seed }
  local pk = F.CanSign() and F.PinnedKey(host)
  if pk and sig ~= "" then
    local text = G.ResultText(host, rid, v.lockHash, pays, rake)
    if not F.VerifyHex(pk, text, sig) then
      flag(v, "the house signed a different result from the one the secrets give")
    else
      v.resultSig = sig
    end
  end
  if v.rec then
    v.rec.pay, v.rec.rake, v.rec.seed, v.rec.resultSig = pays[v.mySeat], rake, seed, v.resultSig
    v.rec.won = pays[v.mySeat] > 0
  end
  -- the payout entry: maybe it overtook this message; else wait for it
  if v.mySeat then
    local want = pays[v.mySeat]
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

function P.Open(mode, start, stake, seats)
  local host = myHost()
  if not host then return false, "Sit at a house's table first." end
  local rid = "new"
  -- the round id isn't known yet: the secret is filed under the next id when T arrives
  local secret = F.NewSecret()
  P.pendingOpen = { host = host, secret = secret, t = GetTime() }
  P.Send(host, "OPEN", mode, start, stake, seats, G.Commit(secret))
  return true
end

function P.Join()
  local v = P.view
  if not v or v.state ~= "open" then return false, "No round is open." end
  local secret = mySecret(v.host, v.id, true)
  P.Send(v.host, "JOIN", v.id, G.Commit(secret))
  return true
end

function P.Leave()
  local v = P.view
  if v and v.state == "open" and v.mine then P.Send(v.host, "LEAVE", v.id) end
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
  if prefix ~= P.PREFIX or channel ~= "WHISPER" or type(text) ~= "string" then return end
  sender = ns.FullName(sender)
  if not sender then return end
  local a = { strsplit("|", text) }
  local cmd = a[1]
  if HP[cmd] then
    local H = house()
    if H and sender ~= ns.Me() then HP[cmd](H, sender, a[2], a[3], a[4], a[5], a[6], a[7]) end
    return
  end
  if PH[cmd] then
    -- only from the house we sit at
    local s = seat()
    if not s or s.practice or s.partner ~= sender then return end
    PH[cmd](sender, a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11])
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(P.PREFIX) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, ...) P.OnMessage(...) end)

ns.On("LOADED", function() C_Timer.After(30, tidy) end)

-- /gallywix pit            what's on at the pit
-- /gallywix pit rake 0-3   your house's rake (default 0%)
local slash = SlashCmdList.GALLYWIXKETTLES
SlashCmdList.GALLYWIXKETTLES = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  if (cmd or ""):lower() ~= "pit" and (cmd or ""):lower() ~= "deathroll" then return slash(input) end
  local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
  if sub == "rake" then
    if arg == "" then ns.Print("Your deathroll rake: %d%% (0 to %d). /gallywix pit rake <0-%d>", P.HouseState().rake, G.RAKE_MAX, G.RAKE_MAX) return end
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
  end
  if ns.UI and ns.UI.SetGame then ns.UI:SetGame("pit") end
end
