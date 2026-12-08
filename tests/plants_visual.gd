extends SceneTree

const CROPS: Dictionary = {"wheat":"小麦","carrot":"胡萝卜","tomato":"番茄","pumpkin":"南瓜",
	"flax":"亚麻","frostbell":"冰铃"}
const CELLS: Vector2i = Vector2i(117,138)

func _initialize() -> void:
	call_deferred("_show")

func _show() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(788,482)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var paper: ColorRect = ColorRect.new()
	paper.color = Color("#dcd1b6")
	paper.size = Vector2(viewport.size)
	viewport.add_child(paper)
	_label(paper,"灰帆岛 · 作物三阶段风动",Vector2(17,10),23)
	var sprites: Array[Sprite2D] = []
	for index: int in range(CROPS.size()):
		var id: String = CROPS.keys()[index]
		var file: String = PlantMotion.atlas("crops",id)
		if file.is_empty() or not ResourceLoader.exists(file,"Texture2D"):
			printerr("FAIL missing plant proof texture ",id)
			quit(1)
			return
		var pose: Texture2D = load(file)
		for stage: int in range(3):
			var bed: ColorRect = ColorRect.new()
			bed.position = Vector2(19+index*124,54+stage*141)
			bed.size = Vector2(CELLS)
			bed.color = Color("#afa887")
			paper.add_child(bed)
			_label(bed,CROPS[id]+" · "+["发芽","生长","成熟"][stage],Vector2(7,7),14)
			var floor_mark: ColorRect = ColorRect.new()
			floor_mark.position = Vector2(8,116)
			floor_mark.size = Vector2(CELLS.x-16,1)
			floor_mark.color = Color("#8e8162")
			bed.add_child(floor_mark)
			var sprite: Sprite2D = Sprite2D.new()
			sprite.texture = pose
			sprite.hframes = PlantMotion.FRAMES
			sprite.vframes = 3
			sprite.position = Vector2(CELLS.x*.5,116)
			bed.add_child(sprite)
			sprites.append(sprite)
	var seen: Dictionary = {}
	for frame: int in range(48):
		for index: int in range(sprites.size()):
			var stage: int = index%3
			var id: String = CROPS.keys()[index/3]
			PlantMotion.place(sprites[index],"crops",id,stage,
				PlantMotion.wind(frame*.083,str(index),false),Vector2(76,54+stage*15))
		await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		seen[hash(image.get_data())] = true
		if image.save_png(output.path_join("plants-%03d.png" % frame))!=OK:
			quit(1)
			return
	if seen.size()<30:
		printerr("FAIL crop wind poses froze")
		quit(1)
		return
	print("PASS 48 plant exposure captures across six species and three stages")
	quit()

func _label(parent: Node,text: String,at: Vector2,size: int) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("#403a30"))
	parent.add_child(label)
