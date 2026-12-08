-- Ragnaros's Firelands 1000: the 6x5 pay-anywhere grid, drops and tumbles, Molten Orbs
-- flying into the multiplier, the free spins with their total multiplier, Double
-- Chance, the feature buy, paytable and playback. It sits in the shared cabinet
-- built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.FirelandsEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 60, 6
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local SIGIL, ORB = G.SIGIL, G.ORB

local SKY = { 1, 0.6, 0.25 }
local STORM = { 1, 0.32, 0.12 }
local GOLD = { 1, 0.82, 0.25 }
local BOLT = { 1, 0.9, 0.6 }

local MODE_BTN = {
  base = { label = "SPIN", color = SKY, tip = "Normal spins: 1x your bet." },
  ante = { label = "DOUBLE", color = STORM, tip = "Double Chance: 1.25x your bet per spin. Eyes of Sulfuras land more often, so the free spins come about twice as often." },
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function xfmt(x) return (x == floor(x)) and ("%dx"):format(x) or ("%gx"):format(x) end

-- Orb colours by value: ember orange, molten red, gold
local function orbColor(x)
  if x >= 100 then return GOLD elseif x >= 20 then return STORM end
  return { 1, 0.7, 0.3 }
end

function UI:FirelandsMode()
  local m = ns.db and ns.db.firelandsMode
  if m and G.MODES[m] and not G.MODES[m].buy then return m end
  return "base"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 22, FC + 22)
  f.glow:Hide()
  f.plate = tex(h, "BORDER", "tile_firelands")
  f.plate:SetAllPoints()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 6, -6)
  f.icon:SetPoint("BOTTOMRIGHT", -6, 6)
  f.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.fire:SetPoint("CENTER")
  f.fire:SetSize(FC + 16, FC + 16)
  f.fire:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.value = text(h, MORPH, 15, "THICKOUTLINE")
  f.value:SetPoint("CENTER", 0, -1)
  f.label = text(h, FRIZ, 8, "OUTLINE")
  f.label:SetPoint("BOTTOM", 0, 3)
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
  cell.plate:SetVertexColor(1, 1, 1)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.value:SetText("")
  cell.label:SetText("")
  cell.sym, cell.val = sym, val
  if sym == ORB then
    local col = orbColor(val or 2)
    cell.icon:SetTexture(FX.Tex("orb"))
    cell.icon:SetTexCoord(0, 1, 0, 1)
    cell.icon:SetVertexColor(col[1] * 0.4 + 0.6, col[2] * 0.4 + 0.6, col[3] * 0.4 + 0.6)
    cell.plate:SetVertexColor(1, 0.75, 0.6)
    cell.fire:SetVertexColor(col[1], col[2], col[3])
    cell.fire:Show()
    cell.value:SetText(colorText({ 1, 1, 1 }, "x" .. (val or 2)))
  elseif sym == SIGIL then
    cell.icon:SetTexture(FX.Icon(G.Symbols[SIGIL].icons))
    cell.plate:SetVertexColor(1, 0.8, 0.55)
    cell.fire:SetVertexColor(BOLT[1], BOLT[2], BOLT[3])
    cell.fire:Show()
    cell.label:SetText("|cffffd8a0SIGIL|r")
  elseif sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym <= 4 then cell.plate:SetVertexColor(1, 0.95, 0.8) end
  else
    cell.icon:SetTexture(nil)
  end
end

local function randomSym(fs)
  local T = G.Tune
  local w = fs and T.fsw or T.w
  local total = 0
  for i = 1, 9 do total = total + w[i] end
  local x = random() * total
  for i = 1, 9 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 9
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildFirelands(parent)
  local f = { cells = {}, colGlow = {} }
  self.firelands = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode / cost / buy, or the free spins and total multiplier
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.75, 0.3, 0.1)
  hd.modes = {}
  local x = 4
  for _, key in ipairs({ "base", "ante" }) do
    local M = MODE_BTN[key]
    local btn = skinButton(hd, M.label, 58, 20, function() UI:SetFirelandsMode(key) end, { 0.45, 0.12, 0.03 })
    btn:SetPoint("LEFT", x, 0)
    btn:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.MODES[key].name .. " - " .. xfmt(G.MODES[key].cost) .. " bet per spin", M.color[1], M.color[2], M.color[3])
      GameTooltip:AddLine(M.tip, 1, 1, 1, true)
      GameTooltip:AddLine(("Now: %s per spin."):format(ns.Money(ns.SpinCost("firelands", UI:CurrentBet(), false, key))), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.modes[key] = btn
    x = x + 60
  end
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("LEFT", 128, 0)
  hd.mid:SetPoint("RIGHT", -96, 0)
  hd.buy = skinButton(hd, ("BUY %dx"):format(G.BuyCost("buy")), 86, 20, function() UI:AskBuyFirelands() end, { 0.45, 0.32, 0.08 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Free Spins", GOLD[1], GOLD[2], GOLD[3])
    GameTooltip:AddLine(("%d free spins with a total multiplier that only grows."):format(G.FREE_SPINS), 1, 1, 1, true)
    GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost("buy"), ns.Money(G.BuyCost("buy") * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- free spins info
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.name:SetText(colorText(SKY, "FREE SPINS"))
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", -20, 0)
  local mf = CreateFrame("Frame", nil, bi)
  mf:SetSize(110, 22)
  mf:SetPoint("RIGHT", -6, 0)
  mf.glow = tex(mf, "BACKGROUND", "glow", "ADD")
  mf.glow:SetPoint("CENTER")
  mf.glow:SetSize(150, 44)
  mf.glow:SetVertexColor(STORM[1], STORM[2], STORM[3])
  mf.cap = text(mf, FRIZ, 7, "OUTLINE")
  mf.cap:SetPoint("LEFT", 0, 0)
  mf.cap:SetText("|cffffc0a0TOTAL|r")
  mf.value = text(mf, MORPH, 16, "THICKOUTLINE")
  mf.value:SetPoint("RIGHT", -2, 0)
  bi.mult = mf
  hd.bonus = bi
  f.header = hd

  -- the grid window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.02, 0.02, 0.08, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(SKY[1], SKY[2], SKY[3])
  glow:SetAlpha(0.5)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.75, 0.85, 1)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  local sky = tex(grid, "BACKGROUND", "reelbg")
  sky:SetAllPoints()
  sky:SetVertexColor(0.55, 0.18, 0.08)
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do f.cells[c][r] = newCell(grid, c, r) end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(BOLT[1], BOLT[2], BOLT[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.5)
  -- a lightning flash over the whole grid
  local flash = tex(glass, "OVERLAY", nil, "ADD", 2)
  flash:SetColorTexture(0.7, 0.8, 1, 1)
  flash:SetAllPoints()
  flash:SetAlpha(0)
  f.flash = flash
  -- the big multiplier that the orbs fly into
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(220, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 140)
  big.glow:SetVertexColor(STORM[1], STORM[2], STORM[3])
  big.text = text(big, MORPH, 40, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildFirelandsPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildFirelandsPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_firelands")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffc080FIRELANDS 1000 PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.45, 0.12, 0.03 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 9, "OUTLINE")
  head:SetPoint("TOPRIGHT", -40, -56)
  head:SetText("|cffe0c080HOW MANY ANYWHERE ON THE GRID:|r|cffaaaaaa   8-9            10-11            12+|r")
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
      v:SetPoint("RIGHT", -(3 - k) * 78 - 16, 0)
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
  self.firelands.paytable = p
end

function UI:ToggleFirelandsPaytable()
  local p = self.firelands.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays shown for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 3 do row.cols[k]:SetText(compact(pay[k] * G.Tune.payScale * bet)) end
  end
  local sp = G.SIGIL_PAYS
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffc080", {
      "Pay anywhere: 8 or more of a symbol anywhere on the 6x5 grid pay.",
      "Every win |cffffc080TUMBLES|r: the winning symbols burn away and new ones fall in, until no win is left.",
    } },
    { "MOLTEN ORBS", "ff8040", {
      "Worth x2 to x1,000. They can land on any spin and stay through the tumbles.",
      "When the tumbles end with a win, every orb on the grid adds up and multiplies it.",
    } },
    { "FREE SPINS", "ffd8a0", {
      ("4 / 5 / 6 Eyes of Sulfuras anywhere pay %s / %s / %s and start %d free spins."):format(compact(sp[4] * bet), compact(sp[5] * bet), compact(sp[6] * bet), G.FREE_SPINS),
      "A |cffff8040TOTAL MULTIPLIER|r builds up: every orb in a winning spin adds its value to the total, and the total multiplies that spin's win.",
      ("3 or more Eyes add %d more spins."):format(G.RETRIGGER),
    } },
    { "DOUBLE CHANCE AND BUY", "ffc080", {
      "|cffff8040DOUBLE CHANCE|r (above the grid): 1.25x your bet per spin, for about twice the chance of free spins.",
      ("BUY: %d free spins for %dx your bet."):format(G.FREE_SPINS, G.BuyCost("buy")),
    } },
    UI.RulesNumbers("15,000", "96.5%", "with or without Double Chance, bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:SetFirelandsMode(mode)
  if self.playing or self.awaiting then return end
  if self.auto > 0 then return end
  ns.db.firelandsMode = mode
  FX.Sound("click")
  self:Refresh()
end

function UI:RefreshFirelands(s)
  local f = self.firelands
  if not f then return end
  local hd = f.header
  local mode = self:FirelandsMode()
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  for key, btn in pairs(hd.modes) do
    btn.litColor = MODE_BTN[key].color
    btn:SetLit(key == mode)
    btn:SetEnabled(not busy and self.auto == 0 or key == mode)
  end
  local fs = f.fs
  for _, btn in pairs(hd.modes) do btn:SetShown(not fs) end
  hd.bonus:SetShown(fs ~= nil)
  if fs then
    hd.mid:SetText("")
    hd.buy:Hide()
    hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    hd.bonus.mult.value:SetText(fs.mult > 0 and colorText(orbColor(fs.mult), "x" .. fs.mult) or "|cff888888x0|r")
    return
  end
  hd.mid:SetText(mode == "base" and "|cffaaaaaa15000x max|r"
    or (colorText(MODE_BTN[mode].color, xfmt(G.BuyCost(mode))) .. " |cffffffff" .. ns.Money(ns.SpinCost("firelands", bet, false, mode)) .. "|r"))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("firelands", s.maxBet, s.cap)
  hd.buy:SetEnabled(ok and s.balance >= G.BuyCost("buy") * bet and true or false)
  hd.buy:SetShown(not s or s.role == "player")
end

function UI:AskBuyFirelands()
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  StaticPopup_Show("GALLYWIXKETTLES_BUY_FIRELANDS", ns.Money(G.BuyCost("buy") * self:CurrentBet()))
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_FIRELANDS"] = {
  text = "Buy Ragnaros's Free Spins for %s?\n\n15 free spins with a total multiplier.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true, "buy") end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- The grid empties while the spin is out: every symbol is blown away upward.
function UI:FirelandsStartReels()
  local f = self.firelands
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
  -- the reels spin: every column scrolls until its result lands
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function() if random() < 0.04 then return SIGIL end return randomSym(f.fs ~= nil) end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("lava")
end

function UI:FirelandsAbort()
  local f = self.firelands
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

function UI:FirelandsFrame(dt)
  local f = self.firelands
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  local fl = 0.5 + 0.25 * sin(t * 7)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then cell.fire:SetAlpha(fl + 0.15 * sin(t * 23 + c * 3 + r)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
  end
  if f.spinning then
    -- embers and heat shimmer rise through the empty grid
    f.windAcc = (f.windAcc or 0) + dt * 16
    while f.windAcc >= 1 do
      f.windAcc = f.windAcc - 1
      local x0, y0 = FX.Pos(f.grid)
      FX.Emit({ tex = "spark", blend = "ADD", x = x0 + (random() - 0.5) * GW, y = y0 - GH / 2, vx = (random() - 0.5) * 40,
        vy = 260 + random() * 180, life = 1.1, size = 10 + random() * 14, a = 0.6, a2 = 0, r = 1, g = 0.45 + random() * 0.3, b = 0.1 })
    end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  local mf = f.header.bonus.mult
  if mf:IsShown() then mf.glow:SetAlpha(0.35 + 0.25 * sin(t * 4)) end
  f.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local parts = {}
  local list = {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  for i = 1, min(3, #list) do
    local w = list[i]
    parts[#parts + 1] = ("%d x %s - %s"):format(w.n, G.Symbols[w.sym].name, compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

local lastGust = 0
local function gust()
  local now = GetTime()
  if now - lastGust > 2.5 then
    lastGust = now
    FX.Voice("firelands", "lava")
  end
end

function UI:PlayFirelands(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.firelands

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
  local mode = res.mode or "base"
  local M = G.MODES[mode] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:FirelandsStartReels() end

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

  local function lightning(strength)
    FX.Fade(f.flash, 0.55 * (strength or 1), 0, 0.35)
  end

  local function markSigils()
    local k = 0
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == SIGIL then
          k = k + 1
          local ce = cell(c, r)
          ce.glow:SetVertexColor(BOLT[1], BOLT[2], BOLT[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 14, 60, BOLT[1], BOLT[2], BOLT[3])
          FX.Shockwave(x, y, 90, BOLT[1], BOLT[2], BOLT[3])
        end
      end
    end
    if k >= 3 then FX.Shake(self.content, 4, 0.3) end
    return k
  end

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid, vals = st.grid, st.vals
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local sigils = 0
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
        local from = GH + FC + (ROWS - r) * 10
        FX.Tween(0.32 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          landed = landed + 1
          if landed < ROWS then return end
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(cell(c, ROWS))
          local here, orbHere = 0, false
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            if grid[c][rr] == SIGIL then
              here = here + 1
              FX.Sparkles(x, y, 10, 50, BOLT[1], BOLT[2], BOLT[3])
              FX.Pop(cc.holder, 1.35, 1, 0.35)
            elseif grid[c][rr] == ORB then
              orbHere = true
              local col = orbColor(vals[c][rr])
              FX.Shockwave(x, y, 90, col[1], col[2], col[3])
              FX.Sparkles(x, y, 12, 60, col[1], col[2], col[3])
              FX.Pop(cc.holder, 1.5, 1, 0.45, Ease.outElastic)
            end
          end
          if orbHere then FX.Sound("orb_land") end
          if here > 0 then
            sigils = sigils + here
            FX.Sound("scatter" .. min(3, sigils))
          end
          local need = inFs and 3 or 4
          if c == COLS then
            f.spinning = false
            after()
          elseif sigils == need - 1 then
            -- anticipation: one more sigil starts (or adds) free spins
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(1.0, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText(inFs and "|cffffd8a0The lava stirs... one more Eye for more spins!|r"
              or "|cffffd8a0The lava stirs... one more Eye of Sulfuras!|r")
            W(1.0, function() dropCol(nc) end)
          else
            W(0.07, function() dropCol(c + 1) end)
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
            ce.glow:SetVertexColor(SKY[1], SKY[2], SKY[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.18, 1, 0.3)
          else
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.wins, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      self.lightMode = "win"
      addRunning(st.win, 0.5)
      if st.win >= 5 then gust() end
      W(st.win >= 5 and 1.0 or 0.7, go)
    end
    list[#list + 1] = function(go)
      -- the winning symbols burn away
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        local dx = (random() - 0.3) * 40
        ce.fade = FX.Tween(0.28, function(t)
          ce.holder:SetScale(1 - 0.4 * t)
          ce.holder:SetAlpha(1 - t)
          ce.holder:ClearAllPoints()
          ce.holder:SetPoint("CENTER", ce, "CENTER", dx * t, 18 * t)
        end)
        if random() < 0.35 then
          local x, y = FX.Pos(ce)
          FX.Emit({ tex = "wisp", blend = "ADD", x = x, y = y, vx = 120 + random() * 80, vy = (random() - 0.5) * 40,
            life = 0.7, size = 22 + random() * 10, a = 0.5, a2 = 0, r = 0.8, g = 0.9, b = 1 })
        end
      end
      clearMarks()
      FX.Sound("tumble")
      W(0.32, go)
    end
    list[#list + 1] = function(go)
      -- the rest drop, new symbols fall in from above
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
            FX.Tween(0.3 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.inQuad)
          else
            setOff(ce, 0)
          end
          d = d - 1
        end
        local nf = d
        for r = 1, nf do
          local ce = cell(c, r)
          setSym(ce, g2[c][r], v2[c][r])
          local off = nf * STEP + 20
          FX.Tween(0.34 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid, vals = g2, v2
      FX.Sound("cascade")
      W(0.42, function()
        -- a new orb from the tumble crackles as it lands
        for c = 1, COLS do
          for r = 1, ROWS do
            if grid[c][r] == ORB and not removed[c * 10 + r] then
              local ce = cell(c, r)
              if ce.val and r <= ROWS then FX.Pop(ce.holder, 1.1, 1, 0.2) end
            end
          end
        end
        go()
      end)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the orbs strike
  local function orbs(st, after)
    local big = f.big
    local list = {}
    list[#list + 1] = function(go)
      big.text:SetText(inFs and colorText(STORM, "x" .. (st.mult - st.sum)) or "")
      big:SetAlpha(0)
      big:Show()
      FX.Fade(big, 0, 1, 0.2)
      self.status:SetText("|cffff8040THE MOLTEN ORBS STRIKE!|r")
      local sum = inFs and (st.mult - st.sum) or 0
      for k, o in ipairs(st.orbs) do
        W((k - 1) * 0.35, function()
          local ce = cell(o.c, o.r)
          local col = orbColor(o.x)
          FX.Pop(ce.holder, 1.6, 1, 0.35, Ease.outElastic)
          FX.Sound("eruption")
          lightning(o.x >= 50 and 1 or 0.5)
          if o.x >= 50 then FX.Shake(self.content, 4, 0.3) end
          self:FlyCoin(ce, big, 0, function()
            sum = sum + o.x
            big.text:SetText(colorText(orbColor(sum), "x" .. sum))
            FX.Pop(big, 1.35, 1, 0.3)
            local x, y = FX.Pos(big)
            FX.Shockwave(x, y, 140, col[1], col[2], col[3])
            FX.Sound("orb_land")
          end, col)
        end)
      end
      W((#st.orbs - 1) * 0.35 + 0.9, go)
    end
    list[#list + 1] = function(go)
      -- the multiplier lands on the win
      if inFs then
        f.fs.mult = st.mult
        self:RefreshFirelands(S())
        FX.Pop(f.header.bonus.mult, 1.4, 1, 0.3)
      end
      FX.Sound(st.win >= 20 and "win_big" or "collect")
      FX.Voice("firelands", st.mult >= 50 and "feature" or "eruption")
      local x, y = FX.Pos(big)
      FX.Shockwave(x, y, 260, STORM[1], STORM[2], STORM[3])
      if st.win >= 10 then FX.CoinBurst(x, y, min(36, 8 + floor(st.win / 3)), st.win >= 100 and 1.4 or 1) end
      if st.mult >= 20 then FX.Shake(self.content, st.mult >= 100 and 7 or 4, 0.4) end
      self.status:SetText(("|cffff8040%s x%d|r  =  |cffffffff%s|r"):format(ns.Money(G.Payout(st.before, bet)), st.mult, ns.Money(G.Payout(st.win, bet))))
      addRunning(st.win - st.before, 0.9)
      W(1.3, function() FX.Fade(big, 1, 0, 0.25, function() big:Hide() end) go() end)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.pay > 0 or (st.add or 0) > 0 or st.trigger then
      list[#list + 1] = function(go)
        markSigils()
        FX.Sound("feature")
        lightning(1)
        gust()
        if st.pay > 0 then addRunning(st.pay, 0.6) end
        self.status:SetText(("|cffffd8a0%d EYES OF SULFURAS!|r%s"):format(st.sigils,
          st.pay > 0 and ("  |cffffffff" .. ns.Money(G.Payout(st.pay, bet)) .. "|r") or ""))
        W(1.4, function() clearMarks() go() end)
      end
    end
    if (st.add or 0) > 0 then
      list[#list + 1] = function(go)
        f.fs.left = st.left
        FX.Sound("freespins")
        FX.Voice("firelands", "feature")
        self:ShowOverlay(("+%d FREE SPINS"):format(st.add), "", SKY, "the Firelord rages on")
        self:RefreshFirelands(S())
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
    f.fs = { n = 0, left = st.spins, mult = 0 }
    self:Tint(0.75, 0.8, 1.15, SKY)
    FX.Sound("freespins")
    FX.Sound("eruption")
    lightning(1)
    W(0.3, function() FX.Voice("firelands", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    self:ShowOverlay("FREE SPINS", ("|cffffffff%d SPINS|r"):format(st.spins), SKY, "every orb in a win adds to the total multiplier")
    self:RefreshFirelands(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left, f.fs.mult = st.n, st.left, st.mult
    self:RefreshFirelands(S())
    self:FirelandsStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("firelands", "bigwin") end)
    self:ShowOverlay("FREE SPINS WIN", "", SKY, ("%d free spins - total multiplier x%d"):format(st.spins, st.mult))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        inFs = false
        self:Tint(1, 1, 1, nil)
        self:RefreshFirelands(S())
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
    elseif t == "orbs" then
      orbs(st, nextStep)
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
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 15,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
