extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var script: Script = load("res://src/core/world_rules.gd") as Script if ResourceLoader.exists("res://src/core/world_rules.gd") else null
	if script == null:
		printerr("FAIL: WorldRulesConfig is missing")
		quit(1)
		return
	var rules: Resource = script.new()
	rules.call("apply", {"day_duration_sec": 2, "raid_interval_days": 40, "max_shops_per_player": 2, "dungeon_reset_days": 7})
	var serialized: Dictionary = rules.call("to_dict")
	if serialized.day_duration_sec != 300 or serialized.raid_interval_days != 10 or serialized.max_shops_per_player != 1 or serialized.dungeon_reset_days != 7:
		printerr("FAIL: WorldRulesConfig did not normalize world rules")
		quit(1)
		return
	var assets: Node = root.get_node_or_null("AssetLoader")
	if assets == null:
		printerr("FAIL: AssetLoader autoload is missing")
		quit(1)
		return
	var fallback: Texture2D = assets.call("texture", "res://missing.png", "BERRY", 2)
	if fallback.get_size() != Vector2(64, 64) or fallback.get_image().get_pixel(12,40)!=Color.WHITE:
		printerr("FAIL: Asset fallback must have a 64 px canvas and a raster ID label")
		quit(1)
		return
	print("PASS foundation: rule normalization and texture fallback")
	quit(0)
