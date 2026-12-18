-- Bug reports: /bilgewater bug [what happened] (or the "!" button on the casino window)
-- opens a box with how to report, links to copy (GitHub issue form, CurseForge page)
-- and everything the owner needs (build, client, table, last ledger entries, log, the
-- addon's own Lua errors), ready to copy. Nothing is sent anywhere: the player pastes it.
-- Never put a key, seed or secret in it: long hex runs are cut to 8 characters.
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

-- Where to send it. WoW can't open a browser, so the window shows these to copy.
ns.BUG_LINKS = {
  github = "https://github.com/sk00ks/BilgewaterCasino/issues/new?template=bug_report.yml",
  curseforge = "https://www.curseforge.com/wow/addons/bilgewater-casino",
}

-- Colour codes off; and any long hex run (a seed, a key, a hash) cut to its first
-- 8 characters, so nothing secret can ride along even if a log line held one.
local HEX16 = ("%x"):rep(16) .. "%x*"
local function clean(s)
  s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/")
  return (s:gsub(HEX16, function(h) return h:sub(1, 8) .. ".." end))
end
ns.BugClean = clean

local function money(x)
  x = tonumber(x) or 0
  return ns.Money and ns.Money(x, true) or tostring(x)
end

-- One ledger entry: count, kind, amounts, time and a short chain head. Entries
-- hold no secrets (Fair.lua LedgerAppend), but the head is cut like any hash.
local function entryLine(e)
  local when = (date and type(e.t) == "number") and date("%m-%d %H:%M", e.t) or "?"
  local amounts
  if e.kind == "spin" then
    amounts = ("no. %s, cost %s, won %s"):format(tostring(e.ref), money(e.a), money(e.b))
  else
    amounts = money(e.a) .. ((tonumber(e.b) or 0) ~= 0 and (" / " .. money(e.b)) or "")
  end
  return clean(("  #%s %s %s  %s  head %s"):format(tostring(e.c), tostring(e.kind), amounts, when, tostring(e.h or "?")))
end

local LEDGER_LINES = 8

function ns.BugReport(note)
  local L = {}
  local function add(fmt, ...) L[#L + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
  add("Bilgewater Casino - bug report")
  add("addon v%s, fingerprint %s, protocol %d", tostring(ns.VERSION), tostring(ns.BuildPrint()), ns.PROTOCOL)
  if GetBuildInfo then
    local v, b, _, toc = GetBuildInfo()
    add("client %s (%s), interface %s, locale %s", tostring(v), tostring(b), tostring(toc), GetLocale and tostring(GetLocale()) or "?")
  end
  add("when %s", date and date("%Y-%m-%d %H:%M") or "?")
  add("what happened: %s", (note and note ~= "") and clean(note) or "(not given - say what you saw)")
  local db = ns.db or {}
  local s = db.session
  if s then
    add("table: %s %s, seat %s, balance %s, seat risk %s, spin #%s", s.practice and "practice" or "real",
      s.practice and "" or ("at " .. ns.ShortName(s.partner or "?")), s.seated and "yes" or "no",
      money(s.balance), ns.SeatRisk and money(ns.SeatRisk(s)) or tostring(s.maxBet),
      tostring(s.nonce or "?"))
  else
    add("table: not seated")
  end
  local UI = ns.UI
  if UI then add("machine: %s, bet %s, playing %s", tostring(UI.game), tostring(UI.bet), UI.playing and "yes" or "no") end
  local H = db.house
  if H and H.open then add("house: open, %d seated", ns.HouseSeated and ns.HouseSeated(H) or 0) end

  -- the last few ledger entries: ours at the table, and the house's newest accounts
  -- (by seat number, not name)
  if s and type(s.ledger) == "table" and #s.ledger > 0 then
    add("")
    add("ledger at this table (%s entries, last %d):", tostring(s.lc or #s.ledger), math.min(LEDGER_LINES, #s.ledger))
    for i = math.max(1, #s.ledger - LEDGER_LINES + 1), #s.ledger do add(entryLine(s.ledger[i])) end
  end
  if H and type(H.accounts) == "table" then
    local accts = {}
    for _, a in pairs(H.accounts) do
      if type(a) == "table" and type(a.ledger) == "table" and #a.ledger > 0 then accts[#accts + 1] = a end
    end
    table.sort(accts, function(x, y) return (x.ledger[#x.ledger].t or 0) > (y.ledger[#y.ledger].t or 0) end)
    for i = 1, math.min(3, #accts) do
      local a = accts[i]
      add("")
      add("house ledger, seat %s (%s entries, balance %s, last 4):", string.char(64 + i), tostring(a.lc or #a.ledger), money(a.balance))
      for j = math.max(1, #a.ledger - 3), #a.ledger do add(entryLine(a.ledger[j])) end
    end
  end

  local hist = db.history or {}
  if #hist > 0 then
    add("")
    add("last log lines:")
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

local HOWTO = table.concat({
  "|cffffd1001.|r The report below is selected: press |cffffffffCtrl+C|r to copy it.",
  "|cffffd1002.|r Copy a link (click it, Ctrl+C) and open it in your browser outside the game.",
  "|cffffd1003.|r Say what you did, what you expected and what happened instead, then paste the report.",
  "|cff9a927eIt holds no keys or seeds. It names the house you sit at and players in your log: blank names out if you prefer.|r",
}, "\n")

-- a one-line box holding text to copy; typing puts the text back
local function copyLine(parent, label, value, anchor)
  local l = parent:CreateFontString(nil, "OVERLAY")
  l:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
  l:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8)
  l:SetWidth(80)
  l:SetJustifyH("LEFT")
  l:SetText("|cffffd100" .. label .. "|r")
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  eb:SetAutoFocus(false)
  eb:SetFontObject(ChatFontSmall or ChatFontNormal)
  eb:SetSize(430, 20)
  eb:SetPoint("LEFT", l, "RIGHT", 6, 0)
  eb:SetText(value)
  eb:SetCursorPosition(0)
  eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() parent:Hide() end)
  eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(value) self:HighlightText() end end)
  return l, eb
end

local box
local function build()
  local f = CreateFrame("Frame", "BilgewaterCasinoBugReport", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(580, 500)
  f:SetPoint("CENTER")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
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
  title:SetText("|cffffd100Report a bug|r")
  local how = f:CreateFontString(nil, "OVERLAY")
  how:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
  how:SetPoint("TOPLEFT", 20, -42)
  how:SetWidth(540)
  how:SetJustifyH("LEFT")
  how:SetSpacing(3)
  how:SetText(HOWTO)
  local _, gh = copyLine(f, "GitHub issue", ns.BUG_LINKS.github, how)
  local cfl, cf = copyLine(f, "CurseForge", ns.BUG_LINKS.curseforge, gh)
  cfl:ClearAllPoints()
  cfl:SetPoint("TOPLEFT", how, "BOTTOMLEFT", 0, -36)
  f.links = { gh, cf }

  local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", cfl, "BOTTOMLEFT", 0, -14)
  sf:SetPoint("BOTTOMRIGHT", -36, 44)
  local eb = CreateFrame("EditBox", nil, sf)
  eb:SetMultiLine(true)
  eb:SetAutoFocus(false)
  eb:SetFont("Fonts\\ARIALN.TTF", 12, "")
  eb:SetWidth(510)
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
  again:SetSize(130, 22)
  again:SetPoint("RIGHT", close, "LEFT", -8, 0)
  again:SetText("Select report")
  again:SetScript("OnClick", function() eb:SetFocus() eb:HighlightText() end)
  local tip = f:CreateFontString(nil, "OVERLAY")
  tip:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
  tip:SetPoint("BOTTOMLEFT", 20, 20)
  tip:SetText("|cff9a927eTip: /bilgewater bug <what you saw> adds your note.|r")
  f:Hide()
  return f
end

function ns.ShowBugReport(note)
  box = box or build()
  ns.bugBox = box
  box.report = ns.BugReport(note)
  box.edit:SetText(box.report)
  box:Show()
  box.edit:SetFocus()
  box.edit:HighlightText()
  ns.Print("Bug report ready: Ctrl+C to copy it, then post it as a GitHub issue or on the CurseForge page (links in the window).")
end
