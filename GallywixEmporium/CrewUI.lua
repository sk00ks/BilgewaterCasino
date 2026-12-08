-- Kel'Thuzad's Plague Crew: the 5x5 / 19-line grid with Mr. Bigglesworth's wild
-- multipliers, Epic Drops, the Naxxramas bonus reels (reel multipliers fed by skulls
-- and cats, sticky and epic ones), best-of bonuses, bonus hunt / epic spins / buys,
-- paytable and playback. It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.CrewEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 50, 4
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local MH = 30 -- the reel multiplier strip
local WILD, SCAT, BEST = G.WILD, G.SCAT, G.BEST

local FROST = { 0.55, 0.9, 1 }
local PLAGUE = { 0.45, 1, 0.4 }
local BONE = { 0.95, 0.92, 0.8 }
local GOLD = { 1, 0.82, 0.3 }
local SKULL_COL = { 0.6, 1, 0.5 }
local CAT_COL = { 1, 0.75, 0.3 }

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function money(x, bet) return compact(G.Payout(x, bet)) end
local function fmtM(x)
  if x >= 1000 then return compact(floor(x)) .. "x" end
  return floor(x + 0.5) .. "x"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 3)
  -- an empty slot on the bonus reels, so a respin that lands nothing still reads as a board
  f.socket = f:CreateTexture(nil, "BACKGROUND")
  f.socket:SetColorTexture(0.1, 0.2, 0.15, 0.6)
  f.socket:SetPoint("TOPLEFT", 2, -2)
  f.socket:SetPoint("BOTTOMRIGHT", -2, 2)
  f.socket:Hide()
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 16, FC + 16)
  f.glow:Hide()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 5, -5)
  f.icon:SetPoint("BOTTOMRIGHT", -5, 5)
  f.fire = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.fire:SetPoint("CENTER")
  f.fire:SetSize(FC + 14, FC + 14)
  f.fire:Hide()
  f.ice = tex(h, "OVERLAY", "tileglow", "ADD", 3)
  f.ice:SetPoint("CENTER")
  f.ice:SetSize(FC + 6, FC + 6)
  f.ice:SetVertexColor(FROST[1], FROST[2], FROST[3])
  f.ice:Hide()
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  f.value = text(h, MORPH, 14, "THICKOUTLINE")
  f.value:SetPoint("BOTTOM", 0, 1)
  f.tag = text(h, FRIZ, 8, "OUTLINE")
  f.tag:SetPoint("TOP", 0, -1)
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function reset(cell)
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.ice:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.value:SetText("")
  cell.tag:SetText("")
  cell.bonus = nil
end

local function setSym(cell, sym, mult)
  reset(cell)
  cell.sym = sym
  if sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym == WILD then
      cell.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
      cell.fire:Show()
      if mult then cell.value:SetText(colorText(GOLD, "x" .. mult)) end
    elseif sym == SCAT then
      cell.fire:SetVertexColor(PLAGUE[1], PLAGUE[2], PLAGUE[3])
      cell.fire:Show()
    elseif sym == BEST then
      cell.fire:SetVertexColor(FROST[1], FROST[2], FROST[3])
      cell.fire:Show()
    end
  else
    cell.icon:SetTexture(nil)
  end
end

-- a bonus reel cell: blank, or a skull / cat (sticky, epic)
local function setBonus(cell, e)
  reset(cell)
  cell.sym = nil
  if not e then
    cell.icon:SetTexture(nil)
    return
  end
  local kind, val = e[3], e[4]
  local info = G.KIND_INFO[kind]
  local isSkull = info[1] == "skull"
  local col = isSkull and SKULL_COL or CAT_COL
  cell.icon:SetTexture(FX.Icon(G.BonusSyms[info[1]].icons))
  cell.value:SetText(colorText(col, (isSkull and "+" or "x") .. val))
  if info.epic then
    cell.fire:SetVertexColor(PLAGUE[1], PLAGUE[2], PLAGUE[3])
    cell.fire:Show()
    cell.tag:SetText(colorText(PLAGUE, "EPIC"))
  end
  if info.sticky then
    cell.ice:Show()
    if not info.epic then cell.tag:SetText(colorText(FROST, "STICKY")) end
  end
  cell.bonus = e
end

-- a bonus reel cell while it spins: a faint skull or cat going past, or nothing
local function setBlur(cell, kind)
  reset(cell)
  cell.sym = nil
  if kind and G.BonusSyms[kind] then
    cell.icon:SetTexture(FX.Icon(G.BonusSyms[kind].icons))
    cell.icon:SetAlpha(0.4)
  else
    cell.icon:SetTexture(nil)
  end
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, G.NPAY do total = total + w[i] end
  local x = random() * total
  for i = 1, G.NPAY do
    x = x - w[i]
    if x < 0 then return i end
  end
  return G.NPAY
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local MODE_CYCLE = { base = "hunt", hunt = "epic", epic = "base" }
local MODE_LABEL = { base = "NORMAL", hunt = "HUNT 5x", epic = "EPIC 200x" }

function UI:CrewMode()
  local m = ns.db and ns.db.crewMode
  if m == "hunt" or m == "epic" then return m end
  return "base"
end

local function setMeters(f, list, start)
  for c = 1, COLS do
    local m = f.meters[c]
    local v = list and list[c] or start
    m.val = v
    m.text:SetText(v and colorText(v > 1 and GOLD or BONE, fmtM(v)) or "")
  end
end

function UI:BuildCrew(parent)
  local f = { cells = {}, colGlow = {}, meters = {} }
  self.crew = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode / buys, or the bonus
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.5, 0.9, 0.85)
  hd.mode = skinButton(hd, "NORMAL", 84, 20, function()
    if UI.playing or UI.awaiting then return end
    ns.db.crewMode = MODE_CYCLE[UI:CrewMode()]
    FX.Sound("click")
    UI:Refresh()
  end, { 0.08, 0.26, 0.3 })
  hd.mode:SetPoint("LEFT", 4, 0)
  hd.mode:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Spin mode (click to change)", FROST[1], FROST[2], FROST[3])
    GameTooltip:AddLine("|cffffffffNormal|r: 1x your bet.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffBonus Hunt|r: %dx your bet, 10x the bonus chance."):format(G.BuyCost("hunt")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffEpic Drop spins|r: %dx your bet, every spin is an Epic Drop with 15 or more skulls and cats."):format(G.BuyCost("epic")), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  hd.mode:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", hd.mode, "RIGHT", 6, 0)
  hd.mid:SetPoint("RIGHT", -214, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.buys = {}
  local function buyButton(key, w)
    local b = skinButton(hd, "", w, 20, function()
      UI:AskBuyCrew(UI:CrewBuyMode(key))
    end, { 0.1, 0.3, 0.2 })
    b:SetScript("OnEnter", function(bt)
      local mode = UI:CrewBuyMode(key)
      local M = G.MODES[mode]
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(M.name, PLAGUE[1], PLAGUE[2], PLAGUE[3])
      GameTooltip:AddLine((M.buy == 2 and "The Super Bonus: its first spin drops at least 7 skulls and cats." or "The Bonus: 3 respins, reel multipliers start at 1x.")
        .. (M.best and " Played three times; you get the best." or ""), 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost(mode), ns.Money(G.BuyCost(mode) * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[key] = b
    return b
  end
  hd.bestBtn = skinButton(hd, "BEST OF", 62, 20, function()
    if UI.playing or UI.awaiting then return end
    ns.db.crewBest = not ns.db.crewBest
    FX.Sound("click")
    UI:Refresh()
  end, { 0.1, 0.22, 0.32 })
  hd.bestBtn:SetPoint("RIGHT", -4, 0)
  hd.bestBtn:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Best Of", FROST[1], FROST[2], FROST[3])
    GameTooltip:AddLine("When lit, the buys play their bonus three times and pay the best one (200x / 500x).", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.bestBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buyButton("super", 74):SetPoint("RIGHT", hd.bestBtn, "LEFT", -4, 0)
  buyButton("bonus", 74):SetPoint("RIGHT", hd.buys.super, "LEFT", -4, 0)
  local bi = CreateFrame("Frame", nil, hd)
  bi:SetAllPoints()
  bi:Hide()
  bi.name = text(bi, MORPH, 12, "OUTLINE")
  bi.name:SetPoint("LEFT", 8, 0)
  bi.spins = text(bi, MORPH, 12, "OUTLINE")
  bi.spins:SetPoint("CENTER", 20, 0)
  bi.won = text(bi, MORPH, 12, "OUTLINE")
  bi.won:SetPoint("RIGHT", -8, 0)
  hd.bonus = bi
  f.header = hd

  -- the grid window, with the reel multiplier strip on top
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + MH + 20)
  win:SetPoint("TOP", 0, -134)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.02, 0.05, 0.06, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(FROST[1], FROST[2], FROST[3])
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(0.75, 0.95, 1)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local strip = CreateFrame("Frame", nil, win)
  strip:SetSize(GW, MH)
  strip:SetPoint("TOP", 0, -6)
  strip:SetFrameLevel(win:GetFrameLevel() + 8)
  f.strip = strip
  strip.lines = text(strip, MORPH, 13, "OUTLINE")
  strip.lines:SetPoint("CENTER")
  strip.lines:SetText("|cffd8f4ff19 LINES|r  |cffaaaaaa-  Mr. Bigglesworth multiplies up to x20|r")
  for c = 1, COLS do
    local m = CreateFrame("Frame", nil, strip)
    m:SetSize(FC, MH - 4)
    m:SetPoint("LEFT", (c - 1) * STEP, 0)
    m.bg = tex(m, "BACKGROUND", "plaque")
    m.bg:SetAllPoints()
    m.bg:SetVertexColor(0.35, 0.7, 0.75)
    m.glow = tex(m, "BORDER", "glow", "ADD")
    m.glow:SetPoint("CENTER")
    m.glow:SetSize(FC + 30, MH + 20)
    m.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    m.glow:SetAlpha(0)
    m.text = text(m, LEDF, 13, "OUTLINE")
    m.text:SetPoint("CENTER")
    m:Hide()
    f.meters[c] = m
  end

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("BOTTOM", 0, 8)
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.cells[c] = {}
    for r = 1, ROWS do
      local plate = tex(grid, "BACKGROUND", "tile_crew")
      plate:SetSize(FC, FC)
      plate:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
      plate:SetAlpha(0.45)
      f.cells[c][r] = newCell(grid, c, r)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(PLAGUE[1], PLAGUE[2], PLAGUE[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.35)
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 60)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 110)
  big.glow:SetVertexColor(PLAGUE[1], PLAGUE[2], PLAGUE[3])
  big.text = text(big, MORPH, 30, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildCrewPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:CrewBuyMode(key)
  local best = ns.db and ns.db.crewBest
  if key == "super" then return best and "best2" or "buy2" end
  return best and "best" or "buy"
end

function UI:BuildCrewPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_crew")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cff80ff90PLAGUE CREW PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.08, 0.26, 0.3 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 8, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080IN A ROW ON A LINE:|r|cffaaaaaa      3                  4                  5|r")
  p.rows = {}
  local y = -68
  local list = { { 1 }, { 2, 3 }, { 4, 5 }, { 6, 7, 8, 9, 10 } }
  for i, group in ipairs(list) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 70, 18)
    row:SetPoint("TOP", 0, y - (i - 1) * 19)
    local x = 0
    for k, s in ipairs(group) do
      local ic = tex(row, "ARTWORK")
      ic:SetSize(16, 16)
      ic:SetPoint("LEFT", (k - 1) * 18, 0)
      ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      ic:SetTexture(FX.Icon(G.Symbols[s].icons))
      x = k * 18
    end
    row.name = text(row, FRIZ, 9, "OUTLINE")
    row.name:SetPoint("LEFT", x + 4, 0)
    local names = {}
    for _, s in ipairs(group) do names[#names + 1] = G.Symbols[s].name end
    row.name:SetText(#group > 2 and "Scourge trinkets" or table.concat(names, " / "))
    row.cols = {}
    for k = 1, 3 do
      local v = text(row, LEDF, 11, "OUTLINE")
      v:SetPoint("RIGHT", -(3 - k) * 72, 0)
      v:SetWidth(70)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = group[1]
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
  self.crew.paytable = p
end

function UI:ToggleCrewPaytable()
  local p = self.crew.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    for k = 1, 3 do row.cols[k]:SetText(compact(G.PayFor(row.sym, k + 2) * bet)) end
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "80ff90", {
      "19 lines: 3 or more from the left.",
      "|cffffd34aMr. Bigglesworth|r is wild and carries x2 to x20. Two or more in a win multiply each other.",
    } },
    { "EPIC DROP", "80ff90", {
      "At random a spin turns into one bonus spin with at least 5 skulls and cats, and pays what they make.",
    } },
    { "NAXXRAMAS BONUS", "80ff90", {
      "3 Naxxramas Sigils start the |cffffffffBONUS|r, 4 the |cffffffffSUPER BONUS|r (its first spin has at least 7 symbols).",
      "A multiplier sits over each reel, starting at 1x. You get 3 respins, reset whenever something lands.",
      "|cffa0ff90Plague Skulls|r add 1x-100x to their reel. |cffffc050Bigglesworths|r multiply it x2-x20.",
      "|cff90e0ffSticky|r ones stay and act every spin. |cff80ff90Epic|r ones act on every reel.",
      "At the end the reel multipliers are added up and paid.",
      "A |cff90e0ffFavour of Kel'Thuzad|r with the sigils plays the bonus three times and pays the best.",
    } },
    { "SPIN MODES AND BUYS", "80ff90", {
      ("Hunt %dx: 10x the chance of the bonus. Epic %dx: Epic Drops with 15+ symbols."):format(G.BuyCost("hunt"), G.BuyCost("epic")),
      ("Buy: Bonus %dx, Super Bonus %dx, Best of %dx / %dx."):format(G.BuyCost("buy"), G.BuyCost("buy2"), G.BuyCost("best"), G.BuyCost("best2")),
    } },
    UI.RulesNumbers("20,000", "96.3%", "however you play"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshCrew(s)
  local f = self.crew
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local bo = f.bonusState
  hd.bonus:SetShown(bo ~= nil)
  hd.mode:SetShown(bo == nil)
  hd.bestBtn:SetShown(bo == nil)
  if bo then
    hd.mid:SetText("")
    for _, b in pairs(hd.buys) do b:Hide() end
    hd.bonus.name:SetText(colorText(PLAGUE, bo.title))
    hd.bonus.spins:SetText(bo.left and ("|cffffffffRESPINS %d|r"):format(bo.left) or "")
    hd.bonus.won:SetText(bo.sum and ("|cffffd34a%s|r"):format(fmtM(bo.sum)) or "")
    return
  end
  local mode = self:CrewMode()
  hd.mode.text:SetText(MODE_LABEL[mode])
  hd.mode:SetLit(mode ~= "base")
  hd.mode:SetEnabled(not busy)
  hd.mid:SetText(mode == "hunt" and "|cff80ff9010x BONUS|r |cffaaaaaa5x|r"
    or mode == "epic" and "|cff80ff90EPIC DROPS|r"
    or "|cffffd34aWILDS UP TO x20|r")
  local best = ns.db and ns.db.crewBest
  hd.bestBtn:SetLit(best and true or false)
  hd.bestBtn:SetEnabled(not busy)
  hd.buys.bonus.text:SetText(("%s %dx"):format(best and "BEST" or "BONUS", G.BuyCost(self:CrewBuyMode("bonus"))))
  hd.buys.super.text:SetText(("%s %dx"):format(best and "BEST+" or "SUPER", G.BuyCost(self:CrewBuyMode("super"))))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("crew", s.maxBet, s.cap)
  for key, b in pairs(hd.buys) do
    b:SetEnabled(ok and s.balance >= G.BuyCost(self:CrewBuyMode(key)) * bet and true or false)
    b:SetShown(not s or s.role == "player")
  end
end

function UI:AskBuyCrew(mode)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_CREW", (G.MODES[mode].name:gsub("^Buy ", "")), ns.Money(G.BuyCost(mode) * self:CurrentBet()))
  if d then d.data = mode end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_CREW"] = {
  text = "Buy Kel'Thuzad's %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(dialog, mode) UI:OnSpinClicked(false, true, mode or dialog.data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function showStrip(f, bonus)
  f.strip.lines:SetShown(not bonus)
  for c = 1, COLS do
    f.meters[c]:SetShown(bonus and true or false)
    for r = 1, ROWS do f.cells[c][r].socket:SetShown(bonus and true or false) end
  end
end

function UI:CrewStartReels()
  local f = self.crew
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  for c = 1, COLS do
    f.colGlow[c]:Hide()
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      cell.glow:Hide()
      cell.dim:Hide()
    end
  end
  f.baseOpts = f.baseOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function()
      local x = random()
      if x < 0.03 then return SCAT elseif x < 0.07 then return WILD end
      return randomSym()
    end,
  }
  f.reelOpts = f.baseOpts
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:CrewAbort()
  local f = self.crew
  if not f then return end
  f.spinning = false
  f.big:Hide()
  f.bonusState = nil
  f.reelOpts = f.baseOpts
  showStrip(f, false)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
    end
  end
end

function UI:CrewFrame(dt)
  local f = self.crew
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then cell.fire:SetAlpha(0.5 + 0.25 * sin(t * 7 + c + r)) end
      if cell.ice:IsShown() then cell.ice:SetAlpha(0.5 + 0.3 * sin(t * 4 + c)) end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      H.WinHop(cell, t)
    end
    local m = f.meters[c]
    if m:IsShown() and m.glow:GetAlpha() > 0 then m.glow:SetAlpha(max(0, m.glow:GetAlpha() - dt * 1.5)) end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  f.windowGlow:SetAlpha(0.4 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

function UI:PlayCrew(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.crew

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.bonusState = nil
  f.big:Hide()
  showStrip(f, false)
  local M = G.MODES[res.mode or "base"] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:CrewStartReels() end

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

  ---------------------------------------------------------------- base spin
  local function drop(st, after)
    grid = st.grid
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local scats = 0
    local function dropCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r], st.mults[c][r])
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local landed = 0
      for r = ROWS, 1, -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 8
        FX.Tween(0.3 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          landed = landed + 1
          if landed < ROWS then return end
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          H.LandPuff(cell(c, ROWS))
          local here, cat = 0, false
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            if grid[c][rr] == SCAT then
              here = here + 1
              FX.Sparkles(x, y, 10, 50, PLAGUE[1], PLAGUE[2], PLAGUE[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            elseif grid[c][rr] == WILD then
              cat = true
              FX.Pop(cc.holder, 1.35, 1, 0.35, Ease.outElastic)
              FX.Sparkles(x, y, 8, 40, GOLD[1], GOLD[2], GOLD[3])
            end
          end
          if cat and random() < 0.3 then FX.Voice("crew", "cat") end
          if here > 0 then
            scats = scats + here
            FX.Sound("scatter" .. min(3, scats))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif scats == 2 then
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText("|cff80ff90One more Naxxramas Sigil...|r")
            W(0.9, function() dropCol(nc) end)
          else
            W(0.06, function() dropCol(c + 1) end)
          end
        end, Ease.outBack)
      end
    end
    W(first, function() dropCol(1) end)
  end

  local function showWins(st, after)
    if #st.wins == 0 then return after() end
    local list = {}
    local wins = {}
    for k = 1, #st.wins do wins[k] = st.wins[k] end
    table.sort(wins, function(a, b) return a.x > b.x end)
    -- every winning cell at once first
    list[#list + 1] = function(go)
      local hit = {}
      for _, w in ipairs(wins) do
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
      local big = st.win >= 5
      FX.Sound(big and "win_big" or "win_small")
      self.lightMode = "win"
      local top = wins[1]
      self.status:SetText(("%d x %s%s - %s%s"):format(top.n, G.Symbols[top.sym].name, top.mult > 1 and (" x" .. top.mult) or "",
        money(top.x, bet), #wins > 1 and ("   +%d more lines"):format(#wins - 1) or ""))
      addRunning(st.win, 0.6)
      if top.mult >= 10 then FX.Voice("crew", "cat") FX.Shake(self.content, 4, 0.3) end
      W(big and 1.0 or 0.7, go)
    end
    -- then the best few lines one by one
    for k = 1, min(3, #wins) do
      if #wins > 1 then
        list[#list + 1] = function(go)
          clearMarks()
          local w = wins[k]
          local line = G.LINES[w.line]
          for c = 1, COLS do
            for r = 1, ROWS do
              local ce = cell(c, r)
              if c <= w.n and line[c] == r then
                ce.glow:SetVertexColor(FROST[1], FROST[2], FROST[3])
                ce.glow:Show()
              else
                ce.dim:Show()
              end
            end
          end
          self.status:SetText(("Line %d: %d x %s%s - %s"):format(w.line, w.n, G.Symbols[w.sym].name, w.mult > 1 and (" x" .. w.mult) or "", money(w.x, bet)))
          W(0.5, go)
        end
      end
    end
    list[#list + 1] = function(go) clearMarks() go() end
    chain(list, after)
  end

  local function spin(st)
    local list = {}
    list[#list + 1] = function(go) drop(st, go) end
    list[#list + 1] = function(go) showWins(st, go) end
    if st.trigger then
      list[#list + 1] = function(go)
        for c = 1, COLS do
          for r = 1, ROWS do
            local v = grid[c][r]
            if v == SCAT or (st.best and v == BEST) then
              local ce = cell(c, r)
              ce.glow:SetVertexColor(v == SCAT and PLAGUE[1] or FROST[1], v == SCAT and PLAGUE[2] or FROST[2], v == SCAT and PLAGUE[3] or FROST[3])
              ce.glow:Show()
              FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(ce)
              FX.Sparkles(x, y, 12, 50, PLAGUE[1], PLAGUE[2], PLAGUE[3])
            end
          end
        end
        FX.Sound("feature")
        self.status:SetText(("|cff80ff90%d NAXXRAMAS SIGILS!|r%s"):format(st.scats, st.best and "  |cff90e0ffand the Favour of Kel'Thuzad|r" or ""))
        W(1.4, function() clearMarks() go() end)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- the bonus reels
  -- plays one bonus (a list of spins from G.PlayBonus) on the grid; done(pay)
  local function playBonus(spins, start, title, done)
    f.bonusState = { title = title, left = G.RESPINS, sum = start * COLS }
    self:RefreshCrew(S())
    showStrip(f, true)
    setMeters(f, nil, start)
    for c = 1, COLS do for r = 1, ROWS do setBonus(cell(c, r), nil) setOff(cell(c, r), 0) end end
    local meters = {}
    for c = 1, COLS do meters[c] = start end
    local list = {}
    for k, sp in ipairs(spins) do
      -- the drop
      list[#list + 1] = function(go)
        local present = {}
        for _, e in ipairs(sp.cells) do present[e[1] * 10 + e[2]] = e end
        -- every cell not held by a sticky one spins, like the base reels, then the
        -- columns land left to right: blank, or what the engine dropped there
        local held = {}
        for _, e in ipairs(sp.cells) do if not e.new then held[e[1] * 10 + e[2]] = true end end
        f.bonusOpts = f.bonusOpts or {
          cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff, speed = 1100,
          setSym = function(ce, kind) setBlur(ce, kind) end,
          rand = function()
            local x = random()
            if x < 0.12 then return "skull" elseif x < 0.2 then return "cat" end
            return false
          end,
        }
        f.bonusOpts.skip = function(c, r) return held[c * 10 + r] end
        f.reelOpts = f.bonusOpts
        f.spinning = true
        H.SpinStart(f, f.bonusOpts)
        FX.Sound("whoosh")
        local SPIN, GAPC = 0.3, 0.06
        local n = 0
        for c = 1, COLS do
          W(SPIN + (c - 1) * GAPC, function()
            H.SpinLand(f, c)
            local landedHere = false
            for r = 1, ROWS do
              local key = c * 10 + r
              if not held[key] then
                local ce = cell(c, r)
                local e = present[key]
                setBonus(ce, e)
                setOff(ce, 0)
                if e then
                  landedHere = true
                  FX.Pop(ce.holder, 0.2, 1, 0.3, Ease.outBack)
                  local x, y = FX.Pos(ce)
                  local info = G.KIND_INFO[e[3]]
                  local col = info[1] == "skull" and SKULL_COL or CAT_COL
                  FX.Sparkles(x, y, info.epic and 16 or 6, 40, col[1], col[2], col[3])
                  if info.epic then FX.Shockwave(x, y, 110, PLAGUE[1], PLAGUE[2], PLAGUE[3]) end
                  FX.Sound(info[1] == "skull" and "slam" or "coin")
                  if info[1] == "cat" and random() < 0.35 then FX.Voice("crew", "cat") end
                end
              end
            end
            if not landedHere then FX.Sound("reel_stop") end
            if c == COLS then
              f.spinning = false
              f.reelOpts = f.baseOpts
            end
          end)
        end
        for _, e in ipairs(sp.cells) do if e.new then n = n + 1 end end
        W(SPIN + COLS * GAPC + 0.25 + min(n, 20) * 0.03, go)
      end
      -- each symbol acts on the reel multipliers, in the engine's order
      list[#list + 1] = function(go)
        local acts = {}
        for pass = 1, 4 do
          local wantBase = pass <= 2 and "skull" or "cat"
          local wantEpic = pass == 2 or pass == 4
          for _, e in ipairs(sp.cells) do
            local info = G.KIND_INFO[e[3]]
            if info[1] == wantBase and (info.epic and true or false) == wantEpic then acts[#acts + 1] = e end
          end
        end
        local t0 = 0
        for _, e in ipairs(acts) do
          local info = G.KIND_INFO[e[3]]
          local isSkull = info[1] == "skull"
          local col = isSkull and SKULL_COL or CAT_COL
          W(t0, function()
            local ce = cell(e[1], e[2])
            FX.Pop(ce.holder, 1.3, 1, 0.25)
            for c = 1, COLS do
              if info.epic or c == e[1] then
                if isSkull then meters[c] = meters[c] + e[4] else meters[c] = meters[c] * e[4] end
                meters[c] = min(meters[c], G.MAX_WIN_X)
                local m = f.meters[c]
                local v = meters[c]
                self:FlyCoin(ce, m, 0, function()
                  m.text:SetText(colorText(GOLD, fmtM(v)))
                  m.glow:SetVertexColor(col[1], col[2], col[3])
                  m.glow:SetAlpha(1)
                  FX.Pop(m, isSkull and 1.25 or 1.5, 1, 0.25)
                end, col)
              end
            end
            if info.epic then
              FX.Voice("crew", isSkull and "skull" or "cat")
              FX.Shake(self.content, 4, 0.3)
            end
          end)
          t0 = t0 + (info.epic and 0.55 or 0.3)
        end
        W(t0 + 0.55, function()
          local sum = 0
          for c = 1, COLS do sum = sum + sp.meters[c] end
          setMeters(f, sp.meters)
          f.bonusState.left = sp.left
          f.bonusState.sum = sum
          self:RefreshCrew(S())
          if sp.landed > 0 and k < #spins then FX.Sound("freespins") end
          go()
        end)
      end
    end
    -- add it all up
    list[#list + 1] = function(go)
      local sum = 0
      for c = 1, COLS do sum = sum + meters[c] end
      local last = spins[#spins]
      if last then
        sum = 0
        for c = 1, COLS do sum = sum + last.meters[c] end
      end
      sum = min(sum, G.MAX_WIN_X)
      local big = f.big
      big.text:SetText("")
      big:SetAlpha(0)
      big:Show()
      FX.Fade(big, 0, 1, 0.15)
      local acc = 0
      for c = 1, COLS do
        local m = f.meters[c]
        W(c * 0.18, function()
          acc = acc + (last and last.meters[c] or meters[c])
          self:FlyCoin(m, big, 0, function()
            big.text:SetText(colorText(GOLD, fmtM(min(acc, G.MAX_WIN_X))))
            FX.Pop(big, 1.2, 1, 0.2)
            FX.Sound("coin")
          end, GOLD)
        end)
      end
      W(COLS * 0.18 + 0.8, function()
        local x, y = FX.Pos(big)
        FX.Shockwave(x, y, 220, PLAGUE[1], PLAGUE[2], PLAGUE[3])
        FX.CoinBurst(x, y, min(40, 8 + floor(sum / 5)), sum >= 100 and 1.4 or 1)
        FX.Sound("collect")
        if sum >= 100 then FX.Voice("crew", "bigwin") FX.Shake(self.content, 6, 0.4) end
        W(1.2, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) done(sum) end)
      end)
    end
    chain(list, nil)
  end

  local function endBonusLook()
    f.bonusState = nil
    f.spinning = false
    f.reelOpts = f.baseOpts
    showStrip(f, false)
    for c = 1, COLS do for r = 1, ROWS do setSym(cell(c, r), randomSym()) end end
    self:Tint(1, 1, 1, nil)
    self:RefreshCrew(S())
  end

  local function epic(st)
    self.featureHit = true
    self.lightMode = "feature"
    FX.Sound("feature")
    FX.Voice("crew", "feature")
    FX.Shake(self.content, 6, 0.4)
    self:Tint(0.85, 1.1, 0.9, PLAGUE)
    self:ShowOverlay("EPIC DROP", "", PLAGUE, "one bonus spin: the skulls and cats pay what they make")
    W(1.8, function()
      self:HideOverlay()
      W(0.2, function()
        playBonus(st.spins, 0, "EPIC DROP", function(sum)
          self.status:SetText(("|cff80ff90EPIC DROP|r pays %s"):format(money(sum, bet)))
          addRunning(st.pay, 0.9)
          endBonusLook()
          W(0.3, nextStep)
        end)
      end)
    end)
  end

  local function bonus(st)
    self.featureHit = true
    self.lightMode = "feature"
    local name = G.BONUS[st.bonus].name:upper()
    local rounds = st.rounds
    local results = {}
    local k = 0
    local function nextRound()
      if token ~= UI.playToken then return end
      k = k + 1
      local rd = rounds[k]
      if not rd then
        -- best of three: show the pick
        local function finish()
          addRunning(st.pay, 1.0)
          FX.Sound("collect")
          W(0.4, function() FX.Voice("crew", "bigwin") end)
          self:ShowOverlay(st.best and "BEST OF THREE" or (name .. " WIN"), "", PLAGUE,
            st.best and ("rounds: %s"):format(table.concat(results, " / ")) or "")
          self.coinFountain = 20
          FX.CountUp(self.overlay.sub, 0, G.Payout(st.pay, bet), 1.6 * pace(), ns.Money)
          W(3.0, function() self:HideOverlay(function() endBonusLook() nextStep() end) end)
        end
        finish()
        return
      end
      local title = st.best and ("%s %d / 3"):format(name, k) or name
      self:Tint(0.85, 1.1, 0.95, PLAGUE)
      FX.Sound("freespins")
      FX.Voice("crew", "feature")
      FX.Shake(self.content, 6, 0.4)
      self:ShowOverlay(title, "|cffffffff3 RESPINS|r", PLAGUE,
        st.bonus == 2 and "the first spin drops at least 7 skulls and cats" or "reel multipliers start at 1x")
      W(2.4, function()
        self:HideOverlay()
        W(0.2, function()
          playBonus(rd.spins, 1, title, function(sum)
            results[#results + 1] = fmtM(sum)
            if st.best then
              self.status:SetText(("|cff80ff90Round %d|r: %s"):format(k, money(sum, bet)))
              W(0.6, nextRound)
            else
              nextRound()
            end
          end)
        end)
      end)
    end
    nextRound()
  end

  ---------------------------------------------------------------- dispatcher
  nextStep = function()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st then return end
    local t = st.type
    if t == "spin" then
      spin(st)
    elseif t == "epic" then
      f.spinning = false
      H.SpinLand(f, 1)
      for c = 2, COLS do H.SpinLand(f, c) end
      epic(st)
    elseif t == "bonus" then
      if f.spinning then
        f.spinning = false
        for c = 1, COLS do H.SpinLand(f, c) end
      end
      bonus(st)
    elseif t == "bought" then
      self.status:SetText(("|cffffd100%s bought|r"):format(G.MODES[res.mode].name:gsub("^Buy ", "")))
      W(0.6, nextStep)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 20,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
