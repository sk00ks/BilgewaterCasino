-- A paytable pinned beside the machine: stays open through spins, keeps up with the bet,
-- follows you to the next game, and goes back over the machine when unpinned.
-- node run.js test_paypin.lua
local T = dofile("harness.lua")
local check = T.check
local GOLD = 10000

local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
local ns, UI = p.ns, p.ns.UI
p.env.SlashCmdList.BILGEWATERCASINO("practice")
T.run(1)
ns.RequestDeposit(200 * GOLD)
T.run(6, true)

-- every machine's paytable has the PIN button and pins out
local games = { "kettles" }
for _, m in ipairs(UI.MACHINES) do games[#games + 1] = m.id end
local ok = 0
for _, id in ipairs(games) do
  UI:SetGame(id)
  UI:TogglePaytable()
  local pt = UI:ShownPaytable()
  if pt and pt.pinBtn then
    pt.pinBtn.scripts.OnClick(pt.pinBtn)
    if pt.pinnedOut and ns.db.payPinned and pt.pinBtn.text:GetText() == "UNPIN" then ok = ok + 1 else print("  !! " .. id .. " didn't pin") end
    pt.pinBtn.scripts.OnClick(pt.pinBtn)
    if pt.pinnedOut or ns.db.payPinned then print("  !! " .. id .. " didn't unpin") ok = ok - 1 end
    pt:Hide()
  else
    print("  !! " .. id .. ": no paytable or PIN")
  end
end
check(ok == #games, ("all %d paytables pin beside the machine and unpin (%d)"):format(#games, ok))

-- unpinned: a spin closes it (as before)
UI:SetGame("kettles")
UI:TogglePaytable()
UI.awaiting, UI.playing = false, false
UI:OnSpinClicked()
check(not UI.paytable:IsShown(), "unpinned, a spin closes the paytable")
T.run(30)

-- pinned: it stays open through a spin
UI:TogglePaytable()
UI.paytable.pinBtn.scripts.OnClick(UI.paytable.pinBtn)
UI.awaiting, UI.playing = false, false
UI:OnSpinClicked()
check(UI.paytable:IsShown() and UI.paytable.pinnedOut, "pinned, it stays open while the reels spin")
T.run(30)
check(UI.paytable:IsShown(), "and after the spin")

-- the bet changes: the amounts follow
local before = UI.paytable.forBet
UI:ChangeBet(1)
check(UI.paytable:IsShown() and UI.paytable.forBet == UI:CurrentBet() and UI.paytable.forBet ~= before,
  ("the pays follow the bet (%s -> %s)"):format(tostring(before), tostring(UI.paytable.forBet)))

-- it follows you to the next game, still pinned
UI:SetGame("heist")
local hp = UI.heist.paytable
check(not UI.paytable:IsShown() and hp:IsShown() and hp.pinnedOut, "switching to Golden Heist opens its paytable, pinned")
UI:SetGame("plinko")
check(not hp:IsShown() and UI.plinko.paytable:IsShown(), "and on to Plinko")
UI.plinko.paytable.pinBtn.scripts.OnClick(UI.plinko.paytable.pinBtn)
check(not ns.db.payPinned and not UI.plinko.paytable.pinnedOut and UI.plinko.paytable:IsShown(), "UNPIN puts it back over the machine")
UI.plinko.paytable:Hide()
UI:SetGame("kettles")
check(not UI.paytable:IsShown(), "unpinned, it no longer follows")
print("PAYTABLE PIN TESTS PASSED")
