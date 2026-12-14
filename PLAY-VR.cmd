@echo off
setlocal
cd /d "%~dp0"
if not exist "%~dp0runtime\Godot.exe" (
  echo The bundled Godot runtime is missing. Please restore the runtime folder.
  pause
  exit /b 1
)
start "ENSA Games VR" "%~dp0runtime\Godot.exe" --path "%~dp0." --rendering-method mobile --rendering-driver vulkan --xr-mode on -- --vr
