-- Ravenholdt's Golden Heist: the 6x5 cluster-pays grid, super cascades, golden
-- squares, the Prismatic Shard reveal (coins, lucky charms, strongboxes that collect),
-- the three heists, bonus hunt / prismatic spins / buys, paytable and playback.
-- It sits in the shared cabinet built by UI.lua.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.HeistEngine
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
local WILD, SCAT, RAIN = G.WILD, G.SCAT, G.RAIN

local GOLD = { 1, 0.82, 0.3 }
local VIOLET = { 0.75, 0.5, 1 }
local PRISM = { { 1, 0.35, 0.35 }, { 1, 0.75, 0.25 }, { 1, 1, 0.35 }, { 0.4, 1, 0.45 }, { 0.35, 0.7, 1 }, { 0.75, 0.45, 1 } }
local KIND_COL = {
  copper = { 0.95, 0.55, 0.3 }, silver = { 0.85, 0.9, 1 }, gold = { 1, 0.82, 0.25 },
  charm = { 0.45, 1, 0.5 }, chest = { 1, 0.6, 1 },
}
local HEIST_COL = { { 0.45, 1, 0.5 }, GOLD, { 0.8, 0.6, 1 } }
local HEIST_TIP = {
  "golden squares stay until a Prismatic Shard cashes them",
  "golden squares stay for the whole heist",
  "a Prismatic Shard every spin, golden squares stay, no copper",
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function money(x, bet) return compact(G.Payout(x, bet)) end
local function fmtX(x)
  if x >= 10 or x == floor(x) then return ("%dx"):format(floor(x + 0.5)) end
  return ("%.1fx"):format(x)
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function newCell(parent, c, r)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(FC, FC)
  f:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
  f:SetFrameLevel(parent:GetFrameLevel() + 3)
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
  f.dim = tex(h, "OVERLAY", nil, nil, 5)
  f.dim:SetColorTexture(0, 0, 0, 0.62)
  f.dim:SetPoint("TOPLEFT", 2, -2)
  f.dim:SetPoint("BOTTOMRIGHT", -2, 2)
  f.dim:Hide()
  -- the loot a golden square turns into (above the symbol)
  local l = CreateFrame("Frame", nil, f)
  l:SetSize(FC, FC)
  l:SetPoint("CENTER")
  l:SetFrameLevel(f:GetFrameLevel() + 4)
  l.plate = tex(l, "BACKGROUND", "goldsq")
  l.plate:SetAllPoints()
  l.glow = tex(l, "BORDER", "glow", "ADD")
  l.glow:SetPoint("CENTER")
  l.glow:SetSize(FC + 20, FC + 20)
  l.icon = tex(l, "ARTWORK")
  l.icon:SetPoint("TOPLEFT", 8, -6)
  l.icon:SetPoint("BOTTOMRIGHT", -8, 10)
  l.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  l.value = text(l, MORPH, 13, "THICKOUTLINE")
  l.value:SetPoint("BOTTOM", 0, 1)
  l:Hide()
  f.loot = l
  f.c, f.r = c, r
  return f
end

local function setOff(cell, dy)
  cell.holder:ClearAllPoints()
  cell.holder:SetPoint("CENTER", cell, "CENTER", 0, dy)
end

local function setSym(cell, sym)
  if cell.fade then FX.Cancel(cell.fade) cell.fade = nil end
  cell.glow:Hide()
  cell.dim:Hide()
  cell.fire:Hide()
  cell.holder:SetScale(1)
  cell.holder:SetAlpha(1)
  cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  cell.icon:SetVertexColor(1, 1, 1)
  cell.sym = sym
  if sym and G.Symbols[sym] then
    cell.icon:SetTexture(FX.Icon(G.Symbols[sym].icons))
    if sym == SCAT then
      cell.fire:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3])
      cell.fire:Show()
    elseif sym == RAIN then
      cell.fire:SetVertexColor(1, 1, 1)
      cell.fire:Show()
    elseif sym == WILD then
      cell.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
      cell.fire:Show()
    end
  else
    cell.icon:SetTexture(nil)
  end
end

local function setLoot(cell, kind, val)
  local l = cell.loot
  local col = KIND_COL[kind]
  l.icon:SetTexture(FX.Icon(G.Reveal[kind].icons))
  l.glow:SetVertexColor(col[1], col[2], col[3])
  l.glow:SetAlpha(0.55)
  if kind == "charm" then
    l.value:SetText(colorText(col, "x" .. val))
  elseif kind == "chest" then
    l.value:SetText(val > 0 and colorText(col, fmtX(val)) or "")
  else
    l.value:SetText(colorText(col, fmtX(val)))
  end
  l.kind = kind
  l:SetAlpha(1)
  l:Show()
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

local MODE_CYCLE = { base = "hunt", hunt = "prism", prism = "base" }

function UI:HeistMode()
  local m = ns.db and ns.db.heistMode
  if m == "hunt" or m == "prism" then return m end
  return "base"
end

function UI:BuildHeist(parent)
  local f = { cells = {}, colGlow = {}, plates = {} }
  self.heist = f
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  f.stage = stage

  -- header: spin mode / buys, or the heist
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.75, 0.55, 0.95)
  hd.mode = skinButton(hd, "NORMAL", 84, 20, function()
    if UI.playing or UI.awaiting then return end
    ns.db.heistMode = MODE_CYCLE[UI:HeistMode()]
    FX.Sound("click")
    FX.Voice("heist", "lockpick")
    UI:Refresh()
  end, { 0.3, 0.14, 0.38 })
  hd.mode:SetPoint("LEFT", 4, 0)
  hd.mode:SetScript("OnEnter", function(bt)
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Spin mode (click to change)", GOLD[1], GOLD[2], GOLD[3])
    GameTooltip:AddLine("|cffffffffNormal|r: 1x your bet.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffBonus Hunt|r: %dx your bet, Stolen Maps land far more often (5x the heists)."):format(G.BuyCost("hunt")), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(("|cffffffffPrismatic Spins|r: %dx your bet, a Prismatic Shard on every spin."):format(G.BuyCost("prism")), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  hd.mode:SetScript("OnLeave", function() GameTooltip:Hide() end)
  hd.mid = text(hd, MORPH, 11, "OUTLINE")
  hd.mid:SetPoint("LEFT", hd.mode, "RIGHT", 6, 0)
  hd.mid:SetPoint("RIGHT", -176, 0)
  if hd.mid.SetWordWrap then hd.mid:SetWordWrap(false) end
  hd.buys = {}
  local function buyButton(mode, label, w, tip)
    local b = skinButton(hd, label, w, 20, function() UI:AskBuyHeist(mode) end, { 0.38, 0.22, 0.08 })
    b:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine(G.MODES[mode].name, GOLD[1], GOLD[2], GOLD[3])
      GameTooltip:AddLine(tip, 1, 1, 1, true)
      GameTooltip:AddLine(("%dx your bet: %s."):format(G.BuyCost(mode), ns.Money(G.BuyCost(mode) * UI:CurrentBet())), 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.buys[mode] = b
    return b
  end
  buyButton("buy2", ("GLITTER %dx"):format(G.BuyCost("buy2")), 92,
    ("All That Glitters: %d free spins, %s."):format(G.BONUS[2].spins, HEIST_TIP[2])):SetPoint("RIGHT", -4, 0)
  buyButton("buy", ("BUY %dx"):format(G.BuyCost("buy")), 74,
    ("Luck of the Rogue: %d free spins, %s."):format(G.BONUS[1].spins, HEIST_TIP[1])):SetPoint("RIGHT", hd.buys.buy2, "LEFT", -4, 0)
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

  -- the grid window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GW + 16, GH + 16)
  win:SetPoint("TOP", 0, -136)
  f.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.04, 0.02, 0.07, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  glow:SetAlpha(0.45)
  f.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.85, 0.5)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GW, GH)
  grid:SetPoint("CENTER")
  grid:SetClipsChildren(true)
  f.grid = grid
  for c = 1, COLS do
    f.cells[c], f.plates[c] = {}, {}
    for r = 1, ROWS do
      local plate = tex(grid, "BACKGROUND", "tile_heist")
      plate:SetSize(FC, FC)
      plate:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
      plate:SetAlpha(0.4)
      -- the golden square under the symbol
      local gs = tex(grid, "BORDER", "goldsq")
      gs:SetSize(FC, FC)
      gs:SetPoint("TOPLEFT", (c - 1) * STEP, -(r - 1) * STEP)
      gs:SetAlpha(0.85)
      gs:Hide()
      f.plates[c][r] = gs
      f.cells[c][r] = newCell(grid, c, r)
    end
    local cg = tex(grid, "BACKGROUND", "glow", "ADD", 1)
    cg:SetSize(FC * 2, GH)
    cg:SetPoint("TOP", grid, "TOPLEFT", (c - 1) * STEP + FC / 2, 0)
    cg:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3])
    cg:Hide()
    f.colGlow[c] = cg
  end
  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 9)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()
  gloss:SetAlpha(0.35)
  -- the prismatic sweep across the grid when a shard cashes in
  local sweep = tex(glass, "OVERLAY", "rays", "ADD", 2)
  sweep:SetPoint("CENTER")
  sweep:SetSize(GW * 1.3, GW * 1.3)
  sweep:SetAlpha(0)
  f.sweep = sweep
  -- the running total of a shard
  local big = CreateFrame("Frame", nil, win)
  big:SetSize(240, 60)
  big:SetPoint("BOTTOM", grid, "TOP", 0, -30)
  big:SetFrameLevel(grid:GetFrameLevel() + 12)
  big.glow = tex(big, "BACKGROUND", "glow", "ADD")
  big.glow:SetPoint("CENTER")
  big.glow:SetSize(300, 110)
  big.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  big.text = text(big, MORPH, 30, "THICKOUTLINE")
  big.text:SetPoint("CENTER")
  big:Hide()
  f.big = big

  self:BuildHeistPaytable(parent)
  for c = 1, COLS do for r = 1, ROWS do setSym(f.cells[c][r], randomSym()) end end
end

function UI:BuildHeistPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_heist")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffffd34aGOLDEN HEIST PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.3, 0.14, 0.38 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  local head = text(p, FRIZ, 8, "OUTLINE")
  head:SetPoint("TOPRIGHT", -30, -56)
  head:SetText("|cffe0c080SYMBOLS IN THE CLUSTER:|r|cffaaaaaa      5                  8                 13+|r")
  p.rows = {}
  local y = -68
  local list = {}
  for s = 1, 5 do list[#list + 1] = { s } end
  list[#list + 1] = { 6, 7, 8, 9, 10 }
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
    row.name:SetText(#group > 1 and "Rogue's tools" or G.Symbols[group[1]].name)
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
  self.heist.paytable = p
end

function UI:ToggleHeistPaytable()
  local p = self.heist.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Pays for your current bet of " .. ns.Money(bet))
  for _, row in ipairs(p.rows) do
    row.cols[1]:SetText(compact(G.PayFor(row.sym, 5) * bet))
    row.cols[2]:SetText(compact(G.PayFor(row.sym, 8) * bet))
    row.cols[3]:SetText(compact(G.PayFor(row.sym, 13) * bet))
  end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ffd34a", {
      "Cluster pays: 5 or more touching up, down, left or right. The |cffffd34aWanted Poster|r is wild.",
      "|cffffd34aSUPER CASCADES|r: a win takes its symbols and every other symbol of that kind, and that kind stops dropping for the rest of the spin.",
    } },
    { "GOLDEN SQUARES", "ffd34a", {
      "Every winning spot becomes a golden square.",
      "A |cffc080ffPRISMATIC SHARD|r on the screen when the cascades end reveals each one as:",
      "copper (0.2x-4x), silver (5x-20x) or gold (25x-500x) coins;",
      "a |cff70ff80Lucky Rabbit's Foot|r: x2-x10 to the coins next to it;",
      "a |cffff99ffRavenholdt Strongbox|r: collects everything on the screen, then the rest are revealed again.",
    } },
    { "STOLEN MAPS: THE HEISTS", "c080ff", {
      "3 maps: |cff70ff80Luck of the Rogue|r. 8 spins; squares stay until they're cashed.",
      "4 maps: |cffffd34aAll That Glitters|r. 12 spins; squares stay for the whole heist.",
      "5 maps: |cffc080ffThe Prismatic Vault|r. 12 spins, a shard on every spin, no copper.",
      "2 / 3 maps in a heist add 2 / 4 spins. 4 in Luck of the Rogue upgrade it.",
    } },
    { "SPIN MODES AND BUYS", "ffd34a", {
      ("Bonus Hunt %dx: 5x the chance of a heist. Prismatic %dx: a shard on every spin."):format(G.BuyCost("hunt"), G.BuyCost("prism")),
      ("Buy Luck of the Rogue %dx. Buy All That Glitters %dx."):format(G.BuyCost("buy"), G.BuyCost("buy2")),
    } },
    UI.RulesNumbers("10,000", "96.3%", "however you play"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

local MODE_LABEL = { base = "NORMAL", hunt = "HUNT 3x", prism = "PRISM 50x" }

function UI:RefreshHeist(s)
  local f = self.heist
  if not f then return end
  local hd = f.header
  local busy = self.playing or self.awaiting
  local bet = self:CurrentBet()
  local fs = f.fs
  hd.bonus:SetShown(fs ~= nil)
  hd.mode:SetShown(fs == nil)
  if fs then
    hd.mid:SetText("")
    for _, b in pairs(hd.buys) do b:Hide() end
    hd.bonus.name:SetText(colorText(HEIST_COL[fs.bonus], G.BONUS[fs.bonus].name:upper()))
    hd.bonus.spins:SetText(("|cffffffffSPIN %d / %d|r"):format(fs.n, fs.n + fs.left))
    hd.bonus.won:SetText(fs.won > 0 and ("|cffffd34a%s|r"):format(money(fs.won, bet)) or "")
    return
  end
  local mode = self:HeistMode()
  hd.mode.text:SetText(MODE_LABEL[mode])
  hd.mode:SetLit(mode ~= "base")
  hd.mode:SetEnabled(not busy)
  hd.mid:SetText(mode == "hunt" and "|cffc080ff5x HEISTS|r |cffaaaaaa3x|r"
    or mode == "prism" and "|cffc080ffSHARD EVERY SPIN|r"
    or "|cffffd34aGOLD COINS UP TO 500x|r")
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and bet <= ns.GameMaxBet("heist", s.maxBet, s.cap)
  for mode2, b in pairs(hd.buys) do
    b:SetEnabled(ok and s.balance >= G.BuyCost(mode2) * bet and true or false)
    b:SetShown(not s or s.role == "player")
  end
end

function UI:AskBuyHeist(mode)
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local d = StaticPopup_Show("GALLYWIXKETTLES_BUY_HEIST", (G.MODES[mode].name:gsub("^Buy ", "")), ns.Money(G.BuyCost(mode) * self:CurrentBet()))
  if d then d.data = mode end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_HEIST"] = {
  text = "Buy Ravenholdt's %s for %s?",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function(dialog, mode) UI:OnSpinClicked(false, true, mode or dialog.data) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function showGold(f, list)
  for c = 1, COLS do for r = 1, ROWS do f.plates[c][r]:Hide() end end
  for _, p in ipairs(list or {}) do f.plates[p[1]][p[2]]:Show() end
end

function UI:HeistStartReels()
  local f = self.heist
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
      cell.loot:Hide()
    end
  end
  f.reelOpts = f.reelOpts or {
    cells = f.cells, cols = COLS, rows = ROWS, step = STEP, setOff = setOff,
    setSym = function(cell, sym) setSym(cell, sym) end,
    rand = function()
      local x = random()
      if x < 0.03 then return SCAT elseif x < 0.06 then return WILD elseif x < 0.07 then return RAIN end
      return randomSym()
    end,
  }
  H.SpinStart(f, f.reelOpts)
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = nil
  FX.Sound("whoosh")
end

function UI:HeistAbort()
  local f = self.heist
  if not f then return end
  f.spinning = false
  f.big:Hide()
  f.sweep:SetAlpha(0)
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      setSym(cell, randomSym())
      setOff(cell, 0)
      cell.loot:Hide()
    end
  end
  if not f.fs then showGold(f, nil) end
end

function UI:HeistFrame(dt)
  local f = self.heist
  if not f or not f.stage:IsShown() then return end
  if f.reelOpts then H.SpinFrame(f, dt, f.reelOpts) end
  local t = FX.time or 0
  for c = 1, COLS do
    for r = 1, ROWS do
      local cell = f.cells[c][r]
      if cell.fire:IsShown() then
        if cell.sym == RAIN then
          local k = PRISM[1 + floor(t * 6 + c + r) % #PRISM]
          cell.fire:SetVertexColor(k[1], k[2], k[3])
        end
        cell.fire:SetAlpha(0.5 + 0.25 * sin(t * 7 + c + r))
      end
      if cell.glow:IsShown() then cell.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      if cell.loot:IsShown() then
        cell.loot.glow:SetAlpha((cell.loot.kind == "charm" or cell.loot.kind == "chest") and (0.5 + 0.35 * sin(t * 9 + c)) or 0.4)
      end
      local gs = f.plates[c][r]
      if gs:IsShown() then gs:SetAlpha(0.7 + 0.15 * sin(t * 3 + c * 0.7 + r * 0.5)) end
      H.WinHop(cell, t)
    end
  end
  if f.big:IsShown() then f.big.glow:SetAlpha(0.6 + 0.3 * sin(t * 9)) end
  if f.sweep:GetAlpha() > 0 then f.sweep:SetRotation(t * 0.8) end
  f.windowGlow:SetAlpha(0.4 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

local function describe(wins, bet)
  local parts, list = {}, {}
  for i = 1, #wins do list[i] = wins[i] end
  table.sort(list, function(a, b) return a.x > b.x end)
  for i = 1, min(2, #list) do
    local w = list[i]
    parts[#parts + 1] = ("%d x %s - %s"):format(w.n, G.Symbols[w.sym].name, money(w.x, bet))
  end
  while #parts > 1 and #table.concat(parts, "   ") > 64 do parts[#parts] = nil end -- one line only
  if #list > #parts then parts[#parts + 1] = ("+%d more"):format(#list - #parts) end
  return table.concat(parts, "   ")
end

function UI:PlayHeist(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local f = self.heist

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
  f.sweep:SetAlpha(0)
  local M = G.MODES[res.mode or "base"] or G.MODES.base
  self.tierBase = (not M.buy and M.cost > 1) and bet * M.cost or nil
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end
  if not f.spinning then self:HeistStartReels() end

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
  local inFs = false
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

  local function markScatters()
    for c = 1, COLS do
      for r = 1, ROWS do
        if grid[c][r] == SCAT then
          local ce = cell(c, r)
          ce.glow:SetVertexColor(VIOLET[1], VIOLET[2], VIOLET[3])
          ce.glow:Show()
          FX.Pop(ce.holder, 1.5, 1, 0.45, Ease.outElastic)
          local x, y = FX.Pos(ce)
          FX.Sparkles(x, y, 12, 50, VIOLET[1], VIOLET[2], VIOLET[3])
        end
      end
    end
  end

  ---------------------------------------------------------------- the drop
  local function drop(st, after)
    grid = st.grid
    showGold(f, st.gold)
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.1, 0.45 - elapsed)
    local scats = 0
    local need = inFs and 2 or 3
    local function dropCol(c)
      H.SpinLand(f, c)
      for r = 1, ROWS do
        local ce = cell(c, r)
        setSym(ce, grid[c][r])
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
          local here, shard = 0, false
          for rr = 1, ROWS do
            local cc = cell(c, rr)
            local x, y = FX.Pos(cc)
            if grid[c][rr] == SCAT then
              here = here + 1
              FX.Sparkles(x, y, 10, 50, VIOLET[1], VIOLET[2], VIOLET[3])
              FX.Pop(cc.holder, 1.4, 1, 0.35)
            elseif grid[c][rr] == RAIN then
              shard = true
              for k = 1, 3 do
                local col = PRISM[random(#PRISM)]
                FX.Sparkles(x, y, 8, 60, col[1], col[2], col[3])
              end
              FX.Shockwave(x, y, 80, 1, 1, 1)
              FX.Pop(cc.holder, 1.5, 1, 0.4, Ease.outElastic)
            end
          end
          if shard then FX.Sound("gem_lock") end
          if here > 0 then
            scats = scats + here
            FX.Sound("scatter" .. min(3, scats))
          end
          if c == COLS then
            f.spinning = false
            after()
          elseif scats == need - 1 then
            -- anticipation: one more map starts (or extends) a heist
            local nc = c + 1
            local cg = f.colGlow[nc]
            cg:Show()
            FX.Tween(0.9, function(t) cg:SetAlpha(0.45 + 0.4 * sin(t * 24)) end)
            self.antSound = FX.Sound("anticipation")
            self.status:SetText("|cffc080ffOne more Stolen Map...|r")
            W(0.9, function() dropCol(nc) end)
          else
            W(0.06, function() dropCol(c + 1) end)
          end
        end, Ease.outBack)
      end
    end
    W(first, function() dropCol(1) end)
  end

  ---------------------------------------------------------------- super cascades
  local function cascade(st, after)
    local list = {}
    list[#list + 1] = function(go)
      local hit = {}
      for k = 1, #st.wins do
        for _, p in ipairs(st.wins[k].cells) do hit[p[1] * 10 + p[2]] = true end
      end
      for c = 1, COLS do
        for r = 1, ROWS do
          local ce = cell(c, r)
          if hit[c * 10 + r] then
            ce.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
            ce.glow:Show()
            FX.Pop(ce.holder, 1.18, 1, 0.3)
          elseif grid[c][r] ~= SCAT and grid[c][r] ~= RAIN then
            ce.dim:Show()
          end
        end
      end
      self.status:SetText(describe(st.wins, bet))
      FX.Sound(st.win >= 5 and "win_big" or "win_small")
      self.lightMode = "win"
      addRunning(st.win, 0.5)
      W(st.win >= 5 and 0.9 or 0.65, go)
    end
    -- new golden squares
    if #st.golds > 0 then
      list[#list + 1] = function(go)
        for k, p in ipairs(st.golds) do
          local gs = f.plates[p[1]][p[2]]
          gs:Show()
          if k <= 12 then
            local x, y = FX.Pos(cell(p[1], p[2]))
            FX.Sparkles(x, y, 4, 26, GOLD[1], GOLD[2], GOLD[3])
          end
        end
        FX.Sound("coin")
        W(0.25, go)
      end
    end
    list[#list + 1] = function(go)
      local kinds = {}
      for k = 1, #st.wins do kinds[st.wins[k].sym] = true end
      for _, p in ipairs(st.removed) do
        local ce = cell(p[1], p[2])
        ce.glow:Hide()
        ce.dim:Hide()
        local x, y = FX.Pos(ce)
        FX.Sparkles(x, y, 3, 30, GOLD[1], GOLD[2], GOLD[3])
        ce.fade = FX.Tween(0.22, function(t) ce.holder:SetScale(1 + 0.3 * t) ce.holder:SetAlpha(1 - t) end)
      end
      clearMarks()
      FX.Sound("chomp")
      W(0.3, go)
    end
    list[#list + 1] = function(go)
      local removed = {}
      for _, p in ipairs(st.removed) do removed[p[1] * 10 + p[2]] = true end
      local g2 = st.grid
      for c = 1, COLS do
        local src = {}
        for r = ROWS, 1, -1 do if not removed[c * 10 + r] then src[#src + 1] = r end end
        local d = ROWS
        for k = 1, #src do
          local ce = cell(c, d)
          setSym(ce, g2[c][d])
          local off = (d - src[k]) * STEP
          if off > 0 then
            FX.Tween(0.28 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.inQuad)
          else
            setOff(ce, 0)
          end
          d = d - 1
        end
        local nf = d
        for r = 1, nf do
          local ce = cell(c, r)
          setSym(ce, g2[c][r])
          local off = nf * STEP + 16
          FX.Tween(0.32 * pace(), function(t) setOff(ce, off * (1 - t)) end, nil, Ease.outBack)
        end
      end
      grid = g2
      FX.Sound("cascade")
      W(0.4, go)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the shard
  local function shard(st, after)
    local big = f.big
    local list = {}
    -- the shard flares and sweeps the grid
    list[#list + 1] = function(go)
      for c = 1, COLS do
        for r = 1, ROWS do
          if grid[c][r] == RAIN then
            local ce = cell(c, r)
            FX.Pop(ce.holder, 1.8, 1, 0.5, Ease.outElastic)
            local x, y = FX.Pos(ce)
            FX.Shockwave(x, y, 220, 1, 1, 1)
            for k = 1, #PRISM do FX.Sparkles(x, y, 6, 90, PRISM[k][1], PRISM[k][2], PRISM[k][3]) end
          end
        end
      end
      clearMarks()
      FX.Tween(1.4, function(t) f.sweep:SetAlpha(0.55 * sin(t * math.pi)) end, function() f.sweep:SetAlpha(0) end)
      self.lightMode = "feature"
      self.status:SetText("|cffc080ffPRISMATIC SHARD!|r |cffffd34aThe golden squares open...|r")
      FX.Sound("feature")
      FX.Voice("heist", "stealth")
      big.text:SetText("")
      big:SetAlpha(0)
      big:Show()
      FX.Fade(big, 0, 1, 0.2)
      W(0.9, go)
    end
    local shown = 0
    for ri, round in ipairs(st.rounds) do
      -- the squares turn over
      list[#list + 1] = function(go)
        local k = 0
        for _, e in ipairs(round.cells) do
          local ce = cell(e[1], e[2])
          if not (ce.loot:IsShown() and ce.loot.kind == "chest" and e[3] == "chest" and ri > 1 and ce.loot.keep) then
            k = k + 1
            W(min(k, 30) * 0.05, function()
              local base = e[5] or e[4]
              setLoot(ce, e[3], e[3] == "chest" and (ce.loot.keep and e[4] or 0) or base)
              ce.loot.keep = nil
              FX.Pop(ce.loot, 0.2, 1, 0.3, Ease.outBack)
              local x, y = FX.Pos(ce)
              local col = KIND_COL[e[3]]
              FX.Sparkles(x, y, e[3] == "gold" and 12 or 4, 36, col[1], col[2], col[3])
              if e[3] == "gold" and base >= 100 then FX.Shockwave(x, y, 90, col[1], col[2], col[3]) end
              FX.Sound(e[3] == "chest" and "slam" or "coin")
            end)
          end
        end
        W(min(k, 30) * 0.05 + 0.45, go)
      end
      -- lucky charms multiply the coins next to them
      local charmed = false
      for _, e in ipairs(round.cells) do
        if e[5] and e[4] ~= e[5] and e[3] ~= "charm" then charmed = true end
      end
      if charmed then
        list[#list + 1] = function(go)
          for _, e in ipairs(round.cells) do
            local ce = cell(e[1], e[2])
            if e[3] == "charm" then
              FX.Pop(ce.loot, 1.5, 1, 0.4, Ease.outElastic)
              local x, y = FX.Pos(ce)
              FX.Shockwave(x, y, 110, KIND_COL.charm[1], KIND_COL.charm[2], KIND_COL.charm[3])
            elseif e[5] and e[4] ~= e[5] then
              setLoot(ce, e[3], e[4])
              FX.Pop(ce.loot, 1.4, 1, 0.35)
            end
          end
          FX.Sound("win_small")
          FX.Voice("heist", "laugh")
          self.status:SetText("|cff70ff80LUCKY RABBIT'S FOOT!|r")
          W(0.9, go)
        end
      end
      -- running total of what's on the screen
      list[#list + 1] = function(go)
        local sum = 0
        for _, e in ipairs(round.cells) do if e[3] ~= "charm" then sum = sum + e[4] end end
        if not round.collect then
          big.text:SetText(colorText(GOLD, money(sum, bet)))
          FX.Pop(big, 1.25, 1, 0.25)
        end
        shown = sum
        W(0.3, go)
      end
      -- a strongbox collects everything
      if round.collect then
        list[#list + 1] = function(go)
          local cc = round.collect
          local box = cell(cc[1], cc[2])
          FX.Pop(box.loot, 1.7, 1, 0.5, Ease.outElastic)
          local bx, by = FX.Pos(box)
          FX.Shockwave(bx, by, 160, KIND_COL.chest[1], KIND_COL.chest[2], KIND_COL.chest[3])
          FX.Sound("feature")
          FX.Voice("heist", "lockpick")
          self.status:SetText("|cffff99ffRAVENHOLDT STRONGBOX|r |cffffffffcollects the lot!|r")
          local k = 0
          for _, e in ipairs(round.cells) do
            if not (e[1] == cc[1] and e[2] == cc[2]) and e[3] ~= "charm" and e[4] > 0 then
              k = k + 1
              local ce = cell(e[1], e[2])
              self:FlyCoin(ce.loot, box, min(k, 24) * 0.06 * pace(), function()
                FX.Fade(ce.loot, 1, 0.25, 0.15)
                FX.Sound("coin")
              end, KIND_COL[e[3]])
            end
          end
          W(min(k, 24) * 0.06 + 0.7, function()
            setLoot(box, "chest", cc[3])
            box.loot.keep = true
            FX.Pop(box.loot, 1.6, 1, 0.4, Ease.outBack)
            FX.Shockwave(bx, by, 200, GOLD[1], GOLD[2], GOLD[3])
            FX.Shake(self.content, cc[3] >= 50 and 6 or 3, 0.35)
            big.text:SetText(colorText(GOLD, money(cc[3], bet)))
            FX.Pop(big, 1.35, 1, 0.3)
            self.status:SetText(("|cffff99ffSTRONGBOX|r %s - the other squares open again..."):format(money(cc[3], bet)))
            W(0.9, go)
          end)
        end
      end
    end
    -- pay out
    list[#list + 1] = function(go)
      local x, y = FX.Pos(big)
      FX.Shockwave(x, y, 240, GOLD[1], GOLD[2], GOLD[3])
      FX.CoinBurst(x, y, min(40, 8 + floor(st.pay / 2)), st.pay >= 50 and 1.4 or 1)
      FX.Sound("collect")
      if st.pay >= 50 then FX.Voice("heist", "bigwin") FX.Shake(self.content, 6, 0.4) end
      big.text:SetText(colorText(GOLD, money(st.pay, bet)))
      self.status:SetText(("|cffffd34aThe heist pays %s|r"):format(money(st.pay, bet)))
      addRunning(st.pay, 0.9)
      if f.fs then f.fs.won = f.fs.won + st.pay self:RefreshHeist(S()) end
      W(1.3, function()
        FX.Fade(big, 1, 0, 0.2, function() big:Hide() end)
        for c = 1, COLS do
          for r = 1, ROWS do
            local ce = cell(c, r)
            if ce.loot:IsShown() then FX.Fade(ce.loot, 1, 0, 0.25, function() ce.loot:Hide() ce.loot.keep = nil end) end
          end
        end
        if not f.fs or f.fs.bonus == 1 then showGold(f, nil) end
        W(0.35, go)
      end)
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- end of a spin
  local function spinEnd(st)
    local list = {}
    if st.fs then
      f.fs.won = st.total - (f.fs.startTotal or 0)
      self:RefreshHeist(S())
    end
    if (st.add or 0) > 0 then
      list[#list + 1] = function(go)
        markScatters()
        f.fs.left = st.left
        FX.Sound("freespins")
        if st.upgrade then
          f.fs.bonus = st.upgrade
          FX.Voice("heist", "feature")
          self:ShowOverlay("HEIST UPGRADED", ("|cffffffff+%d SPINS|r"):format(st.add), HEIST_COL[st.upgrade],
            G.BONUS[st.upgrade].name .. ": " .. HEIST_TIP[st.upgrade])
        else
          FX.Voice("heist", "stealth")
          self:ShowOverlay(("+%d FREE SPINS"):format(st.add), "", VIOLET, ("%d Stolen Maps"):format(st.scats))
        end
        self:RefreshHeist(S())
        W(2.0, function() self:HideOverlay() clearMarks() W(0.2, go) end)
      end
    elseif st.trigger then
      list[#list + 1] = function(go)
        markScatters()
        FX.Sound("feature")
        self.status:SetText(("|cffc080ff%d STOLEN MAPS!|r"):format(st.scats))
        W(1.2, function() clearMarks() go() end)
      end
    end
    chain(list, nextStep)
  end

  ---------------------------------------------------------------- the heists
  local function fsStart(st)
    inFs = true
    self.featureHit = true
    self.lightMode = "feature"
    clearMarks()
    showGold(f, nil)
    f.fs = { n = 0, left = st.spins, won = 0, bonus = st.bonus, startTotal = running }
    local col = HEIST_COL[st.bonus]
    self:Tint(1.0, 0.85, 1.15, col)
    FX.Sound("sneak")
    W(0.3, function() FX.Voice("heist", "feature") end)
    FX.Shake(self.content, 6, 0.4)
    self:ShowOverlay(G.BONUS[st.bonus].name:upper(), ("|cffffffff%d SPINS|r"):format(st.spins), col, HEIST_TIP[st.bonus])
    self:RefreshHeist(S())
    W(3.0, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    f.fs.n, f.fs.left = st.n, st.left
    self:RefreshHeist(S())
    self:HeistStartReels()
    W(0.45, nextStep)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, function() FX.Voice("heist", "bigwin") end)
    self:ShowOverlay("HEIST COMPLETE", "", HEIST_COL[st.bonus] or GOLD, ("%s - %d spins"):format(G.BONUS[st.bonus].name, st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        f.fs = nil
        inFs = false
        showGold(f, nil)
        self:Tint(1, 1, 1, nil)
        self:RefreshHeist(S())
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
    if t == "drop" then
      drop(st, nextStep)
    elseif t == "cascade" then
      cascade(st, nextStep)
    elseif t == "shard" then
      shard(st, nextStep)
    elseif t == "spin_end" then
      spinEnd(st)
    elseif t == "bought" then
      self.status:SetText(("|cffffd100%s bought|r"):format(G.BONUS[st.bonus].name))
      W(0.6, nextStep)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_end" then
      fsEnd(st)
    elseif t == "done" then
      f.spinning = false
      if st.capped then self.status:SetText("|cffffd100MAX WIN - 10,000x|r") end
      self:FinishPlay(st, bet, win, s, balanceBefore, balanceAfter, W)
    else
      nextStep()
    end
  end
  nextStep()
end
