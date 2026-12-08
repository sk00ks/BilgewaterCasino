-- Nat Pagle's Big Splash: the 5x3 reel window, header (the Nat Pagle level meter
-- during the free spins, the bonus buy otherwise), paytable and spin playback.
-- It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.BassEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, SCAT, FISH = G.WILD, G.SCAT, G.FISH
local SEA = { 0.3, 0.8, 1 }
local GOLD = { 1, 0.82, 0.3 }
local LEVEL_COL = { { 0.7, 0.9, 1 }, { 0.4, 1, 0.6 }, { 1, 0.75, 0.25 }, { 1, 0.3, 0.9 } }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function fishColor(v)
  if v >= 250 then return { 1, 0.35, 1 } elseif v >= 50 then return { 1, 0.7, 0.2 } elseif v >= 15 then return { 0.5, 1, 0.6 } end
  return { 0.75, 0.92, 1 }
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setBassCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
  c.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(0.6, 0.78, 0.85)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  if sym == WILD then
    c.plate:SetVertexColor(1, 0.85, 0.4)
    c.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    c.fire:Show()
    c.label:SetText("|cffffd100WILD|r")
  elseif sym == SCAT then
    c.plate:SetVertexColor(0.6, 1, 0.7)
    c.fire:SetVertexColor(0.4, 1, 0.5)
    c.fire:Show()
    c.label:SetText("|cff80ff90BONUS|r")
  elseif sym == FISH then
    local v = e.val or G.FISH_VALUES[1]
    local col = fishColor(v)
    c.plate:SetVertexColor(0.55, 0.85, 1)
    c.value:SetText(colorText(col, compact(G.Payout(v, UI.bet or UI:CurrentBet()))))
  end
end

local function randomEntry()
  local w = G.Tune.w
  local total = 0
  for i = 1, G.NSYM do total = total + w[i] end
  local x = random() * total
  for i = 1, G.NSYM do
    x = x - w[i]
    if x < 0 then
      if i == FISH then return { sym = FISH, val = G.FISH_VALUES[random(4)] } end
      return { sym = i }
    end
  end
  return { sym = G.NSYM }
end

local BASS_REEL = {
  rows = ROWS,
  entry = function(r)
    local e = randomEntry()
    if r == 1 and e.sym == WILD then e = { sym = G.PAYING[4] } end
    return e
  end,
  set = setBassCell,
}

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildBass(parent)
  local w = { reels = {} }
  self.bass = w
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  w.stage = stage

  -- header: lines and the buy, or the Nat Pagle level meter in the free spins
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.35, 0.7, 0.85)
  hd.left = text(hd, MORPH, 11, "OUTLINE")
  hd.left:SetPoint("LEFT", 10, 0)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", -30, 0)
  hd.buy = skinButton(hd, "BUY", 96, 20, function() UI:AskBuyBass() end, { 0.12, 0.38, 0.5 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Free Spins", SEA[1], SEA[2], SEA[3])
    GameTooltip:AddLine(("10 free spins (the modifiers still roll) for %dx your bet (%s)."):format(G.BUY_COST, ns.Money(G.BUY_COST * UI:CurrentBet())), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- level meter: 12 hooks, 4 per level
  local meter = CreateFrame("Frame", nil, hd)
  meter:SetSize(12 * 13, 18)
  meter:SetPoint("RIGHT", -8, 0)
  meter.pips = {}
  for k = 1, 12 do
    local p = tex(meter, "ARTWORK")
    p:SetSize(11, 11)
    p:SetPoint("LEFT", (k - 1) * 13 + (k > 4 and 2 or 0) + (k > 8 and 2 or 0), 0)
    p:SetTexture(FX.Icon(G.Symbols[WILD].icons))
    p:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    meter.pips[k] = p
  end
  meter.mult = text(meter, MORPH, 12, "OUTLINE")
  meter.mult:SetPoint("RIGHT", meter, "LEFT", -6, 0)
  meter:Hide()
  hd.meter = meter
  w.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -150)
  w.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.01, 0.04, 0.06, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(SEA[1], SEA[2], SEA[3])
  glow:SetAlpha(0.55)
  w.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetFrameLevel(win:GetFrameLevel() + 12)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  w.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, BASS_REEL)
    w.reels[r] = reel
    reel.antGlow:SetVertexColor(0.4, 1, 0.5)
    reel.bg:SetVertexColor(0.5, 0.8, 0.9)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_bass")) end
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.6)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  -- the catch counter: collected fish add up here
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 14)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 130)
  big.glow:SetVertexColor(SEA[1], SEA[2], SEA[3])
  big.text = text(big, MORPH, 30, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  w.big = big

  self:BuildBassPaytable(parent)
  for r = 1, 5 do
    local rows, vals = {}, {}
    for row = 1, ROWS do local e = BASS_REEL.entry(r) rows[row], vals[row] = e.sym, e.val end
    w.reels[r]:SetRows(rows, vals)
  end
end

function UI:BuildBassPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_bass")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff80e0ffBIG SPLASH PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.12, 0.3, 0.4 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -56
  local list = { WILD }
  for _, s in ipairs(G.PAYING) do list[#list + 1] = s end
  for i, s in ipairs(list) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetText(G.Symbols[s].name)
    row.pays = text(row, LEDF, 11, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #list * 19 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.bass.paytable = p
end

function UI:ToggleBassPaytable()
  local p = self.bass.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (the numbers: how many in a row on a line, from the left)")
  for _, row in ipairs(p.rows) do
    local parts = {}
    for n = 2, 5 do
      local v = G.Pays(row.sym, n)
      if v then parts[#parts + 1] = n .. ": " .. compact(v * bet) end
    end
    row.pays:SetText(table.concat(parts, "    "))
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "80e0ff", {
      "10 lines, paying left to right.",
      "|cffffd100NAT PAGLE|r is wild on reels 2-5.",
      "|cff80e0ffSTRANGLETHORN FISH|r carry cash prizes from 2x to 1,000x your bet.",
    } },
    { "FREE SPINS", "80ff90", {
      "3 / 4 / 5 Tackle Boxes start 10 / 15 / 20 free spins. With only 2, a hook may pull in a third.",
      ("Before the spins, modifiers may be added: More Fish, More Nat Pagles, Bigger Fish (no %s fish), Extra Spins, or a Head Start at level 2."):format(compact(2 * bet)),
      "Every Nat Pagle |cffffd100COLLECTS|r every fish on the screen.",
      "Fish but no Nat: dynamite may drop one in. Nat but no fish: a bazooka may turn symbols into fish.",
    } },
    { "LEVEL UP", "ffd100", {
      "Every 4th Nat Pagle: +10 spins, and the catch is multiplied |cff40ff90x2|r, then |cffffc040x3|r, then |cffff50e0x10|r.",
    } },
    { "BUY", "80e0ff", {
      ("10 free spins for %dx your bet."):format(G.BUY_COST),
    } },
    UI.RulesNumbers("5,000", "96.7%", "bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local function showMeter(w)
  local m = w.header.meter
  local fs = w.fs
  for k = 1, 12 do
    local lit = fs.wilds >= k
    m.pips[k]:SetDesaturated(not lit)
    m.pips[k]:SetAlpha(lit and 1 or 0.35)
  end
  local col = LEVEL_COL[fs.level]
  m.mult:SetText(colorText(col, "x" .. G.LEVEL_MULT[fs.level]))
end

function UI:RefreshBass(s)
  local w = self.bass
  if not w then return end
  local hd = w.header
  if w.fs then
    hd.left:SetText(colorText(SEA, "FREE SPINS"))
    hd.mid:SetText(("|cffffffff%d / %d|r"):format(w.fs.n, w.fs.n + w.fs.left))
    hd.buy:Hide()
    hd.meter:Show()
    showMeter(w)
    return
  end
  hd.meter:Hide()
  hd.left:SetText("|cff80e0ff10 LINES|r")
  hd.mid:SetText("|cff80e0ffFISH UP TO|r |cffffffff1000x|r")
  local bet = self:CurrentBet()
  hd.buy.text:SetText(("BUY %dx"):format(G.BUY_COST))
  local ok = s and s.role == "player" and s.verified and not s.pending and not self.playing and not self.awaiting
    and self.auto == 0 and s.balance >= G.BUY_COST * bet and bet <= ns.GameMaxBet("bass", s.maxBet, s.cap)
  hd.buy:SetEnabled(ok and true or false)
  hd.buy:SetShown(not s or s.role == "player")
end

function UI:AskBuyBass()
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_BASS", ns.Money(G.BUY_COST * self:CurrentBet()))
  if d then d.data = self:CurrentBet() end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_BASS"] = {
  text = "Buy Nat Pagle's Free Spins for %s?\n\n10 free spins; the modifiers still roll.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:BassStartReels()
  local w = self.bass
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  w.big:Hide()
  for r = 1, 5 do w.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

local function randomRows(r)
  local rows, vals = {}, {}
  for row = 1, ROWS do local e = BASS_REEL.entry(r) rows[row], vals[row] = e.sym, e.val end
  return rows, vals
end

function UI:BassAbort()
  local w = self.bass
  if not w then return end
  w.big:Hide()
  for r = 1, 5 do
    local reel = w.reels[r]
    if reel.state == "spin" or reel.state == "windup" then
      local rows, vals = randomRows(r)
      reel:Land(rows, vals, nil, 3)
    end
  end
end

function UI:BassFrame(dt)
  local w = self.bass
  if not w or not w.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.55 + 0.2 * sin(t * 9) + 0.1 * sin(t * 21)
  for r = 1, 5 do
    local reel = w.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
        H.WinHop(c, t)
      end
    end
  end
  if w.big:IsShown() then w.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 7)) end
  w.windowGlow:SetAlpha(0.45 + 0.12 * sin(t * 2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local groups, order = {}, {}
  for i = 1, #wins do
    local wn = wins[i]
    local key = wn.sym * 10 + wn.n
    local g = groups[key]
    if not g then
      g = { sym = wn.sym, n = wn.n, lines = 0, x = 0 }
      groups[key] = g
      order[#order + 1] = g
    end
    g.lines = g.lines + 1
    g.x = g.x + wn.x
  end
  table.sort(order, function(a, b) return a.x > b.x end)
  local parts = {}
  for i = 1, min(2, #order) do
    local g = order[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(g.n, G.Symbols[g.sym].name,
      g.lines > 1 and (" on " .. g.lines .. " lines") or "", compact(G.Payout(g.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #order > #parts then parts[#parts + 1] = ("+%d more"):format(#order - #parts) end
  return table.concat(parts, "   ")
end

local MOD_TEXT = {
  fish = "More Fish", wilds = "More Nat Pagles", big = "Bigger Fish", spins = "Extra Spins", level = "Head Start: level 2",
}

function UI:PlayBass(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local w = self.bass

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  w.fs = nil
  w.big:Hide()
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = w.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning and not res.bought then
    FX.Sound("spin_start")
    self:BassStartReels()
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
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function cell(r, row) return w.reels[r].rowCell[row] end
  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  ---------------------------------------------------------------- landing
  -- grid: the final grid; orig (optional): what lands before an event changes it
  local function landGrid(st, after)
    local g, vals = st.orig or st.grid, st.origVals or st.vals
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local boxes = 0
    local function landAt(r)
      local reel = w.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = { g[r][1], g[r][2], g[r][3] }
      local rv = { vals[r][1], vals[r][2], vals[r][3] }
      reel:Land(rows, rv, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        H.LandPuff(reel.clip)
        local here = 0
        for row = 1, ROWS do
          local c = cell(r, row)
          local x, y = FX.Pos(c)
          if rows[row] == SCAT then
            here = here + 1
            FX.Shockwave(x, y, 80, 0.4, 1, 0.5)
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == FISH then
            local col = fishColor(rv[row] or 2)
            FX.Sparkles(x, y, 5, 30, col[1], col[2], col[3])
            if (rv[row] or 0) >= 50 then FX.Pop(c.holder, 1.3, 1, 0.3) FX.Sound("splash") end
          elseif rows[row] == WILD then
            FX.Pop(c.holder, 1.3, 1, 0.3)
            FX.Sparkles(x, y, 8, 40, GOLD[1], GOLD[2], GOLD[3])
          end
        end
        if here > 0 then
          boxes = boxes + here
          FX.Sound("scatter" .. min(3, boxes))
        end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          W(0.25, after)
        elseif boxes >= 2 and not w.fs and r >= 2 then
          local nr = w.reels[r + 1]
          nr.antGlow:Show()
          FX.Tween(1.0, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
          self.antSound = FX.Sound("anticipation")
          self.status:SetText("|cff80ff90Something's biting... one more Tackle Box!|r")
          W(1.0, function() landAt(r + 1) end)
        else
          W(0.18, function() landAt(r + 1) end)
        end
      end, 4)
    end
    W(first, function() landAt(1) end)
  end

  local function settle(after)
    local spinning = {}
    for r = 1, 5 do
      local st = w.reels[r].state
      if st == "spin" or st == "windup" then spinning[#spinning + 1] = r end
    end
    if #spinning == 0 then return after() end
    local done = 0
    for k = 1, #spinning do
      local r = spinning[k]
      W(0.25 + (k - 1) * 0.1, function()
        local rows, vals = randomRows(r)
        w.reels[r]:Land(rows, vals, function()
          FX.Sound("reel_stop")
          done = done + 1
          if done == #spinning then
            FX.StopSound(self.loopSound)
            self.loopSound = nil
            W(0.2, after)
          end
        end, 3)
      end)
    end
  end

  local function showLines(st, go)
    local hit = {}
    for k = 1, #st.wins do
      local wn = st.wins[k]
      local line = G.LINES[wn.line]
      for r = 1, wn.n do hit[r * 10 + line[r]] = true end
    end
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then
          if hit[r * 10 + row] then
            c.glow:SetVertexColor(SEA[1], SEA[2], SEA[3])
            c.glow:Show()
            FX.Pop(c.holder, 1.2, 1, 0.3)
          else
            c.dim:Show()
          end
        end
      end
    end
    local x = st.lineWin or st.win
    self.status:SetText(describe(st.wins, bet))
    FX.Sound(x >= 5 and "win_big" or "win_small")
    self.lightMode = "win"
    addRunning(x, 0.6)
    W(x >= 5 and 1.3 or 0.9, function() clearMarks() go() end)
  end

  ---------------------------------------------------------------- base spin
  local function baseSpin(st)
    local list = {}
    if st.hook then
      -- the reel lands without the box, then the hook drags it in
      list[#list + 1] = function(go)
        local r, row = st.hook.r, st.hook.row
        local reel = w.reels[r]
        self.status:SetText("|cff80ff90A hook snags the reel...|r")
        FX.Sound("whoosh")
        FX.Voice("bass", "splash")
        local rows, vals = {}, {}
        for k = 1, ROWS do rows[k], vals[k] = st.grid[r][k], st.vals[r][k] end
        reel:Start(0)
        W(0.5, function()
          reel:Land(rows, vals, function()
            FX.Sound("scatter3")
            local c = cell(r, row)
            local x, y = FX.Pos(c)
            FX.Shockwave(x, y, 120, 0.4, 1, 0.5)
            FX.Pop(c.holder, 1.5, 1, 0.4, Ease.outElastic)
            W(0.5, go)
          end, 2)
        end)
      end
    end
    if st.win > 0 then list[#list + 1] = function(go) showLines(st, go) end end
    if st.trigger then
      list[#list + 1] = function(go)
        for _, p in ipairs(st.scells) do
          local c = cell(p[1], p[2])
          c.glow:SetVertexColor(0.4, 1, 0.5)
          c.glow:Show()
          FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
        end
        FX.Sound("feature")
        FX.Voice("bass", "feature")
        self.status:SetText(("|cff80ff90%d TACKLE BOXES!|r"):format(st.scats))
        W(1.3, function() clearMarks() go() end)
      end
    end
    chain(list, nextStep)
  end

  -- the base landing uses the grid before the hook pulled
  local function baseLand(st)
    if st.hook then
      local og, ov = {}, {}
      for r = 1, 5 do
        og[r], ov[r] = {}, {}
        for row = 1, ROWS do og[r][row], ov[r][row] = st.grid[r][row], st.vals[r][row] end
      end
      -- show something other than the box where the hook will pull
      og[st.hook.r][st.hook.row] = G.PAYING[8]
      st.orig, st.origVals = og, ov
    end
    landGrid(st, function() baseSpin(st) end)
  end

  ---------------------------------------------------------------- modifiers
  local function mods(st)
    local function begin()
      local list = st.mods.list
      if #list == 0 then return nextStep() end
      local names = {}
      for _, k in ipairs(list) do
        names[#names + 1] = k == "spins" and ("+%d Spins"):format(st.mods.extra) or MOD_TEXT[k]
      end
      FX.Sound("drum")
      self:ShowOverlay("MODIFIERS", "|cffffffff" .. table.concat(names, "\n") .. "|r", SEA, "added to the free spins")
      W(0.4, function() FX.Sound("collect") end)
      W(2.6, function() self:HideOverlay() W(0.2, nextStep) end)
    end
    if res.bought then settle(begin) else begin() end
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    w.fs = { n = 0, left = st.spins, wilds = st.wilds, level = st.level }
    self:Tint(0.75, 1, 1.15, SEA)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("bass", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    self:ShowOverlay("FREE SPINS", ("|cffffffff%d SPINS|r"):format(st.spins), SEA, "every Nat Pagle reels in every fish")
    self:RefreshBass(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    w.fs.n = st.n
    w.fs.left = st.left - st.retrigger
    self:RefreshBass(S())
    FX.Sound("spin_start")
    self:BassStartReels()
    -- land the reels as they fell, before dynamite or a bazooka changed them
    if st.event then
      local og, ov = {}, {}
      for r = 1, 5 do
        og[r], ov[r] = {}, {}
        for row = 1, ROWS do og[r][row], ov[r][row] = st.grid[r][row], st.vals[r][row] end
      end
      for _, p in ipairs(st.event.cells) do
        og[p[1]][p[2]] = st.event.kind == "dynamite" and G.PAYING[7] or G.PAYING[9]
        ov[p[1]][p[2]] = nil
      end
      st.orig, st.origVals = og, ov
    end
    landGrid(st, function()
      local list = {}
      if st.event then
        list[#list + 1] = function(go)
          local dyn = st.event.kind == "dynamite"
          self.status:SetText(dyn and "|cffff9040DYNAMITE!|r |cffaaaaaaNat Pagle jumps in.|r" or "|cffff9040BAZOOKA!|r |cffaaaaaaThe water fills with fish.|r")
          FX.Voice("bass", "boom")
          FX.Shake(self.content, 7, 0.4)
          for k, p in ipairs(st.event.cells) do
            W((k - 1) * 0.15, function()
              local c = cell(p[1], p[2])
              local x, y = FX.Pos(c)
              FX.Shockwave(x, y, 110, 1, 0.6, 0.2)
              FX.Sparkles(x, y, 14, 60, 1, 0.7, 0.3)
              setBassCell(c, { sym = st.grid[p[1]][p[2]], val = st.vals[p[1]][p[2]] })
              FX.Pop(c.holder, 1.5, 1, 0.4, Ease.outElastic)
              FX.Sound("splash")
            end)
          end
          W(#st.event.cells * 0.15 + 0.6, go)
        end
      end
      if st.lineWin > 0 then list[#list + 1] = function(go) showLines(st, go) end end
      if st.collect > 0 then
        list[#list + 1] = function(go)
          -- every Nat reels in every fish
          local big = w.big
          local sum = 0
          big.text:SetText("")
          big:SetAlpha(0)
          big:Show()
          FX.Fade(big, 0, 1, 0.15)
          local nats, fish = {}, {}
          for r = 1, 5 do
            for row = 1, ROWS do
              if st.grid[r][row] == WILD then nats[#nats + 1] = cell(r, row) end
              if st.grid[r][row] == FISH then fish[#fish + 1] = { cell(r, row), st.vals[r][row] } end
            end
          end
          for _, c in ipairs(nats) do
            c.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
            c.glow:Show()
            FX.Pop(c.holder, 1.4, 1, 0.35)
          end
          FX.Voice("bass", "reel")
          local k = 0
          for _, nat in ipairs(nats) do
            for _, f in ipairs(fish) do
              k = k + 1
              local delay = (k - 1) * 0.14
              W(delay, function()
                FX.Pop(f[1].holder, 1.3, 1, 0.25)
                self:FlyCoin(f[1], nat, 0, function()
                  sum = sum + f[2] * st.mult
                  big.text:SetText(colorText(GOLD, compact(G.Payout(sum, bet))))
                  FX.Pop(big, 1.2, 1, 0.2)
                  FX.Sound("coin")
                end, fishColor(f[2]))
              end)
            end
          end
          W(min(k, 16) * 0.14 + 0.8, function()
            local x, y = FX.Pos(big)
            FX.Shockwave(x, y, 200, SEA[1], SEA[2], SEA[3])
            FX.Sound("collect")
            if st.mult > 1 then self.status:SetText(("|cffffd100CATCH x%d!|r"):format(st.mult)) end
            addRunning(st.collect, 0.8)
            if st.collect >= 50 then FX.Voice("bass", "bigwin") end
            W(1.0, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) go() end)
          end)
        end
      end
      if st.wildsHere > 0 then
        list[#list + 1] = function(go)
          -- the Nat Pagles count towards the next level
          w.fs.wilds = st.wilds
          FX.Sound("candle")
          self:RefreshBass(S())
          local m = w.header.meter
          for k = st.wildsBefore + 1, min(12, st.wilds) do FX.Pop(m.pips[k], 1.8, 1, 0.3) end
          if st.levelUp then
            w.fs.level = st.level
            w.fs.left = st.left
            FX.Sound("freespins")
            FX.Voice("bass", "feature")
            FX.Shake(self.content, 8, 0.5)
            self:ShowOverlay(("+%d FREE SPINS"):format(st.retrigger), ("|cffffffffCATCH x%d|r"):format(G.LEVEL_MULT[st.level]), LEVEL_COL[st.level], "every 4th Nat Pagle levels up")
            self:RefreshBass(S())
            W(2.2, function() self:HideOverlay() W(0.2, go) end)
          else
            W(0.4, go)
          end
        end
      end
      chain(list, nextStep)
    end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("bass", "bigwin") end)
    self:ShowOverlay("FREE SPINS WIN", "", SEA, ("%d free spins - catch x%d"):format(st.spins, G.LEVEL_MULT[st.level]))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        w.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshBass(S())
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
      baseLand(st)
    elseif t == "bought" then
      self.status:SetText("|cffffd100Free Spins bought|r")
      W(0.4, nextStep)
    elseif t == "mods" then
      mods(st)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 5,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
