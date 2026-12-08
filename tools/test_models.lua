-- Win models (Models.lua): your character, the machine's boss and a spell effect on the
-- big-win banner and bonus overlays; off with the setting; gone when the banner goes.
-- Harness only: the mock client has no real models, so this checks the wiring, not looks.
-- node run.js test_models.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run

local c = T.newClient("Sassy", 300 * 10000)
c.fire("PLAYER_LOGIN")
local ns = c.ns
local UIp, M = ns.UI, ns.Models
ns.Fire("TOGGLE_UI", true)

check(M ~= nil and UIp.models ~= nil, "model frames are built on the overlays")
local win, bonus = UIp.models.win, UIp.models.bonus

-- record what each model frame is asked to show
local calls = {}
local function spy(frame, tag)
  for _, k in ipairs({ "SetUnit", "SetDisplayInfo", "SetModel", "SetAnimation" }) do
    frame[k] = function(_, v) calls[#calls + 1] = { tag = tag, k = k, v = v } end
  end
end
spy(win.me, "me") spy(win.boss, "boss") spy(win.fx, "fx")
spy(bonus.me, "bme") spy(bonus.boss, "bboss") spy(bonus.fx, "bfx")
local function saw(tag, k, v)
  for _, e in ipairs(calls) do if e.tag == tag and e.k == k and (v == nil or e.v == v) then return true end end
  return false
end

-- 1. a big-win banner on Onyxia's Hoard: you, Onyxia, the BIG WIN effect
UIp:SetGame("onyxia")
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
check(win.me:IsShown() and saw("me", "SetUnit", "player"), "your character is on the banner (SetUnit player)")
check(saw("me", "SetAnimation", M.ANIM.CHEER), "and cheers")
check(win.boss:IsShown() and saw("boss", "SetDisplayInfo", 8570), "Onyxia (display 8570) stands on the other side")
check(win.fx:IsShown() and saw("fx", "SetModel", M.EFFECTS.holySmite), "BIG WIN plays its spell effect")
run(2.5)
check(saw("me", "SetAnimation", M.ANIM.CHEER), "the emote loop keeps running")

-- 2. the count climbs to EPIC: dance and the epic effect
calls = {}
M.Tier(UIp, "EPIC WIN")
check(saw("me", "SetAnimation", M.ANIM.DANCE), "EPIC WIN: your character dances")
check(saw("fx", "SetModel", M.EFFECTS.shadowFissure), "EPIC WIN: the effect steps up")

-- 3. the banner goes: every model goes with it and no timer brings it back
UIp:HideBigWin()
run(1)
check(not win.me:IsShown() and not win.boss:IsShown() and not win.fx:IsShown(), "banner closed: models hidden")
calls = {}
run(5)
check(#calls == 0, "no model is touched after the banner closed (" .. #calls .. " calls)")

-- 4. a bonus overlay: you, the machine's NPC and its effect
UIp:SetGame("faire")
UIp:ShowOverlay("FREE SPINS", "10 SPINS", { 1, 0.4, 0.85 })
check(bonus.me:IsShown() and saw("bme", "SetAnimation", M.ANIM.EXCLAIM), "bonus trigger: your character exclaims")
check(bonus.boss:IsShown() and saw("bboss", "SetDisplayInfo", 14855), "Silas Darkmoon (14855) stands beside the Faire bonus")
check(saw("bfx", "SetModel", M.EFFECTS.arcaneBurst), "Darkmoon Faire's bonus effect")
UIp:HideOverlay()
run(1)
UIp:ShowOverlay("FREE SPINS WIN", "", { 1, 0.4, 0.85 })
check(saw("bme", "SetAnimation", M.ANIM.APPLAUD), "a feature's total: your character applauds")
UIp:HideOverlay()
run(1)
check(not bonus.me:IsShown() and not bonus.fx:IsShown(), "overlay closed: models hidden")

-- 5. the setting turns it all off
ns.db.noModels = true
calls = {}
UIp:ShowBigWin("MEGA WIN", { 1, 0.8, 0.3 })
check(not win.me:IsShown() and not win.boss:IsShown() and not win.fx:IsShown(), "models off: nothing shown")
check(#calls == 0, "models off: no model is loaded")
UIp:HideBigWin()
run(1)
ns.db.noModels = nil

-- 6. a client without the model: the fallback, then hidden (the overlay is complete without it)
UIp:SetGame("firelands")
calls = {}
local ragnaros = true
win.boss.GetModelFileID = function() if ragnaros then return nil end return 123 end
win.boss.SetDisplayInfo = function(_, v) calls[#calls + 1] = { tag = "boss", k = "SetDisplayInfo", v = v } ragnaros = v == 11121 end
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
run(1)
check(saw("boss", "SetDisplayInfo", 11121) and saw("boss", "SetDisplayInfo", 12129) and win.boss:IsShown(), "no Ragnaros in this client: Baron Geddon instead")
UIp:HideBigWin()
run(1)
ragnaros = true
win.boss.SetDisplayInfo = function(_, v) calls[#calls + 1] = { tag = "boss", k = "SetDisplayInfo", v = v } end
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
run(2)
check(not win.boss:IsShown(), "a model the client doesn't have at all is hidden")
check(win.me:IsShown(), "the rest stays")
UIp:HideBigWin()
run(1)
win.boss.GetModelFileID = nil

-- 7. every machine has an effect that exists, and every mascot has a display ID
for _, m in ipairs(UIp.MACHINES) do
  local g = M.GAME[m.id]
  check(g and M.EFFECTS[g.fx] ~= nil, m.id .. ": has a bonus effect")
  check(g and g.mascot and #g.mascot.ids >= 1 and type(g.mascot.ids[1]) == "number", m.id .. ": has an NPC or creature")
end
for t, e in pairs(M.TIER_FX) do check(M.EFFECTS[e] ~= nil, t .. ": tier effect exists") end
check(#M.CheckList() >= 17 + 27, "the in-game check list names every model")
check(M.GAME.kettles.mascot ~= nil, "kettles: has an NPC too")

-- 8. a real big win plays through with the models and leaves nothing behind
UIp:SetGame("kettles")
local G = ns.Game("kettles")
local seedX = 99.0
local function lcg() seedX = (seedX * 16807.0) % 2147483647.0 return seedX / 2147483647.0 end
local res
for _ = 1, 200000 do
  local r = G.Spin(lcg)
  if (r.totalX or 0) >= 12 then res = r break end
end
check(res ~= nil, "found a big win to play")
if res then
  res.game = "kettles"
  calls = {}
  UIp:Play(res, 100, G.Payout(res.totalX, 100), 0)
  local t = 0
  while UIp.playing and t < 300 do run(0.25) t = t + 0.25 end
  check(not UIp.playing, "the big win played to the end")
  check(saw("me", "SetUnit", "player"), "your character came out for it")
  run(2)
  check(not win.me:IsShown() and not win.fx:IsShown(), "and went away after")
end

-- 9. the preview runs through and closes
UIp:SetGame("onyxia")
ns.Models.Preview(UIp)
check(UIp.bigWin:IsShown(), "preview opens the banner")
run(30)
check(not UIp.bigWin:IsShown() and not UIp.overlay:IsShown(), "preview ends closed")

print("WIN MODEL TESTS PASSED")
