@echo off
setlocal
title Get the game engine
set "WIN=%~dp0engine\win"
set "EXE=%WIN%\Godot_v4.8-stable_win64.exe"
if exist "%EXE%" goto done
echo.
echo  Downloading Godot 4.8 from its official GitHub page (70 MB)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol='Tls12'; $z=Join-Path $env:WIN 'godot.zip'; New-Item -ItemType Directory -Force $env:WIN | Out-Null; Invoke-WebRequest -UseBasicParsing 'https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip' -OutFile $z; if ((Get-FileHash $z -Algorithm SHA512).Hash -ne '77434f7784af1cdec189904028a8ba1fe491c101d95eed480f9fe09d960eb33c06bd1115b03f5ad70a644315973b869296eb1cc9b8be45940b0acce4a0dd9b7a') { Remove-Item $z; throw 'The download does not match the official checksum. Try again.' }; Expand-Archive -Force $z $env:WIN; Remove-Item $z"
if exist "%EXE%" goto done
echo.
echo  That did not work. Check the internet connection and run this again.
pause
exit /b 1
:done
echo.
echo  Engine ready. Next: start SteamVR, then double-click game\Play.bat
pause
