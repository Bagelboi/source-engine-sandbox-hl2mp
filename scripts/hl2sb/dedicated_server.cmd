@echo off
rem A sandbox server without a game window. Type commands in its window, "quit"
rem ends it. Extra options can be added after the file name, for example
rem   dedicated_server.cmd +map sb_wasteland +sv_password secret
cd /d "%~dp0"
if not exist "bin_dedicated\dedicated.dll" (
  echo No bin_dedicated folder here: build the dedicated server first, see README.md
  pause
  exit /b 1
)
set MAP=+map sb_field
echo %* | findstr /c:"+map " >nul && set MAP=
start "" "%~dp0dedicated_launcher.exe" -game hl2sb -console +sv_lan 1 +maxplayers 8 +gamemode sandbox %* %MAP%
