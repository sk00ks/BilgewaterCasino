-- Rinling's Darkmoon Drop: the peg board (8-16 rows), the pockets, the row and risk picks,
-- paytable and playback. It sits in the shared cabinet built by UI.lua; SPIN drops a ball.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.PlinkoEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, random, pi, abs = math.floor, math.min, math.max, math.sin, math.random, math.pi, math.abs

local PURPLE = { 0.7, 0.4, 1 }
local GOLD = { 1, 0.82, 0.3 }
local BOARD_W, BOARD_H = FRAME_W - 70, 236
local TOP_PAD, POCKET_H = 22, 24
local HISTORY = 7
local DRAWN = 10 -- above this many balls, only the first ones are drawn; the rest go straight to the tally

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function fmtX(x) return (("%.2f"):format(x):gsub("0+$", ""):gsub("%.$", "")) end

-- a pocket's colour: gold in the middle, through orange, to red at the edges
local function pocketColor(k, rows)
  local t = abs(k - rows / 2) / (rows / 2)
  if t < 0.5 then
    local u = t / 0.5
    return { 1, 0.85 - 0.3 * u, 0.25 - 0.1 * u }
  end
  local u = (t - 0.5) / 0.5
  return { 1, 0.55 - 0.4 * u, 0.15 }
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildPlinko(parent)
  local saved = ns.db and ns.db.plinkoMode
  local rows, risk, balls = G.Setting(saved)
  local o = { rows = rows, risk = risk, balls = balls, pegs = {}, pockets = {}, history = {}, extraBalls = {} }
  self.plinko = o
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  o.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.45, 0.2, 0.65)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", -40, 0)
  -- BALLS: how many drop at once (left click up, right click down)
  hd.balls = skinButton(hd, "1 BALL", 82, 20, function(_, btn)
    local list, cur = G.BALLS, UI.plinko.balls
    local i = 1
    for k, v in ipairs(list) do if v == cur then i = k end end
    i = btn == "RightButton" and (i == 1 and #list or i - 1) or (i % #list + 1)
    UI:PlinkoPick({ balls = list[i] })
  end, { 0.3, 0.1, 0.45 })
  hd.balls:SetPoint("RIGHT", -4, 0)
  if hd.balls.RegisterForClicks then hd.balls:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  hd.balls:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Balls per drop", 1, 0.82, 0)
    GameTooltip:AddLine(("Drop up to %d balls at once; each costs your bet. Click for more, right-click for fewer."):format(G.BALLS_MAX), 1, 1, 1, true)
    GameTooltip:AddLine(("Every ball comes from the same committed seed, so the spin checker proves them all. Above %d balls only the first %d are drawn on the board; the rest land straight in the tally (the pay counts every one)."):format(DRAWN, DRAWN), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  hd.balls:SetScript("OnLeave", function() GameTooltip:Hide() end)
  o.header = hd

  -- the board
  local board = CreateFrame("Frame", nil, stage)
  board:SetSize(BOARD_W, BOARD_H)
  board:SetPoint("TOP", hd, "BOTTOM", 0, -6)
  local trim = tex(board, "BACKGROUND", nil, nil, -2)
  trim:SetColorTexture(0.85, 0.65, 0.25, 0.9)
  trim:SetPoint("TOPLEFT", -3, 3)
  trim:SetPoint("BOTTOMRIGHT", 3, -3)
  local back = tex(board, "BACKGROUND", "tile_plinko", nil, -1)
  back:SetAllPoints()
  back:SetVertexColor(0.4, 0.28, 0.55)
  local shade = tex(board, "BACKGROUND", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.7)
  local glow = tex(board, "BACKGROUND", "tileglow", "ADD", 1)
  glow:SetPoint("TOPLEFT", -22, 22)
  glow:SetPoint("BOTTOMRIGHT", 22, -22)
  glow:SetVertexColor(PURPLE[1], PURPLE[2], PURPLE[3])
  o.windowGlow = glow
  o.board = board
  o.window = board

  -- the chute the ball drops from
  o.chute = tex(board, "ARTWORK", "glow", "ADD")
  o.chute:SetSize(30, 30)
  o.chute:SetPoint("CENTER", board, "TOP", 0, -8)
  o.chute:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])

  -- the ball
  local ball = CreateFrame("Frame", nil, board)
  ball:SetSize(12, 12)
  ball:SetFrameLevel(board:GetFrameLevel() + 10)
  ball.t = tex(ball, "ARTWORK", "ball")
  ball.t:SetAllPoints()
  ball.t:SetVertexColor(1, 0.9, 0.55)
  ball.glow = tex(ball, "BACKGROUND", "glow", "ADD")
  ball.glow:SetPoint("TOPLEFT", -8, 8)
  ball.glow:SetPoint("BOTTOMRIGHT", 8, -8)
  ball.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  ball:Hide()
  o.ball = ball

  -- the last drops, down the right side: newest on top, biggest and brightest, each
  -- in its pocket's colour, the older ones fading out
  o.histLabel = text(board, FRIZ, 8, "OUTLINE")
  o.histLabel:SetPoint("TOPRIGHT", -8, -6)
  o.histLabel:SetText("|cffaaaaaaLAST DROPS|r")
  o.histLabel:Hide()
  o.histLines = {}
  for i = 1, HISTORY do
    local l = text(board, LEDF, i == 1 and 15 or 12, "THICKOUTLINE")
    if i == 1 then
      l:SetPoint("TOPRIGHT", o.histLabel, "BOTTOMRIGHT", 0, -3)
    else
      l:SetPoint("TOPRIGHT", o.histLines[i - 1], "BOTTOMRIGHT", 0, -4)
    end
    l:SetJustifyH("RIGHT")
    l:SetAlpha(i == 1 and 1 or max(0.25, 0.9 - (i - 2) * 0.13))
    o.histLines[i] = l
  end

  -- controls: rows and risk
  local ctl = CreateFrame("Frame", nil, stage)
  ctl:SetSize(FRAME_W - 70, 60)
  ctl:SetPoint("TOP", board, "BOTTOM", 0, -8)
  o.ctl = ctl
  local DARK = { 0.3, 0.1, 0.45 }
  local rl = text(ctl, MORPH, 11, "OUTLINE")
  rl:SetPoint("TOPLEFT", 40, -4)
  rl:SetText(colorText(GOLD, "ROWS"))
  o.minus = skinButton(ctl, "-", 30, 24, function() UI:PlinkoPick({ rows = UI.plinko.rows - 1 }) end, DARK)
  o.minus:SetPoint("TOPLEFT", 40, -22)
  o.rowsText = text(ctl, MORPH, 18, "OUTLINE")
  o.rowsText:SetPoint("LEFT", o.minus, "RIGHT", 22, 0)
  o.plus = skinButton(ctl, "+", 30, 24, function() UI:PlinkoPick({ rows = UI.plinko.rows + 1 }) end, DARK)
  o.plus:SetPoint("LEFT", o.minus, "RIGHT", 44, 0)
  local kl = text(ctl, MORPH, 11, "OUTLINE")
  kl:SetPoint("TOPLEFT", 190, -4)
  kl:SetText(colorText(GOLD, "RISK"))
  o.riskBtns = {}
  for i, r in ipairs(G.RISKS) do
    local b = skinButton(ctl, G.RISK_NAME[r]:upper(), 80, 24, function() UI:PlinkoPick({ risk = r }) end, DARK)
    b:SetPoint("TOPLEFT", 190 + (i - 1) * 86, -22)
    b.risk = r
    o.riskBtns[i] = b
  end
  o.info = text(ctl, FRIZ, 10, "OUTLINE")
  o.info:SetPoint("TOPLEFT", 40, -50)
  o.info:SetWidth(FRAME_W - 150)
  o.info:SetJustifyH("LEFT")

  self:BuildPlinkoPaytable(parent)
  self:PlinkoLayout()
  self:RefreshPlinko(S())
end

-- board geometry for a number of rows
local function geometry(rows)
  local dx = (BOARD_W - 70) / (rows + 2)
  local dy = (BOARD_H - TOP_PAD - POCKET_H - 16) / rows
  return dx, dy
end

-- where the ball sits on peg row r (1..rows) after k rights; row 0 is the chute
local function ballPos(rows, r, k)
  local dx, dy = geometry(rows)
  return (k - (r - 1) / 2) * dx, -(TOP_PAD + (r - 1) * dy) + 6
end

-- lay the pegs and pockets out for the current rows (and colour the pockets for the risk)
function UI:PlinkoLayout()
  local o = self.plinko
  local rows = o.rows
  local dx, dy = geometry(rows)
  local board = o.board
  local n = 0
  for r = 1, rows do
    for j = 0, r + 1 do
      n = n + 1
      local p = o.pegs[n]
      if not p then
        p = CreateFrame("Frame", nil, board)
        p.t = tex(p, "ARTWORK", "ui_circle")
        p.t:SetAllPoints()
        p.glow = tex(p, "BACKGROUND", "glow", "ADD")
        p.glow:SetPoint("TOPLEFT", -6, 6)
        p.glow:SetPoint("BOTTOMRIGHT", 6, -6)
        p.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        p.glow:SetAlpha(0)
        o.pegs[n] = p
      end
      local size = max(5, min(9, floor(dx * 0.25)))
      p:SetSize(size, size)
      p:ClearAllPoints()
      p:SetPoint("CENTER", board, "TOP", (j - (r + 1) / 2) * dx, -(TOP_PAD + (r - 1) * dy))
      p.t:SetVertexColor(0.95, 0.9, 1)
      p.r, p.j = r, j
      p:Show()
    end
  end
  for k = n + 1, #o.pegs do o.pegs[k]:Hide() end
  -- pockets
  local pw = dx - 2
  local t = G.TABLE[rows][o.risk]
  for k = 0, 16 do
    local pk = o.pockets[k + 1]
    if not pk then
      pk = CreateFrame("Frame", nil, board)
      -- a coloured rim around a dark face, so the number reads on top
      pk.rim = tex(pk, "BORDER", "ui_round")
      pk.rim:SetAllPoints()
      pk.bg = tex(pk, "ARTWORK", "ui_round")
      pk.bg:SetPoint("TOPLEFT", 2, -2)
      pk.bg:SetPoint("BOTTOMRIGHT", -2, 2)
      pk.glow = tex(pk, "BACKGROUND", "glow", "ADD")
      pk.glow:SetPoint("TOPLEFT", -8, 8)
      pk.glow:SetPoint("BOTTOMRIGHT", 8, -8)
      pk.glow:Hide()
      pk.label = text(pk, LEDF, 9, "OUTLINE")
      pk.label:SetPoint("CENTER", 0, 0)
      -- how many balls landed here (multi-ball drops)
      pk.count = text(pk, LEDF, 10, "THICKOUTLINE")
      pk.count:SetPoint("BOTTOM", pk, "TOP", 0, 2)
      pk.count:SetText("")
      o.pockets[k + 1] = pk
    end
    if k <= rows then
      pk:SetSize(pw, POCKET_H)
      pk:ClearAllPoints()
      pk:SetPoint("BOTTOM", board, "BOTTOM", (k - rows / 2) * dx, 8)
      local c = pocketColor(k, rows)
      pk.color = c
      pk.rim:SetVertexColor(c[1], c[2], c[3])
      pk.bg:SetVertexColor(0.1 + c[1] * 0.12, 0.03 + c[2] * 0.08, 0.14)
      pk.glow:SetVertexColor(c[1], c[2], c[3])
      local x = t[k + 1]
      local size = rows <= 12 and 11 or rows <= 14 and 10 or 9
      pk.label:SetFont(pk.label:GetFont(), size, "THICKOUTLINE")
      local light = { 0.55 + 0.45 * c[1], 0.45 + 0.55 * c[2], 0.35 + 0.65 * c[3] }
      pk.label:SetText(colorText(light, x >= 100 and tostring(floor(x)) or fmtX(x)))
      pk:Show()
    else
      pk:Hide()
    end
  end
end

-- the peg the ball strikes on row r after k rights
local function pegAt(o, r, k)
  local idx = 0
  for rr = 1, r - 1 do idx = idx + rr + 2 end
  return o.pegs[idx + k + 2]
end

function UI:BuildPlinkoPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_plinko")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffc080ffDARKMOON DROP|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.3, 0.1, 0.45 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local body = text(p, FRIZ, 9, "OUTLINE")
  body:SetPoint("TOP", 0, -54)
  body:SetWidth(FRAME_W - 80)
  body:SetJustifyH("LEFT")
  body:SetSpacing(3)
  p.body = body
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", body, "BOTTOM", 0, -10)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.plinko.paytable = p
end

function UI:TogglePlinkoPaytable()
  local p = self.plinko.paytable
  if p:IsShown() then p:Hide() return end
  local o = self.plinko
  local rows = o.rows
  p.note:SetText(("Pockets for %d rows, edge to middle (x your bet; the other side mirrors it)"):format(rows))
  local lines = {}
  for _, r in ipairs(G.RISKS) do
    local half = {}
    for k = 0, floor(rows / 2) do half[#half + 1] = fmtX(G.TABLE[rows][r][k + 1]) .. "x" end
    lines[#lines + 1] = ("|cffffd060%s|r (returns %.2f%%):  %s"):format(G.RISK_NAME[r], G.RETURN[rows][r] * 100, table.concat(half, "  "))
  end
  local odds = {}
  for k = 0, min(3, floor(rows / 2)) do
    odds[#odds + 1] = ("1 in %s"):format(compact(floor(1 / (2 * G.CHANCE[rows][k + 1]) + 0.5)))
  end
  p.body:SetText(table.concat(lines, "\n"))
  p.rules:SetText(UI.RulesText({
    { "THE DROP", "c080ff", {
      "The ball drops through the pegs. At every peg it goes left or right, 50/50, and lands in a pocket at the bottom. Each pocket pays its multiplier of your bet.",
      ("The edges pay the most and are the rarest: with %d rows, the edge pocket (either side) comes up %s, the next ones %s."):format(rows, odds[1], table.concat(odds, ", ", 2)),
      "Pick 8 to 16 rows and Low, Medium or High risk before you drop. More rows and higher risk mean bigger edges and smaller middles.",
    } },
    UI.RulesNumbers("1,000", "99%", "every row and risk"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- Picks and state
---------------------------------------------------------------------------

function UI:PlinkoPick(t)
  local o = self.plinko
  if not o or self.playing or self.awaiting then return end
  local before = o.rows .. o.risk
  local beforeBalls = o.balls
  if t.rows then o.rows = max(G.ROWS_MIN, min(G.ROWS_MAX, t.rows)) end
  if t.risk then o.risk = t.risk end
  if t.balls then o.balls = max(1, min(G.BALLS_MAX, t.balls)) end
  if o.rows .. o.risk ~= before or o.balls ~= beforeBalls then
    FX.Sound("click")
    if ns.db then ns.db.plinkoMode = self:PlinkoMode() end
    if o.rows .. o.risk ~= before then self:PlinkoLayout() end
  end
  self:Refresh()
end

function UI:PlinkoMode()
  local o = self.plinko
  if not o then return G.DEFAULT end
  return G.CleanMode(o.rows .. o.risk .. ((o.balls or 1) > 1 and ("x" .. o.balls) or ""))
end

local function lit(b, on) if b.SetAlpha then b:SetAlpha(on and 1 or 0.55) end end

function UI:RefreshPlinko(s)
  local o = self.plinko
  if not o then return end
  local rows, risk = o.rows, o.risk
  local top = G.TABLE[rows][risk][1]
  o.header.mid:SetText(("|cffd8b0ffYOUR BOARD|r  |cffffffff%d rows, %s risk|r  |cffaaaaaaedges pay %sx|r"):format(rows, G.RISK_NAME[risk], fmtX(top)))
  o.rowsText:SetText(colorText(GOLD, tostring(rows)))
  lit(o.minus, rows > G.ROWS_MIN)
  lit(o.plus, rows < G.ROWS_MAX)
  for _, b in ipairs(o.riskBtns) do lit(b, b.risk == risk) end
  local mid = G.TABLE[rows][risk][floor(rows / 2) + 1]
  o.info:SetText(("Edges |cffffd060%sx|r (1 in %s)   middle |cffffffff%sx|r   returns %.2f%%"):format(
    fmtX(top), compact(floor(1 / (2 * G.CHANCE[rows][1]) + 0.5)), fmtX(mid), G.RETURN[rows][risk] * 100)
    .. ((o.balls or 1) > DRAWN and ("\n|cffaaaaaa%d balls: only the first %d are drawn, the rest land straight in the tally. The pay and the spin check count every ball.|r"):format(o.balls, DRAWN) or ""))
  local nb = o.balls or 1
  o.header.balls.text:SetText(nb == 1 and "1 BALL" or (nb .. " BALLS"))
  o.header.balls:SetLit(nb > 1)
  o.header.balls:SetEnabled(not (self.playing or self.awaiting))
  local n = #o.history
  for i = 1, HISTORY do
    local e = o.history[n + 1 - i]
    o.histLines[i]:SetText(e and ((e.balls and ("|cffaaaaaa" .. e.balls .. " balls|r ") or "") .. colorText(e.color, fmtX(e.x) .. "x")) or "")
  end
  o.histLabel:SetShown(n > 0)
end

function UI:PlinkoStartReels()
  local o = self.plinko
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for _, pk in ipairs(o.pockets) do pk.glow:Hide() pk.count:SetText("") end
  for _, b in ipairs(o.extraBalls) do b:Hide() end
  o.ball:ClearAllPoints()
  o.ball:SetPoint("CENTER", o.board, "TOP", 0, -8)
  o.ball:Show()
  o.waiting = true
  FX.Sound("click")
  self.spinStarted = GetTime()
end

function UI:PlinkoAbort()
  local o = self.plinko
  if not o then return end
  o.waiting = false
  o.ball:Hide()
  for _, b in ipairs(o.extraBalls) do b:Hide() end
end

function UI:PlinkoFrame(dt)
  local o = self.plinko
  if not o or not o.stage:IsShown() then return end
  local t = FX.time or 0
  o.windowGlow:SetAlpha(0.3 + 0.1 * sin(t * 2))
  o.chute:SetAlpha(0.45 + 0.3 * sin(t * 4))
  if o.waiting then o.ball:SetPoint("CENTER", o.board, "TOP", sin(t * 9) * 3, -8) end
  -- struck pegs fade back
  for _, p in ipairs(o.pegs) do
    local a = p.glow:GetAlpha()
    if a > 0 then p.glow:SetAlpha(max(0, a - dt * 3)) end
  end
  for _, pk in ipairs(o.pockets) do
    if pk.glow:IsShown() then pk.glow:SetAlpha(0.55 + 0.4 * sin(t * 8)) end
  end
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

function UI:PlayPlinko(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local o = self.plinko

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
  local doneStep = res.steps[#res.steps]
  -- the board shows the setting that was played
  if o.rows ~= st.rows or o.risk ~= st.risk then
    o.rows, o.risk = st.rows, st.risk
    self:PlinkoLayout()
  end
  self:RefreshPlinko(S())
  if not o.ball:IsShown() then self:PlinkoStartReels() end
  o.waiting = false
  if st.type == "drops" then
    return self:PlayPlinkoBalls(st, doneStep, bet, win, s, balanceBefore, balanceAfter, W, token)
  end

  local rows, path = st.rows, st.path
  local t = G.TABLE[rows][st.risk]
  local top = t[1]
  local seg = (rows >= 14 and 0.1 or 0.12)
  local ball = o.ball
  local function place(x, y)
    ball:ClearAllPoints()
    ball:SetPoint("CENTER", o.board, "TOP", x, y)
  end

  -- the drop, one peg at a time
  local k, r = 0, 0
  local lastX, lastY = 0, -8
  local antic = false
  local land
  local function fall()
    if token ~= UI.playToken then return end
    r = r + 1
    if r > rows then return land() end
    local x0, y0 = lastX, lastY
    local x1, y1 = ballPos(rows, r, k)
    lastX, lastY = x1, y1
    -- down onto the next peg (straight from the chute for the first), with a little hop off the last
    FX.Tween(seg * pace(), function(q)
      local hop = r > 1 and sin(q * pi) * 5 or 0
      place(x0 + (x1 - x0) * q, y0 + (y1 - y0) * q * q + hop)
    end, function()
      if token ~= UI.playToken then return end
      local p = pegAt(o, r, k)
      if p then p.glow:SetAlpha(1) FX.Pop(p, 1.6, 1, 0.15) end
      FX.Sound("peg")
      -- it goes left or right
      if path[r] == 1 then k = k + 1 end
      -- near the bottom with an edge pocket still in reach: hold your breath
      if not antic and r == rows - 2 then
        local best = 0
        for kk = k, k + 2 do if t[kk + 1] and t[kk + 1] > best then best = t[kk + 1] end end
        if best >= 10 and best >= top / 4 then
          antic = true
          FX.Sound("anticipation")
          self.status:SetText(colorText(GOLD, ("It's heading for the %sx pocket..."):format(fmtX(best))))
          for kk = k, k + 2 do
            local pk = o.pockets[kk + 1]
            if pk and t[kk + 1] == best then pk.glow:Show() end
          end
        end
      end
      fall()
    end, Ease.inQuad)
  end

  land = function()
    local pocket = st.pocket
    local pk = o.pockets[pocket + 1]
    local x1 = ballPos(rows, rows + 1, pocket)
    local y1 = -(BOARD_H - 8 - POCKET_H / 2)
    local x0, y0 = lastX, lastY
    FX.Tween(seg * pace(), function(q) place(x0 + (x1 - x0) * q, y0 + (y1 - y0) * q * q + sin(q * pi) * 5) end, function()
      if token ~= UI.playToken then return end
      ball:Hide()
      for _, other in ipairs(o.pockets) do other.glow:Hide() end
      FX.Sound("pocket")
      pk.glow:Show()
      FX.Pop(pk, 1.4, 1, 0.3, Ease.outBack)
      local x = st.win
      local c = pk.color or GOLD
      local col = { 0.55 + 0.45 * c[1], 0.45 + 0.55 * c[2], 0.35 + 0.65 * c[3] } -- as the pocket's label
      o.history[#o.history + 1] = { x = x, color = col }
      while #o.history > HISTORY do table.remove(o.history, 1) end
      self:RefreshPlinko(S())
      local paid = G.Payout(x, bet)
      if x >= 1 then
        local bx, by = FX.Pos(pk)
        FX.CoinBurst(bx, by, x >= 10 and 20 or 6, x >= 10 and 1.2 or 0.6)
        FX.Sound(x >= 10 and "win_big" or "win_small")
        FX.Sound("chips_win")
        self.lightMode = "win"
      else
        FX.Sound("chips_sweep")
      end
      FX.CountUp(self.winLED.value, 0, paid, 0.5 * pace(), ns.Money, nil, false)
      self.status:SetText(("%s pocket: %s"):format(colorText(col, fmtX(x) .. "x"),
        x >= 1 and ("wins " .. compact(paid)) or (paid > 0 and ("%s back"):format(compact(paid)) or "nothing back")))
      local after = 0.7
      if x >= 100 then
        self.featureHit = true
        FX.Sound("jackpot")
        FX.Voice("plinko", "bigwin", true)
        FX.Shake(self.content, 8, 0.6)
        self.coinFountain = x >= 500 and 40 or 24
        self:ShowOverlay("EDGE POCKET!", colorText(GOLD, fmtX(x) .. "x"), GOLD, ("%d rows, %s risk"):format(rows, G.RISK_NAME[st.risk]))
        after = 3.0
        W(2.8, function() self:HideOverlay() end)
      elseif x >= 10 then
        self.featureHit = true
        FX.Voice("plinko", "feature")
        FX.Shake(self.content, 4, 0.3)
        self:ShowOverlay("BIG DROP!", colorText(GOLD, fmtX(x) .. "x"), GOLD)
        after = 2.0
        W(1.8, function() self:HideOverlay() end)
      elseif x < 1 and random() < 0.12 then
        FX.Voice("plinko", "lose")
      end
      W(after, function() self:FinishPlay(doneStep, bet, win, s, balanceBefore, balanceAfter, W) end)
    end, Ease.inQuad)
  end

  W(max(0.15, 0.45 - (GetTime() - (self.spinStarted or GetTime()))), function()
    FX.Sound("ball_bounce")
    fall()
  end)
end

-- Several balls in one drop: the first DRAWN fall along their own paths, a moment
-- apart; the rest go straight into the tally. Every pocket counts its balls.
local function newBall(o)
  local b = CreateFrame("Frame", nil, o.board)
  b:SetSize(11, 11)
  b:SetFrameLevel(o.board:GetFrameLevel() + 10)
  b.t = tex(b, "ARTWORK", "ball")
  b.t:SetAllPoints()
  b.t:SetVertexColor(1, 0.9, 0.55)
  b.glow = tex(b, "BACKGROUND", "glow", "ADD")
  b.glow:SetPoint("TOPLEFT", -6, 6)
  b.glow:SetPoint("BOTTOMRIGHT", 6, -6)
  b.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  b:Hide()
  return b
end

function UI:PlayPlinkoBalls(st, doneStep, bet, win, s, balanceBefore, balanceAfter, W, token)
  local o = self.plinko
  local rows, balls = st.rows, st.balls
  local t = G.TABLE[rows][st.risk]
  local seg = rows >= 14 and 0.05 or 0.06
  local drawn = min(balls, DRAWN)
  local counts, landed = {}, 0
  self.tierBase = bet * balls -- banners measure the whole drop
  o.ball:Hide()
  for _, pk in ipairs(o.pockets) do pk.count:SetText("") pk.glow:Hide() end
  local function bump(pocket, n)
    counts[pocket + 1] = (counts[pocket + 1] or 0) + n
    local pk = o.pockets[pocket + 1]
    if not pk then return end
    local c = pk.color or GOLD
    pk.count:SetText(colorText({ 0.55 + 0.45 * c[1], 0.45 + 0.55 * c[2], 0.35 + 0.65 * c[3] }, "x" .. counts[pocket + 1]))
    pk.glow:Show()
    FX.Pop(pk, 1.25, 1, 0.2, Ease.outBack)
  end
  local finish
  local function dropBall(i, d)
    local b = o.extraBalls[i]
    if not b then b = newBall(o) o.extraBalls[i] = b end
    local k, r = 0, 0
    local lastX, lastY = 0, -8
    local function place(x, y)
      b:ClearAllPoints()
      b:SetPoint("CENTER", o.board, "TOP", x, y)
    end
    place(lastX, lastY)
    b:Show()
    local function fall()
      if token ~= UI.playToken then return end
      r = r + 1
      local x0, y0 = lastX, lastY
      local x1, y1
      if r > rows then
        x1, y1 = ballPos(rows, rows + 1, d.pocket), -(BOARD_H - 8 - POCKET_H / 2)
      else
        x1, y1 = ballPos(rows, r, k)
      end
      lastX, lastY = x1, y1
      FX.Tween(seg * pace(), function(q)
        place(x0 + (x1 - x0) * q, y0 + (y1 - y0) * q * q + (r > 1 and sin(q * pi) * 4 or 0))
      end, function()
        if token ~= UI.playToken then return end
        if r > rows then
          b:Hide()
          FX.Sound("pocket")
          bump(d.pocket, 1)
          landed = landed + 1
          if landed == drawn then finish() end
          return
        end
        local p = pegAt(o, r, k)
        if p then p.glow:SetAlpha(1) end
        if i == 1 or random() < 0.25 then FX.Sound("peg") end
        if d.path[r] == 1 then k = k + 1 end
        fall()
      end, Ease.inQuad)
    end
    fall()
  end
  finish = function()
    -- the balls not drawn land in the tally all at once
    if balls > drawn then
      local rest = {}
      for i = drawn + 1, balls do
        local p = st.drops[i].pocket
        rest[p] = (rest[p] or 0) + 1
      end
      for p, n in pairs(rest) do bump(p, n) end
      FX.Sound("chips_win")
    end
    local x = st.win
    local avg = x / balls
    local paid = G.Payout(x, bet)
    local cost = bet * balls
    local best = 0
    for _, d in ipairs(st.drops) do if d.win > best then best = d.win end end
    o.history[#o.history + 1] = { x = avg, balls = balls, color = avg >= 1 and GOLD or { 0.8, 0.75, 0.85 } }
    while #o.history > HISTORY do table.remove(o.history, 1) end
    self:RefreshPlinko(S())
    FX.CountUp(self.winLED.value, 0, paid, 0.6 * pace(), ns.Money, nil, false)
    self.status:SetText(("%d balls paid %s for %s staked  |cffaaaaaa(%sx back, best ball %sx)|r"):format(balls,
      colorText(paid >= cost and GOLD or { 0.8, 0.75, 0.85 }, compact(paid)), compact(cost), fmtX(avg), fmtX(best)))
    local after = 0.9
    if paid > cost then
      self.lightMode = "win"
      local bx, by = FX.Pos(o.board)
      FX.CoinBurst(bx, by, avg >= 2 and 24 or 10, avg >= 2 and 1.2 or 0.7)
      FX.Sound(avg >= 2 and "win_big" or "win_small")
    else
      FX.Sound("chips_sweep")
    end
    if best >= 100 then
      self.featureHit = true
      FX.Sound("jackpot")
      FX.Voice("plinko", "bigwin", true)
      FX.Shake(self.content, 6, 0.5)
      self:ShowOverlay("EDGE POCKET!", colorText(GOLD, fmtX(best) .. "x"), GOLD, ("one of your %d balls"):format(balls))
      after = 2.8
      W(2.6, function() self:HideOverlay() end)
    end
    W(after, function() self:FinishPlay(doneStep, bet, win, s, balanceBefore, balanceAfter, W) end)
  end
  if balls > drawn then
    self.status:SetText(("|cffaaaaaa%d balls: the first %d are drawn, the rest land straight in the tally.|r"):format(balls, drawn))
  end
  W(max(0.15, 0.45 - (GetTime() - (self.spinStarted or GetTime()))), function()
    FX.Sound("ball_bounce")
    for i = 1, drawn do
      W((i - 1) * 0.14, function() dropBall(i, st.drops[i]) end)
    end
  end)
end
