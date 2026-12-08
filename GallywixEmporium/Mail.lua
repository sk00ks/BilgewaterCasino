-- Deposits and payouts by mail, for when host and player aren't standing
-- together. Both still need a mailbox:
--   * SendMail is restricted, so every mail is sent from a button click.
--   * Collecting gold (TakeInboxMoney) isn't, so the house can sweep deposit
--     mails automatically when its mailbox opens.
--   * Gold in mail between different accounts takes up to an hour to arrive.
-- Deposits are recognised only by their exact subject line, so other gold in the
-- host's mailbox is never touched; and a deposit is credited only after the
-- coins have actually landed in the host's bags.
local ADDON, ns = ...
local min = math.min

ns.MAIL_DEPOSIT = "Gallywix deposit"
ns.MAIL_PAYOUT = "Gallywix payout"

local op        -- the mail we're sending right now
local collecting -- the deposit we're taking right now

function ns.MailOpen() return ns.mailOpen and true or false end

local function sendGold(kind, to, copper, subject, body)
  if not ns.mailOpen then return false, "Open a mailbox first." end
  if op then return false, "Still sending the last mail." end
  if copper <= 0 then return false, "Enter an amount." end
  if GetMoney() < copper + 30 then return false, "You don't have that much gold (plus 30c postage)." end
  if ClearSendMail then ClearSendMail() end -- never send along anything left in the form
  SetSendMailMoney(copper)
  op = { kind = kind, to = to, amount = copper, subject = subject }
  SendMail(ns.WhisperTarget(to), subject, body)
  return true
end

-- Player: mail gold to the host you're seated with.
function ns.MailDeposit(copper)
  local s = ns.db.session
  if not s or s.practice then return ns.Print("Sit at a house first.") end
  local ok, err = sendGold("deposit", s.partner, copper, ns.MAIL_DEPOSIT, "Deposit for Gallywix's slots. Credited when the house collects it.")
  if not ok then return ns.Print(err) end
end

-- House: mail a player their balance (or part of it).
function ns.MailPayout(name, copper)
  local a = ns.db.house.accounts[name]
  if not a then return ns.Print("No account for %s.", tostring(name)) end
  copper = min(copper or a.balance, a.balance)
  if copper <= 0 then return ns.Print("You don't owe %s anything.", ns.ShortName(name)) end
  local ok, err = sendGold("payout", name, copper, ns.MAIL_PAYOUT, "Your winnings from Gallywix's slots. Thanks for playing!")
  if not ok then return ns.Print(err) end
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
    ns.HouseMailPaid(o.to, o.amount)
  end
end

---------------------------------------------------------------------------
-- House: collecting deposits
---------------------------------------------------------------------------

-- Deposit mails waiting in the inbox: { index, sender, money }
function ns.MailDeposits()
  local list = {}
  if not ns.mailOpen or not GetInboxNumItems then return list end
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money, cod = GetInboxHeaderInfo(i)
    if subject == ns.MAIL_DEPOSIT and (money or 0) > 0 and (cod or 0) == 0 and sender then
      list[#list + 1] = { index = i, sender = ns.FullName(sender), money = money }
    end
  end
  return list
end

function ns.CollectNextDeposit()
  if collecting or not ns.mailOpen then return false end
  local d = ns.MailDeposits()[1]
  if not d then ns.Fire("HOUSE_CHANGED") return false end
  collecting = { sender = d.sender, money = d.money, before = GetMoney() }
  TakeInboxMoney(d.index)
  -- if the coins never land (inbox busy), let the next scan try again
  local mine = collecting
  C_Timer.After(5, function() if collecting == mine then collecting = nil end end)
  return true
end

ns.On("MONEY_CHANGED", function()
  local c = collecting
  if not c then return end
  if GetMoney() - c.before >= c.money then
    collecting = nil
    ns.HouseMailDeposit(c.sender, c.money)
    if ns.db.house.autoCollect then C_Timer.After(0.6, ns.CollectNextDeposit) end
  end
end)

-- Player: a payout mail from a host in our inbox means it arrived (Board.lua shows
-- it as "mailed, awaiting receipt" until then). Gold mail lasts 30 days, so the
-- days left tell us roughly when it was sent.
function ns.ScanPayoutMail()
  if not ns.mailOpen or not GetInboxNumItems or not ns.Board then return end
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, _, _, daysLeft = GetInboxHeaderInfo(i)
    if subject == ns.MAIL_PAYOUT and sender then
      local sentAt = tonumber(daysLeft) and (time() - math.max(0, 30 - daysLeft) * 86400) or nil
      ns.Board.MailArrived(ns.FullName(sender), sentAt)
    end
  end
end

local frame = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED" }) do
  frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event)
  if event == "MAIL_SHOW" then
    ns.mailOpen = true
    if CheckInbox then CheckInbox() end
    ns.Fire("MAIL_CHANGED")
    -- the inbox may already be loaded, in which case no update event follows
    C_Timer.After(1, function()
      if ns.mailOpen and ns.db.house.autoCollect and not collecting then ns.CollectNextDeposit() end
      ns.ScanPayoutMail()
    end)
  elseif event == "MAIL_CLOSED" then
    ns.mailOpen, op, collecting = false, nil, nil
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_INBOX_UPDATE" then
    if ns.mailOpen and ns.db.house.autoCollect and not collecting and #ns.MailDeposits() > 0 then
      C_Timer.After(0.3, ns.CollectNextDeposit)
    end
    ns.ScanPayoutMail()
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_SEND_SUCCESS" then
    sent()
    ns.Fire("MAIL_CHANGED")
  elseif event == "MAIL_FAILED" then
    if op then ns.Print("The mail to %s didn't send. Nothing was charged.", ns.ShortName(op.to)) end
    op = nil
    ns.Fire("MAIL_CHANGED")
  end
end)
