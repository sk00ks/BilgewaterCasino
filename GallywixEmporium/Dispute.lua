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
--   Q|side|from                 send me your book (side = which of yours), entries from count `from`
--   E|side|c|kind|ref|a|b|t|h   one ledger entry (the same fields Fair.lua chains)
--   L|side|text                 one line from the sender's own log that mentions the other
--   S|side|lc|lh|bal|n|own|sig  end of the book: head, balance, entries sent, the sender's own
--                               count if it differs, and the sender's signature over all of it
--   N|side|why                  no book to send
--   R|H|delta|reason            player -> house: please offer me this correction
local ADDON, ns = ...
local F = ns.Fair

local D = {}
ns.Dispute = D
D.PREFIX = "GWDISPUTE"
D.MAX_ENTRIES = 300
D.MAX_LINES = 30
D.ANSWER_GAP = 3    -- seconds between two answers to the same asker
D.ASK_GAP = 30      -- seconds before we ask the same person again on our own

-- our copies of the other side's books, and our own player-side books across sittings
ns.PER_CHAR.disputes = true
local function ddb()
  local d = ns.db.disputes
  if not d then d = {} ns.db.disputes = d end
  d.played = d.played or {} -- host -> { entries, lc, lh, bal, t }
  d.got = d.got or {}       -- "name|side" -> their book as they sent it
  d.asks = d.asks or {}     -- player -> correction they asked us (the house) to offer
  return d
end
D.db = ddb

local function opp(side) return side == "H" and "P" or "H" end
D.Opp = opp

---------------------------------------------------------------------------
-- Books
---------------------------------------------------------------------------

-- What one entry did to the player's balance.
local GAIN = { open = 1, late = 1, dep = 1, mdep = 1, pay = -1, mpay = -1 }
function D.Effect(e)
  local a, b = tonumber(e.a) or 0, tonumber(e.b) or 0
  if e.kind == "spin" then return b - a end
  return (GAIN[e.kind] or 0) * a
end

-- "spin 14: bet 1g, won 3g" / "deposit 5g"
local KIND = { open = "opening balance", late = "late win", dep = "deposit", mdep = "mail deposit",
  pay = "payout", mpay = "mail payout" }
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
  if not pumping then pumping = true pump() end
end

-- What a book's signature covers. Its own label, so it can never pass for a ledger statement.
function D.Statement(from, to, side, lc, lh, bal, n, own)
  return table.concat({ "GALLYWIX-DISPUTE-LOG", tostring(from), tostring(to), side, ("%.0f"):format(tonumber(lc) or 0),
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
  for _, line in ipairs(D.LogLines(to)) do dsend(to, "L", side, line:sub(1, 240)) end
  local n = #list - first + 1
  local own = bk.own or ""
  local sig = ""
  if F.CanSign() then sig = F.SignHex(D.Statement(ns.Me(), to, side, bk.lc, bk.lh, bk.bal, n, own)) end
  dsend(to, "S", side, bk.lc or 0, bk.lh or "", bk.bal or 0, n, own, sig)
end

-- Ask `other` for their book of our pair (mySide: my side of it).
function D.Request(other, mySide)
  local theirs = opp(mySide)
  local key = other .. "|" .. theirs
  inbox[key] = { entries = {}, lines = {}, t = GetTime() }
  lastAsk[key] = GetTime()
  dsend(other, "Q", theirs, 0)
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
  local box = inbox[key] or { entries = {}, lines = {} }
  inbox[key] = nil
  local lc, lh, bal, n, own, sig = f[1], f[2], f[3], f[4], f[5], f[6]
  local got = { entries = box.entries, lines = box.lines, lc = tonumber(lc) or 0, lh = isHex(lh, 64) and lh or nil,
    bal = tonumber(bal) or 0, own = tonumber(own), t = time(), side = side }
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
  if prefix ~= D.PREFIX or channel ~= "WHISPER" or type(text) ~= "string" then return end
  sender = ns.FullName(sender)
  if not sender or sender == ns.Me() or not ns.db then return end
  local cmd, side, rest = text:match("^(%u)|([HP])|?(.*)$")
  if not cmd then return end
  local key = sender .. "|" .. side
  if cmd == "Q" then
    -- side names which of MY books they want
    if not D.Book(side, sender) then return dsend(sender, "N", side, "no book") end
    if lastAnswer[key] and GetTime() - lastAnswer[key] < D.ANSWER_GAP then return end
    lastAnswer[key] = GetTime()
    D.SendBook(sender, side)
    -- and ask for theirs, so both sides can line the books up
    local back = sender .. "|" .. opp(side)
    if not lastAsk[back] or GetTime() - lastAsk[back] > D.ASK_GAP then D.Request(sender, side) end
    ns.Fire("DISPUTE_LOG", sender, opp(side))
    return
  end
  -- everything else is about THEIR book of the given side
  local f = { strsplit("|", rest) }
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
    ns.Print("|cffffd100%s asks you to correct their balance:|r %s (%s). Open /gallywix dispute %s to compare books and offer it.",
      ns.ShortName(sender), ns.SettleText({ delta = delta }), reason, ns.ShortName(sender))
    ns.Fire("DISPUTE_LOG", sender, "P")
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(D.PREFIX) end
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, ...) D.OnMessage(...) end)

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
    lines[#lines + 1] = ("  entry %d%s: %s (%s%s)"):format(row.c, when and when > 0 and (" at " .. date("%H:%M", when)) or "",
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
-- When the books disagree, fetch the other side's at once
---------------------------------------------------------------------------
local function autoFetch()
  local s = ns.db and ns.db.session
  if not s or s.practice or not s.partner then return end
  local key = s.partner .. "|H"
  if lastAsk[key] and GetTime() - lastAsk[key] < 5 then return end
  D.Request(s.partner, "P")
  ns.Print("Fetching %s's ledger to compare with yours: |cffffd100/gallywix dispute|r shows where they differ.", ns.ShortName(s.partner))
end
ns.On("LEDGER_FAULT", autoFetch)
ns.On("BALANCE_DRIFT", autoFetch)

-- /gallywix dispute [name]
local slash = SlashCmdList.GALLYWIXKETTLES
SlashCmdList.GALLYWIXKETTLES = function(input)
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  if (cmd or ""):lower() == "dispute" or (cmd or ""):lower() == "resolve" then
    local name = rest ~= "" and rest or nil
    if not name then
      local s = ns.db.session
      name = s and not s.practice and s.partner or nil
    end
    if not name then return ns.Print("Usage: /gallywix dispute <name>  (the house you play at, or a player at your house)") end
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
