extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)

func _run() -> void:
	var stride: float = 39.0
	var directions: Array[Vector2] = [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]
	for heading: int in range(4):
		var plant: Vector2 = IslanderStride.sole_motion(0.0,stride,6.0,heading)
		if heading==2:
			plant.x *= -1.0
		for phase: float in [.04,.12,.24,.36,.52]:
			var rest: Vector2 = IslanderStride.sole_motion(phase,stride,6.0,heading)
			if heading==2:
				rest.x *= -1.0
			if not rest.is_equal_approx(plant-directions[heading]*phase*stride):
				_fail("NPC stance slid in direction %s" % heading)
				return
	var monster: EncounterMotion = EncounterMotion.new()
	for tick: int in range(45):
		monster.advance({"action":"walk"},Vector2.RIGHT,1.0/60.0,60.0,54.0)
	if monster.pose!="walk" or monster.heading!=3 or monster.phase<.04:
		_fail("an ordinary creature walk was mistaken for a sprint")
		return
	var frames: Dictionary = {}
	for tick: int in range(45):
		monster.advance({"action":"walk"},Vector2.RIGHT*1.4,1.0/60.0,60.0,54.0)
		if monster.pose=="run":
			frames[monster.frame] = true
	if monster.pose!="run" or frames.size()<11:
		_fail("a creature sprint is missing intermediate frames")
		return
	for sample: String in ["honey","egg","milk","trout","silk","wool"]:
		var file: String = LivestockMotion.path(sample)
		var grid: Vector2i = LivestockMotion.frame_grid(file)
		var object: Texture2D = load(file)
		if object==null or object.get_size()!=Vector2(LivestockMotion.CELL*grid):
			_fail("invalid livestock atlas %s" % sample)
			return
		var atlas: Image = object.get_image()
		if atlas.is_compressed():
			atlas.decompress()
		for row: int in range(grid.y):
			var fingerprints: Dictionary = {}
			for cel: int in range(LivestockMotion.FRAMES):
				var picture: Image = atlas.get_region(Rect2i(Vector2i(cel,row)*LivestockMotion.CELL,LivestockMotion.CELL))
				var bounds: Rect2i = picture.get_used_rect()
				if not bounds.has_area() or bounds.position.x<=0 or bounds.end.x>=LivestockMotion.CELL.x:
					_fail("cropped or empty body in %s at %d/%d" % [sample,row,cel])
					return
				if sample in ["egg","milk","wool"] and absf(bounds.end.y-LivestockMotion.BASELINE)>5.0:
					_fail("farm animal foot broke contact in %s at %d/%d" % [sample,row,cel])
					return
				fingerprints[hash(picture.get_data())] = true
			if fingerprints.size()<(6 if grid.y==LivestockMotion.STATES else 14):
				_fail("a livestock clip duplicates its body pose for %s" % sample)
				return
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = object
		var seen: Dictionary = {}
		var position: Vector2 = Vector2(16,16)
		for tick: int in range(120):
			LivestockMotion.place(sprite,position,sample,1.0,"4,6",float(tick)/12.0)
			seen[sprite.frame_coords] = true
			if absf(sprite.position.x-position.x)>5.3 or sprite.position.y>position.y+4.0:
				_fail("a farm animal left its ground/stall bounds: %s" % sample)
				sprite.free()
				return
		sprite.free()
		if seen.size()<16:
			_fail("missing continuous farm animation for %s" % sample)
			return
	print("PASS stationary support across four NPC directions, sixteen-step creature gait and six livestock life cycles")
	quit()
