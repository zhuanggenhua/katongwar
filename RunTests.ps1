$ErrorActionPreference = 'Stop'
$testLog = Join-Path $env:TEMP 'ForestLegions-battle-tests.log'
$animationLog = Join-Path $env:TEMP 'ForestLegions-native-animation-tests.log'
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/native_animation_tests.gd --log-file $animationLog -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/battle_tests.gd --log-file $testLog -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/march_battle_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-march-battle-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
foreach ($suite in 'adventurer', 'training', 'profession_battle', 'journey_gear', 'hunt_contract', 'hunt_battle') {
    $suiteLog = Join-Path $env:TEMP "ForestLegions-${suite}-tests.log"
    & 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script "res://tests/${suite}_tests.gd" --log-file $suiteLog -- --no-mcp
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    # 脚本方法中途退出时 Godot 仍可能返回 0。
    if (Select-String -LiteralPath $suiteLog -Pattern '^(SCRIPT ERROR|ERROR):' -Quiet) { throw "Godot error in $suiteLog" }
}
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/command_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-command-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/crossing_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-crossing-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/reference_river_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-reference-battlefield-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/creek_village_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-creek-village-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/walled_town_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-walled-town-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/hero_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-hero-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/ruby_weapon_layer_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-ruby-weapon-layer-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/ruby_scythe_shot_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-ruby-scythe-shot-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/ruby_rifle_shot_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-ruby-rifle-shot-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/ruby_petal_burst_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-ruby-petal-burst-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/spear_direction_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-spear-direction-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/common_weapon_direction_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-common-weapon-direction-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/hero_weapon_direction_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-hero-weapon-direction-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/continuous_direction_model_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-continuous-direction-model-tests.log') -- --no-mcp
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe' --headless --path $PSScriptRoot --script res://tests/weapon_direction_debug_tests.gd --log-file (Join-Path $env:TEMP 'ForestLegions-weapon-direction-debug-tests.log') -- --no-mcp
exit $LASTEXITCODE
