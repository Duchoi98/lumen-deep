@echo off
setlocal
set "engine=D:\App\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64.exe"
if not exist "%engine%" set "engine=godot"
start "" /wait "%engine%" --headless --path "%~dp0." --import
if errorlevel 1 (
  echo Godot asset import failed.
  pause
  exit /b 1
)
start "" "%engine%" --path "%~dp0."
