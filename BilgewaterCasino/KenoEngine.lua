-- Tinker Town Keno: game math.
--
-- Video keno's rules. 80 numbers; mark 1 to 10 of them ("spots"), then 20 balls are
-- drawn. The pay depends on how many spots you mark and how many of them are drawn
-- ("catches"). The marks are picked before the draw (part of the commitment).
-- Every pay table returns about 96% (exact, hypergeometric: tools/sim_keno.lua).
--
-- Spin() is deterministic: same rng stream, same result on both clients.
local ADDON, ns = ...
local floor = math.floor

local G = {}
ns.KenoEngine = G
G.ID = "keno"
G.NAME = "Tinker Town Keno"
ns.RegisterGame(G, {
  name = "Tinker Town Keno", by = "Mekkatorque's",
  icon = { "Interface\\Icons\\INV_Gizmo_01", "Interface\\Icons\\Trade_Engineering", "Interface\\Icons\\INV_Misc_Gear_01" },
  blurb = "Video keno, gnome-built. Mark 1 to 10 numbers out of 80 and the machine draws 20. Catch them all on a 10-spot for 5,000x.",
  tagline = "Mark up to 10 of 80 numbers. 20 balls drop. Catch them for up to 5,000x.",
  tags = { "table", "keno", "numbers", "lottery", "draw", "gnome", "gnomeregan", "tinker town", "classic" },
  rtp = "~96%", volatility = "Your pick", maxWin = 5000, color = { 0.4, 0.8, 1 }, modes = true, table = true,
})
G.MAX_WIN_X = 5000
G.NUMBERS = 80
G.DRAWN = 20
G.MAX_SPOTS = 10

-- PAYS[spots][catches] = total return, x the bet
G.PAYS = {
  [1] = { [1] = 3.8 },
  [2] = { [2] = 16 },
  [3] = { [2] = 2, [3] = 49 },
  [4] = { [2] = 1, [3] = 6, [4] = 160 },
  [5] = { [3] = 3, [4] = 15, [5] = 820 },
  [6] = { [3] = 1, [4] = 9, [5] = 110, [6] = 1800 },
  [7] = { [3] = 1, [4] = 3, [5] = 25, [6] = 400, [7] = 5000 },
  [8] = { [4] = 2, [5] = 15, [6] = 110, [7] = 1500, [8] = 5000 },
  [9] = { [4] = 1, [5] = 5, [6] = 45, [7] = 500, [8] = 4000, [9] = 5000 },
  [10] = { [5] = 4, [6] = 24, [7] = 150, [8] = 1500, [9] = 5000, [10] = 5000 },
}
G.DEFAULT = "3.17.22.41.58.66"

-- Marks travel as "n.n.n" (sorted, 1-80, 1 to 10 of them, no repeats).
function G.ParseMarks(opt)
  local seen, list = {}, {}
  for d in tostring(opt or ""):gmatch("%d+") do
    local n = tonumber(d)
    if n and n >= 1 and n <= G.NUMBERS and not seen[n] and #list < G.MAX_SPOTS then
      seen[n] = true
      list[#list + 1] = n
    end
  end
  table.sort(list)
  return list
end
function G.CleanMode(opt)
  local list = G.ParseMarks(opt)
  if #list == 0 then list = G.ParseMarks(G.DEFAULT) end
  return table.concat(list, ".")
end
function G.BuyCost() return 1 end

function G.NewLevels() return {} end

function G.Spin(rng, _, _, opt)
  local marks = G.ParseMarks(G.CleanMode(opt))
  -- draw 20 of 80 without replacement (partial Fisher-Yates, in draw order)
  local pool = {}
  for i = 1, G.NUMBERS do pool[i] = i end
  local drawn = {}
  for i = 1, G.DRAWN do
    local j = i + floor(rng() * (G.NUMBERS - i + 1))
    pool[i], pool[j] = pool[j], pool[i]
    drawn[i] = pool[i]
  end
  local isDrawn = {}
  for _, n in ipairs(drawn) do isDrawn[n] = true end
  local hits = 0
  for _, m in ipairs(marks) do if isDrawn[m] then hits = hits + 1 end end
  local x = G.PAYS[#marks][hits] or 0
  local steps = {
    { type = "draw", marks = marks, drawn = drawn, hits = hits, spots = #marks, win = x },
    { type = "done", total = x, capped = false },
  }
  return { steps = steps, totalX = x, capped = false, levels = {} }
end

function G.Payout(totalX, bet)
  return floor(totalX * bet + 1e-9)
end
