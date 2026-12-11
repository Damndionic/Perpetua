@echo off
rem Runs the offline tests. Needs Lua 5.4 or newer as "lua" ("winget install DEVCOM.Lua").
cd /d "%~dp0"
lua harness\run.lua > tests.log 2>&1
if errorlevel 1 type tests.log
findstr /b /c:"FAIL" /c:"ALL PASS" tests.log
lua harness\chat.lua
lua harness\realm.lua
pause
