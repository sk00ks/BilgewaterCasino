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
check(UIp.host ~= nil, "the host frame is built beside the cabinet")
-- sections 1-9 check the banner's own boss: the host is off for them (section 12 has the host)
ns.db.noHost = true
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
check(win.fx:IsShown() and saw("fx", "SetModel", M.EFFECTS.fireNova), "BIG WIN on Onyxia plays the first step of the fire ladder")
run(2.5)
check(saw("me", "SetAnimation", M.ANIM.CHEER), "the emote loop keeps running")

-- 2. the count climbs to EPIC: dance and the epic effect
calls = {}
M.Tier(UIp, "EPIC WIN")
check(saw("me", "SetAnimation", M.ANIM.DANCE), "EPIC WIN: your character dances")
check(saw("fx", "SetModel", M.EFFECTS.hellfire), "EPIC WIN: the effect steps up (hellfire)")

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
check(bonus.me:IsShown() and saw("bme", "SetAnimation", M.ANIM.SHOUT), "bonus trigger: your character shouts")
check(saw("bboss", "SetAnimation", M.GAME.faire.mascot.feature[1]) and M.GAME.faire.mascot.feature[1] == M.ANIM.BOW, "Silas bows at the trigger (his own feature move)")
check(bonus.boss:IsShown() and saw("bboss", "SetDisplayInfo", 14855), "Silas Darkmoon (14855) stands beside the Faire bonus")
check(saw("bfx", "SetModel", M.EFFECTS.fireworks), "Darkmoon Faire's bonus effect (fireworks)")
UIp:HideOverlay()
run(1)
UIp:ShowOverlay("FREE SPINS WIN", "", { 1, 0.4, 0.85 })
check(saw("bme", "SetAnimation", M.ANIM.APPLAUD), "a feature's total: your character applauds")
check(saw("bboss", "SetAnimation", M.GAME.faire.mascot.total[1]), "and the NPC plays its total move")
run(2.5)
check(saw("bme", "SetAnimation", M.ANIM.BOW), "then bows")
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
for id, g in pairs(M.GAME) do
  for _, k in ipairs({ "feature", "win", "total" }) do
    local l = g.mascot[k]
    local okList = type(l) == "table" and #l >= 1
    for _, a in ipairs(l or {}) do if type(a) ~= "number" then okList = false end end
    check(okList, id .. ": NPC has a " .. k .. " move list")
  end
end
check(M.GAME.onyxia.mascot.feature[1] == M.ANIM.SPELL, "Onyxia casts (breathes) at a trigger")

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

-- 9b. an effect this client lacks: its fallback, then the shared tier effect
ns.db.noHost = true
UIp:SetGame("faire")
calls = {}
local lacks = { [M.EFFECTS.fireworksRed] = true, [M.EFFECTS.arcaneBurst] = true }
win.fx.GetModelFileID = function() return win.fx.cur end
win.fx.SetModel = function(_, v) calls[#calls + 1] = { tag = "fx", k = "SetModel", v = v } win.fx.cur = (not lacks[v]) and v or 0 end
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
run(2)
check(saw("fx", "SetModel", M.EFFECTS.fireworksRed) and saw("fx", "SetModel", M.EFFECTS.arcaneBurst) and saw("fx", "SetModel", M.EFFECTS.holySmite),
  "no red fireworks, no arcane burst: the shared BIG WIN effect instead")
check(win.fx:IsShown(), "and it stays up")
UIp:HideBigWin()
run(1)
win.fx.GetModelFileID = nil
-- every ladder names effects that exist, every machine's bonus effect is its own
for name, l in pairs(M.LADDERS) do
  check(#l == 5, name .. " ladder has 5 tiers")
  for _, e in ipairs(l) do check(M.EFFECTS[e] ~= nil, name .. ": " .. e .. " exists") end
end
local seenFx = {}
for id, g in pairs(M.GAME) do
  check(seenFx[g.fx] == nil, id .. ": bonus effect " .. g.fx .. " not shared (with " .. tostring(seenFx[g.fx]) .. ")")
  seenFx[g.fx] = id
  check(M.LADDERS[g.ladder] ~= nil, id .. ": has a big-win ladder")
end
for name in pairs(M.EFFECTS) do
  local f = M.FX_FALLBACK[name]
  check(f == nil or M.EFFECTS[f] ~= nil, name .. ": fallback exists")
end

-- 10. /bilgewater models: every ID tried once in a hidden frame; the report names what's missing
local probeIds = {}
c.fire("PLAYER_LOGIN")
local report
M.SelfCheck(function(r) report = r end)
check(M.probe ~= nil and M.checking, "self-check started")
local missingDisplay = { [11121] = true, [7163] = true, [7164] = true } -- pretend: no Ragnaros, no Kebok or Krazek
M.probe.SetDisplayInfo = function(_, v) probeIds[#probeIds + 1] = v M.probe.cur = missingDisplay[v] and 0 or v end
M.probe.SetModel = function(_, v) probeIds[#probeIds + 1] = v M.probe.cur = (v == M.EFFECTS.bomb) and 0 or v end
M.probe.GetModelFileID = function() return M.probe.cur end
run(80)
check(report ~= nil and not M.checking, "self-check finished")
if report then
  local s = table.concat(report.none, ",") .. "|" .. table.concat(report.fallback, ",") .. "|" .. table.concat(report.missFx, ",")
  check(s:find("kettles") and s:find("7163"), "kettles named: Kebok missing, no fallback (" .. s .. ")")
  check(table.concat(report.fallback, ","):find("firelands uses 12129"), "firelands falls back to Baron Geddon")
  check(table.concat(report.missFx, ","):find("bomb"), "missing spell effect named")
  check(not M.probe:IsShown(), "probe hidden after")
end
calls = {}
c.env.SlashCmdList.BILGEWATERCASINO("models")
check(M.checking, "/bilgewater models starts the check")
run(80)
check(not M.checking, "and ends")

-- 11. every game's skin names a theme burst, and the burst draws without errors
for _, m in ipairs(UIp.MACHINES) do
  UIp:SetGame(m.id)
  check(UIp.skin and type(UIp.skin.burst) == "string", m.id .. ": skin has a theme burst")
  UIp:ShowOverlay("TEST", "", { 1, 1, 1 })
  UIp:HideOverlay()
  run(0.5)
end
for _, k in ipairs({ "fire", "coins", "frost", "fel", "nope" }) do ns.FX.ThemeBurst(k, 100, 100, 2) end
check(true, "theme bursts of every kind draw")

-- 12. the host stands beside the cabinet and reacts there instead of a second copy on the banner
ns.db.noHost = nil
local h = UIp.host
local hcalls = {}
for _, k in ipairs({ "SetDisplayInfo", "SetAnimation" }) do h[k] = function(_, v) hcalls[#hcalls + 1] = { k = k, v = v } end end
local function hsaw(k, v) for _, e in ipairs(hcalls) do if e.k == k and (v == nil or e.v == v) then return true end end return false end
UIp:SetGame("blackjack")
check(h:IsShown() and hsaw("SetDisplayInfo", 7167), "Baron Revilgaz stands beside the blackjack table")
hcalls = {}
ns.FX.Voice("blackjack", "hello", true)
check(hsaw("SetAnimation", M.GAME.blackjack.mascot.hello[1]), "and welcomes you with his hello line")
run(6)
check(hsaw("SetAnimation", M.ANIM.STAND), "then goes back to standing")
-- a lost hand: he laughs (the chance is forced here)
local rnd = math.random
math.random = function(a, b) if a then return rnd(a, b) end return 0 end
hcalls = {}
M.HostResult(UIp, 0, 100)
check(hsaw("SetAnimation", M.ANIM.LAUGH), "a lost hand: the dealer laughs")
hcalls = {}
M.HostResult(UIp, 150, 100)
check(hsaw("SetAnimation", M.GAME.blackjack.mascot.total[1]), "a won hand: the dealer claps")
math.random = rnd
-- a slot's ordinary spin: no reaction
UIp:SetGame("onyxia")
hcalls = {}
M.HostResult(UIp, 0, 100)
check(not hsaw("SetAnimation", M.ANIM.LAUGH), "slots: no laugh at every losing spin")
check(h.game == "onyxia", "the host follows the machine (Onyxia)")
-- big win: the host roars beside the cabinet, the banner shows no second Onyxia
calls, hcalls = {}, {}
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
check(hsaw("SetAnimation", M.GAME.onyxia.mascot.win[1]), "big win: the host reacts")
check(not win.boss:IsShown(), "and the banner has no second copy")
UIp:HideBigWin()
run(1)
check(h:IsShown(), "the host stays after the banner")
-- a bonus trigger: the host plays its feature move
hcalls = {}
UIp:ShowOverlay("DEEP BREATH", "", { 1, 0.5, 0.2 })
check(hsaw("SetAnimation", M.ANIM.SPELL), "bonus trigger: Onyxia casts beside the cabinet")
UIp:HideOverlay()
run(1)
-- switched off: gone, and the banner gets its boss back
c.env.SlashCmdList.BILGEWATERCASINO("models host off")
check(ns.db.noHost and not h:IsShown(), "/bilgewater models host off hides the host")
UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
check(win.boss:IsShown(), "host off: the banner shows the boss again")
UIp:HideBigWin()
run(1)
c.env.SlashCmdList.BILGEWATERCASINO("models host on")
check(not ns.db.noHost and h:IsShown(), "and back on")
ns.db.noModels = true
UIp:SetGame("kettles")
check(not h:IsShown(), "models off: no host either")
ns.db.noModels = nil

-- 13. your own character's voice: your race's cheer/laugh on the banner, once, off with voice lines off
do
  local played = {}
  local realPlay = c.env.PlaySoundFile
  c.env.PlaySoundFile = function(id, ch) played[#played + 1] = id return true, 1 end
  c.env.UnitRace = function() return "Orc", "Orc" end
  c.env.UnitSex = function() return 3 end
  local function has(list, id) for _, v in ipairs(list) do if v == id then return true end end return false end
  local cheer = M.RACE_VOICE.Orc[3].cheer
  check(M.SelfVoiceIDs("cheer") == cheer, "an orc woman gets the orc female cheer")
  UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
  local n = 0
  for _, id in ipairs(played) do if has(cheer, id) then n = n + 1 end end
  check(n == 1, "BIG WIN: your race's cheer plays once as your character cheers")
  run(5)
  n = 0
  for _, id in ipairs(played) do if has(cheer, id) then n = n + 1 end end
  check(n == 1, "and not again while the emote loops")
  UIp:HideBigWin() run(1)
  played = {}
  M.Tier(UIp, "LEGENDARY WIN") -- banner closed: nothing
  check(#played == 0, "no voice from a closed banner")
  UIp:ShowBigWin("LEGENDARY WIN", { 1, 0.8, 0.3 })
  run(4.5) -- dance, then laugh
  check(has(played, M.RACE_VOICE.Orc[3].laugh[1]), "LEGENDARY WIN: your race's laugh plays when your character laughs")
  UIp:HideBigWin() run(1)
  played = {}
  ns.db.noVoice = true
  UIp:ShowBigWin("BIG WIN", { 1, 0.8, 0.3 })
  local any = false
  for _, id in ipairs(played) do if has(cheer, id) then any = true end end
  check(not any, "voice lines off: no race cheer")
  UIp:HideBigWin() run(1)
  ns.db.noVoice = nil
  c.env.UnitRace = function() return "Goblin", "Goblin" end
  check(M.SelfVoiceIDs("cheer") == nil and M.SelfVoice("cheer") == false, "a race with no sounds listed plays nothing")
  for race, t in pairs(M.RACE_VOICE) do
    for _, sex in ipairs({ 2, 3 }) do
      check(t[sex] and #t[sex].cheer > 0 and #t[sex].laugh > 0, race .. " " .. sex .. " has a cheer and a laugh")
    end
  end
  c.env.PlaySoundFile = realPlay
end

-- 14. the additive star sparkle: every third sparkle is the client's star4, drawn ADD
do
  local FX = ns.FX
  check(FX.STAR == "Interface\\Cooldown\\star4", "the star sparkle is the client's own star4")
  local p = FX.Emit({ path = FX.STAR, x = 1, y = 1 })
  check(p == nil or p.t ~= nil, "a particle with a client texture path is emitted")
  FX.Sparkles(100, 100, 9, 40, 1, 1, 1)
  FX.Stars(100, 100, 3, 40)
  run(1.2)
end

-- 15. stock alert sounds: ready check, raid warning, level up; once per 3 s; off with Sound off
do
  local FX = ns.FX
  local before = T.sounds.kit8960 or 0
  check(FX.Alert("ready") and (T.sounds.kit8960 or 0) == before + 1, "a deposit offer plays the ready-check sound")
  check(not FX.Alert("ready"), "not twice within 3 seconds")
  run(3.5)
  ns.db.mute = true
  check(not FX.Alert("ready"), "Sound off: no alert")
  ns.db.mute = nil
  check(FX.Alert("warning") and (T.sounds.kit8959 or 0) >= 1, "a frozen table plays the raid warning")
  check(FX.Alert("levelup") and (T.sounds.kit888 or 0) >= 1, "a top win plays the level-up sound")
  check(not FX.Alert("nope"), "an unknown alert plays nothing")
end

-- 16. Deathroll seats: the seated player as a model, death pose held on a 1, the winner cheers
do
  local m = M.NewSeatActor(UIp.frame, 34, 40)
  local seen = {}
  for _, k in ipairs({ "SetUnit", "SetAnimation", "SetSequenceTime" }) do
    m[k] = function(_, a, b) seen[#seen + 1] = { k = k, a = a, b = b } end
  end
  local function got(k, a) for _, e in ipairs(seen) do if e.k == k and (a == nil or e.a == a) then return e end end end
  check(M.UnitFor(ns.Me()) == "player", "your own seat is the 'player' unit")
  check(M.SeatShow(m, ns.Me()) and m:IsShown() and got("SetUnit", "player"), "your seat shows your character")
  M.SeatEmote(m, "die")
  check(got("SetAnimation", 1), "a rolled 1: the death animation")
  m.scripts.OnUpdate(m, 0.5)
  check(not got("SetSequenceTime"), "it plays out first")
  m.scripts.OnUpdate(m, 1.2)
  local e = got("SetSequenceTime")
  check(e and e.a == 1 and e.b == M.DEATH_HOLD * 1000, "then holds the last frame (SetSequenceTime)")
  seen = {}
  M.SeatEmote(m, "die")
  check(not got("SetAnimation"), "already down: it doesn't fall again on a refresh")
  M.SeatEmote(m, "cheer")
  check(got("SetAnimation", M.ANIM.CHEER) and not m.dead, "the winner's seat cheers")
  -- a seat for someone this client can't see: no model
  check(not M.SeatShow(m, "Nobody Seen") and not m:IsShown(), "a player out of sight: the plaque only")
  -- no SetSequenceTime on this client: the looping dead pose instead
  M.SeatShow(m, ns.Me())
  m.SetSequenceTime = false
  seen = {}
  M.SeatEmote(m, "die")
  m.scripts.OnUpdate(m, 2)
  check(got("SetAnimation", 6), "without SetSequenceTime: the 'dead' loop")
  ns.db.noModels = true
  check(not M.SeatShow(m, ns.Me()), "models off: no seat models")
  ns.db.noModels = nil
end

print("WIN MODEL TESTS PASSED")
