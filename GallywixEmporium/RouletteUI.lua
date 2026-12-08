-- Steamwheedle Roulette: the wheel, the betting layout, paytable and playback.
-- It sits in the shared cabinet built by UI.lua; SPIN spins the wheel.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.RouletteEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, cos, pi, random = math.floor, math.min, math.max, math.sin, math.cos, math.pi, math.random

local TAU = pi * 2
local NP = #G.WHEEL
local STEP = TAU / NP
local WHEEL_D = 196
local R_NUM = WHEEL_D * 0.415
local R_TRACK = WHEEL_D * 0.47
local R_POCKET = WHEEL_D * 0.37
local REDC = { 0.85, 0.12, 0.1 }
local BLACKC = { 0.12, 0.12, 0.14 }
local GREENC = { 0.1, 0.6, 0.25 }
local GOLDC = { 1, 0.82, 0.3 }
local FELT = { 0.06, 0.32, 0.16 }
local CHIPC = { 0.95, 0.3, 0.2 }   -- the player's chips: goblin red
local PAYC = { 0.25, 0.55, 1 }     -- the house pays in blue
local COLORS = { red = REDC, black = BLACKC, green = GREENC }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function numText(n)
  local c = G.Color(n)
  return colorText(c == "black" and { 0.85, 0.85, 0.9 } or (c == "red" and { 1, 0.35, 0.3 } or { 0.3, 1, 0.5 }), tostring(n))
end

-- pocket i sits at a clockwise angle (i - 1) * STEP from the top of the wheel art
local function pocketAngle(i) return (i - 1) * STEP end
local POCKET_OF = {}
for i, n in ipairs(G.WHEEL) do POCKET_OF[n] = i end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function newSpot(parent, w, h, label, key, col)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = tex(b, "BACKGROUND")
  b.bg:SetColorTexture(col[1], col[2], col[3], 0.95)
  b.bg:SetPoint("TOPLEFT", 1, -1)
  b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
  b.edge = tex(b, "BORDER")
  b.edge:SetColorTexture(0.9, 0.8, 0.5, 0.35)
  b.edge:SetAllPoints()
  b.glow = tex(b, "OVERLAY", "tileglow", "ADD")
  b.glow:SetPoint("TOPLEFT", -6, 6)
  b.glow:SetPoint("BOTTOMRIGHT", 6, -6)
  b.glow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
  b.glow:Hide()
  -- the bet: a little stack of chips that drops onto the spot
  b.chip = CreateFrame("Frame", nil, b)
  b.chip:SetSize(20, 20)
  b.chip:SetPoint("CENTER", 0, 1)
  b.chip:SetFrameLevel(b:GetFrameLevel() + 3)
  for k = 1, 3 do
    local c = tex(b.chip, "OVERLAY", "chip", nil, k)
    c:SetSize(18, 18)
    c:SetPoint("CENTER", 0, (k - 1) * 2)
    c:SetVertexColor(CHIPC[1] * (0.85 + k * 0.05), CHIPC[2] * (0.85 + k * 0.05), CHIPC[3] * (0.85 + k * 0.05))
  end
  b.chip:Hide()
  b.t = text(b, label:match("^%d+$") and MORPH or FRIZ, label:match("^%d+$") and 12 or 9, "OUTLINE")
  b.t:SetPoint("CENTER")
  b.t:SetText(label)
  b.key = key
  b:SetScript("OnClick", function() UI:RoulettePick(key) end)
  b:SetScript("OnEnter", function(self)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(G.BetLabel(key))
      GameTooltip:AddLine(("Pays %d to 1"):format(G.BetX(key) - 1), 1, 0.82, 0.3)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

function UI:BuildRoulette(parent)
  local o = { spots = {}, nums = {}, recent = {}, bet = "red", chips = { red = true }, theta = 0, beta = 0, wv = 0.35, bv = 0, ballR = R_TRACK }
  self.roulette = o
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  o.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.5, 0.2, 0.15)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", -30, 0)
  o.header = hd
  -- take every chip off the layout
  hd.clear = skinButton(hd, "CLEAR", 56, 18, function() UI:RouletteClear() end, { 0.4, 0.12, 0.1 })
  hd.clear:SetPoint("RIGHT", -6, 0)

  -- the wheel, on felt
  local felt = CreateFrame("Frame", nil, stage)
  felt:SetSize(FRAME_W - 70, WHEEL_D + 14)
  felt:SetPoint("TOP", 0, -134)
  local fbg = tex(felt, "BACKGROUND", "felt")
  fbg:SetVertexColor(FELT[1] * 1.3, FELT[2] * 1.3, FELT[3] * 1.3)
  fbg:SetAllPoints()
  local trim = tex(felt, "BORDER")
  trim:SetColorTexture(0.75, 0.58, 0.25, 0.9)
  trim:SetPoint("TOPLEFT", -2, 2)
  trim:SetPoint("BOTTOMRIGHT", 2, -2)
  trim:SetDrawLayer("BACKGROUND", -1)
  local glow = tex(felt, "BACKGROUND", "tileglow", "ADD", 1)
  glow:SetPoint("CENTER")
  glow:SetSize(WHEEL_D + 60, WHEEL_D + 60)
  glow:SetVertexColor(1, 0.6, 0.2)
  o.windowGlow = glow
  o.window = felt
  local wheel = CreateFrame("Frame", nil, felt)
  wheel:SetSize(WHEEL_D, WHEEL_D)
  wheel:SetPoint("CENTER")
  o.wheel = wheel
  o.rim = tex(wheel, "BACKGROUND", "ring", "ADD")
  o.rim:SetPoint("TOPLEFT", -8, 8)
  o.rim:SetPoint("BOTTOMRIGHT", 8, -8)
  o.rim:SetVertexColor(1, 0.78, 0.35)
  o.rim:SetAlpha(0.7)
  o.disc = tex(wheel, "ARTWORK", "roulette_wheel")
  o.disc:SetAllPoints()
  -- the winning pocket lights up, and the light turns with the wheel
  o.pocketGlow = tex(wheel, "ARTWORK", "glow", "ADD", 3)
  o.pocketGlow:SetSize(30, 30)
  o.pocketGlow:SetVertexColor(1, 0.85, 0.4)
  o.pocketGlow:Hide()
  o.turret = tex(wheel, "ARTWORK", "roulette_turret", nil, 4)
  o.turret:SetSize(WHEEL_D * 0.36, WHEEL_D * 0.36)
  o.turret:SetPoint("CENTER")
  for i, n in ipairs(G.WHEEL) do
    local t = text(wheel, MORPH, 9, "OUTLINE")
    t:SetText(tostring(n))
    o.nums[i] = t
  end
  o.ballShadow = tex(wheel, "OVERLAY", "glow", nil, 3)
  o.ballShadow:SetSize(14, 14)
  o.ballShadow:SetVertexColor(0, 0, 0, 0.75)
  o.ball = tex(wheel, "OVERLAY", "glow", "ADD", 4)
  o.ball:SetSize(18, 18)
  o.ball:SetVertexColor(1, 0.95, 0.8, 0.6)
  o.ballCore = tex(wheel, "OVERLAY", "ball", nil, 5)
  o.ballCore:SetSize(9, 9)
  o.bounce = 0
  -- the number that came up, big, beside the wheel
  o.resultBox = CreateFrame("Frame", nil, felt)
  o.resultBox:SetSize(70, 40)
  o.resultBox:SetPoint("RIGHT", wheel, "LEFT", -14, 0)
  o.result = text(o.resultBox, MORPH, 30, "THICKOUTLINE")
  o.result:SetPoint("CENTER")
  o.recentLabel = text(felt, FRIZ, 9, "OUTLINE")
  o.recentLabel:SetPoint("LEFT", wheel, "RIGHT", 22, 30)
  o.recentLabel:SetText("|cffccccccLAST NUMBERS|r")
  -- the last numbers as chips, newest first, two rows of four
  o.recentChips = {}
  for i = 1, 8 do
    local c = CreateFrame("Frame", nil, felt)
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", o.recentLabel, "BOTTOMLEFT", ((i - 1) % 4) * 26, -6 - floor((i - 1) / 4) * 27)
    c.bg = tex(c, "ARTWORK", "chip")
    c.bg:SetAllPoints()
    c.t = text(c, MORPH, 10, "OUTLINE")
    c.t:SetPoint("CENTER", 0, 0)
    c:Hide()
    o.recentChips[i] = c
  end

  -- the layout: 0, then 12 columns of 3, then the column bets; dozens and even-money below
  local board = CreateFrame("Frame", nil, stage)
  local CW, CH = 32, 24
  board:SetSize(CW * 14, CH * 5 + 4)
  board:SetPoint("TOP", felt, "BOTTOM", 0, -8)
  o.board = board
  local bbg = tex(board, "BACKGROUND")
  bbg:SetColorTexture(FELT[1], FELT[2], FELT[3], 1)
  bbg:SetPoint("TOPLEFT", -6, 6)
  bbg:SetPoint("BOTTOMRIGHT", 6, -6)
  local zero = newSpot(board, CW, CH * 3, "0", "n0", GREENC)
  zero:SetPoint("TOPLEFT", 0, 0)
  o.spots.n0 = zero
  for col = 1, 12 do
    for row = 1, 3 do
      local n = (col - 1) * 3 + (4 - row)
      local b = newSpot(board, CW, CH, tostring(n), "n" .. n, COLORS[G.Color(n)])
      b:SetPoint("TOPLEFT", col * CW, -(row - 1) * CH)
      o.spots["n" .. n] = b
    end
  end
  for row = 1, 3 do
    local key = "c" .. (4 - row)
    local b = newSpot(board, CW, CH, "2:1", key, FELT)
    b:SetPoint("TOPLEFT", 13 * CW, -(row - 1) * CH)
    o.spots[key] = b
  end
  for d = 1, 3 do
    local key = "d" .. d
    local b = newSpot(board, CW * 4, CH, G.OUTSIDE[key].label, key, FELT)
    b:SetPoint("TOPLEFT", CW + (d - 1) * CW * 4, -3 * CH - 2)
    o.spots[key] = b
  end
  local even = { { "low", FELT }, { "even", FELT }, { "red", REDC }, { "black", BLACKC }, { "odd", FELT }, { "high", FELT } }
  for k, e in ipairs(even) do
    local b = newSpot(board, CW * 2, CH, G.OUTSIDE[e[1]].label, e[1], e[2])
    b:SetPoint("TOPLEFT", CW + (k - 1) * CW * 2, -4 * CH - 4)
    o.spots[e[1]] = b
  end

  self:BuildRoulettePaytable(parent)
  self:RouletteShowChips()
  self:PlaceRoulette()
end

function UI:BuildRoulettePaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_roulette")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff8060STEAMWHEEDLE ROULETTE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.12, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local rows = {
    { "A single number (0 to 36)", 36 },
    { "Red or black", 2 }, { "Odd or even", 2 }, { "1 to 18 or 19 to 36", 2 },
    { "A dozen (1st, 2nd or 3rd 12)", 3 }, { "A column (2:1 at the row's end)", 3 },
  }
  p.rows = {}
  for i, r in ipairs(rows) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 110, 18)
    row:SetPoint("TOP", 0, -56 - (i - 1) * 20)
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT")
    row.name:SetText(r[1])
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT")
    row.x = r[2]
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, -56 - #rows * 20 - 8)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.roulette.paytable = p
end

function UI:ToggleRoulettePaytable()
  local p = self.roulette.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Wins for your current bet of " .. ns.Money(bet) .. " (your bet back included)")
  for _, row in ipairs(p.rows) do row.pays:SetText(("%d to 1   %s"):format(row.x - 1, compact(row.x * bet))) end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PLAYS", "ff8060", {
      "Click spots on the layout to place chips (up to " .. G.MAX_CHIPS .. ", one per spot; click again to take one off), then SPIN. Each chip is one bet, so 3 chips cost 3x your bet, and every chip that wins is paid. The chips go out with your seed commitment, so they can't move after the ball drops.",
      "With several chips the house caps the bet per chip so all of them together can't win more than one chip's 36x at its max bet.",
      "European wheel: 37 pockets, one |cff40ff60zero|r. Zero loses every bet except a straight bet on 0.",
    } },
    UI.RulesNumbers("36", "97.3%", "the real single-zero edge on every bet"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- draw the chips that are on the layout (o.chips) and remember them as the mode
function UI:RouletteShowChips()
  local o = self.roulette
  local keys = {}
  for k in pairs(o.chips) do keys[#keys + 1] = k end
  o.bet = #keys > 0 and G.CleanMode(table.concat(keys, ",")) or ""
  for k, b in pairs(o.spots) do
    local on = o.chips[k] == true
    b.glow:SetShown(on)
    b.chip:SetShown(on)
    b.chip:SetAlpha(1)
    b.t:SetAlpha(on and 0.35 or 1)
  end
  self:RefreshRoulette(S())
end

-- click a spot: put a chip on it, or take it back off
function UI:RoulettePick(key)
  local o = self.roulette
  if not o then return end
  if self.playing or self.awaiting then return end
  key = G.CleanSpot(key)
  if not key then return end
  if o.chips[key] then
    o.chips[key] = nil
    FX.Sound("chips_sweep")
  else
    local n = 0
    for _ in pairs(o.chips) do n = n + 1 end
    if n >= G.MAX_CHIPS then
      self.status:SetText(("|cffff8060%d chips is the most a spin takes. Click one to take it off.|r"):format(G.MAX_CHIPS))
      FX.Sound("click")
      return
    end
    o.chips[key] = true
    FX.Sound("chip")
  end
  self:RouletteShowChips()
  local spot = o.spots[key]
  if spot and o.chips[key] then FX.Pop(spot.chip, 1.8, 1, 0.3, Ease.outBounce or Ease.outBack) end
  if self.Refresh then self:Refresh() end
end

function UI:RouletteClear()
  local o = self.roulette
  if not o or self.playing or self.awaiting then return end
  o.chips = {}
  FX.Sound("chips_sweep")
  self:RouletteShowChips()
  if self.Refresh then self:Refresh() end
end

function UI:RouletteEmpty() return not self.roulette or next(self.roulette.chips) == nil end
function UI:RouletteMode() return self.roulette and self.roulette.bet ~= "" and self.roulette.bet or "red" end

function UI:RefreshRoulette(s)
  local o = self.roulette
  if not o then return end
  local spots = o.bet ~= "" and G.Spots(o.bet) or {}
  if #spots == 0 then
    o.header.mid:SetText("|cffffd0a0YOUR CHIPS|r  |cffaaaaaaclick the layout to place chips|r")
  elseif #spots == 1 then
    o.header.mid:SetText(("|cffffd0a0YOUR BET|r  |cffffffff%s|r  |cffaaaaaapays %d to 1|r"):format(G.BetLabel(spots[1]), G.BetX(spots[1]) - 1))
  else
    local names = {}
    for i, k in ipairs(spots) do if i <= 3 then names[i] = G.BetLabel(k):gsub("^Number ", "") end end
    o.header.mid:SetText(("|cffffd0a0%d CHIPS|r  |cffffffff%s%s|r  |cffaaaaaacost %dx, top win %dx|r"):format(#spots,
      table.concat(names, ", "), #spots > 3 and ", ..." or "", #spots, G.MaxWinX(o.bet)))
  end
  for i, c in ipairs(o.recentChips) do
    local nn = o.recent[#o.recent + 1 - i]
    if nn then
      local col = COLORS[G.Color(nn)]
      c.bg:SetVertexColor(col[1] * 1.15 + 0.05, col[2] * 1.15 + 0.05, col[3] * 1.15 + 0.05)
      c.t:SetText(tostring(nn))
      c:SetAlpha(i == 1 and 1 or (1 - i * 0.07))
      c:Show()
    else
      c:Hide()
    end
  end
end

-- wheel and ball positions from theta (wheel turn) and beta (ball, relative to the wheel)
function UI:PlaceRoulette()
  local o = self.roulette
  o.disc:SetRotation(-o.theta)
  for i = 1, NP do
    local a = pocketAngle(i) + o.theta
    o.nums[i]:ClearAllPoints()
    o.nums[i]:SetPoint("CENTER", o.wheel, "CENTER", R_NUM * sin(a), R_NUM * cos(a))
  end
  o.turret:SetRotation(-o.theta)
  local b = o.beta + o.theta
  local r = o.ballR + (o.bounce or 0)
  for _, t in ipairs({ o.ball, o.ballCore }) do
    t:ClearAllPoints()
    t:SetPoint("CENTER", o.wheel, "CENTER", r * sin(b), r * cos(b))
  end
  o.ballShadow:ClearAllPoints()
  o.ballShadow:SetPoint("CENTER", o.wheel, "CENTER", r * 0.96 * sin(b) + 2, r * 0.96 * cos(b) - 2)
  if o.glowPocket then
    local a = pocketAngle(o.glowPocket) + o.theta
    local gr = R_POCKET + 6
    o.pocketGlow:ClearAllPoints()
    o.pocketGlow:SetPoint("CENTER", o.wheel, "CENTER", gr * sin(a), gr * cos(a))
  end
end

function UI:RouletteStartReels()
  local o = self.roulette
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("|cffccccccNo more bets!|r")
  o.result:SetText("")
  for _, b in pairs(o.spots) do b.edge:SetColorTexture(0.9, 0.8, 0.5, 0.35) end
  o.glowPocket = nil
  o.pocketGlow:Hide()
  o.bounce = 0
  self:RoulettePayout(nil)
  for k in pairs(o.chips) do
    local spot = o.spots[k]
    if spot then spot.chip:Show() spot.chip:SetAlpha(1) end
  end
  o.state = "spin"
  o.wv = 1.6
  o.bv = -9
  o.ballR = R_TRACK
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("ball_roll")
  if random() < 0.35 then FX.Voice("roulette", "nomore") end
end

function UI:RouletteAbort()
  local o = self.roulette
  if not o then return end
  if o.state == "spin" then
    o.state = "idle"
    o.bv, o.wv = 0, 0.35
    o.ballR = R_POCKET
  end
end

-- the house's payout: blue chips stacked beside a winning chip (nil clears them all;
-- first is where this stack starts in the pool, so several spots can be paid)
function UI:RoulettePayout(spot, count, first)
  local o = self.roulette
  if not spot then
    for _, c in ipairs(o.payChips or {}) do c:Hide() end
    return
  end
  o.payChips = o.payChips or {}
  first = first or 0
  for k = 1, count do
    local idx = first + k
    local c = o.payChips[idx]
    if not c then
      c = CreateFrame("Frame", nil, o.board)
      c:SetSize(18, 18)
      c.t = tex(c, "OVERLAY", "chip")
      c.t:SetAllPoints()
      c.t:SetVertexColor(PAYC[1], PAYC[2], PAYC[3])
      o.payChips[idx] = c
    end
    c:SetFrameLevel(spot:GetFrameLevel() + 4 + k)
    c:ClearAllPoints()
    c:SetPoint("CENTER", spot, "CENTER", 9, 1 + (k - 1) * 2)
    c:SetAlpha(0)
    c:Show()
    FX.Wait((k - 1) * 0.07, function()
      if not c:IsShown() then return end
      c:SetAlpha(1)
      FX.Pop(c, 1.9, 1, 0.25, Ease.outBack)
    end)
  end
end

function UI:RouletteFrame(dt)
  local o = self.roulette
  if not o or not o.stage:IsShown() then return end
  local t = FX.time or 0
  if o.glowPocket then o.pocketGlow:SetAlpha(0.55 + 0.4 * sin(t * 7)) end
  if o.state ~= "land" then
    o.beta = o.beta + o.bv * dt
    -- the wheel coasts back down to an idle turn
    if o.state ~= "spin" then o.wv = o.wv + (0.35 - o.wv) * min(1, dt * 0.8) end
  end
  o.theta = (o.theta + o.wv * dt) % TAU
  self:PlaceRoulette()
  o.windowGlow:SetAlpha(0.35 + 0.1 * sin(t * 2))
  if o.flash then
    local a = 0.5 + 0.5 * sin(t * 10)
    o.flash.glow:SetAlpha(a)
  end
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

function UI:PlayRoulette(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local o = self.roulette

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
  if o.flash then o.flash.glow:Hide() o.flash = nil end

  local st = res.steps[1]
  if o.state ~= "spin" then
    FX.Sound("spin_start")
    self:RouletteStartReels()
  end
  -- show the chips that were actually played
  local spots = st.spots or G.Spots(st.bet)
  local played = {}
  for _, k in ipairs(spots) do played[k] = true end
  if st.bet ~= o.bet then
    o.chips = played
    self:RouletteShowChips()
  end
  self:RefreshRoulette(S())
  -- the straight-up chips, for the anticipation and the big win
  local numbers = {}
  for _, k in ipairs(spots) do if k:match("^n") then numbers[#numbers + 1] = k:sub(2) end end
  local winX = {}
  for _, w in ipairs(st.wins or {}) do winX[w.bet] = w.x end
  if not st.wins and st.win > 0 then winX[spots[1]] = st.win end

  local function settle()
    -- the ball drops: ease beta onto the pocket, a few laps on, and fall inward
    o.state = "land"
    local b0 = o.beta
    local target = pocketAngle(st.pocket)
    local laps = TAU * 2
    local bt = target - TAU * math.ceil((target - b0) / TAU) - laps
    local dur = 3.2 * pace()
    local antic = false
    local clicked = 0
    -- the drop: hops off the frets (each one smaller, each with a clack)
    local HOPS = { 0.56, 0.64, 0.71, 0.77, 0.82, 0.86 }
    FX.Tween(dur, function(k)
      o.beta = b0 + (bt - b0) * k
      o.ballR = k < 0.55 and R_TRACK or (R_TRACK + (R_POCKET - R_TRACK) * min(1, (k - 0.55) / 0.35))
      o.wv = 1.6 - 1.0 * k
      o.bounce = 0
      for h = 1, #HOPS - 1 do
        local a, z = HOPS[h], HOPS[h + 1]
        if k >= a and k < z then o.bounce = sin((k - a) / (z - a) * pi) * (9 - h * 1.4) end
      end
      if #numbers > 0 and not antic and k > 0.55 then
        antic = true
        self.antSound = FX.Sound("anticipation")
        self.status:SetText(colorText(GOLDC, "Come on, " .. (#numbers <= 3 and table.concat(numbers, ", ") or "numbers") .. "..."))
      end
      if clicked < #HOPS and k >= HOPS[clicked + 1] then
        clicked = clicked + 1
        if clicked == 1 then FX.StopSound(self.loopSound) self.loopSound = nil end
        FX.Sound(clicked == #HOPS and "ball_settle" or "ball_bounce")
      end
    end, function()
      if token ~= UI.playToken then return end
      o.beta = target
      o.ballR = R_POCKET
      o.bounce = 0
      o.glowPocket = st.pocket
      o.pocketGlow:Show()
      o.state = "idle"
      o.bv = 0
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      FX.StopSound(self.loopSound)
      self.loopSound = nil
      self:PlaceRoulette()
      local nn = st.n
      o.recent[#o.recent + 1] = nn
      if #o.recent > 30 then table.remove(o.recent, 1) end
      o.result:SetText(numText(nn))
      FX.Pop(o.resultBox, 1.6, 1, 0.4, Ease.outElastic)
      local spot = o.spots["n" .. nn]
      if spot then
        spot.glow:Show()
        spot.edge:SetColorTexture(1, 1, 1, 0.9)
        o.flash = spot
      end
      self:RefreshRoulette(S())
      local col = G.Color(nn)
      local straight = winX["n" .. nn] ~= nil
      local nameCol = col == "green" and "|cff40ff60ZERO|r" or col:upper()
      -- every chip: paid in blue beside it, or raked away
      local pool, winners = 0, {}
      for _, k in ipairs(spots) do
        local betSpot = o.spots[k]
        if winX[k] then
          winners[#winners + 1] = G.BetLabel(k)
          if betSpot then
            local cnt = k:match("^n") and 8 or (G.BetX(k) >= 3 and 4 or 2)
            self:RoulettePayout(betSpot, cnt, pool)
            pool = pool + cnt
            local bx, by = FX.Pos(betSpot)
            FX.CoinBurst(bx, by, k:match("^n") and 18 or 6, k:match("^n") and 1.2 or 0.7)
          end
        elseif betSpot then
          FX.Fade(betSpot.chip, 1, 0, 0.45)
        end
      end
      if #winners < #spots then FX.Sound("chips_sweep") end
      if st.win > 0 then
        local who = #winners <= 2 and table.concat(winners, " and ") or (#winners .. " chips")
        self.status:SetText(("|cffffd060%s %s|r - %s %s %s"):format(tostring(nn), col:upper(), who, #winners == 1 and "wins" or "win", compact(G.Payout(st.win, bet))))
        FX.Sound(straight and "win_big" or "win_small")
        FX.Sound("chips_win")
        local x, y = FX.Pos(o.result)
        FX.Sparkles(x, y, straight and 30 or 12, 70, GOLDC[1], GOLDC[2], GOLDC[3])
        if straight then
          self.featureHit = true
          FX.Shake(self.content, 6, 0.5)
          FX.Voice("roulette", "feature")
          self:ShowOverlay("STRAIGHT UP!", colorText(GOLDC, tostring(nn) .. " PAYS 35 TO 1"), GOLDC)
          W(2.2, function() self:HideOverlay() end)
        end
        self.lightMode = "win"
        FX.CountUp(self.winLED.value, 0, G.Payout(st.win, bet), 0.6 * pace(), ns.Money, nil, false)
      else
        self.status:SetText(("%s %s|cffaaaaaa - %s|r"):format(numText(nn), nameCol, #spots == 1 and (G.BetLabel(spots[1]) .. " loses") or "no chip wins"))
        if random() < 0.3 then FX.Voice("roulette", "lose") end
      end
      W(st.win > 0 and (straight and 2.4 or 1.0) or 0.7, function()
        self:FinishPlay(res.steps[2], bet, win, s, balanceBefore, balanceAfter, W)
      end)
    end, Ease.outCubic)
  end
  local elapsed = GetTime() - (self.spinStarted or GetTime())
  W(max(0.3, 1.0 - elapsed), settle)
end
