-- The leaderboard: opt-in, signed records on Bilgewater Net.
--
-- Players who opt in share their real-gold totals: spins, net (unless they hide it) and
-- biggest win. Houses that opt in share their volume (gold wagered at the house) and
-- what they paid out. Each character signs its own record (Net.lua), so nobody can
-- post or change a line for someone else. The numbers are each character's own count
-- (Your stats, House stats), not checked by anyone else: the page says so.
--
-- Body (no "|"):  1~spins~net~best~bestGame~hSpins~hWager~hPaid
--   player part empty when not shared, net "x" when hidden; house part empty when not
--   shared. "off" withdraws a record shared before.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict decimals off the wire (Core.lua)
local LB = {}
ns.Leaderboard = LB

LB.KIND = "lb"
LB.TTL = 6 * 3600   -- a record lasts six hours...
LB.EVERY = 3600     -- ...and is renewed every hour while shared
LB.MAX = 1e15       -- copper; anything bigger is nonsense
LB.found = {}       -- origin -> parsed record

-- Your choices (account-wide, all off until you opt in).
function LB.Settings()
  local s = ns.db.lb
  if type(s) ~= "table" then s = {} ns.db.lb = s end
  s.player = s.player and true or false
  s.house = s.house and true or false
  s.hideNet = s.hideNet and true or false
  return s
end

local function num(v, allowNeg)
  local n = tonumber(v)
  if not n or n ~= math.floor(n) or math.abs(n) > LB.MAX then return nil end
  if n < 0 and not allowNeg then return nil end
  return n
end

-- A record's body, checked. nil when it's malformed (it isn't kept or passed on).
function LB.Parse(body)
  if type(body) ~= "string" or #body > 200 then return nil end
  if body == "off" then return { off = true } end
  local v, n, net, best, game, hn, hw, hp = strsplit("~", body)
  if v ~= "1" then return nil end
  local r = {}
  if n ~= "" then
    r.spins, r.best = num(n), num(best)
    if not r.spins or not r.best then return nil end
    if net == "x" then r.hideNet = true else r.net = num(net, true) if not r.net then return nil end end
    if game ~= "" and not ns.IsGame(game) then return nil end
    r.bestGame = game ~= "" and game or nil
    r.player = true
  elseif (net or "") ~= "" or (best or "") ~= "" or (game or "") ~= "" then
    return nil
  end
  if (hn or "") ~= "" then
    r.hSpins, r.wager, r.paid = num(hn), num(hw), num(hp)
    if not r.hSpins or not r.wager or not r.paid then return nil end
    r.house = true
  elseif (hw or "") ~= "" or (hp or "") ~= "" then
    return nil
  end
  if not r.player and not r.house then return { off = true } end
  return r
end

-- What we'd share now, from Your stats (real gold) and House stats.
function LB.Body()
  local s = LB.Settings()
  if not s.player and not s.house then return "off" end
  local p = { "1", "", "", "", "", "", "", "" }
  if s.player then
    local t = ns.StatTotals(ns.Stats().real)
    p[2], p[4], p[5] = tostring(t.n), tostring(t.best or 0), (t.bestGame and ns.IsGame(t.bestGame)) and t.bestGame or ""
    p[3] = s.hideNet and "x" or tostring(t.win - t.cost)
  end
  if s.house and ns.HouseStats then
    local hs = ns.HouseStats()
    p[6], p[7], p[8] = tostring(hs.n or 0), tostring(hs.wager or 0), tostring(hs.paid or 0)
  end
  return table.concat(p, "~")
end

-- Sign and send our record when it changed, or to renew it; "off" once to withdraw.
function LB.Publish(force)
  local N, F = ns.Net, ns.Fair
  if not N or not F or not F.CanSign() then return end
  local s = LB.Settings()
  local body = LB.Body()
  if body == "off" and not s.shared then return end -- never shared: nothing to withdraw
  if not force and body == s.lastBody and time() - (s.lastAt or 0) < LB.EVERY then return end
  local r = N.Publish(LB.KIND, body, LB.TTL)
  if r then
    s.lastBody, s.lastAt = body, time()
    s.shared = body ~= "off" or nil
  end
  return r
end

-- Settings changed on the page: share or withdraw at once.
function LB.Set(key, value)
  LB.Settings()[key] = value and true or false
  LB.Publish(true)
  ns.Fire("LEADERBOARD_CHANGED")
end

local function apply(r)
  local p = LB.Parse(r.body)
  if not p or p.off then LB.found[r.origin] = nil
  else
    p.origin, p.exp = r.origin, r.exp
    LB.found[r.origin] = p
  end
  ns.Fire("LEADERBOARD_CHANGED")
end

-- The rows for the page. kind: "net" or "best" (players), "volume" or "paid" (houses).
function LB.Rows(kind)
  local now = ns.Net and ns.Net.Clock() or time()
  local list = {}
  for origin, p in pairs(LB.found) do
    if p.exp and p.exp < now then LB.found[origin] = nil
    elseif (kind == "net" or kind == "best") and p.player then list[#list + 1] = p
    elseif (kind == "volume" or kind == "paid") and p.house then list[#list + 1] = p end
  end
  local function key(p)
    if kind == "net" then return p.hideNet and -math.huge or p.net end
    if kind == "best" then return p.best end
    if kind == "volume" then return p.wager end
    return p.paid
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
  N.gate[LB.KIND] = function(r) return LB.Parse(r.body) ~= nil end
  N.kinds[LB.KIND] = apply

  local function restore()
    local t = N.Clock()
    for _, r in pairs(N.DB().records or {}) do
      if r.kind == LB.KIND and r.exp > t then pcall(apply, r) end
    end
  end
  LB.Restore = restore

  local function tick()
    LB.Publish()
    C_Timer.After(600, tick)
  end
  ns.On("LOGIN", function()
    restore()
    C_Timer.After(30, tick)
  end)
end
