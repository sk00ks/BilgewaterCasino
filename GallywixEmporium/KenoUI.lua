-- Tinker Town Keno: the 80-number board, marking, the draw, paytable and playback.
-- It sits in the shared cabinet built by UI.lua; SPIN draws 20 balls.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.KenoEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = 10, 8
local CW, CH = 43, 27
local RAIL_D = 19
-- lottery-ball colours by tens, like a real keno hopper
local BALLC = { { 0.95, 0.3, 0.25 }, { 1, 0.6, 0.2 }, { 1, 0.85, 0.25 }, { 0.45, 0.85, 0.35 },
  { 0.3, 0.75, 0.95 }, { 0.45, 0.45, 1 }, { 0.8, 0.45, 0.95 }, { 0.95, 0.5, 0.75 } }
local BASE = { 0.08, 0.14, 0.26 }
local MARK = { 1, 0.82, 0.3 }
local DRAWN = { 0.25, 0.65, 0.95 }
local HIT = { 1, 0.9, 0.35 }
local TINK = { 0.45, 0.85, 1 }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function fmtX(x) return (x == floor(x)) and tostring(x) or ("%.1f"):format(x) end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function paint(c, state)
  c.state = state
  local col = state == "hit" and HIT or (state == "drawn" and DRAWN or BASE)
  c.bg:SetColorTexture(col[1] * (state == "hit" and 0.75 or 1), col[2] * (state == "hit" and 0.6 or 1), col[3] * (state == "hit" and 0.2 or 1), 1)
  c.ring:SetShown(c.marked)
  c.daub:SetShown(c.marked and state ~= "hit")
  c.burst:SetShown(state == "hit")
  c.glow:SetShown(state == "hit")
  c.t:SetTextColor(state == "drawn" and 0.05 or 1, state == "drawn" and 0.1 or 1, state == "drawn" and 0.2 or 1)
end

function UI:BuildKeno(parent)
  local k = { cells = {}, marks = {} }
  self.keno = k
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  k.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.2, 0.4, 0.6)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  k.header = hd

  -- the pay strip for the marks you have: catches -> pays
  local strip = CreateFrame("Frame", nil, stage)
  strip:SetSize(COLS * CW, 22)
  strip:SetPoint("TOP", hd, "BOTTOM", 0, -4)
  local sbg = tex(strip, "BACKGROUND")
  sbg:SetColorTexture(0.02, 0.04, 0.08, 0.9)
  sbg:SetAllPoints()
  strip.t = text(strip, LEDF, 12, "OUTLINE")
  strip.t:SetPoint("CENTER")
  k.strip = strip

  local board = CreateFrame("Frame", nil, stage)
  board:SetSize(COLS * CW, ROWS * CH)
  board:SetPoint("TOP", strip, "BOTTOM", 0, -6)
  k.board = board
  local trim = tex(board, "BACKGROUND", nil, nil, -2)
  trim:SetColorTexture(0.7, 0.55, 0.25, 0.9)
  trim:SetPoint("TOPLEFT", -8, 8)
  trim:SetPoint("BOTTOMRIGHT", 8, -8)
  local back = tex(board, "BACKGROUND", "felt", nil, -1)
  back:SetVertexColor(0.12, 0.2, 0.42)
  back:SetPoint("TOPLEFT", -6, 6)
  back:SetPoint("BOTTOMRIGHT", 6, -6)
  local glow = tex(board, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -30, 30)
  glow:SetPoint("BOTTOMRIGHT", 30, -30)
  glow:SetVertexColor(TINK[1], TINK[2], TINK[3])
  k.windowGlow = glow
  k.window = board
  for n = 1, G.NUMBERS do
    local c = CreateFrame("Button", nil, board)
    c:SetSize(CW - 3, CH - 3)
    local col, row = (n - 1) % COLS, floor((n - 1) / COLS)
    c:SetPoint("TOPLEFT", col * CW + 1, -row * CH - 1)
    c.bg = tex(c, "BACKGROUND")
    c.bg:SetAllPoints()
    c.plate = tex(c, "BORDER", "tile_keno")
    c.plate:SetAllPoints()
    c.plate:SetAlpha(0.55)
    c.ring = tex(c, "OVERLAY", "tileglow", "ADD", 1)
    c.ring:SetPoint("TOPLEFT", -5, 5)
    c.ring:SetPoint("BOTTOMRIGHT", 5, -5)
    c.ring:SetVertexColor(MARK[1], MARK[2], MARK[3])
    c.daub = tex(c, "ARTWORK", "daub", nil, 2)
    c.daub:SetSize(CH + 2, CH + 2)
    c.daub:SetPoint("CENTER")
    c.daub:SetVertexColor(MARK[1], MARK[2] * 0.85, MARK[3] * 0.5, 0.85)
    c.burst = tex(c, "OVERLAY", "starburst", "ADD", 1)
    c.burst:SetSize(CH * 2, CH * 2)
    c.burst:SetPoint("CENTER")
    c.burst:SetVertexColor(HIT[1], HIT[2], HIT[3])
    c.glow = tex(c, "OVERLAY", "glow", "ADD", 2)
    c.glow:SetAllPoints()
    c.glow:SetVertexColor(HIT[1], HIT[2], HIT[3])
    c.t = text(c, MORPH, 13, "OUTLINE")
    c.t:SetPoint("CENTER")
    c.t:SetText(tostring(n))
    c.n = n
    c:SetScript("OnClick", function() UI:KenoToggle(n) end)
    k.cells[n] = c
    paint(c, "base")
  end

  -- the draw rail: the 20 balls roll in here as they come out of the hopper
  local rail = CreateFrame("Frame", nil, stage)
  rail:SetSize(COLS * CW, RAIL_D + 4)
  rail:SetPoint("TOP", board, "BOTTOM", 0, -10)
  local rbg = tex(rail, "BACKGROUND")
  rbg:SetColorTexture(0.02, 0.03, 0.06, 0.85)
  rbg:SetAllPoints()
  k.rail = {}
  local step = (COLS * CW - 8) / 20
  for i = 1, 20 do
    local b = CreateFrame("Frame", nil, rail)
    b:SetSize(RAIL_D, RAIL_D)
    b:SetPoint("LEFT", 4 + (i - 1) * step + (step - RAIL_D) / 2, 0)
    b.t = tex(b, "ARTWORK", "keno_ball")
    b.t:SetAllPoints()
    b.n = text(b, MORPH, 8, "")
    b.n:SetPoint("CENTER", 0, 0)
    b.n:SetTextColor(0.1, 0.1, 0.12)
    b.n:SetShadowOffset(0, 0)
    b.ring = tex(b, "OVERLAY", "tileglow", "ADD")
    b.ring:SetPoint("TOPLEFT", -5, 5)
    b.ring:SetPoint("BOTTOMRIGHT", 5, -5)
    b.ring:SetVertexColor(HIT[1], HIT[2], HIT[3])
    b:Hide()
    k.rail[i] = b
  end
  local clear = skinButton(stage, "CLEAR", 84, 22, function() UI:KenoSet({}) end, { 0.15, 0.25, 0.4 })
  clear:SetPoint("TOPLEFT", rail, "BOTTOMLEFT", 0, -8)
  local quick = skinButton(stage, "QUICK PICK", 104, 22, function() UI:KenoQuick() end, { 0.15, 0.25, 0.4 })
  quick:SetPoint("LEFT", clear, "RIGHT", 8, 0)
  k.counter = text(stage, MORPH, 15, "OUTLINE")
  k.counter:SetPoint("TOPRIGHT", rail, "BOTTOMRIGHT", 0, -10)
  k.buttons = { clear, quick }

  self:BuildKenoPaytable(parent)
  self:KenoSet(G.ParseMarks(G.DEFAULT))
end

function UI:BuildKenoPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_keno")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff80d8ffTINKER TOWN KENO PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.15, 0.25, 0.4 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  for spots = 1, G.MAX_SPOTS do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 16)
    row:SetPoint("TOP", 0, -54 - (spots - 1) * 18)
    row.name = text(row, MORPH, 11, "OUTLINE")
    row.name:SetPoint("LEFT")
    row.name:SetText(("%d spot%s"):format(spots, spots > 1 and "s" or ""))
    row.pays = text(row, LEDF, 11, "OUTLINE")
    row.pays:SetPoint("RIGHT")
    row.spots = spots
    p.rows[spots] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, -54 - G.MAX_SPOTS * 18 - 8)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.keno.paytable = p
end

function UI:ToggleKenoPaytable()
  local p = self.keno.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Catch: pay (x your bet, bet included). Your bet: " .. ns.Money(bet))
  for spots, row in ipairs(p.rows) do
    local parts = {}
    for c = 0, spots do
      local x = G.PAYS[spots][c]
      if x then parts[#parts + 1] = ("%d: %sx"):format(c, fmtX(x)) end
    end
    row.pays:SetText(table.concat(parts, "   "))
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PLAYS", "80d8ff", {
      "Click 1 to 10 numbers to mark them (or QUICK PICK), then SPIN. 20 of the 80 balls are drawn; the pay depends on how many of your marks are caught.",
      "Your marks go out with your seed commitment, so they're locked before the draw.",
    } },
    UI.RulesNumbers("5,000", "96%", "every spot count, worked out exactly"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- Marking
---------------------------------------------------------------------------

function UI:KenoSet(list)
  local k = self.keno
  if self.playing or self.awaiting then return end
  k.marks = {}
  for _, n in ipairs(list) do k.marks[n] = true end
  for n, c in ipairs(k.cells) do
    c.marked = k.marks[n] or false
    paint(c, "base")
  end
  self:RefreshKeno(S())
end

function UI:KenoList()
  local list = {}
  for n = 1, G.NUMBERS do if self.keno.marks[n] then list[#list + 1] = n end end
  return list
end

function UI:KenoToggle(n)
  local k = self.keno
  if self.playing or self.awaiting then return end
  if k.marks[n] then
    k.marks[n] = nil
  elseif #self:KenoList() < G.MAX_SPOTS then
    k.marks[n] = true
  else
    self.status:SetText("|cffff8080Ten marks is the most. Click one to unmark it.|r")
    return
  end
  FX.Sound("chip")
  local c = k.cells[n]
  if c and k.marks[n] then FX.Pop(c, 1.25, 1, 0.25, Ease.outBack) end
  local list = self:KenoList()
  self:KenoSet(list)
end

function UI:KenoQuick()
  local spots = #self:KenoList()
  if spots == 0 then spots = 6 end
  local pool, list = {}, {}
  for n = 1, G.NUMBERS do pool[n] = n end
  for i = 1, spots do
    local j = i + floor(random() * (G.NUMBERS - i + 1))
    pool[i], pool[j] = pool[j], pool[i]
    list[i] = pool[i]
  end
  FX.Sound("keno_pop")
  self:KenoSet(list)
  for _, n in ipairs(list) do FX.Pop(self.keno.cells[n], 1.3, 1, 0.3, Ease.outBack) end
end

function UI:KenoMode()
  local list = self:KenoList()
  if #list == 0 then return G.DEFAULT end
  return table.concat(list, ".")
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshKeno(s)
  local k = self.keno
  if not k then return end
  local spots = #self:KenoList()
  if spots == 0 then
    k.header.mid:SetText("|cff80d8ffMARK 1 TO 10 NUMBERS|r  |cffaaaaaathen SPIN|r")
    k.strip.t:SetText("|cffaaaaaano marks: SPIN plays the house pick|r")
  else
    k.header.mid:SetText(("|cff80d8ff%d SPOT%s|r  |cffaaaaaa20 balls drawn from 80|r"):format(spots, spots > 1 and "S" or ""))
    local parts = {}
    for c = 0, spots do
      local x = G.PAYS[spots][c]
      if x then
        if k.catch == c then
          parts[#parts + 1] = ("|cff60ff70> Catch %d %sx <|r"):format(c, fmtX(x))
        else
          parts[#parts + 1] = ("|cffccccccCatch %d|r |cffffd060%sx|r"):format(c, fmtX(x))
        end
      end
    end
    k.strip.t:SetText(table.concat(parts, "   "))
  end
  if not self.playing then k.counter:SetText(("|cffffd060%d|r|cffaaaaaa / 10 marked|r"):format(spots)) end
end

function UI:KenoStartReels()
  local k = self.keno
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("|cff80d8ffThe hopper's spinning...|r")
  for _, c in ipairs(k.cells) do paint(c, "base") end
  for _, b in ipairs(k.rail) do b:Hide() end
  k.catch = nil
  k.drawing = true
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("keno_blower")
end

function UI:KenoAbort()
  local k = self.keno
  if not k then return end
  k.drawing = false
  FX.StopSound(self.loopSound)
  for _, c in ipairs(k.cells) do paint(c, "base") end
  for _, b in ipairs(k.rail) do b:Hide() end
end

function UI:KenoFrame(dt)
  local k = self.keno
  if not k or not k.stage:IsShown() then return end
  local t = FX.time or 0
  k.windowGlow:SetAlpha((k.drawing and 0.55 or 0.3) + 0.12 * sin(t * (k.drawing and 9 or 2)))
  for _, c in ipairs(k.cells) do
    if c.state == "hit" then
      c.glow:SetAlpha(0.5 + 0.4 * sin(t * 8 + c.n))
      c.burst:SetRotation(t * 0.8 + c.n)
      c.burst:SetAlpha(0.45 + 0.2 * sin(t * 5 + c.n))
    end
    if c.marked then c.ring:SetAlpha(0.55 + 0.25 * sin(t * 3)) end
  end
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

function UI:PlayKeno(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local k = self.keno

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local st = res.steps[1]
  -- show the marks that were actually played
  k.marks = {}
  for _, m in ipairs(st.marks) do k.marks[m] = true end
  for nn, c in ipairs(k.cells) do c.marked = k.marks[nn] or false end
  if not k.drawing then
    FX.Sound("spin_start")
    self:KenoStartReels()
  end
  self:RefreshKeno(S())

  local hits, i = 0, 0
  local gap = 0.16
  local function nextBall()
    if token ~= UI.playToken then return end
    i = i + 1
    local ball = st.drawn[i]
    if not ball then
      k.drawing = false
      FX.StopSound(self.loopSound)
      self.loopSound = nil
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local x = st.win
      if x > 0 then
        self.status:SetText(("|cffffd060Caught %d of %d|r - %s"):format(hits, st.spots, compact(G.Payout(x, bet))))
        local big = x >= 50
        FX.Sound(big and "win_big" or "win_small")
        FX.Sound("chips_win")
        local cx, cy = FX.Pos(k.counter)
        FX.CoinBurst(cx, cy, big and 20 or 8, big and 1.2 or 0.7)
        if big then
          self.featureHit = true
          FX.Shake(self.content, 6, 0.5)
          FX.Voice("keno", "feature")
          self:ShowOverlay(("CAUGHT %d OF %d!"):format(hits, st.spots), colorText(HIT, fmtX(x) .. "x THE BET"), TINK)
        end
        self.lightMode = "win"
        FX.CountUp(self.winLED.value, 0, G.Payout(x, bet), 0.6 * pace(), ns.Money, nil, false)
        W(big and 2.4 or 1.0, function()
          if big then self:HideOverlay() end
          self:FinishPlay(res.steps[2], bet, win, s, balanceBefore, balanceAfter, W)
        end)
      else
        self.status:SetText(("|cffaaaaaaCaught %d of %d - no pay|r"):format(hits, st.spots))
        if hits == 0 and st.spots >= 4 and random() < 0.5 then FX.Voice("keno", "lose") end
        W(0.6, function() self:FinishPlay(res.steps[2], bet, win, s, balanceBefore, balanceAfter, W) end)
      end
      return
    end
    local c = k.cells[ball]
    -- the ball rolls onto the rail
    local rb = k.rail[i]
    if rb then
      local col = BALLC[floor((ball - 1) / 10) + 1]
      rb.t:SetVertexColor(col[1], col[2], col[3])
      rb.n:SetText(tostring(ball))
      rb.ring:SetShown(k.marks[ball] or false)
      rb:Show()
      FX.Pop(rb, 1.8, 1, 0.3, Ease.outBack)
    end
    if k.marks[ball] then
      hits = hits + 1
      k.catch = hits
      paint(c, "hit")
      FX.Pop(c, 1.4, 1, 0.35, Ease.outElastic)
      local x, y = FX.Pos(c)
      FX.Sparkles(x, y, 10 + hits * 2, 45, HIT[1], HIT[2], HIT[3])
      if hits >= 4 then FX.Shockwave(x, y, 50 + hits * 8, HIT[1], HIT[2], HIT[3]) end
      FX.Sound("keno_hit" .. min(6, hits))
      self:RefreshKeno(S())
    else
      paint(c, "drawn")
      FX.Pop(c, 1.15, 1, 0.2)
      FX.Sound("keno_pop")
    end
    k.counter:SetText(("|cffaaaaaaball|r |cffffffff%d|r|cffaaaaaa/20   caught|r |cffffd060%d|r"):format(i, hits))
    -- slow down near the end when one more catch would pay more
    local nextPay = G.PAYS[st.spots][hits + 1]
    local tense = i >= 16 and nextPay and nextPay >= 15
    if tense and i == 16 then self.antSound = FX.Sound("anticipation") end
    if tense and i == 16 then self.status:SetText("|cff80d8ffOne more catch pays " .. fmtX(nextPay) .. "x...|r") end
    W(tense and 0.45 or gap, nextBall)
  end
  local elapsed = GetTime() - (self.spinStarted or GetTime())
  W(max(0.2, 0.6 - elapsed), nextBall)
end
