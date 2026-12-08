extends Node

const SCHEMA_VERSION: int = 2
const DEFAULT_SLOT: String = "user://island.save"
const MAX_SIZE: int = 32 * 1024 * 1024
const MAX_REVISIONS: int = 6
var waiting: Dictionary = {}
var writer: Thread
var writing_path: String = ""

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
	writing_path = ""

func write_world(world: Dictionary, path: String = DEFAULT_SLOT) -> Error:
	flush_queued_writes()
	return _write_world(world,path)

func _write_world(world: Dictionary,path: String) -> Error:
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
	return DirAccess.rename_absolute(pending, path)

func read_world(path: String = DEFAULT_SLOT) -> Dictionary:
	if writing_path==path or waiting.has(path):
		flush_queued_writes()
	return _materialize(_read_envelope(path))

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

