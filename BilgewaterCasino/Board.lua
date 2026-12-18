-- The debt board: unpaid cash-outs, made public over Bilgewater Net, backed by
-- the host's own signature so nobody can invent a debt, and answerable by the
-- host with the player's own countersignature so nobody can keep a paid one open.
--
--   CLAIM      kind "owed:<host>", published by the player.
--              body: lc~lh~bal~hostSig~hostPk~asked
--              The host's signed statement (Fair.lua F.Statement) that the player's
--              balance after ledger entry lc was bal, plus when the player asked to be
--              paid, and (7th field) when the host mailed it, 0 if not. Published as soon
--              as a cash-out is asked for (by hand, or on leaving a table with gold left),
--              renewed daily; republished with the new statement (bal 0) once paid.
--              A mail payout shows as "mailed" until the player's own mailbox has it.
--   REBUTTAL   kind "paid:<player>", published by the host.
--              body: lc~lh~bal~playerSig~playerPk
--              A later statement the PLAYER countersigned, with a lower balance.
--   DISPUTE    the same kind, body: lc~lh~bal~hostSig~H
--              No countersignature to show (the player was offline when the gold was
--              mailed, or won't sign): a later, lower balance signed by the HOST only.
--              It proves nothing on its own, so the claim shows as "disputed", never
--              cleared. The player can accept it with /bilgewater paid <host>.
--
-- Anyone can check both: the claim against the host's key, the rebuttal against the
-- player's. Only keys that came from their owners directly count: a claim is
-- unconfirmed until we hold the host's own key (we ask the host for it), and a
-- rebuttal counts only under the player's own key. A key passed on by a third
-- player could be a fake, so it never confirms a debt or clears one.
-- Every claim shows how long it has been unpaid, from when the player asked
-- (B.Ago). The owner's call (2026-12-08): no grace period, no hidden pending stage.
local ADDON, ns = ...
local tonumber = ns.WireNumber -- strict: no "nan", "inf", hex or exponents off the wire (Core.lua)
local F = ns.Fair
local B = {}
ns.Board = B

B.DEBT_DAYS = 0          -- an unpaid cash-out goes public at once
B.CLAIM_TTL = 30 * 86400 -- the longest the net carries a record; renewed daily while unpaid. A
                         -- debt we hold never expires from our own board while something is owed.
B.GRACE = 0              -- (was a day's "pending" notice; now none)
B.PER_PLAYER = 10        -- claims one player can have on our board
B.MAX_SECONDHAND = 200   -- claims kept from players whose key we only have second-hand
B.ACK_WAIT = 8           -- seconds a new cash-out request waits for the host's receipt before we warn
B.RCPT_TTL = 7 * 86400   -- a host's receipt passed along Bilgewater Net (rcpt:<player>)
B.stats = { claims = 0, invalid = 0, rebuttals = 0 }

local function bdb()
  local d = ns.db.board
  if not d then
    d = { claims = {}, rebuttals = {} }
    ns.db.board = d
  end
  d.disputes = d.disputes or {}
  return d
end
local function mine()
  ns.db.myClaims = ns.db.myClaims or {}
  return ns.db.myClaims
end

-- Debt board times come from the realm server's clock, the same for everyone, not each
-- player's own computer clock: a player whose clock is off would otherwise publish (and
-- read) wrong ages. Clients without GetServerTime fall back to their own clock.
local function now() return (GetServerTime and GetServerTime()) or time() end
B.Now = now

local function num(x) return ("%.0f"):format(tonumber(x) or 0) end

-- How long, in plain words: "1 min", "5 min", "2 hours", "3 days".
function B.Ago(sec)
  sec = math.max(0, tonumber(sec) or 0)
  local function n(v, unit) return ("%d %s%s"):format(v, unit, v == 1 and "" or "s") end
  if sec < 3600 then return ("%d min"):format(math.max(1, math.floor(sec / 60))) end
  if sec < 2 * 86400 then return n(math.floor(sec / 3600), "hour") end
  return n(math.floor(sec / 86400), "day")
end

---------------------------------------------------------------------------
-- The player's side: keep the host's latest signed statement, publish it if
-- a cash-out goes unpaid
---------------------------------------------------------------------------

-- Every verified host signature (Session.lua checkSig) updates our copy.
ns.On("HOST_SIGNED", function(s)
  local hs = s and not s.practice and s.hostSig
  if not hs then return end
  local c = mine()[s.partner] or {}
  mine()[s.partner] = c
  if c.lc and c.lc >= hs.lc then return end
  -- a lower figure is taken only when our own book says the same: a host can sign anything,
  -- and a statement we disagree with must not shrink the claim we publish (audit, 2026-12-18)
  if c.bal and hs.bal < c.bal and hs.bal ~= s.balance then return end
  c.lc, c.lh, c.bal, c.sig, c.hostPk, c.t = hs.lc, hs.lh, hs.bal, hs.sig, F.PinnedKey(s.partner), now()
  if c.req and c.req.amount > c.bal then c.req.amount = c.bal end
  if c.bal <= 0 and not c.mailed then c.asked, c.req = nil, nil end
  B.CheckMyClaims() -- paid, part paid or mailed: the public claim follows at once
end)

-- How much of ours this host holds, by its last signed statement (0 if none).
function B.Holds(host)
  local c = host and mine()[host]
  return c and (c.bal or 0) or 0
end

-- The host says it mailed us gold (BAL mpay). The board shows "mailed" with the
-- statement from before the mail until our own mailbox has it (B.MailArrived).
function B.NoteMailed(host, amount)
  local c = mine()[host]
  if not c or not c.sig or (amount or 0) <= 0 then return end
  if not c.mailed then
    c.mailed = { t = now(), amount = 0, pre = { lc = c.lc, lh = c.lh, bal = c.bal, sig = c.sig, hostPk = c.hostPk } }
  end
  c.mailed.amount = c.mailed.amount + amount
  c.asked = c.asked or now()
end
ns.On("MAIL_PAID_TO_ME", function(host, amount) B.NoteMailed(host, amount) end)

-- Our mailbox holds a payout mail from this host that was sent after it said so.
function B.MailArrived(host, sentAt)
  local c = mine()[host]
  if not c or not c.mailed then return end
  if sentAt and sentAt < c.mailed.t - 3600 then return end -- an older payout still in the inbox
  ns.Print("Your payout mail from %s (%s) has arrived.", ns.ShortName(host), ns.Money(c.mailed.amount))
  ns.Log("Debt board: %s's mailed payout of %s arrived.", host, ns.Money(c.mailed.amount, true))
  c.mailed = nil
  if (c.bal or 0) <= 0 then c.asked = nil end
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
end

-- Host messages that reach us after we've left the table (no session to take them):
-- a BAL tells us the new balance, the SIG that follows is the host's signature on it.
function B.AwayMessage(host, cmd, a1, a2, a3, a4, a5)
  local c = mine()[host]
  if not c then return end
  if cmd == "BAL" then
    local bal, kind, amount, lh, lc = tonumber(a1), a2, tonumber(a3) or 0, a4, tonumber(a5)
    if not bal or not lc or not lh then return end
    -- A host's word alone never pays a debt down (security audit, 2026-12-18). A lower
    -- figure counts only for a payout this client saw: the agreed trade finished here
    -- (payOK.traded, Session.lua), or a correction we accepted (booked by ns.SettleBooked).
    local ok = not c.bal or bal >= c.bal
    if kind == "mpay" and ns.TABLE_MAIL then
      B.NoteMailed(host, amount)
      B.Paid(host, amount)
      ok = true
    elseif kind == "pay" then
      local po, st = c.payOK, c.settle
      if po and po.traded and po.amount == amount and now() - (po.t or 0) < 86400 then
        if not po.reqDone then B.Paid(host, amount) end
        c.payOK, ok = nil, true
      elseif st and st.state == "accepted" and not st.booked and st.delta == -amount then
        ok = true
      end
    end
    c.next = { bal = bal, lh = lh, lc = lc, ok = ok, kind = kind, amount = amount }
  elseif cmd == "SIG" then
    local lc, sig = tonumber(a1), a2
    local nx = c.next
    if not nx or nx.lc ~= lc or (c.lc and c.lc >= lc) then return end
    local key, direct = F.PinnedKey(host)
    if not direct or not F.VerifyHex(key, F.Statement(host, ns.Me(), nx.lc, nx.lh, nx.bal), sig) then return end
    if not nx.ok then
      -- signed, but for gold this client never saw paid: kept to show, never adopted
      c.next = nil
      c.hostSaysBal = { lc = nx.lc, lh = nx.lh, bal = nx.bal, sig = sig, t = now() }
      ns.Log("%s signed that your balance with it is now %s (%s %s), but this client saw no such payout. Your claim stays at %s.",
        host, ns.Money(nx.bal, true), tostring(nx.kind), ns.Money(nx.amount or 0, true), ns.Money(c.bal or 0, true))
      ns.Print("|cffff8040%s says it paid you %s, but your addon saw no such payout.|r Your balance there and any cash-out stay as they were. If you really got the gold, accept a correction from them.",
        ns.ShortName(host), ns.Money(nx.amount or 0))
      ns.Fire("BOARD_CHANGED", host)
      return
    end
    c.lc, c.lh, c.bal, c.sig, c.hostPk, c.t, c.next = nx.lc, nx.lh, nx.bal, sig, key, now(), nil
    if c.req and c.req.amount > c.bal then c.req.amount = c.bal end
    if c.bal <= 0 and not c.mailed then c.asked, c.req = nil, nil end
    B.CheckMyClaims()
    ns.Fire("BOARD_CHANGED", host)
  end
end

-- Cash-out requests (owner, 2026-12-08). A balance kept with a host and a request to
-- be paid out are separate things: the balance is just held (seated or not), and only a
-- request goes on the debt board. The player alone starts or cancels one (the one step
-- that needs no agreement); everything else is both clients'. A request has its own id
-- (per host, counting up) so a resend or a catch-up after either side was offline never
-- counts twice. It goes to the host at once if their addon is online, and otherwise
-- whenever we next hear from them; a host coming online asks every account holder what
-- changed (CQ) and we answer with the request as it stands. The host's addon answers
-- each one with a signed receipt (CACK), so it can't say it never saw it.
--   player -> host  CASH|amount|mode|id     amount 0 = cancelled
--   host -> player  CACK|id|amount|sig      sig over F.CashText(host, player, id, amount)
--   host -> player  CQ                      "tell me your request" (after the host was offline)
function F.CashText(host, player, id, amount)
  -- %.0f, not %d: Lua 5.1's %d goes through a C long, 32 bits on Windows, so an amount over
  -- 214,748g (a balance grown by winnings) would sign a wrong number there and a different
  -- one on a Mac. For whole numbers under 2^31 the text is the same as %d gave (#58).
  local function whole(x) x = tonumber(x) or 0 return x < 0 and -math.floor(-x) or math.floor(x) end -- %d cut toward 0
  return ("BWCASH|%s|%s|%.0f|%.0f"):format(host, player, whole(id), whole(amount))
end

local function sendReq(host, c)
  local r = c.req
  c.reqSent = GetTime()
  if r then ns.Send(host, "CASH", r.amount, r.mode or "trade", r.id)
  else ns.Send(host, "CASH", 0, "trade", c.reqSeq or 0) end
end

-- Ask a host to pay out `amount` (default: all they hold of ours), seated or not, online or not.
function B.RequestCashout(host, amount, mode)
  host = host and ns.FullName(host)
  local c = host and mine()[host]
  local s = ns.db.session
  local held = (s and not s.practice and s.partner == host and s.balance) or (c and c.bal) or 0
  if held <= 0 then return ns.Print("%s doesn't hold any of your gold.", host and ns.ShortName(host) or "That host") end
  if not c then c = {} mine()[host] = c end
  amount = math.floor(tonumber(amount) or held)
  if amount <= 0 then return ns.Print("Enter an amount to cash out.") end
  if amount > held then amount = held end
  c.reqSeq = (c.reqSeq or 0) + 1
  c.req = { id = c.reqSeq, amount = amount, t = now(), mode = (mode == "mail" and ns.TABLE_MAIL) and "mail" or nil }
  c.asked = c.req.t
  sendReq(host, c)
  local away = s and s.partner == host and s.hostOffline
  ns.Log("Cash-out request #%d to %s: %s.", c.req.id, host, ns.Money(amount, true))
  ns.Print("Asked %s to pay out %s by " .. (c.req.mode or "trade") .. ". It's on the debt board until it's paid; CANCEL takes it back.%s", ns.ShortName(host), ns.Money(amount),
    away and "" or " Waiting for their addon's signed receipt...")
  if away then B.WarnNoReceipt(host, c.req, "offline") else B.WatchReceipt(host, c.req) end
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
  ns.Fire("SESSION_CHANGED")
end

-- Take a request back before it's paid.
function B.CancelCashout(host)
  host = host and ns.FullName(host)
  local c = host and mine()[host]
  if not c or not c.req then return ns.Print("You have no cash-out request with %s.", host and ns.ShortName(host) or "that host") end
  ns.Log("Cash-out request #%d to %s cancelled.", c.req.id, host)
  c.req, c.asked, c.reqCancelOpen = nil, nil, true
  sendReq(host, c)
  ns.Print("Cancelled your cash-out request with %s. Your balance there stays as it is.", ns.ShortName(host))
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
  ns.Fire("SESSION_CHANGED")
end

-- Receipt watch (owner, 2026-12-08): a new request either gets "the host received it"
-- (their addon's signed CACK, B.CashAck) or, if their whisper bounces or nothing comes back
-- within B.ACK_WAIT seconds, a warning that the host looks offline, how many Bilgewater Net
-- members are online, and that the request goes on as soon as it can: straight to the host
-- the moment their addon is heard from (B.Heard, CQ at their login), and along the net in our
-- signed claim, which the host's addon also takes a request from (House.lua ns.HouseNetCash).
-- Only a warning: nothing is blocked, and nothing but the host's signature counts as received.

-- Bilgewater Net members we know to be online now (signed presence records), not counting
-- us or "except". A guide only: one person can play several characters.
function B.NetOnline(except)
  local C = ns.Community
  if not C or not C.Members then return 0 end
  local n = 0
  for _, m in ipairs(C.Members()) do
    if m.name ~= ns.Me() and not (except and ns.SameName(m.name, except)) then n = n + 1 end
  end
  return n
end

function B.WarnNoReceipt(host, r, why)
  if not r or r.ack or r.offTold then return end
  r.offTold, r.hostOff = true, now()
  local n = B.NetOnline(host)
  ns.Log("Cash-out request #%d: no receipt from %s (%s); %d Bilgewater Net member(s) online. Kept and resent when they're heard from.", r.id, host, why, n)
  ns.Print("|cffff8040%s hasn't received your cash-out request yet:|r %s. %d Bilgewater Net member%s online. Your request is kept and passed along the net, and it goes to %s as soon as their addon is heard from. You'll get a message when they confirm it.",
    ns.ShortName(host), why == "offline" and "they're offline" or "no answer from their addon (offline, or it isn't running)",
    n, n == 1 and " is" or "s are", ns.ShortName(host))
  ns.Fire("BOARD_CHANGED", host)
  ns.Fire("SESSION_CHANGED")
end

function B.WatchReceipt(host, r)
  if not r then return end
  r.waitAt = GetTime()
  C_Timer.After(B.ACK_WAIT, function()
    local c = mine()[host]
    if c and c.req == r and not r.ack then B.WarnNoReceipt(host, r, "no answer") end
  end)
end

-- Our whisper to a host bounced while a new request waits for its receipt: say so at once.
local bounce
ns.On("SYSTEM_MESSAGE", function(msg)
  if type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
  bounce = bounce or ("^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
  local who = msg:match(bounce)
  who = who and ns.FullName(who)
  if not who or not ns.db then return end
  for host, c in pairs(mine()) do
    local r = c.req
    if r and not r.ack and not r.offTold and r.waitAt and GetTime() - r.waitAt < 30 and ns.SameName(host, who) then
      B.WarnNoReceipt(host, r, "offline")
    end
  end
end)

-- What we've asked this host for and not been paid yet (0 if nothing).
function B.Requested(host)
  local c = host and mine()[host]
  return c and c.req and c.req.amount or 0, c and c.req
end

-- Gold the host paid us: it comes off the request; the rest stays requested.
function B.Paid(host, amount)
  local c = mine()[host]
  if not c or not c.req or (amount or 0) <= 0 then return end
  c.req.amount = c.req.amount - amount
  if c.req.amount <= 0 then
    ns.Log("Cash-out request #%d to %s paid in full.", c.req.id, host)
    c.req, c.asked = nil, nil
  else
    ns.Log("Cash-out request #%d to %s part paid; %s still requested.", c.req.id, host, ns.Money(c.req.amount, true))
    c.req.ack = nil -- the receipt was for the old amount; the host's next CACK covers the rest
  end
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
end

-- Any addon message from a host: anything it hasn't confirmed goes again.
function B.Heard(host)
  local c = mine()[host]
  if not c or (c.req and c.req.ack) or (not c.req and not c.reqCancelOpen) then return end
  if c.reqSent and GetTime() - c.reqSent < 30 then return end
  sendReq(host, c)
end

-- The host's signed receipt for a request.
function B.CashAck(host, id, amount, sig)
  local c = mine()[host]
  id, amount = tonumber(id), tonumber(amount)
  if not c or not id then return end
  if not c.req then
    if amount == 0 and id == c.reqSeq then c.reqCancelOpen = nil end
    return
  end
  if c.req.id ~= id then return end
  local key, direct = F.PinnedKey(host)
  if not key or not F.VerifyHex(key, F.CashText(host, ns.Me(), id, amount), sig or "") then
    ns.Log("%s's receipt for cash-out request #%d isn't signed with their key; ignored.", host, id)
    return
  end
  if amount < c.req.amount then
    -- the host says less is outstanding than we think. Only if our own addon accepted a
    -- payout of exactly the difference (its trade finished while we weren't looking) is
    -- that taken as paid; otherwise both figures are kept and we ask the player.
    local gap, ok = c.req.amount - amount, c.payOK
    if ok and ok.traded and not ok.reqDone and ok.amount == gap and now() - (ok.t or 0) < 86400 then
      ok.reqDone = true -- (the host's signed balance for the same payout may still follow: AwayMessage)
      ns.Log("%s says your cash-out #%d was paid down by %s: your addon had accepted that payout. Booked.", host, id, ns.Money(gap, true))
      ns.Print("%s paid you %s of your cash-out (a payout your addon accepted).", ns.ShortName(host), ns.Money(gap))
      if amount <= 0 then
        c.req, c.asked = nil, nil
        B.CheckMyClaims()
        ns.Fire("BOARD_CHANGED", host)
        return
      end
      c.req.amount = amount
    else
      c.req.hostSays = amount
      ns.Log("%s says only %s of your cash-out #%d is still owed; you asked for %s. Not changed without you.", host, ns.Money(amount, true), id, ns.Money(c.req.amount, true))
      ns.Print("|cffff8040%s says only %s of your cash-out is still owed|r (you asked for %s). If they really paid you the rest, type |cffffd100/bilgewater cashout confirm %s|r. Otherwise it stays as you asked.",
        ns.ShortName(host), ns.Money(amount), ns.Money(c.req.amount), ns.ShortName(host))
      ns.Fire("BOARD_CHANGED", host)
      return
    end
  end
  c.req.hostSays = nil
  c.req.ack, c.req.ackAt, c.req.ackDirect = sig, now(), direct or nil
  ns.Log("%s confirmed your cash-out request #%d (%s), signed.", host, id, ns.Money(amount, true))
  if c.req.toldAck ~= id then
    -- once per request (a part payout's fresh receipt for the rest stays quiet)
    c.req.toldAck = id
    ns.Print("|cff70d070%s received your cash-out request|r for %s (their addon signed a receipt%s). Accept their trade when it opens.",
      ns.ShortName(host), ns.Money(amount), c.req.offTold and ", now that it reached them" or "")
  end
  c.req.hostOff = nil
  ns.Fire("SESSION_CHANGED")
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
end

-- The player agrees that the host paid down their request to what it says.
function B.ConfirmHostSays(host)
  host = host and ns.FullName(host)
  local c = host and mine()[host]
  local r = c and c.req
  if not r or not r.hostSays then return ns.Print("Nothing to confirm with %s.", host and ns.ShortName(host) or "that host") end
  ns.Log("You confirmed %s's figure for cash-out #%d: %s still owed (was %s).", host, r.id, ns.Money(r.hostSays, true), ns.Money(r.amount, true))
  if r.hostSays <= 0 then c.req, c.asked = nil, nil else r.amount, r.hostSays = r.hostSays, nil sendReq(host, c) end
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
end

-- Coming online: send whatever the hosts haven't confirmed (they answer with a receipt).
ns.On("LOGIN", function()
  C_Timer.After(10, function()
    for host, c in pairs(mine()) do
      if c.req or c.reqCancelOpen then sendReq(host, c) end
    end
  end)
end)

-- The host was offline and asks what changed (CQ): our request as it stands, or that
-- there is none (a cancel it may not have heard).
function B.AnswerQuery(host)
  local c = mine()[host]
  if not c or not c.reqSeq then return end
  sendReq(host, c)
end

-- Old name, kept for the buttons and /bilgewater cashout.
function B.AskPayout(host, mode) return B.RequestCashout(host, nil, mode) end

-- fields 8-10 (since the balance/cash-out split): the amount requested (0 = no request,
-- so nothing is owed whatever the balance), the request id, and the host's signed receipt
-- for it (empty until the host's addon confirms it). Older clients read the first seven.
local function claimBody(st, asked, mailedAt, req)
  return table.concat({ num(st.lc), st.lh, num(st.bal), st.sig, st.hostPk or "", num(asked or 0), num(mailedAt or 0),
    num(req and req.amount or 0), num(req and req.id or 0), req and req.ack or "" }, "~")
end

-- Publish our claim: the host's latest statement, or while a mail payout is on its
-- way, the statement from before it with the time it was mailed.
function B.PublishClaim(host, c)
  if not ns.Net or not c.sig then return end
  local m = c.mailed
  local st = m and m.pre or c
  if not st.sig then return end
  c.pubLc, c.pubAt, c.pubMailed = c.lc, now(), m and m.t or nil
  c.pubReq = c.req and (c.req.amount .. "/" .. (c.req.ack and 1 or 0)) or "0"
  ns.Fire("BOARD_CHANGED", host)
  return ns.Net.Publish("owed:" .. host, claimBody(st, c.asked, m and m.t, c.req), B.CLAIM_TTL)
end

function B.CheckMyClaims()
  local t = now()
  for host, c in pairs(mine()) do
    local mailedAt = c.mailed and c.mailed.t or nil
    local reqKey = c.req and (c.req.amount .. "/" .. (c.req.ack and 1 or 0)) or "0"
    local stale = c.pubLc ~= c.lc or c.pubMailed ~= mailedAt or c.pubReq ~= reqKey or not c.pubAt or t - c.pubAt > 86400
    if c.mailed and c.asked then
      if stale then
        B.PublishClaim(host, c)
        ns.Log("Debt board: %s says it mailed you %s; shown as mailed until it reaches your mailbox.", host, ns.Money(c.mailed.amount, true))
      end
    elseif c.bal and c.bal > 0 and c.req and c.asked and t - c.asked >= B.DEBT_DAYS * 86400 then
      if stale then
        B.PublishClaim(host, c)
        ns.Log("Debt board: published that %s hasn't paid your %s cash-out (asked %s).", host, ns.Money(c.req.amount, true), date("%Y-%m-%d %H:%M", c.asked))
      end
    elseif not c.req and c.pubAt and c.pubReq ~= "0" and c.sig then
      B.PublishClaim(host, c) -- the request was paid or cancelled: nothing is owed now
      ns.Log("Debt board: published that you have no open cash-out with %s.", host)
    elseif c.bal == 0 and c.pubLc and (c.pubLc ~= c.lc or c.pubMailed) then
      B.PublishClaim(host, c) -- the same claim, now showing a balance of 0
      ns.Log("Debt board: published that %s paid you; the claim is cleared.", host)
    end
  end
end

---------------------------------------------------------------------------
-- Checking records from the network
---------------------------------------------------------------------------

local function statement(host, player, lc, lh, bal) return F.Statement(host, player, lc, lh, bal) end

-- A claim from player `origin` against `host`.
local function applyClaim(r)
  local host = r.kind:sub(6)
  local player = r.origin
  if not F.ValidName(host) or host == player then return end
  local lc, lh, bal, sig, hostPk, asked, mailed, req, reqId, ack = strsplit("~", r.body)
  lc, bal, asked, mailed, req, reqId = tonumber(lc), tonumber(bal), tonumber(asked), tonumber(mailed), tonumber(req), tonumber(reqId)
  if not lc or not bal or not lh or not sig then return end
  -- the host's own key if we have it; otherwise the one the claim carries,
  -- which stays unconfirmed until the host's own key matches it
  local known, direct = F.PinnedKey(host)
  local key = direct and known or hostPk
  local oldKey, otherKey
  if not F.VerifyHex(key, statement(host, player, lc, lh, bal), sig) then
    -- not under the key the host uses now. Signed under one it used before (a reinstall,
    -- a wiped SavedVariables)? Then it still counts: resetting can't erase a debt. Under
    -- a key we never had from the host: kept and shown, but not counted.
    if key ~= hostPk and F.VerifyHex(hostPk, statement(host, player, lc, lh, bal), sig) then
      if F.WasKey(host, hostPk) then oldKey = true else otherKey = true end
      key = hostPk
    else
      B.stats.invalid = B.stats.invalid + 1
      ns.Log("Debt board: %s's claim against %s doesn't carry %s's real signature; ignored.", player, host, host)
      return
    end
  end
  -- (signed under a key the host has since replaced, even one it reported leaked: it still
  -- counts. The host denies it explicitly if it never signed it: B.Deny, #44.)
  local claim = { player = player, host = host, lc = lc, lh = lh, bal = bal, sig = sig, hostPk = key,
    asked = asked, mailed = mailed and mailed > 0 and mailed or nil, seen = now(), exp = r.exp, oldKey = oldKey, otherKey = otherKey,
    direct = r.direct }
  if req then
    -- what was asked for (never more than the signed balance), and whether the host's
    -- own key signed a receipt for exactly that request
    claim.req, claim.reqId = math.min(math.max(req, 0), bal), reqId
    claim.acked = ack and ack ~= "" and reqId and F.VerifyHex(key, F.CashText(host, player, reqId, req), ack) or nil
  end
  -- a claim against us gets answered even if it's an old one replayed; one that carries a
  -- cash-out request our addon never got (we were offline when they asked) brings it to
  -- us, if it's signed by the player's own key (the net checked that: r.direct)
  if host == ns.Me() then
    -- we know the keys we signed with: one that isn't any of them came with the claim
    -- itself (made up, or from before a reinstall wiped our keys). Say so (#57).
    if F.CanSign() then
      local _, cur = F.MyKey()
      local ours = key == cur
      local k = ns.db.keys and ns.db.keys[host]
      for _, x in ipairs(not ours and k and k.retired or {}) do if x.pk == key then ours = true end end
      claim.notMine = not ours or nil
    end
    if r.direct and req and req > 0 and reqId and reqId > 0 and ns.HouseNetCash then ns.HouseNetCash(player, req, reqId) end
    B.Answer(claim)
  end
  local id = player .. "/" .. host
  local old = bdb().claims[id]
  -- (one taken under a passed-on key never outranks one from the player's own key)
  if old and old.lc > lc and (old.direct or not r.direct) then return end
  if old and old.lc == lc and old.bal == bal and (old.mailed or 0) == (claim.mailed or 0) and (old.asked or 0) == (asked or 0)
    and old.req == claim.req and old.acked == claim.acked then
    old.exp, old.seen = claim.exp, claim.seen -- a renewal
    return
  end
  if not old then
    local n, second = 0, 0
    for _, c in pairs(bdb().claims) do
      if c.player == player then n = n + 1 end
      if not c.direct then second = second + 1 end
    end
    if n >= B.PER_PLAYER then return end
    -- claims from players whose key was only passed on to us: any number of those can be made up
    if not r.direct and second >= B.MAX_SECONDHAND then return end
  end
  -- when we first saw this debt (kept through renewals, reset once it was paid)
  claim.first = old and old.bal > 0 and old.first or now()
  bdb().claims[id] = claim
  B.SendSeen(claim)
  if not direct and ns.Net and ns.Net.AskKey then ns.Net.AskKey(host) end
  B.stats.claims = B.stats.claims + 1
  ns.Fire("BOARD_CHANGED", host)
end

-- A rebuttal from host `origin` against `player`'s claim.
local function applyRebuttal(r)
  local host, player = r.origin, r.kind:sub(6)
  if not F.ValidName(player) or host == player then return end
  local lc, lh, bal, sig, playerPk = strsplit("~", r.body)
  lc, bal = tonumber(lc), tonumber(bal)
  if not lc or not bal or not lh or not sig then return end
  local id = player .. "/" .. host
  if playerPk == "H" then
    -- the host's word only: checked under the host's key, shown as disputed
    local hk, hdirect = F.PinnedKey(host)
    if host == ns.Me() and F.CanSign() then hk, hdirect = select(2, F.MyKey()), true end
    if not hk or not F.VerifyHex(hk, statement(host, player, lc, lh, bal), sig) then
      if not hdirect and ns.Net and ns.Net.AskKey then ns.Net.AskKey(host) end
      return
    end
    local old = bdb().disputes[id]
    if old and old.lc >= lc and (old.direct or not r.direct) then return end
    bdb().disputes[id] = { lc = lc, lh = lh, bal = bal, sig = sig, pk = hk, seen = now(), direct = r.direct }
    if not hdirect and ns.Net and ns.Net.AskKey then ns.Net.AskKey(host) end
    if player == ns.Me() then
      local c = mine()[host]
      if c and c.bal and c.bal > bal and c.lc and c.lc < lc then
        ns.Print("|cffff8040%s says they paid you down to %s|r (ledger entry %d), but you never countersigned it. If the gold reached you, type |cffffd100/bilgewater paid %s|r to clear your claim.",
          ns.ShortName(host), ns.Money(bal), lc, ns.ShortName(host))
      end
    end
    ns.Fire("BOARD_CHANGED", host)
    return
  end
  -- kept with the key it checks under; it only counts once that's the player's own key
  local known, direct = F.PinnedKey(player)
  local key = direct and known or playerPk
  local text = statement(host, player, lc, lh, bal)
  local ok = F.VerifyHex(key, text, sig)
  if not ok and key ~= playerPk and F.WasKey(player, playerPk) and F.VerifyHex(playerPk, text, sig) then
    key, ok = playerPk, true -- the player rotated their key after countersigning: their old key still counts
  end
  if not ok then
    B.stats.invalid = B.stats.invalid + 1
    ns.Log("Debt board: %s's answer to %s isn't signed by %s; ignored.", host, player, player)
    return
  end
  local old = bdb().rebuttals[id]
  if old and old.lc >= lc and (old.direct or not r.direct) then return end
  bdb().rebuttals[id] = { lc = lc, lh = lh, bal = bal, sig = sig, pk = key, seen = now(), direct = r.direct }
  if not direct and ns.Net and ns.Net.AskKey then ns.Net.AskKey(player) end
  B.stats.rebuttals = B.stats.rebuttals + 1
  ns.Fire("BOARD_CHANGED", host)
end

-- The newest statement wins across the net, not the newest publication: a claim or an
-- answer older (by ledger entry) than one we hold isn't kept or passed on, so a player
-- can't bring back a paid debt by publishing an old, higher statement again.
local function gate(r)
  local lc = tonumber((strsplit("~", r.body)))
  if not lc then return false end
  local id
  if r.kind:sub(1, 5) == "owed:" then
    id = r.origin .. "/" .. r.kind:sub(6)
    local old = bdb().claims[id]
    if old and old.lc > lc and (old.direct or not r.direct) then
      -- an old claim against us replayed: answer it (with the player's own later
      -- signature) even though it isn't kept or passed on
      if r.kind:sub(6) == ns.Me() then applyClaim(r) end
      return false
    end
  else
    id = r.kind:sub(6) .. "/" .. r.origin
    local old = bdb().rebuttals[id] or bdb().disputes[id]
    if old and old.lc > lc and (old.direct or not r.direct) then return false end
  end
end

---------------------------------------------------------------------------
-- Delivery tracker (owner, 2026-12-08): "80 members have seen the request, the host
-- has not". Every Bilgewater Net member that keeps a cash-out request tells the player
-- once (NSEEN, a whisper: the server stamps who sent it, the net rate-limits it). The
-- count is only a guide (one person can have many characters); only the host's signed
-- receipt (CACK) proves the host has it.
---------------------------------------------------------------------------
function B.SendSeen(claim)
  if not ns.Net or not claim.req or claim.req <= 0 or not claim.reqId or claim.player == ns.Me() then return end
  local d = bdb()
  d.seenSent = d.seenSent or {}
  local k = claim.player .. "/" .. claim.host .. "#" .. claim.reqId
  if d.seenSent[k] then return end
  d.seenSent[k] = now()
  ns.Net.Out(claim.player, "NSEEN|" .. claim.host .. "|" .. claim.reqId)
end

if ns.NetHandlers then
  ns.NetHandlers.NSEEN = function(sender, host, reqId)
    local c = host and mine()[host]
    local r = c and c.req
    if not r or r.id ~= tonumber(reqId) then return end
    r.seen = r.seen or {}
    if r.seen[sender] or (r.seenN or 0) >= 5000 then return end
    r.seen[sender] = true
    r.seenN = (r.seenN or 0) + 1
    if sender == host then r.hostSaw = true end
    ns.Fire("BOARD_CHANGED", host)
  end
end

-- "seen by 80 Bilgewater Net members; the host's addon has not confirmed it"
function B.DeliveryLine(req, host)
  if not req then return "" end
  local n = req.seenN or 0
  local state
  if req.ack then
    state = "|cff70d070the host received it (signed receipt)|r"
  elseif req.hostOff then
    local on = B.NetOnline(host)
    state = ("|cffffa040host offline, not received yet|r (%d net member%s online; relayed when possible)"):format(on, on == 1 and "" or "s")
  else
    state = "|cffffa040the host hasn't confirmed receiving it yet|r"
  end
  return ("seen by %d Bilgewater Net member%s; %s"):format(n, n == 1 and "" or "s", state)
end

-- For the board: has the host received this claim's cash-out request? Counts only a
-- receipt signed with the key the claim checks under, and only while that key is the
-- host's own (not unconfirmed, not a key we never had from them): a made-up claim with
-- its own key can't show "received".
--   "yes" / "unchecked" (signed, key not confirmed yet) / "no" / nil (nothing asked, or
--   an older client that doesn't send requests)
function B.Receipt(claim, st)
  if not claim.req or claim.req <= 0 or claim.mailed then return nil end
  st = st or B.Status(claim)
  if st == "settled" or st == "answered" then return nil end
  if claim.acked then
    if st == "unconfirmed" or st == "other key" or st == "invalid" then return "unchecked" end
    return "yes"
  end
  return "no"
end

-- A host's receipt for a request it took from the net (House.lua ns.HouseNetCash), passed
-- along in case we're offline when it whispers. Only the player it's for uses it, and only
-- through B.CashAck, which checks the signature under the host's own key.
--   rcpt:<player>  body id~amount~sig   (origin = the host)
local function applyReceipt(r)
  local player = r.kind:sub(6)
  if player ~= ns.Me() or r.origin == player then return end
  local id, amount, sig = strsplit("~", r.body)
  if tonumber(id) and tonumber(amount) and sig then B.CashAck(r.origin, id, amount, sig) end
end

-- record kinds "owed:<host>", "paid:<player>" and "rcpt:<player>"
if ns.Net then
  setmetatable(ns.Net.gate, { __index = function(_, kind)
    if type(kind) == "string" and (kind:sub(1, 5) == "owed:" or kind:sub(1, 5) == "paid:") then return gate end
  end })
  setmetatable(ns.Net.kinds, { __index = function(_, kind)
    if type(kind) ~= "string" then return nil end
    if kind:sub(1, 5) == "owed:" then return applyClaim end
    if kind:sub(1, 5) == "paid:" then return applyRebuttal end
    if kind:sub(1, 5) == "rcpt:" then return applyReceipt end
    if kind:sub(1, 5) == "deny:" then return B.ApplyDenial end
  end })
end

---------------------------------------------------------------------------
-- The host's side: answer a claim with the player's own later signature
---------------------------------------------------------------------------

function B.Answer(c)
  local player = c.player
  local H = ns.db.house
  -- a settled account cleared from the house list keeps its last proof (House.lua HouseTidy)
  local a = H.accounts[player] or (H.proofs and H.proofs[player])
  if c.bal <= 0 then return end
  if c.mailed then return end -- the player already shows it as mailed by us
  if c.notMine then
    -- not signed by any key this addon knows as ours: no answer to post, and no "pay them"
    ns.Print("|cffff8040%s says you owe them %s|r, but it isn't signed with any key of yours this addon knows. If you never reinstalled or wiped your saved data, it's made up: don't pay gold for it. (After a reinstall it may be real: check your own records.)",
      ns.ShortName(c.player), ns.Money(c.bal))
    return
  end
  local ps = a and a.psig
  if ps and ps.lc > c.lc then
    local _, _, _, lc, lh, bal = strsplit("|", ps.text)
    if tonumber(bal) and tonumber(bal) < c.bal then
      -- name the key that actually signed it: after the player rotates, their pinned key
      -- is the new one, and the answer must still check out under the old (#44)
      local pk = ps.pk
      if not pk then
        local cur = F.PinnedKey(player)
        if cur and F.VerifyHex(cur, ps.text, ps.sig) then pk = cur end
        local p = ns.db.pins and ns.db.pins[player]
        for _, ch in ipairs(not pk and p and p.changes or {}) do
          if F.VerifyHex(ch.old, ps.text, ps.sig) then pk = ch.old break end
        end
      end
      local body = table.concat({ lc, lh, bal, ps.sig, pk or F.PinnedKey(player) or "" }, "~")
      ns.Net.Publish("paid:" .. player, body, B.CLAIM_TTL)
      ns.Log("Debt board: answered %s's claim with their own countersigned balance of %s (entry %s).", player, ns.Money(tonumber(bal), true), lc)
      return
    end
  end
  -- no countersignature, but our own ledger has them paid down since: say so, signed
  if a and a.lc and a.lh and a.lc > c.lc and (a.balance or 0) < c.bal and F.CanSign() then
    local text = F.Statement(ns.Me(), player, a.lc, a.lh, a.balance or 0)
    local body = table.concat({ num(a.lc), a.lh, num(a.balance or 0), F.SignHex(text), "H" }, "~")
    ns.Net.Publish("paid:" .. player, body, B.CLAIM_TTL)
    ns.Print("|cffff8040%s says you owe them %s|r, but your ledger has them at %s since. Your signed answer is posted; without their countersignature it shows as |cffffd100disputed|r. If you did pay them, they can accept your answer with /bilgewater paid <your name>.",
      ns.ShortName(player), ns.Money(c.bal), ns.Money(a.balance or 0))
    return
  end
  ns.Print("|cffff8040%s says you owe them %s|r (a cash-out they asked for on %s). Pay them out to clear it from the debt board.",
    ns.ShortName(player), ns.Money(c.bal), c.asked and c.asked > 0 and date("%Y-%m-%d", c.asked) or "?")
end

---------------------------------------------------------------------------
-- Denials (owner, 2026-12-09, #44): a key change disputes, it never erases.
-- Every signature under any key a character has had keeps counting. If an old key
-- was stolen, its owner denies the SPECIFIC records they didn't sign, with their
-- current key, and those show as "disputed": the other side's signed record and
-- the denial, side by side. Nothing flips back to unpaid and nothing is erased.
--
--   DENIAL   kind "deny:<other>", published by the character denying.
--            body: entries~reason, entries = "R.lc.lh" joined by ",", where R is
--            P (we're the player: we deny countersigning <other>'s answer at entry lc)
--            or H (we're the host: we deny signing <other>'s claim at entry lc).
--
-- A denial counts only when (1) it came under the denier's own first-hand key
-- (r.direct), and (2) the record it names was signed under an OLDER key of theirs.
-- Nobody can deny what they signed with the key they hold now.
---------------------------------------------------------------------------
B.DENY_MAX = 8 -- entries per counterparty

local function ddb()
  local d = bdb()
  d.denials = d.denials or {}
  return d.denials
end
local function myDenials()
  ns.db.myDenials = ns.db.myDenials or {}
  return ns.db.myDenials
end
local function cleanReason(s)
  s = tostring(s or ""):gsub("[|~,%c]", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return s:sub(1, 80)
end

-- Did the right party deny this exact entry? id = "player/host"; role P: the player
-- denies the host's answer; role H: the host denies the player's claim.
function B.Denied(id, role, lc, lh)
  local d = ddb()[id]
  local set = d and d[role]
  return set ~= nil and lc ~= nil and set[lc] == lh and lh ~= nil
end

-- "Sassy says an old key of theirs was stolen and denies signing this", or nil.
function B.DenialNote(c)
  local id = c.player .. "/" .. c.host
  local d = ddb()[id]
  if not d then return nil end
  local rb = bdb().rebuttals[id]
  local who, why
  if rb and B.Denied(id, "P", rb.lc, rb.lh) then who, why = c.player, d.whyP
  elseif B.Denied(id, "H", c.lc, c.lh) then who, why = c.host, d.whyH end
  if not who then return nil end
  return ("%s denies signing this under an old key%s"):format(ns.ShortName(who), why and why ~= "" and (": " .. why) or "")
end

local function denyBody(rec)
  local list = {}
  for _, e in ipairs(rec.entries) do list[#list + 1] = e.role .. "." .. num(e.lc) .. "." .. e.lh end
  return table.concat(list, ",") .. "~" .. (rec.reason or "")
end

function B.PublishDenials(other)
  local rec = myDenials()[other]
  if not rec or not ns.Net or #rec.entries == 0 then return end
  rec.pubAt = now()
  return ns.Net.Publish("deny:" .. other, denyBody(rec), B.CLAIM_TTL)
end

local function applyDenial(r)
  local other, origin = r.kind:sub(6), r.origin
  if not F.ValidName(other) or other == origin or not r.direct then return end -- only under their own key
  local entries, reason = strsplit("~", r.body)
  if type(entries) ~= "string" then return end
  local sets = { P = {}, H = {} }
  local n = 0
  for e in entries:gmatch("[^,]+") do
    local role, lc, lh = e:match("^([PH])%.(%d+)%.(%x+)$")
    lc = tonumber(lc)
    if role and lc and #lh == 64 and n < B.DENY_MAX then
      sets[role][lc] = lh:lower()
      n = n + 1
    end
  end
  -- P: origin is the player (id player/host = origin/other); H: origin is the host
  local idP, idH = origin .. "/" .. other, other .. "/" .. origin
  local d = ddb()
  if next(sets.P) then d[idP] = d[idP] or {} d[idP].P, d[idP].whyP, d[idP].seen = sets.P, cleanReason(reason), now() end
  if next(sets.H) then d[idH] = d[idH] or {} d[idH].H, d[idH].whyH, d[idH].seen = sets.H, cleanReason(reason), now() end
  ns.Log("Debt board: %s denies signing %d record%s with %s under an old key.", origin, n, n == 1 and "" or "s", other)
  ns.Fire("BOARD_CHANGED", other)
end
B.ApplyDenial = applyDenial

-- Keys this character signed with before (its own record of them).
local function myOldKeys()
  local k = ns.db.keys and ns.db.keys[ns.Me()]
  local set = {}
  for _, x in ipairs(k and k.retired or {}) do if x.pk then set[x.pk] = true end end
  return set
end

-- Records about us on the board that were signed under one of our old keys: the
-- only ones we may deny.
function B.DenyCandidates()
  local me, old, list = ns.Me(), myOldKeys(), {}
  local _, cur = F.MyKey()
  for id, rb in pairs(bdb().rebuttals) do
    local player, host = id:match("^(.-)/(.+)$")
    if player == me and rb.pk and rb.pk ~= cur and old[rb.pk] then
      list[#list + 1] = { other = host, role = "P", lc = rb.lc, lh = rb.lh, bal = rb.bal,
        what = ("%s's answer that they paid you down to %s"):format(ns.ShortName(host), ns.Money(rb.bal)) }
    end
  end
  for id, c in pairs(bdb().claims) do
    if c.host == me and c.hostPk and c.hostPk ~= cur and old[c.hostPk] then
      list[#list + 1] = { other = c.player, role = "H", lc = c.lc, lh = c.lh, bal = c.bal,
        what = ("%s's claim that you owe them %s"):format(ns.ShortName(c.player), ns.Money(c.bal)) }
    end
  end
  table.sort(list, function(x, y) if x.other ~= y.other then return x.other < y.other end return x.lc < y.lc end)
  return list
end

-- /bilgewater deny                      list what we may deny
-- /bilgewater deny <name> <entry> [why] deny one record
function B.Deny(rest)
  if not F.CanSign() then return ns.Print("Signing isn't loaded (a full client restart loads it).") end
  local list = B.DenyCandidates()
  local name, lc, why = (rest or ""):match("^(.-)%s+(%d+)%s*(.-)$")
  if not name or name == "" then
    if #list == 0 then
      return ns.Print("Nothing on the debt board about you is signed with an old key of yours, so there's nothing to deny. (You can only deny records signed under a key you've since replaced: /bilgewater rotate-key revoke.)")
    end
    ns.Print("Records about you signed with an old key of yours. Deny only one you did NOT sign: it then shows as disputed, your word against theirs.")
    for _, e in ipairs(list) do ns.Print("  entry %d with %s: %s  ->  /bilgewater deny %s %d", e.lc, ns.ShortName(e.other), e.what, ns.ShortName(e.other), e.lc) end
    return
  end
  local who = ns.FullName(name)
  lc = tonumber(lc)
  local pick
  for _, e in ipairs(list) do if e.lc == lc and (e.other == who or ns.ShortName(e.other):lower() == name:lower()) then pick = e end end
  if not pick then
    return ns.Print("No record with %s at entry %s is signed with an old key of yours. Type /bilgewater deny to see the ones you can deny.", name, tostring(lc))
  end
  local rec = myDenials()[pick.other] or { entries = {} }
  myDenials()[pick.other] = rec
  for _, e in ipairs(rec.entries) do if e.role == pick.role and e.lc == pick.lc then return ns.Print("You already denied that one.") end end
  if #rec.entries >= B.DENY_MAX then table.remove(rec.entries, 1) end
  table.insert(rec.entries, { role = pick.role, lc = pick.lc, lh = pick.lh, t = now() })
  if why and why ~= "" then rec.reason = cleanReason(why) end
  B.PublishDenials(pick.other)
  ns.Log("Debt board: you denied %s (entry %d with %s).", pick.what, pick.lc, pick.other)
  ns.Print("Denied: %s. It now shows as |cffffd100disputed|r on the debt board, with your denial next to it. %s can answer with their own evidence.",
    pick.what, ns.ShortName(pick.other))
  ns.Fire("BOARD_CHANGED", pick.other)
end

-- Renewed daily, like claims, so the net keeps carrying them.
function B.CheckMyDenials()
  local t = now()
  for other, rec in pairs(myDenials()) do
    if #rec.entries > 0 and (not rec.pubAt or t - rec.pubAt > 86400) then B.PublishDenials(other) end
  end
end

---------------------------------------------------------------------------
-- Reading the board
---------------------------------------------------------------------------

-- One claim's standing: what's still owed after any answer from the host.
--   settled / answered / part paid / invalid / unconfirmed / disputed / pending / unpaid
function B.Status(claim)
  local id = claim.player .. "/" .. claim.host
  local rb = bdb().rebuttals[id]
  if claim.bal <= 0 then return "settled", 0 end
  -- a claim from a client with the balance/cash-out split owes only what was requested
  local owed = claim.req and math.min(claim.req, claim.bal) or claim.bal
  if rb and owed > 0 and rb.lc > claim.lc and rb.bal < claim.bal then
    -- the answer counts only under the player's own key, or one they had before (a key
    -- change never cancels what an old key signed, #44)...
    local pk, direct = F.PinnedKey(claim.player)
    if direct and (rb.pk == pk or F.WasKey(claim.player, rb.pk)) then
      -- ...unless the player, with their current key, denies signing that entry under an
      -- old one: then it's their word against the host's
      if rb.pk ~= pk and B.Denied(id, "P", rb.lc, rb.lh) then return "disputed", owed end
      if rb.bal <= 0 then return "answered", 0 end
      return "part paid", math.min(owed, rb.bal)
    end
  end
  local known, direct = F.PinnedKey(claim.host)
  if claim.host == ns.Me() and F.CanSign() then known, direct = select(2, F.MyKey()), true end
  if direct and known ~= claim.hostPk then
    -- signed with a key the host used before: the debt stands (a reset can't erase it)
    if not F.WasKey(claim.host, claim.hostPk) then return "other key", 0 end
    -- the host denies signing it (says that old key was stolen): disputed, still shown
    if B.Denied(id, "H", claim.lc, claim.lh) then return "disputed", owed end
  end
  if not direct then return "unconfirmed", owed end
  if claim.req and claim.req <= 0 then return "settled", 0 end -- nothing requested: nothing owed
  local dp = bdb().disputes[id]
  if dp and dp.lc > claim.lc and dp.bal < claim.bal and dp.pk == known then return "disputed", owed end
  if claim.mailed then return "mailed", owed end
  if now() - (claim.first or 0) < B.GRACE then return "pending", owed end
  return "unpaid", owed
end

-- A claim's standing in words, with how long: "unpaid 5 min", "mailed 2 hours ago".
function B.Describe(c, st)
  st = st or B.Status(c)
  local t = now()
  local who = c.player and B.DenialNote(c)
  if who and st ~= "settled" and st ~= "answered" then
    return B.Describe({ host = c.host, asked = c.asked, mailed = c.mailed }, st) .. " (" .. who .. ")"
  end
  if c.hostPk and F.WasKey(c.host, c.hostPk) and st ~= "settled" and st ~= "answered" then
    local d = B.Describe({ host = c.host, asked = c.asked, mailed = c.mailed }, st)
    return d .. " (host changed key)"
  end
  local note = c.player and F.KeyNote(c.host) or ""
  if note ~= "" and st ~= "settled" and st ~= "answered" then
    return B.Describe({ host = c.host, asked = c.asked, mailed = c.mailed }, st) .. " (" .. note .. ")"
  end
  if st == "mailed" and c.mailed then return ("mailed %s ago, awaiting receipt"):format(B.Ago(t - c.mailed)) end
  if (st == "unpaid" or st == "part paid" or st == "disputed" or st == "unconfirmed") and c.asked and c.asked > 0 then
    return ("%s %s"):format(st, B.Ago(t - c.asked))
  end
  return st
end

-- Totals for one host: unpaid copper, how many players, the oldest in days.
function B.ForHost(host)
  local sum, n, oldest, unconfirmed, disputed, dsum, mailed = 0, 0, 0, 0, 0, 0, 0
  for _, c in pairs(bdb().claims) do
    if c.host == host then
      local st, owed = B.Status(c)
      if owed > 0 then
        if st == "unconfirmed" or st == "pending" then
          unconfirmed = unconfirmed + 1
        elseif st == "disputed" then
          disputed, dsum = disputed + 1, dsum + owed
        elseif st == "mailed" then
          mailed = mailed + 1
        else
          sum, n = sum + owed, n + 1
          if c.asked and c.asked > 0 then oldest = math.max(oldest, now() - c.asked) end
        end
      end
    end
  end
  return { owed = sum, players = n, days = math.floor(oldest / 86400), since = oldest, unconfirmed = unconfirmed, disputed = disputed,
    disputedOwed = dsum, mailed = mailed }
end

-- Every claim we hold, worst first, for the lobby page.
local RANK = { unpaid = 1, ["part paid"] = 2, disputed = 3, mailed = 4, pending = 4, unconfirmed = 5, ["other key"] = 6, invalid = 6, answered = 7, settled = 8 }
function B.List()
  local list = {}
  for _, c in pairs(bdb().claims) do
    local st, owed = B.Status(c)
    list[#list + 1] = { claim = c, status = st, owed = owed }
  end
  table.sort(list, function(x, y)
    if RANK[x.status] ~= RANK[y.status] then return RANK[x.status] < RANK[y.status] end
    if x.owed ~= y.owed then return x.owed > y.owed end
    return (x.claim.asked or 0) < (y.claim.asked or 0)
  end)
  return list
end

-- Our own cash-outs that a host still holds.
function B.Mine()
  local list = {}
  for host, c in pairs(mine()) do
    if (c.bal and c.bal > 0) or c.mailed then
      list[#list + 1] = { host = host, bal = c.mailed and c.mailed.amount or c.bal, asked = c.asked, mailed = c.mailed, req = c.req, settle = c.settle,
        published = c.pubLc == c.lc and c.pubAt or nil, disputed = bdb().disputes[ns.Me() .. "/" .. host] }
    end
  end
  table.sort(list, function(x, y) return x.bal > y.bal end)
  return list
end

-- The player accepts the host's own word that they were paid (see DISPUTE above).
function B.AcceptPaid(host)
  host = host and ns.FullName(host)
  local dp = host and bdb().disputes[ns.Me() .. "/" .. host]
  local c = host and mine()[host]
  if not dp or not c then
    ns.Print("No payment from %s is waiting for you to confirm.", host and ns.ShortName(host) or "that host")
    return
  end
  if c.lc and c.lc >= dp.lc then ns.Print("Your claim against %s is already up to date.", ns.ShortName(host)) return end
  -- the host's own signed statement replaces ours, and the claim is republished with it
  c.lc, c.lh, c.bal, c.sig, c.hostPk, c.t = dp.lc, dp.lh, dp.bal, dp.sig, dp.pk, now()
  if c.bal <= 0 then c.asked = nil end
  if c.pubLc then B.PublishClaim(host, c) end
  ns.Print("Confirmed: %s paid you down to %s. Your claim is updated.", ns.ShortName(host), ns.Money(c.bal))
  ns.Fire("BOARD_CHANGED", host)
end

function B.Print()
  local any = false
  for _, c in pairs(bdb().claims) do
    local st, owed = B.Status(c)
    if owed > 0 then
      any = true
      ns.Print("%s owes %s %s: %s", ns.ShortName(c.host), ns.ShortName(c.player), ns.Money(owed), B.Describe(c, st))
    end
  end
  if not any then ns.Print("The debt board is clear: no unpaid cash-outs reported.") end
end

---------------------------------------------------------------------------
-- Upkeep and the /bilgewater debts command
---------------------------------------------------------------------------

-- Claims nobody renews and nobody can confirm go away; confirmed ones stay on record.
function B.Tidy()
  if ns.db.archive then return end -- the owner's archive keeps everything until pruned
  local t = now()
  for id, c in pairs(bdb().claims) do
    local st, owed = B.Status(c)
    -- (a claim whose host key we never had first-hand proves nothing on our board: once the
    -- player stops renewing it, it goes, or made-up hosts would fill the saved data forever)
    if (c.exp or 0) < t and ((owed or 0) <= 0 or st == "unconfirmed") then bdb().claims[id] = nil end
  end
  for id, rb in pairs(bdb().rebuttals) do
    if t - (rb.seen or 0) > 30 * 86400 and not bdb().claims[id] then bdb().rebuttals[id] = nil end
  end
  for id, dp in pairs(bdb().disputes) do
    if t - (dp.seen or 0) > 30 * 86400 and not bdb().claims[id] then bdb().disputes[id] = nil end
  end
end

local function tick()
  B.Tidy()
  B.CheckMyClaims()
  B.CheckMyDenials()
  C_Timer.After(3600, tick)
end
ns.On("LOGIN", function() C_Timer.After(15, tick) end)

local slash = SlashCmdList.BILGEWATERCASINO
SlashCmdList.BILGEWATERCASINO = function(input)
  local cmd = (input or ""):match("^%s*(%S*)"):lower()
  if cmd == "debts" or cmd == "board" then return B.Print() end
  if cmd == "deny" then return B.Deny((input or ""):match("^%s*%S+%s*(.-)%s*$")) end
  if cmd == "paid" then return B.AcceptPaid((input or ""):match("^%s*%S+%s+(.-)%s*$")) end
  if cmd == "cashout" then
    -- /bilgewater cashout [host] [amount in copper]: ask, seated or not, host online or not
    -- /bilgewater cashout cancel [host]: take the request back
    local rest = (input or ""):match("^%s*%S+%s*(.-)%s*$") or ""
    rest = rest:gsub("%s+mail$", ""):gsub("%s+trade$", "")
    local cancel = rest:lower():match("^cancel") ~= nil
    local confirm = rest:lower():match("^confirm") ~= nil
    if cancel or confirm then rest = rest:gsub("^%a+%s*", "") end
    local amt = rest:match("%s(%d+)$") or rest:match("^(%d+)$")
    if amt then rest = rest:sub(1, -#amt - 1):gsub("%s+$", "") end
    local s = ns.db.session
    if rest == "" then
      if s and not s.practice then rest = s.partner
      else return ns.Print("Usage: /bilgewater cashout <host> [amount in copper]   or   /bilgewater cashout cancel <host>") end
    end
    if cancel then return B.CancelCashout(rest) end
    if confirm then return B.ConfirmHostSays(rest) end
    if s and not s.practice and s.partner == ns.FullName(rest) then return ns.RequestCashout("trade", tonumber(amt)) end
    return B.RequestCashout(rest, tonumber(amt))
  end
  return slash(input)
end

---------------------------------------------------------------------------
-- Records kept under the old WoW: Forever names ("Name-", before v0.18.2 read
-- the surname). Empty ones go; ones holding gold stay and are listed once,
-- since an old "Name-" can't be matched to a surname for certain.
---------------------------------------------------------------------------
function B.TidyOldNames()
  if not ns.MyRealm or ns.MyRealm() ~= "" or ns.db.oldNamesTidied then return end
  local old = "^[^%s%-]+%-$"
  local kept = {}
  local H = ns.db.house
  for name, a in pairs(H and H.accounts or {}) do
    if name:find(old) then
      if (a.balance or 0) <= 0 and not a.pending then H.accounts[name] = nil
      else kept[#kept + 1] = ("%s holds %s at your house"):format(name, ns.Money(a.balance or 0, true)) end
    end
  end
  for host, c in pairs(mine()) do
    if host:find(old) then
      if (c.bal or 0) <= 0 then mine()[host] = nil
      else kept[#kept + 1] = ("you have %s with %s"):format(ns.Money(c.bal, true), host) end
    end
  end
  for host in pairs(ns.db.hostStats or {}) do if host:find(old) then ns.db.hostStats[host] = nil end end
  for id, c in pairs(bdb().claims) do
    if (c.player or ""):find(old) or (c.host or ""):find(old) then bdb().claims[id] = nil end
  end
  local s = ns.db.session
  if s and not s.practice and s.partner and s.partner:find(old) then
    kept[#kept + 1] = ("your table at %s (%s)"):format(s.partner, ns.Money(s.balance or 0, true))
  end
  ns.db.oldNamesTidied = true
  for _, line in ipairs(kept) do
    ns.Log("Old-style name kept (before v0.18.2 read surnames): %s.", line)
    ns.Print("|cffff8040From before the name fix:|r %s. Settle it by hand with that player; the addon can't tell their surname.", line)
  end
end
ns.On("LOGIN", function() B.TidyOldNames() end)
