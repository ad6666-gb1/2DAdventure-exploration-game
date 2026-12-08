extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor: Node2D = load("res://src/ui/avatar_sprite.gd").new()
	root.add_child(actor)
	var row: Dictionary = {"x":0.0,"y":0.0,"dx":1.0,"dy":0.0,"action":"walk"}
	for tick: int in range(20):
		actor.call("present",row,1.0/60.0)
	if actor.get("pose")!="idle":
		printerr("FAIL a blocked actor is still walking in place")
		quit(1)
		return
	for tick: int in range(1,34):
		row.x = tick*1.5
		actor.call("present",row,1.0/60.0)
	if actor.get("pose")!="walk" or actor.get("heading")!=3:
		printerr("FAIL walking actor did not face its movement")
		quit(1)
		return
	var phase: float = actor.get("phase")
	row.action = "run"
	row.x += 2.0
	actor.call("present",row,1.0/60.0)
	if actor.get("pose")!="run" or actor.get("phase")<=phase:
		printerr("FAIL walk-to-run restarted the gait")
		quit(1)
		return
	for tick: int in range(20):
		actor.call("present",row,1.0/60.0)
	if actor.get("pose")!="idle" or float(actor.get("gait"))>0.05:
		printerr("FAIL releasing or blocking movement did not settle to a stable stance")
		quit(1)
		return
	row.x += 240.0
	actor.call("present",row,1.0/60.0)
	if actor.get("pose")!="idle" or actor.position.x!=float(row.x):
		printerr("FAIL teleport was animated as a step")
		quit(1)
		return
	var gait: Script = load("res://src/ui/avatar_gait.gd")
	for portion: float in [0.04,0.14,0.24,0.39,0.51]:
		var displacement: float = 54.0*portion
		var foot: Vector2 = gait.call("foot",portion,54.0,5.0)
		if not is_equal_approx(displacement+foot.x,54.0*0.58*0.5) or not is_zero_approx(foot.y):
			printerr("FAIL the supporting foot slid during its stance")
			quit(1)
			return
	if gait.call("direction_of",Vector2(1.0,1.0),3)!=3 or gait.call("direction_of",Vector2(1.0,1.0),0)!=0:
		printerr("FAIL a diagonal movement changes direction on the boundary")
		quit(1)
		return
	var original: Dictionary = AvatarArt.DEFAULT.duplicate()
	var custom: Dictionary = original.duplicate()
	custom.merge({"hair":4,"gender":1,"outfit":3,"skin":2,"outfit_color":2,"accessory":3},true)
	var normal: Texture2D = AvatarArtwork.figure(original,0,"")
	var changed: Texture2D = AvatarArtwork.figure(custom,0,"")
	if normal==null or changed==null or normal.get_size()!=changed.get_size() or changed==normal:
		printerr("FAIL customised artwork no longer uses a complete, aligned character canvas")
		quit(1)
		return
	for view: int in range(3):
		var cel: Texture2D = AvatarArtwork.figure(custom,view,"")
		var boots: Vector2 = AvatarArtwork.soles(AvatarArtwork.figure_name(custom,view,""))
		if cel==null or Vector2i(cel.get_size())!=AvatarArtwork.SIZE or boots.x>=boots.y:
			printerr("FAIL walking model is missing an entire figure or its two boot bearings")
			quit(1)
			return
		for side: int in range(2):
			var heel: Vector2 = Vector2(-2.1,-1.2)
			var toe: Vector2 = Vector2(2.8,0.0)
			for frame: int in range(32):
				var step: float = float(frame)/32.0+side*.5
				var travel: Vector2 = IslanderStride.sole_motion(step,39.0,5.3,view)
				var pitch: float = IslanderStride.boot_pitch(step,false) if view==2 else 0.0
				var fit: Dictionary = IslanderStride.leg_chain(0.0,side,view,travel,pitch,1.0)
				var before: float = heel.distance_to(toe)
				var after: float = IslanderStride.leg_point(heel,fit).distance_to(IslanderStride.leg_point(toe,fit))
				if not is_equal_approx(before,after):
					printerr("FAIL the painted boot changed size over a complete stride")
					quit(1)
					return
	var monster: EncounterMotion = EncounterMotion.new()
	var foe: Dictionary = {"action":"warn","target_x":0.0,"target_y":-20.0,"x":0.0,"y":0.0}
	monster.advance(foe,Vector2.ZERO,0.03,60.0,55.0)
	if monster.pose!="warn" or monster.heading!=1:
		printerr("FAIL enemies must telegraph toward the actual target")
		quit(1)
		return
	foe.action = "attack"
	monster.advance(foe,Vector2.ZERO,0.03,60.0,55.0)
	foe.action = "idle"
	monster.advance(foe,Vector2.ZERO,0.10,60.0,55.0)
	if monster.pose!="attack":
		printerr("FAIL a network snapshot interrupted the attack's follow-through")
		quit(1)
		return
	print("PASS wall stop, travel-driven gait, heading, walk/run phase, teleport, planted foot and fixed boot size")
	quit()
