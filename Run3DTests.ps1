param([string]$Godot = 'D:\GodotEngine\Godot_v4.7.2-stable_win64_console.exe')
# 历史3D实验专项；2026-12-05已停止该方向，当前2D验收使用RunTests.ps1。
$ErrorActionPreference = 'Stop'
$referenceTestLog = Join-Path $env:TEMP 'ForestLegions-smm-reference-tests.log'
& $Godot --headless --path $PSScriptRoot --script res://tests/smm_reference_tests.gd --log-file $referenceTestLog -- --no-mcp
exit $LASTEXITCODE
