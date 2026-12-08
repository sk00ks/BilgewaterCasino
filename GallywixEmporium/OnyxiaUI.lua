-- Onyxia's Hoard: reel window, jackpot bar, the Deep Breath board (locked fireballs
-- with their prizes, respins that reset), More Whelps! free games, paytable and playback.
-- It sits in the shared cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.OnyxiaEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, FIRE, SCAT = G.WILD, G.FIRE, G.SCAT
local FLAME = { 1, 0.45, 0.1 }
local GOLD = { 1, 0.8, 0.25 }
local SHADOW = { 0.7, 0.4, 1 }
local EGG = { 0.75, 0.95, 0.45 }
local JP_COLOR = {
  GRAND = { 1, 0.3, 0.15 }, MAJOR = { 0.85, 0.45, 1 }, MINOR = { 0.45, 1, 0.45 }, MINI = { 0.45, 0.8, 1 },
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

-- A fireball's prize as it shows on the fireball: the jackpot's name or the amount.
local function prizeText(p, bet)
  if not p then return "" end
  if p.jp then return colorText(JP_COLOR[p.jp], p.jp) end
  return "|cffffffff" .. compact(G.Payout(p.x, bet)) .. "|r"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setOnyxiaCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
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
    c.plate:SetVertexColor(SHADOW[1], SHADOW[2] + 0.2, SHADOW[3])
    c.fire:SetVertexColor(SHADOW[1], SHADOW[2], SHADOW[3])
    c.fire:Show()
    c.label:SetText(colorText(SHADOW, "WILD"))
  elseif sym == FIRE then
    c.plate:SetVertexColor(FLAME[1], FLAME[2] + 0.25, FLAME[3] + 0.2)
    c.fire:SetVertexColor(FLAME[1], FLAME[2], FLAME[3])
    c.fire:Show()
    c.icon:SetAlpha(0.8)
    c.value:SetText(prizeText(e.val, UI:CurrentBet()))
  elseif sym == SCAT then
    c.plate:SetVertexColor(EGG[1], EGG[2], EGG[3])
    c.fire:SetVertexColor(EGG[1], EGG[2], EGG[3])
    c.fire:Show()
    c.label:SetText(colorText(EGG, "EGG"))
  end
end

local function stripsNow()
  local o = UI.onyxia
  return (o and o.fs) and G.Strips.fs or G.Strips.base
end

-- A spinning fireball shows a prize too (just for show: the real ones come from the result).
local function showPrize()
  return G.Prize(random, false)
end

local ONYXIA_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local strip = stripsNow()[r]
    local s = strip[((-k) % #strip) + 1]
    return { sym = s, val = s == FIRE and showPrize() or nil }
  end,
  set = setOnyxiaCell,
}

local function randomRows(r)
  local strip = G.Strips.base[r]
  local stop = floor(random() * #strip)
  local rows, vals = {}, {}
  for row = 1, ROWS do
    rows[row] = strip[(stop + row - 1) % #strip + 1]
    if rows[row] == FIRE then vals[row] = showPrize() end
  end
  return rows, vals
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function cellPos(r, row) return (r - 1) * SYM_H, -(row - 1) * SYM_H end

function UI:BuildOnyxia(parent)
  local o = { reels = {}, spots = {} }
  self.onyxia = o
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  o.stage = stage

  -- header: the counter, then the four jackpots
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.55, 0.25, 0.6)
  hd.count = text(hd, MORPH, 11, "OUTLINE")
  hd.count:SetPoint("LEFT", 8, 0)
  hd.count:SetWidth(96)
  hd.count:SetJustifyH("LEFT")
  hd.jp = {}
  local w = (GRID_W + 40 - 108) / 4
  for i, key in ipairs(G.JACKPOT_ORDER) do
    local f = CreateFrame("Frame", nil, hd)
    f:SetSize(w - 4, 22)
    f:SetPoint("LEFT", 104 + (i - 1) * w, 0)
    f.bg = tex(f, "BACKGROUND")
    f.bg:SetColorTexture(0.05, 0.01, 0.06, 0.8)
    f.bg:SetAllPoints()
    f.flash = tex(f, "ARTWORK", "glow", "ADD")
    f.flash:SetPoint("TOPLEFT", -8, 8)
    f.flash:SetPoint("BOTTOMRIGHT", 8, -8)
    local c = JP_COLOR[key]
    f.flash:SetVertexColor(c[1], c[2], c[3])
    f.flash:SetAlpha(0)
    f.name = text(f, MORPH, 9, "OUTLINE")
    f.name:SetPoint("LEFT", 4, 0)
    f.name:SetText(colorText(c, key))
    f.amount = text(f, LEDF, 11, "OUTLINE")
    f.amount:SetPoint("RIGHT", -4, 0)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(key .. " jackpot", c[1], c[2], c[3])
      GameTooltip:AddLine(key == "GRAND" and "Fill all 15 spots in Deep Breath."
        or key == "MAJOR" and "A fireball can carry it in Deep Breath."
        or "A fireball can carry it, on the reels or in Deep Breath.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.jp[key] = f
  end
  o.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  o.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.03, 0.005, 0.03, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(FLAME[1], FLAME[2], FLAME[3])
  glow:SetAlpha(0.5)
  o.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.85, 0.6, 1)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  o.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, ONYXIA_REEL)
    o.reels[r] = reel
    reel.antGlow:SetVertexColor(EGG[1], EGG[2], EGG[3])
    reel.bg:SetVertexColor(0.6, 0.4, 0.7)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_onyxia")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.65)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  self:BuildOnyxiaLock(win, grid)
  self:BuildOnyxiaPaytable(parent)

  for r = 1, 5 do o.reels[r]:SetRows(randomRows(r)) end
end

-- The Deep Breath board: 15 spots over the reels.
function UI:BuildOnyxiaLock(win, grid)
  local o = self.onyxia
  local board = CreateFrame("Frame", nil, win)
  board:SetAllPoints(grid)
  board:SetFrameLevel(grid:GetFrameLevel() + 10)
  board:Hide()
  o.board = board
  local bg = tex(board, "BACKGROUND")
  bg:SetColorTexture(0.04, 0.005, 0.04, 0.93)
  bg:SetPoint("TOPLEFT", -6, 6)
  bg:SetPoint("BOTTOMRIGHT", 6, -6)
  for r = 1, 5 do
    o.spots[r] = {}
    for row = 1, ROWS do
      local sp = CreateFrame("Frame", nil, board)
      sp:SetSize(CELL, CELL)
      local x, y = cellPos(r, row)
      sp:SetPoint("TOPLEFT", x, y)
      local h = CreateFrame("Frame", nil, sp)
      h:SetSize(CELL, CELL)
      h:SetPoint("CENTER")
      sp.holder = h
      sp.glow = tex(h, "BACKGROUND", "tileglow", "ADD")
      sp.glow:SetPoint("CENTER")
      sp.glow:SetSize(CELL + 24, CELL + 24)
      sp.glow:Hide()
      sp.plate = tex(h, "BORDER", "tile_onyxia")
      sp.plate:SetAllPoints()
      sp.icon = tex(h, "ARTWORK")
      sp.icon:SetPoint("TOPLEFT", 9, -9)
      sp.icon:SetPoint("BOTTOMRIGHT", -9, 9)
      sp.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      sp.spin = tex(h, "ARTWORK", nil, nil, 1)
      sp.spin:SetPoint("TOPLEFT", 12, -12)
      sp.spin:SetPoint("BOTTOMRIGHT", -12, 12)
      sp.spin:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      sp.spin:Hide()
      sp.value = text(h, MORPH, 15, "THICKOUTLINE")
      sp.value:SetPoint("CENTER", 0, -2)
      sp.r, sp.row = r, row
      o.spots[r][row] = sp
    end
  end
end

function UI:BuildOnyxiaPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_onyxia")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff8030ONYXIA'S HOARD PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.12, 0.45 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -56
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetText(G.Symbols[s].name)
    row.pays = text(row, LEDF, 12, "OUTLINE")
    row.pays:SetPoint("RIGHT", 0, 0)
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, y - #G.PAYING * 19 - 4)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.onyxia.paytable = p
end

function UI:ToggleOnyxiaPaytable()
  local p = self.onyxia.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many in a row on a line, from the left)")
  local scale = G.Tune.payScale
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(pay[3] * scale * bet), compact(pay[4] * scale * bet), compact(pay[5] * scale * bet)))
  end
  local lo, hi = math.huge, 0
  for _, e in ipairs(G.PRIZES) do
    if type(e[1]) == "number" then lo, hi = min(lo, e[1]), max(hi, e[1]) end
  end
  local J = G.JACKPOTS
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ff8030", {
      "25 lines, paying left to right.",
      "|cffb070ffONYXIA|r is wild on reels 2-5.",
    } },
    { "DEEP BREATH", "ff8030", {
      ("Every |cffff8030FIREBALL|r carries a prize: %s to %s, or the MINI or MINOR jackpot."):format(
        compact(lo * G.Tune.prizeScale * bet), compact(hi * G.Tune.prizeScale * bet)),
      ("%d or more fireballs anywhere start Deep Breath. The fireballs lock and the other spots respin."):format(G.TRIGGER),
      ("You get %d respins. Every new fireball locks and resets them to %d. In Deep Breath a fireball can also carry the MAJOR."):format(G.RESPINS, G.RESPINS),
      "When the respins run out, every fireball pays its prize.",
      ("Jackpots: MINI %s, MINOR %s, MAJOR %s. Fill all 15 spots for the |cffff5030GRAND|r: %s."):format(
        compact(J.MINI * bet), compact(J.MINOR * bet), compact(J.MAJOR * bet), compact(J.GRAND * bet)),
    } },
    { "MORE WHELPS!", "c0f070", {
      ("3 |cffc0f070ONYXIAN EGGS|r (reels 2, 3 and 4) hatch %d free games, on reels with the low symbols taken off."):format(G.FREE),
      ("3 eggs again add %d more. %d+ fireballs start Deep Breath, then the free games carry on."):format(G.FREE, G.TRIGGER),
    } },
    UI.RulesNumbers("5,000", "96%", "a straight game: no bonus buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshOnyxia(s)
  local o = self.onyxia
  if not o then return end
  local hd = o.header
  local bet = self:CurrentBet()
  for key, f in pairs(hd.jp) do f.amount:SetText("|cffffffff" .. compact(G.JACKPOTS[key] * bet) .. "|r") end
  if o.lock then
    hd.count:SetText(("|cffff8030RESPINS %d|r |cffaaaaaa%d/15|r"):format(o.lock.left, o.lock.count))
  elseif o.fs then
    hd.count:SetText(("|cffc0f070FREE %d / %d|r"):format(o.fs.n, o.fs.total))
  else
    hd.count:SetText("|cffd0b0ff25 LINES|r")
  end
end

function UI:OnyxiaStartReels()
  local o = self.onyxia
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do o.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:OnyxiaAbort()
  local o = self.onyxia
  if not o then return end
  for r = 1, 5 do
    local reel = o.reels[r]
    if reel.state == "spin" or reel.state == "windup" then
      local rows, vals = randomRows(r)
      reel:Land(rows, vals, nil, 3)
    end
  end
end

function UI:OnyxiaFrame(dt)
  local o = self.onyxia
  if not o or not o.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 9) + 0.1 * sin(t * 21)
  for r = 1, 5 do
    local reel = o.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  if o.board:IsShown() then
    for r = 1, 5 do
      for row = 1, ROWS do
        local sp = o.spots[r][row]
        if sp.locked then
          sp.glow:SetAlpha(0.5 + 0.3 * sin(t * 5 + r + row))
        elseif sp.spin:IsShown() then
          -- empty spots shuffle through symbols while the respin runs
          sp.acc = (sp.acc or 0) + dt
          if sp.acc > 0.07 then
            sp.acc = 0
            local s = G.PAYING[random(#G.PAYING)]
            sp.spin:SetTexture(FX.Icon(G.Symbols[s].icons))
          end
        end
      end
    end
  end
  o.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Deep Breath board helpers
---------------------------------------------------------------------------

local function spotEmpty(sp)
  sp.locked = nil
  sp.holder:SetScale(1)
  sp.holder:SetAlpha(1)
  sp.glow:Hide()
  sp.plate:SetVertexColor(0.4, 0.28, 0.45)
  sp.icon:SetTexture(nil)
  sp.spin:Hide()
  sp.value:SetText("")
  sp:Show()
end

local function spotLock(sp, e, bet)
  sp.locked = true
  local col = e.jp and JP_COLOR[e.jp] or FLAME
  sp.spin:Hide()
  sp.plate:SetVertexColor(col[1], col[2] * 0.6 + 0.25, col[3] * 0.6 + 0.2)
  sp.icon:SetTexture(FX.Icon(G.Symbols[FIRE].icons))
  sp.icon:SetAlpha(0.75)
  sp.glow:SetVertexColor(col[1], col[2], col[3])
  sp.glow:Show()
  sp.value:SetText(prizeText(e, bet))
end

function UI:OnyxiaResetBoard()
  local o = self.onyxia
  o.lock = nil
  for r = 1, 5 do for row = 1, ROWS do spotEmpty(o.spots[r][row]) end end
  o.board:Hide()
end

function UI:OnyxiaFlashJackpot(key)
  local f = self.onyxia.header.jp[key]
  if not f then return end
  FX.Tween(1.6, function(t) f.flash:SetAlpha(math.abs(sin(t * math.pi * 6)) * (1 - t * 0.5)) end,
    function() f.flash:SetAlpha(0) end)
  FX.Pop(f, 1.3, 1, 0.4)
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
  table.sort(order, function(a, c) return a.x > c.x end)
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

local lastRoar = 0
local function roar()
  local now = GetTime()
  if now - lastRoar > 2.5 then
    lastRoar = now
    FX.Voice("onyxia", "roar")
  end
end

function UI:PlayOnyxia(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local o = self.onyxia

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  o.fs = nil
  self:OnyxiaResetBoard()
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = o.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:OnyxiaStartReels()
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
  local breathTotal = 0

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function cell(r, row) return o.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  ---------------------------------------------------------------- landing
  local function landGrid(grid, fires, after)
    local vals = { {}, {}, {}, {}, {} }
    for k = 1, #(fires or {}) do
      local e = fires[k]
      vals[e.r][e.row] = e
    end
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local eggs, fireCount = 0, 0
    local function landAt(r)
      local reel = o.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = { grid[r][1], grid[r][2], grid[r][3] }
      reel:Land(rows, vals[r], function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        local fireHere, eggHere = false, false
        for row = 1, ROWS do
          local c = cell(r, row)
          local x, y = FX.Pos(c)
          if rows[row] == SCAT then
            eggHere = true
            eggs = eggs + 1
            FX.Shockwave(x, y, 80, EGG[1], EGG[2], EGG[3])
            FX.Sparkles(x, y, 10, 50, EGG[1], EGG[2], EGG[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == FIRE then
            fireHere = true
            fireCount = fireCount + 1
            FX.Shockwave(x, y, 80, FLAME[1], FLAME[2], FLAME[3])
            FX.Sparkles(x, y, 10, 50, FLAME[1], FLAME[2], FLAME[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == WILD then
            FX.Sparkles(x, y, 4, 40, SHADOW[1], SHADOW[2], SHADOW[3])
          end
        end
        if fireHere then FX.Sound("gem_lock") end
        if eggHere then FX.Sound("scatter" .. min(3, eggs)) end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          after()
        else
          -- anticipation: two eggs and reel 4 still to land, or a fireball short of Deep Breath
          local eggAntic = eggs == 2 and r == 3
          local fireAntic = fireCount >= G.TRIGGER - 2 and fireCount < G.TRIGGER and r >= 3
          local antic = eggAntic or fireAntic
          W(antic and 0 or 0.2, function()
            if antic then
              local nr = o.reels[r + 1]
              local col = eggAntic and EGG or FLAME
              nr.antGlow:SetVertexColor(col[1], col[2], col[3])
              nr.antGlow:Show()
              FX.Tween(1.2, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
              self.antSound = FX.Sound("anticipation")
              self.status:SetText(eggAntic and "|cffc0f070Something stirs in the eggs... one more!|r"
                or ("|cffff8030%d fireballs... Onyxia draws breath!|r"):format(fireCount))
              W(1.2, function() landAt(r + 1) end)
            else
              landAt(r + 1)
            end
          end)
        end
      end, 4)
    end
    W(first, function() landAt(1) end)
  end

  ---------------------------------------------------------------- presenting a spin
  local function present(st, after)
    local list = {}
    if st.win > 0 then
      list[#list + 1] = function(go)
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
                c.glow:SetVertexColor(1, 0.6, 0.3)
                c.glow:Show()
                FX.Pop(c.holder, 1.2, 1, 0.3)
                if random() < 0.4 then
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
        self.lightMode = "win"
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or (o.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    if (st.eggs or 0) >= 3 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c and st.grid[r][row] == SCAT then
              c.glow:SetVertexColor(EGG[1], EGG[2], EGG[3])
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.Sparkles(x, y, 14, 70, EGG[1], EGG[2], EGG[3])
            end
          end
        end
        if st.type == "fs_spin" then
          o.fs.total = o.fs.total + (st.retrigger or 0)
          FX.Sound("freespins")
          FX.Voice("onyxia", "whelp")
          self:ShowOverlay("+" .. (st.retrigger or 0) .. " FREE GAMES", "|cffc0f070MORE WHELPS!|r", EGG)
          self:RefreshOnyxia(S())
          W(2.0, function() self:HideOverlay() clearMarks() go() end)
        else
          self.status:SetText("|cffc0f0703 ONYXIAN EGGS!|r |cffaaaaaaThey're hatching...|r")
          W(1.2, function() clearMarks() go() end)
        end
      end
    end
    if st.lock then
      list[#list + 1] = function(go)
        for k = 1, #st.fires do
          local e = st.fires[k]
          local c = cell(e.r, e.row)
          if c then
            c.glow:SetVertexColor(FLAME[1], FLAME[2], FLAME[3])
            c.glow:Show()
            W((k - 1) * 0.06, function() FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic) end)
            local x, y = FX.Pos(c)
            FX.Sparkles(x, y, 14, 70, FLAME[1], FLAME[2], FLAME[3])
          end
        end
        FX.Sound("gem_lock")
        self.status:SetText(("|cffff8030%d FIREBALLS!|r |cffaaaaaaOnyxia takes a deep breath...|r"):format(#st.fires))
        W(1.2, function() clearMarks() go() end)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- Deep Breath
  local function lockStart(st)
    if not st.announced then
      st.announced = true
      self.featureHit = true
      self.lightMode = "feature"
      clearMarks()
      self:Tint(1.15, 0.75, 0.7, FLAME)
      FX.Sound("feature")
      FX.Shake(self.content, 6, 0.4)
      W(0.3, roar)
      if st.reason ~= "fs" then W(1.2, function() FX.Voice("onyxia", "feature") end) end
      self:ShowOverlay("DEEP BREATH", ("|cffffffff%d FIREBALLS|r"):format(#st.locked), FLAME,
        ("%d respins - every new fireball resets them"):format(st.spins))
      W(2.4, function() self:HideOverlay() W(0.3, function() lockStart(st) end) end)
      return
    end
    breathTotal = 0
    local board = o.board
    o.lock = { left = st.spins, count = #st.locked }
    for r = 1, 5 do for row = 1, ROWS do spotEmpty(o.spots[r][row]) end end
    board:SetAlpha(0)
    board:Show()
    FX.Fade(board, 0, 1, 0.3)
    self.status:SetText(("|cffff8030DEEP BREATH|r  |cffaaaaaa%d respins|r"):format(st.spins))
    for k = 1, #st.locked do
      local e = st.locked[k]
      local sp = o.spots[e.r][e.row]
      W(0.15 + k * 0.1, function()
        spotLock(sp, e, bet)
        FX.Pop(sp.holder, 1.5, 1, 0.35, Ease.outElastic)
        FX.Sound("gem_lock")
        local x, y = FX.Pos(sp)
        FX.Shockwave(x, y, 80, FLAME[1], FLAME[2], FLAME[3])
      end)
    end
    self:RefreshOnyxia(S())
    W(0.6 + #st.locked * 0.1, nextStep)
  end

  local function lockSpin(st)
    for r = 1, 5 do
      for row = 1, ROWS do
        local sp = o.spots[r][row]
        if not sp.locked then
          sp.spin:Show()
          sp.spin:SetAlpha(0.55)
        end
      end
    end
    FX.Sound("spin_start")
    local loop = FX.Sound("reel_loop")
    o.lock.left = st.left
    if #st.new > 0 then o.lock.left = max(0, st.left - 1) end -- the reset shows once the fireballs land
    self:RefreshOnyxia(S())
    W(0.75, function()
      FX.StopSound(loop)
      for r = 1, 5 do for row = 1, ROWS do o.spots[r][row].spin:Hide() end end
      FX.Sound("reel_stop")
      local nNew = #st.new
      for k = 1, nNew do
        local e = st.new[k]
        W((k - 1) * 0.22, function()
          local sp = o.spots[e.r][e.row]
          spotLock(sp, e, bet)
          FX.Pop(sp.holder, 1.6, 1, 0.4, Ease.outElastic)
          FX.Sound("gem_lock")
          local x, y = FX.Pos(sp)
          local col = e.jp and JP_COLOR[e.jp] or FLAME
          FX.Shockwave(x, y, 90, col[1], col[2], col[3])
          FX.Sparkles(x, y, 12, 60, col[1], col[2], col[3])
          o.lock.count = o.lock.count + 1
          if k == nNew then o.lock.left = st.left end
          self:RefreshOnyxia(S())
          if e.jp then
            FX.Sound("jackpot")
            self:OnyxiaFlashJackpot(e.jp)
            self.status:SetText(colorText(JP_COLOR[e.jp], "A " .. e.jp .. " fireball!"))
          end
        end)
      end
      local after = 0.35 + nNew * 0.22
      if nNew > 0 then
        if not st.full then self.status:SetText(("|cffff8030+%d|r |cffaaaaaarespins back to %d|r"):format(nNew, G.RESPINS)) end
        if nNew >= 2 then W(0.2, roar) end
      elseif st.left > 0 then
        self.status:SetText(("|cffaaaaaa%d respin%s left|r"):format(st.left, st.left == 1 and "" or "s"))
      else
        self.status:SetText("|cffaaaaaaThe breath is spent.|r")
      end
      if st.full then
        W(after, function()
          FX.Sound("jackpot")
          FX.Shake(self.content, 8, 0.6)
          self.status:SetText("|cffff3030EVERY SPOT IS ABLAZE!|r")
          W(1.0, nextStep)
        end)
      else
        W(after + 0.15, nextStep)
      end
    end)
  end

  local function lockEnd(st, after)
    self.status:SetText("|cffff8030COLLECTING THE HOARD|r")
    local list = {}
    list[#list + 1] = function(go)
      local k = 0
      local function collect()
        if token ~= UI.playToken then return end
        k = k + 1
        local e = st.list[k]
        if not e then return go() end
        local sp = o.spots[e.r][e.row]
        local x, y = FX.Pos(sp)
        local col = e.jp and JP_COLOR[e.jp] or FLAME
        FX.Sparkles(x, y, e.jp and 30 or 10, e.jp and 110 or 50, col[1], col[2], col[3])
        FX.Pop(sp.holder, e.jp and 1.5 or 1.3, 1, 0.35)
        sp.icon:SetAlpha(0.3)
        breathTotal = breathTotal + e.x
        addRunning(e.x, e.jp and 0.8 or 0.22)
        if e.jp then
          FX.Sound("jackpot")
          FX.CoinBurst(x, y, 6, 1)
          self:OnyxiaFlashJackpot(e.jp)
          self.status:SetText(colorText(col, e.jp .. "  ") .. "|cffffffff" .. ns.Money(G.Payout(e.x, bet)) .. "|r")
          if e.jp == "MAJOR" then FX.Voice("onyxia", "bigwin", true) end
          W(1.1, collect)
        else
          FX.Sound("coin")
          W(#st.list > 10 and 0.14 or 0.22, collect)
        end
      end
      collect()
    end
    if st.full then
      list[#list + 1] = function(go)
        breathTotal = breathTotal + st.grand
        addRunning(st.grand, 1.6)
        FX.Sound("jackpot")
        FX.Voice("onyxia", "bigwin", true)
        FX.Shake(self.content, 10, 0.8)
        self:OnyxiaFlashJackpot("GRAND")
        self.coinFountain = 40
        self:ShowOverlay("GRAND", "|cffffffff" .. ns.Money(G.Payout(st.grand, bet)) .. "|r", JP_COLOR.GRAND, "all 15 spots full")
        W(3.6, function() self:HideOverlay() go() end)
      end
    end
    chain(list, after)
  end

  local function breathSummary(after)
    FX.Sound("collect")
    self:ShowOverlay("DEEP BREATH WIN", "", FLAME, "Onyxia's Hoard")
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(breathTotal, bet), 1.6 * pace(), ns.Money)
    W(3.0, function()
      self:HideOverlay(function()
        FX.Fade(o.board, 1, 0, 0.3, function()
          self:OnyxiaResetBoard()
          if o.fs then self:Tint(0.95, 1.05, 0.8, EGG) else self:Tint(1, 1, 1, nil) end
          self:RefreshOnyxia(S())
          after()
        end)
      end)
    end)
  end

  ---------------------------------------------------------------- More Whelps!
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    o.fs = { n = 0, total = st.spins }
    self:Tint(0.95, 1.05, 0.8, EGG)
    FX.Sound("freespins")
    FX.Voice("onyxia", "feature")
    FX.Shake(self.content, 5, 0.4)
    self:ShowOverlay("MORE WHELPS!", ("|cffffffff%d FREE GAMES|r"):format(st.spins), EGG,
      "the low symbols are off the reels")
    self:RefreshOnyxia(S())
    W(2.6, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    o.fs.n = st.n
    o.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshOnyxia(S())
    FX.Sound("spin_start")
    self:OnyxiaStartReels()
    landGrid(st.grid, st.fires, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("onyxia", "whelp") end)
    self:ShowOverlay("MORE WHELPS! WIN", "", EGG, ("%d free games"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        o.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshOnyxia(S())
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
      landGrid(st.grid, st.fires, function() present(st, nextStep) end)
    elseif t == "lock_start" then
      lockStart(st)
    elseif t == "lock_spin" then
      lockSpin(st)
    elseif t == "lock_end" then
      lockEnd(st, function() breathSummary(nextStep) end)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_resume" then
      o.fs.n = st.n
      o.fs.total = st.n + st.left
      self.status:SetText(("|cffc0f070MORE WHELPS!|r |cffaaaaaa%d left|r"):format(st.left))
      self:RefreshOnyxia(S())
      W(0.5, nextStep)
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
