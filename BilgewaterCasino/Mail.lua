-- Deposits and payouts by mail, for when host and player aren't standing
-- together. Both still need a mailbox:
--   * SendMail is restricted, so every mail is sent from a button click.
--   * Collecting gold (TakeInboxMoney) isn't, so the house can sweep deposit
--     mails automatically when its mailbox opens.
--   * Gold in mail between different accounts takes up to an hour to arrive.
--
-- Agreed transfers (v0.18.7, owner 2026-12-08), as for trades (Session.lua):
--   * A mail payout goes out only if the player asked for it by mail (CASH ... mail, the
--     amount or more) or their client accepted the house's offer (TRI|mpay -> TRA|mpay).
--     MAIL on an unasked account sends the offer first; once it's accepted, MAIL sends.
--   * A mail deposit is announced (MAIL|amount) and offered (TRI|mdep). The house books it
--     when the coins land in its bags: by the "Bilgewater deposit" subject, or, if the subject
--     was changed, by sender and an amount the player said they mailed.
--   * Collection is noticed however it happens: the addon's COLLECT button, the normal
--     mail window's Take money, Open All, or another mail addon. The inbox is compared
--     before and after, and a deposit counts once its gold is in our bags.
--   * Other gold mail from a player at our house (or from our host) is flagged,
--     "not booked, check it", never counted silently.
local ADDON, ns = ...
local min = math.min

ns.MAIL_DEPOSIT = "Bilgewater deposit"
ns.MAIL_PAYOUT = "Bilgewater payout"
ns.MAIL_NOTE = "Sent by Bilgewater Casino. Please don't change this mail: the addon counts it by its subject, sender and amount."

local op        -- the mail we're sending right now
local offers = {} -- mail payouts we offered: offers[name] = { amount, t, acked }

function ns.MailOpen() return ns.mailOpen and true or false end

local function sendGold(kind, to, copper, subject, body)
  if not ns.mailOpen then return false, "Open a mailbox first." end
  if op then return false, "Still sending the last mail." end
  if not copper or copper <= 0 or copper ~= math.floor(copper) then return false, "Enter an amount." end
  if GetMoney() < copper + 30 then return false, "You don't have that much gold (plus 30c postage)." end
  if ClearSendMail then ClearSendMail() end -- never send along anything left in the form
  SetSendMailMoney(copper)
  op = { kind = kind, to = to, amount = copper, subject = subject }
  SendMail(ns.WhisperTarget(to), subject, body)
  return true
end

-- Player: mail gold to the host you're seated with.
local OFF = "Table gold doesn't move by mail any more (it can't be checked from both sides). Deposit and cash out by TRADE."
ns.MAIL_OFF_TEXT = OFF

function ns.MailDeposit(copper)
  if not ns.TABLE_MAIL then return ns.Print(OFF) end
  local s = ns.db.session
  if not s or s.practice then return ns.Print("Sit at a house first.") end
  -- tell the house it's coming before it's sent: its client books it when the gold lands
  ns.Send(s.partner, "TRI", "mdep", copper or 0)
  local ok, err = sendGold("deposit", s.partner, copper, ns.MAIL_DEPOSIT, "Deposit for Bilgewater Casino. Credited when the house collects it.\n" .. ns.MAIL_NOTE)
  if not ok then return ns.Print(err) end
end

-- House: mail a player their balance (or part of it), once they've agreed to it.
function ns.MailPayout(name, copper)
  if not ns.TABLE_MAIL then return ns.Print(OFF) end
  local a = ns.db.house.accounts[name]
  if not a then return ns.Print("No account for %s.", tostring(name)) end
  copper = min(copper or a.balance, a.balance)
  if copper <= 0 then return ns.Print("You don't owe %s anything.", ns.ShortName(name)) end
  local cr = a.cashRequest
  local asked = cr and cr.mode == "mail" and (cr.amount or 0) >= copper
  local off = ns.FreshAgreement and ns.FreshAgreement(offers[name])
  local accepted = off and off.acked and off.amount == copper
  if not (asked or accepted) then
    if off and off.amount == copper then
      return ns.Print("Waiting for %s to accept the %s mail payout. They need to be online with the addon; or they can ask for it with CASH OUT BY MAIL.",
        ns.ShortName(name), ns.Money(copper))
    end
    offers[name] = { amount = copper, t = GetTime() }
    ns.Send(name, "TRI", "mpay", copper)
    ns.Print("Offered %s a %s mail payout. It's sent once their addon accepts (they need to be online).", ns.ShortName(name), ns.Money(copper))
    ns.Fire("HOUSE_CHANGED")
    return
  end
  local ok, err = sendGold("payout", name, copper, ns.MAIL_PAYOUT, "Your winnings from Bilgewater Casino. Thanks for playing!\n" .. ns.MAIL_NOTE)
  if not ok then return ns.Print(err) end
end

-- The player's client accepted our mail payout offer: one more click sends it
-- (sending mail needs a click; the popup's button is one).
function ns.MailOfferAccepted(name, amount)
  local off = ns.FreshAgreement and ns.FreshAgreement(offers[name])
  if not off or off.amount ~= amount then return end
  off.acked = true
  ns.Print("%s accepted a %s mail payout. Click MAIL again (at a mailbox) to send it.", ns.ShortName(name), ns.Money(amount))
  local data = { name = name, amount = amount }
  local d = StaticPopup_Show and StaticPopup_Show("BILGEWATERCASINO_MAIL_PAYOUT", ns.ShortName(name), ns.Money(amount), data)
  if d then d.data = data end
  ns.Fire("HOUSE_CHANGED")
end
ns.MailOffers = offers

if StaticPopupDialogs then
  StaticPopupDialogs["BILGEWATERCASINO_MAIL_PAYOUT"] = {
    text = "%s accepted a mail payout of %s.\n\nSend it now? (You need to be at a mailbox.)",
    button1 = "Send", button2 = "Later",
    OnAccept = function(_, data) if data then ns.MailPayout(data.name, data.amount) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
  }
end

local function sent()
  local o = op
  op = nil
  if not o then return end
  if o.kind == "deposit" then
    local s = ns.db.session
    if s and s.partner == o.to then
      s.mailSent = s.mailSent or {}
      s.mailSent[#s.mailSent + 1] = { amount = o.amount, t = time() }
      ns.Send(s.partner, "MAIL", o.amount)
    end
    ns.Log("Mailed a %s deposit to %s.", ns.Money(o.amount, true), o.to)
    ns.Print("Mailed %s to %s. It's credited when the house collects it (gold mail can take up to an hour).",
      ns.Money(o.amount), ns.ShortName(o.to))
    ns.Fire("SESSION_CHANGED")
  elseif o.kind == "payout" then
    offers[o.to] = nil
    ns.HouseMailPaid(o.to, o.amount)
  end
end

---------------------------------------------------------------------------
-- Reading the inbox
---------------------------------------------------------------------------

-- Gold mails in the inbox: { index, sender, subject, money }
local function goldMails()
  local list = {}
  if not ns.mailOpen or not GetInboxNumItems then return list end
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money, cod = GetInboxHeaderInfo(i)
    if (money or 0) > 0 and (cod or 0) == 0 and sender then
      list[#list + 1] = { index = i, sender = ns.FullName(sender), subject = subject or "", money = money }
    end
  end
  return list
end

-- Is this gold mail a deposit at our house? Tagged, or from a player who told us they
-- mailed this much (the subject was changed on the way).
local function isDeposit(m)
  if not ns.TABLE_MAIL then return false end
  if m.subject == ns.MAIL_DEPOSIT then return true, "tagged" end
  local a = ns.db.house.accounts[m.sender]
  if a and (a.mailExpected or 0) >= m.money then return true, "untagged" end
  return false
end

-- Deposit mails waiting in the inbox: { index, sender, money }
function ns.MailDeposits()
  local list = {}
  for _, m in ipairs(goldMails()) do
    if isDeposit(m) then list[#list + 1] = m end
  end
  return list
end

-- Our host (or a host holding our gold).
local function isMyHost(name)
  local s = ns.db.session
  if s and not s.practice and s.partner == name then return true end
  return ns.Board and ns.Board.Holds and (ns.Board.Holds(name) or 0) > 0 or false
end

-- Gold mail that touches a table but that the addon won't book: say so once per mailbox visit.
local flagged = {}
local function flag(m, why)
  local key = m.sender .. "|" .. m.subject .. "|" .. m.money
  if flagged[key] then return end
  flagged[key] = true
  ns.Log("MAIL NOT BOOKED: %s from %s (subject %q): %s.", ns.Money(m.money, true), m.sender, m.subject, why)
  ns.Print("|cffff8040Gold mail from %s (%s) isn't booked at the table:|r %s. Check it.", ns.ShortName(m.sender), ns.Money(m.money), why)
  ns.Fire("MAIL_UNBOOKED", m.sender, m.money, why)
end

-- Look over the inbox: flag what won't be counted, and note payouts that arrived.
local function scanInbox()
  local H = ns.db.house
  -- cash on delivery from someone at a table: never part of a deposit or payout
  for i = 1, (ns.mailOpen and GetInboxNumItems and GetInboxNumItems() or 0) do
    local _, _, sender, subject, _, cod = GetInboxHeaderInfo(i)
    sender = sender and ns.FullName(sender)
    if (cod or 0) > 0 and sender and (H.accounts[sender] or isMyHost(sender)) then
      flag({ sender = sender, subject = subject or "", money = cod }, "it asks you to PAY " .. ns.Money(cod) .. " cash on delivery. Table gold never moves by COD: don't accept it for the table")
    end
  end
  for _, m in ipairs(goldMails()) do
    local acct = H.accounts[m.sender]
    if m.subject == ns.MAIL_PAYOUT and acct then
      flag(m, ("a payout mail you sent came back (returned or expired). Your books still have it as paid: propose putting it back on their balance with /bilgewater house received %s %d (they accept it), then pay them by trade"):format(ns.ShortName(m.sender), m.money))
    elseif m.subject == ns.MAIL_DEPOSIT and isMyHost(m.sender) then
      -- our own deposit came back from the house unopened
      flag(m, "your deposit came back (returned or expired). It was never credited")
      local s = ns.db.session
      if s and s.partner == m.sender and s.mailSent then
        for i, ms in ipairs(s.mailSent) do if ms.amount == m.money then table.remove(s.mailSent, i) break end end
      end
    elseif acct and m.subject == ns.MAIL_DEPOSIT and not ns.TABLE_MAIL then
      flag(m, ("table gold doesn't move by mail any more, so it won't be booked. RETURN it to them (the mail's Return button), or if you keep it, propose booking it with /bilgewater house received %s %d (they accept it)"):format(ns.ShortName(m.sender), m.money))
    elseif acct and not isDeposit(m) then
      flag(m, ("it isn't tagged as a deposit and doesn't match one they said they mailed (was the subject changed?). If it's for the table, collect it and propose booking it: /bilgewater house received %s %d (they accept it)"):format(ns.ShortName(m.sender), m.money))
    elseif isMyHost(m.sender) and m.subject ~= ns.MAIL_PAYOUT then
      flag(m, "it isn't tagged as a payout (was the subject changed?). Your balance there follows the host's signed ledger")
    end
  end
end

-- Player: a payout mail from a host in our inbox means it arrived (Board.lua shows
-- it as "mailed, awaiting receipt" until then). Gold mail lasts 30 days, so the
-- days left tell us roughly when it was sent.
function ns.ScanPayoutMail()
  if not ns.mailOpen or not GetInboxNumItems or not ns.Board then return end
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money, _, daysLeft = GetInboxHeaderInfo(i)
    sender = sender and ns.FullName(sender)
    -- by subject, or by any gold from that host (the subject is editable by nobody but a
    -- sender who mails by hand, so a changed one still counts as arriving)
    if sender and (subject == ns.MAIL_PAYOUT or ((money or 0) > 0 and isMyHost(sender))) then
      local sentAt = tonumber(daysLeft) and (ns.Board.Now() - math.max(0, 30 - daysLeft) * 86400) or nil
      ns.Board.MailArrived(sender, sentAt)
    end
  end
end

---------------------------------------------------------------------------
-- Collecting: whatever takes the gold (our button, the mail window, Open All,
-- another addon), the inbox before and after says which mail it was, and our
-- bags say it landed.
---------------------------------------------------------------------------

local snap      -- { money = GetMoney(), mails = goldMails() } as of the last look
local missing = {} -- gold mails gone from the inbox whose gold hasn't shown up yet

local function key(m) return m.sender .. "|" .. m.subject .. "|" .. m.money end

local function taken(m)
  local H = ns.db.house
  local dep, how = isDeposit(m)
  if dep then
    if how == "untagged" then
      ns.Log("Mail deposit from %s had its subject changed (%q); matched by sender and amount.", m.sender, m.subject)
    end
    ns.HouseMailDeposit(m.sender, m.money)
  elseif H.accounts[m.sender] or (m.subject == ns.MAIL_DEPOSIT) then
    ns.Log("Took %s from a mail by %s (%q): not booked.", ns.Money(m.money, true), m.sender, m.subject)
  end
end

-- Compare the inbox with the last look; book what left it with its gold in our bags.
local function review()
  if not ns.mailOpen then return end
  local now = goldMails()
  local money = GetMoney()
  if not snap then snap = { money = money, mails = now } return end
  local left = {}
  for _, m in ipairs(now) do local k = key(m) left[k] = (left[k] or 0) + 1 end
  for _, m in ipairs(snap.mails) do
    local k = key(m)
    if (left[k] or 0) > 0 then left[k] = left[k] - 1
    else missing[#missing + 1] = { m = m, t = GetTime() } end
  end
  local gain = money - snap.money
  local keep = {}
  for _, x in ipairs(missing) do
    if gain >= x.m.money and gain > 0 then
      gain = gain - x.m.money
      taken(x.m)
    elseif GetTime() - x.t < 10 then
      keep[#keep + 1] = x -- the gold may land a moment after the mail goes
    elseif x.m.subject == ns.MAIL_DEPOSIT or ns.db.house.accounts[x.m.sender] then
      ns.Log("A gold mail from %s (%s, %q) left the inbox without its gold reaching your bags (returned?). Not booked.",
        x.m.sender, ns.Money(x.m.money, true), x.m.subject)
    end
  end
  missing = keep
  snap = { money = GetMoney(), mails = now }
end
ns.MailReview = review

-- Ask for the next deposit's gold; review() books it once it lands.
local busyUntil = 0
function ns.CollectNextDeposit()
  if not ns.mailOpen or GetTime() < busyUntil then return false end
  local d = ns.MailDeposits()[1]
  if not d then ns.Fire("HOUSE_CHANGED") return false end
  if not snap then review() end
  busyUntil = GetTime() + 1.5
  TakeInboxMoney(d.index)
  return true
end

ns.On("MONEY_CHANGED", function()
  if not ns.mailOpen then return end
  review()
  if ns.db.house.autoCollect then C_Timer.After(0.6, function()
    if ns.mailOpen and ns.db.house.autoCollect and #missing == 0 then busyUntil = 0 ns.CollectNextDeposit() end
  end) end
end)

local frame = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
  frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event)
  if event == "MAIL_SHOW" then
    ns.mailOpen, snap, missing, flagged = true, nil, {}, {}
    if CheckInbox then CheckInbox() end
    ns.Fire("MAIL_CHANGED")
    -- the inbox may already be loaded, in which case no update event follows
    C_Timer.After(1, function()
      if not ns.mailOpen then return end
      review()
      scanInbox()
      if ns.db.house.autoCollect then ns.CollectNextDeposit() end
      ns.ScanPayoutMail()
    end)
  elseif event == "MAIL_CLOSED" then
    if ns.mailOpen then review() end
    ns.mailOpen, op, snap, missing = false, nil, nil, {}
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_INBOX_UPDATE" then
    review()
    scanInbox()
    if ns.mailOpen and ns.db.house.autoCollect and #ns.MailDeposits() > 0 then
      C_Timer.After(0.3, function() if ns.db.house.autoCollect then ns.CollectNextDeposit() end end)
    end
    ns.ScanPayoutMail()
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_SEND_SUCCESS" then
    sent()
    review()
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_FAILED" then
    if op then ns.Print("The mail to %s didn't send. Nothing was charged.", ns.ShortName(op.to)) end
    op = nil
    ns.Fire("MAIL_CHANGED")
  end
end)
