extends SceneTree
## Invoked by import_guild_cast.py. Keep the army atlas and rig intact.
func _initialize() -> void:
    var folder:=OS.get_cmdline_user_args()[0]
    var source:=DirAccess.get_files_at(folder)
    var sheet:=Image.create_empty(512,768,false,Image.FORMAT_RGBA8)
    var regions: Dictionary={}
    var x:=2
    var y:=2
    var row:=0
    for file in source:
        var sprite:=Image.load_from_file(folder.path_join(file))
        if sprite==null:
            quit(1)
            return
        sprite.convert(Image.FORMAT_RGBA8)
        var size:=sprite.get_size()
        if x+size.x+2>sheet.get_width():
            y+=row+4
            x=2
            row=0
        var rect:=Rect2i(Vector2i(x,y),size)
        sheet.blit_rect(sprite,Rect2i(Vector2i.ZERO,size),rect.position)
        if not Rect2i(Vector2i.ZERO,sheet.get_size()).encloses(rect) or sheet.get_region(rect).get_data()!=sprite.get_data():
            push_error("Failed to pack "+file)
            quit(1)
            return
        regions[file.get_basename()]=rect
        x+=size.x+4
        row=maxi(row,size.y)
    var texture:=ImageTexture.create_from_image(sheet)
    texture.set_meta("regions",regions)
    print("Guild cast: ",regions.size()," original sprites verified, height ",y+row)
    quit(ResourceSaver.save(texture,"res://assets/character_maker/guild.res",ResourceSaver.FLAG_COMPRESS))
