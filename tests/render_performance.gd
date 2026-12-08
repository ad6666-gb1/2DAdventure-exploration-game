extends SceneTree

const SEED: int = 49831
const WARMUP: int = 60
const SAMPLES: int = 180
var session: Node
var painter: Node
var database: Node
var maps: Node
var player: Dictionary
var output: String

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var options: PackedStringArray = OS.get_cmdline_user_args()
	if options.is_empty() or DisplayServer.get_name()=="headless":
		printerr("FAIL render performance needs a real renderer and a report path")
		quit(1)
		return
	output = options[0]
	DisplayServer.window_set_size(Vector2i(1920,1080))
	database = root.get_node("ConfigDB")
	maps = root.get_node("ZoneManager")
	session = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false,"day_duration_sec":1440})
	session.call("begin",rules,SEED)
	player = session.call("add_player","frame-test","巡检旅人")
	painter = load("res://src/ui/world_view.gd").new()
	root.add_child(painter)
	painter.set("local_id",player.id)
	await process_frame
	var report: Dictionary = {"resolution":[root.size.x,root.size.y],"adapter":RenderingServer.get_video_adapter_name(),"cases":{}}
	report.cases["home_market"] = await _measure("home_market")
	for index: int in range(7):
		var guest: Dictionary = session.call("add_player","peer%d" % index,"旅人%d" % index)
		guest.appearance = _appearance(index+1)
	report.cases["eight_travelers"] = await _measure("eight_travelers")
	var zone: Dictionary = load("res://src/core/world_map.gd").call("generate","winter",SEED,1,1)
	zone.props.clear()
	var areas: Dictionary = maps.get("zones")
	areas[zone.id] = zone
	var combat: RefCounted = session.get("combat")
	var roster: Array = database.call("rows","enemies")
	for index: int in range(28):
		var at: Vector2 = Vector2(zone.width*16.0-150.0+float(index%7)*50.0,zone.height*16.0-90.0+float(index/7)*64.0)
		combat.call("create_enemy",zone,roster[(index*7)%roster.size()].id,at)
	for member: Dictionary in session.get("players").values():
		member.zone = zone.id
	report.cases["winter_encounter"] = await _measure("winter_encounter")
	var save_at: int = Time.get_ticks_usec()
	session.set("active_slot","user://render-performance.save")
	var status: int = session.call("save")
	report.direct_save_ms = (Time.get_ticks_usec()-save_at)*0.001
	if session.has_method("_queue_autosave"):
		player.hp -= 1.0
		save_at = Time.get_ticks_usec()
		session.call("_queue_autosave")
		report.autosave_main_ms = (Time.get_ticks_usec()-save_at)*0.001
		root.get_node("SaveManager").call("flush_queued_writes")
	if status!=OK or not root.get_node("AssetLoader").get("fallback_hits").is_empty():
		printerr("FAIL frame performance scene contains a missing asset or save failure")
		quit(1)
		return
	var file: FileAccess = FileAccess.open(output,FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify(report,"	")+"\n")
	print(JSON.stringify(report))
	print("PASS high-resolution frame benchmark")
	quit()

func _appearance(index: int) -> Dictionary:
	return {"gender":index%2,"hair":index%5,"face":index%3,"eyes":index%3,
		"skin":index%5,"hair_color":index%6,"outfit":index%6,"outfit_color":index%6,"accessory":index%5}

func _measure(scenario: String) -> Dictionary:
	var frame_times: Array[float] = []
	var update_times: Array[float] = []
	var cold: Array[float] = []
	var commands: Array[float] = []
	var step: float = 1.0/60.0
	var zone: Dictionary = maps.get("zones")[player.zone]
	var center := Vector2(zone.width*16.0,zone.height*16.0)
	var enemy_poses: Array[String] = ["walk","run","warn","attack","idle","sleep","eat"]
	for frame: int in range(WARMUP+SAMPLES):
		var timer: int = Time.get_ticks_usec()
		var elapsed: float = float(frame)*step
		var index: int = 0
		for actor: Dictionary in session.get("players").values():
			var heading: float = elapsed*1.25+index*.74
			var p: Vector2 = center+Vector2.from_angle(heading)*Vector2(118+index*12,92+index*5)
			actor.x = p.x
			actor.y = p.y
			actor.dx = -sin(heading)
			actor.dy = cos(heading)
			actor.action = ("walk" if (frame+18*index)%138<77 else "run") if scenario!="home_market" else "idle"
			index += 1
		if scenario=="home_market":
			session.call("tick",step)
		if scenario=="winter_encounter":
			var index_in_zone: int = 0
			for enemy: Dictionary in zone.enemies.values():
				enemy.action = enemy_poses[(floori(frame/28.0)+index_in_zone)%enemy_poses.size()]
				enemy.x = float(enemy.origin_x)+sin(elapsed*1.5+index_in_zone)*30.0
				enemy.y = float(enemy.origin_y)+cos(elapsed*1.5+index_in_zone)*19.0
				index_in_zone += 1
		painter.call("update_view",session.call("viewport_state",player.id),step)
		var updated: int = Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		var completed: int = Time.get_ticks_usec()
		if frame<WARMUP:
			cold.append((completed-timer)*0.001)
		else:
			frame_times.append((completed-timer)*0.001)
			update_times.append((updated-timer)*0.001)
			commands.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	return {"frame_ms":_summary(frame_times),"update_ms":_summary(update_times),"cold_ms":_summary(cold),"draw_calls":_summary(commands)}

func _summary(samples: Array[float]) -> Dictionary:
	samples.sort()
	return {"p50":samples[samples.size()/2],"p95":samples[floori((samples.size()-1)*.95)],
		"p99":samples[floori((samples.size()-1)*.99)],"max":samples.back()}
