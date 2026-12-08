extends SceneTree
var errors: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var db: Node = root.get_node("ConfigDB")
	errors = db.call("validate_links")
	var limits: Dictionary = {"biomes": 6, "items": 80, "crops": 30, "buildings": 80, "recipes": 30, "enemies": 31, "npcs": 36}
	for table: String in limits:
		var data: Array = db.call("rows", table)
		_require(data.size() >= int(limits[table]), "%s has %d entries" % [table, data.size()])
	var bosses: int = 0
	for enemy: Dictionary in db.call("rows", "enemies"):
		if enemy.is_boss:
			bosses += 1
			_require(enemy.phases.size() >= 3, str(enemy.id) + " lacks boss phases")
			_require(enemy.loot_table.any(func(drop: Dictionary) -> bool: return drop.chance == 1 and str(drop.item_id).begins_with("key_")), str(enemy.id) + " lacks guaranteed progression loot")
	_require(bosses == 6, "%d bosses" % bosses)
	if not errors.is_empty():
		printerr("FAIL catalog: ", errors)
		quit(1)
		return
	print("PASS catalog: ", limits, ", cross-table links and guaranteed boss drops")
	quit()

func _require(condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)
