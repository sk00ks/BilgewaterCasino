-- Genn Greymane's Gilneas Moonrage: the machine's reel window, header (free-spin
-- counter and bonus buy), paytable and spin playback. It sits in the shared
-- cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.WorgenEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton, tooltip = H.tex, H.text, H.compact, H.skinButton, H.tooltip
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, SCAT = G.WILD, G.SCAT
local ELEM = G.ELEMENTS
local MOON = { 0.55, 0.95, 0.7 }

local function colorText(c, s)
  return ("|cff%02x%02x%02x%s|r"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255), s)
end

local function elemList(set)
  local parts = {}
  for e = 1, 4 do if set[e] then parts[#parts + 1] = colorText(ELEM[e].color, ELEM[e].name:upper()) end end
  return table.concat(parts, "  ")
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setWorgenCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
  c.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(0.66, 0.8, 0.72)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  if sym == WILD then
    c.plate:SetVertexColor(1, 0.85, 0.4)
    c.fire:SetVertexColor(MOON[1], MOON[2], MOON[3])
    c.fire:Show()
    c.label:SetText("|cffffd100WILD|r")
  elseif sym == SCAT then
    local el = e.val and ELEM[e.val]
    local col = el and el.color or { 0.7, 1, 0.8 }
    c.plate:SetVertexColor(col[1], col[2], col[3])
    c.fire:SetVertexColor(col[1], col[2], col[3])
    c.fire:Show()
    c.label:SetText(el and colorText(col, el.name:upper()) or "|cffc8ffd8SIGIL|r")
  elseif sym == G.PAYING[1] or sym == G.PAYING[2] then
    c.plate:SetVertexColor(0.85, 0.95, 0.88)
  end
end

local function stripsNow()
  local w = UI.worgen
  if w and w.fs then return w.fs.blood and G.Strips.blood or G.Strips.fs end
  return G.Strips.base
end

local WORGEN_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local strip = stripsNow()[r]
    return { sym = strip[((-k) % #strip) + 1] }
  end,
  set = setWorgenCell,
}

local function lockCells(reel, color)
  for row = 1, ROWS do
    local c = reel.rowCell[row]
    if c then
      c.lock:SetVertexColor(color[1], color[2], color[3])
      c.lock:Show()
    end
  end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildWorgen(parent)
  local w = { reels = {}, ghosts = {}, held = {} }
  self.worgen = w
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  w.stage = stage

  -- header: lines / free-spin counter / bonus buy
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.45, 0.7, 0.55)
  hd.left = text(hd, MORPH, 11, "OUTLINE")
  hd.left:SetPoint("LEFT", 10, 0)
  hd.left:SetText("|cffc8ffd850 LINES|r")
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", -18, 0)
  hd.buy = skinButton(hd, "BUY BONUS", 104, 20, function() UI:AskBuyWorgen() end, { 0.22, 0.45, 0.3 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(b)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Moonrage", 0.8, 1, 0.85)
    GameTooltip:AddLine(("%d free spins with 3 random sigil blessings, for %dx your bet (%s)."):format(
      G.FREE_SPINS, G.BUY_COST, ns.Money(G.BUY_COST * UI:CurrentBet())), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  w.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  w.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.01, 0.025, 0.015, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(MOON[1], MOON[2], MOON[3])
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
    local reel = H.newReel(grid, r, WORGEN_REEL)
    w.reels[r] = reel
    reel.antGlow:SetVertexColor(MOON[1], MOON[2], MOON[3])
    reel.bg:SetVertexColor(0.6, 0.85, 0.7)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_worgen")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.7)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  -- Moonrage Howl: a worgen tears down the reel and turns it wild
  for r = 1, 5 do
    local g = CreateFrame("Frame", nil, win)
    g:SetSize(CELL + 6, VIS)
    g:SetPoint("CENTER", grid, "TOPLEFT", (r - 1) * SYM_H + CELL / 2, -VIS / 2)
    g:SetFrameLevel(grid:GetFrameLevel() + 6)
    g:SetClipsChildren(true)
    g.bg = tex(g, "BACKGROUND", "reelbg")
    g.bg:SetAllPoints()
    g.bg:SetVertexColor(0.35, 0.6, 0.45)
    g.glow = tex(g, "BORDER", "glow", "ADD")
    g.glow:SetPoint("CENTER")
    g.glow:SetSize(CELL * 2.2, VIS)
    g.glow:SetVertexColor(0.5, 1, 0.65)
    g.icon = tex(g, "ARTWORK")
    g.icon:SetSize(CELL + 10, CELL + 10)
    g.icon:SetPoint("CENTER")
    g.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    g.icon:SetTexture(FX.Icon(G.Symbols[WILD].icons))
    g.icon:SetVertexColor(0.85, 1, 0.9)
    g.claws = tex(g, "OVERLAY", "claws", "ADD")
    g.claws:SetAllPoints()
    g.claws:SetVertexColor(0.8, 1, 0.85)
    g.title = text(g, MORPH, 17, "THICKOUTLINE")
    g.title:SetPoint("TOP", 0, -14)
    g.title:SetText("|cffc8ffd8MOONRAGE|r")
    g.sub = text(g, MORPH, 17, "THICKOUTLINE")
    g.sub:SetPoint("BOTTOM", 0, 14)
    g.sub:SetText("|cffc8ffd8HOWL|r")
    g:Hide()
    w.ghosts[r] = g
  end

  self:BuildWorgenPaytable(parent)

  -- starting screen
  for r = 1, 5 do
    local strip = G.Strips.base[r]
    local stop = floor(random() * #strip)
    local rows = {}
    for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
    w.reels[r]:SetRows(rows)
  end
end

function UI:BuildWorgenPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffc8ffd8GILNEAS MOONRAGE PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.5, 0.12, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -58
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 22)
    row:SetPoint("TOP", 0, y - (i - 1) * 23)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(20, 20)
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
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #G.PAYING * 23 - 6)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  local el = {}
  for e = 1, 4 do el[#el + 1] = colorText(ELEM[e].color, ELEM[e].name:upper()) .. " " .. ELEM[e].desc end
  rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "c8ffd8", {
      "50 lines, paying left to right. The table shows the pay per line at your bet.",
      "Every symbol lands in tall stacks.",
      "The |cffffd100WORGEN|r is wild on reels 2-4 and lands stacked.",
    } },
    { "MOONRAGE HOWL", "c8ffd8", {
      "At random, a Howl can turn any of reels 2-5 fully wild.",
    } },
    { "FREE SPINS: THE MOONRAGE", "c8ffd8", {
      ("3 Gilnean Sigils on reels 2-4 start %d free spins."):format(G.FREE_SPINS),
      "Each sigil brings a pack blessing for the round:",
      el[1], el[2], el[3], el[4],
      ("3 more sigils in the free spins add %d spins (up to %d) and their blessings."):format(G.RETRIGGER, G.MAX_FREE_SPINS),
    } },
    { "BUY BONUS", "c8ffd8", {
      ("Starts the Moonrage for %dx your bet, with 3 random blessings."):format(G.BUY_COST),
    } },
    UI.RulesNumbers("5,000", "96%", "bought or not"),
  }))
  self:RulesPage(p)
  p:Hide()
  self.worgen.paytable = p
end

function UI:ToggleWorgenPaytable()
  local p = self.worgen.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many in a row on a line, from the left)")
  for _, row in ipairs(p.rows) do
    local sym = row.sym
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(G.Pays(sym, 3) * bet), compact(G.Pays(sym, 4) * bet), compact(G.Pays(sym, 5) * bet)))
  end
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshWorgen(s)
  local w = self.worgen
  if not w then return end
  local hd = w.header
  if w.fs then
    hd.mid:SetText(("|cffffffffFREE SPIN %d / %d|r   %s"):format(w.fs.n, w.fs.total, elemList(w.fs.elems)))
  else
    hd.mid:SetText("|cffc8ffd8MAX WIN|r |cffffffff5000x|r")
  end
  local bet = self:CurrentBet()
  hd.buy.text:SetText(("BUY %dx"):format(G.BUY_COST))
  local ok = s and s.role == "player" and s.verified and not s.pending and not self.playing and not self.awaiting
    and self.auto == 0 and s.balance >= G.BUY_COST * bet
  hd.buy:SetEnabled(ok and true or false)
  hd.buy:SetShown(not s or s.role == "player")
end

function UI:AskBuyWorgen()
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local bet = self:CurrentBet()
  local dialog = StaticPopup_Show("BILGEWATERCASINO_BUY_WORGEN", ns.Money(G.BUY_COST * bet), tostring(G.FREE_SPINS))
  if dialog then dialog.data = bet end
end

StaticPopupDialogs["BILGEWATERCASINO_BUY_WORGEN"] = {
  text = "Buy Genn Greymane's Moonrage for %s?\n\n%s free spins with 3 random sigil blessings.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:WorgenStartReels()
  local w = self.worgen
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do
    if not w.held[r] then
      w.ghosts[r]:Hide()
      w.reels[r]:Start((r - 1) * 0.05)
    end
  end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

local function randomRows(r)
  local strip = G.Strips.base[r]
  local stop = floor(random() * #strip)
  local rows = {}
  for row = 1, ROWS do rows[row] = strip[(stop + row - 1) % #strip + 1] end
  return rows
end

function UI:WorgenAbort()
  local w = self.worgen
  if not w then return end
  for r = 1, 5 do
    local reel = w.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:WorgenFrame(dt)
  local w = self.worgen
  if not w or not w.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.55 + 0.2 * sin(t * 11) + 0.1 * sin(t * 23)
  for r = 1, 5 do
    local reel = w.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.lock:IsShown() then c.lock:SetAlpha(0.6 + 0.3 * sin(t * 5 + i + r)) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
        H.WinHop(c, t)
      end
    end
    local g = w.ghosts[r]
    if g:IsShown() then
      g.glow:SetAlpha(0.6 + 0.3 * sin(t * 6 + r))
      g.claws:SetAlpha(0.55 + 0.35 * sin(t * 9 + r))
    end
  end
  w.windowGlow:SetAlpha(0.45 + 0.12 * sin(t * 2.5))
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
  local s = table.concat(parts, "   ")
  if #parts > 1 and #s > 64 then parts = { parts[1] } end -- too long for one line: keep the biggest
  if #order > #parts then parts[#parts + 1] = ("+%d more"):format(#order - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayWorgen(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local w = self.worgen

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  w.fs = nil
  for r = 1, 5 do
    w.held[r] = nil
    w.ghosts[r]:Hide()
  end
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = w.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:WorgenStartReels()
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
  local function landGrid(st, after)
    local g = st.orig
    local vals = { {}, {}, {}, {}, {} }
    for k = 1, #st.totems do
      local t = st.totems[k]
      vals[t.r][t.row] = t.elem
    end
    -- anticipation on reel 4 when reels 2 and 3 both show a totem
    local seen = {}
    for r = 2, 3 do
      for row = 1, ROWS do if g[r][row] == SCAT then seen[r] = true end end
    end
    local antic4 = seen[2] and seen[3]

    local toLand = {}
    for r = 1, 5 do if not w.held[r] then toLand[#toLand + 1] = r end end
    if #toLand == 0 then
      FX.StopSound(self.loopSound)
      self.loopSound = nil
      return after()
    end
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local stopped, totemsSeen, growled = 0, 0, false
    local function landAt(k)
      local r = toLand[k]
      local function doLand()
        local reel = w.reels[r]
        reel.antGlow:Hide()
        if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
        local rows = { g[r][1], g[r][2], g[r][3], g[r][4] }
        reel:Land(rows, vals[r], function()
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(reel.clip)
          local wildCount, hasTotem = 0, false
          for row = 1, ROWS do
            local c = cell(r, row)
            local sy = rows[row]
            local x, y = FX.Pos(c)
            if sy == SCAT then
              hasTotem = true
              local col = vals[r][row] and ELEM[vals[r][row]].color or MOON
              FX.Shockwave(x, y, 80, col[1], col[2], col[3])
              FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
              FX.Pop(c.holder, 1.35, 1, 0.35)
            elseif sy == WILD then
              wildCount = wildCount + 1
              FX.Sparkles(x, y, 4, 40, 0.6, 1, 0.75)
            end
          end
          if hasTotem then
            totemsSeen = totemsSeen + 1
            FX.Sound("drum")
            FX.Sound("scatter" .. min(3, totemsSeen))
          end
          if wildCount == ROWS then
            FX.Sound("nudge")
            FX.Pop(reel.clip, 1.04, 1, 0.3)
            local x, y = FX.Pos(reel.clip)
            FX.Shockwave(x, y, 120, MOON[1], MOON[2], MOON[3])
            if not growled then growled = true FX.Voice("worgen", "growl") end
          end
          stopped = stopped + 1
          if stopped == #toLand then
            FX.StopSound(self.loopSound)
            self.loopSound = nil
            after()
          end
        end, 4)
        if k < #toLand then W(0.2, function() landAt(k + 1) end) end
      end
      if r == 4 and antic4 then
        local reel = w.reels[r]
        reel.antGlow:Show()
        FX.Tween(1.3, function(t) reel.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
        self.antSound = FX.Sound("anticipation")
        self.status:SetText(w.fs and "|cffc8ffd8Two sigils... one more for 10 spins!|r" or "|cffc8ffd8The moon rises... one more sigil!|r")
        W(1.3, doLand)
      else
        doLand()
      end
    end
    W(first, function() landAt(1) end)
  end

  -- a bought Moonrage starts with the reels still spinning: stop them anywhere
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
        w.reels[r]:Land(randomRows(r), nil, function()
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

  ---------------------------------------------------------------- presenting a spin
  local function present(st, after)
    local list = {}
    if st.howl then
      list[#list + 1] = function(go)
        local r = st.howl
        local gh = w.ghosts[r]
        self.status:SetText("|cffc8ffd8MOONRAGE HOWL!|r |cffaaaaaaA worgen tears the reel wild.|r")
        FX.Sound("howl")
        FX.Voice("worgen", "howl")
        FX.Shake(self.content, 4, 0.3)
        gh:SetHeight(CELL)
        gh:SetAlpha(0)
        gh:Show()
        FX.Tween(0.6, function(t) gh:SetHeight(CELL + (VIS - CELL) * t) gh:SetAlpha(min(1, t * 2)) end, nil, Ease.outBack)
        local x, y = FX.Pos(gh)
        FX.Sparkles(x, y, 24, 110, 0.6, 1, 0.75)
        FX.Shockwave(x, y, 140, 0.5, 1, 0.65)
        W(1.1, function()
          w.reels[r]:SetRows({ WILD, WILD, WILD, WILD })
          FX.Fade(gh, 1, 0, 0.35, function() gh:Hide() end)
          for row = 1, ROWS do FX.Pop(cell(r, row).holder, 1.25, 1, 0.3) end
          W(0.4, go)
        end)
      end
    end
    -- reels Greymane holds this spin keep their glow
    if st.held then
      for k = 1, #st.held do lockCells(w.reels[st.held[k]], ELEM[2].color) end
    end
    -- reels Greymane will hold for the next spins
    if st.stuck and #st.stuck > 0 then
      list[#list + 1] = function(go)
        local newOnes = 0
        for k = 1, #st.stuck do
          local r = st.stuck[k]
          lockCells(w.reels[r], ELEM[2].color)
          if not w.held[r] then
            newOnes = newOnes + 1
            local x, y = FX.Pos(w.reels[r].clip)
            FX.Shockwave(x, y, 120, ELEM[2].color[1], ELEM[2].color[2], ELEM[2].color[3])
          end
        end
        if newOnes > 0 then
          FX.Sound("slam")
          FX.Shake(self.content, 4, 0.3)
          self.status:SetText(colorText(ELEM[2].color, "GREYMANE") .. " |cffaaaaaaholds the wild reel in place!|r")
          FX.Voice("worgen", "growl")
          W(0.7, go)
        else
          go()
        end
      end
    end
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
                c.glow:SetVertexColor(0.65, 1, 0.75)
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
        W(st.win >= 5 and 1.4 or (w.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    local nT = st.totems and #st.totems or 0
    if (st.type == "spin" and nT >= 3) or (st.retrigger and st.retrigger > 0) then
      list[#list + 1] = function(go)
        for k = 1, nT do
          local t = st.totems[k]
          local c = cell(t.r, t.row)
          local col = ELEM[t.elem].color
          c.glow:SetVertexColor(col[1], col[2], col[3])
          c.glow:Show()
          FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(c)
          FX.Sparkles(x, y, 14, 70, col[1], col[2], col[3])
        end
        FX.Sound("feature")
        if st.type == "spin" then
          self.status:SetText("|cffc8ffd8" .. nT .. " GILNEAN SIGILS!|r")
          FX.Voice("worgen", "feature")
          W(1.2, function() clearMarks() go() end)
        else
          w.fs.total = w.fs.total + st.retrigger
          local joined = ""
          if st.newElems and #st.newElems > 0 then
            local set = {}
            for k = 1, #st.newElems do
              set[st.newElems[k]] = true
              w.fs.elems[st.newElems[k]] = true
              if st.newElems[k] == 1 then w.fs.blood = true end
            end
            joined = elemList(set) .. " joins the pack"
          end
          FX.Sound("freespins")
          self:ShowOverlay("+" .. st.retrigger .. " FREE SPINS", joined, MOON)
          self:RefreshWorgen(S())
          W(2.0, function() self:HideOverlay() clearMarks() go() end)
        end
      end
    elseif st.type == "fs_spin" and st.newElems and #st.newElems > 0 then
      -- a sigil brought a new blessing without a retrigger
      list[#list + 1] = function(go)
        local set = {}
        for k = 1, #st.newElems do
          set[st.newElems[k]] = true
          w.fs.elems[st.newElems[k]] = true
          if st.newElems[k] == 1 then w.fs.blood = true end
        end
        for k = 1, nT do
          local t = st.totems[k]
          local c = cell(t.r, t.row)
          local x, y = FX.Pos(c)
          local col = ELEM[t.elem].color
          FX.Shockwave(x, y, 110, col[1], col[2], col[3])
          FX.Pop(c.holder, 1.4, 1, 0.4, Ease.outElastic)
        end
        FX.Sound("freespins")
        self.status:SetText(elemList(set) .. " |cffaaaaaajoins the pack!|r")
        self:RefreshWorgen(S())
        W(1.0, go)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    local function begin()
      self.featureHit = true
      self.lightMode = "feature"
      clearMarks()
      local set = {}
      for k = 1, #st.elems do set[st.elems[k]] = true end
      w.fs = { n = 0, total = st.spins, elems = set, blood = set[1] }
      self:Tint(0.75, 0.9, 1.25, MOON)
      FX.Sound("freespins")
      W(0.3, function() FX.Voice("worgen", "howl") end)
      W(1.2, function() FX.Voice("worgen", "feature") end)
      FX.Shake(self.content, 6, 0.4)
      local hint = {}
      for e = 1, 4 do if set[e] then hint[#hint + 1] = ELEM[e].name .. ": " .. ELEM[e].desc end end
      self:ShowOverlay("THE MOONRAGE", ("|cffffffff%d FREE SPINS|r\n%s"):format(st.spins, elemList(set)), MOON,
        table.concat(hint, "   "))
      self:RefreshWorgen(S())
      W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
    end
    if st.bought then settle(begin) else begin() end
  end

  local function fsSpin(st)
    w.fs.n = st.n
    w.fs.total = st.n + st.left - (st.retrigger or 0)
    for r = 1, 5 do w.held[r] = nil end
    for k = 1, #st.held do w.held[st.held[k]] = true end
    self:RefreshWorgen(S())
    FX.Sound("spin_start")
    self:WorgenStartReels()
    landGrid(st, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    for r = 1, 5 do w.held[r] = nil end
    FX.Sound("collect")
    W(0.4, function() FX.Voice("worgen", "howl") end)
    self:ShowOverlay("MOONRAGE WIN", "", MOON, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        w.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshWorgen(S())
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
      landGrid(st, function() present(st, nextStep) end)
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
