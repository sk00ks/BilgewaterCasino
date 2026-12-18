-- Bilgewater Casino: the addon's main window (a casino-app lobby: top bar,
-- sidebar, featured banner and game tiles; your table, your house, history,
-- settings), the minimap button, and the mailbox panel.
local ADDON, ns = ...
local FX, UI = ns.FX, ns.UI
local H = UI.H
local tex, tooltip = H.tex, H.tooltip
local box, skinButton = H.box, H.pill
local MORPH, FRIZ = H.DISP, H.BODY   -- headings, body text
local BOLD, SEMI, BLACK = H.BODY_B, H.BODY_SB, H.DISP_B
local GOLDC, INK = H.GOLD, H.INK
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

local FW, FH = 920, 600          -- the window
local SIDE, TOP = 178, 60        -- sidebar width, top bar height
local PW, PH = FW - SIDE - 18, FH - TOP - 16   -- a page
local W = PW + 44                -- the account pages measure their widths from this
local PANEL = { 0.118, 0.122, 0.141 }
local CREAM = { 0.95, 0.92, 0.85 }
local L = { pages = {}, tabs = {}, nav = {} }
ns.Lobby = L

local function S() return ns.db and ns.db.session end
local function house() return ns.db.house end
local GOLD = 10000

local function money(c) return ns.Money(c or 0) end

-- our fonts read best with a soft shadow and no outline
local function text(parent, font, size, flags, sub)
  local fs = H.text(parent, font, size, flags == "THICKOUTLINE" and "OUTLINE" or "", sub)
  fs:SetShadowOffset(0, -1)
  fs:SetShadowColor(0, 0, 0, 0.75)
  return fs
end

local function editBox(parent, w, numeric, maxLetters)
  local eb = CreateFrame("EditBox", nil, parent)
  eb:SetSize(w, 26)
  eb:SetAutoFocus(false)
  eb:SetFont(FRIZ, 11, "")
  eb:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
  eb:SetTextInsets(10, 10, 0, 0)
  local bg = box(eb, "BACKGROUND", "ui_round", 9)
  bg:SetColor(0.055, 0.058, 0.068, 1)
  local ring = box(eb, "BORDER", "ui_ring", 9)
  ring:SetColor(1, 1, 1, 0.12)
  -- gold ring while typing (polled, so pages can set their own focus scripts)
  local watch = CreateFrame("Frame", nil, eb)
  watch:SetScript("OnUpdate", function()
    local f = eb:HasFocus() and true or false
    if f ~= eb.focused then
      eb.focused = f
      if f then ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.8) else ring:SetColor(1, 1, 1, 0.12) end
    end
  end)
  if numeric then eb:SetNumeric(true) end
  if maxLetters then eb:SetMaxLetters(maxLetters) end
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return eb
end

local function check(parent, label, get, set, tip)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(24, 24)
  c.label = text(c, FRIZ, 12, "")
  c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
  c.label:SetText(label)
  c.label:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
  c.get = get
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) FX.Sound("click") L:Refresh() end)
  if tip then tooltip(c, label, tip) end
  return c
end

-- "- 4 +" stepper
local function stepper(parent, label, get, set, lo, hi, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(280, 26)
  local l = text(f, FRIZ, 12, "")
  l:SetPoint("LEFT")
  l:SetText(label)
  local v = text(f, SEMI, 12, "")
  v:SetPoint("CENTER", f, "LEFT", 222, 0)
  local minus = skinButton(f, "-", 24, 22, function() set(max(lo, get() - 1)) L:Refresh() end)
  minus:SetPoint("LEFT", 170, 0)
  local plus = skinButton(f, "+", 24, 22, function() set(min(hi, get() + 1)) L:Refresh() end)
  plus:SetPoint("LEFT", 250, 0)
  f.Update = function() v:SetText(type(fmt) == "function" and fmt(get()) or (fmt or "%d"):format(get())) end
  return f
end

-- a rounded "chip" of information for the top bar
local function infoPill(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(80, 28)
  p.bg = box(p, "BACKGROUND", "ui_round", 14)
  p.bg:SetColor(0.13, 0.135, 0.155, 1)
  p.ring = box(p, "BORDER", "ui_ring", 14)
  p.ring:SetColor(1, 1, 1, 0.08)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(16, 16)
  p.icon:SetPoint("LEFT", 9, 0)
  p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p.text = text(p, SEMI, 11, "")
  p.text:SetPoint("LEFT", p.icon, "RIGHT", 6, 0)
  function p:Set(txt, icon)
    if not txt then self:Hide() return end
    self:Show()
    self.icon:SetShown(icon ~= nil)
    if icon then self.icon:SetTexture(FX.Icon(icon)) end
    self.text:ClearAllPoints()
    if icon then self.text:SetPoint("LEFT", self.icon, "RIGHT", 6, 0) else self.text:SetPoint("LEFT", 12, 0) end
    self.text:SetText(txt)
    local w = self.text:GetStringWidth()
    self:SetWidth((type(w) == "number" and w or 70) + (icon and 40 or 24))
    self.pad = icon and 40 or 24
  end
  -- custom fonts measure 0 until they've loaded: keep the width in step with the text
  p:SetScript("OnUpdate", function(self)
    local w = self.text:GetStringWidth()
    if type(w) == "number" and w > 0 then
      local want = w + (self.pad or 24)
      if math.abs(self:GetWidth() - want) > 0.5 then self:SetWidth(want) end
    end
  end)
  return p
end

-- inverse corners: paint the background back over square art so it looks rounded
local function roundCorners(parent, layer, r, color, which)
  local cuts = { TL = { 0, 1, 0, 1 }, TR = { 1, 0, 0, 1 }, BL = { 0, 1, 1, 0 }, BR = { 1, 0, 1, 0 } }
  local out = {}
  for _, k in ipairs(which) do
    local t = parent:CreateTexture(nil, layer, nil, 7)
    t:SetTexture(FX.Tex("ui_corner"))
    local c = cuts[k]
    t:SetTexCoord(c[1], c[2], c[3], c[4])
    t:SetVertexColor(color[1], color[2], color[3], 1)
    t:SetSize(r, r)
    t:SetPoint(k == "TL" and "TOPLEFT" or k == "TR" and "TOPRIGHT" or k == "BL" and "BOTTOMLEFT" or "BOTTOMRIGHT")
    out[#out + 1] = t
  end
  return out
end

-- the loading-screen art a game's cabinet uses, if the client has it
local function artFor(id)
  local sk = UI.SKINS and UI.SKINS[id]
  local art = sk and sk.art
  if not art then return end
  for _, p in ipairs({ art.path, art.alt, art.alt2 }) do
    if p and FX.Exists(p) then return p end
  end
end

---------------------------------------------------------------------------
-- Frame: top bar, sidebar, pages
---------------------------------------------------------------------------

-- sidebar: game categories, then your account pages
local NAV_ROW = 28 -- 16 entries and two headings fit the 524 px sidebar
local NAV = {
  { head = "GAMES" },
  { cat = "all", label = "All games", icon = { "Interface\\Icons\\INV_Misc_Coin_02" } },
  { cat = "fav", label = "Favourites", star = true },
  { cat = "recent", label = "Recently played", icon = { "Interface\\Icons\\INV_Misc_PocketWatch_01" } },
  { cat = "hold", label = "Hold and win", icon = { "Interface\\Icons\\INV_Box_01" } },
  { cat = "grid", label = "Grid games", icon = { "Interface\\Icons\\INV_Misc_Gem_Variety_01", "Interface\\Icons\\INV_Misc_Gem_01" } },
  { cat = "lines", label = "Line slots", icon = { "Interface\\Icons\\INV_Misc_Note_01" } },
  { cat = "tables", label = "Table games", icon = { "Interface\\Icons\\INV_Misc_Dice_02", "Interface\\Icons\\INV_Misc_Dice_01" } },
  { cat = "buy", label = "Bonus buys", icon = { "Interface\\Icons\\INV_Misc_Bag_10" } },
  { head = "YOUR ACCOUNT" },
  { page = "table", label = "My table", icon = { "Interface\\Icons\\INV_Misc_Coin_17" } },
  { page = "house", label = "My house", icon = { "Interface\\Icons\\INV_Misc_Key_03", "Interface\\Icons\\INV_Misc_Key_01" } },
  { page = "history", label = "History", icon = { "Interface\\Icons\\INV_Misc_Book_09" } },
  { page = "stats", label = "Stats", icon = { "Interface\\Icons\\INV_Misc_Book_11", "Interface\\Icons\\INV_Misc_Book_09" } },
  { page = "net", label = "Bilgewater Net", icon = { "Interface\\Icons\\INV_Letter_15", "Interface\\Icons\\INV_Misc_Note_01" } },
  { page = "debts", label = "Debt board", icon = { "Interface\\Icons\\INV_Misc_Note_02", "Interface\\Icons\\INV_Misc_Note_01" } },
  { page = "settings", label = "Settings", icon = { "Interface\\Icons\\Trade_Engineering" } },
  { page = "trust", label = "Is it safe?", icon = { "Interface\\Icons\\INV_Shield_06", "Interface\\Icons\\INV_Misc_Key_03" } },
}

function L:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "BilgewaterCasinoFrame", UIParent)
  self.frame = f
  f:SetSize(FW, FH)
  f:SetPoint("CENTER", 0, 20)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "BilgewaterCasinoFrame")
  f:Hide()
  f:SetScript("OnShow", function() L:Refresh() end)

  local sh = CreateFrame("Frame", nil, f)
  sh:SetPoint("TOPLEFT", -26, 26)
  sh:SetPoint("BOTTOMRIGHT", 26, -26)
  sh:SetFrameLevel(max(0, f:GetFrameLevel() - 1))
  local shadow = box(sh, "BACKGROUND", "ui_shadow", 56)
  shadow:SetColor(0, 0, 0, 0.8)
  local bg = box(f, "BACKGROUND", "ui_round", 18)
  bg:SetColor(INK[1], INK[2], INK[3], 0.985)
  local trim = box(f, "BORDER", "ui_ring", 18)
  trim:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.45)

  -- top bar
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(TOP)
  local rule = top:CreateTexture(nil, "BORDER")
  rule:SetColorTexture(GOLDC[1], GOLDC[2], GOLDC[3], 0.18)
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", 14, 0)
  rule:SetPoint("BOTTOMRIGHT", -14, 0)
  local logo = top:CreateTexture(nil, "ARTWORK")
  logo:SetSize(34, 34)
  logo:SetPoint("LEFT", 20, 0)
  logo:SetTexture(FX.Icon({ "Interface\\Icons\\INV_Misc_Coin_17", "Interface\\Icons\\INV_Misc_Coin_01" }))
  logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if top.CreateMaskTexture then
    local m = top:CreateMaskTexture()
    m:SetTexture(FX.Tex("ui_circle"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(logo)
    logo:AddMaskTexture(m)
  end
  local lring = top:CreateTexture(nil, "OVERLAY")
  lring:SetTexture(FX.Tex("ui_circlering"))
  lring:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
  lring:SetSize(38, 38)
  lring:SetPoint("CENTER", logo)
  local t1 = text(top, BLACK, 18, "")
  t1:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, 1)
  t1:SetText("|cfff2c14eBILGEWATER|r |cfff3ead6CASINO|r")
  local t2 = text(top, FRIZ, 10, "")
  t2:SetPoint("TOPLEFT", t1, "BOTTOMLEFT", 1, -3)
  t2:SetText("|cff9a927eProvably fair goblin gaming. Time is money, friend!|r")
  local close = CreateFrame("Button", nil, top)
  close:SetSize(30, 30)
  close:SetPoint("RIGHT", -16, 0)
  local cbg = close:CreateTexture(nil, "BACKGROUND")
  cbg:SetTexture(FX.Tex("ui_circle"))
  cbg:SetAllPoints()
  cbg:SetVertexColor(0.16, 0.165, 0.185)
  local chl = close:CreateTexture(nil, "HIGHLIGHT")
  chl:SetTexture(FX.Tex("ui_circle"))
  chl:SetAllPoints()
  chl:SetVertexColor(0.75, 0.2, 0.15, 0.6)
  local cx = text(close, BOLD, 15, "")
  cx:SetPoint("CENTER", 0, 1)
  cx:SetText("|cffe8e0cc" .. "\195\151" .. "|r")
  close:SetScript("OnClick", function() FX.Sound("click") f:Hide() end)
  -- report a bug: same round button as close, with a "!"; opens the report window (Report.lua)
  local bug = CreateFrame("Button", nil, top)
  bug:SetSize(30, 30)
  bug:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local bbg = bug:CreateTexture(nil, "BACKGROUND")
  bbg:SetTexture(FX.Tex("ui_circle"))
  bbg:SetAllPoints()
  bbg:SetVertexColor(0.16, 0.165, 0.185)
  local bhl = bug:CreateTexture(nil, "HIGHLIGHT")
  bhl:SetTexture(FX.Tex("ui_circle"))
  bhl:SetAllPoints()
  bhl:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.35)
  local bx = text(bug, BOLD, 15, "")
  bx:SetPoint("CENTER", 0, 1)
  bx:SetText("|cfff2c14e!|r")
  bug:SetScript("OnClick", function() FX.Sound("click") ns.ShowBugReport("") end)
  bug:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Report a bug")
    GameTooltip:AddLine("Opens a report to copy, with how and where to post it. Same as /bilgewater bug.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  bug:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.bugBtn = bug
  self.pills = { bal = infoPill(top), at = infoPill(top), house = infoPill(top) }
  self.closeBtn = close

  -- sidebar
  local side = CreateFrame("Frame", nil, f)
  side:SetPoint("TOPLEFT", 0, -TOP)
  side:SetPoint("BOTTOMLEFT", 0, 0)
  side:SetWidth(SIDE)
  local div = side:CreateTexture(nil, "BORDER")
  div:SetColorTexture(1, 1, 1, 0.06)
  div:SetWidth(1)
  div:SetPoint("TOPRIGHT", 0, -10)
  div:SetPoint("BOTTOMRIGHT", 0, 14)
  local y = -14
  for _, n in ipairs(NAV) do
    if n.head then
      local h = text(side, BOLD, 9, "")
      h:SetPoint("TOPLEFT", 22, y - 6)
      h:SetText("|cff7d7666" .. n.head .. "|r")
      y = y - 24
    else
      local b = CreateFrame("Button", nil, side)
      b:SetSize(SIDE - 20, NAV_ROW)
      b:SetPoint("TOPLEFT", 10, y)
      b.sel = box(b, "BACKGROUND", "ui_round", 9)
      b.sel:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.13)
      b.hl = box(b, "HIGHLIGHT", "ui_round", 9)
      b.hl:SetColor(1, 1, 1, 0.05)
      b.bar = b:CreateTexture(nil, "ARTWORK")
      b.bar:SetColorTexture(GOLDC[1], GOLDC[2], GOLDC[3], 1)
      b.bar:SetSize(3, 18)
      b.bar:SetPoint("LEFT", 0, 0)
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetSize(18, 18)
      b.icon:SetPoint("LEFT", 12, 0)
      if n.star then
        b.icon:SetTexture(FX.Tex("ui_star"))
        b.icon:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
      else
        b.icon:SetTexture(FX.Icon(n.icon))
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      end
      b.label = text(b, SEMI, 12, "")
      b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
      b.label:SetText(n.label)
      b.def = n
      b:SetScript("OnClick", function()
        FX.Sound("click")
        if n.cat then
          L.cat = n.cat
          L.gamePage = 1
          L:Show("games", true)
        else
          L:Show(n.page, true)
        end
      end)
      self.nav[#self.nav + 1] = b
      if n.page then self.tabs[n.page] = b end
      y = y - NAV_ROW
    end
  end

  -- pages
  for _, name in ipairs({ "games", "table", "house", "history", "stats", "hstats", "board", "net", "debts", "settings", "trust" }) do
    local page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", SIDE + 2, -(TOP + 8))
    page:SetSize(PW, PH)
    page:Hide()
    if name ~= "games" then
      local pbg = box(page, "BACKGROUND", "ui_round", 14)
      pbg:SetColor(PANEL[1], PANEL[2], PANEL[3], 1)
      local pr = box(page, "BORDER", "ui_ring", 14)
      pr:SetColor(1, 1, 1, 0.05)
    end
    self.pages[name] = page
  end
  self.cat = self.cat or "all"
  self:BuildGames(self.pages.games)
  self:BuildTable(self.pages.table)
  self:BuildHouse(self.pages.house)
  self:BuildHistory(self.pages.history)
  self:BuildStats(self.pages.stats)
  self:BuildHouseStats(self.pages.hstats)
  self:BuildBoard(self.pages.board)
  self:BuildNet(self.pages.net)
  self:BuildDebts(self.pages.debts)
  self:BuildSettings(self.pages.settings)
  self:BuildTrust(self.pages.trust)
  self.current = "games"
end

function L:Show(name, force)
  self:Build()
  name = name or self.current or "games"
  if self.frame:IsShown() and name == self.current and not force and self.pages[name]:IsShown() then
    self.frame:Hide()
    return
  end
  self.current = name
  for k, p in pairs(self.pages) do p:SetShown(k == name) end
  self.frame:Show()
  self:Refresh()
end

function L:PaintNav()
  for _, b in ipairs(self.nav) do
    local n = b.def
    local on = (n.cat and self.current == "games" and self.cat == n.cat) or (n.page and (self.current == n.page or (n.page == "stats" and (self.current == "hstats" or self.current == "board"))))
    on = on and true or false
    b.sel:SetShown(on)
    b.bar:SetShown(on)
    if on then b.label:SetTextColor(GOLDC[1], GOLDC[2], GOLDC[3])
    else b.label:SetTextColor(0.78, 0.75, 0.68) end
    if not n.star then b.icon:SetDesaturated(not on) b.icon:SetAlpha(on and 1 or 0.75) end
  end
end

function L:Refresh()
  if not self.frame or not self.frame:IsShown() then return end
  local s = S()
  local hs = house()
  local seated = ns.HouseSeated(hs)
  local P = self.pills
  P.bal:Set(s and ("|cff7ed957" .. ns.Money(s.balance or 0) .. "|r") or nil, { "Interface\\Icons\\INV_Misc_Coin_01" })
  P.at:Set(s and (s.practice and "|cff7cc8ffPractice table|r" or ("At " .. ns.ShortName(s.partner) .. "'s")) or "|cff9a927eNot at a table|r")
  P.house:Set((hs.open and ns.db.allowHosting) and ("|cff7ed957House open|r  " .. seated .. "/" .. hs.seats) or nil)
  local prev = self.bugBtn
  for _, k in ipairs({ "bal", "at", "house" }) do
    local p = P[k]
    if p:IsShown() then
      p:ClearAllPoints()
      p:SetPoint("RIGHT", prev, "LEFT", -8, 0)
      prev = p
    end
  end
  self:PaintNav()
  local p = self.current
  if p == "games" then self:RefreshGames()
  elseif p == "table" then self:RefreshTable()
  elseif p == "house" then self:RefreshHouse()
  elseif p == "history" then self:RefreshHistory()
  elseif p == "stats" then self:RefreshStats()
  elseif p == "hstats" then self:RefreshHouseStats()
  elseif p == "board" then self:RefreshBoard()
  elseif p == "net" then self:RefreshNet()
  elseif p == "debts" then self:RefreshDebts()
  elseif p == "settings" then self:RefreshSettings()
  elseif p == "trust" then self:RefreshTrust() end
end

---------------------------------------------------------------------------
-- Games: featured banner, categories, search, tiles
---------------------------------------------------------------------------

local COLS, TILE_GAP = 3, 12
local TW = floor((PW - TILE_GAP * (COLS - 1)) / COLS)
local TH, ART_H, PER_PAGE = 148, 96, 6
local BANNER_H = 138

local CATS = {
  all = { name = "All games" },
  fav = { name = "Favourites", empty = "Tap the star on any game to keep it here." },
  recent = { name = "Recently played", empty = "The games you play show up here." },
  hold = { name = "Hold and win", ids = { kettles = true, boars = true, anubis = true, onyxia = true } },
  grid = { name = "Grid games", ids = { faire = true, murlocs = true, treats = true, winds = true, firelands = true, smokywood = true, heist = true, anubis = true, booty = true } },
  lines = { name = "Line slots", ids = { kettles = true, wolves = true, worgen = true, bass = true, boars = true, wanted = true, crew = true, onyxia = true, kodo = true, azshara = true, vault = true, lunar = true, arena = true } },
  tables = { name = "Table games", test = function(g) return g.table end },
  buy = { name = "Bonus buys", test = function(g) return g.buy end },
}

local function favs()
  if not ns.db then return {} end
  ns.db.favs = ns.db.favs or {}
  return ns.db.favs
end

function L:NoteRecent(id)
  if not ns.db or not id then return end
  local r = ns.db.recent or {}
  for i = #r, 1, -1 do if r[i] == id then table.remove(r, i) end end
  table.insert(r, 1, id)
  while #r > 8 do table.remove(r) end
  ns.db.recent = r
end
do
  local setGame = UI.SetGame
  function UI:SetGame(id, ...)
    local res = setGame(self, id, ...)
    L:NoteRecent(self.game)
    return res
  end
end

-- the newest games lead the featured banner
local function featured()
  local out = {}
  for i = #ns.GAME_ORDER, max(1, #ns.GAME_ORDER - 2), -1 do out[#out + 1] = ns.GAME_ORDER[i] end
  return out
end
local function isNew(id)
  local o = ns.GAME_ORDER
  return id == o[#o] or id == o[#o - 1]
end

local DOT = "  \194\183  "
local function statLine(g)
  return (g.rtp or "?") .. DOT .. (g.volatility or "") .. DOT
    .. (BreakUpLargeNumbers and BreakUpLargeNumbers(g.maxWin or 0) or tostring(g.maxWin or 0)) .. "x"
end

local function playGame(id)
  if not id then return end
  local cur = S()
  if UI.playing or UI.awaiting or (cur and cur.pending) then return ns.Print("Finish the spin first.") end
  GameTooltip:Hide()
  FX.Sound("whoosh")
  ns.Fire("TOGGLE_UI", true)
  if UI.EndReplayView then UI:EndReplayView() end
  UI:SetGame(id)
  FX.Voice(id, "hello", true)
  L.frame:Hide()
end

local function cardTooltip(c)
  local g = c.game and ns.GAMES[c.game]
  if not g then return end
  GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
  if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(280) end
  local col = g.color or { 1, 0.6, 0.2 }
  GameTooltip:AddLine(g.name, 0.7 + col[1] * 0.3, 0.7 + col[2] * 0.3, 0.7 + col[3] * 0.3)
  if g.by then GameTooltip:AddLine(g.by, 0.6, 0.6, 0.6) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(g.blurb or "", 1, 1, 1, true)
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine("Return to player", g.rtp or "?", 0.7, 0.7, 0.7, 1, 0.82, 0)
  GameTooltip:AddDoubleLine("Volatility", g.volatility or "?", 0.7, 0.7, 0.7, 1, 1, 1)
  GameTooltip:AddDoubleLine("Top win", (BreakUpLargeNumbers and BreakUpLargeNumbers(g.maxWin or 0) or tostring(g.maxWin or 0)) .. "x bet", 0.7, 0.7, 0.7, 1, 1, 1)
  GameTooltip:AddDoubleLine("Bonus buy", g.buy and "Yes" or "No", 0.7, 0.7, 0.7, 1, 1, 1)
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(UI.game == g.id and "Playing now. Click to open it." or "Click to play.", 0.25, 1, 0.25, true)
  GameTooltip:Show()
end

local function hideTip()
  if GameTooltip.SetMinimumWidth then GameTooltip:SetMinimumWidth(0) end
  GameTooltip:Hide()
end

-- a game's icon in a gold-rimmed rounded square
local function iconFrame(parent, size)
  local h = CreateFrame("Frame", nil, parent)
  h:SetSize(size, size)
  local bg = box(h, "BACKGROUND", "ui_round", 10)
  bg:SetColor(0, 0, 0, 0.55)
  h.icon = h:CreateTexture(nil, "ARTWORK")
  h.icon:SetPoint("TOPLEFT", 4, -4)
  h.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  h.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  roundCorners(h, "ARTWORK", 7, { 0, 0, 0 }, { "TL", "TR", "BL", "BR" })
  h.ring = box(h, "OVERLAY", "ui_ring", 10)
  h.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.85)
  return h
end

local function badge(parent)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(50, 18)
  b.bg = box(b, "ARTWORK", "ui_round", 9)
  b.text = text(b, BOLD, 9, "")
  b.text:SetPoint("CENTER", 0, 0)
  function b:Set(label, col, ink)
    if not label then self:Hide() return end
    self:Show()
    self.bg:SetColor(col[1], col[2], col[3], 1)
    self.text:SetText(label)
    self.text:SetTextColor(ink[1], ink[2], ink[3])
    local w = self.text:GetStringWidth()
    self:SetWidth((type(w) == "number" and w or 40) + 16)
  end
  return b
end

function L:BuildBanner(p)
  local b = CreateFrame("Button", nil, p)
  b:SetSize(PW, BANNER_H)
  b:SetPoint("TOPLEFT")
  self.banner = b
  local bg = box(b, "BACKGROUND", "ui_round", 14)
  bg:SetColor(0.16, 0.13, 0.07, 1)
  b.art = b:CreateTexture(nil, "BORDER")
  b.art:SetAllPoints()
  b.shade = b:CreateTexture(nil, "BORDER", nil, 2)
  b.shade:SetTexture(FX.Tex("ui_hfade"))
  b.shade:SetPoint("TOPLEFT")
  b.shade:SetPoint("BOTTOMLEFT")
  b.shade:SetWidth(PW * 0.78)
  b.shade:SetVertexColor(0.04, 0.035, 0.03, 0.92)
  b.bottom = b:CreateTexture(nil, "BORDER", nil, 3)
  b.bottom:SetTexture(FX.Tex("ui_vfade"))
  b.bottom:SetPoint("BOTTOMLEFT")
  b.bottom:SetPoint("BOTTOMRIGHT")
  b.bottom:SetHeight(BANNER_H * 0.55)
  b.bottom:SetVertexColor(0, 0, 0, 0.55)
  roundCorners(b, "BORDER", 14, INK, { "TL", "TR", "BL", "BR" })
  b.ring = box(b, "ARTWORK", "ui_ring", 14)
  b.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.5)
  b.iconF = iconFrame(b, 88)
  b.iconF:SetPoint("LEFT", 24, 0)
  b.kicker = text(b, BOLD, 10, "")
  b.kicker:SetPoint("TOPLEFT", b.iconF, "TOPRIGHT", 18, -2)
  b.name = text(b, BLACK, 24, "")
  b.name:SetPoint("TOPLEFT", b.kicker, "BOTTOMLEFT", 0, -4)
  b.name:SetWidth(PW - 300)
  b.name:SetJustifyH("LEFT")
  if b.name.SetWordWrap then b.name:SetWordWrap(false) end
  b.tag = text(b, FRIZ, 12, "")
  b.tag:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -6)
  b.tag:SetWidth(PW - 330)
  b.tag:SetJustifyH("LEFT")
  if b.tag.SetMaxLines then b.tag:SetMaxLines(2) end
  b.tag:SetTextColor(0.9, 0.86, 0.76)
  b.stats = text(b, SEMI, 10, "")
  b.stats:SetPoint("TOPLEFT", b.tag, "BOTTOMLEFT", 0, -6)
  b.stats:SetTextColor(0.7, 0.66, 0.56)
  b.play = skinButton(b, "PLAY NOW", 132, 36, function() playGame(b.game) end, nil, 13)
  b.play:SetLit(true)
  b.play:SetPoint("RIGHT", -24, 6)
  b.dots = {}
  local list = featured()
  for i = 1, #list do
    local d = CreateFrame("Button", nil, b)
    d:SetSize(14, 14)
    d:SetPoint("BOTTOMRIGHT", -24 - (#list - i) * 18, 14)
    d.t = d:CreateTexture(nil, "OVERLAY")
    d.t:SetTexture(FX.Tex("ui_circle"))
    d.t:SetSize(8, 8)
    d.t:SetPoint("CENTER")
    d:SetScript("OnClick", function() L.featureIdx = i L.featureT = 0 L:PaintBanner() end)
    b.dots[i] = d
  end
  b:SetScript("OnClick", function() playGame(b.game) end)
  b:SetScript("OnEnter", function() b.hover = true b.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.9) end)
  b:SetScript("OnLeave", function() b.hover = false b.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.5) end)
  b:SetScript("OnUpdate", function(_, dt)
    if b.hover then return end
    L.featureT = (L.featureT or 0) + dt
    if L.featureT > 8 then
      L.featureT = 0
      L.featureIdx = (L.featureIdx or 1) % #featured() + 1
      L:PaintBanner()
    end
  end)
  self.featureIdx = 1
end

function L:PaintBanner()
  local b = self.banner
  local list = featured()
  local i = min(self.featureIdx or 1, #list)
  local id = list[i]
  local g = ns.GAMES[id]
  if not g then return end
  b.game = id
  local art = artFor(id)
  b.art:SetShown(art ~= nil)
  if art then
    b.art:SetTexture(art)
    b.art:SetTexCoord(0, 1, 0.34, 0.64)
    b.art:SetVertexColor(0.9, 0.9, 0.9)
  end
  b.iconF.icon:SetTexture(FX.Icon(g.icon))
  b.kicker:SetText(i == 1 and "|cff7ed957NEW ON THE FLOOR|r" or "|cfff2c14eFEATURED|r")
  b.name:SetText("|cfff7dc8f" .. g.name:upper() .. "|r")
  b.tag:SetText(g.tagline or "")
  b.stats:SetText("RTP " .. statLine(g))
  b.play.text:SetText(UI.game == id and "OPEN" or "PLAY NOW")
  for k, d in ipairs(b.dots) do
    if k == i then d.t:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3], 1) else d.t:SetVertexColor(1, 1, 1, 0.35) end
  end
end

function L:BuildGames(p)
  self:BuildBanner(p)
  local hy = -(BANNER_H + 16)
  self.catTitle = text(p, MORPH, 17, "")
  self.catTitle:SetPoint("TOPLEFT", 2, hy - 2)
  self.catCount = text(p, FRIZ, 11, "")
  self.catCount:SetPoint("BOTTOMLEFT", self.catTitle, "BOTTOMRIGHT", 10, 1)
  self.catCount:SetTextColor(0.6, 0.57, 0.5)
  local search = editBox(p, 220)
  search:SetPoint("TOPRIGHT", 0, hy + 2)
  local ph = text(search, FRIZ, 11, "")
  ph:SetPoint("LEFT", 28, 0)
  ph:SetText("|cff7d7666Search games|r")
  search:SetTextInsets(28, 10, 0, 0)
  local mag = search:CreateTexture(nil, "ARTWORK")
  mag:SetSize(13, 13)
  mag:SetPoint("LEFT", 10, 0)
  mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  mag:SetVertexColor(0.8, 0.75, 0.6)
  search:SetScript("OnTextChanged", function(self)
    ph:SetShown(self:GetText() == "")
    L.gamePage = 1
    L:RefreshGames()
  end)
  self.search = search
  local gy = hy - 36
  self.cards = {}
  for i = 1, PER_PAGE do
    local c = CreateFrame("Button", nil, p)
    c:SetSize(TW, TH)
    local col, row = (i - 1) % COLS, floor((i - 1) / COLS)
    c:SetPoint("TOPLEFT", col * (TW + TILE_GAP), gy - row * (TH + 10))
    c.bg = box(c, "BACKGROUND", "ui_round", 12)
    c.bg:SetColor(PANEL[1], PANEL[2], PANEL[3], 1)
    c.fill = c:CreateTexture(nil, "BACKGROUND", nil, 1)
    c.fill:SetPoint("TOPLEFT")
    c.fill:SetPoint("TOPRIGHT")
    c.fill:SetHeight(ART_H)
    c.art = c:CreateTexture(nil, "BORDER")
    c.art:SetPoint("TOPLEFT")
    c.art:SetPoint("TOPRIGHT")
    c.art:SetHeight(ART_H)
    c.shade = c:CreateTexture(nil, "BORDER", nil, 2)
    c.shade:SetTexture(FX.Tex("ui_vfade"))
    c.shade:SetPoint("BOTTOMLEFT", c.art)
    c.shade:SetPoint("BOTTOMRIGHT", c.art)
    c.shade:SetHeight(ART_H * 0.6)
    c.shade:SetVertexColor(PANEL[1] * 0.6, PANEL[2] * 0.6, PANEL[3] * 0.6, 0.95)
    roundCorners(c, "BORDER", 12, INK, { "TL", "TR" })
    c.ring = box(c, "OVERLAY", "ui_ring", 12)
    c.hl = box(c, "HIGHLIGHT", "ui_round", 12)
    c.hl:SetColor(1, 1, 1, 0.04)
    c.iconF = iconFrame(c, 58)
    c.iconF:SetPoint("CENTER", c.art, "CENTER", 0, -2)
    c.badge = badge(c)
    c.badge:SetPoint("TOPLEFT", 8, -8)
    c.fav = CreateFrame("Button", nil, c)
    c.fav:SetSize(24, 24)
    c.fav:SetPoint("TOPRIGHT", -6, -6)
    c.fav.t = c.fav:CreateTexture(nil, "OVERLAY")
    c.fav.t:SetTexture(FX.Tex("ui_star"))
    c.fav.t:SetSize(18, 18)
    c.fav.t:SetPoint("CENTER")
    c.fav:SetScript("OnClick", function()
      if not c.game then return end
      local F = favs()
      F[c.game] = (not F[c.game]) and true or nil
      FX.Sound("click")
      L:RefreshGames()
    end)
    c.fav:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(favs()[c.game] and "Remove from favourites" or "Add to favourites", 1, 0.82, 0)
      GameTooltip:Show()
    end)
    c.fav:SetScript("OnLeave", hideTip)
    c.name = text(c, BOLD, 13, "")
    c.name:SetPoint("TOPLEFT", 12, -(ART_H + 10))
    c.name:SetWidth(TW - 24)
    c.name:SetJustifyH("LEFT")
    if c.name.SetWordWrap then c.name:SetWordWrap(false) end
    c.stats = text(c, FRIZ, 10, "")
    c.stats:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -5)
    c.stats:SetWidth(TW - 24)
    c.stats:SetJustifyH("LEFT")
    c.stats:SetTextColor(0.62, 0.59, 0.52)
    if c.stats.SetWordWrap then c.stats:SetWordWrap(false) end
    c:SetScript("OnEnter", function(self)
      self.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.95)
      self.art:SetVertexColor(1, 1, 1)
      cardTooltip(self)
    end)
    c:SetScript("OnLeave", function(self)
      self.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], self.lit and 0.75 or 0)
      self.art:SetVertexColor(0.78, 0.78, 0.78)
      hideTip()
    end)
    c:SetScript("OnClick", function(self) hideTip() playGame(self.game) end)
    self.cards[i] = c
  end
  self.noGames = text(p, FRIZ, 12, "")
  self.noGames:SetPoint("TOP", 0, gy - 60)
  self.noGames:SetTextColor(0.6, 0.57, 0.5)
  self.pagePrev = skinButton(p, "<", 30, 24, function() L.gamePage = max(1, (L.gamePage or 1) - 1) L:RefreshGames() end)
  self.pagePrev:SetPoint("BOTTOM", -62, 0)
  self.pageNext = skinButton(p, ">", 30, 24, function() L.gamePage = (L.gamePage or 1) + 1 L:RefreshGames() end)
  self.pageNext:SetPoint("BOTTOM", 62, 0)
  self.pageText = text(p, SEMI, 11, "")
  self.pageText:SetPoint("BOTTOM", 0, 6)
  self.pageText:SetTextColor(0.75, 0.71, 0.62)
end

-- Every word of the search must appear in the name, maker, blurb or tags.
function ns.MatchGames(query)
  local words = {}
  for w in (query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
  local out = {}
  for _, id in ipairs(ns.GAME_ORDER) do
    local g = ns.GAMES[id]
    local hay = (g.name .. " " .. (g.by or "") .. " " .. (g.blurb or "") .. " " .. table.concat(g.tags or {}, " ") .. " " .. id):lower()
    local ok = true
    for _, w in ipairs(words) do if not hay:find(w, 1, true) then ok = false break end end
    if ok then out[#out + 1] = g end
  end
  return out
end

-- the games in the chosen category, in its order (recent: most recent first)
function L:GamesInCategory(list)
  local cat = CATS[self.cat] or CATS.all
  local out = {}
  if self.cat == "recent" then
    local inList = {}
    for _, g in ipairs(list) do inList[g.id] = g end
    for _, id in ipairs(ns.db and ns.db.recent or {}) do if inList[id] then out[#out + 1] = inList[id] end end
    return out, cat
  end
  local F = favs()
  for _, g in ipairs(list) do
    local keep = true
    if self.cat == "fav" then keep = F[g.id] and true or false
    elseif cat.ids then keep = cat.ids[g.id] and true or false
    elseif cat.test then keep = cat.test(g) and true or false end
    if keep then out[#out + 1] = g end
  end
  return out, cat
end

function L:RefreshGames()
  self:PaintBanner()
  local list, cat = self:GamesInCategory(ns.MatchGames(self.search:GetText()))
  local pages = max(1, math.ceil(#list / PER_PAGE))
  self.gamePage = min(max(self.gamePage or 1, 1), pages)
  local first = (self.gamePage - 1) * PER_PAGE
  local F = favs()
  for i = 1, PER_PAGE do
    local c, g = self.cards[i], list[first + i]
    c.game = g and g.id
    c:SetShown(g ~= nil)
    if g then
      local col = g.color or { 1, 0.6, 0.2 }
      local lit = UI.game == g.id
      c.lit = lit
      c.fill:SetColorTexture(col[1] * 0.35, col[2] * 0.35, col[3] * 0.35, 1)
      local art = artFor(g.id)
      c.art:SetShown(art ~= nil)
      if art then
        c.art:SetTexture(art)
        c.art:SetTexCoord(0, 1, 0.22, 0.72)
        c.art:SetVertexColor(0.78, 0.78, 0.78)
      end
      c.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], lit and 0.75 or 0)
      c.iconF.icon:SetTexture(FX.Icon(g.icon))
      c.name:SetText(g.name)
      c.name:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
      c.stats:SetText(statLine(g))
      if lit then c.badge:Set("PLAYING", GOLDC, { 0.22, 0.15, 0.02 })
      elseif isNew(g.id) then c.badge:Set("NEW", { 0.42, 0.78, 0.29 }, { 0.06, 0.18, 0.03 })
      else c.badge:Set(nil) end
      if F[g.id] then c.fav.t:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3], 1) else c.fav.t:SetVertexColor(1, 1, 1, 0.4) end
    end
  end
  self.catTitle:SetText("|cfff3ead6" .. cat.name .. "|r")
  self.catCount:SetText(#list == 1 and "1 game" or (#list .. " games"))
  local q = self.search:GetText() ~= ""
  self.noGames:SetShown(#list == 0)
  self.noGames:SetText(q and "No games match that search." or (cat.empty or "No games here yet."))
  self.pageText:SetText(pages > 1 and ("Page " .. self.gamePage .. " of " .. pages) or "")
  self.pagePrev:SetShown(pages > 1)
  self.pageNext:SetShown(pages > 1)
  self.pagePrev:SetEnabled(self.gamePage > 1)
  self.pageNext:SetEnabled(self.gamePage < pages)
end

---------------------------------------------------------------------------
-- My table: find a house, join, deposit and cash out
---------------------------------------------------------------------------

local HOST_ROWS = 6

function L:BuildTable(p)
  -- not seated
  local find = CreateFrame("Frame", nil, p)
  find:SetAllPoints()
  self.findPanel = find
  local h = text(find, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eFind a house|r")
  local note = text(find, FRIZ, 10, "")
  note:SetPoint("TOPLEFT", 16, -38)
  note:SetWidth(W - 80)
  note:SetJustifyH("LEFT")
  note:SetTextColor(0.85, 0.85, 0.85)
  note:SetText("A house is a player who banks the games with their own gold. Houses never advertise in public chat (that's against the rules);"
    .. " search your guild and group, or ask a friend for their name.")
  local search = skinButton(find, "SEARCH GUILD & GROUP", 180, 26, function()
    if not ns.FindHosts() then ns.Print("You're not in a guild or group. Join one, or enter a host's name.") end
  end, { 0.55, 0.3, 0.08 })
  search:SetPoint("TOPLEFT", 16, -72)
  self.hostRows = {}
  for i = 1, HOST_ROWS do
    local r = CreateFrame("Frame", nil, find)
    r:SetSize(W - 90, 26)
    r:SetPoint("TOPLEFT", 16, -106 - (i - 1) * 28)
    r.bg = box(r, "BACKGROUND", "ui_round", 8)
    r.bg:SetColor(1, 1, 1, 0.04)
    r.name = text(r, FRIZ, 11, "OUTLINE")
    r.name:SetPoint("LEFT", 8, 0)
    r.info = text(r, FRIZ, 10, "OUTLINE")
    r.info:SetPoint("LEFT", 170, 0)
    r.info:SetWidth(W - 90 - 170 - 100)
    r.info:SetJustifyH("LEFT")
    if r.info.SetWordWrap then r.info:SetWordWrap(false) end
    r:EnableMouse(true)
    r:SetScript("OnEnter", function() L.HostTooltip(r) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.join = skinButton(r, "SIT DOWN", 90, 20, function() if r.host then ns.Invite(r.host) end end, { 0.15, 0.5, 0.15 })
    r.join:SetPoint("RIGHT", -4, 0)
    self.hostRows[i] = r
  end
  self.noHosts = text(find, FRIZ, 10, "OUTLINE")
  self.noHosts:SetPoint("TOPLEFT", 24, -112)
  local by = text(find, FRIZ, 11, "OUTLINE")
  by:SetPoint("BOTTOMLEFT", 16, 58)
  by:SetText("Host's name:")
  local nb = editBox(find, 160)
  nb:SetPoint("LEFT", by, "RIGHT", 10, 0)
  self.hostName = nb
  local join = skinButton(find, "SIT DOWN", 90, 22, function()
    local n = nb:GetText()
    if n == "" and UnitIsPlayer("target") then n = ns.UnitFull("target") end
    local full = ns.FullName(n)
    if not full then return ns.Print("Enter a name or target the host.") end
    nb:SetText(ns.DisplayName(full)) -- show the name we actually ask
    ns.Invite(full)
  end, { 0.15, 0.5, 0.15 })
  join:SetPoint("LEFT", nb, "RIGHT", 8, 0)
  tooltip(join, "Sit down", "Leave the name empty to use your target.")
  local prac = skinButton(find, "PRACTICE TABLE (PRETEND GOLD)", 230, 26, function()
    ns.StartPractice()
    ns.Fire("TOGGLE_UI", true)
  end, { 0.15, 0.45, 0.6 })
  prac:SetPoint("BOTTOMLEFT", 16, 18)

  -- seated
  local at = CreateFrame("Frame", nil, p)
  at:SetAllPoints()
  self.atPanel = at
  self.atTitle = text(at, MORPH, 20, "")
  self.atTitle:SetPoint("TOPLEFT", 16, -12)
  self.atInfo = text(at, FRIZ, 11, "OUTLINE")
  self.atInfo:SetPoint("TOPLEFT", 16, -44)
  self.atInfo:SetJustifyH("LEFT")
  self.atInfo:SetSpacing(4)
  local open = skinButton(at, "OPEN THE MACHINE", 150, 26, function() ns.Fire("TOGGLE_UI", true) L.frame:Hide() end, { 0.55, 0.3, 0.08 })
  open:SetPoint("TOPRIGHT", -16, -12)

  local dl = text(at, FRIZ, 11, "OUTLINE")
  dl:SetPoint("TOPLEFT", 16, -170)
  dl:SetText("|cffe0b75aAmount|r")
  self.amt = {}
  local prev = dl
  for i, unit in ipairs({ "g", "s", "c" }) do
    local eb = editBox(at, i == 1 and 70 or 30, true, i == 1 and 7 or 2)
    eb:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    local u = text(at, FRIZ, 10, "OUTLINE")
    u:SetPoint("LEFT", eb, "RIGHT", 3, 0)
    u:SetText(unit)
    self.amt[i] = eb
    prev = u
  end
  local function amount()
    local b = L.amt
    return (tonumber(b[1]:GetText()) or 0) * GOLD + (tonumber(b[2]:GetText()) or 0) * 100 + (tonumber(b[3]:GetText()) or 0)
  end
  self.depTrade = skinButton(at, "DEPOSIT BY TRADE", 150, 24, function() ns.ConfirmDeposit(amount(), ns.RequestDeposit) end, { 0.15, 0.5, 0.15 })
  self.depTrade:SetPoint("TOPLEFT", 16, -202)
  tooltip(self.depTrade, "Deposit by trade", "Instant. Stand next to the host (target or group with them).")
  self.depMail = skinButton(at, "DEPOSIT BY MAIL", 150, 24, function() ns.ConfirmDeposit(amount(), ns.MailDeposit) end, { 0.15, 0.4, 0.3 })
  self.depMail:SetPoint("LEFT", self.depTrade, "RIGHT", 8, 0)
  tooltip(self.depMail, "Deposit by mail", "Works from any mailbox. Gold mail can take up to an hour; it's credited when the house collects it.")
  self.cashTrade = skinButton(at, "CASH OUT BY TRADE", 150, 24, function() ns.RequestCashout("trade") end, { 0.55, 0.45, 0.1 })
  self.cashTrade:SetPoint("TOPLEFT", 16, -234)
  self.cashMail = skinButton(at, "CASH OUT BY MAIL", 150, 24, function() ns.RequestCashout("mail") end, { 0.5, 0.4, 0.15 })
  self.cashMail:SetPoint("LEFT", self.cashTrade, "RIGHT", 8, 0)
  self.rejoin = skinButton(at, "REJOIN", 100, 24, function() ns.Resume() end, { 0.15, 0.5, 0.15 })
  self.rejoin:SetPoint("LEFT", ns.TABLE_MAIL and self.depMail or self.depTrade, "RIGHT", 8, 0)
  -- table gold moves by trade only (Core.lua ns.TABLE_MAIL)
  self.depMail:SetShown(ns.TABLE_MAIL)
  self.cashMail:SetShown(ns.TABLE_MAIL)
  local leave = skinButton(at, "LEAVE TABLE", 110, 24, function() FX.Voice(UI.game, "bye", true) ns.EndSession() end, { 0.5, 0.12, 0.1 })
  leave:SetPoint("BOTTOMRIGHT", -16, 18)
  -- both books side by side, the automatic check, and corrections (Dispute.lua)
  self.books = skinButton(at, "BOOKS", 90, 24, function()
    local s = ns.db.session
    if s and not s.practice then ns.OpenDispute(s.partner, "P") end
  end, { 0.3, 0.3, 0.45 })
  self.books:SetPoint("RIGHT", leave, "LEFT", -8, 0)
  tooltip(self.books, "Compare books", "Your book and the house's side by side: where they differ, what the automatic check fixed, and a correction to ask for. Corrections only count when both addons accept them.")
  self.atHelp = text(at, FRIZ, 10, "")
  self.atHelp:SetPoint("BOTTOMLEFT", 16, 22)
  self.atHelp:SetWidth(W - 220)
  self.atHelp:SetJustifyH("LEFT")
  self.atHelp:SetTextColor(0.8, 0.8, 0.8)
  self.atHelp:SetText("Your balance lives with the house until you cash out. If you leave with gold still there, your account stays open:"
    .. " sit back down any time, or cash out, even unseated or while the host is offline. Every spin is checked against the host's seed commitment.")
end

function L:RefreshTable()
  local s = S()
  self.findPanel:SetShown(not s)
  self.atPanel:SetShown(s ~= nil)
  if not s then
    local list = {}
    -- houses on another faction or realm can't be traded with: not listed
    for name, h in pairs(ns.hostsFound or {}) do
      if ns.SameWorld(h.world) then list[#list + 1] = { name = name, h = h } end
    end
    table.sort(list, function(a, b) return (a.h.risk or 0) > (b.h.risk or 0) end)
    for i = 1, HOST_ROWS do
      local r, e = self.hostRows[i], list[i]
      r:SetShown(e ~= nil)
      if e then
        r.host = e.name
        r.name:SetText("|cffffffff" .. ns.ShortName(e.name) .. "|r")
        -- what we know of this host: unpaid cash-outs on the debt board, or no history with us yet
        local note = ""
        local d = ns.Board and ns.Board.ForHost(e.name)
        local st, via
        if ns.Community then st, via = ns.Community.StatsFor(e.name) else st = ns.db.hostStats and ns.db.hostStats[e.name] end
        local lvl = ns.Community and ns.Community.Level(e.name)
        if d and d.owed > 0 then
          note = ("  |cffff4040owes %s to %d player%s (unpaid %s)|r"):format(ns.Money(d.owed, true), d.players, d.players == 1 and "" or "s", ns.Board.Ago(d.since or 0))
        elseif d and d.disputed > 0 then
          note = ("  |cffffd100%d disputed payout%s|r"):format(d.disputed, d.disputed == 1 and "" or "s")
        elseif d and d.unconfirmed > 0 then
          note = "  |cffff8040unconfirmed debt claim|r"
        elseif not st then
          note = "  |cffaaaaaanew to you|r"
        else
          note = "  |cff9a927e" .. (via and ("as " .. ns.ShortName(via) .. ": ") or "") .. L.Reputation(st, true) .. "|r"
        end
        if lvl then note = ("  |cff9a927elvl %d|r"):format(lvl) .. note end
        -- a recent key rotation, or a key nobody's old key vouched for, shows by the name
        local kn = ns.Fair.KeyNote(e.name)
        if kn ~= "" then
          note = ("  |cff%s%s|r"):format(kn == "signing key contested" and "ff4040" or (kn == "new key, unverified" and "ffd100" or "9a927e"), kn) .. note
        end
        r.rep = { st = st, d = d }
        local hr = e.h.risk or ns.RiskFromBase(e.h.maxBet)
        local top = ns.HouseTopPayout(hr, e.h.cap)
        local nPlay = ns.PlayableGames(hr, e.h.cap)
        r.info:SetText(("%s  |cffaaaaaa-|r %s |cffaaaaaa(pays up to|r |cffffd700%s|r|cffaaaaaa)|r%s"):format(e.h.free > 0 and ("|cff40ff40" .. e.h.free .. " seats free|r") or "|cffff4040full|r",
          nPlay == 0 and "|cffff4040no games playable|r" or (nPlay < #ns.GAME_ORDER and ("|cffffd100" .. nPlay .. " of " .. #ns.GAME_ORDER .. " games|r") or ("|cffffffffall " .. nPlay .. " games|r")),
          ns.ShortGold(top), note))
        r.join:SetEnabled(e.h.free > 0)
      end
    end
    self.noHosts:SetText(#list == 0 and "|cffaaaaaaNo houses found yet. Search, or enter a name below.|r" or "")
    return
  end
  local mailing = 0
  for _, m in ipairs(s.mailSent or {}) do mailing = mailing + m.amount end
  self.atTitle:SetText(s.practice and "|cff40c0ffPractice table|r" or ("|cfff2c14eThe house of " .. ns.ShortName(s.partner) .. "|r"))
  local state = s.practice and "|cff40c0ffpretend gold|r" or (s.seated and "|cff40ff40seated|r"
    -- seated == false: the house stood us up or turned us away; nil: waiting on its answer after a reload
    or (s.seated == false and ("|cffff8040not seated|r |cffaaaaaa- %s. Your balance stays with them: REJOIN to ask for a seat, or cash out.|r"):format(s.standReason or "the house closed your seat"))
    or "|cffff8040not seated - reconnecting|r")
  -- the max bet and the most one spin can pay, for the machine you're on
  local gmeta = ns.GAMES[ns.UI and ns.UI.game] or ns.GAMES[ns.GAME_ORDER[1]]
  local gMax = ns.SeatGameMax(s, gmeta.id)
  self.atInfo:SetText(("Status: %s\nBalance: %s%s\nMax bet: %s  |cffaaaaaa(%s: top win %dx, pays up to|r |cffffd700%s|r|cffaaaaaa)|r\nSpins: %d   %s"):format(state, money(s.balance),
    mailing > 0 and ("   |cffe0b75a(+" .. ns.Money(mailing, true) .. " in the mail)|r") or "",
    money(gMax), gmeta.name, gmeta.engine.MAX_WIN_X, ns.ShortGold(ns.MaxPayout(gmeta.id, gMax)), s.nonce,
    s.verified and "|cff40ff40every seed verified|r" or "|cffff2020FAIRNESS CHECK FAILED - cash out|r")
    .. (s.mismatch and ("\n|cffffd040Checking your balance with the house: it says " .. ns.Money(s.mismatch, true) .. "|r") or "")
    .. (s.payWait and ("\n|cffffd040PAY OUT of " .. ns.Money(s.payWait.amount, true) .. " received: " .. (s.payWait.told and "the house hasn't booked it (the host can propose booking it; you accept)" or "waiting for the house to book it") .. "|r") or "")
    .. (s.dispute and ("\n|cffff4040FROZEN: your books disagree (%s). The house says %s, you have %s. No play, deposits or payouts until you both agree on a correction.|r"):format(
      s.dispute.why or "", ns.Money(s.dispute.host, true), ns.Money(s.dispute.mine, true)) or "")
    .. (s.hostOffline and "\n|cffaaaaaaThe house is offline right now.|r" or "")
    .. (ns.TradeWatch and not s.practice and ns.TradeWatch.Line(s.partner) and ("\n" .. ns.TradeWatch.Line(s.partner)) or "")
    .. (function()
      local amt, req = ns.Board.Requested(s.partner)
      if not req or s.practice then return "" end
      return ("\n|cffe0b75aCash-out asked %s:|r %s"):format(ns.Money(amt, true), ns.Board.DeliveryLine(req, s.partner))
    end)())
  local real = not s.practice
  self.depMail:SetEnabled(real and ns.MailOpen())
  self.cashMail:SetEnabled(real and s.balance > 0)
  self.cashTrade:SetEnabled(s.balance > 0)
  self.rejoin:SetShown(real and not s.seated)
  if self.books then
    self.books:SetShown(real)
    if self.books.SetLit then self.books:SetLit(s.dispute ~= nil) end
  end
end

---------------------------------------------------------------------------
-- My house: open/close, the money, accounts, live feed
---------------------------------------------------------------------------

local ACCT_ROWS = 7
local WATCH_ICON = { "Interface\\Icons\\INV_Misc_Spyglass_02", "Interface\\Icons\\INV_Misc_Spyglass_03", "Interface\\Icons\\INV_Misc_Eye_01" }

-- Seat portraits: the player's real portrait when the client can see them (target,
-- mouseover, party or raid), else their class circle once we've seen their class,
-- else a blank portrait. Names in class colour. Cosmetic only, kept for the session.
local classOf = {}
L.classOf = classOf
local function unitFor(name)
  local u = ns.Models and ns.Models.UnitFor(name)
  if u ~= "player" then return u end
end
function L.SeatLook(name)
  local u = unitFor(name)
  if u and UnitClass then
    local _, cls = UnitClass(u)
    if cls then classOf[name] = cls end
  end
  return u, classOf[name]
end
function L.ClassColor(cls)
  local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
  if not c then return "ffffffff" end
  return c.colorStr or ("ff%02x%02x%02x"):format(floor(c.r * 255), floor(c.g * 255), floor(c.b * 255))
end
local TICK = {
  ready = "Interface\\RaidFrame\\ReadyCheck-Ready",
  waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
  frozen = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}
L.TICK = TICK
local function setPortrait(r, name)
  local u, cls = L.SeatLook(name)
  local p = r.portrait
  if u and SetPortraitTexture then
    p:SetTexCoord(0, 1, 0, 1)
    SetPortraitTexture(p, u)
    return
  end
  local co = cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
  if co then
    p:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    p:SetTexCoord(co[1], co[2], co[3], co[4])
  else
    p:SetTexture("Interface\\CharacterFrame\\TempPortrait")
    p:SetTexCoord(0, 1, 0, 1)
  end
end

function L:BuildHouse(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eYour house|r")
  self.openBtn = skinButton(p, "OPEN HOUSE", 120, 24, function() ns.SetHouseOpen(not (house().open and ns.db.allowHosting)) L:Refresh() end)
  self.openBtn:SetPoint("TOPRIGHT", -16, -10)
  tooltip(self.openBtn, "Open / close", "While open, players with the addon can ask for a seat (you approve each new player unless auto-seat is on in Settings). Closing stands everyone up; their balances stay on the books.")
  -- pay the cash-outs players asked for, oldest first, one trade at a time
  self.payNextBtn = skinButton(p, "PAY NEXT", 120, 24, function() ns.HousePayNext() L:Refresh() end, { 0.2, 0.5, 0.25 })
  self.payNextBtn:SetPoint("RIGHT", self.openBtn, "LEFT", -8, 0)
  tooltip(self.payNextBtn, "Pay next", "Offers the oldest cash-out a player asked for by trade and opens the trade with them (target them or group up, and stand close). Their addon must accept before the gold goes in. Books that disagree are frozen and skipped.")
  self.money = text(p, FRIZ, 11, "OUTLINE")
  self.money:SetPoint("TOPLEFT", 16, -42)
  self.money:SetJustifyH("LEFT")
  self.money:SetWidth(W - 80)
  self.money:SetSpacing(3)
  self.moneyWarn = text(p, FRIZ, 10, "OUTLINE")
  self.moneyWarn:SetPoint("TOPLEFT", 16, -96)
  self.moneyWarn:SetWidth(W - 80)
  self.moneyWarn:SetJustifyH("LEFT")

  -- balance and cash-out asked are separate columns (owner, 2026-12-08)
  local cols = { { "PLAYER", 44, 76 }, { "STATUS", 122, 78 }, { "BALANCE", 202, 76 }, { "CASH-OUT ASKED", 280, 96 }, { "SPINS", 378, 36 }, { "HOUSE NET", 416, 90 } }
  for _, c in ipairs(cols) do
    local t = text(p, BOLD, 9, "")
    t:SetPoint("TOPLEFT", 14 + c[2], -114)
    t:SetText("|cffe0b75a" .. c[1] .. "|r")
  end
  self.acctRows = {}
  for i = 1, ACCT_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 70, 24)
    r:SetPoint("TOPLEFT", 14, -128 - (i - 1) * 26)
    r.bg = box(r, "BACKGROUND", "ui_round", 8)
    r.bg:SetColor(1, 1, 1, 0.04)
    -- round portrait, status tick, and a thin live bar: this seat's spins (length)
    -- and the house's net with them (green up, red down)
    r.portrait = r:CreateTexture(nil, "ARTWORK")
    r.portrait:SetSize(22, 22)
    r.portrait:SetPoint("LEFT", 2, 0)
    r.tick = r:CreateTexture(nil, "OVERLAY")
    r.tick:SetSize(14, 14)
    r.tick:SetPoint("LEFT", 26, 0)
    r.bar = r:CreateTexture(nil, "BORDER")
    r.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    r.bar:SetHeight(2)
    r.bar:SetPoint("BOTTOMLEFT", 44, 1)
    r.bar:Hide()
    r.cells = {}
    for k, c in ipairs(cols) do
      local t = text(r, FRIZ, 10, "OUTLINE")
      t:SetPoint("LEFT", c[2], 0)
      t:SetWidth(c[3])
      t:SetJustifyH("LEFT")
      if t.SetWordWrap then t:SetWordWrap(false) end
      r.cells[k] = t
    end
    r.trade = skinButton(r, "TRADE", 54, 18, function() ns.HousePayout(r.acct) end, { 0.55, 0.45, 0.1 })
    r.trade:SetPoint("RIGHT", ns.TABLE_MAIL and -124 or -68, 0)
    tooltip(r.trade, "Pay by trade", "Offers them a payout of what they asked for (or their whole balance) and opens a trade. It's filled in once their addon accepts. Stand next to them.")
    r.mail = skinButton(r, "MAIL", 50, 18, function() ns.MailPayout(r.acct) end, { 0.5, 0.4, 0.15 })
    r.mail:SetPoint("RIGHT", -68, 0)
    tooltip(r.mail, "Pay by mail", "Mails them their balance. You must be at a mailbox; postage is 30c.")
    r.mail:SetShown(ns.TABLE_MAIL)
    r.books = skinButton(r, "BOOKS", 54, 18, function() ns.OpenDispute(r.acct, "H") end, { 0.3, 0.3, 0.45 })
    r.books:SetPoint("RIGHT", ns.TABLE_MAIL and -180 or -124, 0)
    tooltip(r.books, "Compare books", "Your book of this player and theirs side by side: where they differ, what the automatic check fixed, and buttons to offer a correction (it counts only once their addon accepts).")
    r.kick = skinButton(r, "STAND UP", 62, 18, function() ns.HouseUnseat(r.acct, "the house stood you up") end, { 0.5, 0.12, 0.1 })
    r.kick:SetPoint("RIGHT", -2, 0)
    tooltip(r.kick, "Stand them up", "Frees the seat. Their balance stays on your books until you pay it.")
    -- WATCH: this seat's spins played on your machine as they land (display only)
    r.watch = skinButton(r, "", 22, 18, function() L:ToggleWatch(r.acct) end, { 0.2, 0.32, 0.45 })
    r.watch:SetPoint("RIGHT", ns.TABLE_MAIL and -236 or -180, 0)
    r.watch.icon = r.watch:CreateTexture(nil, "ARTWORK")
    r.watch.icon:SetSize(14, 14)
    r.watch.icon:SetPoint("CENTER", 0, 0)
    r.watch.icon:SetTexture(FX.Icon(WATCH_ICON))
    r.watch.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tooltip(r.watch, "Watch this seat", "Plays this player's spins on your machine as they land, with their bet and balance."
      .. " Your client already works out every spin at your house, so nothing extra is sent. You only watch: you can't spin, bet or move gold for them,"
      .. " and hosting carries on as normal. Click again (or STOP) to stop.")
    self.acctRows[i] = r
  end
  self.noAccts = text(p, FRIZ, 10, "OUTLINE")
  self.noAccts:SetPoint("TOPLEFT", 26, -134)
  self.acctPrev = skinButton(p, "<", 24, 20, function() L.acctPage = max(1, (L.acctPage or 1) - 1) L:RefreshHouse() end)
  self.acctPrev:SetPoint("TOPLEFT", 16, -314)
  self.acctNext = skinButton(p, ">", 24, 20, function() L.acctPage = (L.acctPage or 1) + 1 L:RefreshHouse() end)
  self.acctNext:SetPoint("LEFT", self.acctPrev, "RIGHT", 6, 0)
  self.acctPageText = text(p, FRIZ, 10, "OUTLINE")
  self.acctPageText:SetPoint("LEFT", self.acctNext, "RIGHT", 8, 0)
  self.collect = skinButton(p, "COLLECT MAIL DEPOSITS", 180, 22, function() ns.CollectNextDeposit() end, { 0.15, 0.5, 0.15 })
  self.collect:SetPoint("TOPRIGHT", -16, -312)
  self.collect:SetShown(ns.TABLE_MAIL)
  local tidy = skinButton(p, "CLEAR SETTLED", 110, 22, function() ns.HouseTidy() end, { 0.3, 0.3, 0.3 })
  tidy:SetPoint("RIGHT", self.collect, "LEFT", -8, 0)
  tooltip(tidy, "Clear settled accounts", "Removes accounts that are standing and owed nothing.")

  local fh = text(p, BOLD, 9, "")
  fh:SetPoint("TOPLEFT", 16, -344)
  fh:SetText("|cffe0b75aLIVE FEED|r")
  self.feedText = text(p, FRIZ, 10, "")
  self.feedText:SetPoint("TOPLEFT", 16, -358)
  self.feedText:SetWidth(W - 80)
  self.feedText:SetJustifyH("LEFT")
  self.feedText:SetJustifyV("TOP")
  self.feedText:SetSpacing(2)
  self.feedText:SetHeight(60)
  if self.feedText.SetMaxLines then self.feedText:SetMaxLines(5) end
  self.feedText:SetTextColor(0.85, 0.85, 0.85)
end

-- Which games a seat can play at this risk: every game whose top win the seat's share
-- covers at the smallest bet. Names the playable ones (or their top-win limit, when
-- there are many) and what per-seat risk opens the next game.
function L.PlayableLine(risk, cap)
  local n, ids = ns.PlayableGames(risk, cap)
  local total = 0 -- games banked by the house (player-vs-player ones risk none of its gold)
  for _, id in ipairs(ns.GAME_ORDER) do if not ns.GAMES[id].pvp then total = total + 1 end end
  if n == total then return ("|cff40ff40All %d games playable at this bankroll.|r"):format(total) end
  local names, topX = {}, 0
  for _, id in ipairs(ids) do
    names[#names + 1] = ns.GAMES[id].name
    topX = math.max(topX, ns.Game(id).MAX_WIN_X or 0)
  end
  -- the next game to open: the shut one with the smallest top win
  local nextId, nextX
  for _, id in ipairs(ns.GAME_ORDER) do
    local X = ns.Game(id).MAX_WIN_X or ns.REF_X
    if not ns.GAMES[id].pvp and ns.GameMaxBet(id, risk, cap) < ns.BET_LADDER[1] and (not nextX or X < nextX) then nextId, nextX = id, X end
  end
  local more = nextId and (" |cffaaaaaaNext: %s (%dx) at %s per seat.|r"):format(ns.GAMES[nextId].name, nextX,
    ns.Money((nextX - 1) * ns.BET_LADDER[1], true)) or ""
  if n == 0 then return "|cffff4040No games playable: your bankroll can't cover any top win at the smallest bet.|r" .. more end
  local which = n <= 5 and table.concat(names, ", ") or ("every game paying up to " .. topX .. "x")
  return ("|cffffd100%d of %d games playable:|r %s.%s"):format(n, total, which, more)
end

-- The live bar under a seat: length = its spins against the busiest seat's, colour =
-- the house's net with it. Returns the width and colour (for tests).
function L.SeatBar(r, a, topSpins, width)
  local spins = a.spins or 0
  if spins <= 0 then r.bar:Hide() return 0 end
  local net = (a.wagered or 0) - (a.won or 0)
  local w = max(2, floor(width * spins / max(topSpins, 1)))
  r.bar:SetWidth(w)
  if net >= 0 then r.bar:SetVertexColor(0.25, 0.9, 0.3, 0.8) else r.bar:SetVertexColor(1, 0.3, 0.25, 0.8) end
  r.bar:Show()
  return w, net >= 0 and "up" or "down"
end

function L:RefreshHouse()
  local hs = house()
  local open = hs.open and ns.db.allowHosting
  self.openBtn.text:SetText(open and "CLOSE HOUSE" or "OPEN HOUSE")
  self.openBtn:SetLit(open)
  do
    local nextName, nextAmt, waiting = ns.HouseNextCashout(hs)
    self.payNextBtn.text:SetText(waiting > 0 and ("PAY NEXT (" .. waiting .. ")") or "PAY NEXT")
    self.payNextBtn:SetEnabled(waiting > 0)
    self.payNextBtn:SetLit(waiting > 0)
    self.payNextBtn.next = nextName and (ns.ShortName(nextName) .. ": " .. ns.Money(nextAmt)) or nil
  end
  local owed, risk = ns.HouseOwed(hs), ns.HouseRiskable(hs)
  local seated = ns.HouseSeated(hs)
  local gold = GetMoney()
  local seatRisk = ns.HouseSeatRisk(hs, { seated = seated > 0 })
  local topPay = ns.HouseTopPayout(seatRisk, hs.maxBetCap)
  local biggest, bigGame = ns.BiggestMaxBet(seatRisk, hs.maxBetCap)
  local capped = (hs.maxBetCap or 0) > 0 and biggest >= hs.maxBetCap
  local asked = ns.HouseAsked(hs)
  self.money:SetText(("|cffe0b75aYour gold|r  %s      |cffe0b75aPlayers' balances|r  %s |cffaaaaaa(never risked)|r      |cffe0b75aCash-out asked|r  %s\n"
    .. "|cffe0b75aBankroll at risk|r  %s%s      |cffe0b75aSeats|r  %d / %d      |cffe0b75aPer seat|r  %s\n"
    .. "|cffe0b75aBiggest max bet|r  %s %s      |cffe0b75aBiggest payout|r  %s"):format(
    money(gold), money(owed), asked > 0 and money(asked) or "|cffaaaaaanone|r", money(risk), (hs.bankroll or 0) > 0 and (" |cffaaaaaa(limit " .. ns.Money(hs.bankroll, true) .. ")|r") or "",
    seated, hs.seats, money(seatRisk),
    money(biggest), capped and "|cffaaaaaa(your cap)|r" or (bigGame and ("|cffaaaaaa(" .. ns.GAMES[bigGame].name .. ", auto)|r") or "|cffaaaaaa(auto)|r"),
    money(topPay)))
  -- the short-of-gold warning wins the line below; otherwise it says which games seats can play
  self.moneyWarn:SetText(gold < asked and "|cffff2020You hold less gold than players have asked to cash out. Top up, then pay them.|r"
    or gold < owed and "|cffffa040You hold less gold than your players' balances. Top up before anyone cashes out.|r"
    or L.PlayableLine(seatRisk, hs.maxBetCap))

  local list = {}
  for name, a in pairs(hs.accounts) do list[#list + 1] = a end
  table.sort(list, function(a, b)
    if (a.seated and 1 or 0) ~= (b.seated and 1 or 0) then return a.seated end
    return a.balance > b.balance
  end)
  local pages = max(1, math.ceil(#list / ACCT_ROWS))
  self.acctPage = min(max(self.acctPage or 1, 1), pages)
  local first = (self.acctPage - 1) * ACCT_ROWS
  local topSpins = 1
  for _, a in ipairs(list) do topSpins = max(topSpins, a.spins or 0) end
  for i = 1, ACCT_ROWS do
    local r, a = self.acctRows[i], list[first + i]
    r:SetShown(a ~= nil)
    if a then
      r.acct = a.name
      local net = (a.wagered or 0) - (a.won or 0)
      setPortrait(r, a.name)
      r.cells[1]:SetText("|c" .. L.ClassColor(classOf[a.name]) .. ns.ShortName(a.name) .. "|r" .. (ns.TradeWatch and ns.TradeWatch.Tag(a.name) or ""))
      local st = a.settle
      r.tick:SetTexture(a.dispute and TICK.frozen or (a.seated and not a.pending) and TICK.ready or a.seated and TICK.waiting or nil)
      r.tick:SetShown((a.dispute or a.seated) and true or false)
      r.portrait:SetDesaturated(not a.seated)
      L.SeatBar(r, a, topSpins, W - 70 - 44 - 250)
      r.cells[2]:SetText(a.dispute and "|cffff4040FROZEN|r" or st and st.state == "offered" and "|cffffd040fix offered|r"
        or st and st.state == "disputed" and "|cffff8040disputed|r"
        or st and st.state == "booked" and "|cffffd040fix unconfirmed|r"
        or ((a.seated and (a.pending and "|cffe0b75aspinning|r" or "|cff40ff40seated|r") or "|cff888888away|r")
        .. ((a.mailExpected or 0) > 0 and " |cff80c0ff(mail)|r" or "")))
      r.cells[3]:SetText(money(a.balance))
      r.cells[4]:SetText(a.cashRequest and ("|cffe0b75a" .. ns.Money(min(a.cashRequest.amount or 0, a.balance), true) .. "|r") or "|cff666666-|r")
      r.cells[5]:SetText(tostring(a.spins or 0))
      r.cells[6]:SetText((net >= 0 and "|cff40ff40+" or "|cffff4040-") .. ns.Money(math.abs(net), true) .. "|r")
      r.trade:SetEnabled(a.balance > 0)
      r.mail:SetEnabled(a.balance > 0 and ns.MailOpen())
      r.kick:SetEnabled(a.seated)
      r.watch:SetLit(ns.HouseWatching == a.name)
    end
  end
  self.noAccts:SetText(#list == 0 and "|cffaaaaaaNobody has played at your house yet. Open it and tell your friends your name.|r" or "")
  self.acctPrev:SetShown(pages > 1)
  self.acctNext:SetShown(pages > 1)
  self.acctPageText:SetText(pages > 1 and ("Page " .. self.acctPage .. " of " .. pages) or "")
  local deps = ns.MailDeposits()
  local total = 0
  for _, d in ipairs(deps) do total = total + d.money end
  self.collect:SetEnabled(#deps > 0)
  self.collect.text:SetText(#deps > 0 and ("COLLECT " .. #deps .. " (" .. ns.Money(total, true) .. ")") or (ns.MailOpen() and "NO MAIL DEPOSITS" or "AT A MAILBOX: COLLECT"))
  local lines = {}
  for i = 1, min(5, #(hs.feed or {})) do
    local e = hs.feed[i]
    lines[#lines + 1] = "|cff888888" .. date("%H:%M", e.t) .. "|r  " .. e.text
  end
  self.feedText:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff888888Quiet... for now.|r")
end

---------------------------------------------------------------------------
-- History
---------------------------------------------------------------------------

local HIST_LINES = 26
local SPIN_ROWS = 15

function L:BuildHistory(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eHistory|r")
  local hsub = text(p, FRIZ, 11, "")
  hsub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  hsub:SetText("|cff9a927eEvery deposit, spin, seed and payout, newest first|r")
  self.histLines = {}
  for i = 1, HIST_LINES do
    local t = text(p, FRIZ, 10, "")
    t:SetPoint("TOPLEFT", 20, -48 - (i - 1) * 16)
    t:SetWidth(W - 80)
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    t:SetTextColor(0.85, 0.85, 0.85)
    self.histLines[i] = t
  end
  self.histNewer = skinButton(p, "NEWER", 70, 20, function() L.histPage = max(1, (L.histPage or 1) - 1) L:RefreshHistory() end)
  self.histNewer:SetPoint("BOTTOMRIGHT", -94, 10)
  self.histOlder = skinButton(p, "OLDER", 70, 20, function() L.histPage = (L.histPage or 1) + 1 L:RefreshHistory() end)
  self.histOlder:SetPoint("BOTTOMRIGHT", -16, 10)
  self.histPageText = text(p, FRIZ, 10, "OUTLINE")
  self.histPageText:SetPoint("BOTTOMLEFT", 16, 14)
  self.histSub = hsub

  -- the spin checker: every spin kept with its seed and your secret, to work out again
  self.histMode = skinButton(p, "SPIN CHECKER", 120, 22, function()
    L.histSpins = not L.histSpins
    L.histPage = 1
    if L.verifyPanel then L.verifyPanel:Hide() end
    L:RefreshHistory()
  end, { 0.2, 0.45, 0.2 })
  self.histMode:SetPoint("TOPRIGHT", -16, -12)
  tooltip(self.histMode, "Spin checker", "Every spin you play is kept with the house's seed and your own secret. CHECK works it out again on your PC"
    .. " and shows each step of the proof; REPLAY plays it again on the machine, with the proof, your bet and your balance beside it.")
  self.spinRows = {}
  for i = 1, SPIN_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 70, 24)
    r:SetPoint("TOPLEFT", 14, -46 - (i - 1) * 27)
    r.bg = box(r, "BACKGROUND", "ui_round", 8)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.t = text(r, FRIZ, 10, "")
    r.t:SetPoint("LEFT", 8, 0)
    r.t:SetWidth(W - 250)
    r.t:SetJustifyH("LEFT")
    if r.t.SetWordWrap then r.t:SetWordWrap(false) end
    r.check = skinButton(r, "CHECK", 62, 18, function() if r.rec then L:ShowVerify(r.rec) end end, { 0.2, 0.45, 0.2 })
    r.check:SetPoint("RIGHT", -72, 0)
    r.replay = skinButton(r, "REPLAY", 62, 18, function() if r.rec then L:ReplaySpin(r.rec) end end, { 0.45, 0.32, 0.1 })
    r.replay:SetPoint("RIGHT", -4, 0)
    -- the whole line opens the proof, not just CHECK
    r:EnableMouse(true)
    r:SetScript("OnMouseUp", function() if r.rec then L:ShowVerify(r.rec) end end)
    r:SetScript("OnEnter", function() if r.rec then r.bg:SetColor(1, 1, 1, 0.1) end end)
    r:SetScript("OnLeave", function() r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05) end)
    r:Hide()
    self.spinRows[i] = r
  end
  -- the proof for one spin
  local v = CreateFrame("Frame", nil, p)
  v:SetPoint("TOPLEFT", 8, -40)
  v:SetPoint("BOTTOMRIGHT", -8, 40)
  v:SetFrameLevel(p:GetFrameLevel() + 20)
  v:EnableMouse(true)
  v.bg = box(v, "BACKGROUND", "ui_round", 10)
  v.bg:SetColor(0.06, 0.06, 0.07, 0.97)
  v.title = text(v, SEMI, 12, "")
  v.title:SetPoint("TOPLEFT", 14, -12)
  v.title:SetWidth(W - 110)
  v.title:SetJustifyH("LEFT")
  v.body = text(v, FRIZ, 10, "")
  v.body:SetPoint("TOPLEFT", 14, -36)
  v.body:SetWidth(W - 110)
  v.body:SetJustifyH("LEFT")
  v.body:SetSpacing(3)
  v.close = skinButton(v, "CLOSE", 70, 20, function() v:Hide() end)
  v.close:SetPoint("BOTTOMRIGHT", -12, 10)
  v.replay = skinButton(v, "REPLAY", 70, 20, function() if v.rec then L:ReplaySpin(v.rec) end end, { 0.45, 0.32, 0.1 })
  v.replay:SetPoint("RIGHT", v.close, "LEFT", -8, 0)
  v:Hide()
  self.verifyPanel = v
end

function L:ShowVerify(rec)
  local v = self.verifyPanel
  local checks, res = ns.VerifySpin(rec)
  local lines, bad = {}, false
  for _, l in ipairs(ns.SpinFacts(rec)) do lines[#lines + 1] = l end
  lines[#lines + 1] = ""
  for _, c in ipairs(checks) do
    if c.ok == false then bad = true end
    lines[#lines + 1] = ("%s  |cffffffff%s|r\n      |cffaaaaaa%s|r"):format(c.ok == true and "|cff40ff40PASS|r" or c.ok == false and "|cffff2020FAIL|r" or "|cffffd100SKIP|r",
      c.label, c.detail or "")
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "|cffe0b75aWhat happened|r"
  for _, l in ipairs(ns.DescribeSpin(rec, res)) do lines[#lines + 1] = "  " .. l end
  lines[#lines + 1] = ""
  lines[#lines + 1] = ("|cff7d7666Seed %s\nYour secret %s\nCommitment %s|r"):format(tostring(rec.seed), tostring(rec.secret), tostring(rec.commit))
  v.title:SetText((bad and "|cffff2020DID NOT CHECK OUT|r  " or "|cff40ff40Checks out|r  ") .. ns.SpinLine(rec))
  v.body:SetText(table.concat(lines, "\n"))
  v.rec, v.res, v.bad = rec, res, bad
  v:Show()
end

-- play a recorded spin again on the machine (display only: no gold, no ledger)
function L:ReplaySpin(rec)
  local UI = ns.UI
  if not UI or UI.playing or UI.awaiting then ns.Print("Wait for the machine to stop first.") return end
  local s = ns.db.session
  if s and s.pending then ns.Print("Wait for your spin to finish first.") return end
  local _, res = ns.VerifySpin(rec)
  if not res then ns.Print("That spin can't be replayed on this build.") return end
  if ns.HouseWatching then self:StopWatch() end
  ns.Fire("TOGGLE_UI", true)
  -- the machine shows the bet and balance of the record, not the table you're at now
  UI.auto = 0
  if UI.game ~= rec.game then UI:SetGame(rec.game) end
  UI.replay = rec
  UI.replayDone = nil
  UI.playCost = rec.cost
  UI:Play(res, rec.bet, rec.win, rec.n)
  UI:ShowReplayLEDs()
  -- the window covers the machine, so it steps aside; the proof docks beside the
  -- machine instead, with a way straight back to the same page of History
  if self.frame then self.frame:Hide() end
  self:ShowSpinCheck(rec)
end

---------------------------------------------------------------------------
-- The spin check beside a replay: the proof, the bet and your balance, docked
-- to the machine while it plays the spin again.
---------------------------------------------------------------------------

local SC_W = 330

function L:BuildSpinCheck()
  if self.spinCheck then return self.spinCheck end
  local f = CreateFrame("Frame", "BilgewaterSpinCheckFrame", UIParent)
  f:SetSize(SC_W, 600)
  f:SetFrameStrata("HIGH")
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "BilgewaterSpinCheckFrame")
  f.bg = box(f, "BACKGROUND", "ui_round", 12)
  f.bg:SetColor(INK[1], INK[2], INK[3], 0.97)
  f.ring = box(f, "BORDER", "ui_ring", 12)
  f.ring:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.45)
  local h = text(f, MORPH, 16, "")
  h:SetPoint("TOPLEFT", 14, -12)
  h:SetText("|cfff2c14eSpin check|r")
  f.verdict = text(f, SEMI, 12, "")
  f.verdict:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
  f.verdict:SetWidth(SC_W - 28)
  f.verdict:SetJustifyH("LEFT")
  f.facts = text(f, FRIZ, 10, "")
  f.facts:SetPoint("TOPLEFT", f.verdict, "BOTTOMLEFT", 0, -10)
  f.facts:SetWidth(SC_W - 28)
  f.facts:SetJustifyH("LEFT")
  f.facts:SetSpacing(4)
  f.body = text(f, FRIZ, 9, "")
  f.body:SetPoint("TOPLEFT", f.facts, "BOTTOMLEFT", 0, -12)
  f.body:SetWidth(SC_W - 28)
  f.body:SetJustifyH("LEFT")
  f.body:SetSpacing(2)
  f.back = skinButton(f, "BACK TO HISTORY", 130, 22, function() L:CloseSpinCheck(true) end, { 0.2, 0.45, 0.2 })
  f.back:SetPoint("BOTTOMLEFT", 12, 12)
  f.again = skinButton(f, "REPLAY AGAIN", 104, 22, function() if f.rec then L:ReplaySpin(f.rec) end end, { 0.45, 0.32, 0.1 })
  f.again:SetPoint("LEFT", f.back, "RIGHT", 8, 0)
  f.close = skinButton(f, "CLOSE", 60, 22, function() L:CloseSpinCheck(false) end)
  f.close:SetPoint("BOTTOMRIGHT", -12, 12)
  -- closed with Escape: the machine goes back to your own table's bet and balance
  f:SetScript("OnHide", function() if not L.spinCheckClosing then L:EndReplay() end end)
  f:Hide()
  self.spinCheck = f
  return f
end

-- Dock beside the machine: on its right if the screen has room, else its left.
-- f: the panel to dock (the spin check, or the watch panel)
function L:DockSpinCheck(f)
  local m = UI.frame
  f = f or self.spinCheck
  if not (f and m) then return end
  f:ClearAllPoints()
  local scale = (m.GetScale and m:GetScale()) or 1
  if type(scale) == "number" and f.SetScale then f:SetScale(scale) end
  local right, sw = m.GetRight and m:GetRight(), GetScreenWidth and GetScreenWidth()
  local roomRight = true
  if type(right) == "number" and type(sw) == "number" and type(scale) == "number" then
    roomRight = right * scale + SC_W * scale + 8 <= sw * ((UIParent.GetScale and UIParent:GetScale()) or 1)
  end
  if roomRight then
    f:SetPoint("TOPLEFT", m, "TOPRIGHT", 6, 0)
    f:SetPoint("BOTTOMLEFT", m, "BOTTOMRIGHT", 6, 0)
  else
    f:SetPoint("TOPRIGHT", m, "TOPLEFT", -6, 0)
    f:SetPoint("BOTTOMRIGHT", m, "BOTTOMLEFT", -6, 0)
  end
end

function L:ShowSpinCheck(rec)
  local f = self:BuildSpinCheck()
  local checks, res = ns.VerifySpin(rec)
  local lines, bad = {}, false
  for _, c in ipairs(checks) do
    if c.ok == false then bad = true end
    lines[#lines + 1] = ("%s  |cffffffff%s|r\n     |cff9a9a9a%s|r"):format(c.ok == true and "|cff40ff40PASS|r" or c.ok == false and "|cffff2020FAIL|r" or "|cffffd100SKIP|r",
      c.label, c.detail or "")
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "|cffe0b75aWhat happened|r"
  for _, l in ipairs(ns.DescribeSpin(rec, res)) do
    if not l:find("^REPLAY shows") then lines[#lines + 1] = "  " .. l end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = ("|cff7d7666Seed %s\nYour secret %s\nCommitment %s|r"):format(tostring(rec.seed), tostring(rec.secret), tostring(rec.commit))
  f.verdict:SetText(bad and "|cffff2020DID NOT CHECK OUT|r" or "|cff40ff40Checks out|r  |cffaaaaaa- every step re-run on your PC|r")
  f.facts:SetText(table.concat(ns.SpinFacts(rec), "\n"))
  f.body:SetText(table.concat(lines, "\n"))
  f.rec, f.bad = rec, bad
  self:DockSpinCheck()
  f:Show()
end

-- Put the machine back on your own table (its bet, its balance).
function L:EndReplay()
  if not UI.replay then return end
  if UI.playing then UI.replayDone = true return end
  UI:EndReplayView()
end

function L:CloseSpinCheck(toHistory)
  local f = self.spinCheck
  if f then
    self.spinCheckClosing = true
    f:Hide()
    self.spinCheckClosing = nil
  end
  self:EndReplay()
  if toHistory then
    self.histSpins = true
    self:Show("history", true)
    self:RefreshHistory()
  end
end

---------------------------------------------------------------------------
-- Watching a seat (My house > the spyglass on a seat): that player's spins play on
-- your machine as they land. Your client already works out every spin at your
-- house from the committed seeds (House.lua resolve), so nothing new goes over the
-- wire. Display only: the machine shows a copy, like a spin-checker replay; nothing
-- here can spin, bet, or touch a balance or ledger. ns.HouseWatching names the seat
-- (session only, never saved).
---------------------------------------------------------------------------

ns.HouseWatching = nil

local function houseAcct(name)
  local hs = ns.db and ns.db.house
  return hs and hs.accounts and hs.accounts[name]
end

-- Is the machine free for a watched spin? Your own play always comes first.
function L.WatchMachineFree()
  if not UI or UI.playing or UI.awaiting then return false end
  if (UI.auto or 0) > 0 then return false end
  local s = ns.db and ns.db.session
  if s and s.pending then return false end
  if UI.replay and not UI.replay.watch then return false end -- a spin-checker replay is on
  return true
end

function L:BuildWatch()
  if self.watchFrame then return self.watchFrame end
  local f = CreateFrame("Frame", "BilgewaterWatchFrame", UIParent)
  f:SetSize(SC_W, 600)
  f:SetFrameStrata("HIGH")
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "BilgewaterWatchFrame")
  f.bg = box(f, "BACKGROUND", "ui_round", 12)
  f.bg:SetColor(INK[1], INK[2], INK[3], 0.97)
  f.ring = box(f, "BORDER", "ui_ring", 12)
  f.ring:SetColor(0.4, 0.65, 0.9, 0.45)
  f.title = text(f, MORPH, 16, "")
  f.title:SetPoint("TOPLEFT", 14, -12)
  f.title:SetWidth(SC_W - 28)
  f.title:SetJustifyH("LEFT")
  f.note = text(f, FRIZ, 10, "")
  f.note:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
  f.note:SetWidth(SC_W - 28)
  f.note:SetJustifyH("LEFT")
  f.note:SetText("|cff9a9a9aTheir spins play on your machine as they land. You only watch: nothing here can spin, bet or move gold for them.|r")
  f.facts = text(f, FRIZ, 10, "")
  f.facts:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -12)
  f.facts:SetWidth(SC_W - 28)
  f.facts:SetJustifyH("LEFT")
  f.facts:SetSpacing(4)
  f.last = text(f, FRIZ, 10, "")
  f.last:SetPoint("TOPLEFT", f.facts, "BOTTOMLEFT", 0, -14)
  f.last:SetWidth(SC_W - 28)
  f.last:SetJustifyH("LEFT")
  f.last:SetSpacing(3)
  f.house = skinButton(f, "MY HOUSE", 100, 22, function() L:Show("house", true) end, { 0.2, 0.45, 0.2 })
  f.house:SetPoint("BOTTOMLEFT", 12, 12)
  f.stop = skinButton(f, "STOP WATCHING", 120, 22, function() L:StopWatch() end, { 0.5, 0.12, 0.1 })
  f.stop:SetPoint("BOTTOMRIGHT", -12, 12)
  -- closed with Escape: stop watching
  f:SetScript("OnHide", function() if not L.watchClosing then L:StopWatch(true) end end)
  f:Hide()
  self.watchFrame = f
  return f
end

-- Dock beside the machine, the same way the spin check does.
function L:DockWatch() if self.watchFrame then self:DockSpinCheck(self.watchFrame) end end

function L:RefreshWatch()
  local f, name = self.watchFrame, ns.HouseWatching
  if not (f and name) then return end
  local a = houseAcct(name)
  f.title:SetText("|cff80c0ffWatching|r |cffffffff" .. ns.ShortName(name) .. "|r")
  if not a then
    f.facts:SetText("|cffaaaaaaNo account here any more.|r")
  else
    local net = (a.wagered or 0) - (a.won or 0)
    local status = a.dispute and "|cffff4040frozen (books disagree)|r" or a.seated and (a.pending and "|cffe0b75aspinning|r" or "|cff40ff40seated|r") or "|cff888888away|r"
    f.facts:SetText(("|cffe0b75aSeat|r  %s\n|cffe0b75aTheir balance|r  %s\n|cffe0b75aSpins|r  %d      |cffe0b75aHouse net|r  %s"):format(
      status, ns.Money(a.balance or 0), a.spins or 0, (net >= 0 and "|cff40ff40+" or "|cffff4040-") .. ns.Money(math.abs(net), true) .. "|r"))
  end
  local r = self.watchLast
  if not r then
    f.last:SetText("|cffaaaaaaWaiting for their next spin...|r")
  else
    local meta = ns.GAMES[r.game]
    local lines = { ("|cffe0b75aLast spin|r  #%d, %s"):format(r.n or 0, meta and meta.name or tostring(r.game)),
      ("Staked %s, paid %s%s|r (%sx)"):format(ns.Money(r.cost or 0, true), ns.PayColor and ns.PayColor(r.win or 0, r.cost or 0) or "", ns.Money(r.win or 0, true), ns.FmtX(r.totalX)) }
    if (self.watchSkipped or 0) > 0 then
      lines[#lines + 1] = ("|cff9a9a9a%d spin%s shown here only: your machine was busy|r"):format(self.watchSkipped, self.watchSkipped == 1 and "" or "s")
    end
    f.last:SetText(table.concat(lines, "\n"))
  end
end

-- Play one watched spin on the machine (a copy of what the house worked out).
function L:PlayWatched(rec)
  if not (rec and rec.res) or ns.HouseWatching ~= rec.seat then return end
  if not L.WatchMachineFree() then return false end
  -- you closed the machine: that ends watching (it never pops back open by itself)
  if UI.frame and not UI.frame:IsShown() then self:StopWatch() return true end
  UI.replay = rec
  UI.replayDone = nil
  UI.playCost = rec.cost
  UI:Play(rec.res, rec.bet, rec.win, rec.n)
  UI:ShowReplayLEDs()
  self:DockWatch()
  return true
end

function L:Watch(name)
  if not name or not houseAcct(name) then return end
  if ns.HouseWatching == name then return end
  if UI and (UI.playing or UI.awaiting) then ns.Print("Wait for the machine to stop first.") return end
  if UI and UI.replay and not UI.replay.watch then self:CloseSpinCheck(false) end
  if ns.HouseWatching then self:StopWatch(true) end
  ns.HouseWatching = name
  self.watchLast, self.watchQueue, self.watchSkipped = nil, nil, 0
  ns.Fire("TOGGLE_UI", true)
  -- the window covers the machine, so it steps aside (MY HOUSE brings it back)
  if self.frame then self.frame:Hide() end
  local f = self:BuildWatch()
  self:DockWatch()
  f:Show()
  self:RefreshWatch()
  if self.frame and self.current == "house" then self:RefreshHouse() end
  ns.Print("Watching %s's seat. Their spins play on your machine as they land.", ns.ShortName(name))
end

function L:StopWatch(quiet)
  local name = ns.HouseWatching
  if not name then return end
  ns.HouseWatching = nil
  self.watchLast, self.watchQueue, self.watchSkipped = nil, nil, 0
  if UI and UI.replay and UI.replay.watch then
    if UI.playing then UI.replayDone = true else UI:EndReplayView() end
  end
  local f = self.watchFrame
  if f and f:IsShown() then
    self.watchClosing = true
    f:Hide()
    self.watchClosing = nil
  end
  if self.frame and self.current == "house" then self:RefreshHouse() end
  if not quiet then ns.Print("Stopped watching %s.", ns.ShortName(name)) end
end

function L:ToggleWatch(name)
  if name and ns.HouseWatching == name then self:StopWatch() else self:Watch(name) end
end

-- A watched seat's spin, as the house settled it.
ns.On("HOUSE_SPIN", function(name, res, cost, win, rec)
  if not (rec and ns.HouseWatching == name) then return end
  L.watchLast = rec
  if not L:PlayWatched(rec) then
    -- your machine is busy (your own spin, or their last one still playing): the newest waits
    if L.watchQueue then L.watchSkipped = (L.watchSkipped or 0) + 1 end
    L.watchQueue = rec
  end
  L:RefreshWatch()
end)

-- The machine stopped: play the newest watched spin that waited.
ns.On("PLAY_FINISHED", function()
  if not (ns.HouseWatching and L.watchQueue) then return end
  C_Timer.After(0.6, function()
    local q = L.watchQueue
    if q and ns.HouseWatching == q.seat and L.WatchMachineFree() then
      L.watchQueue = nil
      L:PlayWatched(q)
    end
  end)
end)

ns.On("HOUSE_CHANGED", function()
  if not ns.HouseWatching then return end
  if not houseAcct(ns.HouseWatching) then L:StopWatch() return end
  L:RefreshWatch()
end)

function L:RefreshHistory()
  local spinsMode = self.histSpins
  self.histMode.text:SetText(spinsMode and "BACK TO LOG" or "SPIN CHECKER")
  for _, t in ipairs(self.histLines) do t:SetShown(not spinsMode) end
  for _, r in ipairs(self.spinRows) do r:SetShown(spinsMode and true or false) end
  if spinsMode then
    self.histSub:SetText("|cff9a927eEach spin kept with its seed and your secret: CHECK re-runs it here|r")
    local list = ns.db.spins or {}
    local pages = max(1, math.ceil(#list / SPIN_ROWS))
    self.histPage = min(max(self.histPage or 1, 1), pages)
    local first = #list - (self.histPage - 1) * SPIN_ROWS
    for i, r in ipairs(self.spinRows) do
      local rec = list[first - i + 1]
      r.rec = rec
      r.t:SetText(rec and ns.SpinLine(rec) or "")
      r.check:SetShown(rec ~= nil)
      r.replay:SetShown(rec ~= nil)
      if not rec and i == 1 then r.t:SetText("|cffaaaaaaNo spins kept yet. Play one and it shows up here.|r") end
    end
    self.histPageText:SetText(("Page %d / %d  |cffaaaaaa(%d spins kept, the last %d)|r"):format(self.histPage, pages, #list, ns.SPIN_RECORDS))
    self.histNewer:SetEnabled(self.histPage > 1)
    self.histOlder:SetEnabled(self.histPage < pages)
    return
  end
  self.histSub:SetText("|cff9a927eEvery deposit, spin, seed and payout, newest first|r")
  local hist = ns.db.history
  local pages = max(1, math.ceil(#hist / HIST_LINES))
  self.histPage = min(max(self.histPage or 1, 1), pages)
  local first = #hist - (self.histPage - 1) * HIST_LINES
  for i = 1, HIST_LINES do
    local line = hist[first - i + 1]
    self.histLines[i]:SetText(line and ns.TintHistoryLine(line) or "")
  end
  self.histPageText:SetText(("Page %d / %d  |cffaaaaaa(%d entries kept)|r"):format(self.histPage, pages, #hist))
  self.histNewer:SetEnabled(self.histPage > 1)
  self.histOlder:SetEnabled(self.histPage < pages)
end

---------------------------------------------------------------------------
-- Stats: your running totals, all games and per game (real gold or practice)
---------------------------------------------------------------------------

local STAT_ROWS = 13
local STAT_COLS = { 0, 190, 250, 345, 440, 540, 610 }

local function pct(a, b) return b > 0 and ("%.1f%%"):format(a / b * 100) or "-" end
local function signed(c)
  if c > 0 then return "|cff40e040+" .. money(c) .. "|r" elseif c < 0 then return "|cffff5050-" .. money(-c) .. "|r" end
  return "|cffd0d0d0" .. money(0) .. "|r"
end

function L:BuildStats(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eYour stats|r")
  local sub = text(p, FRIZ, 11, "")
  sub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  sub:SetText("|cff9a927eOn your PC|r")
  -- real gold, practice, your house's totals (BuildHouseStats), the leaderboard (BuildBoard)
  local tabs = L.StatTabs(p, "stats")
  self.statPractice, self.statReal, self.statHouse = tabs.practice, tabs.real, tabs.house
  -- the five headline tiles
  self.statTiles = {}
  local tileW = floor((PW - 32 - 4 * 8) / 5)
  for i, label in ipairs({ "SPINS", "STAKED", "PAID BACK", "NET", "RETURN" }) do
    local t = CreateFrame("Frame", nil, p)
    t:SetSize(tileW, 50)
    t:SetPoint("TOPLEFT", 16 + (i - 1) * (tileW + 8), -48)
    t.bg = box(t, "BACKGROUND", "ui_round", 9)
    t.bg:SetColor(1, 1, 1, 0.05)
    t.cap = text(t, BOLD, 8, "")
    t.cap:SetPoint("TOPLEFT", 10, -8)
    t.cap:SetText("|cff7d7666" .. label .. "|r")
    t.value = text(t, SEMI, 15, "")
    t.value:SetPoint("BOTTOMLEFT", 10, 8)
    self.statTiles[i] = t
  end
  self.statLine = text(p, FRIZ, 10, "")
  self.statLine:SetPoint("TOPLEFT", 20, -108)
  self.statLine:SetWidth(PW - 40)
  self.statLine:SetJustifyH("LEFT")
  self.statLine:SetSpacing(3)
  -- per game
  self.statHeads = {}
  for c, label in ipairs({ "GAME", "SPINS", "STAKED", "PAID BACK", "NET", "RETURN", "WON" }) do
    local hd = text(p, BOLD, 9, "")
    hd:SetPoint("TOPLEFT", 20 + STAT_COLS[c], -146)
    hd:SetText("|cff7d7666" .. label .. "|r")
    self.statHeads[c] = hd
  end
  -- the equity curve: your running net over the spins kept on this PC (CURVE)
  self.statCurveBtn = skinButton(p, "CURVE", 60, 22, function() L.statCurve = not L.statCurve FX.Sound("click") L:RefreshStats() end)
  self.statCurveBtn:SetPoint("TOPRIGHT", -352, -14)
  tooltip(self.statCurveBtn, "Equity curve", "Your running net, spin by spin, over the last spins kept on this PC (up to " .. ns.SPIN_RECORDS .. "). Green above even, red below.")
  self.curve = L.BuildCurve(p, PW - 32, STAT_ROWS * 22 - 4)
  self.curve:SetPoint("TOPLEFT", 16, -150)
  self.curve:Hide()
  self.statRows = {}
  for i = 1, STAT_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(PW - 32, 20)
    r:SetPoint("TOPLEFT", 16, -160 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.cells = {}
    for c = 1, #STAT_COLS do
      local t = text(r, FRIZ, 10, "")
      t:SetPoint("LEFT", 4 + STAT_COLS[c], 0)
      t:SetWidth((STAT_COLS[c + 1] or (PW - 32)) - STAT_COLS[c] - 8)
      t:SetJustifyH("LEFT")
      if t.SetWordWrap then t:SetWordWrap(false) end
      r.cells[c] = t
    end
    r:EnableMouse(true)
    r:SetScript("OnEnter", function()
      local g = r.stat
      if not g then return end
      GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
      GameTooltip:AddLine(r.name, 1, 0.82, 0.3)
      GameTooltip:AddDoubleLine("Spins", tostring(g.n), 0.7, 0.7, 0.7, 1, 1, 1)
      GameTooltip:AddDoubleLine("Won (paid more than it cost)", ("%d  (%s)"):format(g.wins, pct(g.wins, g.n)), 0.7, 0.7, 0.7, 1, 1, 1)
      GameTooltip:AddDoubleLine("Paid back part", tostring(g.hits), 0.7, 0.7, 0.7, 1, 1, 1)
      GameTooltip:AddDoubleLine("Paid nothing", tostring(g.n - g.wins - g.hits), 0.7, 0.7, 0.7, 1, 1, 1)
      if g.best > 0 then
        GameTooltip:AddDoubleLine("Biggest win", money(g.best) .. (g.bestCost and g.bestCost > 0 and (" (%sx)"):format(ns.FmtX(g.best / g.bestCost)) or ""),
          0.7, 0.7, 0.7, 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.statRows[i] = r
  end
  self.statEmpty = text(p, FRIZ, 11, "")
  self.statEmpty:SetPoint("TOPLEFT", 24, -168)
  self.statNote = text(p, FRIZ, 9, "")
  self.statNote:SetPoint("BOTTOMLEFT", 16, 38)
  self.statNote:SetWidth(PW - 200)
  self.statNote:SetJustifyH("LEFT")
  self.statNote:SetText("|cff7d7666RETURN is what came back for every gold staked. The games are built to return about 96% over a very long run;"
    .. " a short run can land far above or below that. Hover a game for its details.|r")
  self.statNewer = skinButton(p, "PREV", 70, 20, function() L.statPage = max(1, (L.statPage or 1) - 1) L:RefreshStats() end)
  self.statNewer:SetPoint("BOTTOMRIGHT", -94, 10)
  self.statOlder = skinButton(p, "NEXT", 70, 20, function() L.statPage = (L.statPage or 1) + 1 L:RefreshStats() end)
  self.statOlder:SetPoint("BOTTOMRIGHT", -16, 10)
  self.statPageText = text(p, FRIZ, 10, "OUTLINE")
  self.statPageText:SetPoint("BOTTOMLEFT", 16, 14)
  local reset = skinButton(p, "RESET", 70, 20, function() StaticPopup_Show("BILGEWATER_RESET_STATS") end, { 0.45, 0.15, 0.12 })
  reset:SetPoint("BOTTOMRIGHT", -172, 10)
  reset:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Reset stats", 1, 0.82, 0)
    GameTooltip:AddLine("Starts every total at zero, real gold and practice. Your spin records and the spin checker are kept.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.statReset = reset
  ns.On("SPIN_RESULT", function() if L.current == "stats" and L.frame:IsShown() then L:RefreshStats() end end)
end

-- The equity curve: running net after each spin of one side (real or practice), from
-- the spin records (the last ns.SPIN_RECORDS). Display only. Returns the points.
function L.EquityPoints(practice)
  local pts, net = {}, 0
  for _, r in ipairs(ns.db.spins or {}) do
    if (r.practice and true or false) == (practice and true or false) then
      net = net + (r.win or 0) - (r.cost or 0)
      pts[#pts + 1] = net
    end
  end
  return pts
end

local CURVE_COLS = 120
function L.BuildCurve(p, w, h)
  local c = CreateFrame("Frame", nil, p)
  c:SetSize(w, h)
  c.w, c.h = w, h - 30
  c.bg = box(c, "BACKGROUND", "ui_round", 9)
  c.bg:SetColor(1, 1, 1, 0.04)
  c.zero = c:CreateTexture(nil, "ARTWORK")
  c.zero:SetTexture("Interface\\Buttons\\WHITE8X8")
  c.zero:SetVertexColor(1, 1, 1, 0.35)
  c.zero:SetHeight(1)
  c.cols = {}
  c.top = text(c, FRIZ, 9, "")
  c.top:SetPoint("TOPLEFT", 8, -6)
  c.bottom = text(c, FRIZ, 9, "")
  c.bottom:SetPoint("BOTTOMLEFT", 8, 6)
  c.caption = text(c, FRIZ, 10, "")
  c.caption:SetPoint("BOTTOMRIGHT", -8, 6)
  return c
end

-- Draws pts as an area chart: one column per bucket from the even line to the net.
-- Returns what it drew (for tests): columns, top, bottom.
function L.DrawCurve(c, pts)
  local n = #pts
  for _, t in ipairs(c.cols) do t:Hide() end
  if n == 0 then
    c.zero:Hide()
    c.top:SetText("") c.bottom:SetText("")
    c.caption:SetText("|cffaaaaaaNo spins kept yet on this side.|r")
    return 0
  end
  local cols = min(CURVE_COLS, n)
  local lo, hi = 0, 0
  for _, v in ipairs(pts) do lo, hi = min(lo, v), max(hi, v) end
  if hi == lo then hi = lo + 1 end
  local plotW, plotH, base = c.w - 16, c.h - 20, 22
  local function y(v) return base + plotH * (v - lo) / (hi - lo) end
  local zy = y(0)
  c.zero:ClearAllPoints()
  c.zero:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 8, zy)
  c.zero:SetWidth(plotW)
  c.zero:Show()
  local cw = plotW / cols
  for i = 1, cols do
    local v = pts[max(1, floor(i * n / cols))]
    local t = c.cols[i]
    if not t then
      t = c:CreateTexture(nil, "ARTWORK")
      t:SetTexture("Interface\\Buttons\\WHITE8X8")
      c.cols[i] = t
    end
    local vy = y(v)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 8 + (i - 1) * cw, min(zy, vy))
    t:SetSize(max(1, cw - (cw > 3 and 1 or 0)), max(1, math.abs(vy - zy)))
    if v >= 0 then t:SetVertexColor(0.25, 0.9, 0.3, 0.85) else t:SetVertexColor(1, 0.3, 0.25, 0.85) end
    t:Show()
  end
  c.top:SetText("|cff7d7666best|r " .. signed(hi))
  c.bottom:SetText("|cff7d7666worst|r " .. signed(lo))
  c.caption:SetText(("|cff9a927e%d spins, now|r %s"):format(n, signed(pts[n])))
  return cols, hi, lo
end

function L:RefreshStats()
  if not self.statTiles then return end
  local st = ns.Stats()
  if not self.statSide then self.statSide = next(st.real) == nil and next(st.practice) ~= nil and "practice" or "real" end
  local key = self.statSide
  local side = st[key] or {}
  self.statReal:SetLit(key == "real")
  self.statPractice:SetLit(key == "practice")
  local t = ns.StatTotals(side)
  local net = t.win - t.cost
  local vals = { BreakUpLargeNumbers and BreakUpLargeNumbers(t.n) or tostring(t.n), money(t.cost), money(t.win), signed(net), pct(t.win, t.cost) }
  for i, tile in ipairs(self.statTiles) do tile.value:SetText("|cffffffff" .. vals[i] .. "|r") end
  if t.n > 0 then
    local losses = t.n - t.wins
    local line = ("Won |cff40e040%d|r of %d spins (%s): %d paid back part, %d paid nothing. Win/loss |cffffffff%s|r."):format(
      t.wins, t.n, pct(t.wins, t.n), t.hits, t.n - t.wins - t.hits, losses > 0 and ("%.2f"):format(t.wins / losses) or "-")
    if t.best > 0 then
      local meta = ns.GAMES[t.bestGame]
      line = line .. ("  Biggest win |cffffd34a%s|r on %s%s."):format(money(t.best), meta and meta.name or tostring(t.bestGame),
        t.bestCost and t.bestCost > 0 and (" (%sx what it cost)"):format(ns.FmtX(t.best / t.bestCost)) or "")
    end
    line = line .. ("\n|cff7d7666Counting since %s.|r"):format(date("%Y-%m-%d", st.since or 0))
    self.statLine:SetText(line)
  else
    self.statLine:SetText("")
  end
  -- per game, most played first
  local list = {}
  for game, g in pairs(side) do list[#list + 1] = { game = game, g = g } end
  table.sort(list, function(a, b) if a.g.n ~= b.g.n then return a.g.n > b.g.n end return a.game < b.game end)
  local pages = max(1, math.ceil(#list / STAT_ROWS))
  self.statPage = min(max(1, self.statPage or 1), pages)
  local first = (self.statPage - 1) * STAT_ROWS
  for i, r in ipairs(self.statRows) do
    local e = list[first + i]
    if e then
      local g, meta = e.g, ns.GAMES[e.game]
      r.stat, r.name = g, meta and meta.name or e.game
      local cells = { "|cffffffff" .. r.name .. "|r", tostring(g.n), money(g.cost), money(g.win), signed(g.win - g.cost),
        pct(g.win, g.cost), ("%d  |cff9a927e(%s)|r"):format(g.wins, pct(g.wins, g.n)) }
      for c, v in ipairs(cells) do r.cells[c]:SetText(v) end
      r:Show()
    else
      r.stat = nil
      r:Hide()
    end
  end
  -- the curve replaces the per-game table while it's on
  local curve = self.statCurve and true or false
  self.statCurveBtn:SetLit(curve)
  self.curve:SetShown(curve)
  for _, hd in ipairs(self.statHeads) do hd:SetShown(not curve) end
  if curve then
    for _, r in ipairs(self.statRows) do r:Hide() end
    L.DrawCurve(self.curve, L.EquityPoints(key == "practice"))
  end
  self.statEmpty:SetShown(#list == 0 and not curve)
  self.statEmpty:SetText(key == "practice" and "|cffaaaaaaNo practice spins counted yet. The practice table is on My table.|r"
    or "|cffaaaaaaNo real-gold spins counted yet. Sit at a house to play for real.|r")
  self.statPageText:SetText(#list > STAT_ROWS and ("Page %d / %d  |cffaaaaaa(%d games)|r"):format(self.statPage, pages, #list) or "")
  self.statNewer:SetShown(#list > STAT_ROWS)
  self.statOlder:SetShown(#list > STAT_ROWS)
  self.statNewer:SetEnabled(self.statPage > 1)
  self.statOlder:SetEnabled(self.statPage < pages)
end


---------------------------------------------------------------------------
-- Leaderboard: opt-in lines other players and houses signed (Leaderboard.lua)
---------------------------------------------------------------------------

local LB_ROWS = 12
local LB_COLS = {
  player = { { "#", 0 }, { "PLAYER", 30 }, { "NET", 200 }, { "BIGGEST WIN", 320 }, { "HOUSES", 450 }, { "SPINS", 540 } },
  house = { { "#", 0 }, { "HOUSE", 30 }, { "VOLUME", 200 }, { "PAID OUT", 320 }, { "PLAYERS", 450 }, { "SPINS", 540 } },
}
local LB_VIEWS = { net = "player", best = "player", volume = "house", paid = "house" }

-- The three tabs of the stats pages, plus the leaderboard: one row on each page.
function L.StatTabs(p, here)
  local function tab(label, x, lit, fn)
    local b = skinButton(p, label, 80, 22, fn)
    b:SetPoint("TOPRIGHT", x, -14)
    if lit then b:SetLit(true) end
    return b
  end
  local t = {}
  t.real = tab("REAL GOLD", -268, false, function() L.statSide = "real" L.statPage = 1 FX.Sound("click") L:Show("stats", true) end)
  t.practice = tab("PRACTICE", -184, false, function() L.statSide = "practice" L.statPage = 1 FX.Sound("click") L:Show("stats", true) end)
  t.house = tab("MY HOUSE", -100, here == "hstats", function() FX.Sound("click") L:Show("hstats", true) end)
  t.board = tab("LEADERS", -16, here == "board", function() FX.Sound("click") L:Show("board", true) end)
  return t
end

function L:BuildBoard(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eLeaderboard|r")
  local sub = text(p, FRIZ, 11, "")
  sub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  sub:SetText("|cff9a927eSigned by both sides|r")
  L.StatTabs(p, "board")
  local LB = ns.Leaderboard
  local function opt(label, key, y, tip)
    local c = check(p, label, function() return LB.Settings()[key] end, function(v) LB.Set(key, v) end, tip)
    c:SetPoint("TOPLEFT", 16, y)
    return c
  end
  self.lbShare = opt("Show me on the leaderboard", "show", -46,
    "Your line on the player board: spins, net and biggest win at houses that signed the same figures. Untick it to leave the board (your houses still count your play in their volume).")
  self.lbHide = opt("Hide my net (show spins and biggest win only)", "hideNet", -70,
    "Your line shows your spins and biggest win, but not how much you're up or down.")
  local function view(key, label, x)
    local b = skinButton(p, label, 96, 20, function() L.lbView = key L:RefreshBoard() FX.Sound("click") end)
    b:SetPoint("TOPLEFT", x, -124)
    return b
  end
  self.lbViews = { net = view("net", "TOP NET", 16), best = view("best", "BIGGEST WINS", 118),
    volume = view("volume", "HOUSE VOLUME", 260), paid = view("paid", "PAID OUT", 362) }
  self.lbHeads = {}
  for c = 1, 6 do
    local hd = text(p, BOLD, 9, "")
    self.lbHeads[c] = hd
  end
  self.lbRows = {}
  for i = 1, LB_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(PW - 32, 20)
    r:SetPoint("TOPLEFT", 16, -170 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.cells = {}
    for c = 1, 6 do
      local t = text(r, FRIZ, 10, "")
      t:SetJustifyH("LEFT")
      if t.SetWordWrap then t:SetWordWrap(false) end
      r.cells[c] = t
    end
    self.lbRows[i] = r
  end
  self.lbEmpty = text(p, FRIZ, 11, "")
  self.lbEmpty:SetPoint("TOPLEFT", 24, -178)
  self.lbNote = text(p, FRIZ, 9, "")
  self.lbNote:SetPoint("BOTTOMLEFT", 16, 14)
  self.lbNote:SetWidth(PW - 32)
  self.lbNote:SetJustifyH("LEFT")
  self.lbNote:SetText("|cff7d7666Only what a house and its player BOTH signed counts: each publishes its totals for the other from the ledger they share,"
    .. " and a pair counts only when the two match exactly. One client alone can't add a gold piece. Figures update within ten minutes of play stopping.|r")
  ns.On("LEADERBOARD_CHANGED", function() if L.current == "board" and L.frame:IsShown() then L:RefreshBoard() end end)
end

function L:RefreshBoard()
  if not self.lbRows then return end
  local LB = ns.Leaderboard
  local s = LB.Settings()
  self.lbShare:SetChecked(s.show)
  self.lbHide:SetChecked(s.hideNet)
  self.lbHide:SetEnabled(s.show)
  local v = self.lbView or "net"
  self.lbView = v
  for k, b in pairs(self.lbViews) do b:SetLit(k == v) end
  local which = LB_VIEWS[v]
  local cols = LB_COLS[which]
  for c, hd in ipairs(self.lbHeads) do
    local col = cols[c]
    hd:SetShown(col ~= nil)
    if col then
      hd:ClearAllPoints()
      hd:SetPoint("TOPLEFT", 20 + col[2], -156)
      hd:SetText("|cff7d7666" .. col[1] .. "|r")
    end
  end
  local list = LB.Rows(v)
  local me = ns.Me()
  for i, r in ipairs(self.lbRows) do
    local e = list[i]
    r:SetShown(e ~= nil)
    if e then
      local name = (e.origin == me and "|cff7ed957" or "|cffffffff") .. ns.ShortName(e.origin) .. "|r"
      local vals
      if which == "player" then
        vals = { tostring(i), name, e.hideNet and "|cff888888hidden|r" or signed(e.net), money(e.best), tostring(e.houses), tostring(e.n) }
      else
        vals = { tostring(i), name, money(e.wager), money(e.won), tostring(e.players), tostring(e.n) }
      end
      for c, cell in ipairs(r.cells) do
        local col = cols[c]
        cell:SetShown(col ~= nil)
        if col then
          cell:ClearAllPoints()
          cell:SetPoint("LEFT", 4 + col[2], 0)
          cell:SetWidth(((cols[c + 1] and cols[c + 1][2]) or (PW - 32)) - col[2] - 8)
          cell:SetText(vals[c] or "")
        end
      end
    end
  end
  self.lbEmpty:SetShown(#list == 0)
  self.lbEmpty:SetText(which == "player" and "|cffaaaaaaNo player has figures both they and a house signed yet.|r"
    or "|cffaaaaaaNo house has figures both it and a player signed yet.|r")
end
StaticPopupDialogs["BILGEWATER_RESET_STATS"] = {
  text = "Reset your stats to zero?\n\nReal gold and practice totals both start again. Your spin records and the spin checker are kept.",
  button1 = "Reset",
  button2 = "Cancel",
  OnAccept = function() ns.ResetStats() L:RefreshStats() end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

---------------------------------------------------------------------------
-- House stats: your house's books. What players brought in and took out, what the
-- games won or lost for you, by game and by player. From the house's own ledger.
---------------------------------------------------------------------------

local HS_COLS = { 0, 170, 225, 320, 415, 510, 590 }
local HS_HEAD = {
  game = { "GAME", "SPINS", "WAGERED", "PAID OUT", "HOUSE NET", "RETURN", "BIGGEST WIN" },
  player = { "PLAYER", "SPINS", "WAGERED", "HOUSE NET", "CASHED IN", "CASHED OUT", "LAST SEEN" },
}

function L:BuildHouseStats(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eHouse stats|r")
  local sub = text(p, FRIZ, 11, "")
  sub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  sub:SetText("|cff9a927eFrom its signed ledger|r")
  -- the same three tabs as Your stats: one place for every total, player and house
  local tabs = L.StatTabs(p, "hstats")
  self.hsReal, self.hsPractice, self.hsHouse = tabs.real, tabs.practice, tabs.house
  local function viewButton(key, label, x)
    local b = skinButton(p, label, 84, 18, function() L.hsView = key L.hsPage = 1 FX.Sound("click") L:RefreshHouseStats() end)
    b:SetPoint("TOPRIGHT", x, -150)
    return b
  end
  self.hsByPlayer = viewButton("player", "BY PLAYER", -16)
  self.hsByGame = viewButton("game", "BY GAME", -106)
  self.hsTiles = {}
  local tileW = floor((PW - 32 - 4 * 8) / 5)
  local tips = {
    "Spins settled at your house.",
    "Gold players deposited with you: agreed trades, and corrections the player's addon accepted.",
    "Gold you paid out to players: agreed trades, and corrections the player's addon accepted.",
    "What the games won or lost for you: every bet placed at your house, less every win paid on it. This is your profit as the house.",
    "How much of every gold wagered went back to players as wins. The games are built to return about 96% over a long run.",
  }
  for i, label in ipairs({ "SPINS HOSTED", "CASHED IN", "CASHED OUT", "HOUSE NET", "PAID BACK" }) do
    local t = CreateFrame("Frame", nil, p)
    t:SetSize(tileW, 50)
    t:SetPoint("TOPLEFT", 16 + (i - 1) * (tileW + 8), -48)
    t.bg = box(t, "BACKGROUND", "ui_round", 9)
    t.bg:SetColor(1, 1, 1, 0.05)
    t.cap = text(t, BOLD, 8, "")
    t.cap:SetPoint("TOPLEFT", 10, -8)
    t.cap:SetText("|cff7d7666" .. label .. "|r")
    t.value = text(t, SEMI, 15, "")
    t.value:SetPoint("BOTTOMLEFT", 10, 8)
    t:EnableMouse(true)
    t:SetScript("OnEnter", function()
      GameTooltip:SetOwner(t, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(label, 1, 0.82, 0)
      GameTooltip:AddLine(tips[i], 0.85, 0.85, 0.85, true)
      GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.hsTiles[i] = t
  end
  self.hsLine = text(p, FRIZ, 10, "")
  self.hsLine:SetPoint("TOPLEFT", 20, -106)
  self.hsLine:SetWidth(PW - 40)
  self.hsLine:SetJustifyH("LEFT")
  self.hsLine:SetSpacing(3)
  self.hsHeads = {}
  for c = 1, #HS_COLS do
    local hd = text(p, BOLD, 9, "")
    hd:SetPoint("TOPLEFT", 20 + HS_COLS[c], -172)
    self.hsHeads[c] = hd
  end
  self.hsRows = {}
  for i = 1, 11 do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(PW - 32, 20)
    r:SetPoint("TOPLEFT", 16, -186 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.cells = {}
    for c = 1, #HS_COLS do
      local t = text(r, FRIZ, 10, "")
      t:SetPoint("LEFT", 4 + HS_COLS[c], 0)
      t:SetWidth((HS_COLS[c + 1] or (PW - 32)) - HS_COLS[c] - 8)
      t:SetJustifyH("LEFT")
      if t.SetWordWrap then t:SetWordWrap(false) end
      r.cells[c] = t
    end
    self.hsRows[i] = r
  end
  self.hsEmpty = text(p, FRIZ, 11, "")
  self.hsEmpty:SetPoint("TOPLEFT", 24, -194)
  self.hsNote = text(p, FRIZ, 9, "")
  self.hsNote:SetPoint("BOTTOMLEFT", 16, 38)
  self.hsNote:SetWidth(PW - 200)
  self.hsNote:SetJustifyH("LEFT")
  self.hsNewer = skinButton(p, "PREV", 70, 20, function() L.hsPage = max(1, (L.hsPage or 1) - 1) L:RefreshHouseStats() end)
  self.hsNewer:SetPoint("BOTTOMRIGHT", -94, 10)
  self.hsOlder = skinButton(p, "NEXT", 70, 20, function() L.hsPage = (L.hsPage or 1) + 1 L:RefreshHouseStats() end)
  self.hsOlder:SetPoint("BOTTOMRIGHT", -16, 10)
  self.hsPageText = text(p, FRIZ, 10, "OUTLINE")
  self.hsPageText:SetPoint("BOTTOMLEFT", 16, 14)
  local reset = skinButton(p, "RESET", 70, 20, function() StaticPopup_Show("BILGEWATER_RESET_HOUSE_STATS") end, { 0.45, 0.15, 0.12 })
  reset:SetPoint("BOTTOMRIGHT", -172, 10)
  reset:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Reset house stats", 1, 0.82, 0)
    GameTooltip:AddLine("Starts these totals at zero. Your ledgers, balances and players' accounts are not touched.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.hsReset = reset
  ns.On("HOUSE_SPIN", function() if L.current == "hstats" and L.frame:IsShown() then L:RefreshHouseStats() end end)
end

function L:RefreshHouseStats()
  if not self.hsTiles then return end
  local H = house()
  local hs = ns.HouseStats(H)
  local view = self.hsView or "game"
  self.hsView = view
  self.hsByGame:SetLit(view == "game")
  self.hsByPlayer:SetLit(view == "player")
  local net = hs.wager - hs.paid
  local vals = { BreakUpLargeNumbers and BreakUpLargeNumbers(hs.n) or tostring(hs.n), money(hs.cin), money(hs.cout), signed(net), pct(hs.paid, hs.wager) }
  for i, tile in ipairs(self.hsTiles) do tile.value:SetText("|cffffffff" .. vals[i] .. "|r") end
  -- the summary (totals only: what's happening now is on My house)
  local owed = ns.HouseOwed(H)
  local served = 0
  for _ in pairs(hs.players) do served = served + 1 end
  local today, week = ns.HouseStatDays(hs, 0), ns.HouseStatDays(hs, 6)
  local lines = {}
  lines[1] = ("House net today %s over %d spins, last 7 days %s over %d spins.  %d players served.  |cff7d7666Since %s.|r"):format(
    signed(today.wager - today.paid), today.n, signed(week.wager - week.paid), week.n, served, date("%Y-%m-%d", hs.since or 0))
  local l2 = {}
  if hs.best > 0 then
    local meta = hs.bestGame and ns.GAMES[hs.bestGame]
    l2[#l2 + 1] = ("Biggest win paid |cffffd34a%s|r to %s%s%s."):format(money(hs.best), ns.ShortName(hs.bestWho or "?"),
      meta and (" on " .. meta.name) or "", hs.bestCost and hs.bestCost > 0 and (" (%sx)"):format(ns.FmtX(hs.best / hs.bestCost)) or "")
  end
  -- every booked gold: what came in, less what went out, less what the games won = what players hold
  local gap = hs.cin - hs.cout - net - owed
  if gap == 0 then
    l2[#l2 + 1] = ("|cff40e040Books balance:|r cashed in, less cashed out, less house net = the %s players hold with you."):format(money(owed))
  else
    l2[#l2 + 1] = ("|cffffb040Books differ by %s|r from what players hold (gifts, overpaid trades, or balances from before these stats)."):format(money(math.abs(gap)))
  end
  lines[2] = table.concat(l2, "\n")
  self.hsLine:SetText(table.concat(lines, "\n"))
  -- the table
  for c, hd in ipairs(self.hsHeads) do hd:SetText("|cff7d7666" .. HS_HEAD[view][c] .. "|r") end
  local list = {}
  if view == "game" then
    for id, g in pairs(hs.games) do list[#list + 1] = { key = id, g = g } end
  else
    for name, g in pairs(hs.players) do list[#list + 1] = { key = name, g = g } end
  end
  table.sort(list, function(a, b)
    local na, nb = a.g.wager, b.g.wager
    if view == "player" then na, nb = a.g.n + a.g.cin, b.g.n + b.g.cin end
    if na ~= nb then return na > nb end
    return a.key < b.key
  end)
  local rows = #self.hsRows
  local pages = max(1, math.ceil(#list / rows))
  self.hsPage = min(max(1, self.hsPage or 1), pages)
  local first = (self.hsPage - 1) * rows
  for i, r in ipairs(self.hsRows) do
    local e = list[first + i]
    if e then
      local g, cells = e.g
      if view == "game" then
        local meta = ns.GAMES[e.key]
        cells = { "|cffffffff" .. (meta and meta.name or tostring(e.key)) .. "|r", tostring(g.n), money(g.wager), money(g.paid), signed(g.wager - g.paid),
          pct(g.paid, g.wager), g.best > 0 and (money(g.best) .. (g.bestCost and g.bestCost > 0 and ("  |cff9a927e%sx|r"):format(ns.FmtX(g.best / g.bestCost)) or "")) or "-" }
      else
        cells = { "|cffffffff" .. ns.ShortName(e.key) .. "|r", tostring(g.n), money(g.wager),
          signed(g.wager - g.paid), money(g.cin), money(g.cout), g.last and date("%Y-%m-%d", g.last) or "-" }
      end
      for c, v in ipairs(cells) do r.cells[c]:SetText(v) end
      r:Show()
    else
      r:Hide()
    end
  end
  self.hsEmpty:SetShown(#list == 0)
  self.hsEmpty:SetText(view == "game" and "|cffaaaaaaNo spins at your house yet. Open it on My house and players can sit down.|r"
    or "|cffaaaaaaNo players at your house yet.|r")
  local note = "HOUSE NET is your profit as the house: bets taken less wins paid (green = you're up). Only booked money counts: agreed trades"
    .. " and corrections both addons accepted. Practice tables aren't counted."
  if (hs.unsplit or 0) > 0 then note = note .. (" %d spins from before these stats aren't split by game."):format(hs.unsplit) end
  self.hsNote:SetText("|cff7d7666" .. note .. "|r")
  self.hsPageText:SetText(#list > rows and ("Page %d / %d  |cffaaaaaa(%d %s)|r"):format(self.hsPage, pages, #list, view == "game" and "games" or "players") or "")
  self.hsNewer:SetShown(#list > rows)
  self.hsOlder:SetShown(#list > rows)
  self.hsNewer:SetEnabled(self.hsPage > 1)
  self.hsOlder:SetEnabled(self.hsPage < pages)
end

StaticPopupDialogs["BILGEWATER_RESET_HOUSE_STATS"] = {
  text = "Reset your house stats to zero?\n\nYour ledgers, players' balances and accounts are kept.",
  button1 = "Reset",
  button2 = "Cancel",
  OnAccept = function() ns.ResetHouseStats() L:RefreshHouseStats() end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

---------------------------------------------------------------------------
-- Is it safe? What the addon can and can't do with your gold, and your own
-- spins re-checked, house by house.
---------------------------------------------------------------------------

local TRUST = {
  { "It can't take your gold by itself",
    "Gold only leaves your bags when you click Trade in the trade window. WoW doesn't let an addon"
    .. " press it for you. The amount goes in only after both addons agreed to it, and you see it before you click."
    .. " Nobody can change your balance on their word: a correction counts only when your addon accepts it." },
  { "Table gold moves by trade only",
    "Both players' addons watch a trade as it happens, so both books agree. Mail can't be checked that way (only one side"
    .. " sees it arrive), so the addon never sends table gold by mail, and gold mailed to a table isn't booked." },
  { "It can't rig a spin",
    "Each result comes from the house's seed, locked in by a hash before you bet, mixed with a secret your PC picks and"
    .. " only reveals after. Your PC works out every spin itself and checks the seed. Neither side can steer it." },
  { "You can check any spin yourself",
    "History > SPIN CHECKER keeps your last " .. 500 .. " spins with the seed and your secret. CHECK works one out again on"
    .. " your PC; REPLAY plays it again. Or type /bilgewater verify." },
  { "It doesn't phone home",
    "WoW addons can't reach the internet. It only talks to other players through WoW's own addon messages, and every"
    .. " file is plain text you can read in Interface\\AddOns\\BilgewaterCasino." },
  { "What it can't promise",
    "A house can refuse to pay you out. Its addon signs a receipt for your cash-out request, and the debt board makes an"
    .. " unpaid one public at once. If your books and the house's disagree, play between you freezes until you both accept"
    .. " a fix (BOOKS). Play at houses you trust and keep deposits small with new ones." },
  { "Your signing key: keep your saved data to yourself",
    "Your key proves your balances and debts are yours. It lives in your SavedVariables file (WTF folder). The addon keeps it out"
    .. " of sight while WoW runs, which stops a casual look, but it can't lock out an addon written to steal it: only use addons you"
    .. " trust, and never share that file. If you have (or think your key leaked), type /bilgewater rotate-key revoke: your old key"
    .. " hands over to a new one and your gold and debts stay as they are. Then /bilgewater deny lists anything the old key signed"
    .. " that you can deny.",
    wide = true },
}

function L:BuildTrust(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eIs it safe?|r")
  local sub = text(p, FRIZ, 11, "")
  sub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  sub:SetText("|cff9a927eWhat this addon can and can't do, in plain words|r")
  local colW = floor((W - 90) / 2)
  local ROW = 86 -- four rows: three pairs and the full-width key warning
  for i, t in ipairs(TRUST) do
    local col, row = (i - 1) % 2, floor((i - 1) / 2)
    local head = text(p, SEMI, 12, "")
    head:SetPoint("TOPLEFT", 20 + col * (colW + 20), -48 - row * ROW)
    head:SetText("|cffe0b75a" .. t[1] .. "|r")
    local body = text(p, FRIZ, 10, "")
    body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -5)
    body:SetWidth(t.wide and colW * 2 + 20 or colW)
    body:SetJustifyH("LEFT")
    body:SetSpacing(2)
    body:SetTextColor(0.85, 0.85, 0.85)
    body:SetText(t[2])
  end
  -- your own spins, re-checked now, per house
  local mh = text(p, SEMI, 12, "")
  local statsY = -48 - 4 * ROW
  mh:SetPoint("TOPLEFT", 20, statsY)
  mh:SetText("|cffe0b75aYour spins, worked out again on your PC|r")
  self.trustStats = text(p, FRIZ, 10, "")
  self.trustStats:SetPoint("TOPLEFT", mh, "BOTTOMLEFT", 0, -6)
  self.trustStats:SetWidth(W - 220)
  self.trustStats:SetJustifyH("LEFT")
  self.trustStats:SetSpacing(3)
  -- opening the page only reads each spin's last verdict; these run the checks
  local again = skinButton(p, "CHECK ALL AGAIN", 130, 22, function() L:RunTrustCheck(true) end, { 0.2, 0.45, 0.2 })
  again:SetPoint("TOPRIGHT", -20, statsY)
  again:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Check all again", 1, 0.82, 0)
    GameTooltip:AddLine("Works out every kept spin again from its seed and your secret, even ones already checked.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  again:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.trustAgain = again
  local new = skinButton(p, "CHECK NEW", 130, 22, function() L:RunTrustCheck(false) end, { 0.55, 0.4, 0.1 })
  new:SetPoint("TOP", again, "BOTTOM", 0, -6)
  new:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Check new spins", 1, 0.82, 0)
    GameTooltip:AddLine("Works out only the spins that haven't been checked on this build yet.", 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
  end)
  new:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.trustNew = new
  local ver = text(p, FRIZ, 10, "")
  ver:SetPoint("BOTTOMLEFT", 20, 14)
  self.trustVer = ver
end

-- Count, per house, how the kept spins checked out. how: nil = only read each spin's
-- last verdict (fast; spins without one count as unchecked), "new" = work out the
-- unchecked ones, "all" = work out every one again.
function ns.CheckAllSpins(how)
  local by, order = {}, {}
  for _, rec in ipairs(ns.db.spins or {}) do
    local key = rec.practice and "Practice table" or ns.ShortName(rec.host or "?")
    local e = by[key]
    if not e then e = { name = key, n = 0, ok = 0, bad = 0, skip = 0, todo = 0 } by[key] = e order[#order + 1] = e end
    e.n = e.n + 1
    local checked, worst = ns.CachedCheck(rec)
    if how == "all" or (how == "new" and not checked) then
      ns.VerifySpin(rec)
      checked, worst = ns.CachedCheck(rec)
    end
    if not checked then e.todo = e.todo + 1
    elseif worst == true then e.ok = e.ok + 1 elseif worst == false then e.bad = e.bad + 1 else e.skip = e.skip + 1 end
  end
  return order
end

-- Work the spins out again a few at a time, so the game doesn't freeze on a long history.
function L:RunTrustCheck(all)
  if self.trustBusy then return end
  local todo = {}
  for _, rec in ipairs(ns.db.spins or {}) do
    if all or not ns.CachedCheck(rec) then todo[#todo + 1] = rec end
  end
  if #todo == 0 then self:RefreshTrust() return end
  self.trustBusy = true
  local i = 0
  local function step()
    for _ = 1, 8 do
      i = i + 1
      local rec = todo[i]
      if not rec then break end
      ns.VerifySpin(rec)
    end
    if i < #todo then
      if self.trustStats then self.trustStats:SetText(("|cffffd100Checking %d / %d spins...|r"):format(i, #todo)) end
      C_Timer.After(0.01, step)
    else
      self.trustBusy = nil
      self:RefreshTrust()
    end
  end
  step()
end

function L:RefreshTrust()
  if self.trustBusy then return end
  local list = ns.CheckAllSpins()
  local lines, unchecked = {}, 0
  for _, e in ipairs(list) do unchecked = unchecked + e.todo end
  if unchecked > 0 then
    lines[#lines + 1] = ("|cffffd100%d spin%s not checked yet on this build.|r  |cffaaaaaaClick CHECK NEW to work %s out.|r"):format(
      unchecked, unchecked == 1 and "" or "s", unchecked == 1 and "it" or "them")
  end
  for i, e in ipairs(list) do
    if i > 6 then lines[#lines + 1] = ("|cffaaaaaa...and %d more houses|r"):format(#list - 6) break end
    local done = e.n - e.todo
    local state = e.bad > 0 and ("|cffff2020%d did NOT check out|r"):format(e.bad)
      or done == 0 and "|cffaaaaaanone checked yet|r"
      or (e.ok == e.n and "|cff40ff40all check out|r" or ("|cff40ff40%d check out|r"):format(e.ok))
    lines[#lines + 1] = ("|cffffffff%s|r  %d spin%s: %s%s%s"):format(e.name, e.n, e.n == 1 and "" or "s", state,
      e.skip > 0 and (" |cffaaaaaa(%d from an older build, skipped)|r"):format(e.skip) or "",
      (e.todo > 0 and done > 0) and (" |cffffd100(%d not checked yet)|r"):format(e.todo) or "")
  end
  self.trustStats:SetText(#lines > 0 and table.concat(lines, "\n") or "|cffaaaaaaNo spins kept yet. Play a few and they're re-checked here.|r")
  if self.trustNew then
    self.trustNew.text:SetText(unchecked > 0 and ("CHECK NEW (%d)"):format(unchecked) or "CHECK NEW")
    self.trustNew:SetEnabled(unchecked > 0)
    if self.trustNew.SetLit then self.trustNew:SetLit(unchecked > 0) end
  end
  self.trustVer:SetText(("|cff7d7666Your build: %s. Everyone at a table must have the same one: /bilgewater version.|r"):format(ns.BuildName()))
end

---------------------------------------------------------------------------
-- Bilgewater Net: who's online, net chat, communities
---------------------------------------------------------------------------

local NET_ROWS, CHAT_LINES, CLUB_ROWS = 10, 11, 5
local CLASS_HEX = { WARRIOR = "c79c6e", PALADIN = "f58cba", HUNTER = "abd473", ROGUE = "fff569", PRIEST = "ffffff",
  SHAMAN = "0070de", MAGE = "69ccf0", WARLOCK = "9482c9", DRUID = "ff7d0a" }

function L:BuildNet(p)
  local Cm = ns.Community
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eBilgewater Net|r")
  self.netSub = text(p, FRIZ, 11, "")
  self.netSub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)

  -- who's online
  local oh = text(p, BOLD, 9, "")
  oh:SetPoint("TOPLEFT", 20, -46)
  oh:SetText("|cff7d7666ONLINE NOW|r")
  self.netRows = {}
  for i = 1, NET_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(300, 20)
    r:SetPoint("TOPLEFT", 16, -60 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.name = text(r, SEMI, 11, "")
    r.name:SetPoint("LEFT", 6, 0)
    r.info = text(r, FRIZ, 10, "")
    r.info:SetPoint("RIGHT", -6, 0)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function()
      if not r.who then return end
      GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
      GameTooltip:AddLine(ns.ShortName(r.who), 1, 0.82, 0.3)
      local m = r.member
      local clubs = {}
      for c in pairs(m.clubs or {}) do clubs[#clubs + 1] = c end
      table.sort(clubs)
      GameTooltip:AddLine(("Level %d %s"):format(m.level or 0, (m.class or ""):lower()), 0.85, 0.85, 0.85)
      if m.house then GameTooltip:AddLine("Their house is open: find it on My table.", 0.4, 1, 0.4) end
      if #clubs > 0 then GameTooltip:AddLine("In " .. table.concat(clubs, ", "), 0.85, 0.85, 0.85, true) end
      local alts = Cm.AltsOf(r.who)
      if #alts > 0 then
        local short = {}
        for _, a in ipairs(alts) do short[#short + 1] = ns.ShortName(a) end
        GameTooltip:AddLine("Same player as " .. table.concat(short, ", ") .. " (proved by their keys)", 0.7, 0.8, 1, true)
      end
      local st, via = Cm.StatsFor(r.who)
      if st then GameTooltip:AddLine((via and ("As " .. ns.ShortName(via) .. ": ") or "") .. L.Reputation(st), 0.85, 0.85, 0.85, true) end
      GameTooltip:AddLine("Right-click to mute or unmute their chat.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnMouseUp", function(_, btn)
      if btn == "RightButton" and r.who then
        Cm.Mute(r.who, not (ns.db.net and ns.db.net.muted and ns.db.net.muted[r.who]))
        L:RefreshNet()
      end
    end)
    self.netRows[i] = r
  end
  self.netEmpty = text(p, FRIZ, 11, "")
  self.netEmpty:SetPoint("TOPLEFT", 24, -66)
  self.netEmpty:SetWidth(290)
  self.netEmpty:SetJustifyH("LEFT")
  self.netPrev = skinButton(p, "<", 26, 20, function() L.netPage = max(1, (L.netPage or 1) - 1) L:RefreshNet() end)
  self.netPrev:SetPoint("TOPLEFT", 236, -42)
  self.netNext = skinButton(p, ">", 26, 20, function() L.netPage = (L.netPage or 1) + 1 L:RefreshNet() end)
  self.netNext:SetPoint("TOPLEFT", 266, -42)

  -- net chat
  local CX = 336
  local ch = text(p, BOLD, 9, "")
  ch:SetPoint("TOPLEFT", CX + 4, -46)
  ch:SetText("|cff7d7666NET CHAT|r  |cff5f5a4eone message every 10 s, long ones go out in parts|r")
  local cbg = CreateFrame("Frame", nil, p)
  cbg:SetPoint("TOPLEFT", CX, -60)
  cbg:SetSize(PW - CX - 16, CHAT_LINES * 18 + 8)
  local cb = box(cbg, "BACKGROUND", "ui_round", 9)
  cb:SetColor(0.055, 0.058, 0.068, 1)
  cbg:EnableMouseWheel(true)
  cbg:SetScript("OnMouseWheel", function(_, d) L.chatBack = max(0, (L.chatBack or 0) + (d > 0 and 3 or -3)) L:RefreshNet() end)
  -- one wrapped text per message, stacked up from the bottom (see RefreshNet)
  self.chatBox_ = cbg
  self.chatH = CHAT_LINES * 18
  self.chatLines = {}
  for i = 1, CHAT_LINES do
    local t = text(cbg, FRIZ, 10, "")
    t:SetWidth(PW - CX - 32)
    t:SetJustifyH("LEFT")
    t:SetJustifyV("BOTTOM")
    t:SetWordWrap(true)
    if t.SetNonSpaceWrap then t:SetNonSpaceWrap(true) end
    self.chatLines[i] = t
  end
  local eb = editBox(p, PW - CX - 16 - 72, false, Cm.CHAT_LONG)
  -- characters left, so a long message is never cut off without warning
  local count = text(p, FRIZ, 9, "")
  count:SetPoint("TOPRIGHT", cbg, "TOPRIGHT", -6, 14)
  self.chatCount = count
  eb:SetScript("OnTextChanged", function(box)
    local n = #(box:GetText() or "")
    if n == 0 then count:SetText("") return end
    local parts = #Cm.SplitChat(Cm.Clean(box:GetText(), Cm.CHAT_LONG))
    count:SetText(("|cff%s%d / %d|r%s"):format(n >= Cm.CHAT_LONG and "ff6040" or "8a8270", n, Cm.CHAT_LONG,
      parts > 1 and ("  |cff8a8270(%d parts)|r"):format(parts) or ""))
  end)
  eb:SetPoint("TOPLEFT", cbg, "BOTTOMLEFT", 0, -6)
  local function send()
    local ok, why = Cm.Say(eb:GetText())
    if ok then eb:SetText("") L.chatBack = 0 else ns.Print("Not sent: %s", why) end
    L:RefreshNet()
  end
  eb:SetScript("OnEnterPressed", function(self) send() self:ClearFocus() end)
  self.chatBox = eb
  self.chatSend = skinButton(p, "SEND", 66, 24, send)
  self.chatSend:SetPoint("LEFT", eb, "RIGHT", 6, 0)
  -- counts down the slow mode
  local tick = CreateFrame("Frame", nil, p)
  local acc = 0
  tick:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.5 then return end
    acc = 0
    local w = Cm.ChatWait()
    self.chatSend:SetText(w > 0 and (w .. "s") or "SEND")
  end)

  -- every Bilgewater community we know of, with its join code: one we make or hear of over
  -- the net goes on this list at once
  local kh = text(p, BOLD, 9, "")
  kh:SetPoint("TOPLEFT", 20, -306)
  kh:SetText("|cff7d7666COMMUNITIES|r  |cff5f5a4eevery Bilgewater community on the net, with its join code|r")
  self.clubSub = text(p, FRIZ, 9, "")
  self.clubSub:SetPoint("TOPRIGHT", -78, -306)
  self.clubPrev = skinButton(p, "<", 26, 20, function() L.clubPage = max(1, (L.clubPage or 1) - 1) L:RefreshNet() end)
  self.clubPrev:SetPoint("TOPRIGHT", -46, -302)
  self.clubNext = skinButton(p, ">", 26, 20, function() L.clubPage = (L.clubPage or 1) + 1 L:RefreshNet() end)
  self.clubNext:SetPoint("TOPRIGHT", -16, -302)
  self.clubRows = {}
  for i = 1, CLUB_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(PW - 32, 20)
    r:SetPoint("TOPLEFT", 16, -324 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.name = text(r, SEMI, 11, "")
    r.name:SetPoint("LEFT", 6, 0)
    r.name:SetWidth(190)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.size = text(r, FRIZ, 10, "")
    r.size:SetPoint("LEFT", 200, 0)
    r.health = text(r, FRIZ, 10, "")
    r.health:SetPoint("LEFT", 330, 0)
    r.code = text(r, BOLD, 10, "")
    r.code:SetPoint("RIGHT", -74, 0)
    r.btn = skinButton(r, "JOIN", 64, 18, function()
      if not r.club then return end
      if r.club.mine then Cm.ShareLink(r.club.name) else Cm.Join(r.club.name) end
    end)
    r.btn:SetPoint("RIGHT", -2, 0)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function()
      local e = r.club
      if not e then return end
      GameTooltip:SetOwner(r, "ANCHOR_TOP")
      GameTooltip:AddLine(e.name, 1, 0.82, 0)
      GameTooltip:AddLine(("%d of %d members, %d on the net, %d can invite, %d linking"):format(e.count, Cm.CLUB_CAP, e.online,
        e.inviters, e.bridges), 0.85, 0.85, 0.85)
      if e.ticket then
        GameTooltip:AddLine("Join code: " .. e.ticket, 1, 1, 1)
        GameTooltip:AddLine(e.mine and "LINK puts a clickable invite in your chat: shift-click it into a message to share it."
          or "JOIN puts a clickable invite in your chat and shows the code to copy. Click the invite to open WoW's own join window.", 0.7, 0.7, 0.7, true)
      else
        GameTooltip:AddLine("No join code yet: it comes over the net once someone who can invite has an invite link for it.", 0.7, 0.7, 0.7, true)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.clubRows[i] = r
  end
  self.clubEmpty = text(p, FRIZ, 10, "")
  self.clubEmpty:SetPoint("TOPLEFT", 24, -328)
  self.clubEmpty:SetWidth(PW - 48)
  self.clubEmpty:SetJustifyH("LEFT")

  -- communities
  self.netClubs = text(p, FRIZ, 10, "")
  self.netClubs:SetPoint("BOTTOMLEFT", 20, 44)
  self.netClubs:SetWidth(PW - 160)
  self.netClubs:SetJustifyH("LEFT")
  self.netInvite = skinButton(p, "INVITE", 110, 22, function() Cm.InviteClick() end)
  self.netInvite:SetPoint("BOTTOMRIGHT", -16, 44)
  tooltip(self.netInvite, "Invite to your community", "Sends a community invite to addon users online who are in no Bilgewater " ..
    "community (up to 5 a click). They get a Join / No thanks popup. Auto-invite does this for you, one every 20 seconds, " ..
    "unless WoW blocks it: /bilgewater autoinvite on|off.")
  self.netJoin = skinButton(p, "JOIN", 70, 22, function() if L.netSuggest then Cm.Join(L.netSuggest) end end)
  self.netJoin:SetPoint("BOTTOMLEFT", 16, 12)
  -- live tooltip: what JOIN would do now, or why there's nothing to join
  self.netJoin:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Join a Bilgewater community", 1, 0.82, 0)
    local s = Cm.Suggestion()
    if s and s.kind == "home" then
      GameTooltip:AddLine(("Joins %s, so other players with the addon find you."):format(s.name), 1, 1, 1, true)
    elseif s then
      GameTooltip:AddLine(("Joins %s too. Nobody online is in both it and %s, so joining links the two."):format(s.name, s.home), 1, 1, 1, true)
    elseif #Cm.mine > 0 then
      GameTooltip:AddLine("Nothing to join: you're already in a Bilgewater community and no other one needs a link. " ..
        "To add a friend, use Invite Member in the Communities window.", 0.8, 0.8, 0.8, true)
    else
      GameTooltip:AddLine("No Bilgewater community has shared an invite with you yet. Ask a member for one, or make your own " ..
        "(Communities window, + Join or Create Community) and name it \"Bilgewater Net\".", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  self.netJoin:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- a greyed-out JOIN still explains itself
  if self.netJoin.SetMotionScriptsWhileDisabled then self.netJoin:SetMotionScriptsWhileDisabled(true) end
  local comm = skinButton(p, "COMMUNITIES", 110, 22, function()
    if ToggleCommunitiesFrame then ToggleCommunitiesFrame() else ns.Print("The Communities window isn't available here.") end
  end)
  comm:SetPoint("LEFT", self.netJoin, "RIGHT", 6, 0)
  -- live tooltip: every Bilgewater community, its size and relay health
  comm:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Bilgewater communities", 1, 0.82, 0)
    local lines = Cm.DirectoryLines()
    for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1) end
    if #lines == 0 then GameTooltip:AddLine("None known yet.", 0.7, 0.7, 0.7) end
    GameTooltip:AddLine("Bilgewater Net reads the member lists of communities whose names start with \"Bilgewater\". " ..
      "Click to open the Communities window.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  comm:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self.netShowChat = check(p, "Net chat in my chat window", function() return ns.db.netChatPrint ~= false end,
    function(v) ns.db.netChatPrint = v end)
  self.netShowChat:SetPoint("LEFT", comm, "RIGHT", 12, 0)
  self.netAlts = check(p, "Link my characters", function() return ns.db.altLink end,
    function(v) ns.db.altLink = v or nil if v then Cm.AnnounceAlts() end end,
    "Your characters on this account vouch for each other with their own keys, so a reputation earned on one counts for all.\n\n|cffff8040Public:|r this signs and posts EVERY character on this account (both factions) to Bilgewater Net, so anyone on the Net can see they're all yours.")
  self.netAlts:SetPoint("LEFT", self.netShowChat.label, "RIGHT", 12, 0)
  -- History follows play live, so a hand played with the page open shows up at once.
  ns.On("HISTORY", function() if L.current == "history" and L.frame and L.frame:IsShown() then L:RefreshHistory() end end)
  ns.On("NET_PEOPLE", function() if L.current == "net" then L:RefreshNet() end end)
  ns.On("NET_CHAT", function() if L.current == "net" then L:RefreshNet() end end)
end

function L:RefreshNet()
  local Cm, N = ns.Community, ns.Net
  if not Cm then return end
  local members = Cm.Members()
  local peers = 0
  for _ in pairs((ns.db.net and ns.db.net.peers) or {}) do peers = peers + 1 end
  self.netSub:SetText(("|cff9a927e%d online, %d players known, signed records only|r"):format(#members, peers))
  local pages = max(1, math.ceil(#members / NET_ROWS))
  self.netPage = min(max(self.netPage or 1, 1), pages)
  local first = (self.netPage - 1) * NET_ROWS
  local muted = (ns.db.net and ns.db.net.muted) or {}
  for i = 1, NET_ROWS do
    local r, e = self.netRows[i], members[first + i]
    r:SetShown(e ~= nil)
    if e then
      r.who, r.member = e.name, e.p
      r.name:SetText(("|cff%s%s|r%s"):format(CLASS_HEX[e.p.class] or "e8e0cc", ns.ShortName(e.name), muted[e.name] and "  |cff808080(muted)|r" or ""))
      r.info:SetText((e.p.house and "|cff40ff40house open|r  " or "") .. ("|cff9a927elvl %d|r"):format(e.p.level or 0))
    end
  end
  self.netEmpty:SetText(#members == 0 and "|cffaaaaaaNobody heard from yet. Join a Bilgewater community, play at a house, or say hello in a city: players you've met pass the word on.|r" or "")
  self.netPrev:SetShown(pages > 1)
  self.netNext:SetShown(pages > 1)

  -- newest at the bottom; each message wraps onto as many lines as it needs, and older
  -- ones stack above it until the box is full
  local lines = Cm.Chat()
  self.chatBack = min(self.chatBack or 0, max(0, #lines - 1))
  local last = #lines - self.chatBack
  local used, slot = 0, 0
  for i = 1, CHAT_LINES do self.chatLines[i]:SetText("") self.chatLines[i]:Hide() end
  for k = last, 1, -1 do
    if slot >= CHAT_LINES then break end
    local l = lines[k]
    local t = self.chatLines[slot + 1]
    t:SetText(("|cff6f685a%s|r |cffffd100%s|r: %s"):format(date("%H:%M", l.t), ns.ShortName(l.from), l.text))
    local h = t:GetStringHeight()
    if type(h) ~= "number" or h <= 0 then h = 13 end
    if slot > 0 and used + h > self.chatH then t:SetText("") break end
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", self.chatBox_, "BOTTOMLEFT", 8, 4 + used)
    t:Show()
    used, slot = used + h + 5, slot + 1
  end
  self.chatShown = slot

  local mine = {}
  local _, dir = Cm.DirectoryLines()
  -- the communities list: ours in gold, each with its join code
  local cpages = max(1, math.ceil(#dir / CLUB_ROWS))
  self.clubPage = min(max(self.clubPage or 1, 1), cpages)
  local cfirst = (self.clubPage - 1) * CLUB_ROWS
  for i = 1, CLUB_ROWS do
    local r, e = self.clubRows[i], dir[cfirst + i]
    r.club = e
    r:SetShown(e ~= nil)
    if e then
      local health, level = Cm.Health(e, #dir)
      r.name:SetText((e.mine and "|cffffd100" or "|cffe8e0cc") .. e.name .. "|r")
      r.size:SetText(("|cff9a927e%d members, %d on the net|r"):format(e.count, e.online))
      r.health:SetText(("|cff%s%s|r"):format(level == "ok" and "70d070" or level == "warn" and "ffd040" or "ff6040", health))
      r.code:SetText(e.ticket and ("|cff9a927ecode|r |cffffffff%s|r"):format(e.ticket) or "|cff808080no join code yet|r")
      r.btn:SetShown(e.ticket ~= nil)
      r.btn:SetText(e.mine and "LINK" or "JOIN")
    end
  end
  local other = Cm.otherWorld or 0
  self.clubSub:SetText(((#dir > 0 and ("|cff5f5a4e%d known|r"):format(#dir) or "")) ..
    (other > 0 and ("  |cff5f5a4e(%d on another faction or realm hidden)|r"):format(other) or ""))
  self.clubPrev:SetShown(cpages > 1)
  self.clubNext:SetShown(cpages > 1)
  self.clubEmpty:SetText(#dir == 0 and "|cffaaaaaaNo Bilgewater community heard of yet. Make one named \"Bilgewater Net 1\" in the Communities " ..
    "window (with an invite link) and it shows up here, and on every other player's list, with its join code.|r" or "")
  local byName = {}
  for _, e in ipairs(dir) do byName[e.name] = e end
  for _, c in ipairs(Cm.mine) do
    local e = byName[Cm.ClubKey(c.name)]
    local health, level = "", nil
    if e then health, level = Cm.Health(e, #dir) end
    mine[#mine + 1] = ("%s |cffaaaaaa(%d members, %d on the net)|r%s"):format(c.name, c.count or 0, e and e.online or 1,
      level and level ~= "ok" and (" |cffffd040" .. health .. "|r") or "")
  end
  local s = Cm.Suggestion()
  self.netSuggest = s and s.name
  local tip
  if s and s.kind == "home" then tip = ("|cffffd040Join %s so other players find you.|r"):format(s.name)
  elseif s then tip = ("|cffffd040Nobody online links %s and %s: join it too to bridge them.|r"):format(s.home, s.name) end
  self.netClubs:SetText(("|cffe0b75aYour communities:|r %s%s"):format(#mine > 0 and table.concat(mine, ", ") or "|cffaaaaaanone yet|r",
    tip and ("\n" .. tip) or ""))
  self.netJoin:SetEnabled(s ~= nil)
  local waiting = Cm.InviteClub() and #Cm.InviteCandidates() or 0
  self.netInvite:SetShown(waiting > 0)
  self.netInvite:SetText(("INVITE (%d)"):format(waiting))
  self.netShowChat:SetChecked(ns.db.netChatPrint ~= false)
  self.netAlts:SetChecked(ns.db.altLink and true or false)
end

---------------------------------------------------------------------------
-- Debt board: unpaid cash-outs heard over Bilgewater Net, and our own
---------------------------------------------------------------------------

local DEBT_ROWS = 14
local STATUS_COL = {
  unpaid = "ff4040", ["part paid"] = "ff6a40", disputed = "ffd100", pending = "ffa040",
  unconfirmed = "c0a070", invalid = "808080", ["other key"] = "c08060", answered = "70d070", settled = "70d070", mailed = "e0c060",
}
local STATUS_TIP = {
  unpaid = "The host's own signature backs this balance, and it's still unpaid. The time is how long since the player asked to be paid.",
  mailed = "The host says it mailed the gold. It clears when the player's own mailbox has it (gold mail can take up to an hour).",
  ["part paid"] = "The player countersigned a lower balance since; the rest is still owed.",
  disputed = "The host signed a later, lower balance, but the player never countersigned it. One of them is wrong.",
  pending = "Just reported.",
  unconfirmed = "Signed with a key we haven't had from the host directly yet. It may be fake.",
  invalid = "The signature isn't the host's real key. Someone made this up.",
  ["other key"] = "Signed with a key we never had from the host. It could be from before the host reinstalled (ask someone who played there), or made up. Shown, not counted.",
  answered = "The player countersigned a later balance of 0: they were paid.",
  settled = "The player reported the debt paid.",
}

-- Has the host received the cash-out request? (Board.lua B.Receipt)
local RECEIPT_TEXT = {
  yes = "|cff70d070yes, signed|r", no = "|cffffa040not yet|r", unchecked = "|cffc0a070signed, unchecked|r",
}
local RECEIPT_TIP = {
  yes = "Host got it: the host's addon signed a receipt for this exact request, checked with the host's own key.",
  no = "Host got it: not yet. The host's addon hasn't signed a receipt for this request (it may have been offline since the player asked). The player's addon keeps sending it.",
  unchecked = "Host got it: a receipt is attached, but it's signed with a key we haven't had from the host directly, so it may be fake.",
}

-- A host's record with us, short (host list) or long (tooltip).
function L.Reputation(st, short)
  if not st then return "no history with you" end
  local days = st.first and math.floor((time() - st.first) / 86400) or 0
  local known = days >= 1 and (days .. "d") or "today"
  local stalls, reseats = st.stalls or 0, st.reseats or 0
  if short then
    return ("known %s, paid you %dx%s"):format(known, st.payouts or 0,
      stalls > 0 and ("|cffffd040, stalled %dx|r"):format(stalls) or "")
  end
  return ("First met %s (%s ago)\nYou deposited %s, were paid %s in %d payout%s%s%s%s%s"):format(
    st.first and date("%Y-%m-%d", st.first) or "?", known, ns.Money(st.deposited or 0, true), ns.Money(st.paid or 0, true),
    st.payouts or 0, (st.payouts or 0) == 1 and "" or "s",
    st.lastPaid and ("\nLast payout " .. date("%Y-%m-%d", st.lastPaid)) or "",
    (st.signed or 0) > 0 and ("\n%d balance%s signed by them"):format(st.signed, st.signed == 1 and "" or "s") or "",
    stalls > 0 and ("\n|cffffd040Went quiet mid-hand %d time%s (last %s)|r"):format(stalls, stalls == 1 and "" or "s",
      st.lastStall and date("%Y-%m-%d", st.lastStall) or "?") or "",
    reseats > 0 and ("\n|cffffd040Changed your balance on a re-seat %d time%s|r"):format(reseats, reseats == 1 and "" or "s") or "")
end

function L.HostTooltip(r)
  if not r.host then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  GameTooltip:AddLine(ns.ShortName(r.host), 1, 0.82, 0.3)
  local rep = r.rep or {}
  GameTooltip:AddLine(L.Reputation(rep.st), 0.85, 0.85, 0.85, true)
  local d = rep.d
  if d then
    if d.owed > 0 then GameTooltip:AddLine(("Owes %s to %d player%s, the oldest unpaid %s"):format(ns.Money(d.owed, true), d.players, d.players == 1 and "" or "s", ns.Board.Ago(d.since or 0)), 1, 0.25, 0.25, true) end
    if (d.mailed or 0) > 0 then GameTooltip:AddLine(("%d payout%s mailed, awaiting receipt"):format(d.mailed, d.mailed == 1 and "" or "s"), 0.88, 0.75, 0.38, true) end
    if d.disputed > 0 then GameTooltip:AddLine(("%d disputed payout%s (%s): the host says paid, the player hasn't confirmed"):format(d.disputed, d.disputed == 1 and "" or "s", ns.Money(d.disputedOwed, true)), 1, 0.82, 0, true) end
    if d.unconfirmed > 0 then GameTooltip:AddLine(d.unconfirmed .. " claim(s) not yet confirmed", 1, 0.5, 0.25, true) end
  end
  GameTooltip:AddLine("See the Debt board page for details.", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

function L:BuildDebts(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eDebt board|r")
  local hsub = text(p, FRIZ, 11, "")
  hsub:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 12, 2)
  hsub:SetText("|cff9a927eEvery cash-out request stays here until it's paid, backed by the host's own signature|r")
  self.debtMine = text(p, FRIZ, 10, "")
  self.debtMine:SetPoint("TOPLEFT", 20, -44)
  self.debtMine:SetWidth(W - 80)
  self.debtMine:SetJustifyH("LEFT")
  -- your gold with up to 3 hosts, each with a button to ask for it (no need to sit down)
  self.debtMineRows = {}
  for i = 1, 3 do
    local row = {}
    row.t = text(p, FRIZ, 10, "")
    row.t:SetPoint("TOPLEFT", 20, -58 - (i - 1) * 15)
    row.t:SetWidth(W - 200)
    row.t:SetJustifyH("LEFT")
    if row.t.SetWordWrap then row.t:SetWordWrap(false) end
    row.b = skinButton(p, "ASK FOR PAYOUT", 110, 14, function()
      if row.host then ns.Board.RequestCashout(row.host) end
    end, { 0.5, 0.4, 0.15 })
    row.b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -24, -57 - (i - 1) * 15)
    tooltip(row.b, "Ask for a payout", "Asks this host to pay you, by trade, everything they hold of yours. You don't need to sit at their table, " ..
      "and they needn't be online: it reaches their addon as soon as it is. Only a request goes on the debt board, with how long it's been unpaid, until it's paid. " ..
      "\"Seen by N members\" is only a guide (one person can play many characters); only the host's signed receipt proves their addon has it.")
    row.x = skinButton(p, "CANCEL", 60, 14, function()
      if row.host then ns.Board.CancelCashout(row.host) end
    end, { 0.4, 0.15, 0.12 })
    row.x:SetPoint("RIGHT", row.b, "LEFT", -6, 0)
    tooltip(row.x, "Cancel the request", "Takes your cash-out request back. Your balance with them stays as it is.")
    self.debtMineRows[i] = row
  end
  -- the "unpaid 5 min" times move on while the page is open
  local function tickDebts()
    if L.current == "debts" and L.frame and L.frame:IsShown() then L:RefreshDebts() end
    C_Timer.After(30, tickDebts)
  end
  C_Timer.After(30, tickDebts)
  local COLS = { 0, 120, 240, 340, 470, 570 }
  for c, label in ipairs({ "HOST", "PLAYER", "CASH-OUT ASKED", "STATUS", "HOST GOT IT?", "ASKED ON" }) do
    local hd = text(p, BOLD, 9, "")
    hd:SetPoint("TOPLEFT", 20 + COLS[c], -104)
    hd:SetText("|cff7d7666" .. label .. "|r")
  end
  self.debtRows = {}
  for i = 1, DEBT_ROWS do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 90, 20)
    r:SetPoint("TOPLEFT", 16, -118 - (i - 1) * 22)
    r.bg = box(r, "BACKGROUND", "ui_round", 6)
    r.bg:SetColor(1, 1, 1, i % 2 == 0 and 0.03 or 0.05)
    r.cells = {}
    for c = 1, 6 do
      local t = text(r, FRIZ, 10, "")
      t:SetPoint("LEFT", 4 + COLS[c], 0)
      t:SetWidth((COLS[c + 1] or (W - 90)) - COLS[c] - 8)
      t:SetJustifyH("LEFT")
      if t.SetWordWrap then t:SetWordWrap(false) end
      r.cells[c] = t
    end
    r:EnableMouse(true)
    r:SetScript("OnEnter", function()
      if not r.status then return end
      GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
      GameTooltip:AddLine((r.status:gsub("^%l", string.upper)), 1, 0.82, 0.3)
      GameTooltip:AddLine(STATUS_TIP[r.status] or "", 0.85, 0.85, 0.85, true)
      if r.receipt then GameTooltip:AddLine(RECEIPT_TIP[r.receipt], 0.75, 0.85, 0.75, true) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.debtRows[i] = r
  end
  self.debtEmpty = text(p, FRIZ, 11, "")
  self.debtEmpty:SetPoint("TOPLEFT", 24, -126)
  self.debtNewer = skinButton(p, "PREV", 70, 20, function() L.debtPage = max(1, (L.debtPage or 1) - 1) L:RefreshDebts() end)
  self.debtNewer:SetPoint("BOTTOMRIGHT", -94, 10)
  self.debtOlder = skinButton(p, "NEXT", 70, 20, function() L.debtPage = (L.debtPage or 1) + 1 L:RefreshDebts() end)
  self.debtOlder:SetPoint("BOTTOMRIGHT", -16, 10)
  self.debtPageText = text(p, FRIZ, 10, "OUTLINE")
  self.debtPageText:SetPoint("BOTTOMLEFT", 16, 14)
  ns.On("BOARD_CHANGED", function() if L.current == "debts" then L:Refresh() end end)
end

function L:RefreshDebts()
  local B = ns.Board
  if not B then return end
  -- our own cash-outs a host still holds
  local mine = B.Mine()
  local now = B.Now()
  for i = 1, 3 do
    local m, row = mine[i], self.debtMineRows[i]
    local state
    row.host = m and m.host
    row.b:SetShown(m ~= nil and not m.mailed)
    row.x:SetShown(m ~= nil and m.req ~= nil and not m.mailed)
    if not m then
      row.t:SetText("")
    elseif m.mailed then
      state = ("|cffe0c060mailed %s ago, awaiting receipt|r - open a mailbox to confirm"):format(B.Ago(now - m.mailed.t))
    elseif m.disputed then
      state = ("|cffffd100%s says you were paid|r - type /bilgewater paid %s if the gold arrived"):format(ns.ShortName(m.host), ns.ShortName(m.host))
    elseif m.req then
      state = ("|cffff4040cash-out asked %s, unpaid %s|r - %s"):format(money(m.req.amount), B.Ago(now - (m.req.t or now)), B.DeliveryLine(m.req, m.host))
    else
      state = "|cffaaaaaabalance only, no cash-out asked|r"
    end
    if m and m.settle and m.settle.state == "disputed" then state = state .. " |cffff8040correction disputed|r" end
    if m then
      row.t:SetText(("%s %s %s of yours  %s"):format(ns.ShortName(m.host), m.mailed and "mailed you" or "holds", money(m.bal), state))
      row.b:SetText(m.req and "ASK AGAIN" or "ASK FOR PAYOUT")
    end
  end
  self.debtMine:SetText("|cfff2c14eYour gold with hosts|r" .. (#mine == 0 and "  |cffaaaaaanone: every host has paid you out|r"
    or #mine > 3 and ("  |cffaaaaaa(%d hosts, the 3 biggest shown)|r"):format(#mine) or ""))

  local list = B.List()
  local pages = max(1, math.ceil(#list / DEBT_ROWS))
  self.debtPage = min(max(self.debtPage or 1, 1), pages)
  local first = (self.debtPage - 1) * DEBT_ROWS
  for i = 1, DEBT_ROWS do
    local r, e = self.debtRows[i], list[first + i]
    r:SetShown(e ~= nil)
    if e then
      local c = e.claim
      r.status = e.status
      local col = STATUS_COL[e.status] or "ffffff"
      r.cells[1]:SetText("|cffffffff" .. ns.ShortName(c.host) .. "|r" .. (ns.TradeWatch and ns.TradeWatch.Tag(c.host) or ""))
      r.cells[2]:SetText(ns.ShortName(c.player) .. (ns.TradeWatch and ns.TradeWatch.Tag(c.player) or ""))
      r.cells[3]:SetText(e.owed > 0 and money(e.owed) or ("|cff808080" .. ns.Money(c.bal, true) .. "|r"))
      r.cells[4]:SetText("|cff" .. col .. B.Describe(c, e.status):gsub(", awaiting receipt", "") .. "|r")
      r.receipt = e.owed > 0 and B.Receipt(c, e.status) or nil
      r.cells[5]:SetText(RECEIPT_TEXT[r.receipt] or "|cff606060-|r")
      r.cells[6]:SetText(e.status == "mailed" and "|cffaaaaaaawaiting receipt|r" or (c.asked and c.asked > 0 and date("%m-%d %H:%M", c.asked)) or "?")
    end
  end
  self.debtEmpty:SetText(#list == 0 and "|cffaaaaaaThe board is clear: no unpaid cash-outs reported.|r" or "")
  local open = 0
  for _, e in ipairs(list) do if e.owed > 0 then open = open + 1 end end
  self.debtPageText:SetText(("Page %d / %d  |cffaaaaaa(%d claims, %d open)|r"):format(self.debtPage, pages, #list, open))
  self.debtNewer:SetEnabled(self.debtPage > 1)
  self.debtOlder:SetEnabled(self.debtPage < pages)
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

function L:BuildSettings(p)
  local h = text(p, MORPH, 20, "")
  h:SetPoint("TOPLEFT", 16, -12)
  h:SetText("|cfff2c14eSettings|r")
  local hs = function() return house() end
  self.checks = {
    check(p, "House open: accept seat requests", function() return hs().open and ns.db.allowHosting end,
      function(v) ns.SetHouseOpen(v) end, "Lets players with the addon ask you for a seat."),
    check(p, "Seat new players without asking", function() return hs().autoSeat end, function(v) hs().autoSeat = v end,
      "Returning players with a balance are always seated."),
    check(p, "Collect mailed deposits automatically", function() return hs().autoCollect end, function(v) hs().autoCollect = v end,
      "When your mailbox opens, gold mailed with the subject \"" .. ns.MAIL_DEPOSIT .. "\" is collected and credited. Other mail is never touched."),
    check(p, "Voice lines", function() return not ns.db.noVoice end, function(v) ns.db.noVoice = not v end),
    check(p, "Sound", function() return not ns.db.mute end, function(v) ns.db.mute = not v UI:Refresh() end),
    check(p, "Turbo spins", function() return ns.db.turbo end, function(v) ns.db.turbo = v UI:Refresh() end),
    check(p, "Character and spell effects on wins", function() return not ns.db.noModels end, function(v) ns.db.noModels = not v end,
      "Your own character cheers beside big wins and bonuses, with a spell effect behind the banner and, on some machines, its boss or beast. Cosmetic only."),
    check(p, "Minimap button", function() return not ns.db.minimap.hide end, function(v) ns.db.minimap.hide = not v L:UpdateMinimap() end),
  }
  if not ns.TABLE_MAIL then table.remove(self.checks, 3):Hide() end -- (collect mailed deposits)
  for i, c in ipairs(self.checks) do c:SetPoint("TOPLEFT", 16, -40 - (i - 1) * 26) end
  local col2 = 370
  local sh = text(p, BOLD, 12, "")
  sh:SetPoint("TOPLEFT", col2, -44)
  sh:SetText("|cffe0b75aHouse limits|r")
  self.seatStep = stepper(p, "Seats at once", function() return hs().seats end, function(v) hs().seats = v ns.Fire("HOUSE_CHANGED") end, 1, 10)
  self.seatStep:SetPoint("TOPLEFT", col2, -66)
  self.idleStep = stepper(p, "Idle seat timeout (min)", function() return hs().idleMinutes end, function(v) hs().idleMinutes = v end, 5, 60)
  self.idleStep:SetPoint("TOPLEFT", col2, -94)
  local bl = text(p, FRIZ, 11, "OUTLINE")
  bl:SetPoint("TOPLEFT", col2, -128)
  bl:SetText("Bankroll limit (gold)")
  local bb = editBox(p, 80, true, 7)
  bb:SetPoint("TOPLEFT", col2 + 190, -124)
  bb:SetScript("OnEnterPressed", function(self)
    hs().bankroll = (tonumber(self:GetText()) or 0) * GOLD
    self:ClearFocus()
    ns.Fire("HOUSE_CHANGED")
  end)
  bb:SetScript("OnEditFocusLost", function(self) hs().bankroll = (tonumber(self:GetText()) or 0) * GOLD ns.Fire("HOUSE_CHANGED") end)
  self.bankBox = bb
  local bn = text(p, FRIZ, 9, "")
  bn:SetPoint("TOPLEFT", col2, -150)
  bn:SetWidth(300)
  bn:SetJustifyH("LEFT")
  bn:SetTextColor(0.75, 0.75, 0.75)
  bn:SetText("The most of your own gold the house may lose. 0 = all of your spare gold. Players' deposits are never counted as bankroll.")

  -- Max bet: automatic (from the bankroll), or the house's own cap
  local function capIndex()
    local cur = hs().maxBetCap or 0
    for i, v in ipairs(ns.MAXBET_STEPS) do if v == cur then return i end end
    return 1
  end
  self.capStep = stepper(p, "Max bet", capIndex, function(i)
    hs().maxBetCap = ns.MAXBET_STEPS[i]
    ns.Fire("HOUSE_CHANGED")
    if ns.HouseLimitsChanged then ns.HouseLimitsChanged() end
  end, 1, #ns.MAXBET_STEPS, function(i) return i == 1 and "auto" or ns.Money(ns.MAXBET_STEPS[i]) end)
  self.capStep:SetPoint("TOPLEFT", col2, -186)
  local bxn = text(p, FRIZ, 9, "")
  bxn:SetPoint("TOPLEFT", col2, -212)
  bxn:SetWidth(300)
  bxn:SetJustifyH("LEFT")
  bxn:SetTextColor(0.75, 0.75, 0.75)
  self.capNote = bxn

  -- show-and-check tools: the win models, and a pretend house full of bots
  local pv = skinButton(p, "PREVIEW WIN EFFECTS", 160, 22, function()
    ns.Fire("TOGGLE_UI", true)
    if ns.Models then ns.Models.Preview(UI) end
  end)
  pv:SetPoint("TOPLEFT", col2, -262)
  tooltip(pv, "Preview win effects", "Plays every big-win tier and this machine's bonus look on the open machine, to check the character, boss and spell-effect models show in your client. No spin, no gold.")
  if ns.Sim then
    local sb = skinButton(p, "REHEARSE A BUSY HOUSE", 170, 22, function() ns.Sim.Toggle() end)
    sb:SetPoint("TOPLEFT", col2 + 166, -262)
    tooltip(sb, "Rehearse a busy house", "Opens a pretend house in this client with 4 to 40 bot seats spinning against it, to watch max bets, reserves and checks under load. Pretend gold only; nothing is sent to anyone.")
  end

  -- Player protection: warnings and auto cash-out (amounts in gold, 0 = off)
  local ph = text(p, BOLD, 12, "")
  ph:SetPoint("TOPLEFT", 16, -250)
  ph:SetText("|cffe0b75aWhen you play at someone's house|r")
  local prot = ns.db.protect
  self.protBoxes = {}
  local rows = {
    { "warnAt", "Warn above (gold)", "Asks before a deposit would leave more than this with one host." },
    { "newWarnAt", "...with a new host (gold)", "The same, for hosts who haven't paid you out yet or you met in the last 3 days." },
    { "autoCashout", "Cash-out point (gold)", "When your balance reaches this, autospin stops and you're reminded to cash out. Nothing is asked for automatically. 0 = off." },
  }
  for i, r in ipairs(rows) do
    local lbl = text(p, FRIZ, 11, "OUTLINE")
    lbl:SetPoint("TOPLEFT", 16, -250 - i * 26)
    lbl:SetText(r[2])
    local eb = editBox(p, 70, true, 7)
    eb:SetPoint("TOPLEFT", 216, -246 - i * 26)
    local function save(self)
      prot[r[1]] = (tonumber(self:GetText()) or 0) * GOLD
      self:ClearFocus()
    end
    eb:SetScript("OnEnterPressed", save)
    eb:SetScript("OnEditFocusLost", function(self) prot[r[1]] = (tonumber(self:GetText()) or 0) * GOLD end)
    tooltip(eb, r[2], r[3])
    eb.key = r[1]
    self.protBoxes[i] = eb
  end

  local fair = text(p, FRIZ, 10, "")
  fair:SetPoint("BOTTOMLEFT", 20, 22)
  fair:SetWidth(W - 100)
  fair:SetJustifyH("LEFT")
  fair:SetTextColor(0.85, 0.85, 0.85)
  fair:SetSpacing(2)
  fair:SetText("|cffe0b75aHow fair play works|r\n"
    .. "Every spin mixes a seed the house committed to in advance with a secret from the player, so neither side can steer it; both"
    .. " clients compute the same result and keep the same ledger. Max bets are sized so the house can always pay every seat's top win."
    .. " What no addon can force: gold only moves when someone clicks Accept or Send, so play with people you trust. Your full record is in History.")
end

function L:RefreshSettings()
  for _, c in ipairs(self.checks) do c:SetChecked(c.get() and true or false) end
  self.seatStep.Update()
  self.idleStep.Update()
  self.capStep.Update()
  do
    local hs = house()
    local top = ns.HouseTopPayout(ns.HouseSeatRisk(hs, { seated = ns.HouseSeated(hs) > 0 }), hs.maxBetCap)
    self.capNote:SetText(("Biggest bet you'll take. Auto: what your bankroll covers, split between seats. Each machine's max bet is sized to its top win, so one spin pays at most |cffffd700%s|r."):format(
      ns.ShortGold(top)))
  end
  for _, eb in ipairs(self.protBoxes or {}) do
    if not eb:HasFocus() then eb:SetText(tostring(floor((ns.db.protect[eb.key] or 0) / GOLD))) end
  end
  if not self.bankBox:HasFocus() then
    local b = house().bankroll or 0
    self.bankBox:SetText(b > 0 and tostring(floor(b / GOLD)) or "")
  end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------

function L:BuildMinimap()
  if self.mm or not Minimap then return end
  local b = CreateFrame("Button", "BilgewaterCasinoMinimapButton", Minimap)
  self.mm = b
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  local icon = b:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 1)
  icon:SetTexture(FX.Icon({ "Interface\\Icons\\INV_Misc_Coin_17", "Interface\\Icons\\INV_Misc_Coin_01" }))
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b.glow = b:CreateTexture(nil, "ARTWORK")
  b.glow:SetSize(36, 36)
  b.glow:SetPoint("CENTER")
  b.glow:SetTexture(FX.Tex("glow"))
  b.glow:SetBlendMode("ADD")
  b.glow:SetVertexColor(0.3, 1, 0.3)
  b.glow:Hide()
  local function place()
    local a = math.rad(ns.db.minimap.angle or 200)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
  end
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale()
      ns.db.minimap.angle = math.deg(math.atan2(cy / sc - my, cx / sc - mx))
      place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", function(_, btn)
    if btn == "RightButton" then ns.Fire("TOGGLE_UI") else L:Show(nil) end
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Bilgewater Casino", 1, 0.82, 0)
    local s = S()
    if s then
      GameTooltip:AddLine((s.practice and "Practice table" or ("At " .. ns.ShortName(s.partner) .. "'s house")) .. ": " .. ns.Money(s.balance), 1, 1, 1)
    end
    local hs = house()
    if hs.open and ns.db.allowHosting then
      GameTooltip:AddLine(("Your house: open, %d seated, owes %s"):format(ns.HouseSeated(hs), ns.Money(ns.HouseOwed(hs))), 0.4, 1, 0.4)
    end
    GameTooltip:AddLine("Left-click: menu   Right-click: the machine   Drag: move", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  place()
  self:UpdateMinimap()
end

function L:UpdateMinimap()
  if not self.mm then return end
  self.mm:SetShown(not ns.db.minimap.hide)
  local hs = house()
  self.mm.glow:SetShown(hs.open and ns.db.allowHosting and ns.HouseSeated(hs) > 0)
end

---------------------------------------------------------------------------
-- Mailbox panel (next to the Blizzard mail window)
---------------------------------------------------------------------------

function L:BuildMailPanel()
  if self.mail or not MailFrame or not ns.TABLE_MAIL then return end
  local m = CreateFrame("Frame", nil, MailFrame)
  self.mail = m
  m:SetSize(250, 230)
  m:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 6, -24)
  local bg = box(m, "BACKGROUND", "ui_round", 14)
  bg:SetColor(INK[1], INK[2], INK[3], 0.97)
  local trim = box(m, "BORDER", "ui_ring", 14)
  trim:SetColor(GOLDC[1], GOLDC[2], GOLDC[3], 0.45)
  local t = text(m, MORPH, 15, "OUTLINE")
  t:SetPoint("TOP", 0, -10)
  t:SetText("|cfff2c14eBilgewater Mail|r")
  m.player = text(m, FRIZ, 10, "OUTLINE")
  m.player:SetPoint("TOPLEFT", 12, -34)
  m.player:SetWidth(226)
  m.player:SetJustifyH("LEFT")
  m.amount = editBox(m, 80, true, 7)
  m.amount:SetPoint("TOPLEFT", 16, -70)
  local g = text(m, FRIZ, 10, "OUTLINE")
  g:SetPoint("LEFT", m.amount, "RIGHT", 3, 0)
  g:SetText("g")
  m.dep = skinButton(m, "MAIL DEPOSIT", 110, 20, function()
    ns.MailDeposit((tonumber(m.amount:GetText()) or 0) * GOLD)
  end, { 0.15, 0.5, 0.15 })
  m.dep:SetPoint("LEFT", g, "RIGHT", 8, 0)
  m.house = text(m, FRIZ, 10, "OUTLINE")
  m.house:SetPoint("TOPLEFT", 12, -100)
  m.house:SetWidth(226)
  m.house:SetJustifyH("LEFT")
  m.collect = skinButton(m, "COLLECT", 90, 20, function() ns.CollectNextDeposit() end, { 0.15, 0.5, 0.15 })
  m.collect:SetPoint("TOPRIGHT", -12, -96)
  -- the books follow mail the addon sent; gold mailed by hand may not be counted
  m.warn = text(m, FRIZ, 9, "OUTLINE")
  m.warn:SetPoint("BOTTOMLEFT", 12, 8)
  m.warn:SetWidth(226)
  m.warn:SetJustifyH("LEFT")
  m.warn:SetText("|cffffd040Send table gold with these buttons only.|r |cffaaaaaaGold mailed by hand, or with the subject changed, may not be counted. Collecting from the normal mail window is fine.|r")
  m.rows = {}
  for i = 1, 4 do
    local r = CreateFrame("Frame", nil, m)
    r:SetSize(226, 20)
    r:SetPoint("TOPLEFT", 12, -126 - (i - 1) * 24)
    r.text = text(r, FRIZ, 10, "OUTLINE")
    r.text:SetPoint("LEFT")
    r.btn = skinButton(r, "MAIL", 50, 18, function() if r.acct then ns.MailPayout(r.acct) end end, { 0.5, 0.4, 0.15 })
    r.btn:SetPoint("RIGHT")
    m.rows[i] = r
  end
end

function L:RefreshMail()
  if not self.mail then self:BuildMailPanel() end
  local m = self.mail
  if not m then return end
  local s = S()
  local hs = house()
  local deps = ns.MailDeposits()
  local owed = {}
  for _, a in pairs(hs.accounts) do if a.balance > 0 then owed[#owed + 1] = a end end
  table.sort(owed, function(a, b)
    if (a.cashRequest and 1 or 0) ~= (b.cashRequest and 1 or 0) then return a.cashRequest ~= nil end
    return a.balance > b.balance
  end)
  local showPlayer = s and not s.practice
  local showHouse = #deps > 0 or #owed > 0
  if not ns.MailOpen() or not (showPlayer or showHouse) then m:Hide() return end
  m:Show()
  m.player:SetText(showPlayer and ("Deposit to |cffffffff" .. ns.ShortName(s.partner) .. "|r by mail:") or "|cff888888Not seated at a house.|r")
  m.amount:SetShown(showPlayer)
  m.dep:SetShown(showPlayer)
  local total = 0
  for _, d in ipairs(deps) do total = total + d.money end
  m.house:SetText(#deps > 0 and ("|cffe0b75aYour house:|r %d deposit%s (%s)"):format(#deps, #deps == 1 and "" or "s", ns.Money(total, true))
    or (#owed > 0 and "|cffe0b75aYour house:|r players you owe" or ""))
  m.collect:SetShown(#deps > 0)
  for i = 1, 4 do
    local r, a = m.rows[i], owed[i]
    r:SetShown(a ~= nil)
    if a then
      r.acct = a.name
      r.text:SetText(ns.ShortName(a.name) .. " " .. ns.Money(a.balance, true) .. (a.cashRequest and a.cashRequest.mode == "mail" and " |cffe0b75aasked|r" or ""))
    end
  end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------

ns.On("LOADED", function()
  L:BuildMinimap()
end)
ns.On("LOGIN", function() L:BuildMinimap() end)
ns.On("TOGGLE_MENU", function(page, force) L:Show(page, force) end)
for _, e in ipairs({ "SESSION_CHANGED", "HOUSE_CHANGED", "HOUSE_FEED", "HOSTS_CHANGED", "MONEY_CHANGED" }) do
  ns.On(e, function() L:Refresh() L:UpdateMinimap() if L.mail and L.mail:IsShown() then L:RefreshMail() end end)
end
ns.On("MAIL_CHANGED", function() L:RefreshMail() L:Refresh() end)
ns.On("HOUSE_SPIN", function(name, res, cost, win)
  if win >= cost * 50 and not ns.db.mute then
    ns.Print("|cffe0b75a%s just won %s at your house (%.0fx)!|r", ns.ShortName(name), ns.Money(win), res.totalX)
  end
end)

-- clear the one-off Communities probe from saved data
ns.On("LOGIN", function() if ns.db then ns.db.clubProbe, ns.db.edProbe = nil, nil end end)
