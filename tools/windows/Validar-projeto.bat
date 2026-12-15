@echo off
setlocal
pushd "%~dp0..\.."
if errorlevel 1 exit /b 1
where py >nul 2>nul
if errorlevel 1 goto python
py -3 tools\validate_local.py %*
goto result
:python
where python >nul 2>nul
if errorlevel 1 goto missing
python tools\validate_local.py %*
goto result
:missing
echo Python 3 nao encontrado. Instale Python 3 antes de validar.
set "RESULT=1"
goto finish
:result
set "RESULT=%ERRORLEVEL%"
:finish
popd
echo.
echo Codigo de saida: %RESULT%
pause
exit /b %RESULT%
