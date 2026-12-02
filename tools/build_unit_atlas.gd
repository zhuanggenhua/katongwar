extends SceneTree
## Lossless packing only: source art, pivots, hierarchy and animation curves are untouched.
const BASE: String = "res://assets/character_maker/"
var paths: Array[String] = []
var images: Dictionary[String,Image] = {}

func _initialize() -> void:
    collect(BASE+"sprites")
    for path: String in paths:
        var image: Image = Image.new()
        image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
        images[path] = image
    paths.sort_custom(func(a: String,b: String) -> bool:return images[a].get_height()>images[b].get_height())
    var sheet: Image = Image.create(512,512,false,Image.FORMAT_RGBA8)
    var x: int = 2
    var y: int = 2
    var row: int = 0
    var replacements: Dictionary[String,String] = {}
    DirAccess.make_dir_recursive_absolute(BASE+"atlas")
    for path: String in paths:
        var source: Image = images[path]
        source.convert(Image.FORMAT_RGBA8)
        if x+source.get_width()+2>512:
            x = 2
            y += row+4
            row = 0
        if y+source.get_height()+2>512:
            push_error("Unit atlas capacity exceeded")
            quit(1)
            return
        var region: Rect2i = Rect2i(x,y,source.get_width(),source.get_height())
        sheet.blit_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),region.position)
        if sheet.get_region(region).get_data()!=source.get_data():
            push_error("Atlas pixel mismatch: "+path)
            quit(1)
            return
        var resource: String = BASE+"atlas/"+path.md5_text()+".tres"
        var text: String = '[gd_resource type="AtlasTexture" load_steps=2 format=3]\n[ext_resource type="Texture2D" path="res://assets/character_maker/atlas/parts.png" id="sheet"]\n[resource]\natlas = ExtResource("sheet")\nregion = Rect2(%d,%d,%d,%d)\nfilter_clip = true\n' % [x,y,source.get_width(),source.get_height()]
        var output: FileAccess = FileAccess.open(resource,FileAccess.WRITE)
        output.store_string(text)
        replacements[path] = resource
        row = maxi(row,source.get_height())
        x += source.get_width()+4
    var error: Error = sheet.save_png(BASE+"atlas/parts.png")
    if error!=OK:
        quit(error)
        return
    for name: String in ["character_1","character_3","character_5","character_6"]:
        var scene: String = "res://scenes/units/"+name+".tscn"
        var text: String = FileAccess.get_file_as_string(scene)
        for path: String in replacements:text = text.replace('path="'+path+'"','path="'+replacements[path]+'"')
        var output: FileAccess = FileAccess.open(scene,FileAccess.WRITE)
        output.store_string(text)
    print("ATLAS: ",paths.size()," source sprites; 512x512; all pixel regions verified identical")
    quit(0)

func collect(directory: String) -> void:
    var folder: DirAccess = DirAccess.open(directory)
    for file: String in folder.get_files():
        if file.ends_with(".png"):paths.append(directory+"/"+file)
    for child: String in folder.get_directories():collect(directory+"/"+child)
