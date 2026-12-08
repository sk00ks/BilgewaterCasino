-- Mulgore Gold: the 5x4, 1024-ways reel window, the Stampede (wild multipliers, the
-- Golden Kodo head meter, beasts turning to gold), paytable and playback.
-- It sits in the shared cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.KodoEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, COIN, GOLD, KODO = G.WILD, G.COIN, G.GOLD, G.KODO
local SUN = { 1, 0.55, 0.2 }
local GOLDC = { 1, 0.82, 0.25 }
local PLAINS = { 0.55, 0.8, 0.35 }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setKodoCell(c, e)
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
    c.plate:SetVertexColor(SUN[1], SUN[2] + 0.2, SUN[3] + 0.2)
    c.fire:SetVertexColor(SUN[1], SUN[2], SUN[3])
    c.fire:Show()
    c.label:SetText(colorText(SUN, "WILD"))
    if e.val then c.value:SetText(colorText(GOLDC, "x" .. e.val)) end
  elseif sym == GOLD then
    c.plate:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.icon:SetVertexColor(1, 0.85, 0.35)
    c.fire:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.fire:Show()
    c.label:SetText(colorText(GOLDC, "GOLD"))
  elseif sym == COIN then
    c.plate:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.fire:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    c.fire:Show()
    c.label:SetText(colorText(GOLDC, "COIN"))
  end
end

local function stripsNow()
  local k = UI.kodo
  return (k and k.fs) and G.Strips.fs or G.Strips.base
end

local KODO_REEL = {
  rows = ROWS,
  entry = function(r, i)
    local strip = stripsNow()[r]
    local s = strip[((-i) % #strip) + 1]
    local k = UI.kodo
    if k and k.fs and k.fs.gold[s] then s = GOLD end
    return { sym = s, val = (s == WILD and k and k.fs) and (random() < G.Tune.x3 and 3 or 2) or nil }
  end,
  set = setKodoCell,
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

function UI:BuildKodo(parent)
  local k = { reels = {} }
  self.kodo = k
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  k.stage = stage

  -- header: ways / Stampede spins, the Golden Kodo meter and the beasts it turns
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.8, 0.55, 0.25)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", 8, 0)
  hd.pips = {}
  for i = 1, G.MAX_HEADS do
    local p = tex(hd, "ARTWORK", "bulb")
    p:SetSize(11, 11)
    p:SetPoint("LEFT", 120 + (i - 1) * 12 + floor((i - 1) / 3) * 4, 0)
    hd.pips[i] = p
  end
  hd.beasts = {}
  for i, s in ipairs(G.UPGRADES) do
    local f = CreateFrame("Frame", nil, hd)
    f:SetSize(20, 20)
    f:SetPoint("RIGHT", -6 - (#G.UPGRADES - i) * 24, 0)
    f.icon = tex(f, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    f.glow = tex(f, "BACKGROUND", "glow", "ADD")
    f.glow:SetPoint("TOPLEFT", -8, 8)
    f.glow:SetPoint("BOTTOMRIGHT", 8, -8)
    f.glow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.Symbols[s].name, GOLDC[1], GOLDC[2], GOLDC[3])
      GameTooltip:AddLine(("In the Stampede, %d Golden Kodo heads turn it into a Golden Kodo head for the rest of the round."):format(G.UPGRADE_AT[i]), 1, 1, 1, true)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.beasts[i] = f
  end
  k.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  k.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.06, 0.035, 0.01, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(SUN[1], SUN[2], SUN[3])
  glow:SetAlpha(0.5)
  k.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.8, 0.5)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  k.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, KODO_REEL)
    k.reels[r] = reel
    reel.antGlow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
    reel.bg:SetVertexColor(0.85, 0.6, 0.35)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_kodo")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.65)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  self:BuildKodoPaytable(parent)
  for r = 1, 5 do k.reels[r]:SetRows(randomRows(r)) end
end

function UI:BuildKodoPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_kodo")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffd040MULGORE GOLD PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.45, 0.28, 0.1 })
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
  self.kodo.paytable = p
end

function UI:ToggleKodoPaytable()
  local p = self.kodo.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays per way for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many reels in a row, from the left)")
  local scale = G.Tune.payScale
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(pay[3] * scale * bet), compact(pay[4] * scale * bet), compact(pay[5] * scale * bet)))
  end
  local names = {}
  for i, s in ipairs(G.UPGRADES) do names[i] = ("%d heads: %s"):format(G.UPGRADE_AT[i], G.Symbols[s].name) end
  p.rules:SetText(UI.RulesText({
    { "1024 WAYS", "ffd040", {
      "A symbol pays when it lands on adjacent reels from the left, anywhere on each reel. Every combination is a way.",
      "The |cffff9040SUNSET|r is wild on reels 2, 3 and 4.",
    } },
    { "THE STAMPEDE", "ffd040", {
      ("3 / 4 / 5 |cffffd040GOLD COINS|r anywhere pay %s / %s / %s and start %d / %d / %d free spins."):format(
        compact(G.SCATTER_PAY[3] * bet), compact(G.SCATTER_PAY[4] * bet), compact(G.SCATTER_PAY[5] * bet), G.FREE[3], G.FREE[4], G.FREE[5]),
      "Every Sunset wild carries x2 or x3, and the wilds in a way multiply together.",
      "|cffffd040GOLDEN KODO|r heads pay as kodo and are collected (up to 15). " .. table.concat(names, ", ") .. " turn to Golden Kodo heads for the rest of the round.",
      ("2 / 3 / 4 / 5 coins add %d / %d / %d / %d spins."):format(G.RETRIGGER[2], G.RETRIGGER[3], G.RETRIGGER[4], G.RETRIGGER[5]),
    } },
    UI.RulesNumbers("5,000", "96%", "a straight game: no bonus buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshKodo(s)
  local k = self.kodo
  if not k then return end
  local hd = k.header
  local fs = k.fs
  if fs then
    hd.mid:SetText(("|cffffd040STAMPEDE %d / %d|r"):format(fs.n, fs.total))
  else
    hd.mid:SetText("|cffffd0401024 WAYS|r")
  end
  local heads = fs and fs.heads or 0
  for i, p in ipairs(hd.pips) do
    p:SetShown(fs and true or false)
    if i <= heads then p:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3]) p:SetAlpha(1)
    else p:SetVertexColor(0.4, 0.3, 0.2) p:SetAlpha(0.6) end
  end
  for i, f in ipairs(hd.beasts) do
    f:SetShown(fs and true or false)
    local on = fs and fs.gold[G.UPGRADES[i]]
    f.icon:SetVertexColor(on and 1 or 0.6, on and 0.85 or 0.6, on and 0.35 or 0.6)
    f.icon:SetDesaturated(not on)
    f.glow:SetShown(on and true or false)
  end
end

function UI:KodoStartReels()
  local k = self.kodo
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do k.reels[r]:Start((r - 1) * 0.05) end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:KodoAbort()
  local k = self.kodo
  if not k then return end
  for r = 1, 5 do
    local reel = k.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:KodoFrame(dt)
  local k = self.kodo
  if not k or not k.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 9) + 0.1 * sin(t * 21)
  for r = 1, 5 do
    local reel = k.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
  end
  for _, f in ipairs(k.header.beasts) do
    if f.glow:IsShown() then f.glow:SetAlpha(0.5 + 0.3 * sin(t * 5)) end
  end
  k.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  table.sort(wins, function(a, c) return a.x > c.x end)
  local parts = {}
  for i = 1, min(2, #wins) do
    local w = wins[i]
    local m = w.mult > 1.001 and (" x%s"):format(w.mult == floor(w.mult) and tostring(w.mult) or ("%.1f"):format(w.mult)) or ""
    parts[#parts + 1] = ("%d x %s, %d way%s%s - %s"):format(w.n, G.Symbols[w.sym].name, w.ways, w.ways == 1 and "" or "s", m,
      compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end
  if #wins > #parts then parts[#parts + 1] = ("+%d more"):format(#wins - #parts) end
  return table.concat(parts, "   ")
end

local lastCall = 0
local function stampedeCall()
  local now = GetTime()
  if now - lastCall > 2.5 then
    lastCall = now
    FX.Voice("kodo", "kodo")
  end
end

function UI:PlayKodo(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local k = self.kodo

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  k.fs = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = k.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:KodoStartReels()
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

  local function cell(r, row) return k.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  ---------------------------------------------------------------- landing
  local function landGrid(grid, mult, after)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local coins = 0
    local function landAt(r)
      local reel = k.reels[r]
      reel.antGlow:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local rows, vals = {}, {}
      for row = 1, ROWS do
        rows[row] = grid[r][row]
        vals[row] = mult and mult[r] and mult[r][row] or nil
      end
      reel:Land(rows, vals, function()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        local coinHere, goldHere = false, false
        for row = 1, ROWS do
          local c = cell(r, row)
          local x, y = FX.Pos(c)
          if rows[row] == COIN then
            coinHere = true
            coins = coins + 1
            FX.Shockwave(x, y, 80, GOLDC[1], GOLDC[2], GOLDC[3])
            FX.Sparkles(x, y, 10, 50, GOLDC[1], GOLDC[2], GOLDC[3])
            FX.Pop(c.holder, 1.35, 1, 0.35)
          elseif rows[row] == GOLD then
            goldHere = true
            FX.Sparkles(x, y, 12, 60, GOLDC[1], GOLDC[2], GOLDC[3])
            FX.Pop(c.holder, 1.3, 1, 0.35)
          elseif rows[row] == WILD then
            FX.Sparkles(x, y, 6, 40, SUN[1], SUN[2], SUN[3])
            if vals[row] then FX.Pop(c.holder, 1.25, 1, 0.3) end
          end
        end
        if coinHere then FX.Sound("scatter" .. min(3, coins)) end
        if goldHere then FX.Sound("coin") end
        if r == 5 then
          FX.StopSound(self.loopSound)
          self.loopSound = nil
          after()
        else
          local antic = coins == 2 and r >= 2 and not k.fs
          W(antic and 0 or 0.2, function()
            if antic then
              local nr = k.reels[r + 1]
              nr.antGlow:Show()
              FX.Tween(1.2, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
              self.antSound = FX.Sound("anticipation")
              self.status:SetText("|cffffd040The herd stirs... one more gold coin!|r")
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
        for _, w in ipairs(st.wins) do
          for r = 1, w.n do
            for row = 1, ROWS do
              local x = st.grid[r][row]
              if x == w.sym or x == WILD or (w.sym == KODO and x == GOLD) then hit[r * 10 + row] = true end
            end
          end
        end
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c then
              if hit[r * 10 + row] then
                c.glow:SetVertexColor(1, 0.75, 0.3)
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
        if st.win >= 10 then stampedeCall() end
        self.lightMode = "win"
        addRunning(st.win, 0.6)
        W(st.win >= 5 and 1.4 or (k.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    if (st.got or 0) > 0 then
      list[#list + 1] = function(go)
        -- the Golden Kodo heads fly to the meter
        local n = 0
        for r = 1, 5 do
          for row = 1, ROWS do
            if st.grid[r][row] == GOLD then
              n = n + 1
              local c = cell(r, row)
              local pip = k.header.pips[min(G.MAX_HEADS, k.fs.heads + n)]
              self:FlyCoin(c, pip, (n - 1) * 0.08, function() FX.Sound("coin") end, GOLDC)
            end
          end
        end
        W(0.6 + n * 0.08, function()
          k.fs.heads = st.heads
          self:RefreshKodo(S())
          self.status:SetText(("|cffffd040+%d GOLDEN KODO|r |cffaaaaaa%d / %d heads|r"):format(st.got, st.heads, G.MAX_HEADS))
          W(0.4, go)
        end)
      end
    end
    for _, beast in ipairs(st.turned or {}) do
      list[#list + 1] = function(go)
        k.fs.gold[beast] = true
        FX.Sound("jackpot")
        stampedeCall()
        FX.Shake(self.content, 5, 0.4)
        self:ShowOverlay(G.Symbols[beast].name:upper(), colorText(GOLDC, "TURNS TO GOLD"), GOLDC, "it pays as a Golden Kodo for the rest of the Stampede")
        self:RefreshKodo(S())
        W(2.2, function() self:HideOverlay() W(0.2, go) end)
      end
    end
    if (st.coins or 0) >= 3 or (st.retrigger or 0) > 0 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c and st.grid[r][row] == COIN then
              c.glow:SetVertexColor(GOLDC[1], GOLDC[2], GOLDC[3])
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.Sparkles(x, y, 14, 70, GOLDC[1], GOLDC[2], GOLDC[3])
            end
          end
        end
        if st.type == "fs_spin" then
          k.fs.total = k.fs.total + st.retrigger
          FX.Sound("freespins")
          self:ShowOverlay("+" .. st.retrigger .. " FREE SPINS", colorText(GOLDC, "THE HERD RUNS ON"), GOLDC)
          self:RefreshKodo(S())
          W(2.0, function() self:HideOverlay() clearMarks() go() end)
        else
          FX.Sound("feature")
          addRunning(st.scatter, 0.6)
          self.status:SetText(("|cffffd040%d GOLD COINS!|r  |cffffffff%s|r"):format(st.coins, ns.Money(G.Payout(st.scatter, bet))))
          W(1.4, function() clearMarks() go() end)
        end
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the Stampede
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    k.fs = { n = 0, total = st.spins, heads = 0, gold = {} }
    self:Tint(1.1, 0.95, 0.7, GOLDC)
    FX.Sound("freespins")
    FX.Voice("kodo", "feature")
    FX.Shake(self.content, 6, 0.5)
    self:ShowOverlay("THE STAMPEDE", ("|cffffffff%d FREE SPINS|r"):format(st.spins), GOLDC,
      "wilds x2 and x3 multiply - collect Golden Kodo heads")
    self:RefreshKodo(S())
    W(2.8, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    k.fs.n = st.n
    k.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshKodo(S())
    FX.Sound("spin_start")
    self:KodoStartReels()
    landGrid(st.grid, st.mult, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, stampedeCall)
    self:ShowOverlay("STAMPEDE WIN", "", GOLDC, ("%d free spins, %d Golden Kodo"):format(st.spins, st.heads))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        k.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshKodo(S())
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
      landGrid(st.grid, nil, function() present(st, nextStep) end)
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
