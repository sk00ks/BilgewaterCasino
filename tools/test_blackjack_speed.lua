-- Times practice blackjack hands through the UI: spin click -> cards dealt -> buttons live.
-- node run.js test_blackjack_speed.lua   (every deal must land within a second)
local T = dofile("harness.lua")
local GOLD = 10000
local p = T.newClient("Nib", 1000 * GOLD)
p.fire("PLAYER_LOGIN")
p.env.SlashCmdList.BILGEWATERCASINO("practice")
T.run(1)
p.ns.RequestDeposit(500 * GOLD)
T.run(6, true)
local UIp = p.ns.UI
UIp:SetGame("blackjack")
local dealtAt
p.ns.On("DEALT", function() dealtAt = dealtAt or T.now end)
local slow, late = 0, 0
for hand = 1, 60 do
  local t0 = T.now
  dealtAt = nil
  UIp:OnSpinClicked()
  local ready
  for _ = 1, 600 do
    T.run(0.05)
    local ps = p.session()
    local pd = ps and ps.pending
    if pd and pd.table and UIp.blackjack.btn.S:IsEnabled() then ready = T.now break end
    if not UIp.playing and not UIp.awaiting and not (pd and pd.table) and T.now - t0 > 1 then break end
  end
  local ps = p.session()
  local line = ("hand %2d  deal %.2fs  buttons %s"):format(hand, (dealtAt or T.now) - t0, ready and ("%.2fs"):format(ready - t0) or "never")
  if not ready or ready - t0 > 2.2 then slow = slow + 1 line = line .. "  <-- SLOW" end
  if not dealtAt or dealtAt - t0 > 1 then late = late + 1 end
  print(line)
  -- stand on everything, then wait out the result
  for _ = 1, 10 do
    ps = p.session()
    if ps.pending and ps.pending.table and ps.pending.table.at and not ps.pending.acting then UIp:BlackjackAct("S") end
    T.run(0.3)
  end
  local te = T.now
  for _ = 1, 400 do if not UIp.playing then break end T.run(0.05) end
  print(("         result shown, next spin possible after %.2fs"):format(T.now - te))
end
print("hands with no decision or slow buttons: " .. slow)
assert(late == 0, late .. " hands were dealt late")
print("BLACKJACK SPEED TEST PASSED")
