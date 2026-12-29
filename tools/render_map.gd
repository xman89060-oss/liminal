extends SceneTree
## 輸出俯視圖：godot --headless --no-header -s tools/render_map.gd -- L0 12345 5 8
## 參數：樓層、種子、邊長（chunk 數）、每 cell 像素。結果在 build/map_<樓層>_<種子>.png


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "L0"
	var world_seed: int = args[1].to_int() if args.size() > 1 else 1
	var span: int = args[2].to_int() if args.size() > 2 else 5
	var px: int = args[3].to_int() if args.size() > 3 else 8
	var level: Dictionary = LevelData.level(id)
	var generator: MapGenerator = LevelData.generator(world_seed, id)
	var chunk_px: int = MapGenerator.SIZE * px
	var image: Image = Image.create(span * chunk_px, span * chunk_px, false, Image.FORMAT_RGB8)
	for z: int in span:
		for x: int in span:
			var plan: ChunkPlan = generator.generate(Vector2i(x, z))
			image.blit_rect(MapImage.draw(plan, level, px), Rect2i(0, 0, chunk_px, chunk_px), Vector2i(x, z) * chunk_px)
	DirAccess.make_dir_recursive_absolute("res://build")
	var path: String = "res://build/map_%s_%d.png" % [id, world_seed]
	image.save_png(path)
	print("OK ", path)
	quit()
