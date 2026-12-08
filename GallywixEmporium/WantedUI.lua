-- Westfall's Most Wanted: the 5x5, 15-line board, the duel reels, the three
-- bonuses (Deeprun Heist, Duel at Sentinel Hill, Dead Man's Hand), the buys,
-- paytable and playback. It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.WantedEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 58, 6
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local WILD, VS, HEIST, DUEL, DEAD = G.WILD, G.VS, G.HEIST, G.DUEL, G.DEAD

local RED = { 0.95, 0.3, 0.15 }
local GOLD = { 1, 0.8, 0.35 }
local DUST = { 0.9, 0.7, 0.45 }
local FEAT_COLOR = { heist = { 0.55, 0.8, 1 }, duel = { 1, 0.35, 0.2 }, dead = { 0.75, 0.55, 1 } }
local BONUS_SYM = { [HEIST] = "heist", [DUEL] = "duel", [DEAD] = "dead" }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function multColor(v)
  if v >= 50 then return { 1, 0.35, 1 } elseif v >= 10 then return { 1, 0.45, 0.15 } end
  return GOLD
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 2)
  f.plate = tex(f, "BACKGROUND", "tile_wanted")
  f.plate:SetAllPoints()
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 18, FC + 18)
  f.glow:Hide()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 6, -6)
  f.icon:SetPoint("BOTTOMRIGHT", -6, 6)
  f.ring = tex(h, "OVERLAY", "glow", "ADD", 2)
  f.ring:SetPoint("CENTER")
  f.ring:SetSize(FC + 10, FC + 10)
  f.ring:Hide()
  f.label = text(h, MORPH, 11, "THICKOUTLINE")
  f.label:SetPoint("BOTTOM", 0, 2)
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.6)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym, sticky)
  cell.glow:Hide()
  cell.dim:Hide()
  cell.ring:Hide()
  cell.label:SetText("")
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.sym = sym
  if sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    cell.icon:SetVertexColor(1, 1, 1)
    if sym == WILD then
      cell.label:SetText(colorText(GOLD, "WILD"))
    elseif sym == VS then
      cell.label:SetText(colorText(RED, "VS"))
      cell.ring:SetVertexColor(RED[1], RED[2], RED[3])
      cell.ring:Show()
    elseif BONUS_SYM[sym] then
      local col = FEAT_COLOR[BONUS_SYM[sym]]
      cell.ring:SetVertexColor(col[1], col[2], col[3])
      cell.ring:Show()
    end
  else
    cell.icon:SetTexture(nil)
  end
  if sticky then
    cell.ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    cell.ring:Show()
    cell.label:SetText(colorText(GOLD, "STICKY"))
  end
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, 10 do total = total + w[i] end
  local x = random() * total
  for i = 1, 10 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 10
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildWanted(parent)
  local f = { cells = {}, reelFx = {}, colGlow = {} }
  self.wanted = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: the three bonus buys, or the bonus in play
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.9, 0.45, 0.25)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", 8, 0)
  hd.mid:SetText("|cffffd060BUY|r")
  hd.buys = {}
  local x = -4
  for k = #G.MODE_ORDER, 2, -1 do
    local opt = G.MODE_ORDER[k]
    local m = G.MODES[opt]
    local label = ({ heist = "HEIST", duel = "DUEL", dead = "DEAD MAN" })[opt]
    local col = FEAT_COLOR[m.feature]
    local b = skinButton(hd, ("%s %dx"):format(label, m.cost), opt == "dead" and 104 or 84, 20, function() UI:AskBuyWanted(opt) end,
      { col[1] * 0.4, col[2] * 0.4, col[3] * 0.4 })
    b:SetPoint("RIGHT", x, 0)
    x = x - (opt == "dead" and 108 or 88)
    b:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(m.name, col[1], col[2], col[3])
      local what = ({
        heist = "10 free spins. Every wild that lands sticks for the rest of the round.",
        duel = "10 free spins. Duel symbols land far more often, turning reels wild with x2 to x100.",
        dead = "Collect wilds (up to 20) and multipliers (up to x31), then 3 showdown spins with them dealt onto the grid.",
      })[opt]
      GameTooltip:AddLine(what, 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(m.cost, ns.Money(m.cost * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[opt] = b
  end
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", 20, 0)
  bi.extra = text(bi, MORPH, 12, "OUTLINE")
  bi.extra:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the board
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.08, 0.04, 0.02, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(RED[1], RED[2], RED[3])
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.9, 0.55, 0.3)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do f.cells[c][r] = newCell(grid, c, r) end
    -- a duel reel: a blaze over the whole reel and its multiplier
    local rf = CreateFrame("Frame", nil, grid)
    rf:SetSize(FC + 4, GH)
    rf:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    rf:SetFrameLevel(grid:GetFrameLevel() + 7)
    rf.blaze = tex(rf, "ARTWORK", "duelreel", "ADD")
    rf.blaze:SetAllPoints()
    rf.icon = tex(rf, "OVERLAY")
    rf.icon:SetSize(FC - 8, FC - 8)
    rf.icon:SetPoint("CENTER", 0, 26)
    rf.icon:SetTexture(FX.Icon(G.Symbols[VS].icons))
    rf.mult = text(rf, MORPH, 24, "THICKOUTLINE")
    rf.mult:SetPoint("CENTER", 0, -18)
    rf.wild = text(rf, MORPH, 12, "THICKOUTLINE")
    rf.wild:SetPoint("BOTTOM", 0, 10)
    rf.wild:SetText(colorText(GOLD, "WILD REEL"))
    rf:Hide()
    f.reelFx[c] = rf
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(RED[1], RED[2], RED[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.3)
  -- the Dead Man's Hand tally sits in the middle of the board
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 130)
  big.glow:SetVertexColor(FEAT_COLOR.dead[1], FEAT_COLOR.dead[2], FEAT_COLOR.dead[3])
  big.text = text(big, MORPH, 26, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildWantedPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildWantedPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_wanted")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff8050MOST WANTED PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.12, 0.05 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 9, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080IN A ROW ON A LINE:|r|cffaaaaaa    3            4            5|r")
  p.rows = {}
  local y = -70
  local list = { WILD }
  for _, s in ipairs(G.PAYING) do list[#list + 1] = s end
  for i, s in ipairs(list) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 16)
    row:SetPoint("TOP", 0, y - (i - 1) * 17)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(15, 15)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon:SetTexture(FX.Icon(G.Symbols[s].icons))
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetText(G.Symbols[s].name)
    row.cols = {}
    for k = 1, 3 do
      local v = text(row, LEDF, 10, "OUTLINE")
      v:SetPoint("RIGHT", -(3 - k) * 60, 0)
      v:SetWidth(60)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  p.rules = rules
  rules:SetPoint("TOP", 0, y - #list * 17 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.wanted.paytable = p
end

function UI:ToggleWantedPaytable()
  local p = self.wanted.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (15 lines, left to right)")
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 3 do row.cols[k]:SetText(compact(pay[k] * G.Tune.payScale * bet)) end
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffd060", {
      "15 lines on a 5x5 board, paying left to right.",
      "|cffffd060WILD|r stands in for every paying symbol.",
    } },
    { "DUEL REELS", "ff6040", {
      "A VS symbol (reels 2-4) in a win fills its reel, turns it wild and draws a multiplier from |cffff6040x2 to x100|r.",
      "Duel reels on the same line add up, then multiply it.",
    } },
    { "BONUSES", "ffd060", {
      "3 or more of one bonus symbol anywhere start its bonus:",
      "|cff8cccffDEEPRUN HEIST|r: 10 free spins. Every wild that lands sticks for the rest of the round.",
      "|cffff6040DUEL AT SENTINEL HILL|r: 10 free spins. Duel symbols land far more often.",
      "|cffc08cffDEAD MAN'S HAND|r: 3 respins collect wilds (up to 20) and multipliers (up to x31); each new one resets the respins. Then 3 showdown spins, with the wilds dealt onto the grid and every win multiplied.",
    } },
    { "BUYS", "ffd060", {
      "Deeprun Heist 80x your bet. Duel at Sentinel Hill 200x. Dead Man's Hand 400x.",
    } },
    UI.RulesNumbers("12,500", "96.4%", "bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local FEAT_NAME = { heist = "DEEPRUN HEIST", duel = "DUEL AT SENTINEL HILL", dead = "DEAD MAN'S HAND" }

function UI:RefreshWanted(s)
  local f = self.wanted
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  hd.mid:SetShown(fs == nil)
  for _, b in pairs(hd.buys) do b:SetShown(fs == nil and (not s or s.role == "player")) end
  if fs then
    local col = FEAT_COLOR[fs.feature]
    hd.bonus.name:SetText(colorText(col, fs.feature == "duel" and "THE DUEL" or FEAT_NAME[fs.feature]))
    if fs.phase == "collect" then
      hd.bonus.spins:SetText(("|cffffffffRESPINS %d|r"):format(fs.left))
      hd.bonus.extra:SetText(("|cffffd060%d/%d WILDS|r  |cffc08cffx%d|r"):format(fs.wilds, G.MAX_WILDS, fs.mult))
    elseif fs.phase == "showdown" then
      hd.bonus.spins:SetText(("|cffffffffSHOWDOWN %d / %d|r"):format(fs.n, fs.n + fs.left))
      hd.bonus.extra:SetText(("|cffffd060%d WILDS|r  |cffc08cffx%d|r"):format(fs.wilds, fs.mult))
    else
      hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
      hd.bonus.extra:SetText(fs.feature == "heist" and ("|cffffd060%d STICKY|r"):format(fs.sticky or 0) or "")
    end
    return
  end
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("wanted", s.maxBet, s.cap)
  for opt, b in pairs(hd.buys) do b:SetEnabled(ok and s.balance >= G.BuyCost(opt) * bet and true or false) end
end

function UI:AskBuyWanted(opt)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_WANTED", G.MODES[opt].name:gsub("^Buy the ", "the "), ns.Money(G.BuyCost(opt) * self:CurrentBet()))
  if d then d.data = opt end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_WANTED"] = {
  text = "Buy %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(self, data) UI:OnSpinClicked(false, true, data or (self and self.data)) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function hideReels(f)
  for c = 1, COLS do f.reelFx[c]:Hide() end
end

-- The reels spin out: every cell drops away.
function UI:WantedStartReels()
  local f = self.wanted
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  hideReels(f)
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  -- the reels spin: every column scrolls until its result lands
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function() if random() < 0.04 then return ({ HEIST, DUEL, DEAD, VS })[random(4)] end return randomSym() end,
    skip = function(c, r) return f.sticky and f.sticky[c][r] end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:WantedAbort()
  local f = self.wanted
  if not f then return end
  f.spinning = false
  f.big:Hide()
  f.sticky = nil
  hideReels(f)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
end

function UI:WantedFrame(dt)
  local f = self.wanted
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    local rf = f.reelFx[c]
    if rf:IsShown() then rf.blaze:SetAlpha(0.75 + 0.25 * sin(t * 9 + c)) end
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.ring:IsShown() then cell.ring:SetAlpha(0.45 + 0.3 * sin(t * 5 + c + r)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.55 + 0.3 * sin(t * 6)) end
  f.windowGlow:SetAlpha(0.38 + 0.1 * sin(t * 1.7))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local list = {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  local parts = {}
  for i = 1, min(2, #list) do
    local w = list[i]
    parts[#parts + 1] = ("Line %d: %d x %s%s - %s"):format(w.line, w.n, G.Symbols[w.sym].name,
      w.mult > 0 and (" |cffff6040x" .. w.mult .. "|r") or "", compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

local lastShot = 0
local function gunshot()
  local now = GetTime()
  if now - lastShot > 0.25 then
    lastShot = now
    FX.Voice("wanted", "gunshot")
  end
end

function UI:PlayWanted(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.wanted

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.fs = nil
  f.sticky = nil
  f.big:Hide()
  self.tierBase = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:WantedStartReels() end

  local running = 0
  local function addRunning(x, dur)
    local from = running
    running = running + x
    FX.CountUp(self.winLED.value, G.Payout(from, bet), G.Payout(running, bet), (dur or 0.4) * pace(), ns.Money, nil, false)
  end

  local steps = res.steps
  local i = 0
  local nextStep
  local grid
  local function cell(c, r) return f.cells[c][r] end

  local function clearMarks()
    for c = 1, COLS do
      for r = 1, ROWS do
        local ce = cell(c, r)
        ce.glow:Hide()
        ce.dim:Hide()
      end
    end
  end

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  ---------------------------------------------------------------- the reels land
  local function reels(st, after)
    grid = st.grid
    hideReels(f)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.4 - elapsed)
    local seen = { heist = 0, duel = 0, dead = 0 }
    local base = not f.fs
    local function landCol(c)
      H.SpinLand(f, c)
      local moving = 0
      for r = 1, ROWS do
        local ce = cell(c, r)
        local sticky = f.sticky and f.sticky[c][r]
        if not sticky then
          setSym(ce, grid[c][r])
          setOff(ce, GH + FC)
          moving = moving + 1
        end
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local function landed()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        H.LandPuff(cell(c, ROWS))
        for rr = 1, ROWS do
          local sym = grid[c][rr]
          local kind = BONUS_SYM[sym]
          if kind then
            seen[kind] = seen[kind] + 1
            local cc = cell(c, rr)
            local col = FEAT_COLOR[kind]
            local x, y = FX.Pos(cc)
            FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
            FX.Pop(cc.holder, 1.4, 1, 0.35)
            FX.Sound("scatter" .. min(3, seen[kind]))
          elseif sym == VS then
            FX.Pop(cell(c, rr).holder, 1.3, 1, 0.3)
            FX.Sound("ricochet")
          end
        end
        if c == COLS then
            f.spinning = false
          after()
          return
        end
        local tense = base and (seen.heist == 2 or seen.duel == 2 or seen.dead == 2)
        if tense then
          local nc = c + 1
          local cg = f.colGlow[nc]
          cg:Show()
          FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
          self.antSound = FX.Sound("anticipation")
          self.status:SetText("|cffff8050A wanted man rides in... one more!|r")
          W(0.9, function() landCol(nc) end)
        else
          W(0.07, function() landCol(c + 1) end)
        end
      end
      if moving == 0 then landed() return end
      local done = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        if not (f.sticky and f.sticky[c][r]) then
          local from = GH + FC + (ROWS - r) * 10
          FX.Tween(0.28 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
            done = done + 1
            if done == moving then landed() end
          end, Ease.outBack)
        end
      end
    end
    W(first, function() landCol(1) end)
  end

  ---------------------------------------------------------------- a duel reel
  local function expand(st, after)
    local c = st.c
    local rf = f.reelFx[c]
    for r = 1, ROWS do
      local ce = cell(c, r)
      FX.Tween(0.2, function(t) ce.holder:SetAlpha(1 - t * 0.6) end)
    end
    rf.mult:SetText("")
    rf:SetAlpha(0)
    rf:Show()
    FX.Fade(rf, 0, 1, 0.2)
    FX.Sound("whistle")
    self.status:SetText("|cffff6040DUEL!|r")
    -- the duel: the multiplier rolls, two shots ring out, it settles
    local rolls = 0
    local function roll()
      if token ~= UI.playToken then return end
      rolls = rolls + 1
      if rolls < 9 then
        local v = G.VS_MULTS[1 + floor(random() * #G.VS_MULTS)][1]
        rf.mult:SetText(colorText(multColor(v), "x" .. v))
        FX.Sound("tick")
        W(0.07 + rolls * 0.012, roll)
      else
        gunshot()
        W(0.18, function()
          gunshot()
          rf.mult:SetText(colorText(multColor(st.mult), "x" .. st.mult))
          FX.Pop(rf, 1.25, 1, 0.3, Ease.outElastic)
          local x, y = FX.Pos(rf)
          local col = multColor(st.mult)
          FX.Shockwave(x, y, 140, col[1], col[2], col[3])
          FX.Sparkles(x, y, 18, 70, col[1], col[2], col[3])
          if st.mult >= 25 then
            FX.Shake(self.content, 5, 0.3)
            FX.Voice("wanted", "bigwin")
          end
          for r = 1, ROWS do
            local ce = cell(c, r)
            setSym(ce, WILD)
            ce.holder:SetAlpha(0.35)
          end
          W(0.6, after)
        end)
      end
    end
    W(0.5, roll)
  end

  ---------------------------------------------------------------- line wins
  local function wins(st, after)
    local hit = {}
    for _, w in ipairs(st.wins) do
      local line = G.LINES[w.line]
      for c = 1, w.n do hit[c * 10 + line[c]] = true end
    end
    for c = 1, COLS do
      for r = 1, ROWS do
        local ce = cell(c, r)
        if hit[c * 10 + r] then
          ce.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.15, 1, 0.3)
        else
          ce.dim:Show()
        end
      end
    end
    self.status:SetText(describe(st.wins, bet))
    if (st.mult or 1) > 1 then
      local big = f.big
      big.text:SetText(colorText(FEAT_COLOR.dead, ("x%d"):format(st.mult)))
      big:SetAlpha(0)
      big:Show()
      FX.Fade(big, 0, 1, 0.15)
      FX.Pop(big, 1.4, 1, 0.3)
      local bx, by = FX.Pos(big)
      FX.Shockwave(bx, by, 160, FEAT_COLOR.dead[1], FEAT_COLOR.dead[2], FEAT_COLOR.dead[3])
      W(0.8, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) end)
    end
    FX.Sound(st.win >= 5 and "win_big" or "win_small")
    if st.win >= 20 then
      FX.Voice("wanted", "bigwin")
      local x, y = FX.Pos(f.window)
      FX.CoinBurst(x, y, min(30, 8 + floor(st.win / 4)), st.win >= 100 and 1.3 or 1)
      FX.Shake(self.content, st.win >= 100 and 6 or 3, 0.3)
    end
    self.lightMode = "win"
    addRunning(st.win, st.win >= 5 and 0.9 or 0.5)
    W(st.win >= 5 and 1.3 or 0.8, function() clearMarks() after() end)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.trigger then
      list[#list + 1] = function(go)
        local sym = G.FEATURES[st.trigger].sym
        local col = FEAT_COLOR[st.trigger]
        for c = 1, COLS do
          for r = 1, ROWS do
            if grid[c][r] == sym then
              local ce = cell(c, r)
              ce.glow:SetVertexColor(col[1], col[2], col[3])
              ce.glow:Show()
              FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(ce)
              FX.Sparkles(x, y, 12, 50, col[1], col[2], col[3])
              FX.Shockwave(x, y, 90, col[1], col[2], col[3])
            end
          end
        end
        FX.Sound("feature")
        FX.Shake(self.content, 4, 0.3)
        gunshot()
        self.status:SetText(colorText(col, FEAT_NAME[st.trigger] .. "!"))
        W(1.4, function() clearMarks() go() end)
      end
    end
    if st.stuck and f.sticky then
      list[#list + 1] = function(go)
        for _, p in ipairs(st.stuck) do
          f.sticky[p[1]][p[2]] = true
          local ce = cell(p[1], p[2])
          setSym(ce, WILD, true)
          FX.Pop(ce.holder, 1.4, 1, 0.35, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 8, 40, GOLD[1], GOLD[2], GOLD[3])
          FX.Shockwave(x, y, 60, GOLD[1], GOLD[2], GOLD[3])
        end
        f.fs.sticky = (f.fs.sticky or 0) + #st.stuck
        FX.Sound("card")
        self:RefreshWanted(S())
        W(0.5, go)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- the bonuses
  local function fsStart(st)
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    local col = FEAT_COLOR[st.feature]
    f.fs = { feature = st.feature, n = 0, left = st.spins, phase = st.feature == "dead" and "collect" or "spins", wilds = 0, mult = 1, sticky = 0 }
    if st.feature == "heist" then
      f.sticky = {}
      for c = 1, COLS do f.sticky[c] = {} end
    end
    self:Tint(col[1] * 0.4 + 0.75, col[2] * 0.4 + 0.6, col[3] * 0.4 + 0.5, col)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("wanted", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    local hint = ({
      heist = "every wild that lands sticks",
      duel = "duel reels ride in far more often",
      dead = "collect wilds and multipliers - each new one resets the respins",
    })[st.feature]
    local sub = st.feature == "dead" and "|cffffffff3 RESPINS|r" or ("|cffffffff%d FREE SPINS|r"):format(st.spins)
    self:ShowOverlay(FEAT_NAME[st.feature], sub, col, hint)
    self:RefreshWanted(S())
    W(3.0, function()
      self:HideOverlay()
      if st.feature == "dead" then
        -- the board clears for the collection
        for c = 1, COLS do for r = 1, ROWS do setSym(cell(c, r), nil) end end
      end
      W(0.3, nextStep)
    end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshWanted(S())
    self:WantedStartReels()
    W(0.45, nextStep)
  end

  local function collect(st)
    local fs = f.fs
    local list = {}
    FX.Sound("whoosh")
    for _, g in ipairs(st.got) do
      list[#list + 1] = function(go)
        local ce = cell(g[1], g[2])
        if g[3] == "wild" then
          setSym(ce, WILD)
          fs.wilds = fs.wilds + 1
        else
          setSym(ce, nil)
          ce.icon:SetTexture(FX.Icon(G.Symbols[DEAD].icons))
          ce.icon:SetVertexColor(0.8, 0.6, 1)
          ce.label:SetText(colorText(FEAT_COLOR.dead, "+x" .. g[3]))
          fs.mult = fs.mult + g[3]
        end
        setOff(ce, 0)
        FX.Pop(ce.holder, 1.6, 1, 0.35, Ease.outElastic)
        local x, y = FX.Pos(ce)
        local col = g[3] == "wild" and GOLD or FEAT_COLOR.dead
        FX.Sparkles(x, y, 10, 45, col[1], col[2], col[3])
        if g[3] ~= "wild" then FX.Shockwave(x, y, 80, col[1], col[2], col[3]) end
        FX.Sound("card")
        fs.left = G.RESPINS
        self:RefreshWanted(S())
        W(0.22, go)
      end
    end
    list[#list + 1] = function(go)
      fs.wilds, fs.mult, fs.left = st.wilds, st.mult, st.left
      self:RefreshWanted(S())
      if #st.got == 0 then FX.Sound("reel_stop") end
      W(#st.got == 0 and 0.45 or 0.3, go)
    end
    chain(list, nextStep)
  end

  local function showdown(st)
    local fs = f.fs
    fs.phase = "showdown"
    fs.wilds, fs.mult, fs.n, fs.left = st.wilds, st.mult, 0, st.spins
    FX.Sound("whistle")
    gunshot()
    FX.Shake(self.content, 6, 0.45)
    self:ShowOverlay("SHOWDOWN", ("|cffffd060%d WILDS|r  |cffc08cffx%d|r"):format(st.wilds, st.mult), FEAT_COLOR.dead, "3 spins, the wilds dealt onto the board")
    self:RefreshWanted(S())
    W(2.6, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("wanted", "bigwin") end)
    local col = FEAT_COLOR[st.feature]
    local note = st.feature == "dead" and ("%d wilds, x%d"):format(st.wilds or 0, st.mult or 1)
      or st.feature == "heist" and ("%d sticky wilds"):format(f.fs and f.fs.sticky or 0) or ("%d free spins"):format(st.spins)
    self:ShowOverlay(FEAT_NAME[st.feature], "", col, note)
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        f.sticky = nil
        f.big:Hide()
        hideReels(f)
        for c = 1, COLS do for r = 1, ROWS do setSym(cell(c, r), grid and grid[c][r] or randomSym()) end end
        self:Tint(1, 1, 1, nil)
        self:RefreshWanted(S())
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
    if t == "reels" then
      reels(st, nextStep)
    elseif t == "expand" then
      expand(st, nextStep)
    elseif t == "wins" then
      wins(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      self.status:SetText(colorText(FEAT_COLOR[st.feature], FEAT_NAME[st.feature] .. " bought"))
      W(0.6, nextStep)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "collect" then
      collect(st)
    elseif t == "showdown" then
      showdown(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 12,500x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
