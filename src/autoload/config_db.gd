extends Node

const TABLE_NAMES: Array[String] = ["items", "crops", "recipes", "buildings", "enemies", "biomes", "npcs", "affixes"]
var tables: Dictionary = {}
var problems: PackedStringArray = []

func _ready() -> void:
	reload()

func reload() -> void:
	tables.clear()
	problems.clear()
	for table: String in TABLE_NAMES:
		var path: String = "res://config/%s.json" % table
		var index: Dictionary = {}
		tables[table] = index
		if not FileAccess.file_exists(path):
			problems.append("缺少配置 " + path)
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Array:
			problems.append("无效的配置表 " + path)
			continue
		for row: Variant in data:
			if not row is Dictionary or not row.get("id") is String or row.id.is_empty() or index.has(row.id):
				problems.append("无效或重复的编号 " + path)
				continue
			index[row.id] = row

func entry(table: String, id: String) -> Dictionary:
	return tables.get(table, {}).get(id, {})

func rows(table: String) -> Array:
	return tables.get(table, {}).values()

func validate_links() -> PackedStringArray:
	var errors: PackedStringArray = problems.duplicate()
	for row: Dictionary in rows("recipes"):
		_link(errors, row.id, "items", row.output_item_id)
		_link(errors, row.id, "items", row.unlock_blueprint_id)
		for ingredient: Dictionary in row.inputs:
			_link(errors, row.id, "items", ingredient.item_id)
	for row: Dictionary in rows("buildings"):
		for ingredient: Dictionary in row.build_cost:
			_link(errors, row.id, "items", ingredient.item_id)
	for row: Dictionary in rows("crops"):
		for key: String in ["seed_item_id", "harvest_item_id", "mutant_item_id"]:
			_link(errors, row.id, "items", row[key])
		for biome: String in row.preferred_biomes:
			if biome != "home_island":
				_link(errors, row.id, "biomes", biome)
	for row: Dictionary in rows("enemies"):
		for drop: Dictionary in row.loot_table:
			_link(errors, row.id, "items", drop.item_id)
	for row: Dictionary in rows("biomes"):
		for id: String in row.enemy_pool:
			_link(errors, row.id, "enemies", id)
		for id: String in row.ore_weights:
			_link(errors, row.id, "items", id)
		_link(errors, row.id, "enemies", row.boss_id)
		_link(errors, row.id, "items", row.unlock_key_item)
	for row: Dictionary in rows("npcs"):
		if row.type == "clerk":
			for id: String in row.trait_ids:
				_link(errors, row.id, "affixes", id)
		elif row.type == "order":
			_link(errors, row.id, "items", row.item_id)
	return errors

func _link(errors: PackedStringArray, context: String, table: String, id: Variant) -> void:
	if id != null and not str(id).is_empty() and entry(table, str(id)).is_empty():
		errors.append("%s → %s/%s" % [context, table, id])
