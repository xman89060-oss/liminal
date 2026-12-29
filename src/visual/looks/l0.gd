extends LevelLook
## L0 黃廳：直條壁紙、潮濕地毯、礦纖天花板。


func _pattern(surface: String) -> String:
	return {"wall": "wallpaper", "floor": "carpet", "ceiling": "ceiling_tiles"}.get(surface, "grain")
