local ns = { RegisterGame = function() end }
assert(loadfile("../GallywixEmporium/AnubisEngine.lua"))("GallywixEmporium", ns)
local G = ns.AnubisEngine
G.Tune.w = { 0.6, 0.6, 0.8, 0.8, 1, 22, 24, 25, 26, 28 }
G.Tune.red, G.Tune.blue, G.Tune.scat, G.Tune.refillRed, G.Tune.refillBlue = 0.6, 0.7, 0, 0.02, 0.02
local x = 99
local function rng() x = (x * 16807.0) % 2147483647.0 return x / 2147483647.0 end
for n = 1, 200000 do
  local res = G.Spin(rng, nil, nil, "base")
  if res.totalX >= 2000 then
    local k = 0
    for _, st in ipairs(res.steps) do
      if st.type == "cascade" then
        k = k + 1
        if k <= 6 or k % 10 == 0 then
          local ws = {}
          for _, w in ipairs(st.wins) do ws[#ws + 1] = ("s%d n%d orbs%d m%d x%.1f"):format(w.sym, w.n, #w.orbs, w.mult, w.x) end
          print(k, table.concat(ws, " | "))
        end
      end
    end
    print("spin", n, "cascades", k, "total", res.totalX)
    -- show the grid at the 6th cascade
    break
  end
end
