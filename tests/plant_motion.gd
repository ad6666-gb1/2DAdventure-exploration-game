extends SceneTree

const WILD: Array[String] = ["pine","oak","birch","snow_fir","rift_tree","berry_bush",
	"marsh","fern","wildflowers","mushrooms","coral_tuft","frost_heather","cinder_aloe","tide_rush"]

func _initialize() -> void:
	call_deferred("_audit")

func _audit() -> void:
	var pilot: bool = "--pilot" in OS.get_cmdline_user_args()
	var catalog: Node = root.get_node("ConfigDB")
	var count: int = 0
	for crop: Dictionary in catalog.call("rows","crops"):
		if bool(crop.husbandry):
			continue
		if pilot and crop.id not in ["wheat","carrot"]:
			continue
		if not _atlas("crops",crop.id,3):
			return
		if not pilot and not _atlas("harvest",crop.id,1):
			return
		count += 1
	if not pilot:
		for id: String in WILD:
			if not _atlas("wild",id,1):
				return
			if not _atlas("topple",id,1):
				return
	if not _sickle():
		return
	print("PASS ",count," crops with complete root-registered poses and timed harvest contact")
	if not pilot:
		print("PASS ",WILD.size()," wild plants with complete wind and toppling drawings")
	quit()

func _atlas(family: String,id: String,rows: int) -> bool:
	var path: String = PlantMotion.atlas(family,id)
	var texture: Texture2D = load(path) if not path.is_empty() and ResourceLoader.exists(path,"Texture2D") else null
	var falling: bool = family=="topple"
	var cell: Vector2i = PlantMotion.FALL_CELL if falling else PlantMotion.CELL
	var root_mark: Vector2i = Vector2i(PlantMotion.FALL_BASE if falling else PlantMotion.BASE)
	if texture==null or Vector2i(texture.get_size())!=cell*Vector2i(PlantMotion.FRAMES,rows):
		return _fail("missing or misaligned animation %s/%s" % [family,id])
	var sheet: Image = texture.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	for row: int in range(rows):
		var poses: Dictionary = {}
		for frame: int in range(PlantMotion.FRAMES):
			var image: Image = sheet.get_region(Rect2i(Vector2i(frame,row)*cell,cell))
			var ink: Rect2i = image.get_used_rect()
			if not ink.has_area() or ink.position.x==0 or ink.position.y==0 or ink.end.x==cell.x or ink.end.y==cell.y:
				return _fail("clipped or empty plant drawing %s/%s/%d/%d" % [family,id,row,frame])
			var touches: bool = false
			var tolerance: int = 15 if falling else 10
			for y: int in range(root_mark.y-(8 if falling else 1),root_mark.y+1):
				for x: int in range(root_mark.x-tolerance,root_mark.x+tolerance+1):
					if image.get_pixel(x,y).a>0.38:
						touches = true
						break
			if not touches:
				return _fail("a plant lost its stem contact %s/%s/%d/%d" % [family,id,row,frame])
			poses[hash(image.get_data())] = true
		if poses.size()<5:
			return _fail("repetitive animation %s/%s" % [family,id])
	return true

func _sickle() -> bool:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,17802)
	var player: Dictionary = game.call("add_player","plant-qa","采收巡检")
	var home: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	var crop: Dictionary = root.get_node("ConfigDB").call("entry","crops","wheat")
	var point: Vector2 = Vector2(784,784)
	var key: String = "24,24"
	home.terrain[key] = "grass"
	home.props.erase(key)
	home.occupancy.erase(key)
	home.portals.erase(key)
	home.farms[key] = {"seed":"wheat","display_stage":crop.stages,"hours":crop.growth_hours,
		"tool":1,"water":1.0,"fertility":0.3}
	player.x = point.x-26.0
	player.y = point.y
	var result: String = game.call("command","plant-qa","harvest",{"x":point.x,"y":point.y})
	var event: Dictionary = home.get("outcomes",{}).get("crop:"+key,{})
	if not result.contains("收获") or event.get("kind","")!="wheat" or event.get("type","")!="crop":
		return _fail("sickle harvest did not publish its original crop")
	var tool: Dictionary = game.call("viewport_state","plant-qa").actors["plant-qa"]
	if not is_equal_approx(float(event.time),-float(tool.action_span)*.45) or not str(home.farms[key].seed).is_empty():
		return _fail("harvest changed inventory timing or missed the sickle contact")
	FieldOutcome.tick(home,-float(event.time)+.2)
	if FieldOutcome.progress(event)<=0.0:
		return _fail("crop did not enter its cutting pose")
	FieldOutcome.tick(home,.46)
	if home.get("outcomes",{}).has("crop:"+key):
		return _fail("cut crop art did not leave the field")
	return true

func _fail(reason: String) -> bool:
	printerr("FAIL planted animation: ",reason)
	quit(1)
	return false
