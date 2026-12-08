-- Charlga's Blood Hoard: reel window, bonus picker, Hoard Lock board (locked
-- gems, fused giant gems, the Thornwheel), free spins, paytable and playback.
-- It sits in the shared cabinet built by UI.lua and swaps in when the game is picked.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.BoarEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace, S = H.pace, H.S
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local CELL, GAP, SYM_H, GRID_W, FRAME_W = H.CELL, H.GAP, H.SYM_H, H.GRID_W, H.FRAME_W
local floor, min, max, sin, cos, pi, random = math.floor, math.min, math.max, math.sin, math.cos, math.pi, math.random

local ROWS = G.ROWS
local VIS = SYM_H * ROWS - GAP
local WILD, GEM, SCAT = G.WILD, G.GEM, G.SCAT
local BLOOD = { 1, 0.15, 0.2 }
local GOLD = { 1, 0.8, 0.25 }
local THORN = { 0.6, 0.75, 0.3 }
local IDOL = { 0.95, 0.7, 0.35 }

local PICKS = {
  lock = { name = "HOARD LOCK", short = "LOCK", color = BLOOD,
    desc = "A guaranteed lock of at least 6 Blood Gems, then 5 / 7 / 10 respins. Every new gem locks too. Touching gems fuse into giant gems that crack open for bigger prizes. Fill all 15 spots for the GRAND; a golden gem spins the Thornwheel." },
  free = { name = "FREE SPINS", short = "FREE", color = THORN,
    desc = "10 / 15 / 25 spins, line and idol wins doubled. A tusk nudges to fill its reel. 3+ idols add spins; 6+ Blood Gems start a Hoard Lock inside the free spins." },
}

local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end

function UI:BoarPick()
  return (ns.db and ns.db.boarPick == "free") and "free" or "lock"
end

---------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------

local function setBoarCell(c, e)
  H.clearDecor(c)
  local sym = e.sym
  c.sym, c.val = sym, e.val
  local gold = sym == GEM and e.val == "gold"
  c.icon:SetTexture(FX.Icon(gold and G.GOLD_GEM or G.Symbols[sym].icons))
  c.icon:SetVertexColor(1, 1, 1)
  c.icon:SetDesaturated(false)
  c.icon:SetAlpha(1)
  c.plate:SetVertexColor(1, 1, 1)
  c.plate:SetAlpha(1)
  c.value:SetText("")
  c.label:SetText("")
  c.fire:Hide()
  if sym == WILD then
    c.plate:SetVertexColor(1, 0.85, 0.55)
    c.fire:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    c.fire:Show()
    c.label:SetText("|cffffd100WILD|r")
  elseif sym == GEM then
    local col = gold and GOLD or BLOOD
    c.plate:SetVertexColor(col[1], col[2] + 0.25, col[3] + 0.25)
    c.fire:SetVertexColor(col[1], col[2], col[3])
    c.fire:Show()
    c.label:SetText(gold and "|cffffd100HEART|r" or "|cffff4050GEM|r")
  elseif sym == SCAT then
    c.plate:SetVertexColor(IDOL[1], IDOL[2], IDOL[3])
    c.fire:SetVertexColor(IDOL[1], IDOL[2], IDOL[3])
    c.fire:Show()
    c.label:SetText("|cfff0b050IDOL|r")
  end
end

local function stripsNow()
  local b = UI.boar
  return (b and b.fs) and G.Strips.fs or G.Strips.base
end

local BOAR_REEL = {
  rows = ROWS,
  entry = function(r, k)
    local strip = stripsNow()[r]
    return { sym = strip[((-k) % #strip) + 1] }
  end,
  set = setBoarCell,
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

local function cellPos(r, row) return (r - 1) * SYM_H, -(row - 1) * SYM_H end

function UI:BuildBoar(parent)
  local b = { reels = {}, floods = {}, spots = {}, fused = {} }
  self.boar = b
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  b.stage = stage

  -- header: bonus pick / counter / bonus buy
  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(GRID_W + 40, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.75, 0.3, 0.25)
  hd.picks = {}
  local x = 4
  for _, key in ipairs({ "lock", "free" }) do
    local P = PICKS[key]
    local btn = skinButton(hd, P.short, 52, 20, function() UI:SetBoarPick(key) end, { 0.35, 0.12, 0.1 })
    btn:SetPoint("LEFT", x, 0)
    btn:SetScript("OnEnter", function(bt)
      GameTooltip:SetOwner(bt, "ANCHOR_TOP")
      GameTooltip:AddLine("Bonus: " .. P.name, P.color[1], P.color[2], P.color[3])
      GameTooltip:AddLine(P.desc, 1, 1, 1, true)
      GameTooltip:AddLine("Pick before you spin: 3+ Razorfen Idols play the bonus you picked. Both return the same on average. 6+ Blood Gems always start a Hoard Lock.", 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hd.picks[key] = btn
    x = x + 54
  end
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER", 8, 0)
  hd.buy = skinButton(hd, "BUY", 84, 20, function() UI:AskBuyBoar() end, { 0.55, 0.12, 0.12 })
  hd.buy:SetPoint("RIGHT", -4, 0)
  hd.buy:SetScript("OnEnter", function(bt)
    local pick = UI:BoarPick()
    local P = PICKS[pick]
    GameTooltip:SetOwner(bt, "ANCHOR_TOP")
    GameTooltip:AddLine("Buy the Blood Hoard: " .. P.name, P.color[1], P.color[2], P.color[3])
    local what = pick == "lock" and ("%d Blood Gems locked and %d respins"):format(G.LOCK_START, G.RESPINS[3])
      or ("%d free spins, wins doubled"):format(G.FREE[3])
    GameTooltip:AddLine(("%s, for %dx your bet (%s)."):format(what, G.BuyCost(pick),
      ns.Money(G.BuyCost(pick) * UI:CurrentBet())), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hd.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b.header = hd

  -- reel window
  local win = CreateFrame("Frame", nil, stage)
  win:SetSize(GRID_W + 20, VIS + 20)
  win:SetPoint("TOP", 0, -136)
  b.window = win
  local back = tex(win, "BACKGROUND")
  back:SetColorTexture(0.03, 0.01, 0.005, 1)
  back:SetAllPoints()
  local glow = tex(win, "BACKGROUND", "tileglow", "ADD", -1)
  glow:SetPoint("TOPLEFT", -26, 26)
  glow:SetPoint("BOTTOMRIGHT", 26, -26)
  glow:SetVertexColor(BLOOD[1], BLOOD[2], BLOOD[3])
  glow:SetAlpha(0.5)
  b.windowGlow = glow
  local frame = CreateFrame("Frame", nil, win, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT", -4, 4)
  frame:SetPoint("BOTTOMRIGHT", 4, -4)
  if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
  frame:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 16 })
  frame:SetBackdropBorderColor(1, 0.75, 0.6)
  frame:SetFrameLevel(win:GetFrameLevel() + 14)

  local grid = CreateFrame("Frame", nil, win)
  grid:SetSize(GRID_W, VIS)
  grid:SetPoint("CENTER")
  b.grid = grid
  for r = 1, 5 do
    local reel = H.newReel(grid, r, BOAR_REEL)
    b.reels[r] = reel
    reel.antGlow:SetVertexColor(BLOOD[1], BLOOD[2], BLOOD[3])
    reel.bg:SetVertexColor(0.8, 0.45, 0.35)
    for i = 1, #reel.slots do reel.slots[i].plate:SetTexture(FX.Tex("tile_boar")) end
  end

  local glass = CreateFrame("Frame", nil, win)
  glass:SetAllPoints(grid)
  glass:SetFrameLevel(grid:GetFrameLevel() + 8)
  local shade = tex(glass, "OVERLAY", "shade", nil, 0)
  shade:SetAllPoints()
  shade:SetAlpha(0.65)
  local gloss = tex(glass, "OVERLAY", "gloss", "ADD", 1)
  gloss:SetAllPoints()

  -- Free spins: a tusk nudges to fill its reel
  for r = 1, 5 do
    local f = CreateFrame("Frame", nil, win)
    f:SetSize(CELL + 6, VIS)
    f:SetPoint("TOP", grid, "TOPLEFT", (r - 1) * SYM_H + CELL / 2, 0)
    f:SetFrameLevel(grid:GetFrameLevel() + 6)
    f:SetClipsChildren(true)
    f.bg = tex(f, "BACKGROUND", "reelbg")
    f.bg:SetAllPoints()
    f.bg:SetVertexColor(0.9, 0.7, 0.3)
    f.glow = tex(f, "BORDER", "glow", "ADD")
    f.glow:SetPoint("CENTER")
    f.glow:SetSize(CELL * 2.2, VIS)
    f.glow:SetVertexColor(1, 0.8, 0.3)
    f.icon = tex(f, "ARTWORK")
    f.icon:SetSize(CELL + 6, CELL + 6)
    f.icon:SetPoint("CENTER")
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.icon:SetTexture(FX.Icon(G.Symbols[WILD].icons))
    f.title = text(f, MORPH, 16, "THICKOUTLINE")
    f.title:SetPoint("TOP", 0, -12)
    f.title:SetText("|cffffd100TUSK|r")
    f.sub = text(f, MORPH, 16, "THICKOUTLINE")
    f.sub:SetPoint("BOTTOM", 0, 12)
    f.sub:SetText("|cffffd100WILD|r")
    f:Hide()
    b.floods[r] = f
  end

  self:BuildBoarLock(win, grid)
  self:BuildThornwheel(win)
  self:BuildBoarPaytable(parent)

  for r = 1, 5 do b.reels[r]:SetRows(randomRows(r)) end
end

-- The Hoard Lock board: 15 spots over the reels, plus fused-gem frames.
function UI:BuildBoarLock(win, grid)
  local b = self.boar
  local board = CreateFrame("Frame", nil, win)
  board:SetAllPoints(grid)
  board:SetFrameLevel(grid:GetFrameLevel() + 10)
  board:Hide()
  b.board = board
  local bg = tex(board, "BACKGROUND")
  bg:SetColorTexture(0.04, 0.005, 0.005, 0.92)
  bg:SetPoint("TOPLEFT", -6, 6)
  bg:SetPoint("BOTTOMRIGHT", 6, -6)
  for r = 1, 5 do
    b.spots[r] = {}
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
      sp.plate = tex(h, "BORDER", "tile_boar")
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
      b.spots[r][row] = sp
    end
  end
  b.fusedPool = {}
end

local function newFused(b)
  local f = CreateFrame("Frame", nil, b.board)
  f:SetFrameLevel(b.board:GetFrameLevel() + 4)
  local h = CreateFrame("Frame", nil, f)
  h:SetAllPoints()
  f.holder = h
  f.glow = tex(h, "BACKGROUND", "tileglow", "ADD")
  f.glow:SetPoint("TOPLEFT", -18, 18)
  f.glow:SetPoint("BOTTOMRIGHT", 18, -18)
  f.back = tex(h, "BORDER", "tile_boar")
  f.back:SetAllPoints()
  f.gem = tex(h, "ARTWORK", "gem")
  f.gem:SetPoint("CENTER")
  f.shine = tex(h, "ARTWORK", "glow", "ADD", 2)
  f.shine:SetPoint("CENTER")
  f.name = text(h, MORPH, 13, "THICKOUTLINE")
  f.name:SetPoint("TOP", 0, -6)
  f.value = text(h, MORPH, 20, "THICKOUTLINE")
  f.value:SetPoint("CENTER", 0, -2)
  return f
end

function UI:BuildThornwheel(win)
  local b = self.boar
  local w = CreateFrame("Frame", nil, win)
  w:SetPoint("TOPLEFT", -16, 60)
  w:SetPoint("BOTTOMRIGHT", 16, -30)
  w:SetFrameLevel(win:GetFrameLevel() + 40)
  w.dark = tex(w, "BACKGROUND")
  w.dark:SetColorTexture(0.02, 0, 0, 0.88)
  w.dark:SetAllPoints()
  w.rays = tex(w, "BORDER", "rays", "ADD")
  w.rays:SetSize(440, 440)
  w.rays:SetPoint("CENTER", 0, -10)
  w.rays:SetVertexColor(1, 0.2, 0.15)
  w.rays:SetAlpha(0.55)
  local R = 108
  w.R = R
  w.disc = tex(w, "ARTWORK", "glow", "ADD")
  w.disc:SetSize(R * 2.6, R * 2.6)
  w.disc:SetPoint("CENTER", 0, -10)
  w.disc:SetVertexColor(0.9, 0.1, 0.1)
  w.disc:SetAlpha(0.45)
  w.ring = tex(w, "ARTWORK", "ring", "ADD", 1)
  w.ring:SetSize(R * 2.5, R * 2.5)
  w.ring:SetPoint("CENTER", 0, -10)
  w.ring:SetVertexColor(THORN[1], THORN[2], THORN[3])
  w.hub = tex(w, "ARTWORK", nil, nil, 2)
  w.hub:SetSize(56, 56)
  w.hub:SetPoint("CENTER", 0, -10)
  w.hub:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  w.hub:SetTexture(FX.Icon(G.GOLD_GEM))
  -- two of each prize around the rim; GRAND only once
  w.order = { 1, 2, 3, 1, 4, 2, 1, 3, 2, 5 }
  local COL = { { 0.8, 0.8, 0.8 }, { 0.5, 1, 0.5 }, { 0.4, 0.7, 1 }, { 1, 0.45, 1 }, { 1, 0.25, 0.15 } }
  w.slots = {}
  for k = 1, #w.order do
    local e = G.WHEEL[w.order[k]]
    local s = CreateFrame("Frame", nil, w)
    s:SetSize(60, 34)
    s.bulb = tex(s, "BACKGROUND", "glow", "ADD")
    s.bulb:SetPoint("CENTER")
    s.bulb:SetSize(64, 64)
    s.bulb:SetVertexColor(1, 0.3, 0.2)
    s.bulb:SetAlpha(0.15)
    s.text = text(s, MORPH, 11, "OUTLINE")
    s.text:SetPoint("CENTER")
    s.text:SetText(colorText(COL[w.order[k]], e[1]))
    s.key = e[1]
    w.slots[k] = s
  end
  w.pointer = tex(w, "OVERLAY", "bulb", nil, 3)
  w.pointer:SetSize(20, 20)
  w.pointer:SetPoint("CENTER", w, "CENTER", 0, -10 + R + 26)
  w.title = text(w, MORPH, 20, "THICKOUTLINE")
  w.title:SetPoint("TOP", 0, -8)
  w.title:SetText("|cffff4050THE THORNWHEEL|r")
  w.sub = text(w, MORPH, 18, "THICKOUTLINE")
  w.sub:SetPoint("BOTTOM", 0, 10)
  w.angle = 0
  w:Hide()
  b.wheel = w
  self:LayoutThornwheel()
end

function UI:LayoutThornwheel()
  local w = self.boar.wheel
  local n = #w.slots
  local step = 2 * pi / n
  local top = floor(((-w.angle / step) % n) + 0.5) % n + 1
  for k = 1, n do
    local a = w.angle + (k - 1) * step
    local s = w.slots[k]
    s:ClearAllPoints()
    s:SetPoint("CENTER", w, "CENTER", w.R * sin(a), -10 + w.R * cos(a))
    s.bulb:SetAlpha(k == top and 0.9 or 0.15)
  end
  return top
end

function UI:BuildBoarPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_boar")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff5060BLOOD HOARD PAYTABLE|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, { 0.5, 0.12, 0.1 })
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  local y = -56
  for i, s in ipairs(G.PAYING) do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 90, 20)
    row:SetPoint("TOP", 0, y - (i - 1) * 21)
    row.icon = tex(row, "ARTWORK")
    row.icon:SetSize(18, 18)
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
  rules:SetPoint("TOP", 0, y - #G.PAYING * 21 - 4)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.boar.paytable = p
end

function UI:ToggleBoarPaytable()
  local p = self.boar.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet()
  p.note:SetText("Line pays for your current bet of " .. ns.Money(bet) .. " (3 / 4 / 5: how many in a row on a line, from the left)")
  local scale = G.Tune.payScale
  for _, row in ipairs(p.rows) do
    local pay = G.Pays[row.sym]
    row.pays:SetText(("3: %s    4: %s    5: %s"):format(compact(pay[3] * scale * bet), compact(pay[4] * scale * bet), compact(pay[5] * scale * bet)))
  end
  local function prizes(si)
    local t = G.SHAPES[si].prizes
    return compact(t[1][1] * G.Tune.prizeScale * bet) .. "-" .. compact(t[#t][1] * G.Tune.prizeScale * bet)
  end
  local wheel = {}
  for k = 1, #G.WHEEL do wheel[k] = G.WHEEL[k][1] .. " " .. compact(G.WHEEL[k][2] * bet) end
  p.rules:SetText(UI.RulesText({
    { "HOW IT PAYS", "ff5050", {
      "20 lines, paying left to right.",
      "|cffffd100BRISTLEBACK TUSK|r is wild on reels 2-5.",
    } },
    { "RAZORFEN IDOLS", "f0b050", {
      ("Land on any reel. 3 / 4 / 5 pay %s / %s / %s on the spot."):format(compact(G.INSTANT[3] * bet), compact(G.INSTANT[4] * bet), compact(G.INSTANT[5] * bet)),
      "They also open the Blood Hoard with the bonus you picked above the reels: |cffff5050LOCK|r or |cffa0c050FREE|r.",
    } },
    { "HOARD LOCK", "ff5050", {
      ("6 or more |cffff5050Blood Gems|r anywhere start it with %d respins, whatever you picked."):format(G.GEM_RESPINS),
      ("From idols: at least %d gems lock, with %d / %d / %d respins for 3 / 4 / 5 idols. Every gem that lands locks too."):format(G.LOCK_START, G.RESPINS[3], G.RESPINS[4], G.RESPINS[5]),
      ("At the end, touching gems fuse, biggest first: COLOSSAL 3x3 %s, GIANT 2x3 or 3x2 %s, BIG 2x2 %s, a lone gem %s."):format(prizes(1), prizes(2), prizes(4), prizes(5)),
      ("Fill all 15 spots for the GRAND: %s."):format(compact(G.FULL_X * bet)),
      "A golden |cffffd100HEART OF AGAMAGGAN|r gem spins the Thornwheel: " .. table.concat(wheel, ", ") .. ".",
    } },
    { "FREE SPINS", "a0c050", {
      ("%d / %d / %d spins for 3 / 4 / 5 idols, with every line win x%d."):format(G.FREE[3], G.FREE[4], G.FREE[5], G.FS_MULT),
      "A tusk on a reel nudges to fill it.",
      ("3 or more idols pay again (x%d) and add spins. 6 or more Blood Gems start a Hoard Lock (not doubled), then the spins carry on."):format(G.FS_MULT),
    } },
    { "BUY", "ff5050", {
      ("Hoard Lock %dx your bet. Free Spins %dx."):format(G.BuyCost("lock"), G.BuyCost("free")),
    } },
    UI.RulesNumbers("10,000", "96%", "whichever you pick, bought or not"),
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

function UI:SetBoarPick(pick)
  if self.playing or self.awaiting then return end
  ns.db.boarPick = pick == "free" and "free" or "lock"
  FX.Sound("click")
  self:RefreshBoar(S())
end

function UI:RefreshBoar(s)
  local b = self.boar
  if not b then return end
  local hd = b.header
  local pick = self:BoarPick()
  local busy = self.playing or self.awaiting
  for key, btn in pairs(hd.picks) do
    btn.litColor = PICKS[key].color
    btn:SetLit(key == pick)
    btn:SetEnabled(not busy or key == pick)
  end
  if b.fs then
    hd.mid:SetText(("|cffffffffFREE SPIN %d / %d|r  |cffa0c050x%d|r"):format(b.fs.n, b.fs.total, G.FS_MULT))
  elseif b.lock then
    hd.mid:SetText(("|cffff5060RESPINS %d|r  |cffffffff%d / 15|r"):format(b.lock.left, b.lock.count))
  else
    hd.mid:SetText(colorText(PICKS[pick].color, PICKS[pick].name) .. "  |cffaaaaaa10000x|r")
  end
  local bet = self:CurrentBet()
  local cost = G.BuyCost(pick)
  hd.buy.text:SetText(("BUY %dx"):format(cost))
  local ok = s and s.role == "player" and s.seated and s.verified and not s.pending and not busy
    and self.auto == 0 and s.balance >= cost * bet and bet <= ns.GameMaxBet("boars", s.maxBet, s.cap)
  hd.buy:SetEnabled(ok and true or false)
  hd.buy:SetShown(not s or s.role == "player")
end

function UI:AskBuyBoar()
  local s = S()
  if not s or s.role ~= "player" or self.playing then return end
  local bet = self:CurrentBet()
  local pick = self:BoarPick()
  local dialog = StaticPopup_Show("GALLYWIXKETTLES_BUY_BOAR", ns.Money(G.BuyCost(pick) * bet), PICKS[pick].name)
  if dialog then dialog.data = bet end
end

StaticPopupDialogs["GALLYWIXKETTLES_BUY_BOAR"] = {
  text = "Buy Charlga's Blood Hoard for %s?\n\nYour bonus: %s.",
  button1 = "Buy",
  button2 = "Cancel",
  OnAccept = function() UI:OnSpinClicked(false, true) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:BoarStartReels()
  local b = self.boar
  self.lightMode = "spin"
  self:ClearWinLED()
  self.status:SetText("")
  for r = 1, 5 do
    b.floods[r]:Hide()
    b.reels[r]:Start((r - 1) * 0.05)
  end
  self.spinStarted = GetTime()
  FX.StopSound(self.loopSound)
  self.loopSound = FX.Sound("reel_loop")
end

function UI:BoarAbort()
  local b = self.boar
  if not b then return end
  for r = 1, 5 do
    local reel = b.reels[r]
    if reel.state == "spin" or reel.state == "windup" then reel:Land(randomRows(r), nil, nil, 3) end
  end
end

function UI:BoarFrame(dt)
  local b = self.boar
  if not b or not b.stage:IsShown() then return end
  local t = FX.time or 0
  local fl = 0.5 + 0.2 * sin(t * 9) + 0.1 * sin(t * 21)
  for r = 1, 5 do
    local reel = b.reels[r]
    reel:Update(dt)
    for i = 1, #reel.slots do
      local c = reel.slots[i]
      if c:IsShown() then
        if c.fire:IsShown() then c.fire:SetAlpha(fl) end
        if c.glow:IsShown() then c.glow:SetAlpha(0.55 + 0.45 * sin(t * 8)) end
      end
    end
    local f = b.floods[r]
    if f:IsShown() then f.glow:SetAlpha(0.55 + 0.3 * sin(t * 6 + r)) end
  end
  if b.board:IsShown() then
    for r = 1, 5 do
      for row = 1, ROWS do
        local sp = b.spots[r][row]
        if sp.locked then
          sp.glow:SetAlpha(0.55 + 0.25 * sin(t * 4 + r + row))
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
    for i = 1, #b.fused do
      local f = b.fused[i]
      if f:IsShown() then f.shine:SetAlpha(0.35 + 0.25 * sin(t * 5 + i)) end
    end
  end
  b.windowGlow:SetAlpha(0.42 + 0.12 * sin(t * 2.2))
end

---------------------------------------------------------------------------
-- Hoard Lock board helpers
---------------------------------------------------------------------------

local function spotEmpty(sp)
  sp.locked = nil
  sp.holder:SetScale(1)
  sp.holder:SetAlpha(1)
  sp.glow:Hide()
  sp.plate:SetVertexColor(0.45, 0.3, 0.28)
  sp.icon:SetTexture(nil)
  sp.spin:Hide()
  sp.value:SetText("")
  sp:Show()
end

local function spotLock(sp, gold)
  sp.locked = true
  sp.gold = gold
  local col = gold and GOLD or BLOOD
  sp.spin:Hide()
  sp.plate:SetVertexColor(col[1], col[2] + 0.3, col[3] + 0.3)
  sp.icon:SetTexture(FX.Icon(gold and G.GOLD_GEM or G.Symbols[GEM].icons))
  sp.icon:SetAlpha(1)
  sp.glow:SetVertexColor(col[1], col[2], col[3])
  sp.glow:Show()
end

function UI:BoarResetBoard()
  local b = self.boar
  b.lock = nil
  for r = 1, 5 do for row = 1, ROWS do spotEmpty(b.spots[r][row]) end end
  for i = 1, #b.fused do b.fused[i]:Hide() end
  b.fusedUsed = 0
  b.board:Hide()
  b.wheel:Hide()
end

function UI:BoarFusedFrame(s)
  local b = self.boar
  b.fusedUsed = (b.fusedUsed or 0) + 1
  local f = b.fused[b.fusedUsed]
  if not f then
    f = newFused(b)
    b.fused[b.fusedUsed] = f
  end
  local x, y = cellPos(s.r, s.row)
  local wpx, hpx = s.w * SYM_H - GAP, s.h * SYM_H - GAP
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", x, y)
  f:SetSize(wpx, hpx)
  local col = s.gold and GOLD or BLOOD
  local size = min(wpx, hpx) - 10
  f.gem:SetSize(size, size)
  f.gem:SetVertexColor(col[1], col[2] + 0.05, col[3] + 0.05)
  f.gem:SetAlpha(1)
  f.shine:SetSize(size * 1.4, size * 1.4)
  f.shine:SetVertexColor(col[1], col[2], col[3])
  f.glow:SetVertexColor(col[1], col[2], col[3])
  f.back:SetVertexColor(col[1] * 0.6, col[2] * 0.4 + 0.1, col[3] * 0.4 + 0.1)
  f.name:SetText(s.w > 1 and colorText(col, G.SHAPES[s.shape].name) or "")
  f.value:SetText("")
  f.holder:SetScale(1)
  f:SetAlpha(1)
  f:Show()
  return f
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

local lastGrunt = 0
local function grunt()
  local now = GetTime()
  if now - lastGrunt > 2.5 then
    lastGrunt = now
    FX.Voice("boars", "grunt")
  end
end

function UI:PlayBoar(res, bet, win, n)
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn)
    FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end)
  end
  local b = self.boar

  self.awaiting = false
  self.playing = true
  self.bet = bet
  self.featureHit = false
  self.overlay:Hide()
  if self.bigWin then self.bigWin:Hide() end
  self.overlayActive = false
  FX.rate = 1
  b.fs = nil
  self:BoarResetBoard()
  for r = 1, 5 do b.floods[r]:Hide() end
  local s = S()
  local balanceAfter = s and s.balance or 0
  local balanceBefore = s and (s.role == "player" and (balanceAfter - win) or balanceAfter) or 0
  self:Refresh()
  if s and s.role == "player" then self.creditLED.value:SetText(ns.Money(balanceBefore)) end

  local anySpinning = false
  for r = 1, 5 do local st = b.reels[r].state if st == "spin" or st == "windup" then anySpinning = true end end
  if not anySpinning then
    FX.Sound("spin_start")
    self:BoarStartReels()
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
  local hoardTotal = 0

  local function chain(list, done)
    local k = 0
    local function go()
      if token ~= UI.playToken then return end
      k = k + 1
      if list[k] then list[k](go) elseif done then done() end
    end
    go()
  end

  local function cell(r, row) return b.reels[r].rowCell[row] end

  local function clearMarks()
    for r = 1, 5 do
      for row = 1, ROWS do
        local c = cell(r, row)
        if c then c.glow:Hide() c.dim:Hide() end
      end
    end
  end

  ---------------------------------------------------------------- landing
  local function landGrid(grid, gemList, after)
    local vals = { {}, {}, {}, {}, {} }
    if gemList then
      for k = 1, #gemList do
        local e = gemList[k]
        if e.gold then vals[e.r][e.row] = "gold" end
      end
    end
    local elapsed = GetTime() - (self.spinStarted or GetTime())
    local first = max(0.15, 0.55 - elapsed)
    local seen = 0
    local function landAt(r)
      local function doLand()
        local reel = b.reels[r]
        reel.antGlow:Hide()
        if self.antSound then FX.StopSound(self.antSound) self.antSound = nil end
        local rows = { grid[r][1], grid[r][2], grid[r][3] }
        reel:Land(rows, vals[r], function()
          if token ~= UI.playToken then return end
          FX.Sound("reel_stop")
          local gemHere, idolHere = false, false
          for row = 1, ROWS do
            local c = cell(r, row)
            local x, y = FX.Pos(c)
            if rows[row] == SCAT then
              idolHere = true
              seen = seen + 1
              FX.Shockwave(x, y, 80, IDOL[1], IDOL[2], IDOL[3])
              FX.Sparkles(x, y, 10, 50, IDOL[1], IDOL[2], IDOL[3])
              FX.Pop(c.holder, 1.35, 1, 0.35)
            elseif rows[row] == GEM then
              gemHere = true
              local col = vals[r][row] == "gold" and GOLD or BLOOD
              FX.Shockwave(x, y, 80, col[1], col[2], col[3])
              FX.Sparkles(x, y, 10, 50, col[1], col[2], col[3])
              FX.Pop(c.holder, 1.35, 1, 0.35)
            elseif rows[row] == WILD then
              FX.Sparkles(x, y, 4, 40, GOLD[1], GOLD[2], GOLD[3])
            end
          end
          if gemHere then FX.Sound("gem_lock") end
          if idolHere then FX.Sound("scatter" .. min(3, seen)) end
          if r == 5 then
            FX.StopSound(self.loopSound)
            self.loopSound = nil
            after()
          else
            -- anticipation: two idols showing and reels still to land
            local antic = seen == 2 and not b.fs
            W(antic and 0 or 0.2, function()
              if antic then
                local nr = b.reels[r + 1]
                nr.antGlow:Show()
                FX.Tween(1.2, function(t) nr.antGlow:SetAlpha(0.5 + 0.5 * sin(t * 30)) end)
                self.antSound = FX.Sound("anticipation")
                self.status:SetText("|cfff0b050The idols stir... one more Razorfen Idol!|r")
                W(1.2, function() landAt(r + 1) end)
              else
                landAt(r + 1)
              end
            end)
          end
        end, 4)
      end
      doLand()
    end
    W(first, function() landAt(1) end)
  end

  -- a bought bonus starts with the reels still spinning: stop them anywhere
  local function settle(after)
    local spinning = {}
    for r = 1, 5 do
      local st = b.reels[r].state
      if st == "spin" or st == "windup" then spinning[#spinning + 1] = r end
    end
    if #spinning == 0 then return after() end
    local done = 0
    for k = 1, #spinning do
      local r = spinning[k]
      W(0.25 + (k - 1) * 0.1, function()
        b.reels[r]:Land(randomRows(r), nil, function()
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
    if st.nudged and #st.nudged > 0 then
      list[#list + 1] = function(go)
        FX.Sound("nudge")
        grunt()
        self.status:SetText("|cffffd100WILD NUDGE!|r |cffaaaaaaThe tusk nudges to fill its reel.|r")
        for k = 1, #st.nudged do
          local r = st.nudged[k]
          local f = b.floods[r]
          f:SetHeight(CELL)
          f:SetAlpha(0)
          f:Show()
          FX.Tween(0.5, function(t) f:SetHeight(CELL + (VIS - CELL) * t) f:SetAlpha(min(1, t * 2)) end, nil, Ease.outBack)
          local x, y = FX.Pos(b.reels[r].clip)
          FX.Sparkles(x, y, 18, 90, GOLD[1], GOLD[2], GOLD[3])
          FX.Shockwave(x, y, 120, GOLD[1], GOLD[2], GOLD[3])
        end
        W(0.9, function()
          for k = 1, #st.nudged do
            local r = st.nudged[k]
            b.reels[r]:SetRows({ WILD, WILD, WILD })
            local f = b.floods[r]
            FX.Fade(f, 1, 0, 0.3, function() f:Hide() end)
            for row = 1, ROWS do FX.Pop(cell(r, row).holder, 1.25, 1, 0.3) end
          end
          W(0.35, go)
        end)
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
                c.glow:SetVertexColor(1, 0.45, 0.35)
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
        W(st.win >= 5 and 1.4 or (b.fs and 0.8 or 0.9), function() clearMarks() go() end)
      end
    end
    local idols = st.idols or 0
    if idols >= 3 and (st.instant or 0) > 0 then
      list[#list + 1] = function(go)
        for r = 1, 5 do
          for row = 1, ROWS do
            local c = cell(r, row)
            if c and (st.orig or st.grid)[r][row] == SCAT then
              local col = IDOL
              c.glow:SetVertexColor(col[1], col[2], col[3])
              c.glow:Show()
              FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic)
              local x, y = FX.Pos(c)
              FX.Sparkles(x, y, 14, 70, col[1], col[2], col[3])
            end
          end
        end
        FX.Sound("feature")
        addRunning(st.instant, 0.6)
        if st.type == "spin" then
          self.status:SetText(("|cfff0b050%d RAZORFEN IDOLS!|r  |cffffffff%s|r"):format(idols, ns.Money(G.Payout(st.instant, bet))))
          W(1.4, function() clearMarks() go() end)
        else
          b.fs.total = b.fs.total + (st.retrigger or 0)
          FX.Sound("freespins")
          grunt()
          self:ShowOverlay(st.retrigger > 0 and ("+" .. st.retrigger .. " FREE SPINS") or "RAZORFEN IDOLS",
            "|cffffffff" .. ns.Money(G.Payout(st.instant, bet)) .. "|r", IDOL)
          self:RefreshBoar(S())
          W(2.0, function() self:HideOverlay() clearMarks() go() end)
        end
      end
    end
    if st.lock then
      list[#list + 1] = function(go)
        for k = 1, #st.gems do
          local e = st.gems[k]
          local c = cell(e.r, e.row)
          if c then
            local col = e.gold and GOLD or BLOOD
            c.glow:SetVertexColor(col[1], col[2], col[3])
            c.glow:Show()
            W((k - 1) * 0.06, function() FX.Pop(c.holder, 1.5, 1, 0.45, Ease.outElastic) end)
            local x, y = FX.Pos(c)
            FX.Sparkles(x, y, 14, 70, col[1], col[2], col[3])
          end
        end
        FX.Sound("gem_lock")
        self.status:SetText(("|cffff5060%d BLOOD GEMS!|r |cffaaaaaaThe Hoard Lock starts.|r"):format(#st.gems))
        W(1.2, function() clearMarks() go() end)
      end
    end
    chain(list, after)
  end

  ---------------------------------------------------------------- the pick
  local function pickStep(st)
    local function begin()
      self.featureHit = true
      self.lightMode = "feature"
      clearMarks()
      local P = PICKS[st.choice]
      self:Tint(1.2, 0.7, 0.65, P.color)
      FX.Sound("freespins")
      FX.Shake(self.content, 6, 0.4)
      W(0.3, grunt)
      W(1.2, function() FX.Voice("boars", "feature") end)
      self:ShowOverlay("THE BLOOD HOARD", colorText(P.color, P.name), BLOOD,
        st.bought and "bought" or (st.count .. " Razorfen Idols"))
      W(2.6, function() self:HideOverlay() W(0.3, nextStep) end)
    end
    if st.bought then settle(begin) else begin() end
  end

  ---------------------------------------------------------------- Hoard Lock
  local function lockStart(st)
    if st.reason ~= "idols" and not st.announced then
      -- 6+ Blood Gems (base game or free spins): the Hoard Lock, straight away
      st.announced = true
      self.featureHit = true
      self.lightMode = "feature"
      clearMarks()
      self:Tint(1.2, 0.7, 0.65, BLOOD)
      FX.Sound("freespins")
      FX.Shake(self.content, 6, 0.4)
      W(0.3, grunt)
      if st.reason == "gems" then W(1.2, function() FX.Voice("boars", "feature") end) end
      self:ShowOverlay("HOARD LOCK", ("|cffffffff%d BLOOD GEMS|r"):format(#st.locked), BLOOD,
        st.reason == "fs" and "inside the free spins - not doubled" or (st.spins .. " respins"))
      W(2.4, function() self:HideOverlay() W(0.3, function() lockStart(st) end) end)
      return
    end
    hoardTotal = 0
    local board = b.board
    b.lock = { left = st.spins, count = #st.locked }
    for r = 1, 5 do for row = 1, ROWS do spotEmpty(b.spots[r][row]) end end
    board:SetAlpha(0)
    board:Show()
    FX.Fade(board, 0, 1, 0.3)
    self.status:SetText(("|cffff5060HOARD LOCK|r  |cffaaaaaa%d respins - every gem that lands locks|r"):format(st.spins))
    -- the gems from the reels first, then the hoard's guaranteed extras drop in
    local order, nAdded = {}, 0
    for k = 1, #st.locked do if not st.locked[k].added then order[#order + 1] = st.locked[k] end end
    local nOwn = #order
    for k = 1, #st.locked do if st.locked[k].added then order[#order + 1] = st.locked[k] nAdded = nAdded + 1 end end
    for k = 1, #order do
      local e = order[k]
      local sp = b.spots[e.r][e.row]
      local delay = 0.15 + k * 0.12 + (e.added and 0.45 or 0)
      W(delay, function()
        if e.added and k == nOwn + 1 then
          self.status:SetText(("|cffff5060THE HOARD ADDS %d GEM%s|r"):format(nAdded, nAdded > 1 and "S" or ""))
        end
        spotLock(sp, e.gold)
        FX.Pop(sp.holder, e.added and 1.9 or 1.5, 1, e.added and 0.45 or 0.35, Ease.outElastic)
        FX.Sound("gem_lock")
        local x, y = FX.Pos(sp)
        local col = e.gold and GOLD or BLOOD
        FX.Shockwave(x, y, e.added and 110 or 80, col[1], col[2], col[3])
        if e.added then FX.Sparkles(x, y, 12, 60, col[1], col[2], col[3]) end
      end)
    end
    self:RefreshBoar(S())
    W(0.6 + #order * 0.12 + (nAdded > 0 and 0.6 or 0), nextStep)
  end

  local function lockSpin(st)
    -- empty spots shuffle, then the new gems drop in one by one
    for r = 1, 5 do
      for row = 1, ROWS do
        local sp = b.spots[r][row]
        if not sp.locked then
          sp.spin:Show()
          sp.spin:SetAlpha(0.55)
        end
      end
    end
    FX.Sound("spin_start")
    local loop = FX.Sound("reel_loop")
    b.lock.left = st.left
    self:RefreshBoar(S())
    W(0.75, function()
      FX.StopSound(loop)
      for r = 1, 5 do for row = 1, ROWS do b.spots[r][row].spin:Hide() end end
      FX.Sound("reel_stop")
      local nNew = #st.new
      for k = 1, nNew do
        local e = st.new[k]
        W((k - 1) * 0.22, function()
          local sp = b.spots[e.r][e.row]
          spotLock(sp, e.gold)
          FX.Pop(sp.holder, 1.6, 1, 0.4, Ease.outElastic)
          FX.Sound("gem_lock")
          local x, y = FX.Pos(sp)
          local col = e.gold and GOLD or BLOOD
          FX.Shockwave(x, y, 90, col[1], col[2], col[3])
          FX.Sparkles(x, y, 12, 60, col[1], col[2], col[3])
          b.lock.count = b.lock.count + 1
          self:RefreshBoar(S())
          if e.gold then
            FX.Sound("jackpot")
            self.status:SetText("|cffffd100A golden Heart of Agamaggan! The Thornwheel awaits.|r")
          end
        end)
      end
      local after = 0.35 + nNew * 0.22
      if nNew > 0 then
        if not st.full then self.status:SetText(("|cffff5060+%d|r |cffaaaaaagem%s locked|r"):format(nNew, nNew > 1 and "s" or "")) end
        if nNew >= 2 then W(0.2, grunt) end
      elseif st.left > 0 then
        self.status:SetText(("|cffaaaaaa%d respin%s left|r"):format(st.left, st.left == 1 and "" or "s"))
      end
      if st.full then
        W(after, function()
          FX.Sound("jackpot")
          FX.Shake(self.content, 8, 0.6)
          self.status:SetText("|cffff3030THE HOARD IS FULL!|r")
          W(1.0, nextStep)
        end)
      else
        W(after + 0.15, nextStep)
      end
    end)
  end

  local function lockEnd(st, after)
    self.status:SetText("|cffff5060THE GEMS FUSE...|r")
    local list = {}
    -- fuse: big shapes swallow their spots
    local bigOnes = {}
    for k = 1, #st.shapes do if st.shapes[k].w > 1 then bigOnes[#bigOnes + 1] = st.shapes[k] end end
    local frameOf = {}
    if #bigOnes > 0 then
      list[#list + 1] = function(go)
        for k = 1, #bigOnes do
          local s = bigOnes[k]
          W((k - 1) * 0.35, function()
            for dr = 0, s.w - 1 do
              for dy = 0, s.h - 1 do
                local sp = b.spots[s.r + dr][s.row + dy]
                FX.Fade(sp.holder, 1, 0, 0.2)
              end
            end
            local f = self:BoarFusedFrame(s)
            frameOf[s] = f
            FX.Pop(f.holder, 0.3, 1, 0.5, Ease.outElastic)
            FX.Sound("slam")
            FX.Shake(self.content, 3 + s.w * s.h * 0.5, 0.3)
            local x, y = FX.Pos(f)
            FX.Shockwave(x, y, 60 * max(s.w, s.h) + 60, 1, 0.2, 0.2)
            self.status:SetText(colorText(BLOOD, G.SHAPES[s.shape].name .. " GEM!"))
          end)
        end
        W(0.5 + #bigOnes * 0.35, function()
          if #bigOnes >= 2 then grunt() end
          go()
        end)
      end
    end
    -- crack every gem open, smallest first, biggest last
    local order = {}
    for k = 1, #st.shapes do order[k] = st.shapes[k] end
    table.sort(order, function(a, c) return a.w * a.h < c.w * c.h or (a.w * a.h == c.w * c.h and a.x < c.x) end)
    list[#list + 1] = function(go)
      self.status:SetText("|cffff5060CRACKING THE HOARD|r")
      local k = 0
      local function crack()
        if token ~= UI.playToken then return end
        k = k + 1
        local s = order[k]
        if not s then return go() end
        local big = s.w > 1
        local amount = G.Payout(s.x, bet)
        local target, valueText
        if big then
          target = frameOf[s]
          valueText = target.value
          FX.Fade(target.gem, 1, 0.25, 0.25)
        else
          target = b.spots[s.r][s.row]
          valueText = target.value
          target.icon:SetAlpha(0.25)
        end
        FX.Sound(big and "crack" or "gem_lock")
        local x, y = FX.Pos(target)
        local col = s.gold and GOLD or BLOOD
        FX.Sparkles(x, y, big and 30 or 10, big and 120 or 50, col[1], col[2], col[3])
        if big then FX.Shockwave(x, y, 160, col[1], col[2], col[3]) FX.CoinBurst(x, y, 6, 1) end
        FX.Pop(target.holder, big and 1.25 or 1.4, 1, 0.35)
        valueText:SetText("|cffffffff" .. compact(amount) .. "|r")
        hoardTotal = hoardTotal + s.x
        addRunning(s.x, big and 0.6 or 0.25)
        W(big and 0.9 or (#order > 10 and 0.16 or 0.24), crack)
      end
      crack()
    end
    if st.full then
      list[#list + 1] = function(go)
        hoardTotal = hoardTotal + G.FULL_X
        addRunning(G.FULL_X, 1.6)
        FX.Sound("jackpot")
        FX.Voice("boars", "bigwin", true)
        FX.Shake(self.content, 10, 0.8)
        self.coinFountain = 40
        self:ShowOverlay("GRAND", "|cffffffff" .. ns.Money(G.Payout(G.FULL_X, bet)) .. "|r", { 1, 0.25, 0.15 }, "all 15 spots full")
        W(3.6, function() self:HideOverlay() go() end)
      end
    end
    list[#list + 1] = function(go)
      W(0.4, go)
    end
    chain(list, after)
  end

  local function wheelStep(st, after)
    local w = b.wheel
    w.sub:SetText("")
    w:SetAlpha(0)
    w:Show()
    FX.Fade(w, 0, 1, 0.3)
    FX.Sound("feature")
    grunt()
    self.status:SetText("|cffffd100The Heart of Agamaggan spins the Thornwheel!|r")
    -- choose a slot holding the result, land it under the pointer
    local candidates = {}
    for k = 1, #w.slots do if w.slots[k].key == st.result then candidates[#candidates + 1] = k end end
    local target = candidates[random(#candidates)]
    local n = #w.slots
    local step = 2 * pi / n
    local start = w.angle % (2 * pi)
    local final = -(target - 1) * step
    while final < start do final = final + 2 * pi end
    final = final + 2 * pi * 4
    local lastTop
    W(0.5, function()
      FX.Tween(4.2, function(t)
        w.angle = start + (final - start) * t
        local top = self:LayoutThornwheel()
        if top ~= lastTop then
          lastTop = top
          FX.Sound("tick")
        end
      end, function()
        w.angle = final % (2 * pi)
        self:LayoutThornwheel()
        local amount = G.Payout(st.x, bet)
        FX.Sound("jackpot")
        FX.Shake(self.content, 6, 0.4)
        local x, y = FX.Pos(w.hub)
        FX.Shockwave(x, y, 220, 1, 0.8, 0.25)
        FX.CoinBurst(x, y, 10, 1.2)
        w.sub:SetText("|cffffd100" .. st.result .. "|r  |cffffffff" .. ns.Money(amount) .. "|r")
        FX.Pop(w.sub, 1.6, 1, 0.4)
        hoardTotal = hoardTotal + st.x
        addRunning(st.x, 1.0)
        if st.result == "GRAND" or st.result == "MAXI" then FX.Voice("boars", "bigwin", true) end
        W(2.6, function() FX.Fade(w, 1, 0, 0.3, function() w:Hide() after() end) end)
      end, Ease.outCubic)
    end)
  end

  local function hoardSummary(after)
    FX.Sound("collect")
    self:ShowOverlay("BLOOD HOARD WIN", "", BLOOD, "Hoard Lock")
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(hoardTotal, bet), 1.6 * pace(), ns.Money)
    W(3.0, function()
      self:HideOverlay(function()
        FX.Fade(b.board, 1, 0, 0.3, function()
          self:BoarResetBoard()
          if b.fs then self:Tint(0.95, 1.05, 0.75, THORN) else self:Tint(1, 1, 1, nil) end
          self:RefreshBoar(S())
          after()
        end)
      end)
    end)
  end

  ---------------------------------------------------------------- free spins
  local function fsStart(st)
    b.fs = { n = 0, total = st.spins }
    self:Tint(0.95, 1.05, 0.75, THORN)
    FX.Sound("freespins")
    self:ShowOverlay("FREE SPINS", ("|cffffffff%d SPINS|r  |cffa0c050WINS x%d|r"):format(st.spins, G.FS_MULT), THORN,
      "a tusk nudges to fill its reel")
    self:RefreshBoar(S())
    W(2.6, function() self:HideOverlay() W(0.3, nextStep) end)
  end

  local function fsSpin(st)
    b.fs.n = st.n
    b.fs.total = st.n + st.left - (st.retrigger or 0)
    self:RefreshBoar(S())
    FX.Sound("spin_start")
    self:BoarStartReels()
    landGrid(st.orig, st.gems, function() present(st, nextStep) end)
  end

  local function fsEnd(st)
    FX.Sound("collect")
    W(0.4, grunt)
    self:ShowOverlay("FREE SPINS WIN", "", THORN, ("%d free spins"):format(st.spins))
    self.coinFountain = 20
    FX.CountUp(self.overlay.sub, 0, G.Payout(st.total, bet), 1.6 * pace(), ns.Money)
    W(3.2, function()
      self:HideOverlay(function()
        b.fs = nil
        self:Tint(1, 1, 1, nil)
        self:RefreshBoar(S())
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
      landGrid(st.grid, st.gems, function() present(st, nextStep) end)
    elseif t == "pick" then
      pickStep(st)
    elseif t == "lock_start" then
      lockStart(st)
    elseif t == "lock_spin" then
      lockSpin(st)
    elseif t == "lock_end" then
      -- the hoard's summary comes after the Thornwheel when there is one
      local wheelNext = steps[i + 1] and steps[i + 1].type == "wheel"
      lockEnd(st, function()
        if wheelNext then nextStep() else hoardSummary(nextStep) end
      end)
    elseif t == "wheel" then
      wheelStep(st, function() hoardSummary(nextStep) end)
    elseif t == "fs_start" then
      fsStart(st)
    elseif t == "fs_spin" then
      fsSpin(st)
    elseif t == "fs_resume" then
      -- the free spins carry on after a Hoard Lock
      b.fs.n = st.n
      b.fs.total = st.n + st.left
      self.status:SetText(("|cffa0c050FREE SPINS|r |cffaaaaaa%d left|r"):format(st.left))
      self:RefreshBoar(S())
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
