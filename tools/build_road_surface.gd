extends SceneTree

const SOURCE: String = "res://assets/world/tiles/Forest_Road.png"
const DESTINATION: String = "res://assets/world/tiles/RoadSurface.png"

func _initialize() -> void:
    var atlas: Image = Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
    if atlas == null or atlas.is_empty():
        push_error("缺少 Forest Village 道路图集：" + SOURCE)
        quit(ERR_FILE_NOT_FOUND)
        return
    var surface: Image = atlas.get_region(Rect2i(256,256,256,256))
    surface.resize(64,64,Image.INTERPOLATE_LANCZOS)
    quit(surface.save_png(ProjectSettings.globalize_path(DESTINATION)))
