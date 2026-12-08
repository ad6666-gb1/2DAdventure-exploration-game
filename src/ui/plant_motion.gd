class_name PlantMotion
extends RefCounted

const ART: String = "res://assets/sprites/plants/cels/"
const INDEX: String = "res://config/plant_cels.json"
const CELL: Vector2i = Vector2i(128,136)
const BASE: Vector2 = Vector2(64,121)
const FALL_CELL: Vector2i = Vector2i(226,182)
const FALL_BASE: Vector2 = Vector2(82,116)
const FRAMES: int = 6
const WIND: PackedInt32Array = [0,0,1,2,2,3,4,4,5,0]
static var geometry: Dictionary = {}
static var loaded: bool = false

static func stage(proportion: float) -> int:
	return 0 if proportion<=0.34 else (1 if proportion<0.99 else 2)

static func atlas(family: String, id: String) -> String:
	_read_index()
	return ART+"%s_%s.png" % [family,id] if geometry.get(family,{}).has(id) else ""

static func _read_index() -> void:
	if loaded:
		return
	loaded = true
	if FileAccess.file_exists(INDEX):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if data is Dictionary:
			geometry = data

static func wind(clock: float, key: String, broad_stem: bool, contact: float=-1.0) -> int:
	if contact>=0.0:
		return [0,2,3,4,5,0][mini(FRAMES-1,floori(contact*FRAMES))]
	var variety: int = posmod(key.hash(),61)
	var seconds: float = (2.9 if broad_stem else 2.2)+float(variety%9)*.077
	var phase: float = fposmod(clock/seconds+float(variety)/61.0,1.0)
	return WIND[mini(WIND.size()-1,floori(phase*WIND.size()))]

static func place(node: Sprite2D, family: String, id: String, row: int, frame: int, extent: Vector2) -> void:
	_read_index()
	var dimensions: Array = geometry[family][id][row]
	var ink := Vector2(float(dimensions[0]),float(dimensions[1]))
	node.scale = WorldArt.sprite_scale(ink,extent)
	node.set_meta("origin_scale",node.scale.x)
	node.offset = Vector2(CELL)*.5-BASE
	node.frame_coords = Vector2i(frame,row)
	node.rotation = 0.0
	node.material = null

static func place_fall(node: Sprite2D,id: String,frame: int,extent: Vector2,side: float) -> void:
	place(node,"topple",id,0,frame,extent)
	node.offset = Vector2(FALL_CELL)*.5-FALL_BASE
	node.scale.x *= side
