extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var rig: Script = load("res://src/ui/hero_body_rig.gd")
	var tools: Script = load("res://src/ui/hero_tool_motion.gd")
	var sockets: Array[Vector2] = [Vector2(.765,.747),Vector2(.275,.755),Vector2(.597,.740)]
	var checked: int = 0
	for kind: String in ["axe","pick","hoe","water","plant","fertilize","harvest","hand"]:
		for view: int in range(sockets.size()):
			var wrist_path: Dictionary = {}
			var near_lengths: Array[float] = []
			for step: int in range(33):
				var t: float = float(step)/32.0
				var track: Dictionary = tools.call("sample",kind,t)
				var pose: Dictionary = rig.call("posture",sockets[view],46.85,view,track)
				var arms: Array[Vector3] = pose.pose
				var lengths: Vector2 = pose.lengths
				var at_floor := Vector2(5.0,0.0)
				var floor: Vector2 = rig.call("body_point",at_floor,pose)
				if not is_equal_approx(arms[0].distance_to(arms[1]),lengths.x) or not is_equal_approx(arms[1].distance_to(arms[2]),lengths.y) or floor!=at_floor:
					_fail("A body part stretched or a sole moved for %s in view %d" % [kind,view])
					return
				var elbow: Vector2 = rig.call("orthographic",arms[1])
				var grip: Vector2 = rig.call("orthographic",arms[2])
				near_lengths.append(elbow.distance_to(grip))
				wrist_path[Vector2i(grip*6.0)] = true
				checked+=1
			if wrist_path.size()<20 or near_lengths.max()-near_lengths.min()<.40:
				_fail("The operation lost hand travel or depth for %s in view %d" % [kind,view])
				return
	print("PASS ",checked," articulated tool poses preserve upper/forearm length and ground contact in every view")
	quit()

func _fail(reason: String) -> void:
	printerr("FAIL ",reason)
	quit(1)
