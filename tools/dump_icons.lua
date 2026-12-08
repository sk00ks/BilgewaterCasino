-- Prints every game's symbols with their icon choices, one tab-separated line each:
-- game <TAB> table <TAB> key <TAB> name <TAB> icon1|icon2|...   node run.js dump_icons.lua
local T = dofile("harness.lua")
local c = T.newClient("Iconcheck", 0)
local ns = c.ns
local function base(p) return (p:gsub("^.*\\", "")) end
local function out(game, tbl, key, name, list)
  local names = {}
  for i = 1, #list do names[i] = base(list[i]) end
  print(table.concat({ game, tbl, tostring(key), name or "?", table.concat(names, "|") }, "\t"))
end
local function each(game, tname, t)
  if type(t) ~= "table" then return end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do
    local s = t[k]
    if type(s) == "table" then
      local list = s.icons or (s.icon and { s.icon })
      if list then out(game, tname, k, s.name, list) end
    end
  end
end
for _, id in ipairs(ns.GAME_ORDER) do
  local G = ns.GAMES[id].engine
  each(id, "Symbols", G.Symbols)
  each(id, "BonusSyms", G.BonusSyms)
  each(id, "JudgeSyms", G.JudgeSyms)
  if G.GOLD_GEM then out(id, "GOLD_GEM", "gold", "Gold gem", G.GOLD_GEM) end
end
