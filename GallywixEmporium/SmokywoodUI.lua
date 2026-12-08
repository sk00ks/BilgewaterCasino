-- Greatfather Winter's Smokywood Sweets 1000: the 7x7 cluster grid, drops and tumbles, the
-- marked spots and ornament multipliers (a layer under the sweets that stays put
-- while they fall), the free spins, the feature buy, paytable and playback. It
-- sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.SmokywoodEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 42, 4
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local BELL = G.BELL

local ORANGE = { 0.95, 0.22, 0.25 }
local ORNAMENT = { 1, 0.82, 0.35 }
local PURPLE = { 0.3, 0.85, 0.45 }
-- a tint per sweet so the icons read as candy even when the client falls back
local TINT = {
  -- real candy art now: only a light warm wash, so each sweet keeps its own colours
  { 1, 0.97, 0.88 }, { 1, 0.95, 0.9 }, { 1, 1, 1 }, { 1, 1, 1 }, { 1, 0.97, 0.92 }, { 1, 1, 1 }, { 1, 1, 1 },
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function ornamentColor(v)
  if v >= 256 then return { 0.6, 0.95, 1 } elseif v >= 64 then return { 1, 0.35, 1 } elseif v >= 16 then return { 1, 0.45, 0.15 } end
  return ORNAMENT
end

---------------------------------------------------------------------------
-- Cells and spots
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 3)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 16, FC + 16)
  f.glow:Hide()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 4, -4)
  f.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  f.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.fire:SetPoint("CENTER")
  f.fire:SetSize(FC + 12, FC + 12)
  f.fire:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.c, f.r = c, r
  return f
end

-- The spot layer: a frost frost when marked, a ornament and its multiplier once lit.
local function newSpot(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 1)
  f.plate = tex(f, "BACKGROUND", "tile_smokywood")
  f.plate:SetAllPoints()
  f.frost = tex(f, "BORDER", "spot")
  f.frost:SetAllPoints()
  f.frost:Hide()
  f.flame = tex(f, "ARTWORK", "glow", "ADD")
  f.flame:SetPoint("CENTER")
  f.flame:SetSize(FC + 20, FC + 20)
  f.flame:Hide()
  -- the ornament's number sits above the sweets
  local top = CreateFrame("Frame", nil, parent)
  top:SetAllPoints(f)
  top:SetFrameLevel(parent:GetFrameLevel() + 6)
  f.value = text(top, MORPH, 12, "THICKOUTLINE")
  f.value:SetPoint("TOPRIGHT", 1, 2)
  f.top = top
  f.v = nil
  return f
end

local function setSpot(sp, v)
  sp.v = v
  if v == nil then
    sp.frost:Hide()
    sp.flame:Hide()
    sp.value:SetText("")
  elseif v == 0 then
    sp.frost:Show()
    sp.frost:SetVertexColor(1, 1, 1)
    sp.flame:Hide()
    sp.value:SetText("")
  else
    local col = ornamentColor(v)
    sp.frost:Show()
    sp.frost:SetVertexColor(1, 0.85, 0.6)
    sp.flame:SetVertexColor(col[1], col[2], col[3])
    sp.flame:Show()
    sp.value:SetText(colorText(col, "x" .. v))
  end
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym)
  -- a pop-out fade still running (turbo) must not hide the new symbol
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.sym = sym
  if sym == BELL then
    cell.icon:SetTexture(FX.Icon(G.Symbols[BELL].icons))
    cell.icon:SetVertexColor(1, 0.8, 0.5)
    cell.fire:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
    cell.fire:Show()
  elseif sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    local t = TINT[sym]
    cell.icon:SetVertexColor(t[1], t[2], t[3])
  else
    cell.icon:SetTexture(nil)
  end
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, 7 do total = total + w[i] end
  local x = random() * total
  for i = 1, 7 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 7
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildSmokywood(parent)
  local f = { cells = {}, spots = {}, colGlow = {} }
  self.smokywood = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: ornament count / buy, or the free spins
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.95, 0.5, 0.2)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("LEFT", 10, 0)
  hd.mid:SetPoint("RIGHT", -184, 0)
  hd.mid:SetJustifyH("LEFT")
  hd.buy = skinButton(hd, ("BUY %dx"):format(G.BuyCost("buy")), 86, 20, function() UI:AskBuySmokywood() end, { 0.5, 0.2, 0.05 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Free Spins", ORANGE[1], ORANGE[2], ORANGE[3])
    GameTooltip:AddLine(("%d free spins. Marked spots and ornaments stay for the whole round."):format(G.FREE_SPINS[3]), 1, 1, 1, true)
    GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost("buy"), ns.Money(G.BuyCost("buy") * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.super = skinButton(hd, ("SUPER %dx"):format(G.BuyCost("super")), 86, 20, function() UI:AskBuySmokywood("super") end, { 0.55, 0.06, 0.1 })
  hd.super:SetPoint("RIGHT", hd.buy, "LEFT", -2, 0)
  hd.super:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Super Free Spins", ORNAMENT[1], ORNAMENT[2], ORNAMENT[3])
    GameTooltip:AddLine(("%d free spins with every spot already lit at x2."):format(G.FREE_SPINS[3]), 1, 1, 1, true)
    GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost("super"), ns.Money(G.BuyCost("super") * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  hd.super:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.name:SetText(colorText(ORANGE, "FREE SPINS"))
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", -10, 0)
  bi.ornaments = text(bi, MORPH, 12, "OUTLINE")
  bi.ornaments:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the grid window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.05, 0.01, 0.07, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
  glow:SetAlpha(0.5)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.65, 0.3)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.spots[c], f.cells[c] = {}, {}
    for r = 1, ROWS do
      f.spots[c][r] = newSpot(grid, c, r)
      f.cells[c][r] = newCell(grid, c, r)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.45)
  -- a cluster's ornaments add up here
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(200, 60)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(260, 120)
  big.glow:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
  big.text = text(big, MORPH, 32, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildSmokywoodPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildSmokywoodPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_smokywood")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffa040SMOKYWOOD SWEETS 1000 PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.15, 0.05 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 8, "OUTLINE")
  head:SetPoint("TOPRIGHT", -24, -56)
  head:SetText("|cffe0c080SYMBOLS IN THE CLUSTER:|r|cffaaaaaa  5        6        7        8        9      10-11   12-14    15+|r")
  p.rows = {}
  local y = -70
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 70, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetText(G.Symbols[s].name)
    row.cols = {}
    for k = 1, 8 do
      local v = text(row, LEDF, 10, "OUTLINE")
      v:SetPoint("RIGHT", -(8 - k) * 36, 0)
      v:SetWidth(38)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #G.PAYING * 19 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.smokywood.paytable = p
end

function UI:ToggleSmokywoodPaytable()
  local p = self.smokywood.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Cluster pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 8 do row.cols[k]:SetText(compact(pay[k] * G.Tune.payScale * bet)) end
  end
  local F = G.FREE_SPINS
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffa040", {
      "Cluster pays on a 7x7 grid: 5 or more matching sweets touching up, down, left or right.",
      "Every win |cffffa040TUMBLES|r: the sweets are unwrapped, the rest drop and new ones fall in, until no win is left.",
    } },
    { "ORNAMENT SPOTS", "ffd060", {
      "An unwrapped sweet leaves its spot frosted.",
      "The next win on a frosted spot lights a |cffffd060x2 ornament|r there. Every win after that doubles it, up to x1024.",
      "A cluster's win is multiplied by all its ornaments added together.",
      "In the base game the spots clear after every spin.",
    } },
    { "FREE SPINS", "ff8a20", {
      ("3 / 4 / 5 / 6 / 7 Winter Veil Bells anywhere start %d / %d / %d / %d / %d free spins."):format(F[3], F[4], F[5], F[6], F[7]),
      "Frosted spots and ornaments |cffffd060stay for the whole round|r.",
      "3 or more bells add spins.",
    } },
    { "BUY", "ffa040", {
      ("%d free spins for %dx your bet."):format(F[3], G.BuyCost("buy")),
      ("|cffffd060SUPER FREE SPINS|r: %d free spins for %dx your bet, with every spot already lit at x2."):format(F[3], G.BuyCost("super")),
    } },
    UI.RulesNumbers("25,000", "96.5%", "bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function litOrnaments(f)
  local n, top = 0, 0
  for c = 1, COLS do
    for r = 1, ROWS do
      local v = f.spots[c][r].v
      if v and v > 0 then n = n + 1 top = max(top, v) end
    end
  end
  return n, top
end

function UI:RefreshSmokywood(s)
  local f = self.smokywood
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  if fs then
    hd.mid:SetText("")
    hd.buy:Hide()
    hd.super:Hide()
    hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    local n, top = litOrnaments(f)
    hd.bonus.ornaments:SetText(n > 0 and ("|cffffd060%d ORNAMENTS|r  |cffffffffbest x%d|r"):format(n, top) or "|cff888888no ornaments yet|r")
    return
  end
  hd.mid:SetText("|cffffd060ORNAMENTS UP TO x1024|r  |cffaaaaaa25000x max|r")
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("smokywood", s.maxBet, s.cap)
  hd.buy:SetEnabled(ok and s.balance >= G.BuyCost("buy") * bet and true or false)
  hd.buy:SetShown(not s or s.role == "player")
  hd.super:SetEnabled(ok and s.balance >= G.BuyCost("super") * bet and true or false)
  hd.super:SetShown(not s or s.role == "player")
end

function UI:AskBuySmokywood(mode)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  if mode == "super" then
    StaticPopup_Show("GALLYWIXKETTLES_BUY_SMOKYWOOD_SUPER", ns.Money(G.BuyCost("super") * self:CurrentBet()))
  else
    StaticPopup_Show("GALLYWIXKETTLES_BUY_SMOKYWOOD", ns.Money(G.BuyCost("buy") * self:CurrentBet()))
  end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_SMOKYWOOD_SUPER"] = {
  text = "Buy the Super Free Spins for %s?\n\n10 free spins, every spot starts lit at x2 and the ornaments stay all round.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true, "super") end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

StaticPopupDialogs["GALLYWIXKETTLES_BUY_SMOKYWOOD"] = {
  text = "Buy the Greatfather's Free Spins for %s?\n\n10 free spins; the ornaments stay all round.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true, "buy") end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function clearSpots(f)
  for c = 1, COLS do for r = 1, ROWS do setSpot(f.spots[c][r], nil) end end
end

-- The grid empties while the spin is out: every sweet drops away.
function UI:SmokywoodStartReels()
  local f = self.smokywood
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  if not f.fs then clearSpots(f) end
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  -- the reels spin: every column scrolls until its result lands
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function() if random() < 0.04 then return BELL end return randomSym() end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:SmokywoodAbort()
  local f = self.smokywood
  if not f then return end
  f.spinning = false
  f.big:Hide()
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
end

function UI:SmokywoodFrame(dt)
  local f = self.smokywood
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  local fl = 0.5 + 0.25 * sin(t * 7)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then cell.fire:SetAlpha(fl) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
      local sp = f.spots[c][r]
      if sp.flame:IsShown() then sp.flame:SetAlpha(0.5 + 0.2 * sin(t * 11 + c * 1.7 + r) + 0.1 * sin(t * 29 + r)) end
    end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  f.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(clusters, bet)
  local parts = {}
  local list = {}
  for i = 1, #clusters do list[i] = clusters[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  for i = 1, min(2, #list) do
    local cl = list[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(cl.n, G.Symbols[cl.sym].name, cl.mult > 0 and (" |cffffd060x" .. cl.mult .. "|r") or "",
      compact(G.Payout(cl.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

local lastLaugh = 0
local function laugh()
  local now = GetTime()
  if now - lastLaugh > 3 then
    lastLaugh = now
    FX.Voice("smokywood", "jingle")
  end
end

function UI:PlaySmokywood(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.smokywood

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.fs = nil
  f.big:Hide()
  self.tierBase = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:SmokywoodStartReels() end
  clearSpots(f)

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid
  local inFs = false
  local function cell(c, r) return f.cells[c][r] end

  local function clearMarks()
    for c = 1, COLS do
      for r = 1, ROWS do
        local ce = cell(c, r)
        ce.glow:Hide()
        ce.dim:Hide()
      end
    end
  end

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function markBells()
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == BELL then
          local ce = cell(c, r)
          ce.glow:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 12, 50, ORANGE[1], ORANGE[2], ORANGE[3])
          FX.Shockwave(x, y, 90, ORANGE[1], ORANGE[2], ORANGE[3])
        end
      end
    end
  end

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid = st.grid
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local bells = 0
    local function dropCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r])
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local landed = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 8
        FX.Tween(0.3 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          landed = landed + 1
          if landed < ROWS then return end
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(cell(c, ROWS))
          local here = 0
          for rr = 1, ROWS do
            if grid[c][rr] == BELL then
              here = here + 1
              local cc = cell(c, rr)
              local x, y = FX.Pos(cc)
              FX.Sparkles(x, y, 10, 50, ORANGE[1], ORANGE[2], ORANGE[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            end
          end
          if here > 0 then
            bells = bells + here
            FX.Sound("scatter" .. min(3, bells))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif bells == 2 then
            -- anticipation: one more bell starts (or adds) free spins
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText("|cffff9a30Sleigh bells in the snow... one more Winter Veil Bell!|r")
            W(0.9, function() dropCol(nc) end)
          else
            W(0.06, function() dropCol(c + 1) end)
          end
        end, Ease.outBack)
      end
    end
    W(first, function() dropCol(1) end)
  end

  ---------------------------------------------------------------- tumbles
  local function tumble(st, after)
    local list = {}
    local multed = {}
    for k = 1, #st.clusters do if st.clusters[k].mult > 0 then multed[#multed + 1] = st.clusters[k] end end
    list[#list + 1] = function(go)
      local hit = {}
      for k = 1, #st.clusters do
        for _, p in ipairs(st.clusters[k].cells) do hit[p[1] * 10 + p[2]] = true end
      end
      for c = 1, COLS do
        for r = 1, ROWS do
          local ce = cell(c, r)
          if hit[c * 10 + r] then
            ce.glow:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.18, 1, 0.3)
          else
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.clusters, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      self.lightMode = "win"
      if #multed == 0 then addRunning(st.win, 0.5) end
      W(st.win >= 5 and 0.9 or 0.65, go)
    end
    if #multed > 0 then
      -- the ornaments under a cluster add up and multiply it
      list[#list + 1] = function(go)
        local big = f.big
        local best = multed[1]
        for k = 2, #multed do if multed[k].mult > best.mult then best = multed[k] end end
        local sum = 0
        big.text:SetText("")
        big:SetAlpha(0)
        big:Show()
        FX.Fade(big, 0, 1, 0.15)
        local k = 0
        for _, p in ipairs(best.cells) do
          local sp = f.spots[p[1]][p[2]]
          if sp.v and sp.v > 0 then
            k = k + 1
            local v = sp.v
            W((k - 1) * 0.12, function()
              FX.Pop(sp.top, 1.5, 1, 0.3)
              self:FlyCoin(sp, big, 0, function()
                sum = sum + v
                big.text:SetText(colorText(ornamentColor(sum), "x" .. sum))
                FX.Pop(big, 1.3, 1, 0.25)
                FX.Sound("ornament")
              end, ornamentColor(v))
            end)
          end
        end
        W(min(k, 12) * 0.12 + 0.6, function()
          local x, y = FX.Pos(big)
          FX.Shockwave(x, y, 200, ORANGE[1], ORANGE[2], ORANGE[3])
          FX.Sound("collect")
          if st.win >= 10 then FX.CoinBurst(x, y, min(30, 6 + floor(st.win / 2)), st.win >= 50 and 1.3 or 1) end
          if best.mult >= 16 then laugh() FX.Shake(self.content, best.mult >= 64 and 6 or 4, 0.35) end
          addRunning(st.win, 0.8)
          W(0.9, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) go() end)
        end)
      end
    end
    list[#list + 1] = function(go)
      -- unwrapped: the sweets vanish, their spots frost or their ornaments light up
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        local x, y = FX.Pos(ce)
        FX.Sparkles(x, y, 3, 26, 1, 0.7, 0.35)
        ce.fade = FX.Tween(0.22, function(t) ce.holder:SetScale(1 + 0.3 * t) ce.holder:SetAlpha(1 - t) end)
      end
      clearMarks()
      FX.Sound("chomp")
      local lit = 0
      for _, ch in ipairs(st.spots) do
        local sp = f.spots[ch[1]][ch[2]]
        setSpot(sp, ch[3])
        if ch[3] > 0 then
          lit = lit + 1
          if lit <= 12 then FX.Pop(sp.top, 1.6, 1, 0.3, Ease.outElastic) end
          local x, y = FX.Pos(sp)
          local col = ornamentColor(ch[3])
          if lit <= 8 then FX.Sparkles(x, y, 6, 30, col[1], col[2], col[3]) end
          if ch[3] >= 32 then FX.Shockwave(x, y, 70, col[1], col[2], col[3]) end
        end
      end
      if lit > 0 then FX.Sound("ornament") end
      if inFs then self:RefreshSmokywood(S()) end
      W(0.35, go)
    end
    list[#list + 1] = function(go)
      local removed = {}
      for _, p in ipairs(st.removed) do removed[p[1] * 10 + p[2]] = true end
      local g2 = st.grid
      for c = 1, COLS do
        local src = {}
        for r = ROWS, 1, -1 do if not removed[c * 10 + r] then src[#src + 1] = r end end
        local d = ROWS
        for k = 1, #src do
          local ce = cell(c, d)
          setSym(ce, g2[c][d])
          local off = (d - src[k]) * STEP
          if off > 0 then
            FX.Tween(0.28 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.inQuad)
          else
            setOff(ce, 0)
          end
          d = d - 1
        end
        local nf = d
        for r = 1, nf do
          local ce = cell(c, r)
          setSym(ce, g2[c][r])
          local off = nf * STEP + 16
          FX.Tween(0.32 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid = g2
      FX.Sound("cascade")
      W(0.4, go)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.bells >= 3 then
      list[#list + 1] = function(go)
        markBells()
        FX.Sound("feature")
        FX.Shake(self.content, 4, 0.3)
        laugh()
        self.status:SetText(("|cffff9a30%d WINTER VEIL BELLS!|r"):format(st.bells))
        W(1.4, function() clearMarks() go() end)
      end
    end
    if (st.add or 0) > 0 then
      list[#list + 1] = function(go)
        f.fs.left = st.left
        FX.Sound("freespins")
        FX.Voice("smokywood", "feature")
        FX.Shake(self.content, 5, 0.35)
        self:ShowOverlay(("+%d FREE SPINS"):format(st.add), "", ORANGE, "the ornaments keep shining")
        self:RefreshSmokywood(S())
        W(2.0, function() self:HideOverlay() W(0.2, go) end)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    inFs = true
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    clearSpots(f)
    if st.super then
      -- Super Free Spins: every spot starts lit at x2
      for c = 1, COLS do for r = 1, ROWS do setSpot(f.spots[c][r], 2) end end
      FX.Sound("ornament")
    end
    f.fs = { n = 0, left = st.spins }
    self:Tint(1.1, 0.75, 0.6, ORANGE)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("smokywood", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    self:ShowOverlay("FREE SPINS", ("|cffffffff%d SPINS|r"):format(st.spins), ORANGE, st.super and "every spot starts lit at x2 - and they stay all round" or "frosted spots and ornaments stay all round")
    self:RefreshSmokywood(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshSmokywood(S())
    self:SmokywoodStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("smokywood", "bigwin") end)
    local n, top = litOrnaments(f)
    self:ShowOverlay("FREE SPINS WIN", "", ORANGE, ("%d free spins - %d ornaments, best x%d"):format(st.spins, n, top))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        inFs = false
        clearSpots(f)
        self:Tint(1, 1, 1, nil)
        self:RefreshSmokywood(S())
        nextStep()
      end)
    end)
  end

  ---------------------------------------------------------------- dispatcher
  nextStep = function()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st then return end
    local t = st.type
    if t == "drop" then
      drop(st, nextStep)
    elseif t == "tumble" then
      tumble(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      self.status:SetText(res.mode == "super" and "|cffffd100Super Free Spins bought|r" or "|cffffd100Free Spins bought|r")
      W(0.6, nextStep)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 25,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
