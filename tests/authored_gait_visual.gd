extends SceneTree

const Player = preload("res://src/ui/animated_figure.gd")
const ZOOM: float = 1.30
const VIEWPORT: Vector2i = Vector2i(1222,616)
const DELTA: float = 1.0/60.0
const FIRST_STEP: int = 12
const LAST_STEP: int = 132

class Ground extends Node2D:
	const GROUND_ROWS: PackedInt32Array = [134,237,340,443]
	const LABELS: Array[String] = ["主角 · 顺向行走","自定义外观 · 反向跑步","农夫 · 顺向行走","农夫 · 反向跑步"]
	var lanes: int = 4

	func _draw() -> void:
		draw_rect(Rect2(0,0,940,474),Color("#dacbb1"))
		var font: Font = ThemeDB.fallback_font
		draw_string(font,Vector2(18,29),"实机逐帧步态",HORIZONTAL_ALIGNMENT_LEFT,-1,21,Color("#46382c"))
		for index: int in range(lanes):
			var y: int = GROUND_ROWS[index]
			draw_rect(Rect2(17,y-83,906,95),Color("#e9dfca"))
			draw_rect(Rect2(17,y-6,906,18),Color("#bfb28d"))
			draw_line(Vector2(17,y),Vector2(923,y),Color("#867753"),1.0)
			draw_string(font,Vector2(27,y-62),LABELS[index],HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#594839"))
			for x: int in range(29,924,28):
				draw_line(Vector2(x,y-4),Vector2(x,y+11),Color("#9d8e67"),1.0)

	func sole(index: int) -> float:
		return GROUND_ROWS[index]

func _initialize() -> void:
	call_deferred("_record")

func _record() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var output: String = args[0]
	var lane_count: int = 2 if args.has("--hero-only") else 4
	DirAccess.make_dir_recursive_absolute(output)
	var assets: Array[String] = ["0_0_walk","0_0_run","1_1_walk","1_1_run","farmer_walk","farmer_run"]
	for filename: String in assets.slice(0,lane_count+2):
		if not ResourceLoader.exists("res://assets/sprites/characters/cels/"+filename+".png","Texture2D"):
			printerr("FAIL missing imported full-cel proof texture ",filename)
			quit(1)
			return
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(VIEWPORT.x,VIEWPORT.y if lane_count==4 else 348)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage: Node2D = Node2D.new()
	stage.scale = Vector2.ONE*ZOOM
	viewport.add_child(stage)
	var ground: Ground = Ground.new()
	ground.lanes = lane_count
	stage.add_child(ground)
	var actor_script: Script = load("res://src/ui/avatar_sprite.gd")
	var actors: Array[Node2D] = []
	var requests: Array[Dictionary] = []
	var customized: Dictionary = AvatarArt.DEFAULT.duplicate()
	customized.merge({"outfit":1,"hair":1,"gender":1,"face":2,"eyes":2,"skin":3,
		"hair_color":4,"outfit_color":1,"accessory":2},true)
	for index: int in range(lane_count):
		var left: bool = index%2==0
		var actor: Node2D = actor_script.new()
		actor.set("person","" if index<2 else "farmer")
		stage.add_child(actor)
		actors.append(actor)
		requests.append({"x":288.0 if left else 668.0,"y":ground.sole(index),"dx":1.0 if left else -1.0,
			"dy":0.0,"action":"idle","appearance":AvatarArt.DEFAULT if index==0 else customized})
	var cadence: Array[Dictionary] = [{},{},{},{}]
	var painted_cels: Array[Dictionary] = [{},{}]
	var off_ground: bool = false
	for tick: int in range(150):
		var moving: bool = tick>=FIRST_STEP and tick<LAST_STEP
		for index: int in range(actors.size()):
			var row: Dictionary = requests[index]
			var running: bool = index%2==1
			var speed: float = [110.0,164.0,56.0,73.0][index]
			row.action = ("run" if running else "walk") if moving else "idle"
			if moving:
				row.x += row.dx*speed*DELTA
			actors[index].call("present",row,DELTA)
			off_ground = off_ground or not is_equal_approx(actors[index].position.y,ground.sole(index))
			var playback: RefCounted = actors[index].get("cel_player")
			if moving and not str(playback.get("clip")).is_empty():
				cadence[index][playback.call("frame_at",float(playback.get("phase")),12)] = true
				if index<2:
					var presented: Sprite2D = actors[index].get("wardrobe_sprite")
					if presented!=null and presented.visible and presented.texture!=null:
						painted_cels[index][presented.region_rect] = true
		if tick%2!=0:
			continue
		await process_frame
		await RenderingServer.frame_post_draw
		var picture: Image = viewport.get_texture().get_image()
		if picture.save_png(output.path_join("gait-%03d.png" % (tick/2)))!=OK:
			quit(1)
			return
	for index: int in range(actors.size()):
		var playback: RefCounted = actors[index].get("cel_player")
		if off_ground or cadence[index].size()!=12 or not str(playback.get("clip")).is_empty():
			printerr("FAIL lane must retain ground, expose a full cycle, and settle ",index)
			quit(1)
			return
	var active_clips: Array[String] = ["0_0_walk","1_1_run","farmer_walk","farmer_run"]
	for filename: String in active_clips.slice(0,lane_count):
		if Player.sheets.get(filename,{}).is_empty():
			printerr("FAIL a visible lane substituted procedural frames for ",filename)
			quit(1)
			return
	for index: int in range(painted_cels.size()):
		if painted_cels[index].size()<6:
			printerr("FAIL the GPU profile renderer did not present enough customized cels for ",active_clips[index])
			quit(1)
			return
	print("PASS 75 real viewport frames for ",lane_count," moving walk/run lanes over fixed ground")
	quit()
