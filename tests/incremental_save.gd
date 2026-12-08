extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var saves: Node = root.get_node("SaveManager")
	var path: String = "user://incremental-check.save"
	var start: Dictionary = {"clock":{"day":1},"players":{"a":{"gold":50},"b":{"gold":30}},"zones":{"home":{"cells":{"6,5":"stone","7,5":"wood"}}}}
	var newer: Dictionary = start.duplicate(true)
	newer.players.a.gold = 73
	newer.zones.home.cells.erase("7,5")
	var fresh: String = path + str(Time.get_ticks_usec())
	if saves.call("write_world",start,fresh)!=OK or saves.call("write_world",newer,fresh)!=OK:
		printerr("FAIL: incremental save could not write")
		quit(1)
		return
	var restored: Dictionary = saves.call("read_world",fresh)
	var file: FileAccess = FileAccess.open_compressed(fresh,FileAccess.READ,FileAccess.COMPRESSION_DEFLATE)
	var encoded: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	if restored!=JSON.parse_string(JSON.stringify(newer)) or int(encoded.schema_version)<2 or encoded.get("journal",[]).size()!=1:
		printerr("FAIL: expected incremental revision and exact deletion/restoration: ",restored," / ",encoded)
		quit(1)
		return
	var legacy: String = fresh+".legacy"
	file = FileAccess.open_compressed(legacy,FileAccess.WRITE,FileAccess.COMPRESSION_DEFLATE)
	file.store_string(JSON.stringify({"schema_version":1,"world":start}))
	file.close()
	if saves.call("read_world",legacy)!=JSON.parse_string(JSON.stringify(start)):
		printerr("FAIL: version 1 saves do not migrate")
		quit(1)
		return
	var background: String = fresh+".background"
	var queued: Dictionary = start.duplicate(true)
	saves.call("queue_world",queued,background)
	queued.players.a.gold = 61
	if saves.call("read_world",background).get("players",{}).get("a",{}).get("gold")!=50:
		printerr("FAIL: autosave must snapshot containers before the simulation mutates them")
		quit(1)
		return
	saves.call("queue_world",queued,background)
	saves.call("queue_world",newer,background)
	if saves.call("write_world",start,background)!=OK or saves.call("read_world",background)!=JSON.parse_string(JSON.stringify(start)):
		printerr("FAIL: a background save overwrote the later explicit save")
		quit(1)
		return
	DirAccess.remove_absolute(background)
	DirAccess.remove_absolute(fresh)
	DirAccess.remove_absolute(legacy)
	print("PASS incremental saves, older files, isolated background snapshots and explicit save ordering")
	quit()

