-- House panel seats (Lobby.lua, cosmetic): round portraits, class-coloured names,
-- status ticks and the live bar per seat (spins and the house's net).
-- Harness only.  node run.js test_seats.lua
local T = dofile("harness.lua")
local check = T.check

local host = T.newClient("Grizzle", 1000 * 10000)
host.fire("PLAYER_LOGIN")
local ns, env = host.ns, host.env
local H = host.house()
H.accounts["Nix Sparkfuse"] = { name = "Nix Sparkfuse", balance = 5000, nonce = 1, levels = {}, seated = true, spins = 40, wagered = 4000, won = 3000 }
H.accounts["Brixi Coilspring"] = { name = "Brixi Coilspring", balance = 100, nonce = 1, levels = {}, seated = true, pending = { game = "kettles", bet = 100 }, spins = 10, wagered = 1000, won = 1500 }
H.accounts["Old Timer"] = { name = "Old Timer", balance = 0, nonce = 1, levels = {}, spins = 0, wagered = 0, won = 0 }
H.accounts["Grim Ledger"] = { name = "Grim Ledger", balance = 900, nonce = 1, levels = {}, seated = true, spins = 5, wagered = 500, won = 400, dispute = { player = 1, house = 2 } }

-- the client can see Nix (targeted): a real portrait and a class
local portraits = {}
env.UnitExists = function(u) return u == "target" end
env.UnitName = function(u) if u == "target" then return "Nix Sparkfuse" end return "Grizzle" end
env.UnitClass = function(u) if u == "target" then return "Mage", "MAGE" end return "Rogue", "ROGUE" end
env.SetPortraitTexture = function(tex, u) portraits[#portraits + 1] = u end
env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" } }
env.CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.5, 0, 0.25 } }

local L = ns.Lobby
L:Show("house", true)
-- record what each row's textures are told
for _, r in ipairs(L.acctRows) do
  for _, k in ipairs({ "portrait", "tick", "bar" }) do
    local t = r[k]
    t.SetTexture = function(self, v) self.tex = v end
    t.SetVertexColor = function(self, cr, cg, cb) self.col = { cr, cg, cb } end
    t.SetWidth = function(self, w) self.w = w end
    t.SetDesaturated = function(self, v) self.grey = v end
  end
end
L:RefreshHouse()
local rows = {}
for _, r in ipairs(L.acctRows) do if r:IsShown() and r.acct then rows[r.acct] = r end end

local nix, brixi, old, grim = rows["Nix Sparkfuse"], rows["Brixi Coilspring"], rows["Old Timer"], rows["Grim Ledger"]
check(nix and brixi and old and grim, "every account has a row")
check(portraits[#portraits] == "target", "a player the client can see gets their real portrait")
check(nix.cells[1]:GetText():find("|cff3fc7eb", 1, true), "their name is in their class colour (mage blue)")
check(brixi.cells[1]:GetText():find("|cffffffff", 1, true), "an unknown class stays white")
check(brixi.portrait.tex and brixi.portrait.tex:find("TempPortrait"), "an unseen player gets a blank round portrait")
check(nix.tick.tex == L.TICK.ready and nix.tick:IsShown(), "seated: a green tick")
check(brixi.tick.tex == L.TICK.waiting, "mid-spin: the waiting tick")
check(grim.tick.tex == L.TICK.frozen, "frozen books: the red cross")
check(not old.tick:IsShown() and old.portrait.grey, "away: no tick and a grey portrait")
check(nix.bar:IsShown() and brixi.bar:IsShown() and not old.bar:IsShown(), "seats with spins have a live bar, the one without doesn't")
check(nix.bar.w > brixi.bar.w, "the busier seat's bar is longer")
check(nix.bar.col[2] > nix.bar.col[1] and brixi.bar.col[1] > brixi.bar.col[2], "green when the house is up with a seat, red when down")

-- once seen, the class sticks for the session (class circle) after they leave the target
env.UnitExists = function() return false end
L:RefreshHouse()
check(nix.portrait.tex and nix.portrait.tex:find("UI%-Classes%-Circles"), "out of sight: their class circle")
check(nix.cells[1]:GetText():find("|cff3fc7eb", 1, true), "and still the class colour")

-- the bars follow play
H.accounts["Brixi Coilspring"].spins, H.accounts["Brixi Coilspring"].won = 80, 100
L:RefreshHouse()
check(brixi.bar.w > nix.bar.w and brixi.bar.col[2] > brixi.bar.col[1], "more spins and the house now up: longer and green")

print("SEAT TESTS PASSED")
