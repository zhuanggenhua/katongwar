@echo off
setlocal
set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" (
    echo Godot executable missing: "%ENGINE%"
    exit /b 1
)
if /I "%~1"=="--mcp" (
    start "" "%ENGINE%" --path "%~dp0." res://experiments/hybrid/hybrid.tscn
) else (
    start "" "%ENGINE%" --path "%~dp0." res://experiments/hybrid/hybrid.tscn -- --no-mcp
)
