extends RefCounted

# Explicit executable diagnostic. Uses the game's normal simulation, rendering and keyboard path.
var window_game: Node
var view: Node
var session: Node
var local: Dictionary
var network: Node
var maps: Node

func run(game: Node,report_path: String) -> void:
	window_game = game
	view = game.painter
	session = game.session
	network = game.get_node("/root/NetworkManager")
	maps = game.get_node("/root/ZoneManager")
	var scene: SceneTree = game.get_tree()
	session.active_slot = "user://frame-playtest.save"
	await scene.create_timer(1.2).timeout
	var command_started: int = Time.get_ticks_usec()
	var wide: bool = "--wide-world" in OS.get_cmdline_user_args()
	game.call("_start","solo",{"name":"实机巡检","seed":49831,"enable_raid":false,"day_duration_sec":1440,"map_scale":10 if wide else 1})
	var start_ms: float = (Time.get_ticks_usec()-command_started)*0.001
	local = session.players.values()[0]
	var home: Dictionary = maps.zones.home_island
	var report: Dictionary = {"width":game.get_viewport().size.x,"height":game.get_viewport().size.y,
		"hz":DisplayServer.screen_get_refresh_rate(),"vsync":DisplayServer.window_get_vsync_mode(),"limit":Engine.max_fps,
		"driver":RenderingServer.get_video_adapter_name(),"version":ProjectSettings.get_setting("application/config/version"),
		"start_command_ms":start_ms,"home_tiles":[home.width,home.height],"cases":{}}
	if "--interior-only" in OS.get_cmdline_user_args():
		game.ui.close_panel()
		if not await _indoor_trade_and_saves(home):
			_fail("interior visits, commission acceptance, profession shelf or save menu failed")
			return
		report["interior_trade_and_saves"] = true
		print("PASS Windows guild visit, commission, profession purchase and Save As")
		_finish_report(report,report_path)
		return
	var player_buildings: bool = home.buildings.values().any(func(site: Dictionary)->bool: return not str(site.owner).is_empty())
	if not home.get("voyage",false) or int(home.width)*int(home.height)<104*84*10 or home.get("town_houses",{}).size()<3 or player_buildings or not home.farms.is_empty() or not home.visitors.is_empty() or int(session.market.data.gold)!=0:
		_fail("new home must start undeveloped")
		return
	report.cases["home_entry"] = await _record(1.5)
	if game.ui.panel!="arrival":
		_fail("the opening story was not shown")
		return
	await _capture("00-arrival")
	game.ui.close_panel()
	await _capture("01-empty-home")
	var spawn: Vector2 = WorldMap.spawn_point(home)
	network.act("claim_plot",{"x":spawn.x,"y":spawn.y})
	if not QuestJournal.owns_plot(session.viewport_state(str(local.id))):
		_fail("the landing camp could not be claimed")
		return
	var workbench_at: Vector2 = spawn+Vector2(32,32)
	var locked: String = session.command(str(local.id),"place",{"id":"workbench","x":workbench_at.x,"y":workbench_at.y})
	if not locked.contains("潮线上的第一单"):
		_fail("the first chapter did not lock the workbench blueprint")
		return
	_key(KEY_S,true)
	report.cases["home_walk"] = await _record(4.0)
	_key(KEY_S,false)
	if int(local.frontier_lesson)!=1 or not await _gather(home,spawn,"wood",5) or not await _gather(home,spawn,"stone",1):
		_fail("could not obtain the first construction materials")
		return
	if not await _gather(home,spawn,"berry",1):
		_fail("no accessible food near the landing")
		return
	var food: String = ""
	for key: String in local.bag:
		if local.bag[key].id=="berry":
			food = key
			break
	var food_before: float = local.hunger
	network.act("quick_assign",{"slot":4,"key":food})
	_key(KEY_5,true)
	_key(KEY_5,false)
	await scene.create_timer(0.14).timeout
	if local.quick_slots[4]!=food or local.hunger>food_before or game.ui.active_quick!=4:
		_fail("selecting slot 5 must only hold the food")
		return
	_key(KEY_Q,true)
	_key(KEY_Q,false)
	await scene.create_timer(0.57).timeout
	if local.hunger<=food_before or local.action!="eat":
		_fail("a forage item could not be eaten from quick slot 5")
		return
	report["food_from_quick_slot"] = true
	await _capture("06-quick-food")
	await scene.create_timer(0.35).timeout
	var shelf_at: Vector2 = spawn+Vector2(0,-32)
	_set_contact(spawn)
	if int(local.frontier_lesson)!=2:
		_fail("gathering did not advance the guide")
		return
	network.act("place",{"id":"shelf","x":shelf_at.x,"y":shelf_at.y})
	var shelf: Dictionary = home.buildings.get(maps.key(maps.tile_at(shelf_at)),{})
	if shelf.is_empty():
		_fail("normal placement command could not build the first shelf")
		return
	await scene.create_timer(0.35).timeout
	var stack: String = ""
	for id: String in local.bag:
		if local.bag[id].id=="wood":
			stack = id
			break
	if stack.is_empty() or int(local.frontier_lesson)!=3:
		_fail("guide did not recognize the installed shelf")
		return
	network.request_lock(str(shelf.id))
	network.act("put",{"container":shelf.id,"key":stack,"count":1,"unit_price":1})
	await scene.create_timer(0.45).timeout
	if shelf.goods.is_empty() or int(shelf.ask_prices.get(stack,0))!=1 or int(local.frontier_lesson)!=4:
		_fail("stocking did not advance the guide")
		return
	await _capture("02-stocked-shelf")
	game.ui.show_panel("shop",str(shelf.id))
	await _capture("10-exact-price")
	game.ui.close_panel()
	network.release_lock()
	report.cases["visitor_route"] = await _record(20.0,_has_buyer.bind(home))
	var buyer: Dictionary = {}
	for visitor: Dictionary in home.visitors.values():
		if visitor.state=="queue":
			buyer = visitor
			break
	if buyer.is_empty() or int(session.market.data.get("influence",0))<=0:
		printerr("Visitor diagnostics ",{"clock":game.get_node("/root/TimeManager").clock(),"market":session.market.data,
			"visitors":home.visitors,"shelf":shelf,"timing":report.cases.visitor_route})
		_fail("no purposeful visitor reached the stocked shelf")
		return
	_set_contact(IslandPlayer.point(buyer)+Vector2(0,24))
	await scene.process_frame
	game.ui.show_panel("haggle",str(buyer.id))
	await _capture("07-trader-portrait")
	game.ui.close_panel()
	network.act("haggle",{"id":buyer.id,"choice":"checkout"})
	await scene.create_timer(0.45).timeout
	if int(local.frontier_lesson)!=FrontierGuide.COMPLETE or int(session.market.data.gold)!=1 or int(session.campaign.chapter)!=1:
		_fail("first trade did not complete the guide")
		return
	report["tutorial_complete"] = true
	report["first_blueprint_and_posted_price"] = true
	report["arrivals"] = session.market.data.get("arrivals",0)
	report["influence"] = session.market.data.get("influence",0)
	_key(KEY_F1,true)
	_key(KEY_F1,false)
	report.cases["guide_open"] = await _record(0.6)
	await _capture("03-guide-complete")
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	_key(KEY_M,true)
	_key(KEY_M,false)
	report.cases["map_open"] = await _record(0.8)
	await _capture("04-expanded-home-map")
	var chart: Control = game.ui.last_map
	var closer: InputEventMouseButton = InputEventMouseButton.new()
	closer.button_index = MOUSE_BUTTON_WHEEL_UP
	closer.pressed = true
	for _step: int in range(3):
		chart.call("_gui_input",closer)
	if float(chart.get("zoom"))<=1.0:
		_fail("the chart could not zoom to nearby buildings")
		return
	await _capture("04b-home-map-zoom")
	_key(KEY_ESCAPE,true)
	_key(KEY_ESCAPE,false)
	if not await _gather(home,spawn,"wood",8) or not await _gather(home,spawn,"stone",3):
		_fail("could not obtain material for the unlocked workbench")
		return
	_set_contact(spawn)
	network.act("place",{"id":"workbench","x":workbench_at.x,"y":workbench_at.y})
	if home.buildings.get(maps.key(maps.tile_at(workbench_at)),{}).get("kind","")!="workbench":
		_fail("the newly unlocked blueprint could not be built")
		return
	_seed_busy_market(home,spawn)
	_set_contact(spawn)
	await scene.create_timer(2.0).timeout
	report["busy_market_fixtures"] = home.buildings.size()
	report.cases["busy_market"] = await _record(15.0)
	report["texture_memory_after_market"] = game.get_node("/root/AssetLoader").texture_memory()
	if int(report.cases.busy_market.peak_visitors)<2:
		_fail("busy market did not include multiple live visitors")
		return
	for attempt: int in range(2):
		if int(session.market.sale_count(local))>=3:
			break
		await _record(20.0,_has_buyer.bind(home))
		for customer: Dictionary in home.visitors.values():
			if customer.state=="queue":
				_set_contact(IslandPlayer.point(customer)+Vector2(0,24))
				network.act("haggle",{"id":customer.id,"choice":"checkout"})
				break
	await scene.create_timer(0.45).timeout
	if int(session.campaign.chapter)!=2 or int(session.market.sale_count(local))!=3:
		_fail("three actual purchases and the workbench did not open the first voyage")
		return
	var gate: Vector2 = maps.center(WorldMap.harbor_tile(home))
	_set_contact(gate)
	await scene.create_timer(0.45).timeout
	game.ui.show_panel("sail")
	await _capture("11-harbor-routes")
	command_started = Time.get_ticks_usec()
	network.act("sail",{"id":"meadow"})
	game.ui.close_panel()
	report["travel_command_ms"] = (Time.get_ticks_usec()-command_started)*0.001
	if not local.has("voyage_trip") or local.zone!=home.id:
		_fail("embarking must start a crossing from the quay")
		return
	await scene.create_timer(1.45).timeout
	await _capture("12-at-sea")
	report.cases["crossing"] = await _record(10.0,func() -> bool: return local.zone!=home.id)
	if local.zone!="biome_meadow_1" or local.has("voyage_trip") or IslandPlayer.point(local).distance_to(maps.center(WorldMap.harbor_tile(maps.zones[local.zone])))>4.0:
		_fail("the crossing did not land the player at the meadow quay")
		return
	report["three_sales_and_sailing"] = true
	report.cases["zone_entry"] = await _record(1.5)
	await _capture("05-expanded-meadow")
	_key(KEY_SHIFT,true)
	_key(KEY_W,true)
	report.cases["meadow_run"] = await _record(4.0)
	report["texture_memory_after_travel"] = game.get_node("/root/AssetLoader").texture_memory()
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	if report.cases.home_walk.moved_px<80.0 or report.cases.meadow_run.moved_px<100.0:
		printerr("FAIL diagnostic keyboard movement did not cover the route: ",report)
		scene.quit(1)
		return
	game.ui.open_display("pause","audio")
	await _capture("08-audio-settings")
	game.ui.close_panel()
	game.ui.close_panel()
	if not await _ranged_proof():
		_fail("ranged aim or delayed projectile release failed")
		return
	report["ranged_release_checked"] = true
	if not await _capital_and_lighting(home):
		_fail("capital art or torch lighting was missing")
		return
	report["capital_art_and_torch_checked"] = true
	if not await _indoor_trade_and_saves(home):
		_fail("interior visits, commission acceptance, profession shelf or save menu failed")
		return
	report["interior_trade_and_saves"] = true
	if "--playtest-soak" in OS.get_cmdline_user_args():
		report["zone_texture_samples"] = await _texture_tour(home)
	if not game.get_node("/root/AssetLoader").fallback_hits.is_empty():
		printerr("FAIL diagnostic used missing scene artwork")
		scene.quit(1)
		return
	if session.save()!=OK:
		printerr("FAIL diagnostic could not save the live world")
		scene.quit(1)
		return
	print("PASS Windows gameplay frame capture ",JSON.stringify(report))
	_finish_report(report,report_path)

func _finish_report(report: Dictionary,report_path: String) -> void:
	var file: FileAccess = FileAccess.open(report_path,FileAccess.WRITE)
	if file==null:
		window_game.get_tree().quit(1)
		return
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	window_game.call("_quit")

func _gather(home: Dictionary,spawn: Vector2,resource: String,count: int) -> bool:
	var slot: int = 1 if resource=="wood" else (2 if resource=="stone" else -1)
	network.act("quick_select",{"slot":slot})
	var candidates: Array[String] = []
	for key: String in home.props:
		if home.props[key].id==resource and maps.center(maps.unkey(key)).distance_to(spawn)<410.0:
			candidates.append(key)
	candidates.sort_custom(func(a: String,b: String) -> bool:
		return maps.center(maps.unkey(a)).distance_squared_to(spawn)<maps.center(maps.unkey(b)).distance_squared_to(spawn))
	for key: String in candidates:
		var cell: Vector2i = maps.unkey(key)
		var point: Vector2 = maps.center(cell)
		for direction: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var at: Vector2 = maps.center(cell+direction)
			if not WorldMap.walkable(home,at):
				continue
			_set_contact(at)
			for stroke: int in range(3):
				if not home.props.has(key):
					break
				network.act("gather",{"x":point.x,"y":point.y})
				await window_game.get_tree().create_timer(1.15).timeout
			break
		if Inventory.count(local.bag,resource)>=count:
			return true
	return false

func _seed_busy_market(home: Dictionary,spawn: Vector2) -> void:
	# Seed a developed settlement, then let the normal market, routing and rendering run.
	var left: Array[String] = ["noticeboard","shelf","market_sign","lantern","counter","stock_chest",
		"shelf","bed","bench","lantern","daisy","cooking_pot"]
	var right: Array[String] = ["shelf_stone","stock_chest","lantern","workbench","market_sign","shelf",
		"bed","shelf","counter","lantern","daisy","anvil"]
	var origin: Vector2i = maps.tile_at(spawn)
	for side: int in [-1,1]:
		var catalog: Array[String] = left if side<0 else right
		var cursor: int = 0
		for y: int in [-4,-2,2,4]:
			for offset: int in range(2,5):
				var cell: Vector2i = origin+Vector2i(side*offset,y)
				var point: Vector2 = maps.center(cell)
				var kind: String = catalog[cursor]
				cursor += 1
				var spec: Dictionary = ConfigDB.entry("buildings",kind)
				if spec.is_empty() or Construction.footprint(spec,cell,0).any(func(tile: Vector2i) -> bool:
					return not Construction.at(home,tile).is_empty()):
					continue
				var installed: Dictionary = Construction.install(home,kind,point,str(local.id),0)
				if spec.kind=="shelf":
					Inventory.give(installed.goods,"wood",12,1)
					Inventory.give(installed.goods,"berry",7,1)
		for y: int in range(-4,5):
			for offset: int in range(2,5):
				Construction.install(home,"wood_floor",maps.center(origin+Vector2i(side*offset,y)),str(local.id),0)
	session.market.data.reputation = 2.0

func _texture_tour(home: Dictionary) -> Dictionary:
	var sample: Dictionary = {}
	var scene: SceneTree = window_game.get_tree()
	for biome: Dictionary in ConfigDB.rows("biomes"):
		var current: Dictionary = maps.zones[local.zone]
		if current.id!=home.id:
			session.call("_travel",local,"home_island",true)
			await scene.create_timer(0.25).timeout
		if biome.unlock_key_item!=null:
			session.unlocks[biome.unlock_key_item] = true
		session.call("_travel",local,str(biome.id),true)
		if local.zone==home.id:
			continue
		await scene.create_timer(1.0).timeout
		sample[biome.id] = window_game.get_node("/root/AssetLoader").texture_memory()
	return sample

func _ranged_proof() -> bool:
	var scene: SceneTree = window_game.get_tree()
	Inventory.give(local.bag,"bronze_bow",1,1)
	network.act("quick_assign",{"slot":4,"key":QualityTier.stack_key("bronze_bow",1)})
	network.act("quick_select",{"slot":4})
	var target: Vector2 = IslandPlayer.point(local)+Vector2(45,-126)
	var viewport: Viewport = window_game.get_viewport()
	viewport.warp_mouse(viewport.get_canvas_transform()*target)
	await scene.create_timer(0.13).timeout
	if view.aim_solution.is_empty():
		return false
	var prior: int = int(local.get("contact_seq",-1))
	network.act("attack",{"x":target.x,"y":target.y})
	await scene.create_timer(0.10).timeout
	if int(local.get("contact_seq",-1))!=prior or not local.has("strike"):
		return false
	await _capture("09-ranged-windup")
	await scene.create_timer(0.26).timeout
	return int(local.get("contact_seq",-1))!=prior and local.get("contact_kind","")=="ranged"

func _capital_and_lighting(home: Dictionary) -> bool:
	var scene: SceneTree = window_game.get_tree()
	session.call("_travel",local,"home_island",true)
	var center: Vector2 = IslandPlayer.point(home.capital)
	_set_contact(center)
	await scene.create_timer(.8).timeout
	await _capture("13-capital-square")
	var visible: int = 0
	for site: Dictionary in home.town_houses.values():
		if view.visible_art.has("town-house:"+str(site.id)) and ResourceLoader.exists(str(site.art),"Texture2D"):
			visible += 1
	if visible<3:
		return false
	var vault: Node = window_game.get_node("/root/TimeManager")
	vault.set("elapsed",1320.0)
	await scene.create_timer(.4).timeout
	await _capture("14-capital-night")
	var lanterns: ShaderMaterial = view.vignette.material
	var before: Array = Array(lanterns.get_shader_parameter("flames"))
	Inventory.give(local.bag,"hand_torch",1,1)
	network.act("quick_assign",{"slot":4,"key":QualityTier.stack_key("hand_torch",1)})
	network.act("quick_select",{"slot":4})
	await scene.create_timer(.5).timeout
	await _capture("15-capital-torch")
	var after: Array = Array(lanterns.get_shader_parameter("flames"))
	var is_light := func(light: Vector3)->bool: return light.z>0.0
	return after.filter(is_light).size()>before.filter(is_light).size()

func _indoor_trade_and_saves(home: Dictionary) -> bool:
	var scene: SceneTree = window_game.get_tree()
	var interface: Node = window_game.ui
	var calendar: Node = window_game.get_node("/root/TimeManager")
	calendar.set("elapsed",212.0)
	var hall: Dictionary = home.town_houses["capital:merchant"]
	var guild: Dictionary = home.settlers["capital:merchant"]
	_set_contact(Vector2(guild.home_x,guild.home_y+64.0))
	await scene.create_timer(3.8).timeout
	var professions: Dictionary = session.market.data.get("professions",{})
	var business: Dictionary = professions.get(guild.id,{})
	if business.get("pending",{}).is_empty() and business.get("stock",{}).is_empty():
		return false
	calendar.set("elapsed",900.0)
	var door := Vector2(hall.x,hall.y+20.0)
	_set_contact(door)
	await scene.create_timer(.16).timeout
	network.act("enter_room",{"id":hall.id})
	await scene.create_timer(.7).timeout
	var room: Dictionary = maps.zones[local.zone]
	if room.get("interior",{}).get("theme","")!="guild" or room.settlers.size()!=2:
		return false
	await _capture("16-guild-interior")
	interface.show_panel("map")
	await _capture("17-guild-floor-plan")
	interface.close_panel()
	var notice: Dictionary = {}
	var shelf: Dictionary = {}
	for site: Dictionary in room.buildings.values():
		if site.kind=="noticeboard":
			notice = site
		elif site.get("npc_shop","")==guild.id:
			shelf = site
	if notice.is_empty() or shelf.is_empty():
		return false
	_set_contact(IslandPlayer.point(notice)+Vector2(0,18))
	var order: String = str(session.market.data.orders.keys()[0])
	network.act("guild_accept",{"id":order})
	if int(local.get("accepted_orders",{}).get(order,0))!=int(calendar.day):
		return false
	await scene.process_frame
	interface.show_panel("board")
	await _capture("18-guild-commissions")
	interface.close_panel()
	session.market.data.gold = 250
	_set_contact(IslandPlayer.point(shelf)+Vector2(0,18))
	await scene.create_timer(.56).timeout
	interface.show_panel("profession",str(guild.id))
	await _capture("19-profession-stock")
	var description: Control = interface.service_rows.get_child(0).get_child(1)
	if description.size.x<250.0 or description.size.y>180.0:
		printerr("职业货架的介绍文字未能水平排版")
		return false
	var quoted: Array = session.viewport_state(str(local.id)).market.professions[guild.id].rows
	if quoted.is_empty():
		return false
	network.act("profession_buy",{"id":guild.id,"key":quoted[0].key})
	if int(session.market.data.gold)>=250:
		return false
	interface.close_panel()
	var exit: Vector2 = WorldMap.array_point(room.interior.exit)
	_set_contact(exit)
	network.act("exit_room",{})
	await scene.create_timer(.28).timeout
	if local.zone!=home.id or IslandPlayer.point(local).distance_to(door)>92.0:
		return false
	window_game.call("_saved_game_action","save_as",{"title":"室内与存档实机验收"})
	await scene.create_timer(.22).timeout
	var slot: String = str(interface.current_save)
	if slot.is_empty() or interface.panel!="saves" or int(SaveManager.read_world(SaveManager.slot_path(slot)).clock.day)!=int(calendar.day):
		return false
	await _capture("20-in-game-save-manager")
	interface.close_panel()
	return true

func _capture(name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var option: int = args.find("--playtest-shots")
	if option<0 or option+1>=args.size():
		return
	await window_game.get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(args[option+1])
	window_game.get_viewport().get_texture().get_image().save_png(args[option+1].path_join(name+".png"))

func _fail(reason: String) -> void:
	printerr("FAIL live frontier route: ",reason)
	window_game.get_tree().quit(1)

func _has_buyer(home: Dictionary) -> bool:
	for buyer: Dictionary in home.visitors.values():
		if buyer.state=="queue":
			return true
	return false

func _set_contact(p: Vector2) -> void:
	local.x = p.x
	local.y = p.y

func _key(code: Key,pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _record(duration: float, done: Callable=Callable()) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var last: int = started
	var wall: Array[float] = []
	var motion_rate: Array[float] = []
	var moved: float = 0.0
	var pauses: int = 0
	var peak_visitors: int = 0
	var prev: Vector2 = Vector2.INF
	while (last-started)*0.000001<duration:
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		var ms: float = (now-last)*0.001
		last = now
		wall.append(ms)
		pauses += int(ms>25.0)
		peak_visitors = maxi(peak_visitors,maps.zones[local.zone].visitors.size())
		var figure: Variant = view.avatars.get(str(local.id))
		if figure!=null:
			var p: Vector2 = figure.position
			if prev.is_finite():
				var distance: float = prev.distance_to(p)
				moved += distance
				if now-started>380000 and str(local.action) in ["walk","run"] and ms>0.0:
					motion_rate.append(distance*1000.0/ms)
			prev = p
		if done.is_valid() and done.call():
			break
	return {"frames":wall.size(),"fps":wall.size()*1000000.0/maxi(1,last-started),"p50_ms":_rank(wall,0.5),
		"p95_ms":_rank(wall,0.95),"p99_ms":_rank(wall,0.99),"max_ms":_rank(wall,1.0),"over_25ms":pauses,"peak_visitors":peak_visitors,
		"moved_px":moved,"motion_px_s_p05":_rank(motion_rate,0.05),"motion_px_s_p95":_rank(motion_rate,0.95)}

func _rank(values: Array[float],part: float) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	return values[floori((values.size()-1)*part)]
