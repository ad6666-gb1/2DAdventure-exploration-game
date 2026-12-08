extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	if not ResourceLoader.exists("res://src/systems/building/construction.gd"):
		printerr("FAIL: construction module missing")
		quit(1)
		return
	var structure: Script = load("res://src/systems/building/construction.gd")
	var zone: Dictionary = {"width": 30, "height": 30, "buildings": {}, "terrain": {}}
	for x: int in range(5, 11):
		for y: int in range(5, 11):
			if x in [5,10] or y in [5,10]:
				structure.call("install", zone, "wood_wall", Vector2(x * 32 + 16, y * 32 + 16), "", 0)
	structure.call("install", zone, "fern", Vector2(8 * 32 + 16, 8 * 32 + 16), "", 0)
	var enclosed: float = structure.call("room_bonus", zone, Vector2i(8, 8))
	var outdoors: float = structure.call("room_bonus", zone, Vector2i(2, 2))
	if enclosed < 0.05 or enclosed > 0.25 or outdoors != 0.0:
		printerr("FAIL: closed 4x4 room and open field must differ: ", enclosed, "/", outdoors)
		quit(1)
		return
	print("PASS home: enclosed room and exterior")
	quit()
