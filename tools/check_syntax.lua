-- Lua syntax check for every .lua file the .toc loads (issue #2: the list comes from the
-- .toc itself, so it can't lag behind). Prints "ok  <file>" or "BAD <error>" per file.
-- node run.js check_syntax.lua | grep -v "^ok "
-- (fengari is Lua 5.3, so this can't catch 5.2+ syntax; AGENTS.md keeps the addon to 5.1)
local dir = "../BilgewaterCasino/"
local toc = assert(HARNESS_READ(dir .. "BilgewaterCasino.toc"), "can't read the .toc")
local files = {}
for line in (toc .. "\n"):gmatch("([^\n]*)\n") do
  line = line:gsub("\r$", ""):match("^%s*(.-)%s*$")
  if line ~= "" and not line:find("^#") and line:lower():find("%.lua$") then files[#files + 1] = (line:gsub("\\", "/")) end
end
if #files == 0 then print("BAD no .lua files listed in the .toc") end
for _, f in ipairs(files) do
  local fn, err = loadfile(dir .. f)
  print(fn and ("ok  " .. f) or ("BAD " .. err))
end
