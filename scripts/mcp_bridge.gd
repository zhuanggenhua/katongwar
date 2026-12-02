extends Node
## Local debug bridge only. Vendor source stays unmodified and is not loaded in release.
func _ready() -> void:
    if OS.is_debug_build() and not "--no-mcp" in OS.get_cmdline_user_args():
        var source: GDScript = load("res://mcp_interaction_server.gd")
        var bridge: Node = source.new()
        bridge.name = "Runtime"
        add_child(bridge)
