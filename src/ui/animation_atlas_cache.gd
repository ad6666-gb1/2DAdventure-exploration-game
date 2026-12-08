class_name AnimationAtlasCache
extends RefCounted

const STORAGE_LIMIT: int = 160 * 1024 * 1024
const CONCURRENT: int = 2
const LOOKAHEAD: int = 40
var residents: Dictionary = {}
var order: Dictionary = {}
var pending: Dictionary = {}
var active: Dictionary = {}
var missing: Dictionary = {}
var bytes: int = 0
var clock: int = 0

func request(path: String,priority: int=0) -> Texture2D:
	if residents.has(path):
		if priority>0:
			touch(path)
		return residents[path]
	if not active.has(path) and not missing.has(path):
		pending[path] = maxi(priority,int(pending.get(path,-1)))
	return null

func touch(path: String) -> void:
	if residents.has(path):
		clock += 1
		order[path] = clock

func step() -> void:
	for path: String in active.keys():
		var state: int = ResourceLoader.load_threaded_get_status(path)
		if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		active.erase(path)
		var texture: Texture2D = ResourceLoader.load_threaded_get(path) as Texture2D if state==ResourceLoader.THREAD_LOAD_LOADED else null
		if texture==null:
			missing[path] = true
		else:
			clock += 1
			order[path] = clock
			residents[path] = texture
			bytes += _allocation(texture)
			while bytes>STORAGE_LIMIT and residents.size()>1:
				_evict_oldest()
		# Only publish one decoded atlas per render frame.
		break
	while active.size()<CONCURRENT and not pending.is_empty():
		var path: String = _next()
		pending.erase(path)
		if ResourceLoader.exists(path,"Texture2D") and ResourceLoader.load_threaded_request(path,"Texture2D")==OK:
			active[path] = true
		else:
			missing[path] = true
	if pending.size()>LOOKAHEAD:
		for path: String in pending.keys():
			if pending.size()<=LOOKAHEAD:
				break
			if int(pending[path])<=0:
				pending.erase(path)

func clear_lookahead() -> void:
	pending.clear()

func take(path: String) -> Texture2D:
	var texture: Texture2D = residents.get(path)
	if texture!=null:
		bytes -= _allocation(texture)
		residents.erase(path)
		order.erase(path)
	return texture

func shutdown() -> void:
	pending.clear()
	for path: String in active:
		var state: int = ResourceLoader.load_threaded_get_status(path)
		if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS or state==ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(path)
	active.clear()

func _next() -> String:
	var chosen: String = ""
	var score: int = -1
	for path: String in pending:
		if int(pending[path])>score:
			chosen = path
			score = int(pending[path])
	return chosen

func _evict_oldest() -> void:
	var chosen: String = ""
	var oldest: int = clock+1
	for path: String in order:
		if int(order[path])<oldest:
			oldest = int(order[path])
			chosen = path
	take(chosen)

func _allocation(texture: Texture2D) -> int:
	return texture.get_width()*texture.get_height()*4
