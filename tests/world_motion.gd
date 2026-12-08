extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var motion: RefCounted = load("res://src/ui/world_motion.gd").new()
	var samples: Dictionary = {"hero":{"x":100.0,"y":150.0},"hare":{"x":34.0,"y":58.0}}
	motion.capture("home",[samples])
	samples.hero.x = 102.0
	samples.hare.y = 61.0
	motion.capture("home",[samples])
	var valid: bool = true
	valid = valid and motion.locate("home","hero",Vector2(102,150),0.25).is_equal_approx(Vector2(100.5,150))
	valid = valid and motion.locate("home","hare",Vector2(34,61),0.75).is_equal_approx(Vector2(34,60.25))
	valid = valid and motion.locate("other","hero",Vector2(42,42),0.25)==Vector2(42,42)
	samples.hero.x = 500.0
	valid = valid and motion.locate("home","hero",Vector2(500,150),0.25)==Vector2(500,150)
	motion.capture("home",[samples])
	valid = valid and motion.locate("home","hero",Vector2(500,150),0.25)==Vector2(500,150)
	motion.capture("meadow",[samples])
	valid = valid and motion.locate("meadow","hare",Vector2(34,61),0.0)==Vector2(34,61)
	motion.capture("meadow",[{}])
	valid = valid and motion.locate("meadow","hare",Vector2(60,60),0.5)==Vector2(60,60)
	if valid:
		print("PASS interpolated player and creature contacts, with safe travel, spawn and removal")
	else:
		printerr("FAIL incorrect interpolation or contact across a discontinuity")
	quit(0 if valid else 1)
