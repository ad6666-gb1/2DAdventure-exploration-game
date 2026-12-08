extends SceneTree

const GROUND: Array[String] = ["egg","milk","wool"]

func _initialize() -> void:
	call_deferred("_run")

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)

func _run() -> void:
	for kind: String in LivestockMotion.HEIGHTS:
		var file: String = LivestockMotion.path(kind)
		if not file.begins_with("res://assets/sprites/livestock/authored/"):
			_fail("%s has no complete painted life cycle" % kind)
			return
		var atlas: Texture2D = load(file)
		if atlas==null or atlas.get_size()!=Vector2(LivestockMotion.CELL*Vector2i(16,3)):
			_fail("invalid complete atlas for %s" % kind)
			return
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = atlas
		var states: Dictionary = {}
		var poses: Dictionary = {0:{},1:{},2:{}}
		var art: Image = atlas.get_image()
		if art.is_compressed():
			art.decompress()
		var anchor: Vector2 = Vector2(32,64)
		for tick: int in range(540):
			LivestockMotion.place(sprite,anchor,kind,1.0,"regression",float(tick)/30.0)
			var slot: Vector2i = sprite.frame_coords
			states[slot.y] = true
			var sample: Image = art.get_region(Rect2i(slot*LivestockMotion.CELL,LivestockMotion.CELL))
			var box: Rect2i = sample.get_used_rect()
			if not box.has_area() or box.position.x<=0 or box.position.y<=0 or +					box.end.x>=LivestockMotion.CELL.x or absf(box.end.y-LivestockMotion.BASELINE)>3.0:
				sprite.free()
				_fail("%s %s was clipped or disconnected from its illustrated baseline" % [kind,slot])
				return
			poses[slot.y][hash(sample.get_data())] = true
			if absf(sprite.position.x-anchor.x)>5.25 or (kind not in GROUND and not is_equal_approx(sprite.position.x,anchor.x)):
				sprite.free()
				_fail("the entire %s vignette drifted out of its stall" % kind)
				return
		sprite.free()
		if states.size()!=3 or poses[0].size()!=6 or poses[1].size()!=6 or poses[2].size()!=6:
			_fail("%s did not play all 18 full poses across its three behaviors" % kind)
			return
	print("PASS six authored livestock species, 18 full drawings each, stable feet and enclosure contact")
	quit()
