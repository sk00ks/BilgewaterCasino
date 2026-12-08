@echo off
rem Links the shared Matt Pocock skills into .claude\skills as directory junctions.
rem Run from the repo root on the owner's PC:  tools\link-skills.cmd
rem Optional: tools\link-skills.cmd "X:\other\skills\folder"
rem Junctions only work on this PC, so .claude\skills is git-ignored (see .claude\AGENTS.md).
setlocal enabledelayedexpansion
set "SRC=D:\Web Design\.agents\skills"
if not "%~1"=="" set "SRC=%~1"
if not exist "%SRC%\" (
  echo Shared skills folder not found: %SRC%
  exit /b 1
)
if not exist ".claude\skills\" mkdir ".claude\skills"

rem Keep this list in step with docs\agents\skill-routing.md
set SKILLS=ask-matt setup-matt-pocock-skills triage grill-me grilling grill-with-docs to-spec to-tickets to-questionnaire implement tdd diagnosing-bugs code-review resolving-merge-conflicts git-guardrails-claude-code prototype research domain-modeling codebase-design improve-codebase-architecture handoff retro wait-what writing-for-agents

set /a made=0, kept=0, missing=0
for %%S in (%SKILLS%) do (
  if exist ".claude\skills\%%S\" (
    set /a kept+=1
  ) else if exist "%SRC%\%%S\" (
    mklink /J ".claude\skills\%%S" "%SRC%\%%S" >nul && set /a made+=1
  ) else (
    echo MISSING in shared folder: %%S
    set /a missing+=1
  )
)
echo Linked !made!, already there !kept!, missing !missing!.
endlocal
