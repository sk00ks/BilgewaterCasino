-- Ironforge Vault: the 3-reel, 1-line classic window, paytable and playback.
-- It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.VaultEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local REELS, ROWS, LROW = G.REELS, G.ROWS, G.LINE_ROW
local VIS = SYM_H * ROWS - GAP
local GRID3 = CELL * REELS + GAP * (REELS - 1)
local WILD, SEVEN, APPLE, BLANK = G.WILD, G.SEVEN, G.APPLE, G.BLANK
local ICE = { 0.7, 0.9, 1 }
local RUBY = { 1, 0.3, 0.35 }
local GOLDC = { 1, 0.82, 0.3 }
local FORGE = { 1, 0.55, 0.15 }
local BARC = { [G.BAR3] = { 1, 0.82, 0.3 }, [G.BAR2] = { 0.75, 0.85, 1 }, [G.BAR1] = { 1, 0.55, 0.3 } }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setVaultCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym = sym
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.plate:SetVertexColor(1, 1, 1)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  if sym == BLANK then
    c.icon:SetTexture(nil)
    c.icon:SetAlpha(0)
    c.plate:SetAlpha(0.18)
    return
  end
  c.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  c.icon:SetAlpha(1)
  local bar = G.BAR_LABEL[sym]
  if sym == WILD then
    c.plate:SetVertexColor(ICE[1], ICE[2], ICE[3])
    c.fire:SetVertexColor(ICE[1], ICE[2], ICE[3])
    c.fire:Show()
    c.label:SetText(colorText(ICE, "WILD x2"))
  elseif sym == SEVEN then
    c.plate:SetVertexColor(1, 0.6, 0.6)
    c.label:SetText(colorText(RUBY, "LUCKY"))
  elseif bar then
    local col = BARC[sym]
    c.plate:SetVertexColor(col[1], col[2], col[3])
    c.label:SetText(colorText(col, bar))
  end
end

local VAULT_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local strip = G.Strips[r]
    return { sym = strip[((-k) % #strip) + 1] }
  end,
  set = setVaultCell,
}

local function randomRows(r)
  local strip = G.Strips[r]
  local stop = floor(random() * #strip)
  local rows = {}
  for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
  return rows
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildVault(parent)
  local v = { reels = {} }
  self.vault = v
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  v.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID3 + 150, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.55, 0.5, 0.45)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  v.header = hd

  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID3 + 60, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  v.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.05, 0.04, 0.03, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(FORGE[1], FORGE[2], FORGE[3])
  glow:SetAlpha(0.5)
  v.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.85, 0.75, 0.55)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID3, VIS)
  grid:SetPoint("CENTER")
  v.grid = grid
  for r = 1, REELS do
    local reel = H.newReel(grid, r, VAULT_REEL)
    v.reels[r] = reel
    reel.antGlow:SetVertexColor(ICE[1], ICE[2], ICE[3])
    reel.bg:SetVertexColor(0.75, 0.7, 0.6)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_vault")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.55)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  -- the payline: a red rule across the middle row, with a plaque at each end
  local lineY = -((LROW - 1) * SYM_H + CELL / 2)
  local pl = tex(glass, "OVERLAY", nil, nil, 3)
  pl:SetColorTexture(1, 0.15, 0.1, 0.55)
  pl:SetHeight(3)
  pl:SetPoint("LEFT", win, "TOPLEFT", 6, lineY - 10)
  pl:SetPoint("RIGHT", win, "TOPRIGHT", -6, lineY - 10)
  v.payline = pl
  v.ends = {}
  for k, side in ipairs({ "LEFT", "RIGHT" }) do
    local e = CreateFrame("Frame", nil, glass)
    e:SetSize(22, 22)
    e:SetPoint("CENTER", win, side == "LEFT" and "TOPLEFT" or "TOPRIGHT", side == "LEFT" and 14 or -14, lineY - 10)
    e:SetFrameLevel(glass:GetFrameLevel() + 2)
    e.bg = tex(e, "ARTWORK", "plaque")
    e.bg:SetAllPoints()
    e.bg:SetVertexColor(0.8, 0.2, 0.15)
    e.t = text(e, MORPH, 12, "OUTLINE")
    e.t:SetPoint("CENTER")
    e.t:SetText("1")
    v.ends[k] = e
  end

  self:BuildVaultPaytable(parent)
  for r = 1, REELS do v.reels[r]:SetRows(randomRows(r)) end
end

function UI:BuildVaultPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_vault")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffd8e8ffIRONFORGE VAULT PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.35, 0.28, 0.2 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -54
  for i, e in ipairs(G.PAYTABLE) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 110, 20)
    row:SetPoint("TOP", 0, y - (i - 1) * 21)
    row.icons = {}
    for k = 1, 3 do
      local ic = tex(row, "ARTWORK")
      ic:SetSize(18, 18)
      ic:SetPoint("LEFT", (k - 1) * 21, 0)
      ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      local s = e.syms[k]
      if s then ic:SetTexture(FX.Icon(G.Symbols[s].icons)) else ic:Hide() end
    end
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT", 72, 0)
    row.name:SetText(e.label)
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.x = e.x
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, y - #G.PAYTABLE * 21 - 6)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.vault.paytable = p
end

function UI:ToggleVaultPaytable()
  local p = self.vault.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do row.pays:SetText(("%dx   %s"):format(row.x, compact(row.x * bet))) end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "d8e8ff", {
      "3 reels, 1 line across the middle. Wins pay only on the line.",
      "The |cffb0e0ffAZEROTHIAN DIAMOND|r is wild for every symbol. One Diamond in a win |cffb0e0ffdoubles|r it; two make it |cffb0e0ffx4|r. Three Diamonds pay 1000x.",
      "Apples count anywhere on the line, and a Diamond counts as an apple once one is there.",
    } },
    UI.RulesNumbers("1,000", "96%", "a straight game: no features, no bonus buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshVault(s)
  local v = self.vault
  if not v then return end
  v.header.mid:SetText("|cffffd0a01 LINE|r  |cffb0e0ffDIAMOND x2|r  |cffaaaaaatwo Diamonds x4|r")
end

function UI:VaultStartReels()
  local v = self.vault
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, REELS do v.reels[r]:Start((r - 1) * 0.06) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:VaultAbort()
  local v = self.vault
  if not v then return end
  for r = 1, REELS do
    local reel = v.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:VaultFrame(dt)
  local v = self.vault
  if not v or not v.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 7) + 0.1 * sin(t * 17)
  for r = 1, REELS do
    local reel = v.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  v.windowGlow:SetAlpha(0.4 + 0.12 * sin(t * 1.8))
  local lit = v.lit and (0.6 + 0.4 * sin(t * 10)) or 0.55
  v.payline:SetAlpha(lit)
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(best, bet)
  local name
  if best.kind == "three" and best.sym == WILD then
    name = "3 Azerothian Diamonds"
  elseif best.kind == "three" then
    name = "3 x " .. G.Symbols[best.sym].name
  elseif best.kind == "anybar" then
    name = "Any 3 bars"
  else
    name = "Tirisfal Apples"
  end
  local m = best.mult > 1 and (" |cffb0e0ff(x" .. best.mult .. ")|r") or ""
  return ("%s%s - %s"):format(name, m, compact(G.Payout(best.x, bet)))
end

-- could reel 3 still make a big pay? (two Diamonds, or Rubies/Diamonds on 1 and 2)
local function bigChance(a, b)
  local function hi(s) return s == WILD or s == SEVEN end
  return hi(a) and hi(b) and (a == b or a == WILD or b == WILD)
end

function UI:PlayVault(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local v = self.vault

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  v.lit = false
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, REELS do local st = v.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:VaultStartReels()
  end

  local steps = res.steps
  local i = 0
  local nextStep

  local function cell(r, row) return v.reels[r].rowCell[row] end

  local function clearMarks()
    v.lit = false
    for r = 1, REELS do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  local function landGrid(grid, after)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.2, 0.6 - elapsed)
    local function landAt(r)
      local reel = v.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = { grid[r][1], grid[r][2], grid[r][3] }
      reel:Land(rows, nil, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        local c = cell(r, LROW)
        local x, y = FX.Pos(c)
        local onLine = rows[LROW]
        if onLine == WILD then
          FX.Sparkles(x, y, 12, 55, ICE[1], ICE[2], ICE[3])
          FX.Shockwave(x, y, 70, ICE[1], ICE[2], ICE[3])
          FX.Pop(c.holder, 1.3, 1, 0.35)
          FX.Sound("scatter" .. min(3, r))
        elseif onLine == SEVEN then
          FX.Sparkles(x, y, 8, 45, RUBY[1], RUBY[2], RUBY[3])
          FX.Pop(c.holder, 1.15, 1, 0.3)
        end
        if r == REELS then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          after()
        else
          local antic = r == 2 and bigChance(grid[1][LROW], grid[2][LROW])
          W(antic and 0 or 0.28, function()
            if antic then
              local nr = v.reels[3]
              nr.antGlow:Show()
              FX.Tween(1.4, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
              self.antSound = FX.Sound("anticipation")
              local twoD = grid[1][LROW] == WILD and grid[2][LROW] == WILD
              self.status:SetText(twoD and "|cffb0e0ffTwo Diamonds... the vault door creaks!|r" or "|cffff8080The Rubies line up... one more!|r")
              W(1.4, function() landAt(3) end)
            else
              landAt(r + 1)
            end
          end)
        end
      end, 4 + r)
    end
    W(first, function() landAt(1) end)
  end

  local function present(st, after)
    local best = st.best
    if not best then after() return end
    v.lit = true
    for r = 1, REELS do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then
          local s = st.grid[r][row]
          local counts = row == LROW and s ~= BLANK and (best.kind ~= "apple" or s == APPLE or s == WILD)
          if counts then
            local d = s == WILD
            c.glow:SetVertexColor(d and ICE[1] or GOLDC[1], d and ICE[2] or GOLDC[2], d and ICE[3] or GOLDC[3])
            c.glow:Show()
            FX.Pop(c.holder, d and 1.35 or 1.2, 1, 0.3)
          else
            c.dim:Show()
          end
        end
      end
    end
    self.status:SetText(describe(best, bet))
    if best.kind == "three" and best.sym == WILD then
      self.featureHit = true
      FX.Sound("feature")
      FX.Voice("vault", "feature")
      FX.Shake(self.content, 8, 0.6)
      self:ShowOverlay("THE VAULT IS OPEN", colorText(ICE, "THREE AZEROTHIAN DIAMONDS"), ICE, "1000x the bet")
      W(2.6, function() self:HideOverlay() after() end)
      return
    end
    FX.Sound(st.win >= 20 and "win_big" or "win_small")
    if best.mult >= 4 then FX.Voice("vault", "anvil") end
    self.lightMode = "win"
    FX.CountUp(self.winLED.value, 0, G.Payout(st.win, bet), 0.6 * pace(), ns.Money, nil, false)
    W(st.win >= 20 and 1.4 or 0.9, after)
  end

  nextStep = function()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st then return end
    local t = st.type
    if t == "spin" then
      landGrid(st.grid, function() present(st, nextStep) end)
    elseif t == "done" then
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
