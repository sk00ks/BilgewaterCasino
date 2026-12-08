-- The WIN LED through every slot's feature: once a feature's running total is on the
-- LED it must stay there (no blanking as each free spin / respin starts) until the play
-- ends, the LED then shows the play's total as BONUS WIN, and the next spin keeps it as
-- "last bonus" on the caption.  node run.js test_winled.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run

local c = T.newClient("Sassy", 300 * 10000)
c.fire("PLAYER_LOGIN")
local UIp = c.ns.UI
c.ns.Fire("TOGGLE_UI", true)

local seedX = 4242.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local FEATURE = { fs_start = true, lock_start = true, bonus = true, bonus_start = true, trigger = true }

local function findFeature(G)
  for _ = 1, 60000 do
    local res = G.Spin(lcg)
    for _, st in ipairs(res.steps or {}) do
      if FEATURE[st.type] and (res.totalX or 0) > 0 then return res end
    end
  end
end

local slots = { { id = "kettles", name = "" } }
for _, m in ipairs(UIp.MACHINES) do if not m.table and m.id ~= "vault" then slots[#slots + 1] = m end end

local tested = 0
for _, m in ipairs(slots) do
  local G = c.ns[m.name .. "Engine"]
  local res = findFeature(G)
  if not res then
    print("  --  " .. m.id .. ": no feature spin found in the sample, skipped")
  else
    res.game = m.id
    UIp:SetGame(m.id)
    UIp.lastBonus = nil
    UIp.winLED.value:SetText("old")
    local win = G.Payout(res.totalX, 100)
    UIp:Play(res, 100, win, 0)
    check(UIp.winLED.value:GetText() ~= "old", m.id .. ": a new play starts with the WIN LED cleared")
    local shown, blinks, t = false, 0, 0
    while UIp.playing and t < 900 do
      run(0.1)
      t = t + 0.1
      local v = UIp.winLED.value:GetText()
      if v ~= "" then shown = true elseif shown and UIp.playing then blinks = blinks + 1 end
    end
    check(not UIp.playing, m.id .. ": feature played to the end (" .. ("%.1fx"):format(res.totalX) .. ")")
    check(blinks == 0, m.id .. ": the WIN LED never blanked mid-play (" .. blinks .. " blanks)")
    check(UIp.featureHit, m.id .. ": the play counted as a feature")
    check(UIp.winLED.value:GetText() == c.ns.Money(win), m.id .. ": the LED ends on the play's total")
    check(UIp.winLED.cap:GetText() == "BONUS WIN", m.id .. ": captioned BONUS WIN after the feature")
    check(UIp.lastBonus and UIp.lastBonus[m.id] and UIp.lastBonus[m.id].win == win, m.id .. ": last bonus remembered")
    -- the next spin: LED blanks, the caption keeps the last bonus
    UIp:ClearWinLED()
    check(UIp.winLED.value:GetText() == "", m.id .. ": the next spin clears the LED")
    check(UIp.winLED.cap:GetText():find("last bonus", 1, true) ~= nil, m.id .. ": caption keeps the last bonus")
    tested = tested + 1
  end
end
check(tested >= 20, tested .. " slots checked")

-- a spin-checker replay of a bonus shows BONUS WIN but isn't remembered as the last bonus
do
  local G = c.ns.WorgenEngine
  local res = findFeature(G)
  res.game = "worgen"
  UIp:SetGame("worgen")
  UIp.lastBonus = nil
  UIp.replay = { n = 1, bet = 100, win = G.Payout(res.totalX, 100), to = 0 }
  UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
  local t = 0
  while UIp.playing and t < 900 do run(0.5) t = t + 0.5 end
  check(not UIp.playing and UIp.winLED.cap:GetText() == "BONUS WIN", "a replayed bonus shows BONUS WIN")
  check(not (UIp.lastBonus and UIp.lastBonus.worgen), "a replayed bonus isn't kept as the last bonus")
  UIp:EndReplayView()
end

-- a bought bonus: the big-win banner reads the multiple of what was paid, not of the bet
do
  local G = c.ns.HeistEngine
  local res
  for _ = 1, 400 do
    local r = G.Spin(lcg, nil, nil, "buy")
    if (r.totalX or 0) >= 10 then res = r break end
  end
  check(res ~= nil, "found a bought heist that pays 10x+ (" .. (res and ("%.1fx"):format(res.totalX) or "none") .. ")")
  if res then
    res.game = "heist"
    UIp:SetGame("heist")
    local win = G.Payout(res.totalX, 100)
    UIp.playCost = 100 * 100
    UIp:Play(res, 100, win, 0)
    local mult, t = nil, 0
    while UIp.playing and t < 900 do
      run(0.1) t = t + 0.1
      if UIp.bigWin and UIp.bigWin:IsShown() then mult = UIp.bigWin.mult:GetText() end
    end
    check(mult and mult:find("WHAT YOU PAID", 1, true), "the banner says what you paid: " .. tostring(mult))
    local shown = tonumber(mult and mult:match("^([%d%.]+)x") or "")
    check(shown and math.abs(shown - win / 10000) < 0.06, ("and the multiple is of the 100x cost (%s vs %.2f)"):format(tostring(shown), win / 10000))
    check(UIp.lastBonus.heist.cost == 10000, "the last bonus keeps what was paid")
    check(UIp.playCost == nil, "the cost is used once")
  end
end

-- table games never record a "last bonus"
UIp.lastBonus = nil
UIp:SetGame("plinko")
UIp.featureHit = true
UIp:FinishPlay({}, 100, 100000, nil, 0, 0, function() end)
check(not (UIp.lastBonus and UIp.lastBonus.plinko), "table games don't record a last bonus")
UIp:SetGame("kettles")
print("WIN LED TESTS PASSED")
