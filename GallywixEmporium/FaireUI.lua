-- Silas Darkmoon's Faire Sweets: the 6x5 scatter-pays grid, drops and tumbles,
-- Darkmoon Fireworks (multipliers that stay through the tumbles), the free spins,
-- ante bet, feature buys, paytable and playback. It sits in the shared cabinet
-- built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.FaireEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 50, 4
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local SCAT, BOMB = G.SCAT, G.BOMB

local PINK = { 1, 0.4, 0.85 }
local GOLD = { 1, 0.82, 0.3 }
local SKY = { 0.55, 0.85, 1 }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function bombColor(v)
  if v >= 250 then return { 1, 0.3, 1 } elseif v >= 50 then return { 1, 0.35, 0.25 } elseif v >= 10 then return { 1, 0.6, 0.15 } end
  return { 0.5, 0.9, 1 }
end

---------------------------------------------------------------------------
-- Cells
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
  f.fire:SetSize(FC + 14, FC + 14)
  f.fire:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.value = text(h, MORPH, 15, "THICKOUTLINE")
  f.value:SetPoint("BOTTOM", 0, 1)
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym, val)
  -- a pop-out fade still running (turbo) must not hide the new symbol
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.value:SetText("")
  cell.sym, cell.val = sym, val
  if sym == SCAT then
    cell.icon:SetTexture(FX.Icon(G.Symbols[SCAT].icons))
    cell.fire:SetVertexColor(PINK[1], PINK[2], PINK[3])
    cell.fire:Show()
  elseif sym == BOMB then
    cell.icon:SetTexture(FX.Icon(G.Symbols[BOMB].icons))
    local col = bombColor(val or 2)
    cell.fire:SetVertexColor(col[1], col[2], col[3])
    cell.fire:Show()
    cell.value:SetText(colorText(col, (val or 2) .. "x"))
  elseif sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  else
    cell.icon:SetTexture(nil)
  end
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, G.NPAY do total = total + w[i] end
  local x = random() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  return G.NPAY
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:FaireMode()
  return ns.db and ns.db.faireAnte and "ante" or "base"
end

function UI:BuildFaire(parent)
  local f = { cells = {}, colGlow = {} }
  self.faire = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: ante bet / buys, or the free spins
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.85, 0.4, 0.85)
  hd.ante = skinButton(hd, "ANTE", 66, 20, function()
    if UI.playing or UI.awaiting then return end
    ns.db.faireAnte = not ns.db.faireAnte
    FX.Sound("click")
    UI:Refresh()
  end, { 0.4, 0.12, 0.45 })
  hd.ante:SetPoint("LEFT", 4, 0)
  hd.ante:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Ante Bet", PINK[1], PINK[2], PINK[3])
    GameTooltip:AddLine("Each spin costs 1.25x your bet and Darkmoon Balloons land twice as often.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.ante:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", hd.ante, "RIGHT", 6, 0)
  hd.mid:SetPoint("RIGHT", -170, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.buys = {}
  local function buyButton(mode, label, w, tip)
    local b = skinButton(hd, label, w, 20, function() UI:AskBuyFaire(mode) end, { 0.45, 0.12, 0.4 })
    b:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.MODES[mode].name, PINK[1], PINK[2], PINK[3])
      GameTooltip:AddLine(tip, 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost(mode), ns.Money(G.BuyCost(mode) * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[mode] = b
    return b
  end
  buyButton("super", ("SUPER %dx"):format(G.BuyCost("super")), 88,
    ("%d free spins where every Darkmoon Firework is at least 20x."):format(G.FREE_SPINS)):SetPoint("RIGHT", -4, 0)
  buyButton("buy", ("BUY %dx"):format(G.BuyCost("buy")), 74,
    ("%d free spins with Darkmoon Fireworks from 2x to 1,000x."):format(G.FREE_SPINS)):SetPoint("RIGHT", hd.buys.super, "LEFT", -4, 0)
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", -10, 0)
  bi.best = text(bi, MORPH, 12, "OUTLINE")
  bi.best:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the grid window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.06, 0.01, 0.09, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(PINK[1], PINK[2], PINK[3])
  glow:SetAlpha(0.5)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.7, 0.9)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do
      local plate = tex(grid, "BACKGROUND", "tile_faire")
      plate:SetSize(FC, FC)
      plate:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
      plate:SetAlpha(0.35)
      f.cells[c][r] = newCell(grid, c, r)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(PINK[1], PINK[2], PINK[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.4)
  -- the fireworks add up here
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(220, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(280, 130)
  big.glow:SetVertexColor(PINK[1], PINK[2], PINK[3])
  big.text = text(big, MORPH, 34, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildFairePaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildFairePaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_faire")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff80e0FAIRE SWEETS PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.1, 0.35 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 8, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080HOW MANY ANYWHERE ON THE GRID:|r|cffaaaaaa    8-9              10-11              12+|r")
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
    for k = 1, 3 do
      local v = text(row, LEDF, 11, "OUTLINE")
      v:SetPoint("RIGHT", -(3 - k) * 72, 0)
      v:SetWidth(70)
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
  self.faire.paytable = p
end

function UI:ToggleFairePaytable()
  local p = self.faire.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    row.cols[1]:SetText(compact(G.PayFor(row.sym, 8) * bet))
    row.cols[2]:SetText(compact(G.PayFor(row.sym, 10) * bet))
    row.cols[3]:SetText(compact(G.PayFor(row.sym, 12) * bet))
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ff80e0", {
      "Pay anywhere: 8 or more of the same sweet anywhere on the 6x5 grid pay.",
      "Every win |cffff80e0TUMBLES|r: the sweets vanish, the rest drop and new ones fall in, until no win is left.",
    } },
    { "DARKMOON BALLOONS", "ff80e0", {
      ("4 / 5 / 6 anywhere pay %s / %s / %s and start |cffffffff%d FREE SPINS|r."):format(compact(3 * bet), compact(5 * bet), compact(100 * bet), G.FREE_SPINS),
      ("3 or more in the free spins add %d more."):format(G.RETRIGGER),
    } },
    { "DARKMOON FIREWORKS", "ffd060", {
      "Land only in the free spins, worth 2x to 1,000x.",
      "They stay through the tumbles. When the tumbles end with a win, every firework on the screen is added up and multiplies it.",
    } },
    { "ANTE AND BUYS", "ff80e0", {
      "|cffff80e0ANTE|r: spins cost 1.25x your bet and balloons land twice as often.",
      ("|cffff80e0BUY|r %dx: the free spins. |cffff80e0SUPER|r %dx: the free spins with every firework at least 20x."):format(G.BuyCost("buy"), G.BuyCost("super")),
    } },
    UI.RulesNumbers("25,000", "96.5%", "however you play"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshFaire(s)
  local f = self.faire
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  hd.ante:SetShown(fs == nil)
  if fs then
    hd.mid:SetText("")
    for _, b in pairs(hd.buys) do b:Hide() end
    hd.bonus.name:SetText(colorText(PINK, fs.super and "SUPER FREE SPINS" or "FREE SPINS"))
    hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    hd.bonus.best:SetText(fs.best > 0 and ("|cffffd060best x%d|r"):format(fs.best) or "")
    return
  end
  local ante = ns.db and ns.db.faireAnte
  hd.ante.text:SetText(ante and "ANTE ON" or "ANTE")
  hd.ante:SetLit(ante and true or false)
  hd.ante:SetEnabled(not busy)
  hd.mid:SetText(ante and "|cffff80e0x2 BALLOONS|r |cffaaaaaa1.25x|r" or "|cffffd060FIREWORKS UP TO 1000x|r")
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("faire", s.maxBet, s.cap)
  for mode, b in pairs(hd.buys) do
    b:SetEnabled(ok and s.balance >= G.BuyCost(mode) * bet and true or false)
    b:SetShown(not s or s.role == "player")
  end
end

function UI:AskBuyFaire(mode)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_FAIRE", (G.MODES[mode].name:gsub("^Buy ", "")), ns.Money(G.BuyCost(mode) * self:CurrentBet()))
  if d then d.data = mode end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_FAIRE"] = {
  text = "Buy Silas Darkmoon's %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(dialog, mode) UI:OnSpinClicked(false, true, mode or dialog.data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The grid spins while the spin is out.
function UI:FaireStartReels()
  local f = self.faire
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function() if random() < 0.04 then return SCAT end return randomSym() end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:FaireAbort()
  local f = self.faire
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

function UI:FaireFrame(dt)
  local f = self.faire
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then cell.fire:SetAlpha(0.5 + 0.25 * sin(t * 7 + c + r)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  f.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local parts, list = {}, {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  for i = 1, min(2, #list) do
    local w = list[i]
    parts[#parts + 1] = ("%d x %s - %s"):format(w.n, G.Symbols[w.sym].name, compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayFaire(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.faire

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
  local M = G.MODES[res.mode or "base"] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:FaireStartReels() end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid, vals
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

  local function markScatters()
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == SCAT then
          local ce = cell(c, r)
          ce.glow:SetVertexColor(PINK[1], PINK[2], PINK[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 12, 50, PINK[1], PINK[2], PINK[3])
          FX.Shockwave(x, y, 90, PINK[1], PINK[2], PINK[3])
        end
      end
    end
    FX.Shake(self.content, 3, 0.25)
  end

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid, vals = st.grid, st.vals
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local scats = 0
    local need = inFs and 3 or 4
    local function dropCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r], vals[c][r])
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
          local here, boom = 0, false
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            if grid[c][rr] == SCAT then
              here = here + 1
              FX.Sparkles(x, y, 10, 50, PINK[1], PINK[2], PINK[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            elseif grid[c][rr] == BOMB then
              boom = true
              local col = bombColor(vals[c][rr])
              FX.Shockwave(x, y, 70, col[1], col[2], col[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35, Ease.outElastic)
            end
          end
          if boom then FX.Voice("faire", "whistle") end
          if here > 0 then
            scats = scats + here
            FX.Sound("scatter" .. min(3, scats))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif scats == need - 1 then
            -- anticipation: one more balloon starts (or adds) free spins
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText("|cffff80e0The crowd holds its breath... one more Darkmoon Balloon!|r")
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
    list[#list + 1] = function(go)
      local hit = {}
      for k = 1, #st.wins do
        for _, p in ipairs(st.wins[k].cells) do hit[p[1] * 10 + p[2]] = true end
      end
      for c = 1, COLS do
        for r = 1, ROWS do
          local ce = cell(c, r)
          if hit[c * 10 + r] then
            ce.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.18, 1, 0.3)
          elseif grid[c][r] ~= BOMB then
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.wins, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      self.lightMode = "win"
      addRunning(st.win, 0.5)
      W(st.win >= 5 and 0.9 or 0.65, go)
    end
    list[#list + 1] = function(go)
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        local x, y = FX.Pos(ce)
        FX.Sparkles(x, y, 3, 30, PINK[1], PINK[2], PINK[3])
        ce.fade = FX.Tween(0.22, function(t) ce.holder:SetScale(1 + 0.3 * t) ce.holder:SetAlpha(1 - t) end)
      end
      clearMarks()
      FX.Sound("chomp")
      W(0.3, go)
    end
    list[#list + 1] = function(go)
      local removed = {}
      for _, p in ipairs(st.removed) do removed[p[1] * 10 + p[2]] = true end
      local g2, v2 = st.grid, st.vals
      for c = 1, COLS do
        local src = {}
        for r = ROWS, 1, -1 do if not removed[c * 10 + r] then src[#src + 1] = r end end
        local d = ROWS
        for k = 1, #src do
          local ce = cell(c, d)
          setSym(ce, g2[c][d], v2[c][d])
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
          setSym(ce, g2[c][r], v2[c][r])
          local off = nf * STEP + 16
          FX.Tween(0.32 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid, vals = g2, v2
      FX.Sound("cascade")
      W(0.4, go)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- fireworks
  local function bombs(st, after)
    local big = f.big
    local sum = 0
    big.text:SetText("")
    big:SetAlpha(0)
    big:Show()
    FX.Fade(big, 0, 1, 0.15)
    self.status:SetText("|cffffd060DARKMOON FIREWORKS!|r")
    for k, b in ipairs(st.bombs) do
      local ce = cell(b[1], b[2])
      W((k - 1) * 0.18, function()
        FX.Pop(ce.holder, 1.6, 1, 0.3, Ease.outElastic)
        local x, y = FX.Pos(ce)
        local col = bombColor(b[3])
        FX.Shockwave(x, y, 110, col[1], col[2], col[3])
        FX.Sparkles(x, y, 16, 80, col[1], col[2], col[3])
        FX.Voice("faire", "boom")
        self:FlyCoin(ce, big, 0, function()
          sum = sum + b[3]
          big.text:SetText(colorText(bombColor(sum), sum .. "x"))
          FX.Pop(big, 1.3, 1, 0.25)
          FX.Sound("candle")
        end, col)
      end)
    end
    W(min(#st.bombs, 12) * 0.18 + 0.7, function()
      local x, y = FX.Pos(big)
      FX.Shockwave(x, y, 220, PINK[1], PINK[2], PINK[3])
      FX.Shake(self.content, st.mult >= 50 and 8 or 4, 0.4)
      FX.Sound("collect")
      if st.win >= 10 then FX.CoinBurst(x, y, min(36, 8 + floor(st.win / 3)), st.win >= 100 and 1.4 or 1) end
      if st.mult >= 50 then FX.Voice("faire", "feature") end
      self.status:SetText(("|cffffd060%s x %d = %s|r"):format(compact(G.Payout(st.before, bet)), st.mult, compact(G.Payout(st.win, bet))))
      addRunning(st.win - st.before, 0.9)
      if f.fs and st.mult > f.fs.best then f.fs.best = st.mult self:RefreshFaire(S()) end
      W(1.1, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) after() end)
    end)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if (st.scatPay or 0) > 0 then
      list[#list + 1] = function(go)
        markScatters()
        FX.Sound("feature")
        self.status:SetText(("|cffff80e0%d DARKMOON BALLOONS|r pay %s"):format(st.scats, compact(G.Payout(st.scatPay, bet))))
        addRunning(st.scatPay, 0.6)
        FX.Voice("faire", "feature")
        W(1.4, function() clearMarks() go() end)
      end
    end
    if (st.add or 0) > 0 then
      list[#list + 1] = function(go)
        markScatters()
        f.fs.left = st.left
        FX.Sound("freespins")
        FX.Voice("faire", "feature")
        self:ShowOverlay(("+%d FREE SPINS"):format(st.add), "", PINK, ("%d Darkmoon Balloons"):format(st.scats))
        self:RefreshFaire(S())
        W(2.0, function() self:HideOverlay() clearMarks() W(0.2, go) end)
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
    f.fs = { n = 0, left = st.spins, best = 0, super = st.super }
    self:Tint(1.1, 0.75, 1.1, PINK)
    FX.Sound("calliope")
    W(0.3, function() FX.Voice("faire", "feature") end)
    W(0.6, function() FX.Voice("faire", "boom") end)
    FX.Shake(self.content, 6, 0.4)
    self:ShowOverlay(st.super and "SUPER FREE SPINS" or "FREE SPINS", ("|cffffffff%d SPINS|r"):format(st.spins), PINK,
      st.super and "every firework at least 20x" or "Darkmoon Fireworks up to 1000x")
    self:RefreshFaire(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshFaire(S())
    self:FaireStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("faire", "bigwin") end)
    self:ShowOverlay("FREE SPINS WIN", "", PINK, ("%d free spins%s"):format(st.spins, f.fs.best > 0 and (" - best fireworks x" .. f.fs.best) or ""))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        inFs = false
        self:Tint(1, 1, 1, nil)
        self:RefreshFaire(S())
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
    elseif t == "bombs" then
      bombs(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      self.status:SetText("|cffffd100Free Spins bought|r")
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
