-- Grim Guzzler Dice: Hi-Lo and Deathroll at the tavern table, paytable and playback.
-- It sits in the shared cabinet built by UI.lua; SPIN rolls.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.DiceEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, random, pi = math.floor, math.min, math.max, math.sin, math.random, math.pi

local ALE = { 1, 0.7, 0.25 }
local WIN = { 0.4, 1, 0.45 }
local LOSE = { 1, 0.35, 0.3 }
local HOUSE = { 0.9, 0.5, 0.3 }
local YOU = { 0.5, 0.8, 1 }
local LOG_LINES = 9

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function fmtX(x) return (("%.3f"):format(x):gsub("0+$", ""):gsub("%.$", "")) end
local function commas(n)
  local s = tostring(n)
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then return s end
  end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildDice(parent)
  local d = { kind = "hilo", over = true, line = 50, start = 1000, log = {} }
  self.dice = d
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  d.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.55, 0.3, 0.12)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  d.header = hd

  -- the table top: the big roll on the left, the roll log on the right
  local top = CreateFrame("Frame", nil, stage)
  top:SetSize(FRAME_W - 70, 190)
  top:SetPoint("TOP", hd, "BOTTOM", 0, -6)
  local trim = tex(top, "BACKGROUND", nil, nil, -2)
  trim:SetColorTexture(0.7, 0.5, 0.2, 0.9)
  trim:SetPoint("TOPLEFT", -3, 3)
  trim:SetPoint("BOTTOMRIGHT", 3, -3)
  local wood = tex(top, "BACKGROUND", "tile_dice", nil, -1)
  wood:SetAllPoints()
  wood:SetVertexColor(0.8, 0.65, 0.5)
  d.top = top
  local glow = tex(top, "BACKGROUND", "tileglow", "ADD", 1)
  glow:SetPoint("TOPLEFT", -20, 20)
  glow:SetPoint("BOTTOMRIGHT", 20, -20)
  glow:SetVertexColor(ALE[1], ALE[2], ALE[3])
  d.windowGlow = glow
  d.window = top
  d.rollBox = CreateFrame("Frame", nil, top)
  d.rollBox:SetSize(190, 120)
  d.rollBox:SetPoint("LEFT", 20, 6)
  -- the cup, and the two dice it throws across the table
  d.cup = CreateFrame("Frame", nil, top)
  d.cup:SetSize(40, 60)
  d.cup:SetPoint("TOPLEFT", 10, -10)
  d.cup.t = tex(d.cup, "ARTWORK", "dice_cup")
  d.cup.t:SetAllPoints()
  d.dice = {}
  for i = 1, 2 do
    local f = CreateFrame("Frame", nil, top)
    f:SetSize(26, 26)
    f:SetFrameLevel(top:GetFrameLevel() + 5)
    f.t = tex(f, "ARTWORK", "die" .. (i == 1 and 6 or 4))
    f.t:SetAllPoints()
    f.shadow = tex(f, "BACKGROUND", "glow")
    f.shadow:SetSize(30, 30)
    f.shadow:SetPoint("CENTER", 3, -4)
    f.shadow:SetVertexColor(0, 0, 0, 0.6)
    d.dice[i] = f
  end
  self:DiceRest()
  d.big = text(d.rollBox, MORPH, 44, "THICKOUTLINE")
  d.big:SetPoint("CENTER", 0, -12)
  d.big:SetText("?")
  d.sub = text(d.rollBox, FRIZ, 10, "OUTLINE")
  d.sub:SetPoint("TOP", d.big, "BOTTOM", 0, -4)
  d.logText = text(top, LEDF, 12, "OUTLINE")
  d.logText:SetPoint("TOPLEFT", top, "TOP", 10, -14)
  d.logText:SetWidth(220)
  d.logText:SetJustifyH("LEFT")
  d.logText:SetSpacing(2)

  -- the bar under the roll for Hi-Lo: where the line sits on 1-100
  local bar = CreateFrame("Frame", nil, top)
  bar:SetSize(FRAME_W - 110, 12)
  bar:SetPoint("BOTTOM", 0, 12)
  d.bar = bar
  d.barLose = tex(bar, "ARTWORK")
  d.barLose:SetColorTexture(LOSE[1] * 0.6, LOSE[2] * 0.6, LOSE[3] * 0.6, 0.9)
  d.barWin = tex(bar, "ARTWORK", nil, nil, 1)
  d.barWin:SetColorTexture(WIN[1] * 0.6, WIN[2] * 0.6, WIN[3] * 0.6, 0.9)
  d.marker = tex(bar, "OVERLAY")
  d.marker:SetColorTexture(1, 1, 1, 1)
  d.marker:SetSize(3, 20)
  d.marker:Hide()

  -- controls: the game tabs, then each game's picks
  local ctl = CreateFrame("Frame", nil, stage)
  ctl:SetSize(FRAME_W - 70, 110)
  ctl:SetPoint("TOP", top, "BOTTOM", 0, -8)
  d.ctl = ctl
  local DARK = { 0.35, 0.2, 0.08 }
  d.tabHilo = skinButton(ctl, "HI-LO", 120, 24, function() UI:DicePick({ kind = "hilo" }) end, DARK)
  d.tabHilo:SetPoint("TOPLEFT", 40, 0)
  d.tabDeath = skinButton(ctl, "DEATHROLL", 120, 24, function() UI:DicePick({ kind = "death" }) end, DARK)
  d.tabDeath:SetPoint("LEFT", d.tabHilo, "RIGHT", 10, 0)

  local hl = CreateFrame("Frame", nil, ctl)
  hl:SetAllPoints()
  d.hiloCtl = hl
  d.btnOver = skinButton(hl, "OVER", 80, 22, function() UI:DicePick({ over = true }) end, DARK)
  d.btnOver:SetPoint("TOPLEFT", 40, -36)
  d.btnUnder = skinButton(hl, "UNDER", 80, 22, function() UI:DicePick({ over = false }) end, DARK)
  d.btnUnder:SetPoint("LEFT", d.btnOver, "RIGHT", 6, 0)
  local steps = { { "-10", -10 }, { "-1", -1 }, { "+1", 1 }, { "+10", 10 } }
  local prev
  for i, sp in ipairs(steps) do
    local b = skinButton(hl, sp[1], 40, 22, function() UI:DicePick({ line = (UI.dice.line or 50) + sp[2] }) end, DARK)
    if i == 1 then b:SetPoint("TOPLEFT", 40, -66) else b:SetPoint("LEFT", prev, "RIGHT", i == 3 and 70 or 4, 0) end
    if i == 2 then d.lineText = text(hl, MORPH, 18, "OUTLINE") d.lineText:SetPoint("LEFT", b, "RIGHT", 33, 0) end
    prev = b
  end
  d.hiloInfo = text(hl, FRIZ, 11, "OUTLINE")
  d.hiloInfo:SetPoint("TOPLEFT", d.btnUnder, "TOPRIGHT", 30, -2)
  d.hiloInfo:SetJustifyH("LEFT")
  d.hiloInfo:SetSpacing(3)

  local dr = CreateFrame("Frame", nil, ctl)
  dr:SetAllPoints()
  d.deathCtl = dr
  d.startBtns = {}
  for i, n in ipairs(G.STARTS) do
    local b = skinButton(dr, commas(n), 110, 30, function() UI:DicePick({ start = n }) end, DARK)
    b:SetPoint("TOPLEFT", 40 + (i - 1) * 120, -40)
    b.n = n
    d.startBtns[i] = b
  end
  -- roll by hand: each of your rolls waits for a click (the numbers are already
  -- fixed by the seed, so this only changes the pace, never the result)
  d.handBtn = skinButton(dr, "ROLL: AUTO", 140, 30, function()
    if UI.playing or UI.awaiting then return end
    ns.db.diceByHand = not ns.db.diceByHand
    FX.Sound("click")
    UI:RefreshDice(S())
  end, DARK)
  d.handBtn:SetPoint("TOPLEFT", 40 + #G.STARTS * 120 + 10, -40)
  if UI.H.tooltip then
    UI.H.tooltip(d.handBtn, "Roll by hand", "Click ROLL (or SPIN) for each of your rolls, like /roll at the tavern. The house still rolls on its own."
      .. " Every roll is already fixed by the seed when you start, so clicking sets the pace, not the numbers.")
  end
  d.rollBtn = skinButton(d.rollBox, "ROLL", 110, 30, function() if UI.dice.waitRoll then UI.dice.waitRoll() end end, { 0.6, 0.35, 0.08 })
  d.rollBtn:SetPoint("BOTTOM", 0, -6)
  d.rollBtn:SetFrameLevel(d.rollBox:GetFrameLevel() + 10)
  d.rollBtn:Hide()
  d.deathInfo = text(dr, FRIZ, 10, "OUTLINE")
  d.deathInfo:SetPoint("TOPLEFT", 40, -78)
  d.deathInfo:SetWidth(FRAME_W - 160)
  d.deathInfo:SetJustifyH("LEFT")

  self:BuildDicePaytable(parent)
  self:DicePick({})
end

-- where the dice sit between rolls: on the table under the number
local REST = { { -20, 6 }, { 20, 2 } }
function UI:DiceRest()
  local d = self.dice
  for i, f in ipairs(d.dice) do
    f:ClearAllPoints()
    f:SetPoint("CENTER", d.rollBox, "TOP", REST[i][1], REST[i][2])
    f.t:SetRotation((i == 1 and 0.2) or -0.15)
    f:Show()
  end
end

-- the throw: out of the cup, across the felt, a couple of bounces, landing on faces
function UI:DiceThrow(dur, faces)
  local d = self.dice
  FX.Sound("dice_throw")
  local cx, cy = 30, -40                  -- the cup's mouth, from the table's top left
  for i, f in ipairs(d.dice) do
    local spin = (i == 1 and 1 or -1) * (8 + random() * 6)
    local face = 1
    FX.Tween(dur, function(k)
      -- from the cup to the rest spot, with two hops
      local hop = math.abs(sin(k * pi * 2.6)) * (1 - k) * 26
      local tx, ty = 20 + 95 + REST[i][1], -29 + REST[i][2] -- the rest spot: rollBox (left 20, 190 wide, top 29 down) top centre
      local x = cx + (tx - cx) * k
      local y = cy + (ty - cy) * k + hop
      f:ClearAllPoints()
      f:SetPoint("CENTER", d.top, "TOPLEFT", x, y)
      f.t:SetRotation(spin * (1 - k) * (1 - k))
      local nf = floor(k * 9)
      if nf ~= face then face = nf f.t:SetTexture(FX.Tex("die" .. (floor(random() * 6) + 1))) end
    end, function()
      f.t:SetTexture(FX.Tex("die" .. (faces and faces[i] or (floor(random() * 6) + 1))))
      UI:DiceRest()
    end, Ease.outQuad)
  end
end

function UI:BuildDicePaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_dice")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffb040GRIM GUZZLER DICE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.35, 0.2, 0.08 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local rows = { "o50", "o75", "o90", "o97", "u50", "u25", "u10", "u4", "d100", "d1000", "d10000" }
  p.rows = {}
  for i, call in ipairs(rows) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 110, 16)
    row:SetPoint("TOP", 0, -54 - (i - 1) * 18)
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT")
    row.pays = text(row, LEDF, 11, "OUTLINE")
    row.pays:SetPoint("RIGHT")
    row.call = call
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, -54 - #rows * 18 - 8)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.dice.paytable = p
end

function UI:ToggleDicePaytable()
  local p = self.dice.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Chance and pay (x your bet, bet included). Your bet: " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    local chance, x = G.Odds(row.call)
    row.name:SetText(G.CallLabel(row.call))
    row.pays:SetText(("%.2f%%   %sx   %s"):format(chance * 100, fmtX(x), compact(G.Payout(x, bet))))
  end
  p.rules:SetText(UI.RulesText({
    { "HI-LO", "ffb040", {
      ("A roll of 1-100. Over N wins on N+1 to 100, Under N wins on 1 to N-1 (lines %d to %d). Pays 96 / your chance in %%."):format(G.LINE_MIN, G.LINE_MAX),
    } },
    { "DEATHROLL", "ff6040", {
      "You roll 1 to the start, then you and the house take turns rolling 1 to the last roll. Whoever rolls a 1 loses. From 100 or more that is as good as a coin flip, so a win pays 1.92x.",
    } },
    UI.RulesNumbers("32", "96%", "every call"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- Picks and state
---------------------------------------------------------------------------

function UI:DicePick(t)
  local d = self.dice
  if not d or self.playing or self.awaiting then return end
  if t.kind then d.kind = t.kind end
  if t.over ~= nil then d.over = t.over end
  if t.line then d.line = max(G.LINE_MIN, min(G.LINE_MAX, t.line)) end
  if t.start then d.start = t.start end
  if next(t) then FX.Sound("click") end
  self:RefreshDice(S())
end

function UI:DiceMode()
  local d = self.dice
  if not d then return G.DEFAULT end
  if d.kind == "death" then return "d" .. d.start end
  return (d.over and "o" or "u") .. d.line
end

local function lit(b, on) if b.SetAlpha then b:SetAlpha(on and 1 or 0.55) end end

function UI:RefreshDice(s)
  local d = self.dice
  if not d then return end
  local call = self:DiceMode()
  local chance, x = G.Odds(call)
  d.header.mid:SetText(("|cffffd0a0YOUR CALL|r  |cffffffff%s|r  |cffaaaaaa%.2f%% to win, pays %sx|r"):format(G.CallLabel(call), chance * 100, fmtX(x)))
  local hilo = d.kind == "hilo"
  d.hiloCtl:SetShown(hilo)
  d.deathCtl:SetShown(not hilo)
  lit(d.tabHilo, hilo)
  lit(d.tabDeath, not hilo)
  lit(d.btnOver, d.over)
  lit(d.btnUnder, not d.over)
  for _, b in ipairs(d.startBtns) do lit(b, b.n == d.start) end
  if d.handBtn then
    d.handBtn.text:SetText(ns.db.diceByHand and "ROLL: BY HAND" or "ROLL: AUTO")
    lit(d.handBtn, ns.db.diceByHand)
  end
  d.lineText:SetText(colorText(ALE, tostring(d.line)))
  d.hiloInfo:SetText(("%s |cffffffff%d|r wins on |cffffffff%s|r\n|cffaaaaaachance|r %.0f%%   |cffaaaaaapays|r |cffffd060%sx|r"):format(
    d.over and "Over" or "Under", d.line, d.over and ((d.line + 1) .. "-100") or ("1-" .. (d.line - 1)), chance * 100, fmtX(x)))
  d.deathInfo:SetText(("From |cffffffff%s|r: you win %.2f%% of deathrolls, and a win pays |cffffd060%sx|r. You roll first; whoever rolls a 1 loses."):format(
    commas(d.start), chance * 100, fmtX(x)))
  -- the 1-100 bar
  local w = d.bar:GetWidth() or (FRAME_W - 110)
  d.bar:SetShown(hilo)
  local cut = (d.over and d.line or (d.line - 1)) / 100
  d.barLose:ClearAllPoints()
  d.barWin:ClearAllPoints()
  if d.over then
    d.barLose:SetPoint("TOPLEFT") d.barLose:SetPoint("BOTTOMLEFT") d.barLose:SetWidth(max(1, w * cut))
    d.barWin:SetPoint("TOPRIGHT") d.barWin:SetPoint("BOTTOMRIGHT") d.barWin:SetWidth(max(1, w * (1 - cut)))
  else
    d.barWin:SetPoint("TOPLEFT") d.barWin:SetPoint("BOTTOMLEFT") d.barWin:SetWidth(max(1, w * cut))
    d.barLose:SetPoint("TOPRIGHT") d.barLose:SetPoint("BOTTOMRIGHT") d.barLose:SetWidth(max(1, w * (1 - cut)))
  end
end

function UI:DiceStartReels()
  local d = self.dice
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  d.rolling = true
  d.marker:Hide()
  d.big:SetText("?")
  d.sub:SetText("")
  for _, f in ipairs(d.dice) do f:Hide() end
  FX.Sound("dice_shake")
  self.spinStarted = GetTime()
end

function UI:DiceAbort()
  local d = self.dice
  if not d then return end
  d.rolling = false
  d.waitRoll = nil
  d.rollBtn:Hide()
  d.big:SetText("?")
  d.cup.t:SetRotation(0)
  self:DiceRest()
end

function UI:DiceFrame(dt)
  local d = self.dice
  if not d or not d.stage:IsShown() then return end
  local t = FX.time or 0
  d.windowGlow:SetAlpha(0.3 + 0.1 * sin(t * 2))
  if d.rolling then
    d.tumble = (d.tumble or 0) + dt
    if d.tumble > 0.05 then
      d.tumble = 0
      d.big:SetText(colorText({ 0.8, 0.8, 0.8 }, tostring(floor(random() * (d.tumbleMax or 100)) + 1)))
    end
    d.cup.t:SetRotation(sin(t * 32) * 0.28)
  else
    d.cup.t:SetRotation(0)
  end
  if d.winZone then d.barWin:SetAlpha(0.7 + 0.3 * sin(t * 8)) else d.barWin:SetAlpha(1) end
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

function UI:PlayDice(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local d = self.dice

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
  d.waitRoll = nil
  d.rollBtn:Hide()
  if not d.rolling then self:DiceStartReels() end

  local steps = res.steps
  local doneStep = steps[#steps]
  local function finish(x, delay)
    W(delay, function() self:FinishPlay(doneStep, bet, win, s, balanceBefore, balanceAfter, W) end)
  end
  local function addLog(line)
    d.log[#d.log + 1] = line
    while #d.log > LOG_LINES do table.remove(d.log, 1) end
    d.logText:SetText(table.concat(d.log, "\n"))
  end
  local function showRoll(r, col, sub)
    d.rolling = false
    d.big:SetText(colorText(col, tostring(r)))
    d.sub:SetText(sub or "")
    FX.Pop(d.rollBox, 1.35, 1, 0.3, Ease.outBack)
  end
  local function paid(x)
    FX.Sound("chips_win")
    local bx, by = FX.Pos(d.rollBox)
    FX.CoinBurst(bx, by, x >= 10 and 20 or 8, x >= 10 and 1.2 or 0.7)
  end
  d.winZone = false

  local first = steps[1]
  if first.type == "hilo" then
    -- sync the controls to the call that was played
    d.kind, d.over, d.line = "hilo", first.over, first.line
    self:RefreshDice(S())
    d.tumbleMax = 100
    W(max(0.4, 0.9 - (GetTime() - (self.spinStarted or GetTime()))), function()
      local r = first.roll
      d.rolling = false
      self:DiceThrow(0.5 * pace())
      W(0.5, function()
      showRoll(r, first.won and WIN or LOSE, G.CallLabel(first.call))
      -- the marker runs along the bar to the roll
      local w = d.bar:GetWidth() or 1
      d.marker:Show()
      FX.Tween(0.35 * pace(), function(k)
        d.marker:ClearAllPoints()
        d.marker:SetPoint("CENTER", d.bar, "LEFT", w * (1 + (r - 1) * k - 0.5) / 100, 0)
      end, function() FX.Pop(d.rollBox, 1.15, 1, 0.2) d.winZone = first.won end, Ease.outCubic)
      addLog(("%s rolls |cffffffff%d|r (1-100): %s"):format(colorText(YOU, "You"), r, first.won and colorText(WIN, "win") or colorText(LOSE, "lose")))
      if first.won then
        local big = first.win >= 10
        self.status:SetText(("|cffffd060%d|r - %s wins %s"):format(r, G.CallLabel(first.call), compact(G.Payout(first.win, bet))))
        FX.Sound(big and "win_big" or "win_small")
        paid(first.win)
        if big then
          self.featureHit = true
          FX.Voice("dice", "feature")
          self:ShowOverlay("LONG SHOT!", colorText(ALE, G.CallLabel(first.call) .. " PAYS " .. fmtX(first.win) .. "x"), ALE)
          W(2.0, function() self:HideOverlay() end)
        end
        self.lightMode = "win"
        FX.CountUp(self.winLED.value, 0, G.Payout(first.win, bet), 0.5 * pace(), ns.Money, nil, false)
        finish(first.win, big and 2.2 or 0.9)
      else
        self.status:SetText(("|cffaaaaaa%d - %s loses|r"):format(r, G.CallLabel(first.call)))
        if random() < 0.2 then FX.Voice("dice", "lose") end
        finish(0, 0.6)
      end
      end)
    end)
    return
  end

  -- Deathroll: play the rolls one by one, quicker as the numbers shrink
  local last = steps[#steps - 1]
  d.kind, d.start = "death", first.max
  self:RefreshDice(S())
  d.antic = false
  addLog(colorText(ALE, "-- deathroll from " .. commas(first.max) .. " --"))
  local i = 0
  local clicked = {}
  local function nextRoll()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st or st.type ~= "roll" then
      local won = last.won
      if won then
        self.featureHit = true
        self.status:SetText("|cffffd060The house rolled a 1!|r You win " .. compact(G.Payout(last.win, bet)))
        FX.Sound("win_big")
        paid(last.win)
        FX.Voice("dice", "feature")
        self:ShowOverlay("THE HOUSE ROLLED A 1", colorText(WIN, "DEATHROLL WON"), WIN, ("%d rolls"):format(last.rolls))
        self.lightMode = "win"
        FX.CountUp(self.winLED.value, 0, G.Payout(last.win, bet), 0.6 * pace(), ns.Money, nil, false)
        W(2.2, function() self:HideOverlay() finish(last.win, 0.2) end)
      else
        self.status:SetText(("|cffff6040You rolled a 1.|r |cffaaaaaaDeathroll lost after %d rolls.|r"):format(last.rolls))
        FX.Voice("dice", "lose")
        finish(0, 1.0)
      end
      return
    end
    local you = st.who == "player"
    -- by hand: your roll waits for ROLL (or SPIN); autospin never waits
    if you and ns.db.diceByHand and (self.auto or 0) == 0 and not clicked[i] then
      d.rolling = false
      d.big:SetText(colorText(YOU, "?"))
      d.sub:SetText("Your roll (1-" .. commas(st.max) .. ")")
      self.status:SetText(colorText(YOU, "Your roll: click ROLL."))
      d.rollBtn:Show()
      FX.Pop(d.rollBtn, 1.25, 1, 0.25, Ease.outBack)
      d.waitRoll = function()
        d.waitRoll = nil
        d.rollBtn:Hide()
        if token ~= UI.playToken then return end
        clicked[i] = true
        FX.Sound("dice_shake")
        i = i - 1
        nextRoll()
      end
      return
    end
    d.tumbleMax = st.max
    d.rolling = true
    local dur = st.max > 100 and 0.55 or 0.4
    -- each roll: the dice go out (shorter throws once it's tense)
    self:DiceThrow(min(0.4, dur) * pace())
    W(dur, function()
      d.rolling = false
      local col = st.roll == 1 and (you and LOSE or WIN) or (you and YOU or HOUSE)
      showRoll(st.roll, col, (you and "You" or "The house") .. " (1-" .. commas(st.max) .. ")")
      addLog(("%s rolls |cffffffff%s|r (1-%s)"):format(you and colorText(YOU, "You") or colorText(HOUSE, "House"), commas(st.roll), commas(st.max)))
      if st.roll == 1 then
        FX.Shake(self.content, 6, 0.4)
        W(0.6, nextRoll)
      else
        -- tension when it gets low
        if st.roll <= 10 then
          self.status:SetText(colorText(ALE, ("Down to %d..."):format(st.roll)))
          if not d.antic then d.antic = true FX.Sound("anticipation") end
          FX.Sound("heartbeat")
        end
        W(st.roll <= 10 and 0.45 or 0.2, nextRoll)
      end
    end)
  end
  W(max(0.2, 0.6 - (GetTime() - (self.spinStarted or GetTime()))), nextRoll)
end
