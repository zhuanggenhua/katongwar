extends Node
## Local debug bridge only. Vendor source stays unmodified and is not loaded in release.
func _ready() -> void:
    if not OS.is_debug_build():
        return
    var args := OS.get_cmdline_user_args()
    if "--no-mcp" in args:
        if "--background-viewport" in args:
            var source_scene := OS.get_environment("GAME_PLAYER_BACKGROUND_SCENE")
            var capture: GDScript
            match source_scene:
                "res://scenes/atlas.tscn":
                    capture = load("res://tools/godot-mcp/wild_capture.gd")
                "res://scenes/town.tscn":
                    capture = load("res://tools/godot-mcp/town_capture.gd")
                "res://scenes/hunt_rehearsal.tscn":
                    capture = load("res://tools/godot-mcp/hunt_capture.gd")
            if capture == null or not capture.can_instantiate():
                push_error("无法加载后台战场采集脚本")
                get_tree().quit(1)
                return
            add_child(capture.new())
    else:
        var source: GDScript = load("res://mcp_interaction_server.gd")
        var bridge: Node = source.new()
        bridge.name = "Runtime"
        add_child(bridge)
