@echo off
cd /d "%~dp0"
start "" "%~dp0BattleKick.exe" --rendering-method gl_compatibility --log-file "%~dp0BattleKick.log"
