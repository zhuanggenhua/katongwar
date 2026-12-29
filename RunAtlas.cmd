@echo off
setlocal
set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64.exe"
if defined GODOT4 set "ENGINE=%GODOT4%"
if not exist "%ENGINE%" (
    echo Set GODOT4 to your Godot 4.7.2 executable.
    exit /b 1
)
if /i "%~1"=="--check" (
    if not defined GODOT4 set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe"
    goto check
)
set "SCENE=res://scenes/atlas.tscn"
if /i "%~1"=="--town" set "SCENE=res://scenes/town.tscn"
if /i "%~1"=="--hunt-field" set "SCENE=res://scenes/hunt_rehearsal.tscn"
if /i "%~1"=="--grass-battle" set "SCENE=res://scenes/hunt_rehearsal.tscn"
set "ORDER="
if defined GAME_PLAYER_BACKGROUND_DIR if "%~1"=="" if "%GAME_PLAYER_BACKGROUND_SCENE%"=="res://scenes/atlas.tscn" goto capture
if /i "%~1"=="--grass-battle" set "ORDER=--grass-battle"
if /i "%~1"=="--army" set "ORDER=--army"
if /i "%~1"=="--mill" set "ORDER=--mill"
if /i "%~1"=="--pursuit" set "ORDER=--pursuit"
if /i "%~1"=="--scout" set "ORDER=--scout"
if defined GAME_PLAYER_BACKGROUND_DIR if /i "%~1"=="--hunt-field" goto capture
if defined GAME_PLAYER_BACKGROUND_DIR if /i "%~1"=="--town" goto capture
start "" "%ENGINE%" --path "%~dp0." %SCENE% -- --no-mcp %ORDER%
exit /b %errorlevel%

:capture
"%GAME_PLAYER_BACKGROUND_PYTHON%" -IB "%GAME_PLAYER_BACKGROUND_LAUNCHER%" "%ENGINE%" --path "%~dp0." --log-file "%GAME_PLAYER_BACKGROUND_DIR%\player.log" %SCENE% -- --no-mcp --background-viewport
exit /b %errorlevel%

:check
"%ENGINE%" --headless --path "%~dp0." --log-file "%TEMP%\FL-atlas-test.log" --script res://tests/atlas_tests.gd -- --no-mcp
exit /b %errorlevel%
