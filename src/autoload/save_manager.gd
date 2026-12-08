extends Node

const SCHEMA_VERSION: int = 2
const DEFAULT_SLOT: String = "user://island.save"
const SLOT_DIRECTORY: String = "user://saves"
const ARCHIVE_DIRECTORY: String = "user://deleted-saves"
const MAX_SIZE: int = 32 * 1024 * 1024
const MAX_REVISIONS: int = 6
var waiting: Dictionary = {}
var writer: Thread
var writing_path: String = ""
var archive_location: String = ""

signal write_failed(path: String, status: int)

func slot_path(id: String) -> String:
	if id=="legacy":
		return DEFAULT_SLOT
	var number: String = id.trim_prefix("realm-")
	if not id.begins_with("realm-") or not number.is_valid_int() or int(number)<1 or str(int(number))!=number:
		return ""
	return SLOT_DIRECTORY.path_join(id+".save")

func slot_id(path: String) -> String:
	if path==DEFAULT_SLOT:
		return "legacy"
	var id: String = path.get_file().get_basename()
	return id if slot_path(id)==path else ""

func slots() -> Array[Dictionary]:
	var paths: Dictionary = {}
	if _exists(DEFAULT_SLOT):
		paths[DEFAULT_SLOT] = true
	var items: PackedStringArray = DirAccess.get_files_at(SLOT_DIRECTORY) if DirAccess.dir_exists_absolute(SLOT_DIRECTORY) else PackedStringArray()
	for file: String in items:
		var path: String = SLOT_DIRECTORY.path_join(file.trim_suffix(".bak"))
		if not slot_id(path).is_empty() and _exists(path):
			paths[path] = true
	var result: Array[Dictionary] = []
	for path: String in paths:
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path+".info")) if FileAccess.file_exists(path+".info") else null
		if not meta is Dictionary:
			meta = _summary(read_world(path))
		var saved: Dictionary = meta
		saved.id = slot_id(path)
		saved.path = path
		saved.modified = maxi(FileAccess.get_modified_time(path),FileAccess.get_modified_time(_recovery_path(path)))
		result.append(saved)
	result.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
		return a.modified>b.modified if a.modified!=b.modified else str(a.id)<str(b.id))
	return result

func new_slot() -> String:
	var index: int = 1
	while true:
		var path: String = slot_path("realm-%d" % index)
		if not _exists(path) and not waiting.has(path) and writing_path!=path:
			return path
		index += 1
	return ""

func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(_recovery_path(path)) or FileAccess.file_exists(path+".bak")

func _recovery_path(path: String) -> String:
	# Older versions used island.save.bak to preserve a different world during new-game creation.
	return path+(".recovery" if path==DEFAULT_SLOT else ".bak")

func directory_path() -> String:
	return ProjectSettings.globalize_path("user://")

func archive_slot(id: String) -> Error:
	archive_location = ""
	var path: String = slot_path(id)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	flush_queued_writes()
	if not _exists(path):
		return ERR_DOES_NOT_EXIST
	var archive_id: String = "%s-%s" % [id,Crypto.new().generate_random_bytes(8).hex_encode()]
	var folder: String = ARCHIVE_DIRECTORY.path_join(archive_id)
	if not DirAccess.dir_exists_absolute(ARCHIVE_DIRECTORY):
		DirAccess.make_dir_absolute(ARCHIVE_DIRECTORY)
	var archive_prefix: String = ""
	if not DirAccess.dir_exists_absolute(ARCHIVE_DIRECTORY) or DirAccess.make_dir_absolute(folder)!=OK:
		# Keep a recoverable archive even when the profile cannot create subdirectories.
		folder = "user://"
		archive_prefix = "deleted-%s-" % archive_id
	var moved: Dictionary = {}
	for suffix: String in [".info.tmp",".bak.tmp",".recovery.tmp",".tmp",".info",".bak",".recovery",""]:
		var source: String = path+suffix
		if not FileAccess.file_exists(source):
			continue
		var destination: String = folder.path_join(archive_prefix+source.get_file())
		var status: Error = ERR_ALREADY_EXISTS if FileAccess.file_exists(destination) or DirAccess.dir_exists_absolute(destination) else DirAccess.rename_absolute(source,destination)
		if status!=OK:
			for prior: String in moved:
				if FileAccess.file_exists(prior) or DirAccess.rename_absolute(moved[prior],prior)!=OK:
					push_warning("Could not restore %s from %s" % [prior,moved[prior]])
			if archive_prefix.is_empty():
				DirAccess.remove_absolute(folder)
			return status
		moved[source] = destination
	archive_location = folder.trim_prefix("user://")+"/" if archive_prefix.is_empty() else archive_prefix+"*"
	return OK

func _process(_delta: float) -> void:
	if writer!=null and not writer.is_alive():
		_join_writer()
	_start_writer()

func _exit_tree() -> void:
	flush_queued_writes()

func queue_world(world: Dictionary,path: String=DEFAULT_SLOT) -> void:
	# The simulation keeps changing its containers while the worker serializes.
	waiting[path] = world.duplicate(true)
	_start_writer()

func flush_queued_writes() -> void:
	while writer!=null or not waiting.is_empty():
		if writer!=null:
			_join_writer()
		_start_writer()

func _start_writer() -> void:
	if writer!=null or waiting.is_empty():
		return
	writing_path = waiting.keys()[0]
	var snapshot: Dictionary = waiting[writing_path]
	waiting.erase(writing_path)
	writer = Thread.new()
	if writer.start(_write_world.bind(snapshot,writing_path),Thread.PRIORITY_LOW)!=OK:
		var error: Error = _write_world(snapshot,writing_path)
		writer = null
		_report_write(error)

func _join_writer() -> void:
	var status: Error = int(writer.wait_to_finish())
	writer = null
	_report_write(status)

func _report_write(status: Error) -> void:
	if status!=OK:
		push_warning("Background save failed for %s: %s" % [writing_path,error_string(status)])
		write_failed.emit(writing_path,status)
	writing_path = ""

func write_world(world: Dictionary, path: String = DEFAULT_SLOT) -> Error:
	flush_queued_writes()
	return _write_world(world,path)

func _write_world(world: Dictionary,path: String) -> Error:
	var folder: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if folder!=OK:
		return folder
	var previous: Dictionary = _read_envelope(path)
	var envelope: Dictionary = {"schema_version": SCHEMA_VERSION, "world": world, "journal": []}
	if previous.get("schema_version")==SCHEMA_VERSION:
		var old_world: Dictionary = _materialize(previous)
		var changes: Array[Dictionary] = []
		_diff(old_world,world,[],changes)
		if changes.is_empty() and not old_world.is_empty():
			return OK
		if not old_world.is_empty() and previous.journal.size()<MAX_REVISIONS and JSON.stringify(changes).length()<160000:
			envelope.world = previous.world
			envelope.journal = previous.journal
			envelope.journal.append(changes)
	var json: PackedByteArray = JSON.stringify(envelope).to_utf8_buffer()
	if json.size() > MAX_SIZE and not envelope.journal.is_empty():
		envelope.world = world
		envelope.journal = []
		json = JSON.stringify(envelope).to_utf8_buffer()
	if json.size() > MAX_SIZE:
		return ERR_OUT_OF_MEMORY
	var pending: String = path + ".tmp"
	var file: FileAccess = FileAccess.open_compressed(pending, FileAccess.WRITE, FileAccess.COMPRESSION_DEFLATE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(json)
	file.flush()
	var result: Error = file.get_error()
	file.close()
	if result != OK:
		return result
	if not slot_id(path).is_empty() and not _materialize(previous).is_empty():
		var backup: String = _recovery_path(path)
		var recovery: Error = DirAccess.copy_absolute(path,backup+".tmp")
		if recovery!=OK:
			return recovery
		recovery = DirAccess.rename_absolute(backup+".tmp",backup)
		if recovery!=OK:
			return recovery
	result = DirAccess.rename_absolute(pending,path)
	if result==OK and not slot_id(path).is_empty():
		var meta: FileAccess = FileAccess.open(path+".info.tmp",FileAccess.WRITE)
		if meta!=null:
			meta.store_string(JSON.stringify(_summary(world)))
			meta.close()
			DirAccess.rename_absolute(path+".info.tmp",path+".info")
	return result

func read_world(path: String = DEFAULT_SLOT) -> Dictionary:
	if writing_path==path or waiting.has(path):
		flush_queued_writes()
	var world: Dictionary = _materialize(_read_envelope(path))
	if world.is_empty():
		world = _materialize(_read_envelope(_recovery_path(path)))
	if world.is_empty() and path==DEFAULT_SLOT:
		world = _materialize(_read_envelope(path+".bak"))
	return world

func _summary(world: Dictionary) -> Dictionary:
	return {"title":str(world.get("slot_title","灰帆岛旧档" if not world.is_empty() else "无法读取的存档")),
		"day":int(world.get("clock",{}).get("day",0)),"seed":int(world.get("seed",0))}

func _read_envelope(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_DEFLATE)
	if file == null or file.get_length() > MAX_SIZE:
		return {}
	var envelope: Variant = JSON.parse_string(file.get_buffer(file.get_length()).get_string_from_utf8())
	if not envelope is Dictionary or not envelope.get("world") is Dictionary:
		return {}
	var version: int = int(envelope.get("schema_version",0))
	if version==1:
		return envelope
	if version!=SCHEMA_VERSION or not envelope.get("journal") is Array or envelope.journal.size()>MAX_REVISIONS:
		return {}
	return envelope

func _materialize(envelope: Dictionary) -> Dictionary:
	if envelope.is_empty():
		return {}
	var world: Dictionary = envelope.world.duplicate(true)
	for revision: Variant in envelope.get("journal",[]):
		if not revision is Array:
			return {}
		for change: Variant in revision:
			if not change is Dictionary or not change.get("path") is Array:
				return {}
			var path: Array = change.path
			if path.is_empty() or not path.all(func(key: Variant) -> bool: return key is String):
				return {}
			var target: Dictionary = world
			for index: int in range(path.size()-1):
				var subtree: Variant = target.get(path[index])
				if not subtree is Dictionary:
					return {}
				target = subtree
			match str(change.get("op","")):
				"set":
					var value: Variant = change.get("value")
					target[path.back()] = value.duplicate(true) if value is Dictionary or value is Array else value
				"erase":
					target.erase(path.back())
				_:
					return {}
	return world

func _diff(old: Dictionary, updated: Dictionary, prefix: Array, changes: Array[Dictionary]) -> void:
	for key: String in old:
		if not updated.has(key):
			changes.append({"op":"erase","path":prefix + [key]})
	for key: String in updated:
		var value: Variant = updated[key]
		if not old.has(key):
			changes.append({"op":"set","path":prefix + [key],"value":value})
		elif old[key]!=value:
			if value is Dictionary and old[key] is Dictionary and prefix.size()<4:
				_diff(old[key],value,prefix + [key],changes)
			else:
				changes.append({"op":"set","path":prefix + [key],"value":value})

func profile_id() -> String:
	var path: String = "user://profile.txt"
	if FileAccess.file_exists(path):
		var existing: String = FileAccess.get_file_as_string(path).strip_edges()
		if existing.length() == 32 and existing.is_valid_hex_number():
			return existing
	var created: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(created)
	return created

