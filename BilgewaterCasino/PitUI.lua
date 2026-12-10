-- Gadgetzan Deathroll: the pit on the cabinet. Open a round, join one, start it, and
-- watch it play out roll by roll. SPIN is the pit's one big button (OPEN / JOIN / START).
-- The rolls come from Pit.lua once every secret is in; this file only shows them.
-- At the practice table there is no one to play, so a round runs locally against
-- goblin bots for show: no gold, pretend or real, moves.
local ADDON, ns = ...
local UI, FX, G = ns.UI, ns.FX, ns.PitEngine
local Ease = FX.Ease
local H = UI.H
local tex, text, compact, skinButton = H.tex, H.text, H.compact, H.skinButton
local pace = H.pace
local MORPH, FRIZ, LEDF = H.MORPH, H.FRIZ, H.LEDF
local FRAME_W = H.FRAME_W
local floor, min, max, sin, random = math.floor, math.min, math.max, math.sin, math.random

local SAND = { 1, 0.72, 0.3 }
local WIN = { 0.4, 1, 0.45 }
local LOSE = { 1, 0.3, 0.25 }
local YOU = { 0.5, 0.8, 1 }
local DIM = { 0.6, 0.55, 0.5 }
local DARK = { 0.4, 0.16, 0.05 }
local BOTS = { "Sprocket", "Nixxa", "Rivvet", "Kezzle", "Boomer", "Gizmo", "Fizzlebang" }

local function S() return ns.db and ns.db.session end
local function hexc(c) return ("%02x%02x%02x"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255)) end
local function colorText(c, s) return "|cff" .. hexc(c) .. s .. "|r" end
local function commas(n)
  local s = tostring(n)
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then return s end
  end
end
local function short(n) return ns.ShortName and ns.ShortName(n) or n end
local function lit(b, on) if b.SetAlpha then b:SetAlpha(on and 1 or 0.55) end end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

function UI:BuildPit(parent)
  local d = { mode = "last", start = 1000, seats = 2, log = {} }
  self.pit = d
  local stage = CreateFrame("Frame", nil, parent)
  stage:SetAllPoints(parent)
  stage:Hide()
  d.stage = stage

  local hd = CreateFrame("Frame", nil, stage)
  hd:SetSize(FRAME_W - 90, 26)
  hd:SetPoint("TOP", 0, -104)
  hd.bg = tex(hd, "BACKGROUND", "plaque")
  hd.bg:SetAllPoints()
  hd.bg:SetVertexColor(0.6, 0.25, 0.08)
  hd.mid = text(hd, MORPH, 12, "OUTLINE")
  hd.mid:SetPoint("CENTER")
  d.header = hd

  -- the pit: the roll on the left, the seats on the right
  local top = CreateFrame("Frame", nil, stage)
  top:SetSize(FRAME_W - 70, 190)
  top:SetPoint("TOP", hd, "BOTTOM", 0, -6)
  local trim = tex(top, "BACKGROUND", nil, nil, -2)
  trim:SetColorTexture(0.75, 0.45, 0.15, 0.9)
  trim:SetPoint("TOPLEFT", -3, 3)
  trim:SetPoint("BOTTOMRIGHT", 3, -3)
  local sand = tex(top, "BACKGROUND", "tile_pit", nil, -1)
  sand:SetAllPoints()
  sand:SetVertexColor(0.85, 0.7, 0.55)
  d.top, d.window = top, top
  local glow = tex(top, "BACKGROUND", "tileglow", "ADD", 1)
  glow:SetPoint("TOPLEFT", -20, 20)
  glow:SetPoint("BOTTOMRIGHT", 20, -20)
  glow:SetVertexColor(SAND[1], SAND[2], SAND[3])
  d.windowGlow = glow

  d.rollBox = CreateFrame("Frame", nil, top)
  d.rollBox:SetSize(170, 150)
  d.rollBox:SetPoint("LEFT", 14, 0)
  d.skull = tex(d.rollBox, "BORDER")
  d.skull:SetTexture("Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
  d.skull:SetSize(54, 54)
  d.skull:SetPoint("TOP", 0, -4)
  d.skull:SetAlpha(0.25)
  d.big = text(d.rollBox, MORPH, 42, "THICKOUTLINE")
  d.big:SetPoint("CENTER", 0, -6)
  d.big:SetText("?")
  d.who = text(d.rollBox, FRIZ, 11, "OUTLINE")
  d.who:SetPoint("TOP", d.big, "BOTTOM", 0, -6)
  d.range = text(d.rollBox, LEDF, 11, "OUTLINE")
  d.range:SetPoint("BOTTOM", 0, 6)
  d.redGlow = tex(d.rollBox, "BACKGROUND", "glow", "ADD")
  d.redGlow:SetPoint("CENTER", d.big, "CENTER")
  d.redGlow:SetSize(160, 160)
  d.redGlow:SetVertexColor(1, 0.1, 0.05)
  d.redGlow:SetAlpha(0)

  -- eight seats, two columns of four
  d.seatRows = {}
  for i = 1, G.MAX_SEATS do
    local row = CreateFrame("Frame", nil, top)
    row:SetSize(140, 38)
    local col, r = (i - 1) % 2, floor((i - 1) / 2)
    row:SetPoint("TOPLEFT", top, "TOPLEFT", 196 + col * 148, -10 - r * 43)
    row.bg = tex(row, "BACKGROUND", "plaque")
    row.bg:SetAllPoints()
    row.bg:SetVertexColor(0.3, 0.14, 0.05)
    row.hl = tex(row, "BORDER", "glow", "ADD")
    row.hl:SetPoint("TOPLEFT", -8, 8)
    row.hl:SetPoint("BOTTOMRIGHT", 8, -8)
    row.hl:SetVertexColor(1, 0.8, 0.3)
    row.hl:SetAlpha(0)
    -- the seated player as a model when this client can see them (Models.SeatShow)
    row.model = ns.Models and ns.Models.NewSeatActor(row, 34, 40)
    if row.model then row.model:SetPoint("LEFT", 0, 1) end
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("TOPLEFT", 6, -5)
    row.name:SetWidth(128)
    row.name:SetJustifyH("LEFT")
    row.info = text(row, LEDF, 11, "OUTLINE")
    row.info:SetPoint("BOTTOMLEFT", 6, 5)
    row.info:SetWidth(128)
    -- with a model on the left, the text moves over
    row.inset = function(self, on)
      local x = on and 36 or 6
      self.name:ClearAllPoints() self.name:SetPoint("TOPLEFT", x, -5) self.name:SetWidth(134 - x)
      self.info:ClearAllPoints() self.info:SetPoint("BOTTOMLEFT", x, 5) self.info:SetWidth(134 - x)
    end
    row.info:SetJustifyH("LEFT")
    -- the rail: back this player with your BET (Last Man rounds you aren't playing in)
    row.back = skinButton(row, "BACK", 44, 18, function()
      local v = ns.Pit.view
      local n = v and v.names and v.names[i]
      if not n then return end
      local ok, err = ns.Pit.Bet(n, UI:CurrentBet())
      if not ok and err then ns.Print(err) end
      FX.Sound("chip")
    end, { 0.2, 0.35, 0.1 })
    row.back:SetPoint("RIGHT", -4, 0)
    row.back:Hide()
    d.seatRows[i] = row
  end

  -- controls: mode, start, seats; the stake is the cabinet's BET
  local ctl = CreateFrame("Frame", nil, stage)
  ctl:SetSize(FRAME_W - 70, 110)
  ctl:SetPoint("TOP", top, "BOTTOM", 0, -8)
  d.ctl = ctl
  d.tabLast = skinButton(ctl, "LAST MAN STANDING", 170, 24, function() UI:PitPick({ mode = "last" }) end, DARK)
  d.tabLast:SetPoint("TOPLEFT", 30, 0)
  d.tabSudden = skinButton(ctl, "SUDDEN DEATH", 130, 24, function() UI:PitPick({ mode = "sudden" }) end, DARK)
  d.tabSudden:SetPoint("LEFT", d.tabLast, "RIGHT", 8, 0)
  d.leaveBtn = skinButton(ctl, "LEAVE", 80, 24, function() ns.Pit.Leave() FX.Sound("click") end, { 0.5, 0.1, 0.06 })
  d.leaveBtn:SetPoint("LEFT", d.tabSudden, "RIGHT", 8, 0)
  d.startBtns = {}
  for i, n in ipairs(G.STARTS) do
    local b = skinButton(ctl, commas(n), 80, 24, function() UI:PitPick({ start = n }) end, DARK)
    b:SetPoint("TOPLEFT", 30 + (i - 1) * 88, -32)
    b.n = n
    d.startBtns[i] = b
  end
  d.seatsDown = skinButton(ctl, "-", 24, 24, function() UI:PitPick({ seats = d.seats - 1 }) end, DARK)
  d.seatsDown:SetPoint("TOPLEFT", 30 + #G.STARTS * 88 + 12, -32)
  d.seatsText = text(ctl, MORPH, 13, "OUTLINE")
  d.seatsText:SetPoint("LEFT", d.seatsDown, "RIGHT", 8, 0)
  d.seatsUp = skinButton(ctl, "+", 24, 24, function() UI:PitPick({ seats = d.seats + 1 }) end, DARK)
  d.seatsUp:SetPoint("LEFT", d.seatsDown, "RIGHT", 70, 0)
  d.info = text(ctl, FRIZ, 10, "OUTLINE")
  d.info:SetPoint("TOPLEFT", 30, -66)
  d.info:SetWidth(FRAME_W - 130)
  d.info:SetJustifyH("LEFT")
  d.info:SetSpacing(2)
  if H.tooltip then
    H.tooltip(d.tabLast, "Last Man Standing", "Whoever rolls a 1 is out and the range goes back to the start. The last one left takes the pot.")
    H.tooltip(d.tabSudden, "Sudden Death", "The first player to roll a 1 loses their stake; everyone else splits the pot.")
    H.tooltip(d.leaveBtn, "Stand up", "Leave the open round. Nothing is booked until it locks.")
  end

  self:BuildPitPaytable(parent)
  self:PitPick({})
  ns.On("PIT_CHANGED", function() if UI.game == "pit" and not UI.playing then UI:Refresh() end end)
  ns.On("PIT_RESULT", function(v) UI:PitResult(v) end)
  ns.On("PIT_LOCKED", function(v)
    if v.mySeat and UI.game ~= "pit" and not UI.playing and not UI.awaiting and UI.frame and UI.frame:IsShown() then UI:SetGame("pit") end
    if v.mySeat then FX.Sound("dice_shake") end
  end)
end

---------------------------------------------------------------------------
-- Rules page
---------------------------------------------------------------------------

function UI:BuildPitPaytable(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", 18, -18)
  p:SetPoint("BOTTOMRIGHT", -18, 18)
  p:SetFrameLevel(parent:GetFrameLevel() + 80)
  p:EnableMouse(true)
  local bg = tex(p, "BACKGROUND", "panel_pit")
  bg:SetAllPoints()
  local title = text(p, MORPH, 22, "THICKOUTLINE")
  title:SetPoint("TOP", 0, -14)
  title:SetText("|cffff7030GADGETZAN DEATHROLL|r")
  local close = skinButton(p, "CLOSE", 70, 22, function() p:Hide() end, DARK)
  close:SetPoint("BOTTOMRIGHT", -14, 12)
  p.note = text(p, FRIZ, 9, "OUTLINE")
  p.note:SetPoint("TOP", title, "BOTTOM", 0, -2)
  p.rows = {}
  for i = 1, 7 do
    local row = CreateFrame("Frame", nil, p)
    row:SetSize(FRAME_W - 110, 16)
    row:SetPoint("TOP", 0, -54 - (i - 1) * 18)
    row.name = text(row, FRIZ, 10, "OUTLINE")
    row.name:SetPoint("LEFT")
    row.pays = text(row, LEDF, 11, "OUTLINE")
    row.pays:SetPoint("RIGHT")
    p.rows[i] = row
  end
  local rules = text(p, FRIZ, 9, "OUTLINE")
  rules:SetPoint("TOP", 0, -54 - 7 * 18 - 8)
  rules:SetWidth(FRAME_W - 80)
  rules:SetJustifyH("LEFT")
  rules:SetSpacing(2)
  p.rules = rules
  self:RulesPage(p)
  p:Hide()
  self.pit.paytable = p
end

function UI:TogglePitPaytable()
  local p = self.pit.paytable
  if p:IsShown() then p:Hide() return end
  local bet = self:CurrentBet() or 0
  local v = ns.Pit.view
  local rake = (v and (v.state == "open" or v.state == "locked") and v.rake) or (v and v.houseRake) or 0
  p.note:SetText(("What a winner takes back on a %s stake, rake %d%% (the house's, shown before you sit)"):format(ns.Money(bet, true), rake))
  for i, row in ipairs(p.rows) do
    local n = i + 1
    local pay = G.Settle(bet, n, { winners = { [1] = true } }, rake)
    local split = G.Settle(bet, n, { winners = (function() local w = {} for k = 2, n do w[k] = true end return w end)() }, rake)
    row.name:SetText(("%d players"):format(n))
    row.pays:SetText(("Last Man: %s (%sx)    Sudden Death: %s each"):format(compact(pay[1]), ("%.2f"):format(pay[1] / max(bet, 1)), compact(split[2])))
  end
  p.rules:SetText(UI.RulesText({
    { "LAST MAN STANDING", "ff9040", {
      "2 to 8 players each put in the same stake. Everyone rolls in turn, 1 to the last number rolled. Roll a 1 and you're out; the range goes back to the start (100, 1,000 or 10,000) and the next player opens it.",
      "The last one left takes the pot. Heads-up that's 2x your stake.",
    } },
    { "SUDDEN DEATH", "ff5030", {
      "The first player to roll a 1 loses their stake. Everyone else splits the whole pot, so each gets their stake back plus a share of the loser's.",
    } },
    { "FAIR BY DESIGN", "80c0ff", {
      "Every seated player commits to a secret before the round locks, and the rolls come from all of them together. Nobody can pick a number: not you, not the other players, not the house.",
      "Who opens is drawn from the same secrets. The house only referees: it holds the stakes, takes no side and risks none of its gold. Its rake (0 to 3%, often 0) is shown before you sit and signed into the round.",
      "Your client plays the round itself and checks the house books exactly your stake and your winnings. If a seat walks away before revealing, the round is cancelled: everyone else gets their stake back plus a share of theirs, and nobody rolls.",
    } },
  }))
  p:Show()
end

---------------------------------------------------------------------------
-- Picks and state
---------------------------------------------------------------------------

function UI:PitPick(t)
  local d = self.pit
  if not d or self.playing then return end
  if t.mode then d.mode = t.mode end
  if t.start then d.start = t.start end
  if t.seats then d.seats = max(G.MIN_SEATS, min(G.MAX_SEATS, t.seats)) end
  if next(t) then FX.Sound("click") end
  self:Refresh()
end

-- What the big button does now, and its label: OPEN, JOIN, START, or a reason it can't.
function UI:PitButton(s)
  local v = ns.Pit.view
  local bet = self:CurrentBet() or 0
  if not s then return nil, "SIT DOWN" end
  if s.practice then return "practice", "ROLL" end
  if not s.seated then return nil, "SIT DOWN" end
  if s.dispute then return nil, "FROZEN" end
  if not v or v.host ~= s.partner or v.state == "none" or v.state == "done" or v.state == "closed" then
    if bet > (s.balance or 0) or bet <= 0 then return nil, "OPEN" end
    return "open", "OPEN"
  end
  if v.state == "open" then
    if v.mine then
      if v.opener == ns.Me() and #v.names >= G.MIN_SEATS then return "go", "START" end
      return nil, "WAITING"
    end
    if #v.names >= (v.max or 0) then return nil, "FULL" end
    if (v.stake or 0) > (s.balance or 0) then return nil, "JOIN" end
    return "join", "JOIN"
  end
  return nil, "ROLLING"
end

function UI:PitAction()
  local s = S()
  local what = self:PitButton(s)
  local d = self.pit
  if what == "practice" then return self:PitPractice() end
  if what == "open" then
    local ok, err = ns.Pit.Open(d.mode, d.start, self:CurrentBet(), d.seats)
    if not ok and err then ns.Print(err) end
    FX.Sound("chip")
  elseif what == "join" then
    ns.Pit.Join()
    FX.Sound("chip")
  elseif what == "go" then
    ns.Pit.Go()
    FX.Sound("dice_shake")
  end
  self:Refresh()
end

-- The pit as the house last told us (or the local practice round).
local function shownView(d)
  if d.practice then return d.practice end
  return ns.Pit.view
end

-- A seat's model and its red "out" glow (held for the rest of the round).
local function seatModel(row, name, mood)
  local M = ns.Models
  local up = M and M.SeatShow(row.model, name) or false
  row:inset(up)
  if up and mood then M.SeatEmote(row.model, mood) end
end
local function markOut(row, on)
  row.out = on or nil
  if on then
    row.hl:SetVertexColor(1, 0.12, 0.05)
    row.hl:SetAlpha(0.75)
  else
    row.hl:SetVertexColor(1, 0.8, 0.3)
    row.hl:SetAlpha(0)
  end
end

function UI:RefreshPit(s)
  local d = self.pit
  if not d or self.game ~= "pit" then return end
  local v = shownView(d)
  local open = v and (v.state == "open" or v.state == "locked")
  -- the header: the round's terms (or the house's rake for the next one)
  if open then
    d.header.mid:SetText(("|cffffd0a0%s|r  from |cffffffff%s|r  stake |cffffffff%s|r  |cffaaaaaa%d of %d seated, rake %d%%|r"):format(
      G.MODE_NAME[v.mode] or "", commas(v.start or 0), ns.Money(v.stake or 0, true), #(v.names or {}), v.max or 0, v.rake or 0))
  else
    local rake = (v and v.houseRake) or 0
    d.header.mid:SetText(("|cffffd0a0NO ROUND OPEN|r  |cffaaaaaaopen one below. This house's rake: %d%%|r"):format(rake))
  end
  -- seats
  local names = v and (v.lock and {} or v.names) or {}
  if v and v.lock then for i, st in ipairs(v.lock) do names[i] = st.name end end
  if not self.playing then
    for i, row in ipairs(d.seatRows) do
      local n = names[i]
      row:SetShown(n ~= nil or (open and i <= (v.max or 0)))
      local lost = n and v.result and (v.result.pays[i] or 0) <= 0
      markOut(row, lost)
      if n then
        seatModel(row, n, v.result and (lost and "die" or "cheer") or nil)
        local me = n == ns.Me() or (d.practice and i == 1)
        row.name:SetText(colorText(me and YOU or SAND, short(n)) .. (v.opener == n and " |cffaaaaaa(opener)|r" or ""))
        local status = ""
        if v.result then
          local p = v.result.pays[i] or 0
          status = p > 0 and colorText(WIN, "+" .. ns.Money(p, true)) or colorText(LOSE, "out")
        elseif v.lock then
          status = colorText(DIM, "locked in")
        else
          status = colorText(DIM, "seated")
        end
        if v.myBet and v.myBet.seat == n and not v.result then status = status .. colorText(WIN, "  your bet") end
        row.info:SetText(status)
        row.bg:SetVertexColor(0.3, 0.14, 0.05)
      else
        seatModel(row, nil)
        row.name:SetText(colorText(DIM, "empty seat"))
        row.info:SetText("")
      end
      local canBack = n and v.state == "open" and not v.mine and G.RAIL_MODES[v.mode] and not d.practice
        and s and s.seated and not s.practice and v.host == s.partner
      row.back:SetShown(canBack and true or false)
    end
  end
  -- controls
  local editing = not open
  for _, b in ipairs({ d.tabLast, d.tabSudden, d.seatsDown, d.seatsUp }) do b:SetEnabled(editing) end
  for _, b in ipairs(d.startBtns) do b:SetEnabled(editing) lit(b, b.n == d.start) end
  lit(d.tabLast, d.mode == "last")
  lit(d.tabSudden, d.mode == "sudden")
  d.seatsText:SetText(colorText(SAND, d.seats .. " seats"))
  d.leaveBtn:SetShown(v and v.state == "open" and v.mine and not d.practice or false)
  local bet = self:CurrentBet() or 0
  local n = (open and v.max) or d.seats
  local stake = (open and v.stake) or bet
  local rake = (open and v.rake) or (v and v.houseRake) or 0
  local pay = G.Settle(stake, n, { winners = { [1] = true } }, rake)
  local lines = {}
  if open then
    lines[1] = ("This round: |cffffffff%s|r at %s a seat. The last one standing takes up to |cffffd060%s|r."):format(
      G.MODE_NAME[v.mode], ns.Money(stake), ns.Money(pay[1]))
  elseif s and s.practice then
    lines[1] = "Practice: ROLL plays a round against goblin bots for show. No gold moves, pretend or real."
  else
    lines[1] = ("Open a round: your BET is the stake. %d seats at %s: the winner takes %s%s."):format(n, ns.Money(stake), ns.Money(pay[1]),
      rake > 0 and (" after the house's " .. rake .. "% rake") or "")
  end
  lines[2] = "|cffaaaaaaEvery seat commits a secret first; the rolls come from all of them. The house only holds the stakes.|r"
  if open and G.RAIL_MODES[v.mode] and not d.practice then
    local mine = v.myBet and (" You backed |cffffffff%s|r for %s."):format(short(v.myBet.seat), ns.Money(v.myBet.amount, true)) or (not v.mine and " BACK a player with your BET." or "")
    lines[#lines + 1] = ("|cff80ff80Rail:|r %d bet%s, pool %s.%s"):format(v.railCount or 0, (v.railCount or 0) == 1 and "" or "s", ns.Money(v.railPool or 0, true), mine)
  end
  if v and v.fault then lines[#lines + 1] = colorText(LOSE, "Last round: " .. v.fault) end
  d.info:SetText(table.concat(lines, "\n"))
  -- the big button
  local b = self.spinButton
  if self.playing then return end
  local what, label = self:PitButton(s)
  b:SetEnabled(what ~= nil)
  b.label:SetText(what and ("|cffffffff" .. label .. "|r") or ("|cff999999" .. label .. "|r"))
end

function UI:PitAbort()
  local d = self.pit
  if not d then return end
  d.rolling = false
  d.redGlow:SetAlpha(0)
end

function UI:PitFrame(dt)
  local d = self.pit
  if not d or not d.stage:IsShown() then return end
  local t = FX.time or 0
  d.windowGlow:SetAlpha(0.3 + 0.1 * sin(t * 2))
  if d.rolling then
    d.tumble = (d.tumble or 0) + dt
    if d.tumble > 0.05 then
      d.tumble = 0
      d.big:SetText(colorText({ 0.8, 0.8, 0.8 }, tostring(floor(random() * (d.tumbleMax or 100)) + 1)))
    end
  end
  if d.turnRow then d.turnRow.hl:SetAlpha(0.35 + 0.25 * sin(t * 9)) end
end

---------------------------------------------------------------------------
-- Practice: a local round against bots
---------------------------------------------------------------------------

function UI:PitPractice()
  local d = self.pit
  if self.playing then return end
  local F = ns.Fair
  local n = d.seats
  local names, secrets = { ns.Me() or "You" }, {}
  for i = 2, n do names[i] = BOTS[i - 1] end
  local rid = "practice-" .. tostring(floor((GetTime and GetTime() or 0) * 1000))
  for i = 1, n do secrets[i] = F.NewSecret() end
  local seed = G.Seed(rid, secrets)
  local res = G.Play(F.Stream(seed, rid, 1), n, d.mode, d.start)
  local stake = self:CurrentBet() or 0
  local pays, rake = G.Settle(stake, n, res, 0)
  local lock = {}
  for i = 1, n do lock[i] = { name = names[i] } end
  d.practice = { state = "locked", mode = d.mode, start = d.start, stake = stake, rake = 0, max = n, names = names, lock = lock,
    opener = names[1], mySeat = 1, result = { res = res, pays = pays, rake = rake, seed = seed }, practice = true }
  self:PitResult(d.practice)
end

---------------------------------------------------------------------------
-- Playback
---------------------------------------------------------------------------

-- A round's result arrived: play it if the pit is on show, else say it in chat.
function UI:PitResult(v)
  local d = self.pit
  if not d or not v or not v.result then return end
  local mine = v.mySeat and v.result.pays[v.mySeat]
  local rail = v.myRail and v.result.railPays and v.result.railPays[v.myRail]
  if self.game ~= "pit" or not (self.frame and self.frame:IsShown()) or self.playing then
    if v.mySeat then
      ns.Print("Deathroll round at %s: %s", short(v.host or "?"), mine > 0 and ("you won |cff40ff40" .. ns.Money(mine) .. "|r") or ("you lost your " .. ns.Money(v.stake) .. " stake"))
    elseif rail then
      ns.Print("Deathroll rail bet at %s: %s", short(v.host or "?"), rail > 0 and ("you got back |cff40ff40" .. ns.Money(rail) .. "|r") or "your player lost")
    end
    return
  end
  self:PlayPit(v)
end

function UI:PlayPit(v)
  local d = self.pit
  self.playToken = (self.playToken or 0) + 1
  local token = self.playToken
  local function W(sec, fn) FX.Wait(sec * pace(), function() if token == UI.playToken then fn() end end) end
  self.playing = true
  self.overlay:Hide()
  self.overlayActive = false
  FX.rate = 1
  local names = {}
  for i, st in ipairs(v.lock) do names[i] = st.name end
  local res, pays = v.result.res, v.result.pays
  local steps = res.steps
  local me = v.mySeat
  -- longer rounds play quicker, so 8 seats from 10,000 don't drag
  local speed = #steps > 80 and 0.55 or #steps > 40 and 0.75 or 1
  d.log = {}
  self.spinButton:Enable()
  self.spinButton.label:SetText("|cffffffffSKIP|r")
  self.winLED.value:SetText("")
  for i, row in ipairs(d.seatRows) do
    row:SetShown(names[i] ~= nil)
    if names[i] then
      row.name:SetText(colorText(i == me and YOU or SAND, short(names[i])))
      row.info:SetText(colorText(DIM, "in"))
      row.bg:SetVertexColor(0.3, 0.14, 0.05)
      markOut(row, false)
      seatModel(row, names[i], "stand")
    end
  end
  self.status:SetText(colorText(SAND, ("%s from %s - %d players, %s pot"):format(G.MODE_NAME[v.mode], commas(v.start), #names, ns.Money(v.stake * #names, true))))
  FX.Voice("pit", "hello", true)
  local i = 0
  local antic = false
  local function finish()
    d.rolling = false
    d.turnRow = nil
    for k, row in ipairs(d.seatRows) do
      if not row.out then row.hl:SetAlpha(0) end
      if names[k] and pays[k] > 0 and ns.Models then ns.Models.SeatEmote(row.model, "cheer") end
    end
    if res.cancel then
      -- a secret never came in: nobody rolled, every seat that revealed got its stake back
      -- plus a share of the missing stakes (#72)
      local gone = {}
      for k = 1, #names do if res.losers[k] then gone[#gone + 1] = k == me and "You" or short(names[k]) end end
      local line = table.concat(gone, ", ") .. " didn't reveal"
      FX.Voice("pit", "feature")
      if me and pays[me] > 0 then
        self:ShowOverlay("ROUND CANCELLED", colorText(SAND, line), SAND, "+" .. ns.Money(pays[me] - v.stake, true) .. " on top of your stake back")
        self.winLED.value:SetText(ns.Money(pays[me]))
        self.status:SetText(colorText(SAND, ("Cancelled: %s. Your stake came back plus %s."):format(line, ns.Money(pays[me] - v.stake, true))))
      else
        self:ShowOverlay("ROUND CANCELLED", colorText(SAND, line), me and LOSE or SAND, v.myRail and "Rail bets handed back" or nil)
        self.status:SetText(me and colorText(LOSE, "Cancelled: your secret never reached the house, so your stake went to the others.")
          or colorText(SAND, "Cancelled: " .. line .. "."))
      end
      W(2.6, function()
        self:HideOverlay()
        self.playing = false
        if v.practice then d.practice.state = "done" end
        self:Refresh()
      end)
      return
    end
    local won = me and pays[me] > 0
    local tag = v.mode == "last" and "LAST ONE STANDING" or "SUDDEN DEATH"
    local winners = {}
    for k = 1, #names do if pays[k] > 0 then winners[#winners + 1] = short(names[k]) end end
    if won then
      local net = pays[me] - v.stake
      FX.Sound("win_big")
      FX.Voice("pit", "bigwin")
      local bx, by = FX.Pos(d.rollBox)
      FX.CoinBurst(bx, by, 24, 1.2)
      self:ShowOverlay(v.mode == "last" and "LAST ONE STANDING" or "YOU SURVIVED", colorText(WIN, "YOU WIN " .. ns.Money(pays[me], true)),
        WIN, net > 0 and ("+" .. ns.Money(net, true) .. " on your " .. ns.Money(v.stake, true) .. " stake") or nil)
      self.winLED.value:SetText(ns.Money(pays[me]))
      self.status:SetText(colorText(WIN, ("You win %s!"):format(ns.Money(pays[me], true))) .. (v.practice and " |cffaaaaaa(practice: nothing booked)|r" or ""))
    elseif v.myRail and (v.result.railPays[v.myRail] or 0) > 0 then
      local got = v.result.railPays[v.myRail]
      FX.Sound("win_big")
      FX.Voice("pit", "bigwin")
      self:ShowOverlay(tag, colorText(WIN, "YOUR PICK PAID " .. ns.Money(got, true)), WIN, table.concat(winners, ", ") .. " won")
      self.winLED.value:SetText(ns.Money(got))
      self.status:SetText(colorText(WIN, ("Your rail bet paid %s."):format(ns.Money(got, true))))
    else
      FX.Voice("pit", me and "lose" or "feature")
      self:ShowOverlay(tag, colorText(SAND, table.concat(winners, ", ") .. (#winners == 1 and " TAKES THE POT" or " SPLIT THE POT")), me and LOSE or SAND)
      self.status:SetText(me and colorText(LOSE, "Out. Better luck next round.") or colorText(SAND, table.concat(winners, ", ") .. " won."))
    end
    W(2.6, function()
      self:HideOverlay()
      self.playing = false
      if v.practice then d.practice.state = "done" end
      self:Refresh()
    end)
  end
  local function nextStep()
    if token ~= UI.playToken then return end
    i = i + 1
    local st = steps[i]
    if not st or st.type == "win" or st.type == "cancel" then return finish() end
    if st.type == "out" then
      local row = d.seatRows[st.seat]
      row.info:SetText(colorText(LOSE, st.why == "noreveal" and "walked away" or "OUT"))
      row.bg:SetVertexColor(0.15, 0.05, 0.04)
      if d.turnRow == row then d.turnRow = nil end
      markOut(row, true)
      if ns.Models and st.why ~= "noreveal" then ns.Models.SeatEmote(row.model, "die") end
      if st.seat == me then
        FX.Voice("pit", "lose")
        self.status:SetText(colorText(LOSE, "You rolled a 1."))
      end
      return W(st.why == "noreveal" and 0.4 or 0.8 * speed, nextStep)
    end
    if st.type == "reset" then
      d.range:SetText(colorText(SAND, "back to " .. commas(st.start)))
      FX.Sound("whoosh")
      return W(0.5 * speed, nextStep)
    end
    -- a roll: the seat lights up, the number tumbles, then lands
    local row = d.seatRows[st.seat]
    if d.turnRow and d.turnRow ~= row and not d.turnRow.out then d.turnRow.hl:SetAlpha(0) end
    d.turnRow = row
    local you = st.seat == me
    d.who:SetText(colorText(you and YOU or SAND, (you and "You" or short(names[st.seat])) .. " rolls"))
    d.range:SetText(colorText(DIM, "1-" .. commas(st.max)))
    d.tumbleMax = st.max
    d.rolling = true
    d.redGlow:SetAlpha(0)
    if st.max <= 10 and not antic then antic = true FX.Sound("anticipation") end
    if st.max <= 10 then FX.Sound("heartbeat") end
    FX.Sound("dice_throw")
    W((st.max > 100 and 0.45 or 0.35) * speed, function()
      d.rolling = false
      local one = st.roll == 1
      d.big:SetText(colorText(one and LOSE or (you and YOU or { 1, 1, 1 }), commas(st.roll)))
      FX.Pop(d.rollBox, one and 1.5 or 1.25, 1, 0.3, Ease.outBack)
      row.info:SetText(colorText(one and LOSE or DIM, "rolled " .. commas(st.roll)))
      if one then
        d.redGlow:SetAlpha(0.9)
        FX.Fade(d.redGlow, 0.9, 0, 1.2)
        FX.Shake(self.content, 7, 0.45)
        FX.Sound("slam")
        W(0.5 * speed, nextStep)
      else
        W((st.roll <= 10 and 0.4 or 0.15) * speed, nextStep)
      end
    end)
  end
  d.big:SetText("?")
  W(0.5, nextStep)
end
