extends SceneTree

class Proof extends Node2D:
	const HANDWORK: Dictionary = {"axe":"挥斧","pick":"挥镐","hoe":"锄地","water":"浇水",
		"plant":"播种","fertilize":"施肥","harvest":"收割","hand":"徒手采集"}
	const PAPER: Color = Color("#e5dbc4")
	const INK: Color = Color("#44392d")
	var looks: Array[Dictionary] = []
	var gallery: String = "looks"
	var phase: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO,get_viewport_rect().size),PAPER)
		if gallery=="looks":
			_draw_looks()
		elif gallery=="compare":
			_draw_comparison()
		else:
			_draw_tools()

	func _draw_comparison() -> void:
		var font: Font = ThemeDB.fallback_font
		draw_string(font,Vector2(28,39),"旅人与岛民 · 同一比例尺",HORIZONTAL_ALIGNMENT_LEFT,-1,27,INK)
		var people: Array[String] = ["","herbalist","farmer","smith"]
		var names: Array[String] = ["主角","药草师","农夫","铁匠"]
		for index: int in range(people.size()):
			var origin: Vector2 = Vector2(25+index*308,63)
			draw_rect(Rect2(origin,Vector2(295,198)),Color("#d4c7a7"))
			draw_line(origin+Vector2(13,156),origin+Vector2(282,156),Color("#a69473"),1.0)
			for slot: int in range(3):
				var at: Vector2 = origin+Vector2(51+slot*96,156)
				AvatarArt.draw_at(self,AvatarArt.DEFAULT,at,2.18,[0,3,1][slot],0.0,"idle",false,null,people[index])
			draw_string(font,origin+Vector2(14,183),names[index],HORIZONTAL_ALIGNMENT_LEFT,-1,18,INK)

	func _draw_looks() -> void:
		draw_string(ThemeDB.fallback_font,Vector2(24,36),"随机外观 · 四向实机角色",HORIZONTAL_ALIGNMENT_LEFT,-1,25,INK)
		for index: int in range(looks.size()):
			var origin: Vector2 = Vector2(25+(index%3)*416,53+(index/3)*153)
			draw_rect(Rect2(origin,Vector2(398,140)),Color("#d4c7a7"))
			var look: Dictionary = looks[index]
			for slot: int in range(4):
				var direction: int = [0,3,1,2][slot]
				var at: Vector2 = origin+Vector2(52+slot*96,111)
				draw_circle(at,17.0,Color(0.24,0.21,0.15,0.12))
				AvatarArt.draw_at(self,look,at,1.54,direction)
			var label: String = "%s · %s · %s" % [AvatarArt.FIELDS.gender[int(look.gender)],AvatarArt.FIELDS.hair[int(look.hair)],AvatarArt.FIELDS.outfit[int(look.outfit)]]
			draw_string(ThemeDB.fallback_font,origin+Vector2(12,132),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)

	func _draw_tools() -> void:
		draw_string(ThemeDB.fallback_font,Vector2(24,36),"主角工具动作 · 实机渲染",HORIZONTAL_ALIGNMENT_LEFT,-1,25,INK)
		var slots: Array = HANDWORK.keys()
		for index: int in range(slots.size()):
			var kind: String = slots[index]
			var origin: Vector2 = Vector2(25+(index%4)*213,48+(index/4)*178)
			var ground: Rect2 = Rect2(origin,Vector2(197,162))
			draw_rect(ground,Color("#aaa987"))
			var at: Vector2 = origin+Vector2(63,128)
			draw_circle(at,14.0,Color(0.17,0.17,0.12,0.15))
			draw_rect(Rect2(at+Vector2(42,-6),Vector2(43,24)),Color("#a08661"))
			draw_string(ThemeDB.fallback_font,origin+Vector2(12,28),HANDWORK[kind],HORIZONTAL_ALIGNMENT_LEFT,-1,18,INK)
			var style: Dictionary = AvatarArt.DEFAULT if index%2==0 else looks[index]
			AvatarArt.draw_at(self,style,at,1.65,3,0.0,"tool",false,null,"",0.0,0.0,phase,
				{"kind":kind,"elapsed":phase,"target":at+Vector2(62,6)})

func _initialize() -> void:
	call_deferred("_main")

func _main() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1280,674)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var proof: Proof = Proof.new()
	canvas.add_child(proof)
	var seeded: RandomNumberGenerator = RandomNumberGenerator.new()
	seeded.seed = 541867
	for index: int in range(12):
		var look: Dictionary = AvatarArt.random_style(seeded)
		look.outfit = index%6
		proof.looks.append(look)
	if not await _write(canvas,proof,output.path_join("randomized-appearance.png")):
		quit(1)
		return
	proof.gallery = "compare"
	canvas.size = Vector2i(1280,285)
	if not await _write(canvas,proof,output.path_join("avatar-comparison.png")):
		quit(1)
		return
	proof.gallery = "tools"
	canvas.size = Vector2i(873,410)
	for frame: int in range(22):
		proof.phase = float(frame)/21.0
		if not await _write(canvas,proof,output.path_join("handwork-%02d.png" % frame)):
			quit(1)
			return
	print("PASS rendered a player and islander comparison, 12 wardrobe looks in four views and 22 tool action frames")
	quit()

func _write(canvas: SubViewport, proof: Proof, path: String) -> bool:
	proof.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = canvas.get_texture().get_image()
	return not image.is_empty() and image.save_png(path)==OK
