extends Node

const HOME: String = "home_island"
const TILE: int = 32
var zones: Dictionary = {}
var active_zone: String = HOME
var world_seed: int = 0

func reset(seed_value: int) -> void:
	world_seed = seed_value
	active_zone = HOME
	zones.clear()

func set_active(id: String) -> void:
	if id != active_zone:
		active_zone = id
		EventBus.zone_changed.emit(id)

func key(tile: Vector2i) -> String:
	return "%d,%d" % [tile.x, tile.y]

func unkey(value: String) -> Vector2i:
	var components: PackedStringArray = value.split(",")
	if components.size() != 2:
		return Vector2i.ZERO
	return Vector2i(components[0].to_int(), components[1].to_int())

func tile_at(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / TILE), floori(point.y / TILE))

func center(tile: Vector2i) -> Vector2:
	return Vector2(tile * TILE) + Vector2.ONE * TILE * 0.5
