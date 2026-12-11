@echo off
rem Double-click: opens the addon simulator in your browser. Needs Python 3 (python.org or "winget install Python.Python.3.13").
cd /d "%~dp0"
where py >nul 2>nul && (py -3 sim\serve.py --open %*) || (python sim\serve.py --open %*)
pause
