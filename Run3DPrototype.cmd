@echo off
setlocal
set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64.exe"
set "MAP=res://scenes/east_march.tscn"
if not exist "%ENGINE%" (
    echo Godot 4.7.2 not found at "%ENGINE%"
    exit /b 1
)
set "EXTRA="
if /i "%~1"=="--battle" set "EXTRA=--battle"
if /i "%~2"=="--battle" set "EXTRA=--battle"
if /i "%~1"=="--check" (
    "%ENGINE%" --path "%~dp0." --resolution 1600x1000 --quit-after 80 --log-file "%TEMP%\EastMarch-%RANDOM%.log" "%MAP%" -- --no-mcp %EXTRA%
    exit /b
)
start "" "%ENGINE%" --path "%~dp0." "%MAP%" -- --no-mcp %EXTRA%
