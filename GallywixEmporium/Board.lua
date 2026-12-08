-- The debt board: unpaid cash-outs, made public over Gallywix Net, backed by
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
--              cleared. The player can accept it with /gallywix paid <host>.
--
-- Anyone can check both: the claim against the host's key, the rebuttal against the
-- player's. Only keys that came from their owners directly count: a claim is
-- unconfirmed until we hold the host's own key (we ask the host for it), and a
-- rebuttal counts only under the player's own key. A key passed on by a third
-- player could be a fake, so it never confirms a debt or clears one.
-- Every claim shows how long it has been unpaid, from when the player asked
-- (B.Ago). The owner's call (2026-12-08): no grace period, no hidden pending stage.
local ADDON, ns = ...
local F = ns.Fair
local B = {}
ns.Board = B

B.DEBT_DAYS = 0          -- an unpaid cash-out goes public at once
B.CLAIM_TTL = 7 * 86400  -- claims live a week, renewed daily while unpaid
B.GRACE = 0              -- (was a day's "pending" notice; now none)
B.PER_PLAYER = 10        -- claims one player can have on our board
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
  c.lc, c.lh, c.bal, c.sig, c.hostPk, c.t = hs.lc, hs.lh, hs.bal, hs.sig, F.PinnedKey(s.partner), now()
  if c.bal <= 0 and not c.mailed then c.asked = nil end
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
    if kind == "mpay" then B.NoteMailed(host, amount) end
    c.next = { bal = bal, lh = lh, lc = lc }
  elseif cmd == "SIG" then
    local lc, sig = tonumber(a1), a2
    local nx = c.next
    if not nx or nx.lc ~= lc or (c.lc and c.lc >= lc) then return end
    local key, direct = F.PinnedKey(host)
    if not direct or not F.VerifyHex(key, F.Statement(host, ns.Me(), nx.lc, nx.lh, nx.bal), sig) then return end
    c.lc, c.lh, c.bal, c.sig, c.hostPk, c.t, c.next = nx.lc, nx.lh, nx.bal, sig, key, now(), nil
    if c.bal <= 0 and not c.mailed then c.asked = nil end
    B.CheckMyClaims()
    ns.Fire("BOARD_CHANGED", host)
  end
end

-- Ask a host for a payout without sitting at their table (or after being stood up).
function B.AskPayout(host, mode)
  host = host and ns.FullName(host)
  mode = (mode == "mail" and ns.TABLE_MAIL) and "mail" or "trade"
  local s = ns.db.session
  if s and not s.practice and s.partner == host then return ns.RequestCashout(mode) end
  local c = host and mine()[host]
  if not c or (c.bal or 0) <= 0 then
    return ns.Print("%s doesn't hold any of your gold.", host and ns.ShortName(host) or "That host")
  end
  ns.Send(host, "CASH", c.bal, mode)
  c.asked = c.asked or now()
  ns.Print("Asked %s to %s you %s. It's on the debt board until it's paid.", ns.ShortName(host),
    mode == "mail" and "mail" or "trade", ns.Money(c.bal))
  B.CheckMyClaims()
  ns.Fire("BOARD_CHANGED", host)
end

-- Asking to be paid starts the clock.
local requestCashout = ns.RequestCashout
ns.RequestCashout = function(mode)
  local s = ns.db.session
  requestCashout(mode)
  if s and not s.practice and (s.balance or 0) > 0 then
    local c = mine()[s.partner]
    if c and c.bal and c.bal > 0 and not c.asked then c.asked = now() end
    B.CheckMyClaims()
    ns.Fire("BOARD_CHANGED", s.partner)
  end
end

local function claimBody(st, asked, mailedAt)
  return table.concat({ num(st.lc), st.lh, num(st.bal), st.sig, st.hostPk or "", num(asked or 0), num(mailedAt or 0) }, "~")
end

-- Publish our claim: the host's latest statement, or while a mail payout is on its
-- way, the statement from before it with the time it was mailed.
function B.PublishClaim(host, c)
  if not ns.Net or not c.sig then return end
  local m = c.mailed
  local st = m and m.pre or c
  if not st.sig then return end
  c.pubLc, c.pubAt, c.pubMailed = c.lc, now(), m and m.t or nil
  ns.Fire("BOARD_CHANGED", host)
  return ns.Net.Publish("owed:" .. host, claimBody(st, c.asked, m and m.t), B.CLAIM_TTL)
end

function B.CheckMyClaims()
  local t = now()
  for host, c in pairs(mine()) do
    local mailedAt = c.mailed and c.mailed.t or nil
    local stale = c.pubLc ~= c.lc or c.pubMailed ~= mailedAt or not c.pubAt or t - c.pubAt > 86400
    if c.mailed and c.asked then
      if stale then
        B.PublishClaim(host, c)
        ns.Log("Debt board: %s says it mailed you %s; shown as mailed until it reaches your mailbox.", host, ns.Money(c.mailed.amount, true))
      end
    elseif c.bal and c.bal > 0 and c.asked and t - c.asked >= B.DEBT_DAYS * 86400 then
      if stale then
        B.PublishClaim(host, c)
        ns.Log("Debt board: published that %s hasn't paid your %s cash-out (asked %s).", host, ns.Money(c.bal, true), date("%Y-%m-%d %H:%M", c.asked))
      end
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
  local lc, lh, bal, sig, hostPk, asked, mailed = strsplit("~", r.body)
  lc, bal, asked, mailed = tonumber(lc), tonumber(bal), tonumber(asked), tonumber(mailed)
  if not lc or not bal or not lh or not sig then return end
  -- the host's own key if we have it; otherwise the one the claim carries,
  -- which stays unconfirmed until the host's own key matches it
  local known, direct = F.PinnedKey(host)
  local key = direct and known or hostPk
  if not F.VerifyHex(key, statement(host, player, lc, lh, bal), sig) then
    B.stats.invalid = B.stats.invalid + 1
    ns.Log("Debt board: %s's claim against %s doesn't carry %s's real signature; ignored.", player, host, host)
    return
  end
  local claim = { player = player, host = host, lc = lc, lh = lh, bal = bal, sig = sig, hostPk = key,
    asked = asked, mailed = mailed and mailed > 0 and mailed or nil, seen = now(), exp = r.exp }
  -- a claim against us gets answered even if it's an old one replayed
  if host == ns.Me() then B.Answer(claim) end
  local id = player .. "/" .. host
  local old = bdb().claims[id]
  if old and old.lc > lc then return end
  if old and old.lc == lc and old.bal == bal and (old.mailed or 0) == (claim.mailed or 0) and (old.asked or 0) == (asked or 0) then
    old.exp, old.seen = claim.exp, claim.seen -- a renewal
    return
  end
  if not old then
    local n = 0
    for _, c in pairs(bdb().claims) do if c.player == player then n = n + 1 end end
    if n >= B.PER_PLAYER then return end
  end
  -- when we first saw this debt (kept through renewals, reset once it was paid)
  claim.first = old and old.bal > 0 and old.first or now()
  bdb().claims[id] = claim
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
    if old and old.lc >= lc then return end
    bdb().disputes[id] = { lc = lc, lh = lh, bal = bal, sig = sig, pk = hk, seen = now() }
    if not hdirect and ns.Net and ns.Net.AskKey then ns.Net.AskKey(host) end
    if player == ns.Me() then
      local c = mine()[host]
      if c and c.bal and c.bal > bal and c.lc and c.lc < lc then
        ns.Print("|cffff8040%s says they paid you down to %s|r (ledger entry %d), but you never countersigned it. If the gold reached you, type |cffffd100/gallywix paid %s|r to clear your claim.",
          ns.ShortName(host), ns.Money(bal), lc, ns.ShortName(host))
      end
    end
    ns.Fire("BOARD_CHANGED", host)
    return
  end
  -- kept with the key it checks under; it only counts once that's the player's own key
  local known, direct = F.PinnedKey(player)
  local key = direct and known or playerPk
  if not F.VerifyHex(key, statement(host, player, lc, lh, bal), sig) then
    B.stats.invalid = B.stats.invalid + 1
    ns.Log("Debt board: %s's answer to %s isn't signed by %s; ignored.", host, player, player)
    return
  end
  local old = bdb().rebuttals[id]
  if old and old.lc >= lc then return end
  bdb().rebuttals[id] = { lc = lc, lh = lh, bal = bal, sig = sig, pk = key, seen = now() }
  if not direct and ns.Net and ns.Net.AskKey then ns.Net.AskKey(player) end
  B.stats.rebuttals = B.stats.rebuttals + 1
  ns.Fire("BOARD_CHANGED", host)
end

-- record kinds "owed:<host>" and "paid:<player>"
if ns.Net then
  setmetatable(ns.Net.kinds, { __index = function(_, kind)
    if type(kind) ~= "string" then return nil end
    if kind:sub(1, 5) == "owed:" then return applyClaim end
    if kind:sub(1, 5) == "paid:" then return applyRebuttal end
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
  local ps = a and a.psig
  if ps and ps.lc > c.lc then
    local _, _, _, lc, lh, bal = strsplit("|", ps.text)
    if tonumber(bal) and tonumber(bal) < c.bal then
      local body = table.concat({ lc, lh, bal, ps.sig, F.PinnedKey(player) or "" }, "~")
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
    ns.Print("|cffff8040%s says you owe them %s|r, but your ledger has them at %s since. Your signed answer is posted; without their countersignature it shows as |cffffd100disputed|r. If you paid by mail, ask them to check their mailbox.",
      ns.ShortName(player), ns.Money(c.bal), ns.Money(a.balance or 0))
    return
  end
  ns.Print("|cffff8040%s says you owe them %s|r (a cash-out they asked for on %s). Pay them out to clear it from the debt board.",
    ns.ShortName(player), ns.Money(c.bal), c.asked and c.asked > 0 and date("%Y-%m-%d", c.asked) or "?")
end

---------------------------------------------------------------------------
-- Reading the board
---------------------------------------------------------------------------

-- One claim's standing: what's still owed after any answer from the host.
--   settled / answered / part paid / invalid / unconfirmed / disputed / pending / unpaid
function B.Status(claim)
  local rb = bdb().rebuttals[claim.player .. "/" .. claim.host]
  if claim.bal <= 0 then return "settled", 0 end
  if rb and rb.lc > claim.lc and rb.bal < claim.bal then
    -- the answer counts only under the player's own key
    local pk, direct = F.PinnedKey(claim.player)
    if direct and rb.pk == pk then
      if rb.bal <= 0 then return "answered", 0 end
      return "part paid", rb.bal
    end
  end
  local known, direct = F.PinnedKey(claim.host)
  if claim.host == ns.Me() and F.CanSign() then known, direct = select(2, F.MyKey()), true end
  if direct and known ~= claim.hostPk then return "invalid", 0 end
  if not direct then return "unconfirmed", claim.bal end
  local dp = bdb().disputes[claim.player .. "/" .. claim.host]
  if dp and dp.lc > claim.lc and dp.bal < claim.bal and dp.pk == known then return "disputed", claim.bal end
  if claim.mailed then return "mailed", claim.bal end
  if now() - (claim.first or 0) < B.GRACE then return "pending", claim.bal end
  return "unpaid", claim.bal
end

-- A claim's standing in words, with how long: "unpaid 5 min", "mailed 2 hours ago".
function B.Describe(c, st)
  st = st or B.Status(c)
  local t = now()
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
local RANK = { unpaid = 1, ["part paid"] = 2, disputed = 3, mailed = 4, pending = 4, unconfirmed = 5, invalid = 6, answered = 7, settled = 8 }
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
      list[#list + 1] = { host = host, bal = c.mailed and c.mailed.amount or c.bal, asked = c.asked, mailed = c.mailed,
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
-- Upkeep and the /gallywix debts command
---------------------------------------------------------------------------

-- Claims nobody renews and nobody can confirm go away; confirmed ones stay on record.
function B.Tidy()
  if ns.db.archive then return end -- the owner's archive keeps everything until pruned
  local t = now()
  for id, c in pairs(bdb().claims) do
    if (c.exp or 0) < t and B.Status(c) ~= "unpaid" then bdb().claims[id] = nil end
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
  C_Timer.After(3600, tick)
end
ns.On("LOGIN", function() C_Timer.After(15, tick) end)

local slash = SlashCmdList.GALLYWIXKETTLES
SlashCmdList.GALLYWIXKETTLES = function(input)
  local cmd = (input or ""):match("^%s*(%S*)"):lower()
  if cmd == "debts" or cmd == "board" then return B.Print() end
  if cmd == "paid" then return B.AcceptPaid((input or ""):match("^%s*%S+%s+(.-)%s*$")) end
  if cmd == "cashout" then
    -- /gallywix cashout <host> [mail|trade]: ask without sitting down
    local rest = (input or ""):match("^%s*%S+%s*(.-)%s*$") or ""
    local mode = rest:match("%s(%a+)$")
    if mode and (mode:lower() == "mail" or mode:lower() == "trade") then rest = rest:sub(1, -#mode - 2) else mode = nil end
    if rest == "" then
      local s = ns.db.session
      if s and not s.practice then return ns.RequestCashout(mode and mode:lower() or "trade") end
      return ns.Print("Usage: /gallywix cashout <host> [mail|trade]")
    end
    return B.AskPayout(rest, mode and mode:lower() or "trade")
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
