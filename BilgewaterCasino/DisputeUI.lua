-- The dispute window (/bilgewater dispute <name>): both books side by side, where they
-- part, the correction that would close the gap, and the buttons that send it.
-- Corrections are offers: the house's offer still has to be accepted by the player's
-- addon (House.lua proposeSettle), and a player can only ask the house to make one.
local ADDON, ns = ...
local D = ns.Dispute

local W, H = 720, 560
local ROW_H = 16
local COLS = { { 10, 44 }, { 58, 280 }, { 342, 280 }, { 626, 70 } } -- x, width: #, house, player, difference
local STATUS_COLOR = { same = "|cff80ff80", samebody = "|cffffd040", differs = "|cffff6060", house = "|cffff9040",
  player = "|cffff9040", trimmed = "|cff909090" }

local win

local function fs(parent, size, flags, font)
  local t = parent:CreateFontString(nil, "OVERLAY")
  t:SetFont(font or "Fonts\\FRIZQT__.TTF", size or 11, flags or "")
  t:SetJustifyH("LEFT")
  return t
end

local function button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 110, 22)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function editBox(parent, w, hint)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  local l = fs(parent, 10)
  l:SetPoint("BOTTOMLEFT", e, "TOPLEFT", -4, 2)
  l:SetText("|cffcccccc" .. hint .. "|r")
  return e
end

local function rowLine(parent, i)
  local r = { cells = {} }
  for j, col in ipairs(COLS) do
    local t = fs(parent, 11, "", "Fonts\\ARIALN.TTF")
    t:SetPoint("TOPLEFT", col[1], -(i - 1) * ROW_H)
    t:SetWidth(col[2])
    t:SetWordWrap(false)
    r.cells[j] = t
  end
  return r
end

local function setRow(r, a, b, c, d)
  r.cells[1]:SetText(a or "") r.cells[2]:SetText(b or "") r.cells[3]:SetText(c or "") r.cells[4]:SetText(d or "")
  for _, t in ipairs(r.cells) do t:Show() end
end

-- The lines the list shows: differences in full, runs of matching entries folded.
function D.ListLines(rep, showAll, showLogs)
  local out = {}
  if showLogs then
    local mine = D.LogLines(rep.other)
    out[#out + 1] = { "", "|cffffd100Your log about " .. ns.ShortName(rep.other) .. "|r" }
    for _, l in ipairs(mine) do out[#out + 1] = { "", "|cffdddddd" .. l .. "|r", nil, nil, wide = true } end
    if #mine == 0 then out[#out + 1] = { "", "|cff909090(nothing)|r" } end
    out[#out + 1] = { "", "|cffffd100" .. ns.ShortName(rep.other) .. "'s log about you|r" }
    local theirs = rep.got and rep.got.lines or {}
    for _, l in ipairs(theirs) do out[#out + 1] = { "", "|cffdddddd" .. l .. "|r", nil, nil, wide = true } end
    if #theirs == 0 then out[#out + 1] = { "", "|cff909090(nothing yet)|r" } end
    -- signed mid-trade reports (TradeWatch.lua): one side's word, evidence for a proposal only
    local TW = ns.TradeWatch
    if TW and TW.Between then
      local ok, flags = pcall(TW.Between, rep.house, rep.player)
      out[#out + 1] = { "", "|cffffd100Trades where one addon went quiet (signed reports)|r" }
      if ok and type(flags) == "table" and #flags > 0 then
        for _, fl in ipairs(flags) do
          local okd, line = pcall(TW.Describe, fl)
          out[#out + 1] = { "", "|cffdddddd" .. tostring(okd and line or "?") .. "|r", nil, nil, wide = true }
        end
      else
        out[#out + 1] = { "", "|cff909090(none)|r" }
      end
    end
    return out
  end
  local cmp = rep.cmp
  if not cmp then return out end
  local run = 0
  local function flush()
    if run > 0 then out[#out + 1] = { "", ("|cff80ff80%d matching entr%s|r"):format(run, run == 1 and "y" or "ies") } run = 0 end
  end
  for _, row in ipairs(cmp.rows) do
    if not showAll and (row.status == "same" or row.status == "trimmed") then
      if row.status == "same" then run = run + 1 end
    else
      flush()
      local col = STATUS_COLOR[row.status] or ""
      local d = row.delta ~= 0 and ((row.delta > 0 and "+" or "-") .. ns.Money(math.abs(row.delta), true)) or ""
      out[#out + 1] = { col .. row.c .. "|r", row.h and (col .. D.Describe(row.h) .. "|r") or "|cff909090(missing)|r",
        row.p and (col .. D.Describe(row.p) .. "|r") or "|cff909090(missing)|r", col .. d .. "|r" }
    end
  end
  flush()
  return out
end

local function build()
  local f = CreateFrame("Frame", "BilgewaterCasinoDispute", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, H)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if not f.SetBackdrop and Mixin then Mixin(f, BackdropTemplateMixin) end
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 24, tile = true, tileSize = 32,
      insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
  end
  if UISpecialFrames then tinsert(UISpecialFrames, "BilgewaterCasinoDispute") end

  f.title = fs(f, 18, "OUTLINE", "Fonts\\MORPHEUS.TTF")
  f.title:SetPoint("TOP", 0, -14)
  f.title:SetJustifyH("CENTER")
  f.status = fs(f, 11)
  f.status:SetPoint("TOPLEFT", 18, -40)
  f.status:SetWidth(W - 36)
  f.freeze = fs(f, 11)
  f.freeze:SetPoint("TOPLEFT", 18, -72)
  f.freeze:SetWidth(W - 260)

  f.switch = button(f, "Other book", 100, function() ns.OpenDispute(f.other, D.Opp(f.mySide)) end)
  f.switch:SetPoint("TOPRIGHT", -16, -66)
  f.mark = button(f, "Mark disputed", 110, function()
    if ns.DisputeMark then ns.DisputeMark(f.house, f.player, "marked from the dispute window") end
    f.Refresh()
  end)
  f.mark:SetPoint("RIGHT", f.switch, "LEFT", -6, 0)

  -- column headers
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 14, -96)
  head:SetSize(W - 50, ROW_H)
  f.head = rowLine(head, 1)

  local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 14, -114)
  sf:SetSize(W - 50, 170)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(W - 50, 170)
  sf:SetScrollChild(child)
  f.list, f.rows = child, {}

  f.summary = fs(f, 11)
  f.summary:SetPoint("TOPLEFT", 18, -292)
  f.summary:SetWidth(W - 36)
  f.summary:SetJustifyV("TOP")

  f.settle = fs(f, 11)
  f.settle:SetPoint("TOPLEFT", 18, -470)
  f.settle:SetWidth(W - 36)

  -- the correction
  f.amount = editBox(f, 110, "Amount (1g 20s 5c)")
  f.amount:SetPoint("BOTTOMLEFT", 24, 46)
  f.reason = editBox(f, 210, "Reason (they see it)")
  f.reason:SetPoint("LEFT", f.amount, "RIGHT", 14, 0)
  local function amount() return D.ParseMoney(f.amount:GetText()) end
  local function reason() return f.reason:GetText() end
  f.credit = button(f, "Credit", 120, function()
    local a = amount()
    if not a then return ns.Print("Amount: like 1g 20s 5c, or a plain number of gold.") end
    if f.mySide == "H" then D.Offer(f.player, a, reason()) else D.Ask(f.house, a, reason()) end
    f.Refresh()
  end)
  f.credit:SetPoint("LEFT", f.reason, "RIGHT", 10, 0)
  f.debit = button(f, "Debit", 120, function()
    local a = amount()
    if not a then return ns.Print("Amount: like 1g 20s 5c, or a plain number of gold.") end
    if f.mySide == "H" then D.Offer(f.player, -a, reason()) else D.Ask(f.house, -a, reason()) end
    f.Refresh()
  end)
  f.debit:SetPoint("LEFT", f.credit, "RIGHT", 6, 0)
  f.use = button(f, "Use suggestion", 120, function()
    local s = f.rep and f.rep.cmp and f.rep.cmp.suggest
    if not s then return end
    f.amount:SetText(ns.Money(math.abs(s), true))
    f.reason:SetText(("books part at entry %d"):format(f.rep.cmp.firstDiff or 0))
    ns.Print("Filled in %s: press %s.", ns.Money(math.abs(s), true), s > 0 and f.credit:GetText() or f.debit:GetText())
  end)
  f.use:SetPoint("BOTTOMLEFT", 18, 14)
  f.refresh = button(f, "Fetch again", 100, function() D.Request(f.other, f.mySide) f.Refresh() end)
  f.refresh:SetPoint("LEFT", f.use, "RIGHT", 6, 0)
  f.logs = button(f, "Logs", 80, function() f.showLogs = not f.showLogs f.Refresh() end)
  f.logs:SetPoint("LEFT", f.refresh, "RIGHT", 6, 0)
  f.all = button(f, "Show all", 90, function() f.showAll = not f.showAll f.Refresh() end)
  f.all:SetPoint("LEFT", f.logs, "RIGHT", 6, 0)
  f.accept = button(f, "Accept offer", 100, function() ns.SettleAnswer(f.house, true) f.Refresh() end)
  f.accept:SetPoint("LEFT", f.all, "RIGHT", 6, 0)
  f.reject = button(f, "Reject", 70, function() ns.SettleAnswer(f.house, false) f.Refresh() end)
  f.reject:SetPoint("LEFT", f.accept, "RIGHT", 6, 0)
  local close = button(f, "Close", 70, function() f:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -16, 14)

  function f.Refresh()
    if not f:IsShown() then return end
    local rep = D.Report(f.other, f.mySide)
    f.rep, f.house, f.player = rep, rep.house, rep.player
    local hs, ps = ns.ShortName(rep.house), ns.ShortName(rep.player)
    local iAmHouse = f.mySide == "H"
    f.title:SetText(("|cffffd100Books with %s|r"):format(ns.ShortName(f.other)))
    -- where their copy stands
    local got = rep.got
    local theirs
    if not got then theirs = "|cffffd040waiting for their book (their addon must be online and v0.18.9 or later)|r"
    elseif got.none then theirs = "|cffff8040they have no book with you: " .. got.none .. "|r"
    else
      local checks = {}
      checks[#checks + 1] = got.sigOk and "|cff80ff80signed|r" or (got.signed and "|cffff4040signature doesn't check out|r" or "|cffffd040unsigned|r")
      checks[#checks + 1] = (#(got.breaks or {}) == 0) and "|cff80ff80chain intact|r" or ("|cffff4040chain broken at entry " .. got.breaks[1] .. "|r")
      if not got.complete then checks[#checks + 1] = "|cffffd040some entries missing in transit|r" end
      theirs = ("%d entries, got %s ago: %s"):format(#got.entries, ns.Board and ns.Board.Ago and ns.Board.Ago(time() - got.t) or "", table.concat(checks, ", "))
    end
    local mine = rep.mine
    f.status:SetText(("You are %s. Your book: %s, balance %s.\nTheir book: %s"):format(
      iAmHouse and ("the house; " .. ps .. " plays here") or ("playing at " .. hs .. "'s house"),
      mine and (#(mine.entries or {}) .. " entries") or "none", mine and ns.Money(mine.bal) or "?", theirs))
    -- the freeze (owned by the money code)
    if ns.DisputeOpen then
      f.freeze:SetText(rep.frozen and ("|cffff4040Disputed: no deposits, spins or payouts between %s and %s until it's settled.|r"):format(hs, ps)
        or "|cff80ff80Not disputed.|r")
      f.mark:SetShown(not rep.frozen and ns.DisputeMark ~= nil)
    else
      f.freeze:SetText("")
      f.mark:Hide()
    end
    f.switch:SetShown(#D.Sides(f.other) > 1)
    -- the list
    setRow(f.head, "|cffffd100#|r", "|cffffd100" .. hs .. "'s book (house)|r", "|cffffd100" .. ps .. "'s book (player)|r", "|cffffd100diff|r")
    local lines = D.ListLines(rep, f.showAll, f.showLogs)
    for i, l in ipairs(lines) do
      f.rows[i] = f.rows[i] or rowLine(f.list, i)
      local r = f.rows[i]
      setRow(r, l[1], l[2], l[3], l[4])
      r.cells[2]:SetWidth(l.wide and (W - 120) or COLS[2][2])
    end
    for i = #lines + 1, #f.rows do for _, t in ipairs(f.rows[i].cells) do t:Hide() end end
    f.list:SetHeight(math.max(170, #lines * ROW_H))
    f.logs:SetText(f.showLogs and "Entries" or "Logs")
    f.all:SetText(f.showAll and "Differences" or "Show all")
    -- what it means: the automatic check first, then the line-by-line reading
    local auto = rep.mine and D.AutoFor(f.other, f.mySide)
    local alines = {}
    if auto and auto.why then alines[1] = "|cff909090Automatic check: " .. auto.why .. ".|r"
    elseif auto then
      if #auto.items > 0 then
        alines[#alines + 1] = ("|cff80ff80Automatic check: %d trade%s to fix, %s%s. %s|r"):format(#auto.items, #auto.items == 1 and "" or "s",
          auto.delta > 0 and "+" or "-", ns.Money(math.abs(auto.delta), true),
          iAmHouse and "Offered to them automatically." or "Accepted automatically when the house offers it.")
        for _, it in ipairs(auto.items) do alines[#alines + 1] = "|cff80ff80  " .. it.what .. "|r" end
      end
      if #auto.manual > 0 then
        alines[#alines + 1] = "|cffffd040Needs a manual proposal:|r"
        for _, it in ipairs(auto.manual) do alines[#alines + 1] = "|cffffd040  " .. it.what .. "|r" end
      end
      if #auto.items == 0 and #auto.manual == 0 then alines[1] = "|cff80ff80Automatic check: every table trade both addons saw is booked right.|r" end
    end
    local all = {}
    for _, l in ipairs(alines) do all[#all + 1] = l end
    for _, l in ipairs(rep.lines or {}) do all[#all + 1] = l end
    f.summary:SetText(table.concat(all, "\n"))
    f.use:SetShown(rep.cmp and rep.cmp.suggest ~= nil)
    -- corrections in flight
    local st
    if iAmHouse then
      local H = ns.db.house
      local a = H and H.accounts and H.accounts[rep.player]
      st = a and a.settle
    else
      local c = ns.db.myClaims and ns.db.myClaims[rep.house]
      st = c and c.settle
    end
    local ask = iAmHouse and D.db().asks[rep.player]
    local parts = {}
    if st then
      local word = ({ offered = "waiting for " .. ps .. " to accept", accepting = "accepted, booking", accepted = "accepted, waiting for the house to book it",
        booked = "booked, waiting for " .. ps .. "'s addon to acknowledge", complete = "done: both addons confirmed it",
        disputed = "REJECTED: still disputed" })[st.state] or st.state
      parts[#parts + 1] = ("Correction %s (%s): %s."):format(ns.SettleText(st), st.reason or "", word)
    end
    if ask then parts[#parts + 1] = ("|cffffd100%s asks you for %s (%s).|r"):format(ps, ns.SettleText(ask), ask.reason or "") end
    f.settle:SetText(table.concat(parts, "  "))
    local offered = not iAmHouse and st and st.state == "offered"
    f.accept:SetShown(offered and true or false)
    f.reject:SetShown(offered and true or false)
    -- the correction buttons
    if iAmHouse then
      f.credit:SetText("Offer: credit " .. ps) f.debit:SetText("Offer: debit " .. ps)
    else
      f.credit:SetText("Ask: credit me") f.debit:SetText("Ask: debit me")
    end
    if ask and f.amount:GetText() == "" then
      f.amount:SetText(ns.Money(math.abs(ask.delta), true))
      f.reason:SetText(ask.reason or "")
    end
  end
  f:SetScript("OnShow", function() f.Refresh() end)
  f:Hide()
  return f
end

function ns.ShowDisputeWindow(other, mySide)
  win = win or build()
  if win.other ~= other or win.mySide ~= mySide then
    win.amount:SetText("") win.reason:SetText("")
    win.showLogs, win.showAll = nil, nil
  end
  win.other, win.mySide = other, mySide
  if win:IsShown() then win.Refresh() else win:Show() end
  return win
end
ns.DisputeWindow = function() return win end

local function refresh() if win and win:IsShown() then win.Refresh() end end
for _, e in ipairs({ "DISPUTE_LOG", "SESSION_CHANGED", "BOARD_CHANGED", "HOUSE_CHANGED", "DISPUTE_CHANGED" }) do ns.On(e, refresh) end
