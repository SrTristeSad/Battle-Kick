@echo off
cd /d "%~dp0"
where python >nul 2>&1
if errorlevel 1 (
  echo Python 3 nao encontrado. Instale manualmente o APK ou configure Python e ADB.
  pause
  exit /b 1
)
python "%~dp0android_test.py" --apk "%~dp0BattleKick.apk" %*
if errorlevel 1 pause
