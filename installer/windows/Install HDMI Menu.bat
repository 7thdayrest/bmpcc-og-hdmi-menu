@echo off
rem BMPCC OG HDMI Menu - double-click to install the HDMI menu or revert to stock firmware 2.1.
rem Opens a window; Windows asks for administrator permission (click Yes).
if not exist "%~dp0files\installer.ps1" (
  echo The installer files were not found.
  echo Unzip the whole download first, then double-click "Install HDMI Menu" in the unzipped folder.
  pause
  exit /b 1
)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0files\installer.ps1"
