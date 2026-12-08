extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	session.set("active_slot","user://sleep-test.save")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"day_duration_sec":300,"enable_raid":false})
	session.call("begin",rules,12089)
	var first: Dictionary = session.call("add_player","first","岛主")
	var second: Dictionary = session.call("add_player","second","访客")
	var time: Node = root.get_node("TimeManager")
	var bed: Dictionary = {"x":752.0,"y":784.0}
	for p: Dictionary in [first,second]:
		p.x = 752.0
		p.y = 816.0
	session.call("command","first","interact",bed)
	session.call("tick",0.08)
	if time.get("day")!=1 or time.get("ready_leases").size()!=1:
		printerr("FAIL a partial quorum must not skip the night")
		quit(1)
		return
	session.call("command","second","interact",bed)
	session.call("tick",0.08)
	if time.get("day")!=2 or time.call("clock")!="06:00" or first.sleeping or second.sleeping:
		printerr("FAIL full quorum must end the night for both players")
		quit(1)
		return
	time.set("elapsed",1199.0)
	session.call("tick",1.0)
	session.call("tick",10.0)
	if float(first.stamina_cap)!=75 or float(second.stamina_cap)!=75 or time.get("day")!=3:
		printerr("FAIL forced sleep stamina and calendar")
		quit(1)
		return
	var restored: Dictionary = root.get_node("SaveManager").call("read_world","user://sleep-test.save")
	if restored.get("clock",{}).get("day",0)!=3 or restored.get("players",{}).size()!=2:
		printerr("FAIL last day and both players must be persisted")
		quit(1)
		return
	print("PASS sleep quorum, countdown, stamina penalty, two-player save")
	quit()

