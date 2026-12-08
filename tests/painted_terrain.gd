extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var zone: Dictionary = load("res://src/core/world_map.gd").call("generate","home_island",49831,0,1)
	var view: Variant = load("res://src/ui/world_view.gd").new()
	root.add_child(view)
	var bounds: Rect2 = Rect2(Vector2.ZERO,Vector2(zone.width,zone.height)*32.0)
	var terrain: Dictionary = view._founded_terrain(zone,bounds)
	if terrain.get("28,26")!="garden_wet" or terrain.get("31,26")!="garden":
		_fail("established garden lost its wet or dry materials")
		return
	view.painted_terrain.display(zone,terrain)
	var initial: Array = view.painted_terrain.identity.duplicate()
	zone.terrain["10,10"] = "sand"
	view.painted_terrain.display(zone,terrain)
	if initial==view.painted_terrain.identity:
		_fail("changed base terrain did not invalidate the same-zone cache")
		return
	load("res://src/systems/building/construction.gd").call("install",zone,"stone_floor",Vector2(1008,848),"",0)
	zone.terrain["28,26"] = "hazard"
	zone.terrain["29,26"] = "water"
	terrain = view._founded_terrain(zone,bounds)
	if terrain.has("31,26") or terrain.has("28,26") or terrain.has("29,26"):
		_fail("garden brush covered a floor, hazard, or water")
		return
	print("PASS painted wet/dry soil, floor precedence, hazard/water precedence, same-zone cache invalidation")
	quit()

func _fail(reason: String) -> void:
	printerr("FAIL painted terrain: ",reason)
	quit(1)
