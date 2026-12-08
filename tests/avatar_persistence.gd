extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var art: Script = load("res://src/ui/avatar_art.gd")
	var designs: Dictionary = {}
	for row: Dictionary in root.get_node("ConfigDB").call("rows","npcs"):
		if row.type=="order":
			continue
		var look: Dictionary = art.call("npc_style",str(row.id))
		designs[JSON.stringify(look)]=true
	if designs.size()!=18:
		printerr("FAIL all 18 live islanders must have distinct looks under the same sprite renderer")
		quit(1)
		return
	var world: Node = load("res://src/core/world_session.gd").new()
	root.add_child(world)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	world.set("active_slot","user://appearance-qa.save")
	world.call("begin",rules,129113)
	var player: Dictionary = world.call("add_player","model","灰帆岛客",{"gender":1,"outfit":4,"hair":3})
	if int(player.appearance.gender)!=1 or int(player.appearance.outfit)!=4:
		printerr("FAIL selected look must be applied to new players")
		quit(1)
		return
	world.call("command","model","appearance",{"style":{"gender":0,"face":2,"hair":4,"skin":3,"eyes":99,"outfit":5}})
	var payload: Dictionary = world.call("viewport_state","model")
	if int(payload.actors.model.appearance.eyes)!=3 or int(payload.actors.model.appearance.hair)!=4 or int(payload.self.appearance.face)!=2:
		printerr("FAIL appearance was not normalized or included in the network view")
		quit(1)
		return
	world.call("save")
	var saved: Dictionary = root.get_node("SaveManager").call("read_world","user://appearance-qa.save")
	world.call("begin",rules,129113,saved)
	var restored: Dictionary = world.call("add_player","model","灰帆岛客")
	if int(restored.appearance.skin)!=3 or int(restored.appearance.outfit)!=5:
		printerr("FAIL avatar appearance was not restored with the player")
		quit(1)
		return
	print("PASS customizable sex, facial features and outfit, network appearance and save restoration")
	quit(0)

