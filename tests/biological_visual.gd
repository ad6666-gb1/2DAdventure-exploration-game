extends SceneTree

const FARM: Dictionary = {"egg":"母鸡","milk":"奶牛","wool":"绵羊","honey":"蜂群","trout":"鳟鱼","silk":"蚕"}
const WILD: Dictionary = {"wolf":"灰狼","hare":"野兔","owl":"林鸮","crab":"礁蟹","raider_runner":"突袭者","iceworm":"冰蠕虫"}
const STATE_NAMES: Array[String] = ["待机","步行","奔跑","蓄势","攻击","受击","休息","进食"]
const GROUND: Color = Color("#b1ab88")
const PAPER: Color = Color("#ded3ba")
const INK: Color = Color("#44392d")

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		quit(1)
		return
	var output: String = arguments[0]
	var wild: bool = "--encounters" in arguments
	var roster: Dictionary = WILD if wild else FARM
	DirAccess.make_dir_recursive_absolute(output)
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(810,352)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var background: ColorRect = ColorRect.new()
	background.color = PAPER
	background.size = Vector2(canvas.size)
	canvas.add_child(background)
	var heading: Label = Label.new()
	heading.text = "灰帆岛 · 生物动作" if wild else "灰帆岛 · 养殖动作近景"
	heading.position = Vector2(20,9)
	heading.add_theme_color_override("font_color",INK)
	heading.add_theme_font_size_override("font_size",25)
	background.add_child(heading)
	var subjects: Dictionary = {}
	for index: int in range(roster.size()):
		var kind: String = roster.keys()[index]
		var pen: ColorRect = ColorRect.new()
		pen.color = GROUND
		pen.size = Vector2(250,139)
		pen.position = Vector2(20+index%3*260,53+floori(index/3.0)*149)
		background.add_child(pen)
		var label: Label = Label.new()
		label.text = roster[kind]
		label.position = Vector2(10,8)
		label.add_theme_color_override("font_color",INK)
		pen.add_child(label)
		var stage: Node2D = Node2D.new()
		var zoom: float = 1.27 if wild else 83.0/float(LivestockMotion.HEIGHTS.get(kind,83.0))
		stage.scale = Vector2.ONE*zoom
		var projection_offset: float = 0.0 if wild else (4.0 if LivestockMotion.WALK_SECONDS.has(kind) else 1.5)
		stage.position = Vector2(126,118-projection_offset*zoom)
		pen.add_child(stage)
		var sprite: Sprite2D = Sprite2D.new()
		if not wild:
			sprite.texture = load(LivestockMotion.path(kind))
		stage.add_child(sprite)
		subjects[kind] = sprite
	var distinct: Dictionary = {}
	var pose_drawings: Dictionary = {}
	var frames: int = EncounterMotion.POSES.size()*EncounterMotion.FRAMES if wild else 48
	for frame: int in range(frames):
		if wild:
			var state: int = frame/EncounterMotion.FRAMES
			heading.text = "灰帆岛 · 生物动作 · "+STATE_NAMES[state]
			_show_encounters(subjects,state,frame%EncounterMotion.FRAMES)
		else:
			for kind: String in subjects:
				LivestockMotion.place(subjects[kind],Vector2.ZERO,kind,1.0,"0,0",frame*.10)
		await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = canvas.get_texture().get_image()
		var impression: int = hash(image.get_data())
		distinct[impression] = true
		if wild:
			var pose: String = EncounterMotion.POSES[frame/EncounterMotion.FRAMES]
			if not pose_drawings.has(pose):
				pose_drawings[pose] = {}
			pose_drawings[pose][impression] = true
		var prefix: String = "encounters" if wild else "livestock"
		if image.save_png(output.path_join("%s-%03d.png" % [prefix,frame]))!=OK:
			quit(1)
			return
	for pose: String in pose_drawings:
		var required: int = 6 if pose in ["walk","run"] else 4
		if pose_drawings[pose].size()<required:
			printerr("FAIL missing independently drawn ",pose," poses in gallery")
			quit(1)
			return
	if not wild and distinct.size()<frames-2:
		printerr("Biological gallery skipped visible intermediate poses")
		quit(1)
		return
	print("PASS ",frames," live atlas poses across six ",("encounter specimens" if wild else "farm species"))
	quit()

func _show_encounters(subjects: Dictionary, state: int, frame: int) -> void:
	var pose: String = EncounterMotion.POSES[state]
	var headings: Array[int] = [3,2,0,3,2,1]
	for index: int in range(subjects.size()):
		var kind: String = subjects.keys()[index]
		var sprite: Sprite2D = subjects[kind]
		if sprite.get_meta("pose","")!=pose:
			sprite.texture = load(EncounterMotion.texture_path(kind,pose))
			sprite.hframes = EncounterMotion.FRAMES
			sprite.vframes = 4
			var cell: Vector2 = sprite.texture.get_size()/Vector2(sprite.hframes,sprite.vframes)
			sprite.offset = Vector2(0,cell.y*.5-EncounterMotion.BASELINE)
			sprite.set_meta("pose",pose)
		sprite.frame_coords = Vector2i(frame,headings[index])
