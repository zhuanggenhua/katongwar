$ErrorActionPreference = 'Stop'
$testLog = Join-Path $env:TEMP 'ForestLegions-battle-tests.log'
$animationLog = Join-Path $env:TEMP 'ForestLegions-native-animation-tests.log'
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/native_animation_tests.gd --log-file $animationLog -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/battle_tests.gd --log-file $testLog -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/command_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-command-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/crossing_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-crossing-tests.log') -- --no-mcp
exit $LASTEXITCODE
