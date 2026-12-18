-- Bilgewater Net: signed records passed from player to player over addon
-- whispers, so news like "this house is open" reaches everyone with the addon
-- without a guild or a chat channel (custom channels can't carry addon
-- messages on Classic clients).
--
-- How it spreads:
--   * Every record is signed by the character it's about (its origin) and is
--     checked against that character's pinned key before anyone accepts or
--     passes it on, so relays can't forge or alter records.
--   * A new record goes to a handful of peers (FANOUT), who pass it on in
--     turn, up to MAX_HOPS. Each record has an ID; duplicates are dropped.
--   * Peers are addon users we know: people we've played with or hosted,
--     whoever sends us net traffic, and (later) the communities directory.
--   * On login we ask a few peers for what we missed (NS), so nobody depends
--     on being online at the right moment.
--   * Our own sending is paced (SEND_GAP), each sender gets a per-minute
--     allowance, and "player not online" errors for our own net whispers are
--     hidden from chat and mark that peer offline for a while.
--
-- Wire (WHISPER only):
--   NR|hops|origin|kind|seq|exp|body|sig   a record (body has no "|")
--   NX|id|i|n|piece                        piece i of n of a longer message
--   NK?|origin                             please send origin's signing key
--   NK|origin|pk                           a key (accepted only from someone we asked;
--                                          a key not from its owner is "passed on" and
--                                          the owner's own answer always replaces it)
--   NS|since                               send me records newer than since
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair
local N = {}
ns.Net = N

N.FANOUT = 6          -- peers each new record is passed to
N.MAX_HOPS = 6        -- how far a record travels from its origin
N.SEND_GAP = 0.25     -- seconds between our own net whispers
N.IN_PER_MIN = 60     -- net messages accepted from one sender a minute
N.OFFLINE_FOR = 600   -- skip a peer this long after "not online"
N.MAX_PEERS = 300
N.MAX_RECORDS = 500
N.SYNC_PEERS = 4      -- peers asked for missed records on login
N.SYNC_MAX = 40       -- records sent back to one NS
N.HOST_TTL = 900      -- an open-house record lasts 15 minutes...
N.HOST_EVERY = 300    -- ...and is renewed every 5 while the house is open
N.PIECE = 220         -- bytes per NX piece
N.PIECES_PER_MIN = 240 -- NX pieces accepted from one sender a minute
N.MAX_BUFFERS = 4     -- long messages one sender may have half-delivered
N.NS_EVERY = 120      -- answer one sender's catch-up request at most this often
N.VERIFY_PER_MIN = 200 -- signature checks a minute for net records (20 ms each)
N.MAX_PARKED = 30     -- characters whose records wait for a key
N.PER_ORIGIN = 20     -- records kept from one character
N.ASK_FOR = 120       -- seconds a key request stays open
N.CLOCK_SKEW = 3600   -- a record can't claim to be from further in the future

N.stats = { accepted = 0, forwarded = 0, bad = 0, dropped = 0, duplicates = 0 }
N.kinds = {}          -- kind -> function(record) applying it (host, ...)
N.gate = {}           -- kind -> function(record) returning false to refuse it (not kept, not passed on)
N.onAccept = {}       -- functions(record) told about every record kept (archive mode)

local function db()
  local d = ns.db.net
  if not d then
    d = { peers = {}, records = {}, latest = {}, mySeq = {} }
    ns.db.net = d
  end
  return d
end

N.DB = db

local offline, rate, seenIds, parked, asked, pieces = {}, {}, {}, {}, {}, {}
-- Record times (seq, exp) come from the realm server's clock, like the debt board's, so a
-- player whose computer clock is off can't publish records that look newer or older.
local function clock() return (GetServerTime and GetServerTime()) or time() end
N.Clock = clock
local pieceRate, nsAnswered, verifies = {}, {}, { t0 = 0, n = 0 }
local outq, sending = {}, false

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

N.BOUNCE_SKIP = 30   -- seconds queued whispers to a peer that just bounced are dropped

local function pumpOut()
  local m = table.remove(outq, 1)
  if not m then sending = false return end
  local off = offline[ns.FullName(m[1]) or m[1]]
  if off and GetTime() - off < N.BOUNCE_SKIP then
    -- they just went offline: the rest of this message would only bounce too
    N.stats.dropped = N.stats.dropped + 1
    return pumpOut()
  end
  ns.SendRaw(m[2], "WHISPER", m[1])
  C_Timer.After(N.SEND_GAP, pumpOut)
end

local function out(target, msg, own)
  if not own and #outq > 300 then N.stats.dropped = N.stats.dropped + 1 return end
  if #msg > 250 then
    local id = ("%04x"):format(math.random(0, 65535))
    local n = math.ceil(#msg / N.PIECE)
    for i = 1, n do
      outq[#outq + 1] = { target, ("NX|%s|%d|%d|%s"):format(id, i, n, msg:sub((i - 1) * N.PIECE + 1, i * N.PIECE)) }
    end
  else
    outq[#outq + 1] = { target, msg }
  end
  if not sending then
    sending = true
    pumpOut()
  end
end

---------------------------------------------------------------------------
-- Peers
---------------------------------------------------------------------------

N.TRUSTED = { pin = true, house = true, host = true, club = true }
function N.AddPeer(name, src)
  if not name or name == "" or name == ns.Me() or name == ns.PRACTICE_HOST then return end
  local peers = db().peers
  local e = peers[name]
  if not e then
    e = { src = src, added = time() }
    peers[name] = e
  elseif N.TRUSTED[src] then
    e.src = src -- first-hand knowledge beats having been whispered by them
  end
  e.seen = time()
end

function N.IsOffline(name)
  local t = offline[name]
  return t ~= nil and GetTime() - t < N.OFFLINE_FOR
end

local function heardFrom(name)
  offline[name] = nil
  N.AddPeer(name, "net")
end

-- Everyone we already know uses the addon.
function N.Bootstrap()
  local d = ns.db
  -- (only keys we had from their owners: a key passed on by a third player may belong to a
  -- name someone made up, and must not count as knowing them first-hand)
  for name, p in pairs(d.pins or {}) do
    if p.relayed then
      local e = db().peers[name]
      if e and e.src == "pin" then e.src = "net" end
    else
      N.AddPeer(name, "pin")
    end
  end
  for name in pairs((d.house and d.house.accounts) or {}) do N.AddPeer(name, "house") end
  for name in pairs(d.hostStats or {}) do if not name:find("#", 1, true) then N.AddPeer(name, "host") end end
  if d.session and not d.session.practice then N.AddPeer(d.session.partner, "host") end
  -- keep the list to the most recently seen; characters we know first-hand (keys from
  -- them, our house, our hosts, our communities) always stay, so a crowd of made-up
  -- characters whispering us can't push the real ones out
  local list = {}
  for name, e in pairs(db().peers) do list[#list + 1] = { name, (N.TRUSTED[e.src] and 1e12 or 0) + (e.seen or 0) } end
  if #list > N.MAX_PEERS then
    table.sort(list, function(a, b) return a[2] > b[2] end)
    for i = N.MAX_PEERS + 1, #list do db().peers[list[i][1]] = nil end
  end
end

-- k peers to pass something to: a random pick among the most recently seen.
local pickPeers
function N.Out(target, msg, own) return out(target, msg, own) end
function N.PickPeers(k, except) return pickPeers(k, except or {}) end
function pickPeers(k, except)
  local peers, list, t = db().peers, {}, GetTime()
  for name in pairs(peers) do
    if not except[name] and name ~= ns.Me() and not (offline[name] and t - offline[name] < N.OFFLINE_FOR) then
      list[#list + 1] = name
    end
  end
  table.sort(list, function(a, b) return (peers[a].seen or 0) > (peers[b].seen or 0) end)
  local picked = {}
  -- at least a third from characters we know first-hand (key from them, our house,
  -- our hosts, our communities), so made-up characters can't become our only links
  local trusted = {}
  for _, name in ipairs(list) do if N.TRUSTED[peers[name].src] then trusted[#trusted + 1] = name end end
  for i = 1, math.min(math.ceil(k / 3), #trusted) do
    local j = math.random(i, #trusted)
    trusted[i], trusted[j] = trusted[j], trusted[i]
    picked[#picked + 1] = trusted[i]
    except[trusted[i]] = true
  end
  if #picked > 0 then
    local rest = {}
    for _, name in ipairs(list) do if not except[name] then rest[#rest + 1] = name end end
    list = rest
    k = k - #picked
  end
  -- half from the most recently seen (likely online), the rest from anyone we
  -- know, so a handful of chatty characters can't become our only links
  local recent = math.ceil(k / 2)
  local pool = math.min(#list, k * 3)
  local got = 0
  for i = 1, math.min(recent, pool) do
    local j = math.random(i, pool)
    list[i], list[j] = list[j], list[i]
    picked[#picked + 1] = list[i]
    got = i
  end
  for i = got + 1, math.min(k, #list) do
    local j = math.random(i, #list)
    list[i], list[j] = list[j], list[i]
    picked[#picked + 1] = list[i]
  end
  return picked
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local function recText(r)
  return table.concat({ "BILGEWATER-NET", r.origin, r.kind, ("%.0f"):format(r.seq), ("%.0f"):format(r.exp), r.body }, "|")
end
local function recId(r) return ns.sha256(recText(r)):sub(1, 16) end
local function wire(r, hops)
  return table.concat({ "NR", hops, r.origin, r.kind, ("%.0f"):format(r.seq), ("%.0f"):format(r.exp), r.body, r.sig }, "|")
end

-- Keep r if it's newer than what we hold for its origin and kind.
-- direct: its signature checked out under a key we had from its owner first-hand. A
-- record that only checks out under a key a third player passed on never replaces one
-- that was checked first-hand (that key may be a fake, made to push the real one out).
local function accept(r, direct)
  local d = db()
  local key = r.origin .. "/" .. r.kind
  local old = d.latest[key] and d.records[d.latest[key]]
  -- a record checked under a key we had first-hand always replaces one that only checked
  -- out under a passed-on key, whatever its number: that key may have been a fake, and a
  -- forged record numbered far ahead would otherwise shut the real one out
  r.direct = direct or nil
  if old and old.seq >= r.seq and not (direct and not old.direct) then return false end
  if old and old.direct and not direct then N.stats.dropped = N.stats.dropped + 1 return false end
  local gate = N.gate[r.kind]
  if gate and gate(r) == false then N.stats.dropped = N.stats.dropped + 1 return false end
  if not old and r.origin ~= ns.Me() then
    local n = 0
    for _, x in pairs(d.records) do if x.origin == r.origin then n = n + 1 end end
    if n >= N.PER_ORIGIN then N.stats.dropped = N.stats.dropped + 1 return false end
  end
  if old then d.records[old.id] = nil end
  d.records[r.id] = { id = r.id, origin = r.origin, kind = r.kind, seq = r.seq, exp = r.exp, body = r.body, sig = r.sig, direct = direct or nil }
  d.latest[key] = r.id
  N.stats.accepted = N.stats.accepted + 1
  local apply = N.kinds[r.kind]
  if apply then apply(r) end
  for _, f in ipairs(N.onAccept) do f(r) end
  return true
end

local function spread(r, hops, except)
  if hops >= N.MAX_HOPS then return end
  except[r.origin], except[ns.Me()] = true, true
  for _, name in ipairs(pickPeers(N.FANOUT, except)) do
    out(name, wire(r, hops + 1), r.origin == ns.Me())
    N.stats.forwarded = N.stats.forwarded + 1
  end
end

-- Sign and send a record about ourselves.
function N.Publish(kind, body, ttl)
  if not F.CanSign() or body:find("|", 1, true) then return end
  local d = db()
  local seq = math.max(clock(), (d.mySeq[kind] or 0) + 1)
  d.mySeq[kind] = seq
  local r = { origin = ns.Me(), kind = kind, seq = seq, exp = seq + (ttl or N.HOST_TTL), body = body }
  r.sig = F.SignHex(recText(r))
  r.id = recId(r)
  seenIds[r.id] = clock()
  accept(r, true)
  spread(r, 0, {})
  return r
end

local function budget()
  local t = GetTime()
  if t - verifies.t0 >= 60 then verifies.t0, verifies.n = t, 0 end
  verifies.n = verifies.n + 1
  return verifies.n <= N.VERIFY_PER_MIN
end

N.Wire = function(r, hops) return wire(r, hops) end
N.Budget = function() return budget() end
-- Keep and pass on a record someone else checked (Keys.lua checks handovers itself).
function N.Seen(id) return seenIds[id] ~= nil end

function N.Take(r, hops, sender, direct)
  seenIds[r.id] = clock()
  if accept(r, direct) then spread(r, hops, { [sender] = true }) end
end

local function park(r, hops, sender)
  local p = parked[r.origin]
  if not p then
    local n = 0
    for _ in pairs(parked) do n = n + 1 end
    if n >= N.MAX_PARKED then N.stats.dropped = N.stats.dropped + 1 return end
    p = {}
    parked[r.origin] = p
  end
  if #p < 5 then p[#p + 1] = { r = r, hops = hops, sender = sender, t = GetTime() } end
end

-- Ask for a character's key: from the character itself (an answer from them is
-- the real key; the server stamps who whispered) and from whoever passed the
-- record on, in case the owner is offline.
local function askKey(origin, sender)
  local a = asked[origin]
  if a and GetTime() - a.t < 30 then
    if sender then a.from[sender] = true end
    return
  end
  a = { t = GetTime(), from = { [origin] = true } }
  asked[origin] = a
  out(origin, "NK?|" .. origin, true) -- even if they looked offline: at most once every 30 s
  if sender and sender ~= origin then
    a.from[sender] = true
    out(sender, "NK?|" .. origin)
  end
end
N.AskKey = askKey

local function process(r, hops, sender, pk, direct)
  if not budget() then N.stats.dropped = N.stats.dropped + 1 return end
  if not F.VerifyHex(pk, recText(r), r.sig) then
    N.stats.bad = N.stats.bad + 1
    local pin = ns.db.pins and ns.db.pins[r.origin]
    if not direct or (pin and pin.pending and next(pin.pending)) then
      -- the key we hold was passed on by someone else and may be the fake one, or a key
      -- change for them is pending (Keys.lua, #45): hold it until they show us their key
      park(r, hops, sender)
      askKey(r.origin)
      return
    end
    ns.Log("Bilgewater Net: dropped a record about %s from %s with a bad signature.", r.origin, sender)
    return
  end
  seenIds[r.id] = clock()
  if accept(r, direct) then spread(r, hops, { [sender] = true }) end
end

---------------------------------------------------------------------------
-- Incoming
---------------------------------------------------------------------------

local NH = {}
ns.NetHandlers = NH

function NH.NR(sender, hops, origin, kind, seq, exp, body, sig)
  hops, seq, exp = tonumber(hops), tonumber(seq), tonumber(exp)
  if not (hops and seq and exp and F.ValidName(origin) and kind and #kind <= 80 and body and sig) then return end
  if not N.kinds[kind] then N.stats.dropped = N.stats.dropped + 1 return end -- only kinds we understand travel
  local r = { origin = origin, kind = kind, seq = seq, exp = exp, body = body, sig = sig }
  r.id = recId(r)
  -- a key handover whispered by the character themself still counts after a relayed copy
  -- of it (which only made it pending, Keys.lua #45): only their own word switches a key
  local own = sender == origin and kind:sub(1, 7) == "keyrot:"
  if seenIds[r.id] and not own then N.stats.duplicates = N.stats.duplicates + 1 return end
  -- nothing from the future (it could never be replaced), nothing stale, nothing too long-lived
  if exp < clock() or exp - seq > 30 * 86400 or seq > clock() + N.CLOCK_SKEW then return end
  -- a key handover is checked against the old key it names, not the one we hold now
  -- (we may have taken the new one already), and one about our own key is news to us: Keys.lua
  if N.special and N.special(r, hops, sender) then return end
  if origin == ns.Me() then return end
  local pk, direct = F.PinnedKey(origin)
  if not pk then
    -- we don't know this character's key yet: hold the record and ask
    park(r, hops, sender)
    askKey(origin, sender)
    return
  end
  -- (a record is only marked as seen once its signature checks out, so a forged
  -- copy sent first can't get the real one dropped as a duplicate)
  process(r, hops, sender, pk, direct)
end

NH["NK?"] = function(sender, origin)
  local pk
  if origin == ns.Me() then
    pk = F.CanSign() and select(2, F.MyKey())
  else
    local held, direct = F.PinnedKey(origin)
    pk = direct and held -- never pass on a key we only heard second-hand
  end
  if pk then out(sender, "NK|" .. origin .. "|" .. pk) end
end

function NH.NK(sender, origin, pk)
  -- only answers to our own question, from someone we asked, recently
  local a = asked[origin]
  if not a or not a.from[sender] or GetTime() - a.t > N.ASK_FOR then return end
  local first = F.PinKey(origin, pk, sender ~= origin)
  if first ~= "new" and first ~= "same" then return end
  local p = parked[origin]
  parked[origin] = nil
  local key, direct = F.PinnedKey(origin)
  for _, x in ipairs(p or {}) do
    if not seenIds[x.r.id] then process(x.r, x.hops, x.sender, key, direct) end
  end
end

function NH.NS(sender, since)
  -- one catch-up per sender every couple of minutes: it costs us up to 40 whispers
  if nsAnswered[sender] and GetTime() - nsAnswered[sender] < N.NS_EVERY then return end
  nsAnswered[sender] = GetTime()
  since = tonumber(since) or 0
  local list, t = {}, clock()
  for _, r in pairs(db().records) do
    if r.seq > since and r.exp > t then list[#list + 1] = r end
  end
  table.sort(list, function(a, b) return a.seq > b.seq end)
  for i = 1, math.min(#list, N.SYNC_MAX) do
    out(sender, wire(list[i], N.MAX_HOPS - 1)) -- they may pass it one hop further
  end
end

-- Pieces of a long message: put them back together, then handle it.
function NH.NX(sender, raw)
  local id, i, n, piece = raw:match("^NX|(%x+)|(%d+)|(%d+)|(.*)$")
  i, n = tonumber(i), tonumber(n)
  if not id or #id > 16 or not i or not n or n < 1 or n > 8 or i < 1 or i > n then return end
  local key = sender .. "/" .. id
  local b = pieces[key]
  if not b then
    local open = 0
    for k in pairs(pieces) do if k:sub(1, #sender + 1) == sender .. "/" then open = open + 1 end end
    if open >= N.MAX_BUFFERS then N.stats.dropped = N.stats.dropped + 1 return end
    b = { n = n, got = 0, t = GetTime() }
    pieces[key] = b
  end
  if b.n ~= n then return end
  if not b[i] then b[i], b.got = piece, b.got + 1 end
  if b.got < b.n then return end
  pieces[key] = nil
  local whole = table.concat(b, "", 1, b.n)
  if whole:sub(1, 3) ~= "NX|" then N.Deliver(sender, whole, "WHISPER") end
end

N.OPEN_CHANNEL = { NP = true } -- the only net message that may come over guild or group
local function allowed(sender, tbl, limit)
  local t = GetTime()
  local r = tbl[sender]
  if not r or t - r.t0 >= 60 then
    r = { t0 = t, n = 0 }
    tbl[sender] = r
  end
  r.n = r.n + 1
  return r.n <= limit
end

function N.Deliver(sender, text, channel)
  local cmd = text:match("^([^|]+)")
  if sender == ns.Me() or (channel ~= "WHISPER" and not N.OPEN_CHANNEL[cmd]) then return end
  local h = NH[cmd]
  if not h then return end
  if cmd == "NX" then
    if not allowed(sender, pieceRate, N.PIECES_PER_MIN) then N.stats.dropped = N.stats.dropped + 1 return end
  elseif not allowed(sender, rate, N.IN_PER_MIN) then
    N.stats.dropped = N.stats.dropped + 1
    return
  end
  heardFrom(sender)
  if cmd == "NX" then return h(sender, text) end
  h(sender, select(2, strsplit("|", text)))
end
ns.NetDeliver = N.Deliver

---------------------------------------------------------------------------
-- Open houses
---------------------------------------------------------------------------

local announcedOpen = false

function N.AnnounceHouse()
  local H = ns.db and ns.db.house
  if not H or not F.CanSign() then return end
  if ns.db.allowHosting and H.open then
    local free = math.max(0, (H.seats or 4) - ns.HouseSeated(H))
    local who = { seated = false }
    -- base (builds before 0.18.5 read only that), then the seat risk every game sizes its max bet from
    local body = table.concat({ free, ns.HouseMaxBet(H, who), table.concat(ns.GAME_ORDER, ","), H.maxBetCap or 0, ns.HouseSeatRisk(H, who),
      ns.MyWorld() }, "~") -- the world last: builds before 0.18.9 ignore it
    announcedOpen = true
    return N.Publish("host", body, N.HOST_TTL)
  elseif announcedOpen then
    announcedOpen = false
    return N.Publish("host", "closed", N.HOST_TTL)
  end
end

N.kinds.host = function(r)
  ns.hostsFound = ns.hostsFound or {}
  if r.origin == ns.Me() then return end
  if r.body == "closed" then
    local h = ns.hostsFound[r.origin]
    if h and h.net then ns.hostsFound[r.origin] = nil end
  else
    local free, maxBet, games, cap, risk, world = strsplit("~", r.body)
    maxBet = tonumber(maxBet) or 0
    ns.hostsFound[r.origin] = { free = tonumber(free) or 0, maxBet = maxBet, risk = tonumber(risk) or ns.RiskFromBase(maxBet), games = games or "",
      cap = tonumber(cap) or 0, seen = GetTime(), net = true, exp = r.exp, world = world }
  end
  ns.Fire("HOSTS_CHANGED")
end

-- Opening or closing the house tells the network straight away.
local setOpen = ns.SetHouseOpen
ns.SetHouseOpen = function(open)
  setOpen(open)
  N.AnnounceHouse()
end

---------------------------------------------------------------------------
-- Upkeep
---------------------------------------------------------------------------

function N.Tidy()
  local d, t = db(), clock()
  local count = 0
  for id, r in pairs(d.records) do
    if r.exp < t then
      d.records[id] = nil
      if d.latest[r.origin .. "/" .. r.kind] == id then d.latest[r.origin .. "/" .. r.kind] = nil end
      local h = ns.hostsFound and ns.hostsFound[r.origin]
      if r.kind == "host" and h and h.net then ns.hostsFound[r.origin] = nil ns.Fire("HOSTS_CHANGED") end
    else
      count = count + 1
    end
  end
  if count > N.MAX_RECORDS then
    local list = {}
    for _, r in pairs(d.records) do list[#list + 1] = r end
    -- records checked only under a passed-on key go first (anyone can make those up, with
    -- long lives, to push the real ones out), then whatever expires soonest (audit, 2026-12-18)
    table.sort(list, function(a, b)
      local da, db_ = (a.direct or a.origin == ns.Me()) and 1 or 0, (b.direct or b.origin == ns.Me()) and 1 or 0
      if da ~= db_ then return da < db_ end
      return a.exp < b.exp
    end)
    for i = 1, count - N.MAX_RECORDS do
      d.records[list[i].id] = nil
      d.latest[list[i].origin .. "/" .. list[i].kind] = nil
    end
  end
  for id, when in pairs(seenIds) do if t - when > 3600 then seenIds[id] = nil end end
  for key, b in pairs(pieces) do if GetTime() - b.t > 60 then pieces[key] = nil end end
  for origin, a in pairs(asked) do if GetTime() - a.t > N.ASK_FOR then asked[origin] = nil end end
  for origin, p in pairs(parked) do if not p[1] or GetTime() - p[1].t > 300 then parked[origin] = nil end end
  for name, when in pairs(nsAnswered) do if GetTime() - when > N.NS_EVERY then nsAnswered[name] = nil end end
  for name, r in pairs(rate) do if GetTime() - r.t0 > 120 then rate[name] = nil end end
  for name, r in pairs(pieceRate) do if GetTime() - r.t0 > 120 then pieceRate[name] = nil end end
  d.lastOnline = t
  if ns.Gate then ns.Gate.Tidy() end
end

local lastAnnounce = 0
local function tick()
  N.Tidy()
  local H = ns.db.house
  if H and H.open and ns.db.allowHosting and time() - lastAnnounce >= N.HOST_EVERY then
    lastAnnounce = time()
    N.AnnounceHouse()
  end
  C_Timer.After(60, tick)
end

-- Ask a few peers for whatever we missed while away.
-- (the owner's archive asks more peers, for everything they hold)
function N.SyncFromPeers()
  local archive = ns.db.archive
  local since = archive and 0 or math.max(0, (db().lastOnline or 0) - N.HOST_TTL)
  for _, name in ipairs(pickPeers(archive and N.SYNC_PEERS * 3 or N.SYNC_PEERS, {})) do out(name, "NS|" .. since, true) end
end

-- Our own net whispers to someone offline: note it (Core.lua keeps the error out of chat).
ns.On("SYSTEM_MESSAGE", function(msg)
  local who = ns.BouncedName(msg)
  if who then offline[ns.FullName(who)] = GetTime() end
end)

ns.On("LOGIN", function()
  N.Bootstrap()
  C_Timer.After(8, function()
    N.SyncFromPeers()
    N.AnnounceHouse()
    lastAnnounce = time()
  end)
  C_Timer.After(60, tick)
end)
