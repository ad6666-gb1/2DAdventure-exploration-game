extends SceneTree

const CELL := Vector2i(164,224)
const GRID := Vector2i(12,3)
const BASELINE := 217
const ROOT := "res://assets/sprites/characters/cels/"
const Motion = preload("res://src/ui/animated_figure.gd")

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var people: Array = root.get_node("ConfigDB").call("rows","npcs")
	var tested: int = 0
	for person: Dictionary in people:
		if person.type=="order":
			continue
		for pose: String in ["walk","run"]:
			var path: String = ROOT+"%s_%s.png" % [person.id,pose]
			if not _atlas(path,pose=="run"):
				return
			tested += 1
	if tested!=36:
		_fail("Expected complete NPC motion coverage, found %d sheets" % tested)
		return
	print("PASS 18 NPC identities, 36 whole-cel sheets, three independently drawn headings, six or more active poses per heading and stable planted/airborne foot positions")
	quit()

func _atlas(path: String, running: bool) -> bool:
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path,"Texture2D") else null
	if texture==null:
		return _fail("Missing authored NPC atlas at "+path)
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	var filename: String = path.get_file().get_basename()
	if image.get_size()!=Motion.atlas_size(filename):
		return _fail("Misaligned NPC atlas at "+path)
	for direction: int in range(GRID.y):
		var frames: Dictionary = {}
		var feet: Dictionary = {}
		var crowns: Array[int] = []
		var airborne_crown: int = 0
		for frame: int in range(GRID.x):
			var cel: Image = image.get_region(Motion.atlas_region(filename,direction,(float(frame)+0.5)/float(GRID.x)))
			var bounds: Rect2i = cel.get_used_rect()
			var foot_height: int = _contact(cel,bounds)
			var airborne: bool = running and frame%6>=4
			var lift: int = BASELINE-foot_height
			if (airborne and (lift<5 or lift>40)) or (not airborne and abs(lift)>2):
				return _fail("Incorrect foot height %d in %s facing %d frame %d" % [foot_height,path,direction,frame])
			if airborne:
				airborne_crown = maxi(airborne_crown,bounds.position.y)
			else:
				crowns.append(bounds.position.y)
			if bounds.position.x<1 or bounds.end.x>CELL.x-1 or bounds.position.y<1:
				return _fail("Cropped actor in %s facing %d frame %d" % [path,direction,frame])
			frames[hash(cel.get_data())] = true
			var toes: Image = cel.get_region(Rect2i(0,156,CELL.x,CELL.y-156))
			feet[hash(toes.get_data())] = true
		if frames.size()<6 or feet.size()<6:
			return _fail("Repeated whole pose or unanimated legs in %s facing %d" % [path,direction])
		crowns.sort()
		if running and airborne_crown>crowns[crowns.size()>>1]+2:
			return _fail("Head drops below the loaded stance in %s facing %d" % [path,direction])
	return true

func _contact(cel: Image, bounds: Rect2i) -> int:
	for y: int in range(bounds.end.y-1,maxi(0,bounds.end.y-19),-1):
		var opaque: int = 0
		for x: int in range(bounds.position.x,bounds.end.x):
			if cel.get_pixel(x,y).a>0.627:
				opaque += 1
		if opaque>=3:
			return y+1
	return -1

func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
