-- The leaderboard: only figures a house and its player BOTH signed.
--
-- Rule (owner, 2026-12-09): nothing shown about another player may rest on one client's
-- own count. So every line here is built from pairs: a house and a player each publish,
-- signed with their own key over Bilgewater Net, their totals for the other one, counted
-- from the ledger they share (the hash-chained book both sides keep and countersign at
-- the table). A pair counts only when both records name the same stretch of that book
-- (from entry c0 to entry lc) and the same totals. One client alone can't add a gold
-- piece: a house that inflates a player, or a player that inflates themselves, simply
-- doesn't match. (A house and a player who both lie together can; that needs two.)
--
-- Records (bodies have no "|"):
--   lb  (a player)  2~show~host:c0:lc:n:wager:won:best;...   show: on / nonet / off
--   lbh (a house)   2~player:c0:lc:n:wager:won:best;...
-- Totals per pair: n = spins, wager = gold bet, won = gold paid on them (late wins too),
-- best = the biggest single win. Kept on both sides as each ledger entry is written.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict decimals off the wire (Core.lua)
local LB = {}
ns.Leaderboard = LB

LB.PLAYER, LB.HOUSE = "lb", "lbh"
LB.TTL = 6 * 3600   -- a record lasts six hours...
LB.EVERY = 3600     -- ...renewed every hour, and within ten minutes of a change
LB.MAX = 1e15       -- copper; anything bigger is nonsense
LB.MAX_PAIRS = 16   -- pairs in one record (most recently played first)
LB.DEFAULT_SHOW = true -- players are listed unless they untick it (opt-out)

LB.players, LB.houses = {}, {} -- origin -> parsed record
LB.agreed = {}                 -- "house\nplayer" -> last totals both signed

-- Your choices (account-wide). Players are listed by default; untick to leave.
function LB.Settings()
  local s = ns.db.lb
  if type(s) ~= "table" then s = {} ns.db.lb = s end
  if s.show == nil then s.show = LB.DEFAULT_SHOW end
  s.show = s.show and true or false
  s.hideNet = s.hideNet and true or false
  return s
end

---------------------------------------------------------------------------
-- Counting: per pair, from the shared ledger
---------------------------------------------------------------------------

local function blank(c0) return { c0 = c0, lc = c0, n = 0, wager = 0, won = 0, best = 0 } end

local function add(T, kind, a, b)
  if kind == "spin" then
    T.n, T.wager, T.won = T.n + 1, T.wager + a, T.won + b
    if b > T.best then T.best = b end
  elseif kind == "late" then
    T.won = T.won + a
    if a > T.best then T.best = a end
  end
end
LB.Add = add

-- Totals over the entries after c0 in a kept ledger, or nil when it no longer holds them.
function LB.FromLedger(ledger, c0, lc)
  if type(ledger) ~= "table" then return nil end
  local first = ledger[1]
  if c0 < lc and (not first or first.c > c0 + 1) then return nil end
  local T = blank(c0)
  for _, e in ipairs(ledger) do
    if e.c > c0 and e.c <= lc then add(T, e.kind, tonumber(e.a) or 0, tonumber(e.b) or 0) T.lc = e.c end
  end
  if T.lc ~= lc then return nil end
  return T
end

-- Which pair's totals a ledger table belongs to: (store, key, ledger), or nil.
local function pairFor(t)
  local db = ns.db
  if not db or type(t) ~= "table" then return nil end
  local H = db.house
  if H and not H.practice and H.accounts and t.name and H.accounts[t.name] == t then
    return t, "lbt" -- our house's account for that player
  end
  local s = db.session
  if s and t == s and not s.practice and s.partner and db.hostStats then
    local st = db.hostStats[s.partner]
    if type(st) == "table" then return st, "lbt" end -- our book with that house
  end
end

-- Every ledger entry as it's written (Fair.lua LedgerAppend).
local prevHook = ns.OnLedgerEntry
function ns.OnLedgerEntry(t, kind, a, b, ...)
  if prevHook then prevHook(t, kind, a, b, ...) end
  local store, key = pairFor(t)
  if not store then return end
  local c = t.lc or 0
  local T = store[key]
  -- a gap (the book jumped to the other side's head) restarts the count here
  if type(T) ~= "table" or T.lc ~= c - 1 then T = blank(c - 1) store[key] = T end
  add(T, kind, tonumber(a) or 0, tonumber(b) or 0)
  T.lc, T.t = c, time()
end

-- The other side counts from a later entry (it started or restarted there): follow it,
-- if our own kept ledger still reaches back that far. Only ever forward, so it can only
-- drop history, never add any.
local function follow(store, ledger, c0)
  local T = store and store.lbt
  if type(T) ~= "table" or not c0 or c0 <= T.c0 or c0 > T.lc then return end
  local R = LB.FromLedger(ledger, c0, T.lc)
  if R then R.t = T.t store.lbt = R end
end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local function num(v)
  local n = tonumber(v)
  if not n or n < 0 or n ~= math.floor(n) or n > LB.MAX then return nil end
  return n
end

local function okName(s) return type(s) == "string" and #s > 0 and #s <= 48 and not s:find("[:;~|]") end

local function pairText(name, T)
  return table.concat({ name, ("%.0f"):format(T.c0), ("%.0f"):format(T.lc), ("%.0f"):format(T.n),
    ("%.0f"):format(T.wager), ("%.0f"):format(T.won), ("%.0f"):format(T.best) }, ":")
end

local function parsePairs(list)
  local out, seen = {}, {}
  if list == "" then return out end
  local count = 0
  for item in (list .. ";"):gmatch("([^;]*);") do
    count = count + 1
    if count > LB.MAX_PAIRS then return nil end
    local name, c0, lc, n, w, won, best = strsplit(":", item)
    local e = { name = name, c0 = num(c0), lc = num(lc), n = num(n), wager = num(w), won = num(won), best = num(best) }
    if not okName(name) or seen[name] or not e.c0 or not e.lc or not e.n or not e.wager or not e.won or not e.best then return nil end
    if e.c0 > e.lc or e.n > e.lc - e.c0 or e.best > e.won then return nil end
    seen[name] = true
    out[name] = e
  end
  return out
end

-- A record's body, checked. nil when malformed (not kept, not passed on).
function LB.Parse(kind, body)
  if type(body) ~= "string" or #body > 1600 then return nil end
  local parts = { strsplit("~", body) }
  if parts[1] ~= "2" then return nil end
  if kind == LB.PLAYER then
    if #parts ~= 3 or (parts[2] ~= "on" and parts[2] ~= "nonet" and parts[2] ~= "off") then return nil end
    local p = parsePairs(parts[3])
    return p and { show = parts[2], pairs = p } or nil
  elseif kind == LB.HOUSE then
    if #parts ~= 2 then return nil end
    local p = parsePairs(parts[2])
    return p and { pairs = p } or nil
  end
end

-- Our pairs, most recently played first, for one side.
local function ours(list)
  local out = {}
  for name, store in pairs(list or {}) do
    local T = type(store) == "table" and store.lbt
    if type(T) == "table" and T.lc > T.c0 and okName(name) and not name:find("#", 1, true) then out[#out + 1] = { name, T } end
  end
  table.sort(out, function(a, b) return (a[2].t or 0) > (b[2].t or 0) end)
  local txt = {}
  for i = 1, math.min(#out, LB.MAX_PAIRS) do txt[i] = pairText(out[i][1], out[i][2]) end
  return table.concat(txt, ";"), #out
end

function LB.PlayerBody()
  local s = LB.Settings()
  local list, n = ours(ns.db.hostStats)
  if n == 0 then return nil end
  return table.concat({ "2", s.show and (s.hideNet and "nonet" or "on") or "off", list }, "~")
end

function LB.HouseBody()
  local H = ns.db.house
  if not H or H.practice then return nil end
  local list, n = ours(H.accounts)
  if n == 0 then return nil end
  return "2~" .. list
end

-- Sign and send what changed (or renew it). force: send now whatever the timer says.
function LB.Publish(force)
  local N, F = ns.Net, ns.Fair
  if not N or not F or not F.CanSign() then return end
  local s = LB.Settings()
  s.last = s.last or {}
  local sent
  for _, k in ipairs({ { LB.PLAYER, LB.PlayerBody() }, { LB.HOUSE, LB.HouseBody() } }) do
    local kind, body = k[1], k[2]
    local last = s.last[kind]
    if body and (force or not last or last.body ~= body or time() - (last.at or 0) >= LB.EVERY) then
      if N.Publish(kind, body, LB.TTL) then
        s.last[kind] = { body = body, at = time() }
        sent = true
      end
    end
  end
  return sent
end

function LB.Set(key, value)
  LB.Settings()[key] = value and true or false
  LB.Publish(true)
  ns.Fire("LEADERBOARD_CHANGED")
end

---------------------------------------------------------------------------
-- Matching: a pair counts when both sides signed the same thing
---------------------------------------------------------------------------

local function same(a, b)
  return a and b and a.c0 == b.c0 and a.lc == b.lc and a.n == b.n and a.wager == b.wager and a.won == b.won and a.best == b.best
end

local function match(house, player)
  local h, p = LB.houses[house], LB.players[player]
  local he, pe = h and h.pairs[player], p and p.pairs[house]
  if same(he, pe) then
    LB.agreed[house .. "\n" .. player] = { n = he.n, wager = he.wager, won = he.won, best = he.best, c0 = he.c0, lc = he.lc }
  end
end

-- A pair counts only while we hold BOTH characters' keys first-hand: a key passed on by a
-- third player costs nothing to make up, so one character could invent a house and a player
-- that "both signed" (security audit, 2026-12-18). Checked when the board is drawn, so a key
-- that becomes first-hand later brings the pair in.
local function firstHand(name)
  if name == ns.Me() then return true end
  local _, direct = ns.Fair.PinnedKey(name)
  return direct and true or false
end
LB.FirstHand = firstHand

local function apply(r)
  local p = LB.Parse(r.kind, r.body)
  if not p then return end
  if not firstHand(r.origin) and ns.Net and ns.Net.AskKey then ns.Net.AskKey(r.origin) end -- ask them themselves
  p.origin, p.exp = r.origin, r.exp
  if r.kind == LB.PLAYER then
    LB.players[r.origin] = p
    for host in pairs(p.pairs) do match(host, r.origin) end
  else
    LB.houses[r.origin] = p
    for player in pairs(p.pairs) do match(r.origin, player) end
  end
  -- the other side restarted its count: follow it if our ledger still reaches back
  local me, db = ns.Me(), ns.db
  if r.origin ~= me then
    local mine = p.pairs[me]
    if mine and r.kind == LB.HOUSE then
      local s = db.session
      local st = db.hostStats and db.hostStats[r.origin]
      if s and s.partner == r.origin and not s.practice then follow(st, s.ledger, mine.c0) end
    elseif mine and r.kind == LB.PLAYER then
      local a = db.house and db.house.accounts and db.house.accounts[r.origin]
      if a then follow(a, a.ledger, mine.c0) end
    end
  end
  ns.Fire("LEADERBOARD_CHANGED")
end
LB.Apply = apply

-- The board. kind: "net" or "best" (players), "volume" or "paid" (houses).
function LB.Rows(kind)
  local now = ns.Net and ns.Net.Clock() or time()
  for _, t in ipairs({ LB.players, LB.houses }) do
    for origin, p in pairs(t) do if p.exp and p.exp < now then t[origin] = nil end end
  end
  local players, houses = {}, {}
  for key, v in pairs(LB.agreed) do
    local house, player = key:match("^(.-)\n(.*)$")
    if firstHand(house) and firstHand(player) then
      local P = players[player] or { origin = player, n = 0, wager = 0, won = 0, best = 0, houses = 0 }
      players[player] = P
      local H = houses[house] or { origin = house, n = 0, wager = 0, won = 0, players = 0 }
      houses[house] = H
      P.n, P.wager, P.won, P.houses = P.n + v.n, P.wager + v.wager, P.won + v.won, P.houses + 1
      if v.best > P.best then P.best = v.best end
      H.n, H.wager, H.won, H.players = H.n + v.n, H.wager + v.wager, H.won + v.won, H.players + 1
    end
  end
  local list = {}
  if kind == "net" or kind == "best" then
    for name, P in pairs(players) do
      local rec = LB.players[name]
      -- listed only while their own record says so (a player who unticks leaves)
      if rec and rec.show ~= "off" then
        P.hideNet = rec.show == "nonet"
        P.net = P.won - P.wager
        list[#list + 1] = P
      end
    end
  else
    for _, H in pairs(houses) do list[#list + 1] = H end
  end
  local function key(e)
    if kind == "net" then return e.hideNet and -math.huge or e.net end
    if kind == "best" then return e.best end
    if kind == "volume" then return e.wager end
    return e.won
  end
  table.sort(list, function(a, b)
    local ka, kb = key(a), key(b)
    if ka ~= kb then return ka > kb end
    return a.origin < b.origin
  end)
  return list
end

-- Wiring into the Net (loaded after Net.lua).
if ns.Net then
  local N = ns.Net
  for _, kind in ipairs({ LB.PLAYER, LB.HOUSE }) do
    N.gate[kind] = function(r) return LB.Parse(r.kind, r.body) ~= nil end
    N.kinds[kind] = apply
  end
  function LB.Restore()
    local t = N.Clock()
    for _, r in pairs(N.DB().records or {}) do
      if (r.kind == LB.PLAYER or r.kind == LB.HOUSE) and r.exp > t then pcall(apply, r) end
    end
  end
  local function tick()
    LB.Publish()
    C_Timer.After(600, tick)
  end
  ns.On("LOGIN", function()
    LB.Restore()
    C_Timer.After(30, tick)
  end)
end
