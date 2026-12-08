-- Debt board: a forged claim under a passed-on key must not hide the player's real one
-- (issue: forged high-numbered claims). Someone answers our key request for a player
-- with a key of their own, and sends a claim "from" that player with a huge ledger entry
-- number. When the player's real key and real claim arrive, the real claim must win.
-- node run.js test_netforge.lua
local T = dofile("harness.lua")
local check, run = T.check, T.run
local function pump() T.pump() T.run(0.5, true) end
local GOLD = 10000

local house = T.newClient("Hobart", 3000 * GOLD)
local a = T.newClient("Sassy", 500 * GOLD)
local mal = T.newClient("Mallow", 10 * GOLD)
a.house().open, mal.house().open = false, false
house.house().autoSeat = true
for _, x in ipairs(T.list) do x.fire("PLAYER_LOGIN") end
run(10)
for _, x in ipairs(T.list) do for _, y in ipairs(T.list) do if x ~= y then x.ns.Net.AddPeer(y.name, "test") end end end
local HOST, ME = house.name, a.name
house.ns.SetHouseOpen(true)
run(10)

-- Sassy deposits 100g and asks for 40g back: a real, signed claim against Hobart
a.env.SlashCmdList.BILGEWATERCASINO("play Hobart")
pump()
T.trade(a, house)
a.ns.RequestDeposit(100 * GOLD)
pump()
T.completeTrade()
pump()
a.ns.RequestCashout("trade", 40 * GOLD)
pump() run(10)

-- a newcomer who has never seen Sassy's key
local obs = T.newClient("Ozzie", 10 * GOLD)
obs.house().open = false
obs.fire("PLAYER_LOGIN")
run(5)
local OBS = obs.name
check(not obs.ns.Fair.PinnedKey(ME), "Ozzie holds no key for Sassy yet")

print("1. Mallow sends Ozzie a claim 'from Sassy', signed with Mallow's own key")
local MF = mal.ns.Fair
local mpk = select(2, MF.MyKey())
local now = obs.ns.Board.Now()
local LC = 99999999
local stSig = MF.SignHex(MF.Statement(HOST, ME, LC, "ffff", 0))
local body = table.concat({ ("%.0f"):format(LC), "ffff", "0", stSig, mpk, "0", "0", "0", "0", "" }, "~")
local seq, exp = now + 3000, now + 3000 + 20 * 86400
local recText = table.concat({ "BILGEWATER-NET", ME, "owed:" .. HOST, ("%.0f"):format(seq), ("%.0f"):format(exp), body }, "|")
local sig = MF.SignHex(recText)
local nr = table.concat({ "NR", "1", ME, "owed:" .. HOST, ("%.0f"):format(seq), ("%.0f"):format(exp), body, sig }, "|")
local function whisper(to, text, from) to.fire("CHAT_MSG_ADDON", "BWCASINO", text, "WHISPER", from) end
-- (sent in pieces: a record this long doesn't fit one whisper)
local id = "beef"
local n = math.ceil(#nr / 220)
for i = 1, n do whisper(obs, ("NX|%s|%d|%d|%s"):format(id, i, n, nr:sub((i - 1) * 220 + 1, i * 220)), mal.name) end
-- Ozzie asked Mallow for Sassy's key (Mallow passed the record on): Mallow answers with its own
whisper(obs, "NK|" .. ME .. "|" .. mpk, mal.name)
local cid = ME .. "/" .. HOST
local forged = obs.db().board.claims[cid]
check(forged and forged.lc == LC, "the forged claim is on Ozzie's board for now (lc " .. tostring(forged and forged.lc) .. ")")
run(10) -- Sassy's own answer to Ozzie's key request arrives
local pk, direct = obs.ns.Fair.PinnedKey(ME)
check(direct and pk == select(2, a.ns.Fair.MyKey()), "Ozzie now holds Sassy's real key, first-hand")

print("2. Sassy publishes her real claim: Ozzie must keep it, not the forgery")
obs.ns.Net.AddPeer(ME, "test")
a.ns.Net.AddPeer(OBS, "test")
local c = a.db().myClaims[HOST]
c.pubAt = 0
a.ns.Board.CheckMyClaims()
run(10)
local oc = obs.db().board.claims[cid]
local st, owed = obs.ns.Board.Status(oc)
print("    Ozzie's board: lc " .. tostring(oc and oc.lc) .. ", " .. tostring(st) .. ", owed " .. tostring(owed))
check(oc and oc.lc ~= LC, "the forged entry number no longer blocks the real claim")
check(owed == 40 * GOLD, "Ozzie sees the real 40g asked")
print("3. broken pieces of a long message are ignored, not a Lua error")
do
  local ok, err = pcall(function()
    whisper(obs, "NX|ab|0|2|hello", mal.name)
    whisper(obs, "NX|ab|1|2|world", mal.name)
    whisper(obs, "NX|cd|1|0|x", mal.name)
    whisper(obs, "NX|ef|1|9|x", mal.name)
  end)
  check(ok, "piece 0, n = 0 and n = 9 are dropped quietly (" .. tostring(err) .. ")")
end
print("PASSED test_netforge")
