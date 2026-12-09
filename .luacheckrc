-- luacheck config for the addon (#6). Run from the repo root: luacheck BilgewaterCasino
-- Its job here is preflight check 7: no leaked globals. WoW API reads are not listed (113 is
-- ignored), so a typo in an API name is not caught; every global WRITE is.
std = "lua51"
exclude_files = { "BilgewaterCasino/Libs/*", "tools/node_modules/*" }
max_line_length = false
-- the only globals the addon may set (BilgewaterCasino/AGENTS.md)
globals = {
  "BilgewaterCasinoDB",
  "SLASH_BILGEWATERCASINO1", "SLASH_BILGEWATERCASINO2",
  "SlashCmdList", "StaticPopupDialogs",
}
ignore = {
  "113",                 -- reading a global: the WoW API
  "143",                 -- table.unpack/table.getn fallbacks (5.1 has only unpack)
  "211", "212", "213",   -- unused locals/arguments/loop vars: style, baseline on 2026-12-09
  "231", "241",          -- set but never read / mutated but never read
  "311", "331",          -- value assigned but unused
  "431", "432",          -- shadowing an upvalue / upvalue argument
  "542",                 -- empty if branch (used on purpose as "do nothing" cases)
}
