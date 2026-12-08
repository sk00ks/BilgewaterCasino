-- Booty Bay Boys: Fully Loaded: the 3-5-5-3 board with a multiplier on every
-- position, Hot Spots, bottles, grog, bombs, win respins, the two bonus rounds,
-- the spin modes, the buys and the Extra Spin, paytable and playback. It sits in
-- the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.BootyEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local GRID_W, FRAME_W = H.GRID_W, H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local COLS, ROWS = G.COLS, G.ROWS
local FC, FG = 64, 6
local STEP = FC + FG
local GW, GH = STEP * COLS - FG, STEP * ROWS - FG
local WILD, XWAYS, GROG, PASS, COCONUT, KEG, MINE = G.WILD, G.XWAYS, G.GROG, G.PASS, G.COCONUT, G.KEG, G.MINE

local PINK = { 1, 0.45, 0.7 }
local GOLD = { 1, 0.82, 0.35 }
local FIRE = { 1, 0.45, 0.1 }
local SEA = { 0.35, 0.8, 1 }
local FEAT_COLOR = { shore = { 0.45, 0.85, 1 }, wreck = { 1, 0.4, 0.65 }, extra = { 1, 0.8, 0.35 } }
local FEAT_NAME = { shore = "SHORE LEAVE", wreck = "SHIPWRECKED & LOADED", extra = "SLOPPY SECONDS" }
local BOMB_NAME = { [COCONUT] = "HAIRY COCONUT", [KEG] = "BIG STICK!", [MINE] = "NAVAL MINE" }
local MODE_CYCLE = { base = "booster", booster = "load", load = "loaded", loaded = "base" }
local MODE_LABEL = { base = "NORMAL", booster = "PUMPED", load = "BIG LOAD", loaded = "BIGGER LOAD" }
local BUY_LIST = { "shore", "lucky", "wreck", "coconut" }
local BUY_TIP = {
  shore = "Shore Leave: 5 spins with the boys. Every multiplier and Hot Spot stays up for the whole round.",
  lucky = "Lucky Dip: reach in and see what you get. Shore Leave, or Shipwrecked & Loaded.",
  wreck = "Shipwrecked & Loaded: 7 spins, more Hot Spots, and nobody's going home early. Multipliers stay up all round.",
  coconut = "Coconut Cream: Shipwrecked & Loaded, and every bomb that drops is a pair of hairy coconuts.",
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function multColor(v)
  if v >= 50 then return { 1, 0.35, 1 } elseif v >= 10 then return FIRE elseif v >= 4 then return GOLD end
  return { 1, 1, 1 }
end
local function fmtX(x) return x >= 100 and ("%d"):format(floor(x)) or (("%.1f"):format(x):gsub("%.0$", "")) end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r, li)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", 0, -(li - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 2)
  f.plate = tex(f, "BACKGROUND", "tile_booty")
  f.plate:SetAllPoints()
  -- a Hot Spot burns under the symbol
  f.hot = tex(f, "BORDER", "glow", "ADD", 1)
  f.hot:SetPoint("CENTER")
  f.hot:SetSize(FC + 6, FC + 6)
  f.hot:SetVertexColor(FIRE[1], FIRE[2], FIRE[3])
  f.hot:Hide()
  local h = CreateFrame("Frame", nil, f)
  h:SetSize(FC, FC)
  h:SetPoint("CENTER")
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD", 1)
  f.glow:SetPoint("CENTER")
  f.glow:SetSize(FC + 18, FC + 18)
  f.glow:Hide()
  f.icon = tex(h, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 7, -7)
  f.icon:SetPoint("BOTTOMRIGHT", -7, 7)
  f.ring = tex(h, "OVERLAY", "glow", "ADD", 2)
  f.ring:SetPoint("CENTER")
  f.ring:SetSize(FC + 10, FC + 10)
  f.ring:Hide()
  f.top = text(h, MORPH, 10, "THICKOUTLINE")
  f.top:SetPoint("TOP", 0, -1)
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.6)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  -- the position's multiplier stays put while symbols come and go
  local mf = CreateFrame("Frame", nil, f)
  mf:SetAllPoints()
  mf:SetFrameLevel(f:GetFrameLevel() + 6)
  f.mult = text(mf, MORPH, 13, "THICKOUTLINE")
  f.mult:SetPoint("BOTTOMRIGHT", -2, 2)
  f.multFrame = mf
  f.c, f.r = c, r
  f.m = 1
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym)
  cell.glow:Hide()
  cell.dim:Hide()
  cell.ring:Hide()
  cell.top:SetText("")
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.sym = sym
  if sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym == WILD then
      cell.top:SetText(colorText(PINK, "WILD"))
    elseif sym == XWAYS then
      cell.top:SetText(colorText(SEA, "BOTTLE"))
      cell.ring:SetVertexColor(SEA[1], SEA[2], SEA[3])
      cell.ring:Show()
    elseif sym == GROG then
      cell.top:SetText(colorText(FIRE, "GROG"))
      cell.ring:SetVertexColor(FIRE[1], FIRE[2], FIRE[3])
      cell.ring:Show()
    elseif sym == PASS then
      cell.top:SetText(colorText(FEAT_COLOR.shore, "PASS"))
      cell.ring:SetVertexColor(FEAT_COLOR.shore[1], FEAT_COLOR.shore[2], FEAT_COLOR.shore[3])
      cell.ring:Show()
    elseif BOMB_NAME[sym] then
      cell.ring:SetVertexColor(FIRE[1], FIRE[2], FIRE[3])
      cell.ring:Show()
    end
  else
    cell.icon:SetTexture(nil)
  end
end

-- the position under the symbol: its multiplier and whether it's a Hot Spot
local function setMult(cell, m, hot)
  cell.m = m or 1
  cell.isHot = hot and true or false
  cell.hot:SetShown(cell.isHot)
  if cell.m > 1 then
    cell.mult:SetText(colorText(multColor(cell.m), "x" .. cell.m))
  else
    cell.mult:SetText("")
  end
end

local function randomSym()
  local w = G.Tune.w
  local total = 0
  for i = 1, 9 do total = total + w[i] end
  local x = random() * total
  for i = 1, 9 do
    x = x - w[i]
    if x < 0 then return i end
  end
  return 9
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

function UI:BootyMode()
  local m = ns.db and ns.db.bootyMode
  if m == "booster" or m == "load" or m == "loaded" then return m end
  return "base"
end

-- The Extra Spin on offer at this bet, if a bonus round just ended here.
function UI:BootyExtra()
  local s = S()
  if not s or s.role ~= "player" then return nil end
  local lv = s.levels and s.levels[ns.LevelsKey("booty", self:CurrentBet())]
  return lv and lv.extra
end

function UI:BuildBooty(parent)
  local f = { cells = {}, colGlow = {}, cols = {} }
  self.booty = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode, the buys and the Extra Spin, or the bonus in play
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.95, 0.5, 0.7)
  hd.mode = skinButton(hd, "NORMAL", 96, 20, function()
    if UI.playing or UI.awaiting then return end
    ns.db.bootyMode = MODE_CYCLE[UI:BootyMode()]
    FX.Sound("click")
    FX.Sfx("booty", "parrot")
    UI:Refresh()
  end, { 0.4, 0.12, 0.28 })
  hd.mode:SetPoint("LEFT", 4, 0)
  hd.mode:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Spin mode (click to change)", GOLD[1], GOLD[2], GOLD[3])
    GameTooltip:AddLine("|cffffffffNormal|r: 1x your bet.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffPump It Up|r: %gx your bet. Shore Leave passes come more often."):format(G.BuyCost("booster")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffBig Load|r: %gx your bet. Every position starts already swollen to x3."):format(G.BuyCost("load")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffBigger Load|r: %gx your bet. Every position starts at x6. Handle with care."):format(G.BuyCost("loaded")), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  hd.mode:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.mid = text(hd, MORPH, 10, "OUTLINE")
  hd.mid:SetPoint("LEFT", hd.mode, "RIGHT", 8, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.extra = skinButton(hd, "SECONDS", 120, 20, function() UI:AskBuyBooty("extra") end, { 0.55, 0.4, 0.08 })
  hd.extra:SetPoint("RIGHT", -4, 0)
  hd.extra:SetScript("OnEnter", function(bt)
    local ex = UI:BootyExtra()
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Sloppy Seconds", GOLD[1], GOLD[2], GOLD[3])
    GameTooltip:AddLine("Go again on the board the bonus round left behind: every multiplier and Hot Spot still up. The price comes from how loaded that board is.", 1, 1, 1, true)
    if ex then GameTooltip:AddLine(("%sx your bet: %s."):format(fmtX(ex.cost), ns.Money(G.BuyCost("extra", { extra = ex }) * UI:CurrentBet())), 0.7, 0.7, 0.7, true) end
    GameTooltip:AddLine("Gone once you spin normally or change your bet.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  hd.extra:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- the four buys, right to left on the plaque (like every other machine)
  local BUY_LABEL = { shore = "SHORE", lucky = "DIP", wreck = "WRECK", coconut = "CREAM" }
  hd.buys = {}
  local x = -4
  for i = #BUY_LIST, 1, -1 do
    local opt = BUY_LIST[i]
    local m = G.MODES[opt]
    local col = FEAT_COLOR[opt == "coconut" and "wreck" or opt] or PINK
    local w = opt == "coconut" and 80 or 74
    local b = skinButton(hd, ("%s %dx"):format(BUY_LABEL[opt], m.cost), w, 20, function() UI:AskBuyBooty(opt) end,
      { col[1] * 0.4, col[2] * 0.4, col[3] * 0.4 })
    b:SetPoint("RIGHT", x, 0)
    x = x - w - 4
    b:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine((m.name:gsub("^Buy ", "")), PINK[1], PINK[2], PINK[3])
      GameTooltip:AddLine(BUY_TIP[opt], 1, 1, 1, true)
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
  bi.spins:SetPoint("CENTER", 30, 0)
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
  back:SetColorTexture(0.03, 0.05, 0.1, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(PINK[1], PINK[2], PINK[3])
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.6, 0.75)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  f.grid = grid
  for c = 1, COLS do
    -- each reel clips to its own height (3-5-5-3)
    local col = CreateFrame("Frame", nil, grid)
    col:SetSize(FC, G.HEIGHT[c] * STEP - FG)
    col:SetPoint("TOPLEFT", (c - 1) * STEP, -(G.TOP[c] - 1) * STEP)
    col:SetClipsChildren(true)
    f.cols[c] = col
    f.cells[c] = {}
    for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
      f.cells[c][r] = newCell(col, c, r, r - G.TOP[c] + 1)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(FEAT_COLOR.shore[1], FEAT_COLOR.shore[2], FEAT_COLOR.shore[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.25)
  -- a big callout in the middle of the board (bombs, the Kraken)
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(260, 70)
  big:SetPoint("CENTER", grid, "CENTER")
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(320, 130)
  big.text = text(big, MORPH, 24, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  -- the reels spin in two sets: the 5-row middle reels and the 3-row outer ones
  local function remap(c)
    local list = {}
    for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do list[#list + 1] = f.cells[c][r] end
    return list
  end
  local rand = function()
    local x = random()
    if x < 0.03 then return PASS elseif x < 0.05 then return XWAYS elseif x < 0.06 then return GROG elseif x < 0.08 then return WILD end
    return randomSym()
  end
  local set = function(cell, sym) setSym(cell, sym) end
  f.spinA = { cells = { remap(2), remap(3) }, cols = 2, rows = 5, step = STEP, setOff = setOff, setSym = set, rand = rand }
  f.spinB = { cells = { remap(1), remap(4) }, cols = 2, rows = 3, step = STEP, setOff = setOff, setSym = set, rand = rand }
  f.stA, f.stB = {}, {}

  self:BuildBootyPaytable(parent)
  for c = 1, COLS do
    for r, cell in pairs(f.cells[c]) do
      setSym(cell, randomSym())
      setMult(cell, 1, false)
    end
  end
end

function UI:BuildBootyPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_booty")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff80b0BOOTY BAY BOYS PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.4, 0.1, 0.25 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 9, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffaaaaaa        3 of a kind      4 of a kind|r")
  p.rows = {}
  local y = -70
  for i, s in ipairs(G.PAYING) do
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
    for k = 1, 2 do
      local v = text(row, LEDF, 10, "OUTLINE")
      v:SetPoint("RIGHT", -(2 - k) * 90, 0)
      v:SetWidth(80)
      v:SetJustifyH("RIGHT")
      row.cols[k] = v
    end
    row.sym = s
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, y - #G.PAYING * 17 - 6)
  rules:SetWidth(FRAME_W - 76)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.booty.paytable = p
end

function UI:ToggleBootyPaytable()
  local p = self.booty.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays per way for your current bet of " .. ns.Money(bet) .. " (225 ways, from the left)")
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    for k = 1, 2 do row.cols[k]:SetText(compact(pay[k] * bet)) end
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ff80b0", {
      "4 reels of 3, 5, 5 and 3 rows: 225 ways. 3 or 4 of a kind on neighbouring reels from the left.",
      "The |cffff80b0TRAMP STAMP ANCHOR|r is wild. A |cff60ccffMESSAGE IN A BOTTLE|r pops its cork and spills 2 to 4 of one symbol (every bottle on a spin the same one).",
      "|cffff7020FLAMING GROG|r turns wild and gets its whole reel hot and bothered: Hot Spots all the way up.",
    } },
    { "MULTIPLIERS AND RESPINS", "ffd060", {
      "Every position has a multiplier. A way pays its positions' multipliers multiplied together.",
      "After a win, only the winning positions go again, each swelling +1 (|cffff7020+2 on a Hot Spot|r), and a new Hot Spot lights. They keep coming while you win.",
      "Dry spins can drop bombs: a |cffffd060HAIRY COCONUT|r adds +5 to +100 to its spot, a |cffffd060BIG STICK OF DYNAMITE|r blows its row and reel clean, a |cffffd060NAVAL MINE|r clears the low symbols. Cleared spots swell and refill.",
    } },
    { "BONUSES", "60ccff", {
      "3 Shore Leave passes: |cff70d8ffSHORE LEAVE|r, 5 spins. 4: |cffff70a8SHIPWRECKED & LOADED|r, 7 spins and more Hot Spots.",
      "The board's multipliers and Hot Spots come along and stay up for the whole round. Afterwards you can go for |cffffd060SLOPPY SECONDS|r on that board.",
    } },
    { "MODES AND BUYS", "ffd060", {
      "Pump It Up 2.5x a spin. Big Load 9x (positions start at x3). Bigger Load 80x (x6).",
      "Shore Leave 100x. Lucky Dip 220x. Shipwrecked & Loaded 500x. Coconut Cream 2000x.",
    } },
    UI.RulesNumbers("20,000 (Riding the Kraken)", "96%", "every mode and buy"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:RefreshBooty(s)
  local f = self.booty
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  local player = not s or s.role == "player"
  hd.bonus:SetShown(fs ~= nil)
  hd.mid:SetShown(fs == nil)
  hd.mode:SetShown(fs == nil)
  if fs then
    for _, b in pairs(hd.buys) do b:Hide() end
    hd.extra:Hide()
    local col = FEAT_COLOR[fs.feature] or GOLD
    hd.bonus.name:SetText(colorText(col, fs.feature == "wreck" and "SHIPWRECKED" or FEAT_NAME[fs.feature]))
    hd.bonus.spins:SetText(fs.left and ("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left) or "")
    hd.bonus.extra:SetText(fs.won and fs.won > 0 and colorText(GOLD, compact(G.Payout(fs.won, bet))) or "")
    return
  end
  local mode = self:BootyMode()
  hd.mode.text:SetText(MODE_LABEL[mode])
  hd.mode:SetLit(mode ~= "base")
  hd.mode:SetEnabled(not busy)
  hd.mid:SetText(mode == "booster" and "|cff70d8ffPUMPED UP|r |cffaaaaaa2.5x|r"
    or mode == "load" and "|cffffd060ALL x3|r |cffaaaaaa9x|r"
    or mode == "loaded" and "|cffff70a8ALL x6|r |cffaaaaaa80x|r"
    or "|cffff80b0RIDE THE KRAKEN|r")
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("booty", s.maxBet, s.cap)
  local ex = self:BootyExtra()
  local offer = player and ex ~= nil
  -- while Sloppy Seconds is on offer it takes the buys' place on the plaque
  hd.mid:SetShown(offer)
  for opt, b in pairs(hd.buys) do
    b:SetShown(player and not offer)
    b:SetEnabled(ok and s.balance >= G.BuyCost(opt) * bet and true or false)
  end
  hd.extra:SetShown(offer)
  if ex then
    local cost = ns.SpinCost("booty", bet, true, "extra", { extra = ex })
    hd.extra.text:SetText(("SECONDS %sx"):format(fmtX(ex.cost)))
    hd.extra:SetEnabled(ok and s.balance >= cost and true or false)
    hd.mid:SetText("|cffffd060STILL LOADED|r")
  end
end

function UI:AskBuyBooty(opt)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local bet = self:CurrentBet()
  local cost
  if opt == "extra" then
    local ex = self:BootyExtra()
    if not ex then return end
    cost = ns.SpinCost("booty", bet, true, "extra", { extra = ex })
  else
    cost = G.BuyCost(opt) * bet
  end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_BOOTY", (G.MODES[opt].name:gsub("^Buy ", "")), ns.Money(cost))
  if d then d.data = opt end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_BOOTY"] = {
  text = "Buy %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(dialog, mode) UI:OnSpinClicked(false, true, mode or dialog.data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function eachCell(f, fn)
  for c = 1, COLS do for r, cell in pairs(f.cells[c]) do fn(cell, c, r) end end
end

-- The reels spin out: every column scrolls until its result lands.
function UI:BootyStartReels()
  local f = self.booty
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  f.spinning = true
  f.big:Hide()
  for c = 1, COLS do f.colGlow[c]:Hide() end
  eachCell(f, function(cell) cell.glow:Hide() cell.dim:Hide() end)
  f.stA.spinning, f.stB.spinning = true, true
  H.SpinStart(f.stA, f.spinA)
  H.SpinStart(f.stB, f.spinB)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

local function landReel(f, c)
  if c == 2 or c == 3 then H.SpinLand(f.stA, c - 1) else H.SpinLand(f.stB, c == 1 and 1 or 2) end
end

function UI:BootyAbort()
  local f = self.booty
  if not f then return end
  f.spinning = false
  f.stA.spinning, f.stB.spinning = false, false
  f.big:Hide()
  f.fs = nil
  eachCell(f, function(cell)
    setSym(cell, randomSym())
    setOff(cell, 0)
    setMult(cell, 1, false)
  end)
end

function UI:BootyFrame(dt)
  local f = self.booty
  if not f or not f.stage:IsShown() then return end
  H.SpinFrame(f.stA, dt, f.spinA)
  H.SpinFrame(f.stB, dt, f.spinB)
  local t = FX.time or 0
  eachCell(f, function(cell, c, r)
    if cell.isHot then cell.hot:SetAlpha(0.45 + 0.3 * sin(t * 7 + c * 1.3 + r)) end
    if cell.ring:IsShown() then cell.ring:SetAlpha(0.45 + 0.3 * sin(t * 5 + c + r)) end
    if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
    H.WinHop(cell, t)
  end)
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
    local mult = w.mult and w.mult > 1.0001 and (" |cffff7020x" .. fmtX(w.mult) .. "|r") or ""
    parts[#parts + 1] = ("%d x %s (%d way%s)%s - %s"):format(w.n, G.Symbols[w.sym].name, w.ways, w.ways == 1 and "" or "s", mult, compact(G.Payout(w.x, bet)))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayBooty(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.booty

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  f.fs = nil
  f.big:Hide()
  self.tierBase = nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:BootyStartReels() end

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

  local function clearMarks() eachCell(f, function(ce) ce.glow:Hide() ce.dim:Hide() end) end

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function bump(ce, m, hot)
    setMult(ce, m, hot)
    FX.Pop(ce.multFrame, 1.6, 1, 0.3, Ease.outBack)
  end

  local function callout(msg, col, dur)
    local big = f.big
    big.text:SetText(colorText(col, msg))
    big.glow:SetVertexColor(col[1], col[2], col[3])
    big:SetAlpha(0)
    big:Show()
    FX.Fade(big, 0, 1, 0.15)
    FX.Pop(big, 1.4, 1, 0.3)
    W(dur or 0.8, function() FX.Fade(big, 1, 0, 0.2, function() big:Hide() end) end)
  end

  ---------------------------------------------------------------- the reels land
  local function reels(st, after)
    grid = st.grid
    -- the board under the symbols: multipliers and Hot Spots as this spin starts
    eachCell(f, function(ce, c, r) setMult(ce, st.m[c][r], st.hot[c][r]) end)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.4 - elapsed)
    local passes = 0
    local base = not f.fs
    local function landCol(c)
      landReel(f, c)
      for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
        local ce = cell(c, r)
        setSym(ce, grid[c][r])
        setOff(ce, GH + FC)
      end
      f.colGlow[c]:Hide()
      if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
      local function landed()
        if token ~= UI.playToken then return end
        FX.Sound("reel_stop")
        H.LandPuff(cell(c, G.TOP[c] + G.HEIGHT[c] - 1))
        for r = G.TOP[c], G.TOP[c] + G.HEIGHT[c] - 1 do
          local sym = grid[c][r]
          local ce = cell(c, r)
          if sym == PASS then
            passes = passes + 1
            local col = FEAT_COLOR.shore
            local x, y = FX.Pos(ce)
            FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
            FX.Pop(ce.holder, 1.4, 1, 0.35)
            FX.Sound("scatter" .. min(3, passes))
          elseif sym == XWAYS or sym == GROG then
            FX.Pop(ce.holder, 1.3, 1, 0.3)
            FX.Sound(sym == GROG and "slam" or "card")
          end
        end
        if c == COLS then
          f.spinning = false
          -- Hot Spots that lit as the reels landed
          if st.lit and #st.lit > 0 then
            for _, p in ipairs(st.lit) do
              local ce = cell(p[1], p[2])
              bump(ce, p[3], true)
              local x, y = FX.Pos(ce)
              FX.Sparkles(x, y, 6, 30, FIRE[1], FIRE[2], FIRE[3])
            end
            FX.Sound("candle")
            W(0.35, after)
          else
            after()
          end
          return
        end
        local tense = base and passes >= 2 and c >= 2
        if tense then
          local nc = c + 1
          local cg = f.colGlow[nc]
          cg:Show()
          FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
          self.antSound = FX.Sound("anticipation")
          self.status:SetText(passes >= 3 and "|cffff70a8One more and they're all going down...|r" or "|cff70d8ffThe boys are getting excited... one more pass!|r")
          FX.Sfx("booty", "gull")
          W(0.9, function() landCol(nc) end)
        else
          W(0.07, function() landCol(c + 1) end)
        end
      end
      local done, moving = 0, G.HEIGHT[c]
      for r = G.TOP[c] + G.HEIGHT[c] - 1, G.TOP[c], -1 do
        local ce = cell(c, r)
        local from = GH + FC + (ROWS - r) * 10
        FX.Tween(0.28 * pace(), function(t) setOff(ce, from * (1 - t)) end, function()
          done = done + 1
          if done == moving then landed() end
        end, Ease.outBack)
      end
    end
    W(first, function() landCol(1) end)
  end

  ---------------------------------------------------------------- bottles and grog
  local function xways(st, after)
    FX.Sound("whistle")
    for _, p in ipairs(st.cells) do
      local ce = cell(p[1], p[2])
      setSym(ce, st.sym)
      ce.top:SetText(colorText(SEA, p[3] .. " WAYS"))
      ce.ring:SetVertexColor(SEA[1], SEA[2], SEA[3])
      ce.ring:Show()
      FX.Pop(ce.holder, 1.5, 1, 0.35, Ease.outElastic)
      local x, y = FX.Pos(ce)
      FX.Sparkles(x, y, 10, 45, SEA[1], SEA[2], SEA[3])
    end
    self.status:SetText(("|cff60ccffThe bottle pops its cork:|r %s everywhere"):format(G.Symbols[st.sym].name))
    W(0.7, after)
  end

  local function grog(st, after)
    FX.Sfx("booty", "cannon")
    FX.Shake(self.content, 3, 0.25)
    for _, p in ipairs(st.cells) do
      local ce = cell(p[1], p[2])
      setSym(ce, WILD)
      local x, y = FX.Pos(ce)
      FX.Shockwave(x, y, 110, FIRE[1], FIRE[2], FIRE[3])
    end
    for _, p in ipairs(st.fire) do
      local ce = cell(p[1], p[2])
      bump(ce, p[3], true)
      local x, y = FX.Pos(ce)
      FX.Sparkles(x, y, 8, 40, FIRE[1], FIRE[2], FIRE[3])
    end
    self.status:SetText("|cffff7020FLAMING GROG!|r the whole reel's hot and bothered")
    W(0.8, after)
  end

  ---------------------------------------------------------------- wins and respins
  local function wins(st, after)
    local hit = {}
    for _, w in ipairs(st.wins) do for _, p in ipairs(w.cells) do hit[p[1] * 10 + p[2]] = true end end
    eachCell(f, function(ce, c, r)
      if hit[c * 10 + r] then
        ce.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        ce.glow:Show()
        FX.Pop(ce.holder, 1.15, 1, 0.3)
      else
        ce.dim:Show()
      end
    end)
    self.status:SetText(describe(st.wins, bet))
    FX.Sound(st.win >= 5 and "win_big" or "win_small")
    if st.win >= 20 then
      FX.Voice("booty", "bigwin")
      local x, y = FX.Pos(f.window)
      FX.CoinBurst(x, y, min(30, 8 + floor(st.win / 4)), st.win >= 100 and 1.3 or 1)
      FX.Shake(self.content, st.win >= 100 and 6 or 3, 0.3)
    end
    if f.fs then f.fs.won = (f.fs.won or 0) + st.win self:RefreshBooty(S()) end
    self.lightMode = "win"
    addRunning(st.win, st.win >= 5 and 0.9 or 0.5)
    W(st.win >= 5 and 1.2 or 0.75, after)
  end

  local function pump(st, after)
    for _, p in ipairs(st.cells) do
      local ce = cell(p[1], p[2])
      bump(ce, p[3], ce.isHot)
    end
    FX.Sound("tick")
    if st.hot then
      local ce = cell(st.hot[1], st.hot[2])
      bump(ce, st.hot[3], true)
      local x, y = FX.Pos(ce)
      FX.Shockwave(x, y, 70, FIRE[1], FIRE[2], FIRE[3])
      FX.Sound("candle")
    end
    W(0.45, after)
  end

  local function respin(st, after)
    grid = st.grid
    clearMarks()
    FX.Sound("whoosh")
    local n, done = #st.cells, 0
    if n == 0 then after() return end
    for _, p in ipairs(st.cells) do
      local ce = cell(p[1], p[2])
      setSym(ce, st.grid[p[1]][p[2]])
      setOff(ce, FC + 20)
      FX.Tween(0.25 * pace(), function(t) setOff(ce, (FC + 20) * (1 - t)) end, function()
        done = done + 1
        if done == n then
          FX.Sound("reel_stop")
          W(0.2, after)
        end
      end, Ease.outBack)
    end
  end

  ---------------------------------------------------------------- bombs
  local function bombs(st, after)
    grid = st.grid
    FX.Sound("whistle")
    for _, b in ipairs(st.bombs) do
      local ce = cell(b.c, b.r)
      setSym(ce, b.kind)
      setOff(ce, FC + 40)
      FX.Tween(0.3 * pace(), function(t) setOff(ce, (FC + 40) * (1 - t)) end, nil, Ease.outBounce)
    end
    self.status:SetText("|cffffd060Brace yourself, sailor!|r")
    W(0.6, after)
  end

  local function blast(st, after)
    local ce = cell(st.c, st.r)
    local x, y = FX.Pos(ce)
    FX.Shockwave(x, y, st.kind == KEG and 220 or 140, FIRE[1], FIRE[2], FIRE[3])
    FX.Sparkles(x, y, 18, 80, FIRE[1], FIRE[2], FIRE[3])
    FX.Shake(self.content, st.kind == COCONUT and 3 or 5, 0.3)
    FX.Sfx("booty", "cannon")
    FX.Sound("slam")
    if st.kind == COCONUT then
      callout(("COCONUT +%d"):format(st.add), st.add >= 100 and { 1, 0.35, 1 } or GOLD, 0.7)
    else
      callout(BOMB_NAME[st.kind], FIRE, 0.6)
    end
    for _, p in ipairs(st.cells) do
      local c2 = cell(p[1], p[2])
      FX.Tween(0.2, function(t) c2.holder:SetAlpha(1 - t) end, function() setSym(c2, nil) end)
    end
    W(0.75, after)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.trigger then
      list[#list + 1] = function(go)
        local col = FEAT_COLOR[st.trigger]
        eachCell(f, function(ce, c, r)
          if grid and grid[c][r] == PASS then
            ce.glow:SetVertexColor(col[1], col[2], col[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
            local x, y = FX.Pos(ce)
            FX.Sparkles(x, y, 12, 50, col[1], col[2], col[3])
            FX.Shockwave(x, y, 90, col[1], col[2], col[3])
          end
        end)
        FX.Sound("feature")
        FX.Shake(self.content, 4, 0.3)
        self.status:SetText(colorText(col, FEAT_NAME[st.trigger] .. "!"))
        W(1.4, function() clearMarks() go() end)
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
    f.fs = { feature = st.feature, n = 0, left = st.spins, won = 0 }
    self:Tint(col[1] * 0.4 + 0.6, col[2] * 0.4 + 0.55, col[3] * 0.4 + 0.6, col)
    FX.Sound("freespins")
    W(0.3, function() FX.Voice("booty", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    local hint = st.feature == "wreck" and "every multiplier and Hot Spot stays, and more Hot Spots light"
      or "every multiplier and Hot Spot stays for the whole round"
    self:ShowOverlay(FEAT_NAME[st.feature], ("|cffffffff%d SPINS|r"):format(st.spins), col, hint)
    eachCell(f, function(ce, c, r) setMult(ce, st.m[c][r], st.hot[c][r]) end)
    self:RefreshBooty(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshBooty(S())
    self:BootyStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("booty", "bigwin") end)
    local col = FEAT_COLOR[st.feature]
    self:ShowOverlay(FEAT_NAME[st.feature], "", col, ("%d spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshBooty(S())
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
    elseif t == "xways" then
      xways(st, nextStep)
    elseif t == "grog" then
      grog(st, nextStep)
    elseif t == "wins" then
      wins(st, nextStep)
    elseif t == "pump" then
      pump(st, nextStep)
    elseif t == "respin" then
      respin(st, nextStep)
    elseif t == "bombs" then
      bombs(st, nextStep)
    elseif t == "blast" then
      blast(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      if st.feature == "extra" then
        f.fs = { feature = "extra", n = 1, left = 0, won = 0 }
        eachCell(f, function(ce, c, r) setMult(ce, st.m[c][r], st.hot[c][r]) end)
        self:RefreshBooty(S())
        self.status:SetText(colorText(GOLD, "Sloppy Seconds: the board's still loaded"))
        FX.Voice("booty", "feature")
      else
        local name = st.lucky and ("Lucky Dip: " .. FEAT_NAME[st.feature]) or st.coconut and "Coconut Cream" or (FEAT_NAME[st.feature] .. " bought")
        self.status:SetText(colorText(FEAT_COLOR[st.feature], name))
        if st.lucky then FX.Sfx("booty", "parrot") end
      end
      W(0.6, nextStep)
    elseif t == "prelit" then
      for _, p in ipairs(st.cells) do
        local ce = cell(p[1], p[2])
        bump(ce, p[3], true)
      end
      FX.Sound("candle")
      W(0.4, nextStep)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "extra_offer" then
      if f.fs and f.fs.feature == "extra" then f.fs = nil end
      self.status:SetText(("|cffffd060Still loaded:|r Sloppy Seconds cost %sx"):format(fmtX(st.cost)))
      W(0.3, nextStep)
    elseif t == "done" then
      f.spinning = false
      if f.fs and f.fs.feature == "extra" then f.fs = nil end
      if st.capped then
        self.status:SetText("|cffff70a8RIDING THE KRAKEN - 20,000x. Absolutely drained.|r")
        callout("RIDING THE KRAKEN", { 1, 0.35, 1 }, 2.5)
        FX.Voice("booty", "bigwin", true)
      end
      self:RefreshBooty(S())
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
