class_name LegionCommand
extends RefCounted
## A committed order. Preview and execution share the same destination/frontage.
var point: Vector2 = Vector2.ZERO
var front: Vector2 = Vector2.RIGHT
var columns: int = 4
var target: LegionRegiment
var running: bool = false

static func create(at: Vector2, direction: Vector2, files: int, enemy: LegionRegiment = null, run: bool = false) -> LegionCommand:
    var command: LegionCommand = LegionCommand.new()
    command.point = at
    command.front = direction.normalized() if direction.length_squared() > 0.001 else Vector2.RIGHT
    command.columns = files
    command.target = enemy
    command.running = run
    return command
