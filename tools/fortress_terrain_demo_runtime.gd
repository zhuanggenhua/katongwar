extends Node2D
## 演示专用动画与确定性截图入口，不拥有正式玩法状态。
var _walkers: Array[Node2D] = []
var _animations: Array[AnimationPlayer] = []
var _capture_path: String = ""
var _capture_view: String = "overview"
var demo_elapsed: float = 0.0

func _ready() -> void:
    get_tree().root.content_scale_size = Vector2i(1600,900)
    for argument: String in OS.get_cmdline_user_args():
        if argument.begins_with("--demo-capture="):
            _capture_path = argument.trim_prefix("--demo-capture=")
        elif argument.begins_with("--demo-view="):
            _capture_view = argument.trim_prefix("--demo-view=")
    var camera: Camera2D = $Camera2D
    if _capture_view == "close":
        camera.position = Vector2(100,-50)
        camera.zoom = Vector2(0.80,0.80)
    elif _capture_view == "ramp":
        camera.position = Vector2(608,-320)
        camera.zoom = Vector2.ONE*1.35
    elif _capture_view == "tower":
        camera.position = Vector2(-742,456)
        camera.zoom = Vector2.ONE*1.7
    elif _capture_view == "gate":
        camera.position = Vector2(-416,160)
        camera.zoom = Vector2.ONE*1.45
    elif _capture_view != "overview":
        push_error("未知演示镜头："+_capture_view)
        get_tree().quit(2)
        return
    for child: Node in $Scenery.get_children():
        if not child.has_meta(&"demo_animation"):
            continue
        var animation: AnimationPlayer = child.get_node("AnimationPlayer")
        animation.play(&"RESET")
        animation.advance(0.0)
        animation.play(child.get_meta(&"demo_animation"))
        animation.advance(0.12)
        _animations.append(animation)
        if child.has_meta(&"demo_walk_from"):
            _walkers.append(child as Node2D)
    if not _capture_path.is_empty():
        _capture()

func _capture() -> void:
    # 固定相位，截图不随加载耗时漂移。
    set_process(false)
    _place_walkers(0.0)
    for animation: AnimationPlayer in _animations:
        animation.pause()
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = get_viewport().get_texture().get_image()
    var error: Error = image.save_png(_capture_path)
    print("FORTRESS_CAPTURE=",error,"; view=",_capture_view,"; viewport=",image.get_size(),"; renderer=",RenderingServer.get_current_rendering_method(),"; driver=",RenderingServer.get_current_rendering_driver_name(),"; adapter=",RenderingServer.get_video_adapter_name(),"; path=",_capture_path)
    get_tree().quit(error)

func _process(delta: float) -> void:
    demo_elapsed += delta
    _place_walkers(demo_elapsed)

func _place_walkers(elapsed: float) -> void:
    for walker: Node2D in _walkers:
        var phase: float = fposmod(elapsed/4.0,2.0)
        var travel: float = phase if phase<1.0 else 2.0-phase
        var fraction: float = 0.04+float(walker.get_meta(&"demo_phase"))*0.62+travel*0.42
        var start: Vector2 = walker.get_meta(&"demo_walk_from")
        var finish: Vector2 = walker.get_meta(&"demo_walk_to")
        walker.position = start.lerp(finish,fraction)
        var facing: float = signf(finish.x-start.x)*(1.0 if phase<1.0 else -1.0)
        var visual: Node2D = walker.get_node("Visual")
        visual.scale.x = 0.6*facing
