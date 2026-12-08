-- Queen Azshara: the 5x3, 20-line reel window, Eternal Night free spins (x3),
-- paytable and playback. It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.AzsharaEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, SCAT = G.WILD, G.SCAT
local TIDE = { 0.35, 0.75, 1 }
local QUEEN = { 0.75, 0.5, 1 }
local GOLDC = { 1, 0.82, 0.3 }
local NIGHT = { 0.45, 0.4, 1 }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setAzsharaCell(c, e)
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
    c.plate:SetVertexColor(QUEEN[1], QUEEN[2] + 0.2, QUEEN[3])
    c.fire:SetVertexColor(QUEEN[1], QUEEN[2], QUEEN[3])
    c.fire:Show()
    c.label:SetText(colorText(QUEEN, "WILD x2"))
  elseif sym == SCAT then
    c.plate:SetVertexColor(TIDE[1], TIDE[2], TIDE[3])
    c.fire:SetVertexColor(TIDE[1], TIDE[2], TIDE[3])
    c.fire:Show()
    c.label:SetText(colorText(TIDE, "WELL"))
  end
end

local function stripsNow()
  local a = UI.azshara
  return (a and a.fs) and G.Strips.fs or G.Strips.base
end

local AZSHARA_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local strip = stripsNow()[r]
    return { sym = strip[((-k) % #strip) + 1] }
  end,
  set = setAzsharaCell,
}

local function randomRows(r)
  local strip = G.Strips.base[r]
  local stop = floor(random() * #strip)
  local rows = {}
  for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
  return rows
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildAzshara(parent)
  local a = { reels = {} }
  self.azshara = a
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  a.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.35, 0.45, 0.85)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  a.header = hd

  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  a.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.01, 0.02, 0.06, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(TIDE[1], TIDE[2], TIDE[3])
  glow:SetAlpha(0.5)
  a.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.7, 0.85, 1)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  a.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, AZSHARA_REEL)
    a.reels[r] = reel
    reel.antGlow:SetVertexColor(TIDE[1], TIDE[2], TIDE[3])
    reel.bg:SetVertexColor(0.45, 0.55, 0.85)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_azshara")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.65)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  self:BuildAzsharaPaytable(parent)
  for r = 1, 5 do a.reels[r]:SetRows(randomRows(r)) end
end

function UI:BuildAzsharaPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_azshara")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff80c0ffQUEEN AZSHARA PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.15, 0.2, 0.45 })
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
    row.name:SetText(G.Symbols[s].name)
    row.pays = text(row, LEDF, 11, "OUTLINE")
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
  self.azshara.paytable = p
end

function UI:ToggleAzsharaPaytable()
  local p = self.azshara.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (the numbers: how many in a row on a line, from the left)")
  local scale = G.Tune.payScale / G.LINE_COINS
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    local parts = {}
    for n = 2, 5 do
      if pay[n] then parts[#parts + 1] = ("%d: %s"):format(n, compact(pay[n] * scale * bet)) end
    end
    row.pays:SetText(table.concat(parts, "   "))
  end
  local sp = G.SCATTER_PAY
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "80c0ff", {
      "20 lines, paying left to right.",
      "|cffc080ffQUEEN AZSHARA|r is wild on every reel and stands in for everything but the Well. A win she stands in for pays |cffc080ffdouble|r.",
    } },
    { "ETERNAL NIGHT", "8080ff", {
      ("2 / 3 / 4 / 5 |cff60c0ffWELLS OF ETERNITY|r anywhere pay %s / %s / %s / %s."):format(compact(sp[2] * bet), compact(sp[3] * bet), compact(sp[4] * bet), compact(sp[5] * bet)),
      ("3 or more start Eternal Night: %d free spins with every win x%d. 3 or more Wells again add %d more spins (up to %d)."):format(G.FREE, G.FS_MULT, G.FREE, G.MAX_FREE),
    } },
    UI.RulesNumbers("10,000", "96%", "a straight game: no bonus buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshAzshara(s)
  local a = self.azshara
  if not a then return end
  if a.fs then
    a.header.mid:SetText(("|cff9090ffETERNAL NIGHT %d / %d|r  |cffffd060WINS x%d|r"):format(a.fs.n, a.fs.total, G.FS_MULT))
  else
    a.header.mid:SetText("|cff80c0ff20 LINES|r  |cffaaaaaaAzshara doubles every win she's in|r")
  end
end

function UI:AzsharaStartReels()
  local a = self.azshara
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do a.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:AzsharaAbort()
  local a = self.azshara
  if not a then return end
  for r = 1, 5 do
    local reel = a.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:AzsharaFrame(dt)
  local a = self.azshara
  if not a or not a.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 7) + 0.1 * sin(t * 17)
  for r = 1, 5 do
    local reel = a.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  a.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  table.sort(wins, function(x, y) return x.x > y.x end)
  local parts = {}
  for i = 1, min(2, #wins) do
    local w = wins[i]
    parts[#parts + 1] = ("%d x %s%s - %s"):format(w.n, G.Symbols[w.sym].name, w.doubled and " |cffc080ff(x2)|r" or "", compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 80 do parts[#parts] = nil end
  if #wins > #parts then parts[#parts + 1] = ("+%d more"):format(#wins - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayAzshara(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local a = self.azshara

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  a.fs = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = a.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:AzsharaStartReels()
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

  local function cell(r, row) return a.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  local function landGrid(grid, after)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local wells = 0
    local function landAt(r)
      local reel = a.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows = { grid[r][1], grid[r][2], grid[r][3] }
      reel:Land(rows, nil, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        local wellHere = false
        for row = 1, ROWS do
          local c = cell(r, row)
          local x, y = FX.Pos(c)
          if rows[row] == SCAT then
            wellHere = true
            wells = wells + 1
            FX.Shockwave(x, y, 80, TIDE[1], TIDE[2], TIDE[3])
            FX.Sparkles(x, y, 10, 50, TIDE[1], TIDE[2], TIDE[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == WILD then
            FX.Sparkles(x, y, 8, 45, QUEEN[1], QUEEN[2], QUEEN[3])
            FX.Pop(c.holder, 1.2, 1, 0.3)
          end
        end
        if wellHere then FX.Sound("scatter" .. min(3, wells)) end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          after()
        else
          local antic = wells == 2 and r >= 2
          W(antic and 0 or 0.2, function()
            if antic then
              local nr = a.reels[r + 1]
              nr.antGlow:Show()
              FX.Tween(1.2, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
              self.antSound = FX.Sound("anticipation")
              self.status:SetText("|cff60c0ffThe Well of Eternity stirs... one more!|r")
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

  local function present(st, after)
    local list = {}
    if st.win > 0 then
      list[#list + 1] = function(go)
        local hit, queen = {}, false
        for _, wn in ipairs(st.wins) do
          local line = G.LINES[wn.line]
          for r = 1, wn.n do hit[r * 10 + line[r]] = true end
          if wn.doubled then queen = true end
        end
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c then
              if hit[r * 10 + row] then
                local q = st.grid[r][row] == WILD
                c.glow:SetVertexColor(q and QUEEN[1] or 0.5, q and QUEEN[2] or 0.85, q and QUEEN[3] or 1)
                c.glow:Show()
                FX.Pop(c.holder, q and 1.35 or 1.2, 1, 0.3)
              else
                c.dim:Show()
              end
            end
          end
        end
        self.status:SetText(describe(st.wins, bet))
        FX.Sound(st.win >= 5 and "win_big" or "win_small")
        if queen and st.win >= 5 then FX.Voice("azshara", "queen") end
        self.lightMode = "win"
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or (a.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    if (st.scatter or 0) > 0 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c and st.grid[r][row] == SCAT then
              c.glow:SetVertexColor(TIDE[1], TIDE[2], TIDE[3])
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.Sparkles(x, y, 14, 70, TIDE[1], TIDE[2], TIDE[3])
            end
          end
        end
        addRunning(st.scatter, 0.6)
        if st.type == "fs_spin" and (st.retrigger or 0) > 0 then
          a.fs.total = a.fs.total + st.retrigger
          FX.Sound("freespins")
          FX.Voice("azshara", "feature")
          self:ShowOverlay("+" .. st.retrigger .. " FREE SPINS", colorText(NIGHT, "THE NIGHT GOES ON"), NIGHT)
          self:RefreshAzshara(S())
          W(2.0, function() self:HideOverlay() clearMarks() go() end)
        else
          FX.Sound(st.wells >= 3 and "feature" or "win_small")
          self.status:SetText(("|cff60c0ff%d WELLS OF ETERNITY|r  |cffffffff%s|r"):format(st.wells, ns.Money(G.Payout(st.scatter, bet))))
          W(st.wells >= 3 and 1.4 or 0.9, function() clearMarks() go() end)
        end
      end
    end
    chain(list, after)
  end

  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    a.fs = { n = 0, total = st.spins }
    self:Tint(0.8, 0.85, 1.15, NIGHT)
    FX.Sound("freespins")
    FX.Voice("azshara", "feature")
    FX.Shake(self.content, 5, 0.4)
    self:ShowOverlay("ETERNAL NIGHT", ("|cffffffff%d FREE SPINS|r  |cffffd060WINS x%d|r"):format(st.spins, G.FS_MULT), NIGHT,
      "Azshara's double makes it x" .. (G.FS_MULT * 2))
    self:RefreshAzshara(S())
    W(2.8, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    a.fs.n = st.n
    a.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshAzshara(S())
    FX.Sound("spin_start")
    self:AzsharaStartReels()
    landGrid(st.grid, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    self:ShowOverlay("ETERNAL NIGHT WIN", "", NIGHT, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        a.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshAzshara(S())
        nextStep()
      end)
    end)
  end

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
