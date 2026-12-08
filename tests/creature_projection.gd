extends SceneTree

const HEADINGS: Array[Vector2] = [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(EncounterMotion.PROJECTION))
	if not metadata is Dictionary or metadata.size()!=40:
		_fail("the creature rig must publish a calibrated stride for all 40 designs")
		return
	var catalogue: Node = root.get_node("ConfigDB")
	var differences: int = 0
	for record: Dictionary in catalogue.call("rows","enemies"):
		var kind: String = str(record.id)
		var views: Array = metadata.get(kind,[])
		if views.size()!=4:
			_fail("%s has no four-direction rig stride data" % kind)
			return
		if not is_equal_approx(float(views[0][0]),float(views[3][0])):
			differences += 1
		for heading: int in range(4):
			for running: bool in [false,true]:
				var art_stride: float = EncounterMotion.step_art_distance(kind,heading,running)
				if art_stride<6.0 or art_stride>82.0:
					_fail("implausible authored stride for %s in heading %d" % [kind,heading])
					return
				var height: float = WorldArt.enemy_height(record)
				var stride: float = height*art_stride/EncounterMotion.DRAW_HEIGHT
				var motion: EncounterMotion = EncounterMotion.new()
				motion.heading = heading
				var expected: String = "run" if running else "walk"
				var attained: Dictionary = {}
				for index: int in range(EncounterMotion.FRAMES):
					var step: float = stride/float(EncounterMotion.FRAMES)
					motion.advance({"action":expected,"kind":kind},HEADINGS[heading]*step,step/64.0,64.0,height)
					attained[motion.frame] = true
					if motion.heading!=heading or motion.pose!=expected:
						_fail("live frame heading or mode differs from its own projected atlas")
						return
				if attained.size()<11 or minf(motion.phase,1.0-motion.phase)>.006:
					_fail("one covered world stride fails to close the projected pose cycle for %s/%d %s: %d frames, phase %.4f" % [kind,heading,expected,attained.size(),motion.phase])
					return
	if differences<12:
		_fail("occluded legs and profile stride should vary with their source artwork")
		return
	print("PASS all 40 creatures use their own projected stride in four headings, and one world stride closes a complete 16-frame cycle")
	quit(0)

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)
