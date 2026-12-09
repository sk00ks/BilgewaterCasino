-- Trade watch: a warning flag when an addon goes quiet in the middle of a table trade.
-- (owner, 2026-12-08: "a special warning flag should be attached to the debt record if
-- either player's addon is closed in the middle of a transaction ... the flag would
-- indicate that the trade transaction was in process when an addon was disabled, and
-- whether the player went offline when this happened".)
--
-- While a trade window with a table partner is open, and for a short while after it
-- closes (until the trade is booked), both addons ping each other every few seconds.
-- If the other addon stops answering, this client writes down what it saw, signs it,
-- and shows it: on My table / My house, on the debt board and Bilgewater Net (a count next
-- to the name), to the other player when their addon is back, and to the dispute
-- resolver (TW.Between). It is ONE side's report, labelled as such: it moves no gold,
-- changes no balance and doesn't freeze anything by itself. If the books really differ
-- once both addons talk again, the balance check freezes the account as usual.
--
-- Wire: its own addon-message prefix (TW.PREFIX), so the table protocol (ns.PROTOCOL)
-- and the build fingerprint don't change. Older clients never answer a ping, so they
-- are never flagged (we can't tell "old version" from "addon off" for them).
--   P|state          ping (state: open, closed, done, idle); answered with A
--   A|state          answer
--   F|fields...|sig  a flag the sender raised about us (fields as in flagText)
--   K|id             got it
--
-- Net record "flag:<subject>" (signed by the reporter):
--   n~id~t~phase~role~kind~agreed~gave~got~done~delta~off~silent~with
--   n: how many flags this reporter has raised about the subject; the rest: the latest.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair

local TW = {}
ns.TradeWatch = TW
TW.PREFIX = "BWTRADEW"
TW.PING_EVERY = 3     -- seconds between pings while a watch is live
TW.SILENT = 8         -- this long without a word from them: probe once more
TW.PROBE = 3          -- ...and wait this long for a bounce or "has gone offline"
TW.AFTER_CLOSED = 12  -- keep watching after a cancelled trade window (a reload closes it)
TW.AFTER_DONE = 20    -- keep watching after a completed trade, until it's booked
TW.CAPABLE = 600      -- they answered a ping this recently: their addon has the watch
TW.KEEP = 60          -- flags kept per character
TW.TTL = 30 * 86400   -- how long a flag record lives on Bilgewater Net

ns.PER_CHAR.tradeFlags = true
ns.PER_CHAR.tradeWatchLive = true
local function db()
  local d = ns.db.tradeFlags
  if not d then d = {} ns.db.tradeFlags = d end
  d.mine = d.mine or {}   -- flags this character raised (list, newest last)
  d.about = d.about or {} -- flags others raised about this character (list)
  d.net = d.net or {}     -- subject -> origin -> parsed net record
  d.n = d.n or {}         -- subject -> how many flags this character raised about them
  return d
end
TW.db = db

local function now() return ns.Board and ns.Board.Now and ns.Board.Now() or time() end
local function clean(s) return (tostring(s or ""):gsub("[|~\n]", " ")) end
-- a flag's time as text: date() gives nil (or errors) for a negative, fractional or far-off
-- time, and the time in a flag comes from the other side (or from Bilgewater Net)
local function stamp(t)
  t = tonumber(t)
  if not t or t < 0 or t > 2147483647 then return "?" end
  return date("%m-%d %H:%M", math.floor(t)) or "?"
end

local heard = {}   -- name -> GetTime() we last got any addon message from them
local pinged = {}  -- name -> GetTime() they last answered or sent a ping (their addon has the watch)
local lastCmd = {} -- name -> the last thing we heard from them ("BWCASINO BAL", ...)
local offline = {} -- name -> GetTime() a bounce or "has gone offline" said so
local sentAt = {}  -- name -> GetTime() we last pinged them
local W = {}       -- partner -> live watch
-- whoever we're trading with is a table partner for the message gate (Core.lua)
table.insert(ns.PartnerChecks, function(name) return W[name] ~= nil end)
TW.watches = W

local function send(to, ...)
  local msg = table.concat({ ... }, "|")
  local target = ns.WhisperTarget and ns.WhisperTarget(to) or to
  if type(target) == "string" and ns.whisperedAt then ns.whisperedAt[target:lower()] = GetTime() end
  C_ChatInfo.SendAddonMessage(TW.PREFIX, msg, "WHISPER", target)
end

local function ping(to, state)
  sentAt[to] = GetTime()
  send(to, "P", state or "idle")
end

---------------------------------------------------------------------------
-- Flags
---------------------------------------------------------------------------

local FIELDS = { "id", "rep", "who", "with", "t", "phase", "role", "kind", "agreed", "gave", "got", "done", "delta", "off", "silent", "last" }
local WIRE = { "id", "t", "phase", "role", "kind", "agreed", "gave", "got", "done", "delta", "off", "silent", "last" }
local function flagText(f)
  local out = { "BWFLAG" }
  for i = 2, #FIELDS do out[#out + 1] = clean(f[FIELDS[i]]) end
  return table.concat(out, "|")
end
TW.FlagText = flagText

local PHASE = {
  offer = "after the offer was accepted, before the trade",
  open = "with the trade window open",
  accepted = "after both pressed Trade",
  done = "after the trade went through, before it was booked",
  closed = "just after the trade window closed",
  reload = "while the trade window was open (this client was reloaded or closed)",
}
local OFF = {
  offline = "and their character went offline",
  online = "while their character stayed online",
  unknown = "(couldn't tell if they went offline)",
  self = "(our own addon)",
}

-- One line a person can read.
function TW.Describe(f)
  local who = f.who == ns.Me() and "Your" or (ns.ShortName(f.who) .. "'s")
  local gold = ""
  if (tonumber(f.gave) or 0) > 0 or (tonumber(f.got) or 0) > 0 then
    gold = (" Gold in the window: %s gave %s, %s gave %s."):format(ns.ShortName(f.rep), ns.Money(tonumber(f.gave) or 0, true),
      ns.ShortName(f.with == f.rep and f.who or f.with), ns.Money(tonumber(f.got) or 0, true))
  end
  local done = tostring(f.done) == "1" and (" The trade went through (gold moved: %s)."):format(ns.Money(math.abs(tonumber(f.delta) or 0), true))
    or " No gold changed hands."
  local agreed = (tonumber(f.agreed) or 0) > 0 and (" Agreed %s of %s."):format(f.kind == "pay" and "payout" or "deposit", ns.Money(tonumber(f.agreed), true)) or ""
  return ("%s addon went silent %s%s%s.%s%s%s |cffaaaaaa(%s's report, %s)|r"):format(who, PHASE[f.phase] or f.phase or "?",
    f.off == "self" and "" or (", " .. (OFF[f.off] or "")), f.off == "self" and "" or (" (no answer for %ss)"):format(f.silent or "?"),
    agreed, gold, done, ns.ShortName(f.rep), stamp(f.t))
end

local function netBody(f, n)
  return table.concat({ n, f.id, f.t, f.phase, f.role, f.kind, f.agreed, f.gave, f.got, f.done, f.delta, f.off, f.silent, clean(f.with) }, "~")
end

local function publish(f)
  local d = db()
  d.n[f.who] = (d.n[f.who] or 0) + 1
  if ns.Net and ns.Net.Publish then ns.Net.Publish("flag:" .. f.who, netBody(f, d.n[f.who]), TW.TTL) end
end

local function keep(list, f)
  list[#list + 1] = f
  while #list > TW.KEEP do table.remove(list, 1) end
end

-- Sign, keep, show and spread a flag.
local function raise(f)
  f.rep = ns.Me()
  f.t = now()
  f.id = ns.sha256(flagText(f) .. GetTime()):sub(1, 12)
  f.sig = F.CanSign() and F.SignHex(flagText(f)) or ""
  local d = db()
  keep(d.mine, f)
  if f.who ~= ns.Me() then f.toSend = true end
  publish(f)
  ns.Log("TRADE WARNING: %s", TW.Describe(f))
  ns.Print("|cffff4040Trade warning:|r %s", TW.Describe(f))
  ns.Fire("TRADE_FLAG", f)
  ns.Fire("SESSION_CHANGED") ns.Fire("HOUSE_CHANGED")
  if f.toSend then TW.Deliver(f.who) end
  return f
end

-- Send the flags we raised about name that they haven't confirmed (they're back).
function TW.Deliver(name)
  for _, f in ipairs(db().mine) do
    if f.toSend and f.who == name and (not f.sentAt or GetTime() - f.sentAt > 5) then
      f.sentAt = GetTime()
      -- (rep, who and with are the sender and the receiver: left off to fit one message)
      local out = { "F" }
      for _, k in ipairs(WIRE) do out[#out + 1] = clean(f[k]) end
      out[#out + 1] = f.sig or ""
      send(name, table.concat(out, "|"))
    end
  end
end

---------------------------------------------------------------------------
-- Watching a trade
---------------------------------------------------------------------------

local function unitFor(name)
  for _, u in ipairs({ "NPC", "target", "party1", "party2", "party3", "party4" }) do
    if UnitExists and UnitExists(u) and ns.FullName(ns.UnitFull(u)) == name then return u end
  end
end

local function snapshot(w)
  local t = ns.trade
  if t and t.partner == w.partner and not w.closed then
    w.gave = math.max(w.gave or 0, GetPlayerTradeMoney and GetPlayerTradeMoney() or 0)
    w.got = math.max(w.got or 0, GetTargetTradeMoney and GetTargetTradeMoney() or 0)
  end
end

-- Did they go offline, as far as we can tell?
local function offState(w)
  local o = offline[w.partner]
  if o and o >= w.start - 1 then return "offline" end
  local u = unitFor(w.partner)
  if u and UnitIsConnected then
    if UnitIsConnected(u) == false then return "offline" end
    if UnitIsConnected(u) then return "online" end
  end
  -- our pings go by whisper: one to an offline character bounces at once
  if sentAt[w.partner] and GetTime() - sentAt[w.partner] >= 2 then return "online" end
  return "unknown"
end

local function finish(w, why)
  W[w.partner] = nil
  ns.db.tradeWatchLive = nil
end

local function flag(w)
  w.flagged = true
  local silent = math.floor(GetTime() - math.max(heard[w.partner] or w.start, w.start - TW.CAPABLE))
  local phase = w.done and "done" or w.closed and "closed" or w.accepted and "accepted" or "open"
  local f = {
    who = w.partner, with = ns.Me(), role = w.role or "?", kind = w.kind or "?", agreed = w.agreed or 0,
    gave = w.gave or 0, got = w.got or 0, done = w.done and 1 or 0, delta = (GetMoney and GetMoney() or 0) - (w.money0 or 0),
    phase = phase, off = offState(w), silent = silent, last = (lastCmd[w.partner] or ""):sub(1, 8),
  }
  w.flag = raise(f)
end

local function step(partner, w, t)
  snapshot(w)
  -- they spoke after the trade went through (or the window closed): their addon saw it,
  -- so nothing was cut off; stop watching
  local after = w.done and w.doneAt or (w.closed and w.closedAt)
  if not w.flagged and after and (heard[partner] or 0) > after + 0.5 then return finish(w) end
  local quiet = t - math.max(heard[partner] or 0, w.start)
  if not w.flagged and w.capable then
    if quiet >= TW.SILENT + TW.PROBE and w.probed then
      flag(w)
    elseif quiet >= TW.SILENT and not w.probed then
      w.probed = t
      ping(partner, w.closed and "closed" or "open")
    end
  end
  if quiet < TW.SILENT then w.probed = nil end
  if w.endAt and (t >= w.endAt + TW.SILENT + TW.PROBE + 1 or (t >= w.endAt and not w.probed)) then return finish(w) end
  if not w.probed and (not sentAt[partner] or t - sentAt[partner] >= TW.PING_EVERY) then
    ping(partner, w.done and "done" or w.closed and "closed" or "open")
  end
end

local function tick()
  local t = GetTime()
  for partner, w in pairs(W) do step(partner, w, t) end
  if next(W) then C_Timer.After(1, tick) else TW.ticking = nil end
end

local function startTicking()
  if TW.ticking then return end
  TW.ticking = true
  C_Timer.After(1, tick)
end

function TW.Start(partner, role)
  if not partner or partner == ns.Me() then return end
  local w = W[partner]
  if not w or w.endAt then
    w = { partner = partner, role = role, start = GetTime(), st = now(), money0 = GetMoney and GetMoney() or 0 }
    W[partner] = w
  end
  w.role = role or w.role
  w.capable = w.capable or (pinged[partner] and GetTime() - pinged[partner] < TW.CAPABLE) or false
  local i = ns.tradeIntent and ns.tradeIntent[partner]
  local s = ns.db.session
  local pd = s and s.partner == partner and s.pendingDeposit
  local pp = ns.db.house and ns.db.house.pendingPayout
  if pp and pp.name ~= partner then pp = nil end
  if pd then w.kind, w.agreed = "dep", pd.amount
  elseif pp then w.kind, w.agreed = "pay", pp.amount
  elseif i and i.dep then w.kind, w.agreed = "dep", i.dep.amount
  elseif i and i.pay then w.kind, w.agreed = "pay", i.pay.amount end
  ns.db.tradeWatchLive = { partner = partner, t = now(), kind = w.kind, agreed = w.agreed, role = w.role }
  ping(partner, "open")
  startTicking()
end

local function closed(done)
  for _, w in pairs(W) do
    if not w.endAt then
      snapshot(w)
      w.closed = true
      w.closedAt = w.closedAt or GetTime()
      w.done = done or w.done
      w.endAt = GetTime() + (w.done and TW.AFTER_DONE or TW.AFTER_CLOSED)
      ns.db.tradeWatchLive = nil
    end
  end
end

ns.On("TRADE_SHOW", function(role, partner) TW.Start(partner, role) end)
ns.On("TABLE_TRADE", function(partner, tt)
  local w = partner and W[partner]
  if w and type(tt) == "table" then
    w.kind = tt.kind or w.kind
    w.agreed = tt.amount or w.agreed
    w.done = true
    w.doneAt = w.doneAt or GetTime()
    if w.endAt then w.endAt = math.max(w.endAt, GetTime() + TW.AFTER_DONE - 1) end
  end
end)

---------------------------------------------------------------------------
-- Our own addon was reloaded or closed during a trade: say so ourselves
---------------------------------------------------------------------------

ns.On("LOGIN", function()
  local live = ns.db.tradeWatchLive
  ns.db.tradeWatchLive = nil
  if type(live) ~= "table" or not live.partner or now() - (live.t or 0) > 600 then return end
  raise({ who = ns.Me(), with = live.partner, role = live.role or "?", kind = live.kind or "?", agreed = live.agreed or 0,
    gave = 0, got = 0, done = 0, delta = 0, phase = "reload", off = "self", silent = 0, last = "" })
end)

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------

-- A table partner (Core.lua's gate list: our host, our house's players, our dispute and trade
-- partners), or someone a flag of ours names: who may send us a flag about a trade with them.
function TW.Related(name)
  if ns.Gate and ns.Gate.TierOf and ns.Gate.TierOf(name) == "table" then return true end
  for _, x in ipairs(db().mine) do if x.who == name or x.with == name then return true end end
  return false
end

function TW.OnMessage(prefix, text, channel, sender)
  if prefix ~= TW.PREFIX and prefix ~= ns.PREFIX and prefix ~= (ns.Dispute and ns.Dispute.PREFIX) then return end
  if type(text) ~= "string" or #text > ns.MAX_WIRE then return end
  sender = ns.FullName(sender)
  if not sender or sender == ns.Me() then return end
  heard[sender] = GetTime()
  offline[sender] = nil
  if prefix ~= TW.PREFIX then
    local cmd = type(text) == "string" and text:match("^([^|]*)") or ""
    lastCmd[sender] = cmd
    -- an offer or its answer: make sure we know their addon has the watch before the trade
    if (cmd == "TRI" or cmd == "TRA") and channel == "WHISPER" and not (sentAt[sender] and GetTime() - sentAt[sender] < 5) then
      ping(sender, "idle")
    end
    TW.Deliver(sender)
    return
  end
  if channel ~= "WHISPER" then return end
  local f = {}
  for x in (text .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end
  local cmd = f[1]
  if cmd == "P" or cmd == "A" then
    pinged[sender] = GetTime()
    local w = W[sender]
    if w then w.capable = true end
    if cmd == "P" then send(sender, "A", w and (w.done and "done" or w.closed and "closed" or "open") or "idle") end
    TW.Deliver(sender)
  elseif cmd == "F" then
    -- only someone we trade with can report on a trade with us: a stranger's "flags" would
    -- push real ones out of the kept list. Not answered, so a real reporter sends it again.
    if not TW.Related(sender) then return end
    local r = { rep = sender, who = ns.Me(), with = sender }
    for i, k in ipairs(WIRE) do r[k] = f[i + 1] end
    r.sig = f[#WIRE + 2]
    if not r.id or r.id == "" then return end
    send(sender, "K", r.id)
    local d = db()
    for _, x in ipairs(d.about) do if x.id == r.id then return end end
    local pk = F.PinnedKey and F.PinnedKey(sender)
    r.verified = pk and r.sig ~= "" and F.VerifyHex(pk, flagText(r), r.sig) or false
    keep(d.about, r)
    ns.Log("%s flagged a trade with you: %s", sender, TW.Describe(r))
    ns.Print("|cffff8040%s's addon recorded a trade warning about you:|r %s", ns.ShortName(sender), TW.Describe(r))
    ns.Fire("TRADE_FLAG", r)
    ns.Fire("SESSION_CHANGED") ns.Fire("HOUSE_CHANGED")
  elseif cmd == "K" then
    -- only the person a flag is about confirms it (its id is on Bilgewater Net for anyone to see)
    for _, x in ipairs(db().mine) do if x.id == f[2] and x.who == sender then x.toSend = nil x.delivered = now() end end
  end
end

-- "No player named X is currently playing." (our whisper bounced) or "X has gone offline."
local function offlinePattern(fmt)
  if not fmt then return nil end
  return "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
end
ns.On("SYSTEM_MESSAGE", function(msg)
  if type(msg) ~= "string" then return end
  local who
  for _, fmt in ipairs({ ERR_CHAT_PLAYER_NOT_FOUND_S, ERR_FRIEND_OFFLINE_S or "%s has gone offline." }) do
    local p = offlinePattern(fmt)
    who = p and msg:match(p)
    if who then break end
  end
  if not who then return end
  who = ns.FullName(who)
  for partner in pairs(W) do
    if ns.SameName(partner, who) or ns.SameName(ns.ShortName(partner), who) then offline[partner] = GetTime() end
  end
end)

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(TW.PREFIX) end
local frame = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_ADDON", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "TRADE_MONEY_CHANGED", "UI_INFO_MESSAGE" }) do frame:RegisterEvent(e) end
frame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "CHAT_MSG_ADDON" then
    -- our own prefix goes through the gate (Core.lua); on the others we only note who's online
    if a1 == TW.PREFIX and not ns.Admit(a1, a2, a3, a4, TW.OnMessage) then return end
    return TW.OnMessage(a1, a2, a3, a4)
  end
  if event == "TRADE_ACCEPT_UPDATE" then
    for _, w in pairs(W) do
      snapshot(w)
      if not w.closed and (a1 == 1 or a1 == true) and (a2 == 1 or a2 == true) then w.accepted = true end
    end
  elseif event == "TRADE_MONEY_CHANGED" then
    for _, w in pairs(W) do snapshot(w) end
  elseif event == "UI_INFO_MESSAGE" then
    local msg = type(a1) == "string" and a1 or a2
    if msg == ERR_TRADE_COMPLETE then
      for _, w in pairs(W) do
        w.done = true
        w.doneAt = w.doneAt or GetTime()
        if w.endAt then w.endAt = math.max(w.endAt, GetTime() + TW.AFTER_DONE - 1) end
      end
      closed(true)
    end
  elseif event == "TRADE_CLOSED" then
    closed(false)
  end
end)

---------------------------------------------------------------------------
-- Bilgewater Net: "flag:<subject>" records, a count next to each name
---------------------------------------------------------------------------

local function parseNet(r)
  local f = {}
  for x in (r.body .. "~"):gmatch("([^~]*)~") do f[#f + 1] = x end
  local n = tonumber(f[1])
  if not n or n < 1 or n > 100000 or n ~= math.floor(n) or #f < 14 then return nil end
  return { n = n, id = f[2], t = tonumber(f[3]), phase = f[4], role = f[5], kind = f[6], agreed = f[7], gave = f[8], got = f[9],
    done = f[10], delta = f[11], off = f[12], silent = f[13], with = f[14], rep = r.origin, seq = r.seq }
end

local function apply(r)
  local who = r.kind:sub(6)
  local p = parseNet(r)
  if not p or who == "" then return end
  p.who = who
  local d = db()
  d.net[who] = d.net[who] or {}
  d.net[who][r.origin] = p
  ns.Fire("BOARD_CHANGED")
end

if ns.Net then
  local function chain(t, mine)
    local mt = getmetatable(t) or {}
    local old = mt.__index
    setmetatable(t, { __index = function(tab, kind)
      if type(kind) == "string" and kind:sub(1, 5) == "flag:" then return mine end
      if type(old) == "function" then return old(tab, kind) end
      if type(old) == "table" then return old[kind] end
    end })
  end
  chain(ns.Net.kinds, apply)
  -- a flag record must parse, and a reporter can't flag themselves on the net from someone else's name
  chain(ns.Net.gate, function(r) return parseNet(r) ~= nil end)
end

-- How many players have flagged name mid-trade (us included). Each reporter counts once:
-- a Net record's own running total (p.n) is only that reporter's claim, and one Net member
-- could put any number there (audit, 2026-12-09), so it never adds to the count.
function TW.Count(name)
  if not name then return 0 end
  local d, n = db(), 0
  local me = ns.Me()
  for origin in pairs(d.net[name] or {}) do
    if origin ~= me and origin ~= name then n = n + 1 end
  end
  if (d.n[name] or 0) > 0 then n = n + 1 end
  return n
end

-- " (2 trade flags)" for a name, or "".
function TW.Tag(name)
  local n = TW.Count(name)
  if n <= 0 then return "" end
  return (" |cffff8040(flagged by %d)|r"):format(n)
end

-- Every flag this client knows of between two characters (for the dispute window), newest first.
function TW.Between(a, b)
  local d, out, seen = db(), {}, {}
  local function add(f)
    if f.id and seen[f.id] then return end
    if (ns.SameName(f.who, a) and ns.SameName(f.with, b)) or (ns.SameName(f.who, b) and ns.SameName(f.with, a)) then
      if f.id then seen[f.id] = true end
      out[#out + 1] = f
    end
  end
  for _, f in ipairs(d.mine) do add(f) end
  for _, f in ipairs(d.about) do add(f) end
  for who, list in pairs(d.net) do
    for _, p in pairs(list) do add(p) end
  end
  table.sort(out, function(x, y) return (tonumber(x.t) or 0) > (tonumber(y.t) or 0) end)
  return out
end

-- The newest flag between us and partner in the last day, as a line for My table / My house.
function TW.Line(partner)
  local list = TW.Between(ns.Me(), partner)
  local f = list[1]
  if not f or now() - (tonumber(f.t) or 0) > 86400 then return nil end
  return ("|cffff4040Trade warning:|r %s%s"):format(TW.Describe(f), #list > 1 and ("  |cffaaaaaa(+%d older)|r"):format(#list - 1) or "")
end

-- /bilgewater flags [name]
function TW.Slash(rest)
  local name = rest and rest ~= "" and ns.FullName(rest) or nil
  local list = {}
  local d = db()
  for _, f in ipairs(d.mine) do if not name or ns.SameName(f.who, name) or ns.SameName(f.with, name) then list[#list + 1] = f end end
  for _, f in ipairs(d.about) do if not name or ns.SameName(f.rep, name) then list[#list + 1] = f end end
  if #list == 0 then
    ns.Print("No trade warnings%s.%s", name and (" with " .. ns.ShortName(name)) or "",
      name and TW.Count(name) > 0 and (" %d player%s flagged them on Bilgewater Net."):format(TW.Count(name), TW.Count(name) == 1 and "" or "s") or "")
    return
  end
  for i = math.max(1, #list - 9), #list do ns.Print("%s", TW.Describe(list[i])) end
end
