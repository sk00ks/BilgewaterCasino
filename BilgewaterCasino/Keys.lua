-- Signing key rotation and revocation (issue #11): /bilgewater rotate-key.
--
-- A character's Ed25519 key signs its ledger statements, debt-board records and
-- Bilgewater Net posts. If the key may have leaked (a shared SavedVariables file, an
-- addon you don't trust), the owner makes a new one and the OLD key signs a
-- handover to it, so everyone who pinned the old key moves to the new one without
-- the "signing with a different key" warning.
--
-- What a handover is:
--   text = BILGEWATER-KEYROT|name|oldPk|newPk|t|mode       (mode: rotate or revoke)
--   signed by the old key (only the key holder can move the identity) and by the
--   new key (the sender really holds it). t is the realm server's clock.
--
-- How it travels (no protocol change: builds without this file ignore both):
--   * as a Bilgewater Net record of kind "keyrot:<first 16 hex of the old key>", so
--     every rotation is its own record and a peer that missed one can still catch up;
--   * straight to everyone we have gold, a seat or a debt with, as a whisper
--     KR|name|old|new|t|mode|sigOld|sigNew (the server stamps who sent a whisper,
--     so a KR from the character itself is proof it's them);
--   * KC|pk (rotate-key confirm): "this is my key", whispered by the character itself.
--
-- Rules (owner, 2026-12-08):
--   * Nothing is erased. Old ledger entries and signatures stay valid under the old
--     key (F.WasKey); debts stay with the character; disputes, cash-outs and
--     settlements carry on as they were. Rotating touches only the key.
--   * revoke (owner, 2026-12-09, #44): the old key is reported leaked. That changes
--     nothing by itself: every signature under the old key keeps counting. The owner
--     denies the specific records they didn't sign (/bilgewater deny, Board.lua) and
--     those show as disputed, both sides' word. Peers only show "replaced a leaked key".
--   * Only the character can change their own key (owner, 2026-12-09, #45). A peer
--     switches a pin only on a handover the WoW server stamped as coming from the
--     character: a KR whisper, their own Net record whispered by them, or their key
--     shown first-hand (a seat, a trade, a KC or NK answer) that matches a handover we
--     hold. A handover passed on by anyone else is checked and kept as PENDING
--     ("key change pending, unconfirmed"), and we ask the character for their key
--     (N.AskKey). Pending changes no pin, starts no contest and freezes nothing, so a
--     stolen old key can never move an identity or freeze tables from afar.
--   * Two different handovers from one old key, BOTH whispered by the character
--     themself (only possible with their account), mark them "signing key contested":
--     money with them is frozen (the dispute freeze) until they show one key again.
--   * The owner's client still raises the alarm on any handover of their key they
--     didn't make, relayed or not.
--   * One rotation a day (K.COOLDOWN) on the owner's side; revoke skips the wait.
--   * A new key goes live only after a /reload has saved it, so a crash can't leave
--     peers pinned to a key we lost.
local ADDON, ns = ...
local F, N = ns.Fair, ns.Net
local K = {}
ns.Keys = K

K.COOLDOWN = 86400          -- one rotation a day
K.TTL = 30 * 86400 - 60     -- the net keeps a handover this long (its longest record life)
K.FREEZE_WHY = "signing key contested"
K.MODES = { rotate = true, revoke = true }

local function clock() return (N and N.Clock and N.Clock()) or (GetServerTime and GetServerTime()) or time() end
local function isHex(s, n) return type(s) == "string" and #s == n and not s:find("[^0-9a-f]") end
local function pins() ns.db.pins = ns.db.pins or {} return ns.db.pins end

function K.Text(name, old, new, t, mode)
  return table.concat({ "BILGEWATER-KEYROT", name, old, new, ("%.0f"):format(t), mode }, "|")
end
local function kind(old) return "keyrot:" .. old:sub(1, 16) end

---------------------------------------------------------------------------
-- Who hears a handover directly: anyone we have a seat, gold or a debt with
---------------------------------------------------------------------------
function K.Partners()
  local list, seen = {}, { [ns.Me()] = true }
  local function add(n) if type(n) == "string" and n ~= "" and not seen[n] and n ~= ns.PRACTICE_HOST then seen[n] = true list[#list + 1] = n end end
  local s = ns.db.session
  if s and not s.practice then add(s.partner) end
  local H = ns.db.house
  for name in pairs(H and not H.practice and H.accounts or {}) do add(name) end
  for host in pairs(ns.db.myClaims or {}) do add(host) end
  local b = ns.db.board
  for _, c in pairs(b and b.claims or {}) do
    if c.player == ns.Me() then add(c.host) elseif c.host == ns.Me() then add(c.player) end
  end
  for name in pairs(ns.db.hostStats or {}) do if not name:find("#", 1, true) then add(name) end end
  return list
end

---------------------------------------------------------------------------
-- Our side
---------------------------------------------------------------------------
local function myRec()
  ns.db.keys = ns.db.keys or {}
  local me = ns.Me()
  ns.db.keys[me] = ns.db.keys[me] or {}
  return ns.db.keys[me]
end

-- The last handover we signed: sent again on request (confirm) and at every login for a day.
local function lastHandover() local k = myRec() return k.handovers and k.handovers[#k.handovers] end

local function sendDirect(h, targets)
  local msg = table.concat({ "KR", ns.Me(), h.old, h.new, ("%.0f"):format(h.t), h.mode, h.sigOld, h.sigNew }, "|")
  for _, name in ipairs(targets) do N.Out(name, msg, true) end
  return #targets
end

-- Sign the handover with both keys, publish it, then switch to the new key.
function K.Handover()
  if not F.CanSign() then return end
  local k = myRec()
  local oldKey, oldPk = F.MyKey()
  local newKey, newPk = F.NextKey()
  if not newKey then return end
  local mode = K.MODES[k.nextMode] and k.nextMode or "rotate"
  local t = clock()
  local text = K.Text(ns.Me(), oldPk, newPk, t, mode)
  local h = { old = oldPk, new = newPk, t = t, mode = mode, sigOld = F.SignWith(oldKey, text), sigNew = F.SignWith(newKey, text) }
  -- the net record is signed by the key everyone holds now: the old one
  N.Publish(kind(oldPk), table.concat({ oldPk, newPk, ("%.0f"):format(t), mode, h.sigOld, h.sigNew }, "~"), K.TTL)
  F.PromoteNextKey()
  k.nextMode = nil
  k.lastRotated = t
  k.handovers = k.handovers or {}
  table.insert(k.handovers, h)
  while #k.handovers > 10 do table.remove(k.handovers, 1) end
  local n = sendDirect(h, K.Partners())
  ns.Log("SIGNING KEY %s: %s -> %s (handover signed by both keys, sent to %d players and Bilgewater Net)",
    mode == "revoke" and "REVOKED" or "ROTATED", oldPk, newPk, n)
  ns.Print("|cff40ff40Your new signing key is live.|r Your old key signed the handover; it's going to %d player%s you have a seat, gold or debts with, and across Bilgewater Net. Your balances, debts, disputes and cash-outs are unchanged.",
    n, n == 1 and "" or "s")
  if mode == "revoke" then
    ns.Print("Your old key is reported as leaked. What it signed still counts, so check the debt board: type |cffffd100/bilgewater deny|r to list records under your old keys and deny any you didn't sign.")
  end
  ns.Fire("KEYS_CHANGED", ns.Me())
  return h
end

-- At login: a key made by rotate-key that the saved file now holds goes live, and a
-- handover from the last day goes again to partners (some were offline last time).
function K.Resume()
  if not F.CanSign() then return end
  local key, _, saved = F.NextKey()
  if key and saved then return K.Handover() end
  local h = lastHandover()
  if h and clock() - h.t < K.COOLDOWN then sendDirect(h, K.Partners()) end
end

function K.Command(rest)
  rest = (rest or ""):lower()
  if not F.CanSign() then return ns.Print("Signing isn't loaded (a full client restart loads it).") end
  local k = myRec()
  local _, pk = F.MyKey()
  if rest == "confirm" then
    -- after a "contested" warning: show our real key to everyone we deal with, ourselves
    local h = lastHandover()
    local targets = K.Partners()
    for _, name in ipairs(targets) do N.Out(name, "KC|" .. pk, true) end
    if h then sendDirect(h, targets) end
    return ns.Print("Sent your signing key to %d player%s directly. A whisper from you is proof it's you, so it settles any contested handover.", #targets, #targets == 1 and "" or "s")
  end
  if rest == "cancel" then
    if not F.NextKey() then return ns.Print("No new key is waiting.") end
    F.DropNextKey()
    k.nextMode = nil
    return ns.Print("The waiting key is thrown away. You keep signing with your current key.")
  end
  if rest ~= "" and rest ~= "revoke" then
    return ns.Print("/bilgewater rotate-key - make a new signing key (once a day)  |  /bilgewater rotate-key revoke - your key may have leaked: replace it now  |  /bilgewater rotate-key confirm - resend your key  |  /bilgewater rotate-key cancel")
  end
  local mode = rest == "revoke" and "revoke" or "rotate"
  local key, nextPk, saved = F.NextKey()
  if key then
    if mode == "revoke" then k.nextMode = "revoke" end
    if saved then return K.Handover() end
    return ns.Print("A new key (%s...) is waiting. Type |cffffd100/reload|r so WoW saves it; it goes live as soon as you're back.", nextPk:sub(1, 12))
  end
  if mode == "rotate" and k.lastRotated and clock() - k.lastRotated < K.COOLDOWN then
    return ns.Print("You rotated your key less than a day ago. If you think it leaked, use |cffffd100/bilgewater rotate-key revoke|r.")
  end
  nextPk = F.MakeNextKey()
  k.nextMode = mode
  ns.Log("New signing key made (%s), waiting for a /reload to save it: %s", mode, nextPk)
  ns.Print("|cff40ff40New signing key made.|r Type |cffffd100/reload|r now so WoW saves it to disk; the handover goes out as soon as you're back. Until then you keep signing with your current key.")
  if mode == "revoke" then
    ns.Print("After the handover, check the debt board with /bilgewater deny: anything your old key signed still counts until you deny it. Don't share your SavedVariables file again: it holds the new key too.")
  end
end

---------------------------------------------------------------------------
-- Their side
---------------------------------------------------------------------------
local function freezeFor(name, on)
  local me = ns.Me()
  local s = ns.db.session
  local H = ns.db.house
  if on then
    if s and not s.practice and s.partner == name and ns.DisputeMark then ns.DisputeMark(name, me, K.FREEZE_WHY) end
    if H and H.accounts and H.accounts[name] and ns.DisputeMark then ns.DisputeMark(me, name, K.FREEZE_WHY) end
    return
  end
  -- only lift a freeze this put on: a dispute about the books stays until the books agree
  if s and s.partner == name and s.dispute and s.dispute.why == K.FREEZE_WHY and ns.DisputeClear then
    ns.DisputeClear(name, me, "their signing key is confirmed")
  end
  local a = H and H.accounts and H.accounts[name]
  if a and a.dispute and a.dispute.why == K.FREEZE_WHY and ns.DisputeClear then
    ns.DisputeClear(me, name, "their signing key is confirmed")
  end
end
K.Freeze = freezeFor

local function contest(name, p, old, why)
  local c = p.contested or { old = old, keys = {}, t = time() }
  p.contested = c
  for _, x in ipairs(p.rots and p.rots[old] or {}) do c.keys[x.new] = true end
  ns.Log("SIGNING KEY CONTESTED for %s: %s. Money with them is frozen until they show you their key themselves.", name, why)
  ns.Print("|cffff4040%s's signing key is contested|r (%s). Someone may have their old key. Deposits, spins and payouts with them are frozen until %s whispers you (being seated, or /bilgewater rotate-key confirm on their side).",
    ns.ShortName(name), why, ns.ShortName(name))
  freezeFor(name, true)
  ns.Fire("KEYS_CHANGED", name)
  return "contested"
end

-- The character showed us a key themselves (server-stamped): that one is theirs.
function K.Resolve(name, pk)
  local p = pins()[name]
  if not p or not p.contested then return end
  if p.pk ~= pk then
    p.changes = p.changes or {}
    table.insert(p.changes, { old = p.pk, new = pk, t = time() })
    p.pk = pk
  end
  local old = p.contested.old
  p.contested, p.relayed = nil, nil
  if p.rots and p.rots[old] then p.rots[old].owner = pk end
  ns.Log("Signing key for %s confirmed by %s directly: %s", name, name, pk)
  ns.Print("|cff40ff40%s confirmed their signing key|r themselves. The other handover is ignored.", ns.ShortName(name))
  freezeFor(name, false)
  ns.Fire("KEYS_CHANGED", name)
end

local function switch(p, old, new, t, mode, direct)
  p.changes = p.changes or {}
  local linked = false
  for _, c in ipairs(p.changes) do if c.old == old then linked = true end end
  -- never trimmed: an old key that fell off this list would stop verifying what it
  -- signed, so many quick revokes could push a countersigned payment out of reach (#44)
  if not linked then table.insert(p.changes, { old = old, new = new, t = time(), rot = mode }) end
  p.pk = new
  if direct then p.relayed = nil end
  p.unlinked = nil -- the old key signed for the new one
  p.lastRot, p.rotatedAt, p.lastMode = t, time(), mode
  p.revoked = nil -- (an older build kept revoke times here; they no longer mean anything)
end

-- A handover reached us (direct: the character whispered it themselves).
-- Returns "rotated", "known", "contested", "ignored" or nil (not valid).
-- A handover passed on by someone else: information only (#45). Kept as pending until
-- the character shows us the new key themselves (F.PinKey -> K.FromPending).
local MAX_PENDING = 4
local function pend(name, p, old, new, t, mode, sigOld, sigNew)
  if not p or not p.pk then return "ignored" end -- nothing to move from: they'll show us their key
  if p.pk == new or F.WasKey(name, new) then return "known" end
  if p.pk ~= old then
    if F.WasKey(name, old) then return "known" end -- an older rotation we're already past
    return "ignored" -- signed by a key we never had for them
  end
  p.pending = p.pending or {}
  if not p.pending[new] then
    local n = 0
    for _ in pairs(p.pending) do n = n + 1 end
    if n >= MAX_PENDING then return "ignored" end
    p.pending[new] = { old = old, t = t, mode = mode, sigOld = sigOld, sigNew = sigNew, seen = time() }
    ns.Log("Key change for %s passed on by another player (%s -> %s): pending until %s shows it to you themselves.", name, old, new, name)
    ns.Fire("KEYS_CHANGED", name)
  end
  if N and N.AskKey then N.AskKey(name) end
  return "pending"
end

-- The character showed us pk themselves: a pending handover to pk becomes first-hand.
function K.FromPending(name, pk)
  local p = pins()[name]
  local e = p and p.pending and p.pending[pk]
  if not e then return nil end
  return K.Receive(name, e.old, pk, e.t, e.mode, e.sigOld, e.sigNew, true)
end

-- direct: the WoW server stamped the character as the sender. Anything else only pends.
function K.Receive(name, old, new, t, mode, sigOld, sigNew, direct)
  t = tonumber(t)
  if not (F.ValidName(name) and isHex(old, 64) and isHex(new, 64) and old ~= new and t and K.MODES[mode]
    and isHex(sigOld, 128) and isHex(sigNew, 128)) then return nil end
  if t > clock() + 3600 then return nil end
  local text = K.Text(name, old, new, t, mode)
  if not F.VerifyHex(old, text, sigOld) or not F.VerifyHex(new, text, sigNew) then return nil end
  if name == ns.Me() then
    -- a handover of OUR key we didn't make: someone has our key
    local mine = false
    for _, h in ipairs(myRec().handovers or {}) do if h.old == old and h.new == new then mine = true end end
    if not mine then
      ns.Log("SOMEONE HAS YOUR SIGNING KEY: a handover from your key %s to %s that you never made.", old, new)
      ns.Print("|cffff4040Someone has your signing key|r and tried to move it to a key that isn't yours. Type |cffffd100/bilgewater rotate-key revoke|r, then /reload. Players you deal with will see it as contested until you show them your key.")
      if lastHandover() and lastHandover().old == old then K.Command("confirm") end
      return "alarm"
    end
    return "ignored"
  end
  local P = pins()
  local p = P[name]
  if not direct then return pend(name, p, old, new, t, mode, sigOld, sigNew) end
  if not p or not p.pk then
    F.PinKey(name, new)
    return "known"
  end
  -- first-hand from here on: whatever was pending is settled by the character's own word
  if p.pending then
    p.pending = nil
    ns.Fire("KEYS_CHANGED", name)
  end
  -- every distinct handover from this old key the character gave us themselves
  p.rots = p.rots or {}
  local list = p.rots[old] or {}
  p.rots[old] = list
  local entry
  for _, x in ipairs(list) do if x.new == new then entry = x end end
  if not entry then
    if #list >= 4 then return "ignored" end
    entry = { new = new, t = t, mode = mode }
    list[#list + 1] = entry
  end
  entry.direct = true
  if p.contested then K.Resolve(name, new) return "rotated" end
  if not list.owner then list.owner = new end
  if list.owner ~= new then
    -- the character themself whispered two different new keys from one old key: only
    -- someone with their account can do that, so nothing from them counts until they
    -- show one key again
    return contest(name, p, old, "they sent two different new keys signed by the same old key")
  end
  if p.pk == new then
    switch(p, old, new, t, mode, direct) -- already had it (they showed it to us first): link the two
    return "known"
  end
  if p.pk ~= old then
    if F.WasKey(name, old) then return "known" end -- an older rotation we're already past
    switch(p, p.pk, new, t, mode, true) -- from the character itself: their key now
    return "rotated"
  end
  switch(p, old, new, t, mode, true)
  ns.Log("Signing key for %s rotated (%s, signed by the old key): %s -> %s", name, mode, old, new)
  ns.Print("%s %s their signing key; the old key signed the handover. Their balances and debts are unchanged.",
    ns.ShortName(name), mode == "revoke" and "replaced a leaked" or "rotated")
  ns.Fire("KEYS_CHANGED", name)
  return "rotated"
end

-- A handover passed on over Bilgewater Net: checked against the old key it names.
local function fromNet(r, hops, sender)
  if r.kind:sub(1, 7) ~= "keyrot:" then return false end
  local old, new, t, mode, sigOld, sigNew = strsplit("~", r.body)
  if not isHex(old, 64) or r.kind ~= kind(old) then return true end
  if not N.Budget() then return true end
  -- the record itself is signed by the old key
  if not F.VerifyHex(old, table.concat({ "BILGEWATER-NET", r.origin, r.kind, ("%.0f"):format(r.seq), ("%.0f"):format(r.exp), r.body }, "|"), r.sig) then
    return true
  end
  local st = K.Receive(r.origin, old, new, t, mode, sigOld, sigNew, sender == r.origin)
  -- (a copy we already passed on is only re-read: the character whispering it makes it real)
  if st and st ~= "alarm" and r.origin ~= ns.Me() and not (N.Seen and N.Seen(r.id)) then N.Take(r, hops, sender, sender == r.origin) end
  return true
end

if N then
  N.special = fromNet
  -- handovers are applied by fromNet; this only marks the kind as one we pass on
  local mt = getmetatable(N.kinds) or {}
  local prev = mt.__index
  mt.__index = function(t, k)
    if type(k) == "string" and k:sub(1, 7) == "keyrot:" then return function() end end
    if type(prev) == "function" then return prev(t, k) elseif type(prev) == "table" then return prev[k] end
  end
  setmetatable(N.kinds, mt)
  -- "this is my key", from the character itself (the server stamps the sender): the same
  -- first-hand word as a key at sit-down, so it settles a contest
  ns.NetHandlers.KC = function(sender, pk)
    if sender == ns.Me() or not F.ValidName(sender) or not isHex(pk, 64) then return end
    local p = pins()[sender]
    if p and p.pk and (p.contested or p.pk == pk or (p.pending and p.pending[pk])) then F.PinKey(sender, pk, false) end
  end
  ns.NetHandlers.KR = function(sender, name, old, new, t, mode, sigOld, sigNew)
    if not N.Budget() then return end
    K.Receive(name, old, new, t, mode, sigOld, sigNew, sender == name)
  end
end

ns.On("LOGIN", function() C_Timer.After(1, K.Resume) end)
