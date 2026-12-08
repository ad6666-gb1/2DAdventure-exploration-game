extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var ui: Node = main.get("ui")
	var options: Dictionary = ui.get("options")
	options.reduced_motion = true
	ui.call("open_setup","host")
	await process_frame
	var fields: Dictionary = ui.get("rules_fields")
	if ui.get("panel")!="setup" or fields.size()!=11 or not fields.has("map_scale") or fields.map_scale.max_value!=10.0:
		printerr("FAIL host screen must offer all rules and the full map size range")
		quit(1)
		return
	var canvas: Control = ui.get("root")
	var full_size: Vector2 = canvas.size
	var paper: Control = ui.get("frame")
	canvas.size = Vector2(700,420)
	await process_frame
	var visible: Rect2 = Rect2(paper.position,paper.size*paper.scale)
	if not Rect2(Vector2.ZERO,canvas.size).encloses(visible) or paper.modulate.a!=1.0:
		printerr("FAIL the open setup panel must fit a resized canvas and respect reduced motion")
		quit(1)
		return
	canvas.size = full_size
	ui.call("close_panel")
	options.reduced_motion = false
	main.get("session").set("active_slot","user://test-interface.save")
	main.call("_start","solo",{"name":"界面验收","enable_raid":false,"legacy_fixture":true})
	await process_frame
	await process_frame
	var view: Dictionary = main.get("presenter")
	if view.is_empty():
		printerr("FAIL no HUD state after creating a world")
		quit(1)
		return
	for panel: Array in [["bag",""],["build",""],["map",""],["guide",""],["board",""],["shop","31,19"],["storage","33,21"],["craft","20,19"],["pause",""]]:
		if not str(panel[1]).is_empty():
			var use_at: Dictionary = view.zone.buildings[panel[1]]
			view.self.x = use_at.x
			view.self.y = float(use_at.y)+26.0
			await process_frame
		ui.call("show_panel",panel[0],panel[1])
		await process_frame
		if ui.get("panel")!=panel[0]:
			printerr("FAIL panel failed to open: ",panel[0])
			quit(1)
			return
		ui.call("close_panel")
		await process_frame
	main.call("_return")
	main.get("session").set("active_slot","user://test-interface-arrival.save")
	main.call("_start","solo",{"name":"任务验收","enable_raid":false})
	await process_frame
	if ui.get("panel")!="arrival" or ui.get("quick_buttons").size()!=5:
		printerr("FAIL new landing story and five numbered slots must be present")
		quit(1)
		return
	ui.call("close_panel")
	var new_state: Dictionary = main.get("presenter")
	var player: Dictionary = new_state.self
	var pick: String = str(player.equipment.pick)
	var world: Node = main.get("session")
	world.call("command",player.id,"quick_assign",{"slot":4,"key":pick})
	main.call("_activate_quick_slot",4)
	if player.quick_slots[4]!=pick or ui.get("active_quick")!=4:
		printerr("FAIL quick slot assignment or live highlight")
		quit(1)
		return
	var quick: Array = ui.get("quick_buttons")
	if quick[4].get_theme_stylebox("hover_pressed")!=IslandTheme.selection():
		printerr("FAIL the selected shortcut must keep its highlight while pressed")
		quit(1)
		return
	for page: String in ["video","audio","access"]:
		ui.call("open_display","pause",page)
		if ui.get("panel")!="display":
			printerr("FAIL settings page ",page)
			quit(1)
			return
		ui.call("close_panel")
	main.call("_return")
	print("PASS title, rules, arrival, five item slots, map, build, bag, commerce, settings and pause")
	quit()

