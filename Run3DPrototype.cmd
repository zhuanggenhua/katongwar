@echo off
setlocal
set "ENGINE=D:\GodotEngine\Godot_v4.7.2-stable_win64.exe"
set "MAP=res://scenes/east_march.tscn"
set "LINE_LOG="
if /i "%~1"=="--headless" (
    if "%~2"=="" exit /b 2
    if /i not "%~3"=="--line" exit /b 2
    set "LINE_LOG=%~f2"
    shift /1
    shift /1
)
if /i "%~1"=="--line" set "MAP=res://scenes/field_line.tscn"
if /i "%~2"=="--line" set "MAP=res://scenes/field_line.tscn"
if /i "%~1"=="--line" if /i "%~2"=="--cavalry" (
    set "MAP=res://scenes/field_line_cavalry.tscn"
    shift /2
)
if /i "%~1"=="--check" if /i "%~2"=="--line" if /i "%~3"=="--cavalry" (
    set "MAP=res://scenes/field_line_cavalry.tscn"
    shift /3
)
if not exist "%ENGINE%" (
    echo Godot 4.7.2 not found at "%ENGINE%"
    exit /b 1
)
set "EXTRA="
if /i "%~2"=="--breach" set "EXTRA=--breach"
if /i "%~1"=="--line" if /i "%~2"=="--breach" if not "%~3"=="" set "EXTRA=--breach --seed=%~3"
if /i "%~2"=="--no-wing" set "EXTRA=--no-wing"
if /i "%~1"=="--line" if /i "%~2"=="--no-wing" if not "%~3"=="" set "EXTRA=--no-wing --seed=%~3"
if /i "%~1"=="--line" if /i "%~2"=="--breach" if /i "%~4"=="--no-wing" set "EXTRA=--breach --seed=%~3 --no-wing"
if /i "%~1"=="--check" if /i "%~2"=="--line" if /i "%~3"=="--no-wing" set "EXTRA=--no-wing"
if /i "%~1"=="--battle" set "EXTRA=--battle"
if /i "%~2"=="--battle" set "EXTRA=--battle"
if /i "%~1"=="--siege" set "EXTRA=--siege"
if /i "%~2"=="--siege" set "EXTRA=--siege"
if /i "%~3"=="--breach" set "EXTRA=--breach"
if /i "%~1"=="--check" if /i "%~3"=="--breach" if not "%~4"=="" set "EXTRA=--breach --seed=%~4"
if /i "%~1"=="--check" if /i "%~3"=="--breach" if /i "%~5"=="--no-wing" set "EXTRA=--breach --seed=%~4 --no-wing"
if /i "%~1"=="--check" if /i "%~3"=="--no-wing" if not "%~4"=="" set "EXTRA=--no-wing --seed=%~4"
if defined LINE_LOG (
    "%ENGINE%" --headless --path "%~dp0." --quit-after 360 --log-file "%LINE_LOG%" "%MAP%" -- --no-mcp %EXTRA%
    exit /b
)
if /i "%~1"=="--check" (
    "%ENGINE%" --path "%~dp0." --resolution 1600x1000 --quit-after 80 --log-file "%TEMP%\EastMarch-%RANDOM%.log" "%MAP%" -- --no-mcp %EXTRA%
    exit /b
)
if defined GAME_PLAYER_BACKGROUND_DIR goto capture
start "" "%ENGINE%" --path "%~dp0." "%MAP%" -- --no-mcp %EXTRA%
exit /b %errorlevel%

:capture
set "SIZE="
if "%MAP%"=="res://scenes/field_line.tscn" set "SIZE=--resolution 1600x1000"
if "%MAP%"=="res://scenes/field_line_cavalry.tscn" set "SIZE=--resolution 1600x1000"
"%GAME_PLAYER_BACKGROUND_PYTHON%" -IB "%GAME_PLAYER_BACKGROUND_LAUNCHER%" "%ENGINE%" --path "%~dp0." --log-file "%GAME_PLAYER_BACKGROUND_DIR%\player.log" %SIZE% "%MAP%" -- --no-mcp --background-viewport %EXTRA%
exit /b %errorlevel%
