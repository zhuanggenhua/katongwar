@echo off
setlocal
set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64.exe"
set "MAP=res://scenes/elm_watch.tscn"
if not exist "%ENGINE%" (
    echo Godot 4.7.2 not found at "%ENGINE%"
    exit /b 1
)
if /i "%~1"=="--check" (
    "%ENGINE%" --path "%~dp0." --resolution 1600x1000 --quit-after 80 --log-file "%TEMP%\ElmWatch-%RANDOM%.log" "%MAP%" -- --no-mcp
    exit /b
)
start "" "%ENGINE%" --path "%~dp0." "%MAP%" -- --no-mcp
