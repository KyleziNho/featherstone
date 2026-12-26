@echo off
setlocal
title Featherstone Drive
set "HERE=%~dp0"
set "EXE=%~dp0..\engine\win\Godot_v4.8-stable_win64.exe"
set "LOG=%~dp0last-run.log"
set "MODE=vr"
if /i "%~1"=="flat" set "MODE=flat"
set "CAR="
if /i "%~1"=="--manual" set "CAR=--manual"
if /i "%~2"=="--manual" set "CAR=--manual"

if exist "%EXE%" goto have_exe
echo.
echo  The game engine is missing. It should be here:
echo  %EXE%
echo  Run 1-Get-engine.bat in the Featherstone folder first.
echo.
pause
exit /b 1

:have_exe
if "%MODE%"=="flat" goto prepare

:check_steamvr
tasklist /fi "imagename eq vrserver.exe" 2>nul | find /i "vrserver.exe" >nul
if not errorlevel 1 goto pick_runtime
echo.
echo  SteamVR is not running.
echo.
echo    S = start SteamVR now, then come back here
echo    R = I have started it, check again
echo    F = play on the flat screen instead
echo    Q = quit
echo.
choice /c SRFQ /n /m " Press S, R, F or Q: "
if errorlevel 4 exit /b 0
if errorlevel 3 goto go_flat
if errorlevel 2 goto check_steamvr
start "" steam://rungameid/250820
echo.
echo  Put the headset on and wait for the SteamVR room. Then press a key here.
pause >nul
goto check_steamvr

:go_flat
set "MODE=flat"
goto prepare

:pick_runtime
rem Use SteamVR for this game even if Windows is set to another OpenXR runtime.
set "STEAMDIR="
for /f "tokens=2,*" %%a in ('reg query "HKCU\Software\Valve\Steam" /v SteamPath 2^>nul ^| find "SteamPath"') do set "STEAMDIR=%%b"
if not defined STEAMDIR goto prepare
if not exist "%STEAMDIR%\steamapps\common\SteamVR\steamxr_win64.json" goto prepare
set "XR_RUNTIME_JSON=%STEAMDIR%\steamapps\common\SteamVR\steamxr_win64.json"
set "XR_RUNTIME_JSON=%XR_RUNTIME_JSON:/=\%"

:prepare
echo.
echo  Getting the game ready. The first time can take a minute or two.
"%EXE%" --headless --path "%HERE%." --import >nul 2>&1
rem Sound files of the spoken lines, made on this computer, so that speaking never stops the game. Safe to fail: it speaks anyway.
"%EXE%" --headless --xr-mode off --path "%HERE%." -s res://ui/voice_lines.gd >nul 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%ui\make-voice.ps1" >nul 2>&1
echo  Starting (%MODE%). Log: %LOG%
if "%MODE%"=="flat" goto run_flat
"%EXE%" --path "%HERE%." --log-file "%LOG%" -- %CAR%
goto ended

:run_flat
"%EXE%" --path "%HERE%." --log-file "%LOG%" -- --flat %CAR%

:ended
if not errorlevel 1 exit /b 0
echo.
echo  The game stopped with a problem. The details are in:
echo  %LOG%
echo.
pause
exit /b 1
