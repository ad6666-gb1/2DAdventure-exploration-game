extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var saves: Node = root.get_node("SaveManager")
	if not saves.has_method("slot_path") or not saves.has_method("archive_slot"):
		_fail("named save slots and archive operations are missing")
		return
	if "--legacy-archive" in OS.get_cmdline_user_args():
		await _legacy_archive(saves)
		return
	var first: String = saves.call("new_slot")
	var home: Dictionary = {"id":"home_island","terrain":{}}
	var one: Dictionary = {"slot_title":"灰帆试档","seed":111,"clock":{"day":1},"zones":{"home_island":home}}
	var two: Dictionary = {"slot_title":"潮汐试档","seed":222,"clock":{"day":4},"zones":{"home_island":home}}
	if first.is_empty() or not saves.call("slot_path","../profile").is_empty() or saves.call("_recovery_path","user://island.save")=="user://island.save.bak":
		_fail("slot names must map to distinct safe paths")
		return
	if saves.call("write_world",one,first)!=OK:
		_fail("the first save could not be written")
		return
	var second: String = saves.call("new_slot")
	var first_id: String = saves.call("slot_id",first)
	var second_id: String = saves.call("slot_id",second)
	if first_id==second_id or saves.call("write_world",two,second)!=OK:
		_fail("two independent saves could not be written")
		return
	var updated: Dictionary = one.duplicate(true)
	updated.clock.day = 2
	saves.call("queue_world",updated,first)
	if saves.call("read_world",first).clock.day!=2 or saves.call("read_world",second).seed!=222:
		_fail("read must flush pending changes for that slot and keep the other unchanged")
		return
	var file: FileAccess = FileAccess.open(first,FileAccess.WRITE)
	file.store_string("broken compressed payload")
	file.close()
	if saves.call("read_world",first).seed!=111:
		_fail("a damaged primary did not recover its earlier readable snapshot")
		return
	saves.call("queue_world",updated,first)
	if saves.call("archive_slot",first_id)!=OK or not saves.call("read_world",first).is_empty() or saves.call("read_world",second).seed!=222:
		_fail("deleting a queued slot must neither resurrect it nor affect the second world")
		return
	var rows: Array = saves.call("slots")
	if not rows.any(func(row: Dictionary) -> bool: return row.id==second_id and row.title=="潮汐试档" and int(row.day)==4):
		_fail("slot listing omitted its name and day")
		return
	if not await _interface(saves):
		return
	print("PASS independent slots, pending saves, damaged-primary recovery and safe slot deletion")
	quit()

func _legacy_archive(saves: Node) -> void:
	var primary: String = saves.call("slot_path","legacy")
	var backup: String = primary+".bak"
	var archive_root: String = "user://deleted-saves"
	if saves.call("_exists",primary) or FileAccess.file_exists(archive_root) or DirAccess.dir_exists_absolute(archive_root):
		_fail("the blocked archive fixture requires a fresh profile")
		return
	if saves.call("write_world",{"seed":101},primary)!=OK or saves.call("write_world",{"seed":102},backup)!=OK:
		_fail("could not write an old save and a distinct legacy backup")
		return
	var hashes: Array[String] = [FileAccess.get_sha256(primary),FileAccess.get_sha256(backup)]
	var obstruction: FileAccess = FileAccess.open(archive_root,FileAccess.WRITE)
	if obstruction==null:
		_fail("could not block the normal archive path")
		return
	obstruction.store_string("existing file")
	obstruction.close()
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get("ui")
	var rows: Array = saves.call("slots")
	ui.call("_delete_save_dialog",rows[0],{})
	var footer: HBoxContainer = ui.get("footer")
	var confirm: Button = footer.get_child(-1)
	confirm.pressed.emit()
	var feedback: Label = ui.get("modal_status")
	if ui.get("panel")!="saves" or not feedback.text.begins_with("已归档 · deleted-legacy-"):
		_fail("a blocked archive directory prevented title-menu deletion: "+feedback.text)
		return
	if not saves.call("read_world",primary).is_empty() or not saves.call("slots").is_empty() or FileAccess.get_file_as_string(archive_root)!="existing file":
		_fail("the old slot remains visible or the archive obstacle was changed")
		return
	for name: String in DirAccess.get_files_at("user://"):
		var hash: String = FileAccess.get_sha256("user://"+name)
		hashes.erase(hash)
	if not hashes.is_empty():
		_fail("the archived primary and backup must both remain byte-identical")
		return
	print("PASS legacy archive with a blocked directory, including the original backup")
	quit()

func _interface(saves: Node) -> bool:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get("ui")
	ui.call("open_saves")
	if ui.get("panel")!="saves":
		_fail("the title did not open its save manager")
		return false
	main.call("_start","solo",{"name":"档案验收","world_name":"第一家园","new_slot":true,"enable_raid":false,"legacy_fixture":true})
	var first: String = str(ui.get("current_save"))
	main.call("_start","solo",{"name":"档案验收","world_name":"第二家园","new_slot":true,"enable_raid":false,"legacy_fixture":true})
	var second: String = str(ui.get("current_save"))
	if first.is_empty() or second==first or saves.call("read_world",saves.call("slot_path",first)).slot_title!="第一家园":
		_fail("creating a game replaces an existing save")
		return false
	main.call("_saved_game_action","save_load",{"slot":first})
	if ui.get("current_save")!=first or main.get("session").get("slot_title")!="第一家园":
		_fail("loading the first world from the second did not switch active files")
		return false
	main.call("_saved_game_action","save_as",{"title":"另存成果"})
	var copy: String = str(ui.get("current_save"))
	if copy in [first,second] or ui.get("panel")!="saves":
		_fail("Save As did not make an independent active copy")
		return false
	main.call("_saved_game_action","save_delete",{"slot":copy})
	if ui.get("mode")!="menu" or not saves.call("read_world",saves.call("slot_path",copy)).is_empty():
		_fail("deleting the active file did not return to the title without resurrecting it")
		return false
	main.queue_free()
	await process_frame
	return true

func _fail(reason: String) -> void:
	printerr("FAIL save slots: ",reason)
	quit(1)
