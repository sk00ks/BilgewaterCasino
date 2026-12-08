-- The Elders' Lunar Fortunes: the 5x3, 243-ways reel window, the four jackpot plaques,
-- the Moonkin jackpot pick (twelve coins), Elune's Gongs free spins, paytable and playback.
-- It sits in the shared cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.LunarEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local SYM_H, GAP, GRID_W, FRAME_W = H.SYM_H, H.GAP, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, GONG = G.WILD, G.GONG
local RED = { 1, 0.25, 0.15 }
local GOLDC = { 1, 0.82, 0.25 }
local MOON = { 0.65, 0.75, 1 }
local JP = G.JACKPOTS
local isGold = {}
for _, s in ipairs(G.GOLDS) do isGold[s] = true end

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setLunarCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym = sym
  c.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(1, 1, 1)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  if sym == WILD then
    c.plate:SetVertexColor(MOON[1], MOON[2], MOON[3])
    c.fire:SetVertexColor(MOON[1], MOON[2], MOON[3])
    c.fire:Show()
    c.label:SetText(colorText(MOON, "WILD"))
  elseif sym == GONG then
    c.plate:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.fire:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.fire:Show()
    c.label:SetText(colorText(GOLDC, "GONG"))
  elseif isGold[sym] then
    c.plate:SetVertexColor(1, 0.75, 0.55)
  end
end

local function stripsNow()
  local l = UI.lunar
  return (l and l.fs) and G.Strips.fs or G.Strips.base
end

local LUNAR_REEL = {
  rows = ROWS,
  entry = function(r, i)
    local strip = stripsNow()[r]
    return { sym = strip[((-i) % #strip) + 1] }
  end,
  set = setLunarCell,
}

local function randomRows(r)
  local strip = stripsNow()[r]
  local stop = floor(random() * #strip)
  local rows = {}
  for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
  return rows
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildLunar(parent)
  local l = { reels = {} }
  self.lunar = l
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  l.stage = stage

  -- header: ways / free spins, and the four jackpot plaques
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 30)
  hd:SetPoint("TOP", 0, -100)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.85, 0.3, 0.2)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", 8, 0)
  hd.jp = {}
  local pw = 74
  for k = 1, 4 do
    local j = JP[k]
    local f = CreateFrame("Frame", nil, hd)
    f:SetSize(pw, 26)
    f:SetPoint("RIGHT", -4 - (4 - k) * (pw + 3), 0)
    f.bg = tex(f, "BACKGROUND", "plaque")
    f.bg:SetAllPoints()
    f.bg:SetVertexColor(j.color[1] * 0.6, j.color[2] * 0.6, j.color[3] * 0.6)
    f.glow = tex(f, "BACKGROUND", "glow", "ADD", 1)
    f.glow:SetPoint("TOPLEFT", -10, 10)
    f.glow:SetPoint("BOTTOMRIGHT", 10, -10)
    f.glow:SetVertexColor(j.color[1], j.color[2], j.color[3])
    f.glow:Hide()
    f.name = text(f, MORPH, 9, "OUTLINE")
    f.name:SetPoint("TOP", 0, -2)
    f.name:SetText(colorText(j.color, j.name))
    f.val = text(f, LEDF, 10, "OUTLINE")
    f.val:SetPoint("BOTTOM", 0, 2)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(j.name .. " JACKPOT", j.color[1], j.color[2], j.color[3])
      GameTooltip:AddLine(("%sx the bet. Any Lucky Moonkin can start the jackpot pick: match three %s coins to win it."):format(
        compact(j.x), j.name), 1, 1, 1, true)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.jp[k] = f
  end
  l.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -140)
  l.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.08, 0.02, 0.02, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(RED[1], RED[2], RED[3])
  glow:SetAlpha(0.5)
  l.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.75, 0.45)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  l.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, LUNAR_REEL)
    l.reels[r] = reel
    reel.antGlow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    reel.bg:SetVertexColor(0.85, 0.4, 0.3)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_lunar")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.6)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  self:BuildLunarPick(win)
  self:BuildLunarPaytable(parent)
  for r = 1, 5 do l.reels[r]:SetRows(randomRows(r)) end
end

-- The jackpot pick: twelve coins over the reels.
function UI:BuildLunarPick(win)
  local l = self.lunar
  local p = CreateFrame("Frame", nil, win)
  p:SetAllPoints()
  p:SetFrameLevel(win:GetFrameLevel() + 20)
  local bg = tex(p, "BACKGROUND")
  bg:SetColorTexture(0.1, 0.01, 0.01, 0.92)
  bg:SetAllPoints()
  p.title = text(p, MORPH, 14, "THICKOUTLINE")
  p.title:SetPoint("TOP", 0, -6)
  p.title:SetText(colorText(GOLDC, "THE MOONKIN JACKPOT"))
  p.sub = text(p, FRIZ, 9, "OUTLINE")
  p.sub:SetPoint("TOP", p.title, "BOTTOM", 0, -1)
  p.sub:SetText("|cffddccbbMatch three coins to win that jackpot|r")
  p.coins = {}
  local cs = min(floor((VIS - 50) / 3) - 6, 46)
  local cols, rowsN = 4, 3
  local gx = cs + 18
  local gy = cs + 6
  for i = 1, 12 do
    local cc, rr = (i - 1) % cols, floor((i - 1) / cols)
    local f = CreateFrame("Frame", nil, p)
    f:SetSize(cs, cs)
    f:SetPoint("TOP", p, "TOP", (cc - (cols - 1) / 2) * gx, -38 - rr * gy)
    f.glow = tex(f, "BACKGROUND", "glow", "ADD")
    f.glow:SetPoint("TOPLEFT", -12, 12)
    f.glow:SetPoint("BOTTOMRIGHT", 12, -12)
    f.glow:Hide()
    f.icon = tex(f, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.label = text(f, MORPH, 9, "OUTLINE")
    f.label:SetPoint("CENTER", 0, 0)
    p.coins[i] = f
  end
  p.tally = text(p, FRIZ, 10, "OUTLINE")
  p.tally:SetPoint("BOTTOM", 0, 4)
  p:Hide()
  l.pick = p
end

local function resetCoin(f)
  f.icon:SetTexture(FX.Icon({ "Interface\\Icons\\INV_Misc_ElvenCoins", "Interface\\Icons\\INV_Misc_Coin_17" }))
  f.icon:SetVertexColor(1, 0.85, 0.4)
  f.icon:SetDesaturated(false)
  f.icon:SetAlpha(1)
  f.label:SetText("")
  f.glow:Hide()
  f.tier = nil
  f:SetScale(1)
end

local function showCoin(f, k, dim)
  local j = JP[k]
  f.tier = k
  f.icon:SetTexture(FX.Icon({ "Interface\\Icons\\INV_Misc_Coin_17" }))
  f.icon:SetVertexColor(j.color[1], j.color[2], j.color[3])
  f.icon:SetDesaturated(dim and true or false)
  f.icon:SetAlpha(dim and 0.45 or 1)
  f.label:SetText(colorText(dim and { 0.6, 0.6, 0.6 } or j.color, j.name))
end

function UI:BuildLunarPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_lunar")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff6040LUNAR FORTUNES PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.5, 0.15, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -54
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 16)
    row:SetPoint("TOP", 0, y - (i - 1) * 17)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(15, 15)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetText(isGold[s] and colorText(GOLDC, G.Symbols[s].name) or G.Symbols[s].name)
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, y - #G.PAYING * 17 - 4)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.lunar.paytable = p
end

function UI:ToggleLunarPaytable()
  local p = self.lunar.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays per way for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many reels in a row, from the left)")
  local scale = G.Tune.payScale
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(pay[3] * scale * bet), compact(pay[4] * scale * bet), compact(pay[5] * scale * bet)))
  end
  local jps = {}
  for k = 1, 4 do jps[k] = ("%s %s"):format(colorText(JP[k].color, JP[k].name), compact(JP[k].x * bet)) end
  p.rules:SetText(UI.RulesText({
    { "243 WAYS", "ff6040", {
      "A symbol pays when it lands on adjacent reels from the left, anywhere on each reel. Every combination is a way.",
      "The |cffa0c0ffLUCKY MOONKIN|r is wild on reels 2 to 5. Played at the full bet: all five |cffffd040gold|r symbols pay.",
    } },
    { "THE MOONKIN JACKPOT", "ffd040", {
      "Any spin with a Lucky Moonkin may start the jackpot pick. Twelve coins hide three of each jackpot; they turn over until three match, and that jackpot is won.",
      table.concat(jps, "   ") .. "  (fixed, not progressive)",
    } },
    { "ELUNE'S GONGS", "ffd040", {
      ("Gongs land on reels 1, 2 and 3. Three start %d free spins on reels of only gold symbols, Moonkin and gongs. Three more in the free spins add %d."):format(G.FREE_SPINS, G.RETRIGGER),
      "The jackpot pick can start in the free spins too.",
    } },
    UI.RulesNumbers("2,500", "96%", "a straight game: no bonus buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshLunar(s)
  local l = self.lunar
  if not l then return end
  local hd = l.header
  local fs = l.fs
  if fs then
    hd.mid:SetText(("|cffffd040FREE SPINS %d / %d|r"):format(fs.n, fs.total))
  else
    hd.mid:SetText("|cffff8060243 WAYS|r")
  end
  local bet = (s and s.bet and s.bet > 0) and s.bet or self:CurrentBet()
  for k, f in ipairs(hd.jp) do f.val:SetText(compact(JP[k].x * (bet or 0))) end
end

function UI:LunarStartReels()
  local l = self.lunar
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do l.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:LunarAbort()
  local l = self.lunar
  if not l then return end
  l.pick:Hide()
  for r = 1, 5 do
    local reel = l.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:LunarFrame(dt)
  local l = self.lunar
  if not l or not l.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 6) + 0.1 * sin(t * 17)
  for r = 1, 5 do
    local reel = l.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  for _, f in ipairs(l.header.jp) do
    if f.glow:IsShown() then f.glow:SetAlpha(0.5 + 0.4 * sin(t * 7)) end
  end
  if l.pick:IsShown() then
    for _, f in ipairs(l.pick.coins) do
      if f.glow:IsShown() then f.glow:SetAlpha(0.55 + 0.4 * sin(t * 9)) end
    end
  end
  l.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  table.sort(wins, function(a, c) return a.x > c.x end)
  local parts = {}
  for i = 1, min(2, #wins) do
    local w = wins[i]
    parts[#parts + 1] = ("%d x %s, %d way%s - %s"):format(w.n, G.Symbols[w.sym].name, w.ways, w.ways == 1 and "" or "s",
      compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end
  if #wins > #parts then parts[#parts + 1] = ("+%d more"):format(#wins - #parts) end
  return table.concat(parts, "   ")
end

local lastCall = 0
local function fireworks()
  local now = GetTime()
  if now - lastCall > 2 then
    lastCall = now
    FX.Sfx("lunar", "firework")
  end
end

function UI:PlayLunar(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local l = self.lunar

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  l.fs = nil
  l.pick:Hide()
  for _, f in ipairs(l.header.jp) do f.glow:Hide() end
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  self:RefreshLunar(s)
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = l.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:LunarStartReels()
  end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep

  local function chain(list, done)
    local j = 0
    local function go()
      if token ~= UI.playToken then return end
      j = j + 1
      if list[j] then list[j](go) elseif done then done() end
    end
    go()
  end

  local function cell(r, row) return l.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  ---------------------------------------------------------------- landing
  local function landGrid(grid, after)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local gongs = 0
    local function landAt(r)
      local reel = l.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = {}
      for row = 1, ROWS do rows[row] = grid[r][row] end
      reel:Land(rows, nil, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        local gongHere, moonHere = false, false
        for row = 1, ROWS do
          local c = cell(r, row)
          local x, y = FX.Pos(c)
          if rows[row] == GONG then
            gongHere = true
            gongs = gongs + 1
            FX.Shockwave(x, y, 80, GOLDC[1], GOLDC[2], GOLDC[3])
            FX.Sparkles(x, y, 10, 50, GOLDC[1], GOLDC[2], GOLDC[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == WILD then
            moonHere = true
            FX.Sparkles(x, y, 10, 50, MOON[1], MOON[2], MOON[3])
            FX.Pop(c.holder, 1.25, 1, 0.3)
          end
        end
        if gongHere then FX.Sound("gong") FX.Sound("scatter" .. min(3, gongs)) end
        if moonHere then FX.Sound("coin") end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          after()
        else
          -- gongs land only on reels 1 to 3: two after reel 2 means reel 3 decides
          local antic = gongs == 2 and r == 2
          W(antic and 0 or 0.2, function()
            if antic then
              local nr = l.reels[r + 1]
              nr.antGlow:Show()
              FX.Tween(1.4, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
              self.antSound = FX.Sound("anticipation")
              self.status:SetText("|cffffd040Two gongs ring... one more on reel 3!|r")
              W(1.4, function() landAt(r + 1) end)
            else
              landAt(r + 1)
            end
          end)
        end
      end, 4)
    end
    W(first, function() landAt(1) end)
  end

  ---------------------------------------------------------------- the jackpot pick
  local function jackpotPick(jp, go)
    local p = l.pick
    for _, f in ipairs(p.coins) do resetCoin(f) end
    p.tally:SetText("")
    -- the Moonkin call the pick
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c and c.sym == WILD then
          c.glow:SetVertexColor(MOON[1], MOON[2], MOON[3])
          c.glow:Show()
          FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(c)
          FX.Sparkles(x, y, 16, 70, MOON[1], MOON[2], MOON[3])
        end
      end
    end
    FX.Sound("jackpot")
    FX.Voice("lunar", "feature")
    FX.Shake(self.content, 4, 0.4)
    self.status:SetText("|cffa0c0ffThe Lucky Moonkin calls the jackpot pick!|r")
    W(1.0, function()
      clearMarks()
      p:Show()
      p:SetAlpha(0)
      FX.Tween(0.35, function(t) p:SetAlpha(t) end)
      FX.Sound("feature")
      local order = {}
      for k = 1, 12 do order[k] = k end
      for k = 12, 2, -1 do local j = random(k) order[k], order[j] = order[j], order[k] end
      local got = { 0, 0, 0, 0 }
      local step = 0
      local function tally()
        local t = {}
        for k = 4, 1, -1 do t[#t + 1] = colorText(JP[k].color, ("%s %d/3"):format(JP[k].name, got[k])) end
        p.tally:SetText(table.concat(t, "   "))
      end
      tally()
      local function turn()
        if token ~= UI.playToken then return end
        step = step + 1
        local k = jp.picks[step]
        if not k then return end
        local f = p.coins[order[step]]
        got[k] = got[k] + 1
        FX.Tween(0.16 * pace(), function(t) f:SetScale(max(0.05, 1 - t)) end, function()
          showCoin(f, k)
          FX.Tween(0.16 * pace(), function(t) f:SetScale(max(0.05, t)) end)
        end)
        FX.Sound(got[k] == 2 and "scatter2" or "coin")
        local x, y = FX.Pos(f)
        FX.Sparkles(x, y, 8, 40, JP[k].color[1], JP[k].color[2], JP[k].color[3])
        tally()
        local near = got[k] == 2
        if near then
          for _, o in ipairs(p.coins) do
            if o.tier == k then o.glow:SetVertexColor(JP[k].color[1], JP[k].color[2], JP[k].color[3]) o.glow:Show() end
          end
        end
        if step < #jp.picks then
          -- the last coin waits a breath longer when it can finish a jackpot
          local nextK = jp.picks[step + 1]
          local tense = got[nextK] == 2
          if tense and step + 1 == #jp.picks then self.antSound = FX.Sound("anticipation") end
          W(tense and 1.0 or 0.45, turn)
          return
        end
        -- three matched
        if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
        local j = JP[k]
        for _, o in ipairs(p.coins) do
          if o.tier == k then
            o.glow:SetVertexColor(j.color[1], j.color[2], j.color[3])
            o.glow:Show()
            FX.Pop(o, 1.35, 1, 0.4, Ease.outElastic)
          end
        end
        -- the coins left face down show what they held
        local left = { 3, 3, 3, 3 }
        for kk = 1, 4 do left[kk] = left[kk] - got[kk] end
        local rest = {}
        for kk = 1, 4 do for _ = 1, left[kk] do rest[#rest + 1] = kk end end
        W(0.9, function()
          for idx = step + 1, 12 do
            local o = p.coins[order[idx]]
            if rest[idx - step] then showCoin(o, rest[idx - step], true) end
          end
        end)
        local hp = l.header.jp[k]
        hp.glow:Show()
        FX.Pop(hp, 1.3, 1, 0.4)
        FX.Sound(k >= 3 and "jackpot" or "win_big")
        fireworks()
        if k >= 3 then
          FX.Voice("lunar", "bigwin", true)
          FX.Shake(self.content, 7, 0.6)
          self.coinFountain = k == 4 and 40 or 20
        end
        addRunning(jp.x, 0.8)
        self:ShowOverlay(j.name .. " JACKPOT", colorText(j.color, ns.Money(G.Payout(jp.x, bet))), j.color,
          ("%sx the bet"):format(compact(jp.x)))
        W(k == 4 and 3.6 or 2.4, function()
          self:HideOverlay()
          FX.Tween(0.3, function(t) p:SetAlpha(1 - t) end, function()
            p:Hide()
            hp.glow:Hide()
            go()
          end)
        end)
      end
      W(0.5, turn)
    end)
  end

  ---------------------------------------------------------------- presenting a spin
  local function present(st, after)
    local list = {}
    if st.win > 0 then
      list[#list + 1] = function(go)
        local hit = {}
        for _, w in ipairs(st.wins) do
          for r = 1, w.n do
            for row = 1, ROWS do
              local x = st.grid[r][row]
              if x == w.sym or x == WILD then hit[r * 10 + row] = true end
            end
          end
        end
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c then
              if hit[r * 10 + row] then
                c.glow:SetVertexColor(1, 0.6, 0.3)
                c.glow:Show()
                FX.Pop(c.holder, 1.2, 1, 0.3)
                if random() < 0.3 then
                  local x, y = FX.Pos(c)
                  FX.CoinBurst(x, y, 2, 0.5)
                end
              else
                c.dim:Show()
              end
            end
          end
        end
        self.status:SetText(describe(st.wins, bet))
        FX.Sound(st.win >= 5 and "win_big" or "win_small")
        if st.win >= 10 then fireworks() end
        self.lightMode = "win"
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or (l.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    if st.jackpot then
      list[#list + 1] = function(go) jackpotPick(st.jackpot, go) end
    end
    if st.gongs >= 3 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c and st.grid[r][row] == GONG then
              c.glow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.Sparkles(x, y, 14, 70, GOLDC[1], GOLDC[2], GOLDC[3])
            end
          end
        end
        FX.Sound("gong")
        if st.type == "fs_spin" then
          if (st.retrigger or 0) > 0 then
            l.fs.total = l.fs.total + st.retrigger
            FX.Sound("freespins")
            self:ShowOverlay("+" .. st.retrigger .. " FREE SPINS", colorText(GOLDC, "THE GONGS RING AGAIN"), GOLDC)
            self:RefreshLunar(S())
            W(2.0, function() self:HideOverlay() clearMarks() go() end)
          else
            W(0.8, function() clearMarks() go() end)
          end
        else
          FX.Sound("feature")
          self.status:SetText("|cffffd040THREE GONGS!|r")
          W(1.2, function() clearMarks() go() end)
        end
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    l.fs = { n = 0, total = st.spins }
    self:Tint(1.1, 0.85, 0.7, RED)
    FX.Sound("freespins")
    FX.Voice("lunar", "feature")
    fireworks()
    FX.Shake(self.content, 6, 0.5)
    self:ShowOverlay("ELUNE'S GONGS", ("|cffffffff%d FREE SPINS|r"):format(st.spins), GOLDC,
      "only gold symbols on the reels - the jackpot pick can still start")
    self:RefreshLunar(S())
    W(2.8, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    l.fs.n = st.n
    l.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshLunar(S())
    FX.Sound("spin_start")
    self:LunarStartReels()
    landGrid(st.grid, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, fireworks)
    self:ShowOverlay("FREE SPINS WIN", "", GOLDC, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        l.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshLunar(S())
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
    if t == "spin" then
      landGrid(st.grid, function() present(st, nextStep) end)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
