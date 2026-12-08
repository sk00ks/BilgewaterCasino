-- Bug reports: /bilgewater bug [what happened] opens a box with everything the owner
-- needs (build, client, table, recent spins, the addon's own Lua errors), ready
-- to copy. Nothing is sent anywhere: the player pastes it where they like.
local ADDON, ns = ...

-- Every game's math is loaded by now and nothing has spun: take the fingerprint.
ns.BuildPrint()

---------------------------------------------------------------------------
-- Our own Lua errors (others pass straight through)
---------------------------------------------------------------------------

ns.errors = {}
local MAX_ERRORS = 15
if seterrorhandler and geterrorhandler then
  local prev = geterrorhandler()
  seterrorhandler(function(msg, ...)
    if type(msg) == "string" and msg:find(ADDON, 1, true) then
      local e = ns.errors
      local stamp = date and date("%H:%M:%S") or "?"
      local last = e[#e]
      if last and last.msg == msg then
        last.count = last.count + 1
      else
        if #e >= MAX_ERRORS then table.remove(e, 1) end
        e[#e + 1] = { at = stamp, msg = msg, count = 1, stack = debugstack and debugstack(3, 6, 0) or nil }
      end
    end
    if prev then return prev(msg, ...) end
  end)
end

---------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------

local function clean(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/")) end

function ns.BugReport(note)
  local L = {}
  local function add(fmt, ...) L[#L + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
  add("Bilgewater Casino - bug report")
  add("addon %s, protocol %d", ns.BuildName(), ns.PROTOCOL)
  if GetBuildInfo then
    local v, b, _, toc = GetBuildInfo()
    add("client %s (%s), interface %s", tostring(v), tostring(b), tostring(toc))
  end
  add("when %s", date and date("%Y-%m-%d %H:%M") or "?")
  add("what happened: %s", (note and note ~= "") and note or "(not given - say what you saw)")
  local db = ns.db or {}
  local s = db.session
  if s then
    add("table: %s %s, seat %s, balance %s, seat risk %s, spin #%s", s.practice and "practice" or "real",
      s.practice and "" or ("at " .. ns.ShortName(s.partner or "?")), s.seated and "yes" or "no",
      ns.Money and ns.Money(s.balance or 0, true) or tostring(s.balance), ns.Money and ns.SeatRisk and ns.Money(ns.SeatRisk(s), true) or tostring(s.maxBet),
      tostring(s.nonce or "?"))
  else
    add("table: not seated")
  end
  local UI = ns.UI
  if UI then add("machine: %s, bet %s, playing %s", tostring(UI.game), tostring(UI.bet), UI.playing and "yes" or "no") end
  local H = db.house
  if H and H.open then add("house: open, %d seated", ns.HouseSeated and ns.HouseSeated(H) or 0) end
  local hist = db.history or {}
  if #hist > 0 then
    add("")
    add("last spins:")
    for i = math.max(1, #hist - 11), #hist do add("  " .. clean(hist[i])) end
  end
  add("")
  if #ns.errors == 0 then
    add("Lua errors this session: none")
  else
    add("Lua errors this session (%d):", #ns.errors)
    for _, e in ipairs(ns.errors) do
      add("  %s%s %s", e.at, e.count > 1 and (" x" .. e.count) or "", clean(e.msg))
      if e.stack then for line in e.stack:gmatch("[^\n]+") do add("    " .. clean(line)) end end
    end
  end
  return table.concat(L, "\n")
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local box
local function build()
  local f = CreateFrame("Frame", "BilgewaterCasinoBugReport", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(560, 400)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 24, tile = true, tileSize = 32,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
  })
  tinsert(UISpecialFrames, "BilgewaterCasinoBugReport")
  local title = f:CreateFontString(nil, "OVERLAY")
  title:SetFont("Fonts\\MORPHEUS.TTF", 18, "OUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffd100Bug report|r")
  local hint = f:CreateFontString(nil, "OVERLAY")
  hint:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
  hint:SetPoint("TOP", title, "BOTTOM", 0, -4)
  hint:SetText("|cffccccccIt's selected: press Ctrl+C, then paste it to the house owner. Nothing is sent for you.|r")

  local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 18, -54)
  sf:SetPoint("BOTTOMRIGHT", -36, 44)
  local eb = CreateFrame("EditBox", nil, sf)
  eb:SetMultiLine(true)
  eb:SetAutoFocus(false)
  eb:SetFont("Fonts\\ARIALN.TTF", 12, "")
  eb:SetWidth(500)
  eb:SetScript("OnEscapePressed", function() f:Hide() end)
  -- read-only: typing puts the report back
  eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.report or "") self:HighlightText() end end)
  sf:SetScrollChild(eb)
  f.edit = eb

  local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  close:SetSize(90, 22)
  close:SetPoint("BOTTOMRIGHT", -16, 14)
  close:SetText("Close")
  close:SetScript("OnClick", function() f:Hide() end)
  local again = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  again:SetSize(110, 22)
  again:SetPoint("RIGHT", close, "LEFT", -8, 0)
  again:SetText("Select all")
  again:SetScript("OnClick", function() eb:SetFocus() eb:HighlightText() end)
  f:Hide()
  return f
end

function ns.ShowBugReport(note)
  box = box or build()
  box.report = ns.BugReport(note)
  box.edit:SetText(box.report)
  box:Show()
  box.edit:SetFocus()
  box.edit:HighlightText()
  ns.Print("Bug report ready: Ctrl+C to copy it, then send it to the house owner.")
end
