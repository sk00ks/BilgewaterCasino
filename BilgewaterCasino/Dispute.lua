-- Dispute resolver: when a house's book and a player's book disagree, both clients
-- swap their ledger entries for that pair and line them up, so both people see where
-- the books part and what correction would close the gap.
-- (owner, 2026-12-08: "a script that runs within the addon's UI that cross references
-- the logs ... to help come to a resolution".)
--
-- Nothing here moves gold or changes a balance. A correction still goes through the
-- house's settlement offer (House.lua proposeSettle, ADJ), which the player's addon has
-- to accept. The freeze on further play while a dispute is open lives in the money code
-- (ns.DisputeOpen / ns.DisputeMark / ns.DisputeClear); this file only shows and calls it.
--
-- Wire: its own addon-message prefix (D.PREFIX), so clients without this file never see
-- these messages and the table protocol (ns.PROTOCOL) and build fingerprint don't change.
-- WHISPER only. side: H = the house's book of the player, P = the player's book at the house.
--   Q|side|from|back            send me your book (side = which of yours), entries from count `from`;
--                               back = 1: then ask for mine (an answer's ask carries 0, so it never loops)
--   E|side|c|kind|ref|a|b|t|h   one ledger entry (the same fields Fair.lua chains)
--   L|side|text                 one line from the sender's own log that mentions the other
--   S|side|lc|lh|bal|n|own|sig  end of the book: head, balance, entries sent, the sender's own
--                               count if it differs, and the sender's signature over all of it
--   N|side|why                  no book to send
--   W|side|st|lt|dir|amount|agreed|booked  one table trade the sender saw (see TABLE_TRADE below)
--   V|side|since|off            when the sender started keeping those (server time), and its clock offset
--   C|side|c|id|delta           a correction the sender saw accepted (c: its ledger entry, house only)
--   R|H|delta|reason            player -> house: please offer me this correction
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair

local D = {}
ns.Dispute = D
D.PREFIX = "BWDISPUTE"
D.MAX_ENTRIES = 300
D.MAX_LINES = 30
D.ANSWER_GAP = 3    -- seconds between two answers to the same asker
D.MAX_TRADES = 100

-- our copies of the other side's books, and our own player-side books across sittings
ns.PER_CHAR.disputes = true
local function ddb()
  local d = ns.db.disputes
  if not d then d = {} ns.db.disputes = d end
  d.played = d.played or {} -- host -> { entries, lc, lh, bal, t }
  d.got = d.got or {}       -- "name|side" -> their book as they sent it
  d.asks = d.asks or {}     -- player -> correction they asked us (the house) to offer
  d.trades = d.trades or {} -- partner -> { since, list }: every table trade this client saw
  d.fixes = d.fixes or {}     -- "house|player" -> { {c, id, delta} } corrections accepted
  d.settled = d.settled or {} -- "house|player" -> { [item id] = time } handled by a correction
  return d
end
D.db = ddb

local function opp(side) return side == "H" and "P" or "H" end

-- A time from the other side, as text: date() gives nil (or errors) for one that is
-- negative, fractional or past 2038, so anything off the wire goes through here.
local function clock(fmt, t)
  t = tonumber(t)
  if not t or t < 0 or t > 2147483647 then return "?" end
  return date(fmt, math.floor(t)) or "?"
end
D.Clock = clock
D.Opp = opp

---------------------------------------------------------------------------
-- Books
---------------------------------------------------------------------------

-- What one entry did to the player's balance.
local GAIN = { open = 1, late = 1, dep = 1, mdep = 1, pay = -1, mpay = -1, pits = -1, pitb = -1, pitw = 1 }
function D.Effect(e)
  local a, b = tonumber(e.a) or 0, tonumber(e.b) or 0
  if e.kind == "spin" then return b - a end
  return (GAIN[e.kind] or 0) * a
end

-- "spin 14: bet 1g, won 3g" / "deposit 5g"
local KIND = { open = "opening balance", late = "late win", dep = "deposit", mdep = "mail deposit",
  pay = "payout", mpay = "mail payout", pits = "deathroll stake", pitb = "deathroll rail bet", pitw = "deathroll winnings" }
function D.Describe(e)
  if not e then return "" end
  if e.kind == "spin" then
    local b = tonumber(e.b) or 0
    return ("spin %s: bet %s%s"):format(e.ref, ns.Money(tonumber(e.a) or 0, true), b > 0 and (", won " .. ns.Money(b, true)) or "")
  end
  return ("%s %s"):format(KIND[e.kind] or e.kind, ns.Money(tonumber(e.a) or 0, true))
end

-- The player's book at a house outlives the seat: every entry is copied as it's made.
local prevHook = ns.OnLedgerEntry
function ns.OnLedgerEntry(t, ...)
  if prevHook then prevHook(t, ...) end
  local s = ns.db and ns.db.session
  if not s or t ~= s or s.practice or not s.partner then return end
  local e = s.ledger and s.ledger[#s.ledger]
  if not e then return end
  local arch = ddb().played[s.partner]
  if not arch then arch = { entries = {} } ddb().played[s.partner] = arch end
  local L = arch.entries
  -- a new sitting restarts from the house's head: keep the old entries below it
  while L[#L] and L[#L].c >= e.c do table.remove(L) end
  L[#L + 1] = { c = e.c, kind = e.kind, ref = e.ref, a = e.a, b = e.b, h = e.h, t = e.t }
  while #L > D.MAX_ENTRIES do table.remove(L, 1) end
  arch.lc, arch.lh, arch.bal, arch.t = s.lc, s.lh, s.balance, time()
end

-- the head moves without an entry when the house tells us of ones we missed: keep up
local function noteHead()
  local s = ns.db and ns.db.session
  local arch = s and not s.practice and s.partner and ddb().played[s.partner]
  if arch and s.lc and s.lc >= (arch.lc or 0) then arch.lc, arch.lh, arch.bal = s.lc, s.lh, s.balance end
end
ns.On("SESSION_CHANGED", noteHead)
ns.On("HOST_SIGNED", noteHead)

-- One of my books. side H: my house's book of player `other`; side P: my book at house `other`.
-- { entries, lc, lh, bal, own } (own: this client's own count when it took the house's figure)
function D.Book(side, other)
  if not other then return nil end
  if side == "H" then
    local H = ns.db.house
    local a = H and not H.practice and H.accounts and H.accounts[other]
    if not a then return nil end
    return { entries = a.ledger or {}, lc = a.lc or 0, lh = a.lh, bal = a.balance or 0 }
  end
  local s = ns.db.session
  local arch = ddb().played[other]
  if s and not s.practice and s.partner == other then
    local list = (arch and #arch.entries > 0) and arch.entries or s.ledger or {}
    local own = s.drift and s.drift.mine
    if own == s.balance then own = nil end
    return { entries = list, lc = s.lc or 0, lh = s.lh, bal = s.balance or 0, own = own, live = true }
  end
  if arch then
    local c = ns.db.myClaims and ns.db.myClaims[other]
    return { entries = arch.entries, lc = arch.lc or 0, lh = arch.lh, bal = (c and c.bal) or arch.bal or 0 }
  end
  local c = ns.db.myClaims and ns.db.myClaims[other]
  if c and (c.lc or c.bal) then return { entries = {}, lc = c.lc or 0, lh = c.lh, bal = c.bal or 0 } end
end

-- Which books I keep with this person: "H", "P", or both (two players who host each other).
function D.Sides(other)
  local out = {}
  if D.Book("H", other) then out[#out + 1] = "H" end
  if D.Book("P", other) then out[#out + 1] = "P" end
  return out
end

-- House and player names for a pair, from my side of it.
function D.Pair(other, mySide)
  if mySide == "H" then return ns.Me(), other end
  return other, ns.Me()
end

-- Lines from my own log about this person that a dispute may turn on.
local LOGWORDS = { "trade", "deposit", "paid", "payout", "mail", "correction", "counted", "booked", "private",
  "balance", "ledger", "mismatch", "sync", "settle" }
function D.LogLines(other, max)
  max = max or D.MAX_LINES
  local h = ns.db.history or {}
  local short = ns.ShortName(other)
  local out = {}
  for i = #h, 1, -1 do
    local line = h[i]
    if type(line) == "string" and (line:find(other, 1, true) or (short and short ~= "" and line:find(short, 1, true))) then
      local low = line:lower()
      for _, w in ipairs(LOGWORDS) do
        if low:find(w, 1, true) then
          table.insert(out, 1, line)
          break
        end
      end
      if #out >= max then break end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- The wire
---------------------------------------------------------------------------

local out, pumping = {}, false
local queuedTo = {} -- name -> messages to them still waiting in out
local function rawSend(msg, to)
  local target = ns.WhisperTarget and ns.WhisperTarget(to) or to
  if type(target) == "string" and ns.whisperedAt then ns.whisperedAt[target:lower()] = GetTime() end
  local r = select(-1, C_ChatInfo.SendAddonMessage(D.PREFIX, msg, "WHISPER", target))
  return r ~= 3 and r ~= false -- 3: throttled
end
local function pump()
  local n = 0
  while out[1] and n < 10 do
    if not rawSend(out[1][1], out[1][2]) then break end
    local to = out[1][2]
    queuedTo[to] = (queuedTo[to] or 1) > 1 and queuedTo[to] - 1 or nil
    table.remove(out, 1)
    n = n + 1
  end
  if out[1] then C_Timer.After(0.25, pump) else pumping = false end
end
local function clean(v) return (tostring(v == nil and "" or v):gsub("[|\n]", "/")) end
local function dsend(to, ...)
  local parts = { ... }
  for i = 1, select("#", ...) do parts[i] = clean(parts[i]) end
  out[#out + 1] = { table.concat(parts, "|"):sub(1, 255), to }
  queuedTo[to] = (queuedTo[to] or 0) + 1
  if not pumping then pumping = true pump() end
end

-- What a book's signature covers. Its own label, so it can never pass for a ledger statement.
function D.Statement(from, to, side, lc, lh, bal, n, own)
  return table.concat({ "BILGEWATER-DISPUTE-LOG", tostring(from), tostring(to), side, ("%.0f"):format(tonumber(lc) or 0),
    tostring(lh or ""), ("%.0f"):format(tonumber(bal) or 0), tostring(n or 0), tostring(own or "") }, "|")
end

local lastAnswer, lastAsk, inbox = {}, {}, {}

-- Send `to` my book of the given side.
function D.SendBook(to, side)
  local bk = D.Book(side, to)
  if not bk then return dsend(to, "N", side, side == "H" and "no account for you at this house" or "no record of this house") end
  local list = bk.entries or {}
  local first = math.max(1, #list - D.MAX_ENTRIES + 1)
  for i = first, #list do
    local e = list[i]
    dsend(to, "E", side, e.c, e.kind, e.ref, e.a, e.b, e.t or 0, e.h)
  end
  local pair = side == "H" and (ns.Me() .. "|" .. to) or (to .. "|" .. ns.Me())
  for _, x in ipairs(ddb().fixes[pair] or {}) do dsend(to, "C", side, x.c or 0, x.id, x.delta) end
  for _, line in ipairs(D.LogLines(to)) do dsend(to, "L", side, line:sub(1, 240)) end
  local w = ddb().trades[to]
  if ddb().tradesSince then
    dsend(to, "V", side, ddb().tradesSince, (GetServerTime and GetServerTime() or time()) - time())
    for _, r in ipairs(w and w.list or {}) do
      dsend(to, "W", side, r.st, r.lt, r.dir, r.amount, r.agreed and 1 or 0, r.booked and 1 or 0)
    end
  end
  local n = #list - first + 1
  local own = bk.own or ""
  local sig = ""
  if F.CanSign() then sig = F.SignHex(D.Statement(ns.Me(), to, side, bk.lc, bk.lh, bk.bal, n, own)) end
  dsend(to, "S", side, bk.lc or 0, bk.lh or "", bk.bal or 0, n, own, sig)
end

-- Ask `other` for their book of our pair (mySide: my side of it).
function D.Request(other, mySide, noBack)
  local theirs = opp(mySide)
  local key = other .. "|" .. theirs
  inbox[key] = { entries = {}, lines = {}, trades = {}, fixes = {}, t = GetTime() }
  lastAsk[key] = GetTime()
  dsend(other, "Q", theirs, 0, noBack and 0 or 1)
end

-- Chain check on what arrived: each entry must hash from the one before it.
local function checkChain(entries)
  local breaks, gaps = {}, 0
  for i = 2, #entries do
    local p, e = entries[i - 1], entries[i]
    if e.c == p.c + 1 then
      if F.LedgerNext(p.h, e.c, e.kind, e.ref, e.a, e.b) ~= e.h then breaks[#breaks + 1] = e.c end
    elseif e.c > p.c + 1 then
      gaps = gaps + 1
    else
      breaks[#breaks + 1] = e.c -- out of order
    end
  end
  return breaks, gaps
end
D.CheckChain = checkChain

local function isNum(s) return type(s) == "string" and s:find("^%-?%d+$") ~= nil end
local function isHex(s, n) return type(s) == "string" and #s == n and not s:find("[^0-9a-f]") end

local function finish(sender, side, f)
  local key = sender .. "|" .. side
  local box = inbox[key] or { entries = {}, lines = {}, trades = {}, fixes = {} }
  inbox[key] = nil
  local lc, lh, bal, n, own, sig = f[1], f[2], f[3], f[4], f[5], f[6]
  local got = { entries = box.entries, lines = box.lines, lc = tonumber(lc) or 0, lh = isHex(lh, 64) and lh or nil,
    bal = tonumber(bal) or 0, own = tonumber(own), t = time(), side = side, fixes = box.fixes, trades = box.since and box.since > 0 and { since = box.since, off = box.off, list = box.trades } or nil }
  got.complete = tonumber(n) == #box.entries
  got.breaks, got.gaps = checkChain(box.entries)
  local last = box.entries[#box.entries]
  got.headOk = last == nil or (last.c == got.lc and last.h == got.lh)
  local pk = F.PinnedKey and F.PinnedKey(sender)
  got.signed = isHex(sig, 128)
  got.sigOk = got.signed and pk and F.VerifyHex(pk, D.Statement(sender, ns.Me(), side, lc, lh, bal, n, own), sig) or false
  ddb().got[key] = got
  ns.Log("Dispute: %s sent their %s book: %d entries, head %d, balance %s%s.", sender, side == "H" and "house" or "player",
    #got.entries, got.lc, ns.Money(got.bal, true), got.sigOk and ", signed" or (got.signed and ", SIGNATURE BAD" or ", unsigned"))
  ns.Fire("DISPUTE_LOG", sender, side)
end

function D.OnMessage(prefix, text, channel, sender)
  if prefix ~= D.PREFIX or channel ~= "WHISPER" or type(text) ~= "string" or #text > ns.MAX_WIRE then return end
  sender = ns.FullName(sender)
  if not sender or sender == ns.Me() or not ns.db then return end
  local cmd, side, rest = text:match("^(%u)|([HP])|?(.*)$")
  if not cmd then return end
  local key = sender .. "|" .. side
  local f = { strsplit("|", rest) }
  if cmd == "Q" then
    -- side names which of MY books they want
    if not D.Book(side, sender) then return dsend(sender, "N", side, "no book") end
    if lastAnswer[key] and GetTime() - lastAnswer[key] < D.ANSWER_GAP then return end
    -- still sending them an earlier answer: asking again doesn't queue another whole book
    if queuedTo[sender] then return end
    lastAnswer[key] = GetTime()
    D.SendBook(sender, side)
    -- and ask for theirs, so both sides can line the books up
    if f[2] ~= "0" then D.Request(sender, side, true) end
    ns.Fire("DISPUTE_CHANGED", sender)
    return
  end
  -- everything else is about THEIR book of the given side
  if cmd == "E" then
    local box = inbox[key]
    if not box or #box.entries >= D.MAX_ENTRIES then return end -- not asked for, or too much
    local c, kind, ref, a, b, t, h = tonumber(f[1]), f[2], f[3], f[4], f[5], tonumber(f[6]), f[7]
    if not c or not (kind or ""):find("^%a+$") or not isNum(ref) or not isNum(a) or not isNum(b) or not isHex(h, 64) then return end
    box.entries[#box.entries + 1] = { c = c, kind = kind, ref = ref, a = a, b = b, t = t, h = h }
  elseif cmd == "L" then
    local box = inbox[key]
    if not box or #box.lines >= D.MAX_LINES then return end
    box.lines[#box.lines + 1] = rest:sub(1, 240)
  elseif cmd == "C" then
    local box = inbox[key]
    local c, id, delta = tonumber(f[1]), tonumber(f[2]), tonumber(f[3])
    if box and c and id and delta and #box.fixes < 100 then box.fixes[#box.fixes + 1] = { c = c, id = id, delta = delta } end
  elseif cmd == "V" then
    local box = inbox[key]
    if box then box.since, box.off = tonumber(f[1]), tonumber(f[2]) or 0 end
  elseif cmd == "W" then
    local box = inbox[key]
    if not box or #box.trades >= D.MAX_TRADES then return end
    local st, lt, dir, amount = tonumber(f[1]), tonumber(f[2]), f[3], tonumber(f[4])
    if not st or not lt or (dir ~= "in" and dir ~= "out") or not amount or amount <= 0 then return end
    box.trades[#box.trades + 1] = { st = st, lt = lt, dir = dir, amount = amount, agreed = f[5] == "1", booked = f[6] == "1" }
  elseif cmd == "S" then
    if not inbox[key] then return end
    finish(sender, side, f)
  elseif cmd == "N" then
    if not inbox[key] then return end
    inbox[key] = nil
    ddb().got[key] = { none = (f[1] or ""):sub(1, 80), t = time(), side = side }
    ns.Fire("DISPUTE_LOG", sender, side)
  elseif cmd == "R" and side == "H" then
    local delta = tonumber(f[1])
    if not delta or delta == 0 or delta ~= math.floor(delta) or not D.Book("H", sender) then return end
    local reason = (f[2] or ""):gsub("[|~\n]", " "):sub(1, 60)
    ddb().asks[sender] = { delta = delta, reason = reason, t = time() }
    ns.Log("%s asks you to offer them a correction: %s (%s).", sender, ns.SettleText({ delta = delta }), reason)
    ns.Print("|cffffd100%s asks you to correct their balance:|r %s (%s). Open /bilgewater dispute %s to compare books and offer it.",
      ns.ShortName(sender), ns.SettleText({ delta = delta }), reason, ns.ShortName(sender))
    ns.Fire("DISPUTE_LOG", sender, "P")
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(D.PREFIX) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
  if prefix == D.PREFIX and ns.Admit(prefix, text, channel, sender, D.OnMessage) then D.OnMessage(prefix, text, channel, sender) end
end)
-- a host we played at, or anyone whose trades or books we hold, is a table partner (Core.lua gate)
table.insert(ns.PartnerChecks, function(name)
  local d = ns.db and ns.db.disputes
  return d ~= nil and ((d.played and d.played[name] ~= nil) or (d.trades and d.trades[name] ~= nil)
    or (d.got and (d.got[name .. "|H"] ~= nil or d.got[name .. "|P"] ~= nil)))
end)

---------------------------------------------------------------------------
-- Lining the books up
---------------------------------------------------------------------------

-- mine: my book; theirs: their book as received; mySide: my side of the pair.
-- Rows for every entry count either side has, marked:
--   same      both have it and the chain heads match
--   samebody  both have the same entry, but the history before it differs
--   differs   both have an entry with this count and they disagree
--   house / player   only that side's book has it (late: it's past the other's last entry)
--   trimmed   older than the other side keeps (no say either way)
function D.Compare(mine, theirs, mySide)
  local H, P = mine, theirs
  if mySide ~= "H" then H, P = theirs, mine end
  local hE, pE = H.entries or {}, P.entries or {}
  local byH, byP, cs, seen = {}, {}, {}, {}
  local function add(list, by)
    for _, e in ipairs(list) do
      by[e.c] = e
      if not seen[e.c] then seen[e.c] = true cs[#cs + 1] = e.c end
    end
  end
  add(hE, byH) add(pE, byP)
  table.sort(cs)
  local function range(list) return list[1] and list[1].c or math.huge, list[#list] and list[#list].c or 0 end
  local hMin, hMax = range(hE)
  local pMin, pMax = range(pE)
  local r = { rows = {}, same = 0, houseBal = H.bal or 0, playerBal = P.bal or 0, playerOwn = P.own,
    houseHead = H.lc or 0, playerHead = P.lc or 0, net = 0, items = {} }
  for _, c in ipairs(cs) do
    local h, p = byH[c], byP[c]
    local row = { c = c, h = h, p = p }
    if h and p then
      if h.h == p.h then row.status = "same"
      elseif h.kind == p.kind and h.ref == p.ref and h.a == p.a and h.b == p.b then row.status = "samebody"
      else row.status = "differs" end
    elseif h then
      row.status = (c < pMin) and "trimmed" or "house"
    else
      row.status = (c < hMin) and "trimmed" or "player"
    end
    if row.status == "same" then r.same = r.same + 1 end
    if row.status ~= "same" and row.status ~= "trimmed" and not r.firstDiff then r.firstDiff = c end
    -- what the house's book gives the player here, minus what the player's gives
    local d = 0
    if row.status == "differs" or row.status == "house" or row.status == "player" then
      d = (h and D.Effect(h) or 0) - (p and D.Effect(p) or 0)
    end
    row.delta = d
    if d ~= 0 then
      r.net = r.net + d
      r.items[#r.items + 1] = row
    end
    r.rows[#r.rows + 1] = row
  end
  r.gap = r.houseBal - (r.playerOwn or r.playerBal)
  r.agree = r.firstDiff == nil and r.gap == 0
  return r
end

function D.Entries(n) return n == 1 and "1 entry matches" or (n .. " entries match") end

-- Plain words for a comparison, and the correction it points to.
-- The correction is always to the HOUSE's book (the one both sides play from):
-- r.suggest = the delta the house would offer if the player's record is the right one.
function D.Suggest(r, house, player)
  local lines = {}
  local hs, ps = ns.ShortName(house), ns.ShortName(player)
  if r.agree then
    lines[1] = ("The books agree: %s and both say %s."):format(D.Entries(r.same), ns.Money(r.houseBal, true))
    r.suggest = nil
    return lines
  end
  lines[#lines + 1] = ("%s's book says %s. %s's %s %s."):format(hs, ns.Money(r.houseBal, true), ps,
    r.playerOwn and "own count was" or "book says", ns.Money(r.playerOwn or r.playerBal, true))
  if r.firstDiff then
    lines[#lines + 1] = ("%s; the books part at entry %d."):format(D.Entries(r.same), r.firstDiff)
  end
  for _, row in ipairs(r.items) do
    local what
    if row.status == "house" then what = ("only %s's book has %s"):format(hs, D.Describe(row.h))
    elseif row.status == "player" then what = ("only %s's book has %s"):format(ps, D.Describe(row.p))
    else what = ("%s's book has %s, %s's has %s"):format(hs, D.Describe(row.h), ps, D.Describe(row.p)) end
    local when = (row.h and row.h.t) or (row.p and row.p.t)
    lines[#lines + 1] = ("  entry %d%s: %s (%s%s)"):format(row.c, when and when > 0 and (" at " .. clock("%H:%M", when)) or "",
      what, row.delta > 0 and "+" or "-", ns.Money(math.abs(row.delta), true))
  end
  local fix = -r.net
  if r.net == 0 and r.gap ~= 0 then fix = -r.gap end
  if fix ~= 0 then
    r.suggest = fix
    local explained = (r.net == r.gap) and "That accounts for the whole difference." or
      (r.net ~= 0 and ("That explains %s of the %s difference; the rest is in entries one side no longer keeps."):format(
        ns.Money(math.abs(r.net), true), ns.Money(math.abs(r.gap), true)) or "")
    if explained ~= "" then lines[#lines + 1] = explained end
    lines[#lines + 1] = ("If %s's record is right, %s offers a correction of %s%s. If %s's is right, nothing changes on the books."):format(
      ps, hs, fix > 0 and "+" or "-", ns.Money(math.abs(fix), true), hs)
  else
    r.suggest = nil
    lines[#lines + 1] = "The entries differ but come to the same balance: nothing to correct, only the histories to note."
  end
  return lines
end

-- Everything the window shows for one pair.
function D.Report(other, mySide)
  local mine = D.Book(mySide, other)
  local got = ddb().got[other .. "|" .. opp(mySide)]
  local house, player = D.Pair(other, mySide)
  local rep = { other = other, mySide = mySide, house = house, player = player, mine = mine, got = got }
  if mine and got and not got.none then
    rep.cmp = D.Compare(mine, got, mySide)
    rep.lines = D.Suggest(rep.cmp, house, player)
  end
  if ns.DisputeOpen then rep.frozen = ns.DisputeOpen(house, player) end
  return rep
end

---------------------------------------------------------------------------
-- Corrections from here (they all end in the house's settlement offer)
---------------------------------------------------------------------------

-- "1g 20s 5c", "1g20s", "35s", "2.5g", or a bare number (gold) -> copper
function D.ParseMoney(s)
  s = tostring(s or ""):lower():gsub("%s+", "")
  if s == "" then return nil end
  if s:find("^%d+%.?%d*$") then return math.floor(tonumber(s) * 10000 + 0.5) end
  local total, any = 0, false
  local rest = s:gsub("(%d+%.?%d*)([gsc])", function(n, u)
    any = true
    total = total + tonumber(n) * (u == "g" and 10000 or u == "s" and 100 or 1)
    return ""
  end)
  if not any or rest ~= "" then return nil end
  return math.floor(total + 0.5)
end

-- As the house: offer the player a correction (+ credits them, - debits them).
function D.Offer(player, delta, reason)
  if not delta or delta == 0 then return ns.Print("Enter an amount first.") end
  ddb().asks[player] = nil
  if delta > 0 then ns.HouseRecordReceived(player, delta, reason) else ns.HouseRecordPaid(player, -delta, reason) end
  ns.Fire("DISPUTE_LOG", player, "P")
end

-- As the player: ask the house to offer one (it still comes back for us to accept).
function D.Ask(host, delta, reason)
  if not delta or delta == 0 then return ns.Print("Enter an amount first.") end
  reason = tostring(reason or ""):gsub("[|~\n]", " "):sub(1, 60)
  dsend(host, "R", "H", delta, reason)
  ns.Log("Asked %s to offer a correction: %s (%s).", host, ns.SettleText({ delta = delta }), reason)
  ns.Print("Asked %s to offer a correction of %s. You'll get it to accept when they send it.", ns.ShortName(host), ns.SettleText({ delta = delta }))
end

---------------------------------------------------------------------------
-- Automatic resolution (owner, 2026-12-08: "automated dispute resolution should run
-- first ... if they can't, manual resolution via proposal").
--
-- Evidence: every finished trade between table partners, as each client saw it. The
-- money code fires ns.Fire("TABLE_TRADE", partner, info) on both clients with
--   info = { role = "house"|"player" (our role in this pair), gave = copper, got = copper,
--            agreed = an accepted offer for exactly this amount and direction, booked = bool }
-- Rules (both clients run them on the same two books and two trade lists, so both reach
-- the same answer without trusting each other):
--   * a deposit or payout on the house's book that NEITHER client recorded as agreed is
--     reversed (owner: gold is booked only if both clients agreed first);
--   * a trade BOTH clients recorded as agreed that the house's book is missing is added;
--   * anything else (the clients disagree, one has no record, spins differ) is left for a
--     manual proposal.
-- Only a COMPLETE answer is applied automatically: nothing left for a manual proposal, and,
-- when the books are frozen, the fix must bring the house's balance exactly to the player's
-- own figure (accepting a correction ends the dispute at the corrected figure). Otherwise the
-- window shows what the automatic check found and the rest goes by proposal.
-- The house's client then offers the total through the normal settlement (reason
-- "auto:<key> ..."); the player's client accepts it without asking only if it computed the
-- same key and amount itself. Everything before both clients kept trade records is left
-- alone. Each item settled (automatically or by any accepted correction) is remembered on
-- both sides so it is never corrected twice.
---------------------------------------------------------------------------
local function serverNow() return (GetServerTime and GetServerTime()) or time() end
local function clockOffset() return serverNow() - time() end

function D.NoteTrade(partner, info)
  partner = partner and ns.FullName(partner) or partner
  if not partner or type(info) ~= "table" or not ns.db then return end
  local gave, got = tonumber(info.gave) or 0, tonumber(info.got) or 0
  if (gave > 0) == (got > 0) then return end -- nothing moved, or gold both ways (never a table move)
  local dir
  if info.role == "house" then dir = got > 0 and "in" or "out"
  elseif info.role == "player" then dir = gave > 0 and "in" or "out"
  else return end
  local d = ddb()
  d.tradesSince = d.tradesSince or serverNow()
  local w = d.trades[partner]
  if not w then w = { list = {} } d.trades[partner] = w end
  w.list[#w.list + 1] = { st = serverNow(), lt = time(), dir = dir, amount = gave > 0 and gave or got,
    agreed = info.agreed and true or false, booked = info.booked and true or false }
  while #w.list > D.MAX_TRADES do table.remove(w.list, 1) end
end
ns.On("TABLE_TRADE", D.NoteTrade)

local TRADE_DIR = { dep = "in", pay = "out" }
D.MATCH_GAP = 90 -- seconds between two clients' records of the same trade (server time)

-- hbook: the house's book; hw, pw: the house's and the player's trade records
-- ({ since, off, list }); off = that client's server time minus its own clock.
-- hfix, pfix: the corrections each side saw accepted; an entry both agree was a correction is left alone.
function D.Auto(house, player, hbook, hw, pw, hfix, pfix)
  local r = { items = {}, manual = {}, delta = 0 }
  if not hbook then r.why = "no house book yet" return r end
  if not hw or not hw.since then r.why = ns.ShortName(house) .. "'s addon has no trade records yet" return r end
  if not pw or not pw.since then r.why = ns.ShortName(player) .. "'s addon has no trade records yet" return r end
  local since = math.max(hw.since, pw.since)
  local settled = ddb().settled[house .. "|" .. player] or {}
  local usedH, usedP = {}, {}
  local isFix, pOk = {}, {}
  for _, x in ipairs(pfix or {}) do pOk[x.id .. "|" .. x.delta] = true end
  for _, x in ipairs(hfix or {}) do if x.c and pOk[x.id .. "|" .. x.delta] then isFix[x.c] = true end end
  local function find(list, used, st, dir, amount)
    for i, x in ipairs(list or {}) do
      if not used[i] and x.dir == dir and x.amount == amount and math.abs(x.st - st) <= D.MATCH_GAP then used[i] = true return x end
    end
  end
  local word = { ["in"] = "deposit", out = "payout" }
  for _, e in ipairs(hbook.entries or {}) do
    local dir = TRADE_DIR[e.kind]
    local st = (tonumber(e.t) or 0) + (hw.off or 0)
    if dir and not isFix[e.c] then
      local amount = tonumber(e.a) or 0
      -- every entry claims its trade records, even one booked a moment before the records
      -- began (the first record is written just after its booking), so no record is
      -- ever taken for a trade the book is missing
      local h = find(hw.list, usedH, st, dir, amount)
      local p = find(pw.list, usedP, st, dir, amount)
      local id = "e" .. e.c
      if st < since or settled[id] then
        -- handled already
      elseif h and p and h.agreed and p.agreed then
        -- agreed by both and booked: stands
      elseif not (h and h.agreed) and not (p and p.agreed) then
        local fx = -D.Effect(e)
        r.items[#r.items + 1] = { id = id, delta = fx, what = ("entry %d: %s of %s booked, but neither addon agreed to it"):format(e.c, word[dir], ns.Money(amount, true)) }
        r.delta = r.delta + fx
      else
        r.manual[#r.manual + 1] = { id = id, what = ("entry %d: %s of %s: one addon has it as agreed, the other doesn't"):format(e.c, word[dir], ns.Money(amount, true)) }
      end
    end
  end
  -- agreed trades the house's book never booked
  for i, h in ipairs(hw.list or {}) do
    if not usedH[i] and h.st >= since and h.agreed then
      local p = find(pw.list, usedP, h.st, h.dir, h.amount)
      local id = ("m%d%s%d"):format(h.st, h.dir, h.amount)
      if settled[id] then
      elseif p and p.agreed then
        local fx = h.dir == "in" and h.amount or -h.amount
        r.items[#r.items + 1] = { id = id, delta = fx, what = ("agreed %s of %s at %s, never booked"):format(word[h.dir], ns.Money(h.amount, true), clock("%H:%M", h.lt)) }
        r.delta = r.delta + fx
      else
        r.manual[#r.manual + 1] = { id = id, what = ("%s of %s at %s: only %s's addon has it as agreed"):format(word[h.dir], ns.Money(h.amount, true), clock("%H:%M", h.lt), ns.ShortName(house)) }
      end
    end
  end
  for i, p in ipairs(pw.list or {}) do
    if not usedP[i] and p.st >= since and p.agreed then
      local id = ("m%d%s%d"):format(p.st, p.dir, p.amount)
      if not settled[id] then
        r.manual[#r.manual + 1] = { id = id, what = ("%s of %s: only %s's addon has it as agreed"):format(word[p.dir], ns.Money(p.amount, true), ns.ShortName(player)) }
      end
    end
  end
  local ids = {}
  for _, it in ipairs(r.items) do ids[#ids + 1] = it.id end
  table.sort(ids)
  r.key = ns.sha256(table.concat({ "BILGEWATER-AUTO", house, player, table.concat(ids, ","), tostring(r.delta) }, "|")):sub(1, 8)
  return r
end

-- The automatic result for a pair, from my side of it (nil parts if the other book isn't here).
function D.AutoFor(other, mySide)
  local house, player = D.Pair(other, mySide)
  local got = ddb().got[other .. "|" .. opp(mySide)]
  local mineW = { since = ddb().tradesSince, off = clockOffset(), list = (ddb().trades[other] or {}).list or {} }
  local theirW = got and not got.none and got.trades
  local hbook = mySide == "H" and D.Book("H", other) or (got and not got.none and got or nil)
  local hw = mySide == "H" and mineW or theirW
  local pw = mySide == "H" and theirW or mineW
  local mineF = ddb().fixes[house .. "|" .. player] or {}
  local theirF = got and got.fixes or {}
  local hfix = mySide == "H" and mineF or theirF
  local pfix = mySide == "H" and theirF or mineF
  return D.Auto(house, player, hbook, hw, pw, hfix, pfix), house, player
end

local function markSettled(house, player, ids)
  local key = house .. "|" .. player
  local s = ddb().settled[key] or {}
  ddb().settled[key] = s
  for _, id in ipairs(ids) do s[id] = time() end
end
local function idsOf(r, withManual)
  local ids = {}
  for _, it in ipairs(r.items) do ids[#ids + 1] = it.id end
  if withManual then for _, it in ipairs(r.manual) do ids[#ids + 1] = it.id end end
  return ids
end

-- As the house: once both books are here, offer the automatic correction.
function D.TryAuto(player)
  local H = ns.db.house
  local a = H and not H.practice and H.accounts and H.accounts[player]
  if not a then return end
  local st = a.settle
  if st and (st.state == "offered" or st.state == "accepting" or st.state == "booked") then return end -- one at a time
  local r = D.AutoFor(player, "H")
  if not r.key or #r.items == 0 or r.delta == 0 then return r end
  if #r.manual > 0 then return r end
  if a.dispute and a.dispute.player and a.balance + r.delta ~= a.dispute.player then return r end
  local n = #r.items
  local reason = ("auto:%s %d trade%s fixed"):format(r.key, n, n == 1 and "" or "s")
  ddb().autoOffered = ddb().autoOffered or {}
  for _, it in ipairs(r.items) do ns.Log("Dispute with %s, automatic: %s.", player, it.what) end
  D.Offer(player, r.delta, reason)
  local now = a.settle
  if now and now.state == "offered" and now.delta == r.delta then
    ddb().autoOffered[player] = { id = now.id, ids = idsOf(r), key = r.key }
  end
  return r
end

-- As the player: the house's settlement offer is an automatic one we reached ourselves.
local pendingAuto = {}
function ns.DisputeAutoAccept(host, st)
  local key = st and type(st.reason) == "string" and st.reason:match("^auto:(%x+)")
  if not key then return false end
  local r = D.AutoFor(host, "P")
  local s = ns.db.session
  local got = ddb().got[host .. "|H"]
  local closes = true
  if s and not s.practice and s.partner == host and s.dispute then closes = got and got.bal and got.bal + st.delta == s.balance
  else
    -- not frozen: the house's copy of its book is only its claim. Undoing an entry is taken
    -- without asking only if this client booked that same entry too (count and chain hash);
    -- otherwise a made-up entry in the copy could take gold off our balance
    local have, byId = {}, {}
    local mine = D.Book("P", host)
    for _, e in ipairs(mine and mine.entries or {}) do have[tostring(e.c) .. "|" .. tostring(e.h)] = true end
    for _, e in ipairs(got and not got.none and got.entries or {}) do byId["e" .. tostring(e.c)] = e end
    for _, it in ipairs(r.items or {}) do
      local e = byId[it.id]
      if it.id:sub(1, 1) == "e" and not (e and have[tostring(e.c) .. "|" .. tostring(e.h)]) then closes = false end
    end
  end
  if r.key == key and r.delta == st.delta and #r.items > 0 and #r.manual == 0 and closes then
    markSettled(host, ns.Me(), idsOf(r))
    ns.Log("Accepted %s's automatic correction %s: both addons reached it on their own.", host, ns.SettleText(st))
    ns.Print("Automatic correction with %s: %s. Both addons found the same trades and agreed it.", ns.ShortName(host), ns.SettleText(st))
    return true
  end
  -- our copy of their book may be older than the offer: fetch it and look again
  pendingAuto[host] = st.id
  D.Request(host, "P")
  return false
end

-- Things that settle items: our automatic offer accepted, or any correction accepted.
local function onSettleChanged()
  if not ns.db then return end
  local H = ns.db.house
  local d = ddb()
  d.seenSettle = d.seenSettle or {}
  for player, a in pairs(H and not H.practice and H.accounts or {}) do
    local st = a.settle
    local pair = ns.Me() .. "|" .. player
    -- booked: its ledger entry is there (the player's acknowledgement makes it complete)
    if st and (st.state == "booked" or st.state == "complete") and d.seenSettle[pair] ~= st.id then
      d.seenSettle[pair] = st.id
      local e = a.ledger and a.ledger[#a.ledger]
      d.fixes[pair] = d.fixes[pair] or {}
      table.insert(d.fixes[pair], { c = e and e.c or 0, id = st.id, delta = st.delta })
      local ao = d.autoOffered and d.autoOffered[player]
      if ao and ao.id == st.id then markSettled(ns.Me(), player, ao.ids)
      else markSettled(ns.Me(), player, idsOf(D.AutoFor(player, "H"), true)) end
      if d.autoOffered then d.autoOffered[player] = nil end
    end
  end
  for host, c in pairs(ns.db.myClaims or {}) do
    local st = c.settle
    local pair = host .. "|" .. ns.Me()
    if st and st.state == "complete" and d.seenSettle[pair] ~= st.id then
      d.seenSettle[pair] = st.id
      d.fixes[pair] = d.fixes[pair] or {}
      table.insert(d.fixes[pair], { id = st.id, delta = st.delta })
      if not (type(st.reason) == "string" and st.reason:find("^auto:")) then markSettled(host, ns.Me(), idsOf(D.AutoFor(host, "P"), true)) end
    end
  end
end
ns.On("HOUSE_CHANGED", onSettleChanged)
ns.On("BOARD_CHANGED", onSettleChanged)
ns.On("SESSION_CHANGED", onSettleChanged)
ns.On("DISPUTE_CHANGED", onSettleChanged)

ns.On("DISPUTE_LOG", function(other, theirSide)
  if theirSide == "P" and D.Book("H", other) and ddb().got[other .. "|P"] then D.TryAuto(other) end
  if theirSide == "H" and pendingAuto[other] then
    local c = ns.db.myClaims and ns.db.myClaims[other]
    local st = c and c.settle
    local id = pendingAuto[other]
    pendingAuto[other] = nil
    if st and st.id == id and st.state == "offered" and ns.DisputeAutoAccept(other, st) then
      pendingAuto[other] = nil
      ns.SettleAnswer(other, true)
    else
      pendingAuto[other] = nil
    end
  end
end)

---------------------------------------------------------------------------
-- When the books disagree, fetch the other side's at once
---------------------------------------------------------------------------
local function autoFetch()
  local s = ns.db and ns.db.session
  if not s or s.practice or not s.partner then return end
  local key = s.partner .. "|H"
  if lastAsk[key] and GetTime() - lastAsk[key] < 1 then return end
  D.Request(s.partner, "P")
  ns.Print("Fetching %s's ledger to compare with yours: |cffffd100/bilgewater dispute|r shows where they differ.", ns.ShortName(s.partner))
end
ns.On("LEDGER_FAULT", autoFetch)
ns.On("BALANCE_DRIFT", autoFetch)

-- /bilgewater dispute [name]
local slash = SlashCmdList.BILGEWATERCASINO
SlashCmdList.BILGEWATERCASINO = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  if (cmd or ""):lower() == "dispute" or (cmd or ""):lower() == "resolve" then
    local name = rest ~= "" and rest or nil
    if not name then
      local s = ns.db.session
      name = s and not s.practice and s.partner or nil
    end
    if not name then return ns.Print("Usage: /bilgewater dispute <name>  (the house you play at, or a player at your house)") end
    return ns.OpenDispute(name)
  end
  return slash(input)
end

-- Find the full name of a person we keep a book with, from what was typed.
function D.Resolve(name)
  local full = ns.FullName(name) or name
  if #D.Sides(full) > 0 then return full end
  local base = tostring(name):gsub("%-.*$", "")
  local hits, seen = {}, {}
  local function try(n) if n and not seen[n] and ns.SameName((n:gsub("%-.*$", "")), base) then seen[n] = true hits[#hits + 1] = n end end
  local H = ns.db.house
  for n in pairs(H and H.accounts or {}) do try(n) end
  for n in pairs(ddb().played) do try(n) end
  for n in pairs(ns.db.myClaims or {}) do try(n) end
  local s = ns.db.session
  if s and not s.practice then try(s.partner) end
  if #hits == 1 then return hits[1] end
  return nil, hits
end

function ns.OpenDispute(name, mySide)
  local full, hits = D.Resolve(name)
  if not full then
    if hits and #hits > 1 then return ns.Print("More than one fits %s: %s. Type the full name.", tostring(name), table.concat(hits, ", ")) end
    return ns.Print("You have no book with %s: they don't hold an account at your house and you haven't played at theirs.", tostring(name))
  end
  local sides = D.Sides(full)
  if not mySide then mySide = sides[1] end
  if #sides > 1 then
    ns.Print("You keep two books with %s (you host each other). Showing the one where %s. Switch in the window.",
      ns.ShortName(full), mySide == "H" and "you are the house" or "they are the house")
  end
  -- always fetch a fresh copy of theirs
  D.Request(full, mySide)
  if ns.ShowDisputeWindow then ns.ShowDisputeWindow(full, mySide) end
  return full, mySide
end
