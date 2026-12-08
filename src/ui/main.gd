extends Node2D

const Interiors = preload("res://src/core/building_interiors.gd")

var session: WorldSession
var painter: IslandView
var ui: IslandUI
var presenter: Dictionary = {}
var chosen: String = ""
var building_id: String = ""
var rotation_index: int = 0
var brush_anchor: Vector2 = Vector2.INF
var target: Dictionary = {}
var profile: String = ""
var client: bool = false
var lock_panel: String = ""
var lock_time: float = 0.0
var input_elapsed: float = 0.0
var saved_flash: float = 0.0
var sound: IslandSound
var last_zone: String = ""
var preferences_timer: Timer
var preferences_file: String = "user://appearance-and-display.json"
var playtest_probe: RefCounted
var world_motion: WorldMotion = WorldMotion.new()
var world_guides: Node2D
var goal_marker: Dictionary = {}
var next_goal_check: int = 0
var patrol_points: Array = []
var hosting_rules: Dictionary = {}

func _ready() -> void:
	get_tree().auto_accept_quit = false
	# Presentation already interpolates fixed-tick contacts. Keep its fraction on real time.
	Engine.physics_jitter_fix = 0.0
	session = WorldSession.new()
	add_child(session)
	painter = IslandView.new()
	add_child(painter)
	painter.hide()
	world_guides = preload("res://src/ui/world_guides.gd").new()
	world_guides.z_index = 4
	painter.add_child(world_guides)
	ui = IslandUI.new()
	add_child(ui)
	sound = IslandSound.new()
	add_child(sound)
	painter.contact_cue.connect(sound.play_cue)
	preferences_timer = Timer.new()
	preferences_timer.one_shot = true
	preferences_timer.timeout.connect(_save_preferences)
	add_child(preferences_timer)
	_read_preferences()
	if DisplayServer.get_name()!="headless":
		_prepare_landscape(ZoneManager.HOME)
		_warm_canvas_programs.call_deferred()
	ui.appearance_changed.connect(_appearance_changed)
	ui.brightness_changed.connect(_brightness_changed)
	ui.frame_limit_changed.connect(_frame_limit_changed)
	ui.option_changed.connect(_option_changed)
	ui.start_requested.connect(_start)
	ui.join_requested.connect(_join)
	ui.exit_requested.connect(_quit)
	ui.game_menu.connect(_return)
	ui.interaction.connect(_interaction)
	ui.selection_changed.connect(_select)
	ui.quick_selected.connect(_activate_quick_slot)
	ui.lock_closed.connect(_release_lock)
	SaveManager.write_failed.connect(_autosave_failed)
	NetworkManager.snapshot_received.connect(_received)
	NetworkManager.lock_result.connect(_lock_reply)
	NetworkManager.notified.connect(ui.message)
	EventBus.joined.connect(_remote_joined)
	EventBus.session_ended.connect(_remote_closed)
	profile = SaveManager.profile_id()
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var probe: int = args.find("--playtest-report")
	if probe>=0 and probe+1<args.size():
		playtest_probe = load("res://src/ui/playtest_probe.gd").new()
		playtest_probe.call_deferred("run",self,args[probe+1])
		return
	if "--smoke-play" in args:
		session.active_slot = "user://smoke-island.save"
		_start("solo",{"name":"山岛客","enable_raid":true})
	if "--capture" in args:
		_screenshot(args)

func _read_preferences() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(preferences_file)) if FileAccess.file_exists(preferences_file) else null
	if parsed is Dictionary:
		var appearance: Variant = parsed.get("appearance",{})
		if appearance is Dictionary:
			ui.appearance = AvatarArt.normalize(appearance)
		var light: Variant = parsed.get("brightness",0.77)
		if (light is int or light is float) and is_finite(float(light)):
			ui.brightness = clampf(float(light),0.45,1.0)
		var limit: Variant = parsed.get("frame_limit")
		if (limit is int or limit is float) and limit in IslandUI.FRAME_LIMITS and "--max-fps" not in OS.get_cmdline_args():
			Engine.max_fps = int(limit)
		var settings: Variant = parsed.get("options",{})
		if settings is Dictionary:
			for key: String in IslandUI.OPTION_DEFAULTS:
				var candidate: Variant = settings.get(key)
				var fallback: Variant = IslandUI.OPTION_DEFAULTS[key]
				if fallback is bool and candidate is bool:
					ui.options[key] = candidate
				elif fallback is float and (candidate is float or candidate is int) and is_finite(float(candidate)):
					ui.options[key] = clampf(float(candidate),0.0,1.0)
		if not ui.options.vsync:
			_apply_option("vsync",false)
		if ui.options.fullscreen:
			_apply_option("fullscreen",true)
	for key: String in ["effects","ambience","reduced_motion"]:
		_apply_option(key,ui.options[key])
	painter.brightness = ui.brightness
	ui.apply_brightness()

func _save_preferences() -> void:
	var file: FileAccess = FileAccess.open(preferences_file,FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"appearance":ui.appearance,"brightness":ui.brightness,
			"frame_limit":Engine.max_fps,"options":ui.options}))

func _appearance_changed(style: Dictionary) -> void:
	_save_preferences()
	if ui.mode=="world":
		NetworkManager.act("appearance",{"style":style})

func _brightness_changed(value: float) -> void:
	painter.brightness = value
	preferences_timer.start(0.25)

func _frame_limit_changed(value: int) -> void:
	Engine.max_fps = value
	preferences_timer.start(0.25)

func _option_changed(key: String,value: Variant) -> void:
	_apply_option(key,value)
	preferences_timer.start(0.25)

func _apply_option(key: String,value: Variant) -> void:
	match key:
		"fullscreen":
			if DisplayServer.get_name()!="headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if value else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			if DisplayServer.get_name()!="headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"effects","ambience":
			sound.volume(key,float(value))
		"reduced_motion":
			painter.reduced_motion = bool(value)

func _warm_canvas_programs() -> void:
	var preview: SubViewport = SubViewport.new()
	preview.size = Vector2i(16,16)
	preview.disable_3d = true
	add_child(preview)
	var swatch: ColorRect = ColorRect.new()
	swatch.size = Vector2(16,16)
	preview.add_child(swatch)
	var ink: ShaderMaterial = ShaderMaterial.new()
	swatch.material = ink
	# Compile the actual canvas programs on the title screen before the first walk.
	for program: Shader in [
		preload("res://assets/shaders/painted_terrain.gdshader"),
		preload("res://assets/shaders/day_night_lut.gdshader"),
		preload("res://assets/shaders/wind_sway.gdshader"),
		preload("res://assets/shaders/wardrobe_cel.gdshader"),
	]:
		ink.shader = program
		preview.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	preview.queue_free()

func _screenshot(args: PackedStringArray) -> void:
	var index: int = args.find("--capture")
	if index+1>=args.size():
		return
	await get_tree().create_timer(1.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[index+1])
	_quit()

func _start(mode: String, options: Dictionary) -> void:
	var old: Dictionary = {}
	var saved: bool = mode in ["resume","resume_host"]
	var slot: String = session.active_slot
	if saved and options.has("slot"):
		slot = SaveManager.slot_path(str(options.slot))
	elif not saved and (not SaveManager.slot_id(slot).is_empty() or options.get("new_slot",false)):
		slot = SaveManager.new_slot()
	if slot.is_empty():
		ui.message("无法找到有效的存档位置")
		return
	if saved:
		old = SaveManager.read_world(slot)
		if not old.get("zones",{}).has(ZoneManager.HOME):
			ui.message("存档与恢复备份都无法读取")
			return
	if session.running and (not saved or slot!=session.active_slot):
		var previous_save: Error = session.save()
		if previous_save!=OK:
			ui.message("当前家园保存失败 · "+error_string(previous_save))
			return
	var config: WorldRulesConfig = WorldRulesConfig.new()
	config.apply(options)
	var supplied_name: String = str(options.get("name","")).strip_edges()
	if supplied_name.is_empty():
		supplied_name = str(old.get("players",{}).get(profile.sha256_text().left(32),{}).get("name","岛主"))
	NetworkManager.disconnect_game()
	NetworkManager.stop_discovery()
	NetworkManager.attach(session,profile,supplied_name)
	hosting_rules.clear()
	if mode in ["host","resume_host"]:
		hosting_rules = {"port":int(options.get("port",41235)),"room":str(options.get("room","灰帆岛")),
			"discovery":int(options.get("discovery",41234))}
		var error: Error = NetworkManager.host_game(hosting_rules.port,hosting_rules.room,hosting_rules.discovery)
		if error!=OK:
			ui.message("无法监听该端口 · %s" % error_string(error))
			hosting_rules.clear()
			return
	var current_world: bool = not bool(options.get("legacy_fixture",false))
	session.active_slot = slot
	session.begin(config,int(options.get("seed",randi_range(10,2_000_000_000))),old,current_world,current_world,current_world)
	if not saved:
		session.slot_title = str(options.get("world_name","灰帆岛")).strip_edges().left(28)
		if session.slot_title.is_empty():
			session.slot_title = "灰帆岛"
	session.add_player(NetworkManager.local_id,NetworkManager.player_name,{} if saved else ui.appearance)
	client = false
	painter.local_id = NetworkManager.local_id
	ui.current_save = SaveManager.slot_id(session.active_slot)
	ui.show_world()
	sound.play_cue("travel")
	_reset_tool()
	if not saved:
		var result: Error = session.save()
		if result!=OK:
			ui.message("新家园暂未保存 · "+error_string(result))
	presenter = session.viewport_state(NetworkManager.local_id)
	next_goal_check = 0
	if not saved and not bool(options.get("legacy_fixture",false)):
		ui.open_arrival(supplied_name)
	if mode in ["host","resume_host"]:
		ui.message("房间已开放 · UDP %d" % NetworkManager.game_port)

func _join(address: String,port: int,display_name: String) -> void:
	NetworkManager.disconnect_game()
	NetworkManager.attach(session,profile,display_name)
	var result: Error = NetworkManager.join_game(address,port)
	if result!=OK:
		ui.message("连接失败 · " + error_string(result))
		return
	client = true
	ui.message("正在加入房间…")

func _remote_joined() -> void:
	painter.local_id = NetworkManager.local_id
	NetworkManager.act("appearance",{"style":ui.appearance})
	ui.show_world()
	sound.play_cue("travel")
	_reset_tool()

func _received(snapshot: Dictionary) -> void:
	presenter = snapshot
	if client and not snapshot.is_empty():
		var zone: Dictionary = snapshot.zone
		world_motion.capture_network(str(zone.id),[snapshot.actors,zone.enemies,zone.visitors,snapshot.market.clerks,zone.get("settlers",{}),zone.get("field_visitors",{})],int(snapshot.get("frame",0)))

func _remote_closed(reason: String) -> void:
	client = false
	presenter.clear()
	world_motion.clear()
	painter.update_view({},0.0)
	ui.show_title()
	ui.message(reason)

func _return() -> bool:
	if session.running and session.save()!=OK:
		ui.message("保存失败，请重试或检查存档目录。")
		return false
	session.running = false
	sound.silence()
	NetworkManager.disconnect_game()
	NetworkManager.stop_discovery()
	client = false
	presenter.clear()
	world_motion.clear()
	painter.update_view({},0.0)
	last_zone = ""
	ui.current_save = ""
	hosting_rules.clear()
	ui.show_title()
	return true

func _quit() -> void:
	_save_preferences()
	if _return():
		await get_tree().create_timer(0.12).timeout
		get_tree().quit()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()

func _physics_process(delta: float) -> void:
	if ui==null or ui.mode!="world":
		return
	var direction: Vector2 = Vector2.ZERO
	if ui.panel.is_empty():
		direction = Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	input_elapsed += delta
	if not client or input_elapsed>=0.05:
		NetworkManager.send_move(direction,Input.is_physical_key_pressed(KEY_SHIFT))
		input_elapsed = fmod(input_elapsed,0.05)
	if not client:
		session.tick(delta)
		var player: Dictionary = session.players.get(NetworkManager.local_id,{})
		if not player.is_empty():
			var zone: Dictionary = ZoneManager.zones[player.zone]
			var travellers: Dictionary = {}
			for member: Dictionary in session.zone_players(str(zone.id)):
				travellers[member.id] = member
			var clerks: Dictionary = session.market.data.clerks if zone.id==ZoneManager.HOME else {}
			world_motion.capture(str(zone.id),[travellers,zone.enemies,zone.visitors,clerks,zone.get("settlers",{}),zone.get("field_visitors",{})])

func _process(delta: float) -> void:
	if ui==null or ui.mode!="world":
		return
	if session.running and not client:
		presenter = session.viewport_state(NetworkManager.local_id)
	if presenter.is_empty():
		return
	if brush_anchor.is_finite() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		brush_anchor = Vector2.INF
	if last_zone!=presenter.zone.id:
		if not last_zone.is_empty():
			ui.close_panel()
			_reset_tool()
			sound.play_cue("travel")
		last_zone = presenter.zone.id
	var trip: Dictionary = presenter.self.get("voyage_trip",{})
	if trip.is_empty():
		if ui.panel=="sailing":
			ui.close_panel()
	else:
		ui.sailing_status(trip)
	var p: Vector2 = IslandPlayer.point(presenter.self)
	var mouse: Vector2 = painter.get_global_mouse_position()
	painter.selection = mouse
	painter.selecting = not chosen.is_empty()
	painter.selection_kind = chosen
	painter.selection_rot = rotation_index
	painter.selection_instance = building_id if chosen=="move_building" else ""
	painter.selection_start = brush_anchor
	painter.patrol_preview = PackedVector2Array(patrol_points.map(func(raw: Array)->Vector2: return Vector2(raw[0],raw[1])))
	painter.selection_spec = _selected_building()
	var blend: float = world_motion.network_weight() if client else Engine.get_physics_interpolation_fraction()
	painter.update_view(presenter,delta,world_motion,blend)
	target = _target(p,mouse)
	var now: int = Time.get_ticks_msec()
	if now>=next_goal_check:
		next_goal_check = now+180
		goal_marker = QuestJournal.marker(presenter) if presenter.self.has("held_slot") else FrontierGuide.marker(presenter)
		if goal_marker.is_empty() and not presenter.zone.has("interior"):
			goal_marker = VoyageCampaign.marker(presenter)
		ui.guide_marker = goal_marker
	var free_cursor: bool = ui.panel.is_empty() and chosen.is_empty()
	world_guides.update_marks(goal_marker if ui.panel.is_empty() else {},
		target if free_cursor and not target.is_empty() else {},delta,bool(ui.options.get("reduced_motion",false)))
	painter.combat_aim = mouse if free_cursor and ui.options.get("aim_preview",true) else Vector2.INF
	if target.get("kind","")=="harbor" and not client and presenter.zone.id==ZoneManager.HOME:
		var chapter: int = int(presenter.get("campaign",{}).get("chapter",0))
		var next_route: int = clampi(chapter-2,0,VoyageCampaign.ROUTES.size()-1)
		var destination: String = VoyageCampaign.ROUTES[next_route]
		if VoyageCampaign.route_open(presenter.campaign,presenter.unlocks,destination):
			_prepare_destination(destination)
	ui.status(presenter,delta)
	var tip: String = str(target.get("name",""))
	if not tip.is_empty(): tip = "E  " + tip
	var selected_text: String = ""
	if not chosen.is_empty():
		var label: String = {"till":"耕地","plant":"播种","water":"浇水","fertilize":"施肥","harvest":"收获","demolish":"拆除","claim_plot":"选择地皮"}.get(chosen,"")
		if chosen in ["place","move_building"]:
			var verb: String = "移动 " if chosen=="move_building" else ""
			label = verb+str(painter.selection_spec.get("name","建造"))
			label += "  ·  R 旋转 %d°" % (rotation_index*90)
		if chosen=="plant":
			var crop: Dictionary = ConfigDB.entry("crops",str(presenter.self.get("seed","wheat")))
			label += "  " + str(ConfigDB.entry("items",crop.harvest_item_id).name)
		if chosen=="guard_patrol":
			label = "巡逻路线 · %d/8 点 · 右键保存" % patrol_points.size()
		var control: String = "左键拖放" if chosen=="place" and Construction.brushable(painter.selection_spec) else "左键操作"
		selected_text = label + "   ·   " + control + "   ·   Esc 取消"
		if not painter.selection_error.is_empty():
			selected_text += "   ·   "+painter.selection_error
	ui.hints(tip,selected_text)
	if ui.panel in ["shop","storage","craft"]:
		lock_time += delta
		if lock_time>8.0:
			lock_time = 0.0
			NetworkManager.request_lock(ui.context)
	sound.update_atmosphere(str(presenter.zone.biome),float(presenter.clock.elapsed))

func _target(p: Vector2,mouse: Vector2) -> Dictionary:
	if presenter.is_empty():
		return {}
	var zone: Dictionary = presenter.zone
	var best: Dictionary = {}
	var score: float = 128.0
	var max_range: float = 120.0
	var room: Dictionary = zone.get("interior",{})
	if not room.is_empty():
		var exit: Vector2 = WorldMap.array_point(room.exit)
		if p.distance_to(exit)<62.0:
			score = -10.0 if p.distance_to(exit)<=36.0 else _target_score(p,mouse,exit)-9.0
			best = {"pos":exit,"kind":"room_exit","name":"离开内室"}
	var ground_layer: bool = Input.is_physical_key_pressed(KEY_SHIFT)
	var marker: Vector2i = IslandLandmark.tile(zone)
	if marker.x>=0:
		var position: Vector2 = ZoneManager.center(marker)
		if position.distance_to(p)<=IslandLandmark.REACH:
			var place: Dictionary = IslandLandmark.PLACES[zone.biome]
			var aim: Vector2 = Vector2(position.x,clampf(mouse.y,position.y-float(place.size.y),position.y))
			score = _target_score(p,mouse,aim)+4.0
			best = {"pos":position,"kind":"landmark","name":"查看 · "+str(place.name)}
	var harbor: Array = zone.get("harbor",[])
	if harbor.size()==2:
		var shore: Vector2 = ZoneManager.center(Vector2i(int(harbor[0]),int(harbor[1])))
		var distance: float = _target_score(p,mouse,shore)
		if p.distance_to(shore)<120.0 and distance<score:
			score = distance
			best = {"pos":shore,"kind":"harbor","name":"查看航线"}
	for obj: Dictionary in zone.buildings.values():
		var spec: Dictionary = ConfigDB.entry("buildings",obj.kind)
		if spec.is_empty():
			continue
		var point: Vector2 = IslandPlayer.point(obj)
		var foot: Vector2 = WorldArt.building_contact(spec,point,int(obj.rot))
		var reach: float = minf(p.distance_to(point),p.distance_to(foot))
		var mouse_at: Vector2 = foot
		if not WorldArt.lying_flat(spec):
			var height: float = WorldArt.height_for_style(spec,int(obj.rot),str(obj.get("art_style","")))
			mouse_at.y = clampf(mouse.y,foot.y-height*0.83,foot.y)
		var distance: float = _target_score(p,mouse,mouse_at)
		if WorldArt.lying_flat(spec):
			distance += -48.0 if ground_layer and mouse.distance_to(foot)<23.0 else 7.0
		var role: String = str(spec.get("kind",""))
		if reach<max_range and distance<score:
			var label: String = BuildingUse.prompt(spec,obj,str(presenter.self.id))
			if obj.has("npc_shop"):
				best = {"pos":point,"kind":"profession","name":"选购 · "+str(presenter.market.get("professions",{}).get(obj.npc_shop,{}).get("title","职业货架")),"id":obj.npc_shop}
				score = distance
				continue
			if zone.id==ZoneManager.HOME and not Interiors.entry_kind(obj).is_empty():
				label += " · Enter 进屋"
			best = {"pos":point,"kind":role,"name":label,"id":obj.id,"building":true}
			score = distance
	var neighbours: Array = zone.visitors.values()
	for npc: Dictionary in zone.get("field_visitors",{}).values()+zone.get("settlers",{}).values():
		var at: Vector2 = IslandPlayer.point(npc)
		var dist: float = _target_score(p,mouse,at)-5.0
		var role: String = str(npc.get("role",""))
		var reach: float = 88.0 if npc.id==RoamingMerchant.ID else 108.0
		if p.distance_to(at)>reach or dist>=score:
			continue
		var kind: String = "merchant" if npc.id==RoamingMerchant.ID else ("guard" if role=="guard" and npc.owner==presenter.self.id else ("refugee" if role=="candidate" and npc.owner==presenter.self.id else "settler"))
		if role=="guild_staff":
			kind = "guild_staff"
		elif presenter.market.get("professions",{}).has(str(npc.id)):
			kind = "profession"
		var verb: String = {"merchant":"交易","guard":"警卫","refugee":"交谈","settler":"查看","guild_staff":"交谈","profession":"交谈与交易"}[kind]
		best = {"pos":at,"kind":kind,"name":verb+" · "+str(npc.name),"id":npc.id}
		score = dist
	var capital: Dictionary = zone.get("capital",{})
	if not capital.is_empty():
		var center: Vector2 = IslandPlayer.point(capital)
		var distance: float = _target_score(p,mouse,center)+5.0
		if p.distance_to(center)<115.0 and distance<score:
			best = {"pos":center,"kind":"capital","name":"潮汐城商会"}
			score = distance
	for house: Dictionary in zone.get("town_houses",{}).values():
		var at: Vector2 = IslandPlayer.point(house)
		if p.distance_to(at)>120.0:
			continue
		var face: Vector2 = Vector2(at.x,clampf(mouse.y,at.y-float(house.height)*.7,at.y))
		var distance: float = _target_score(p,mouse,face)+8.0
		if distance<score:
			best = {"pos":at,"kind":"town_house","name":"进入 · "+str(house.name),"id":house.id}
			score = distance
	if zone.id==ZoneManager.HOME:
		neighbours.append_array(presenter.market.clerks.values())
	for npc: Dictionary in neighbours:
		var point: Vector2 = IslandPlayer.point(npc)
		var distance: float = _target_score(p,mouse,point)-3.0
		var mood: String = str(npc.get("state",""))
		if p.distance_to(point)>108.0 or distance>=score:
			continue
		if mood in ["haggle","queue"]:
			best = {"pos":point,"kind":"visitor","name":"议价" if mood=="haggle" else "收银","id":npc.id}
		elif npc.get("resident",false) or presenter.market.clerks.has(str(npc.id)):
			var name: String = str(ConfigDB.entry("npcs",npc.kind).get("name","岛民"))
			best = {"pos":point,"kind":"npc_chat","name":"交谈 · "+name,"id":npc.id}
		else:
			continue
		score = distance
	for drop: Dictionary in zone.drops.values():
		var point: Vector2 = IslandPlayer.point(drop)
		var distance: float = _target_score(p,mouse,point)-9.0
		if p.distance_to(point)<max_range and distance<score and (drop.owner=="" or drop.owner==presenter.self.id):
			best = {"pos":point,"kind":"loot","name":"拾取 "+str(ConfigDB.entry("items",drop.item).name)}
			score = distance
	for actor: Dictionary in presenter.actors.values():
		if actor.id==presenter.self.id or float(actor.downed)<=0.0:
			continue
		var point: Vector2 = IslandPlayer.point(actor)
		var distance: float = _target_score(p,mouse,point)-10.0
		if p.distance_to(point)<86.0 and distance<score:
			best = {"pos":point,"kind":"rescue","name":"救援 "+str(actor.name)}
			score = distance
	var mouse_tile: Vector2i = ZoneManager.tile_at(mouse)
	for dy: int in range(-2,3):
		for dx: int in range(-2,3):
			var tile: Vector2i = mouse_tile+Vector2i(dx,dy)
			var key: String = ZoneManager.key(tile)
			var point: Vector2 = ZoneManager.center(tile)
			var distance: float = _target_score(p,mouse,point)
			if p.distance_to(point)>max_range or distance>=score:
				continue
			if zone.props.has(key):
				var prop: Dictionary = zone.props[key]
				var hand_reach: float = 66.0 if prop.kind in ["tree","rock"] else 46.0
				if p.distance_to(point)>hand_reach:
					continue
				best = {"pos":point,"kind":"gather","name":"采集 " + str(ConfigDB.entry("items",zone.props[key].id).name)}
				score = distance
			elif zone.farms.has(key):
				var cell: Dictionary = zone.farms[key]
				var crop: Dictionary = ConfigDB.entry("crops",str(cell.seed))
				var action: String = "播种" if crop.is_empty() else ("收获" if float(cell.hours)>=float(crop.growth_hours) else "浇水")
				best = {"pos":point,"kind":"farm","name":action}
				score = distance
	return best

func _prepare_destination(biome_id: String) -> void:
	var biome: Dictionary = ConfigDB.entry("biomes",biome_id)
	if biome_id!=ZoneManager.HOME and (biome.is_empty() or biome.unlock_key_item!=null and not presenter.unlocks.has(biome.unlock_key_item)):
		return
	if not client:
		session.prepare_biome(biome_id)
	if painter.get_meta("last_asset_forecast","")==biome_id:
		return
	painter.set_meta("last_asset_forecast",biome_id)
	_prepare_landscape(biome_id)
	if biome.is_empty():
		return
	for kind: String in biome.enemy_pool:
		AssetLoader.animation_atlases.request(EncounterMotion.texture_path(kind,"idle"),0)
	AssetLoader.animation_atlases.request(EncounterMotion.texture_path(str(biome.boss_id),"idle"),0)

func _prepare_landscape(biome: String) -> void:
	var paths: Dictionary = {IslandLandmark.ART+biome+".png":true}
	if biome==ZoneManager.HOME:
		paths[WorldArt.HOME_SHELTER_ART] = true
	var resources: Dictionary = ConfigDB.entry("biomes",biome).get("ore_weights",{})
	for kind: String in ["tree","rock","bush","flowers"]:
		var variants: Array = resources.keys() if kind=="rock" else [""]
		if kind=="rock":
			variants.append("stone")
		for resource: String in variants:
			for index: int in range(14):
				var path: String = WorldArt.prop_path(kind,biome,str(index),resource)
				var atlas: String = PlantMotion.atlas("wild",path.get_file().get_basename())
				paths[path if atlas.is_empty() else atlas] = true
	for path: String in paths:
		if not AssetLoader.cache.has(path):
			AssetLoader.animation_atlases.request(path,0)

func _target_score(p: Vector2,mouse: Vector2,point: Vector2) -> float:
	if p.distance_to(mouse)<175.0:
		return mouse.distance_to(point)*0.81+p.distance_to(point)*0.19
	return p.distance_to(point)

func _interaction(action: String,args: Dictionary) -> void:
	if action=="use":
		_use()
	elif action in ["save","save_as","save_load","save_delete","save_folder"]:
		_saved_game_action(action,args)
	else:
		NetworkManager.act(action,args)
		sound.play_cue("click")

func _autosave_failed(path: String,status: int) -> void:
	if session.running and path==session.active_slot:
		ui.message("自动保存失败 · "+error_string(status))

func _saved_game_action(action: String,args: Dictionary) -> void:
	if action=="save_folder":
		var opened: Error = OS.shell_open(SaveManager.directory_path())
		if opened!=OK:
			ui.message("请按面板显示的路径打开存档目录")
		return
	if client:
		ui.message("联机世界由房主保存和管理")
		return
	var id: String = str(args.get("slot",""))
	match action:
		"save","save_as":
			if not session.running:
				return
			var former: String = session.active_slot
			var title: String = session.slot_title
			if action=="save_as":
				session.active_slot = SaveManager.new_slot()
				session.slot_title = str(args.get("title",title+"的副本")).strip_edges().left(28)
				if session.slot_title.is_empty():
					session.slot_title = title+"的副本"
			var result: Error = session.save()
			if result!=OK:
				session.active_slot = former
				session.slot_title = title
				ui.message("保存失败 · "+error_string(result))
				return
			ui.current_save = SaveManager.slot_id(session.active_slot)
			ui.open_saves()
			ui.message("已保存 · "+session.slot_title)
		"save_load":
			var settings: Dictionary = args.get("host_options",{}).duplicate()
			if settings.is_empty() and NetworkManager.host:
				settings = hosting_rules.duplicate()
			var as_host: bool = not settings.is_empty()
			settings.slot = id
			_start("resume_host" if as_host else "resume",settings)
		"save_delete":
			var result: Error = SaveManager.archive_slot(id)
			if result!=OK:
				ui.message("找不到此存档" if result==ERR_DOES_NOT_EXIST else "归档失败，请确认存档可写且没有被另一份游戏占用")
				return
			if id==ui.current_save and session.running:
				session.running = false
				_return()
			ui.open_saves(args.get("host_options",{}))
			ui.message("已归档 · "+SaveManager.archive_location)

func _use() -> void:
	if target.is_empty() or not ui.panel.is_empty():
		return
	var kind: String = target.kind
	var point: Vector2 = target.pos
	var building: bool = bool(target.get("building",false))
	if building:
		NetworkManager.act("interact",{"x":point.x,"y":point.y,"target_id":target.id})
	match kind:
		"board": ui.show_panel("board")
		"capital": ui.show_panel("board")
		"merchant","guard","refugee","profession": ui.show_panel(kind,str(target.id))
		"settler":
			if str(target.id).begins_with("capital:"):
				NetworkManager.act("npc_chat",{"id":target.id})
			else:
				ui.message(str(target.name).trim_prefix("查看 · "))
		"town_house": NetworkManager.act("enter_room",{"id":target.id})
		"room_exit": NetworkManager.act("exit_room",{})
		"guild_staff": NetworkManager.act("interior_staff",{"id":target.id})
		"visitor": ui.show_panel("haggle",target.id)
		"npc_chat": NetworkManager.act("npc_chat",{"id":target.id})
		"shelf","storage","station":
			lock_panel = {"shelf":"shop","storage":"storage","station":"craft"}[kind]
			NetworkManager.request_lock(target.id)
		"harbor": ui.show_panel("sail")
		"landmark": NetworkManager.act("interact",{"x":point.x,"y":point.y,"target_id":IslandLandmark.TARGET})
		"gather":
			NetworkManager.act("gather",{"x":point.x,"y":point.y})
			sound.play_cue("tool")
		"counter":
			var found: Dictionary = {}
			for visitor: Dictionary in presenter.zone.visitors.values():
				if visitor.state=="queue" and IslandPlayer.point(visitor).distance_to(point)<90:
					found = visitor
					break
			if found.is_empty():
				ui.message("没有正在等候结账的顾客")
			else:
				ui.show_panel("haggle",found.id)
		_:
			if not building:
				NetworkManager.act("interact",{"x":point.x,"y":point.y})

func _lock_reply(id: String,granted: bool) -> void:
	if granted:
		if not lock_panel.is_empty():
			ui.show_panel(lock_panel,id)
			lock_panel = ""
		lock_time = 0.0
	else:
		lock_panel = ""
		if ui.panel in ["shop","storage","craft"]:
			ui.close_panel()
		ui.message("容器正在使用，或你没有操作权限")

func _release_lock() -> void:
	lock_panel = ""
	NetworkManager.release_lock()

func _select(mode: String,id: String) -> void:
	patrol_points.clear()
	chosen = mode
	building_id = id
	rotation_index = 0
	brush_anchor = Vector2.INF
	ui.set_active_tool(mode)

func _selected_building() -> Dictionary:
	if chosen=="place":
		return ConfigDB.entry("buildings",building_id)
	if chosen=="move_building" and not presenter.is_empty():
		var building: Dictionary = presenter.zone.buildings.get(building_id,{})
		return ConfigDB.entry("buildings",str(building.get("kind","")))
	return {}

func _aim_building(mouse: Vector2) -> Dictionary:
	var zone: Dictionary = presenter.zone
	var tile: Vector2i = ZoneManager.tile_at(mouse)
	var building: Dictionary = {}
	if Input.is_physical_key_pressed(KEY_SHIFT):
		return zone.buildings.get("floor:"+ZoneManager.key(tile),{})
	elif target.get("building",false):
		var candidate: Dictionary = zone.buildings.get(str(target.id),{})
		if not candidate.is_empty():
			var spec: Dictionary = ConfigDB.entry("buildings",candidate.kind)
			var foot: Vector2 = WorldArt.building_contact(spec,IslandPlayer.point(candidate),int(candidate.rot))
			var head: float = foot.y if WorldArt.lying_flat(spec) else foot.y-WorldArt.height_for_style(spec,int(candidate.rot))
			var aim: Vector2 = Vector2(foot.x,clampf(mouse.y,head,foot.y))
			if mouse.distance_to(aim)<=maxf(20.0,WorldArt.building_width(spec,int(candidate.rot))*0.55):
				building = candidate
	if building.is_empty():
		building = Construction.at(zone,tile,true)
	return building

func _lift_building(mouse: Vector2) -> void:
	var zone: Dictionary = presenter.zone
	var building: Dictionary = _aim_building(mouse)
	var id: String = str(building.get("id",""))
	var error: String = Construction.relocation_error(zone,presenter.self,id)
	if not error.is_empty():
		ui.message(error)
		return
	_select("move_building",id)
	rotation_index = int(building.rot)

func _reset_tool() -> void:
	_select("","")

func _activate_quick_slot(index: int) -> void:
	if ui.mode!="world" or not ui.panel.is_empty() or presenter.is_empty():
		return
	var keys: Array = presenter.self.get("quick_slots",[])
	var key: String = str(keys[index]) if index<keys.size() else ""
	var selected_item: Dictionary = presenter.self.bag.get(key,{})
	if presenter.self.has("held_slot"):
		var selected: int = -1 if index==ui.active_quick else index
		ui.select_quick(selected)
		_reset_tool()
		NetworkManager.act("quick_select",{"slot":selected})
		if selected>=0 and selected_item.is_empty():
			ui.message("快捷栏 %d 为空 · 按 I 分配物品" % (selected+1))
		return
	ui.select_quick(index)
	_reset_tool()
	if selected_item.is_empty():
		ui.message("快捷栏 %d 为空 · 按 I 分配物品" % (index+1))
		return
	var item: Dictionary = ConfigDB.entry("items",selected_item.id)
	NetworkManager.act("quick_use",{"slot":index})
	if item.get("category","")=="seed":
		_select("plant","")

func _use_held() -> void:
	var slot: int = int(presenter.self.get("held_slot",ui.active_quick))
	if slot>=0:
		NetworkManager.act("quick_use",{"slot":slot})
	else:
		ui.message("先用 1–5 选中快捷栏物品")

func _farm_shortcut(action: String) -> void:
	if not presenter.self.has("held_slot"):
		_select(action,"")
		return
	var item: Dictionary = Inventory.held(presenter.self)
	var spec: Dictionary = ConfigDB.entry("items",str(item.get("id","")))
	if action=="plant":
		if not Inventory.held_tool(presenter.self,"hoe").is_empty():
			_select("till","")
		elif spec.get("category","")=="seed":
			_select("plant","")
		else:
			ui.message("选中锄头耕地，或选中种子播种")
		return
	if action=="water" and Inventory.held_tool(presenter.self,"can").is_empty():
		ui.message("先选中浇水壶")
		return
	if action=="fertilize" and str(item.get("id",""))!="soil":
		ui.message("先选中腐殖肥")
		return
	_select(action,"")

func _unhandled_input(event: InputEvent) -> void:
	if ui==null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_ESCAPE:
			if ui.panel=="sailing":
				get_viewport().set_input_as_handled()
				return
			if not ui.panel.is_empty():
				ui.close_panel()
			elif ui.mode=="world":
				if not chosen.is_empty(): _reset_tool()
				else: ui.show_panel("pause")
			get_viewport().set_input_as_handled()
			return
	if ui.mode!="world" or not ui.panel.is_empty() or presenter.is_empty():
		return
	var mouse: Vector2 = painter.get_global_mouse_position()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: _use()
			KEY_ENTER,KEY_KP_ENTER:
				if presenter.zone.has("interior"):
					NetworkManager.act("exit_room",{})
				else:
					NetworkManager.act("enter_room",{"id":str(target.get("id",""))})
			KEY_I,KEY_TAB: ui.show_panel("bag")
			KEY_B: ui.show_panel("build")
			KEY_M: ui.show_panel("map")
			KEY_F1: ui.show_panel("guide")
			KEY_F2: ui.show_panel("homestead")
			KEY_R: rotation_index = posmod(rotation_index+1,4)
			KEY_V: _lift_building(mouse)
			KEY_X: _select("demolish","")
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				_activate_quick_slot(int(event.physical_keycode)-int(KEY_1))
			KEY_QUOTELEFT:
				ui.select_quick(-1)
				_reset_tool()
				NetworkManager.act("quick_select",{"slot":-1})
			KEY_Q: _use_held()
			KEY_Z: _farm_shortcut("plant")
			KEY_C: _farm_shortcut("water")
			KEY_F: _farm_shortcut("fertilize")
			KEY_G: _farm_shortcut("harvest")
			KEY_SPACE:
				NetworkManager.act("roll")
				sound.play_cue("roll")
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if not event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT and chosen=="place" and brush_anchor.is_finite():
				NetworkManager.act("place_brush",{"x":mouse.x,"y":mouse.y,"start_x":brush_anchor.x,"start_y":brush_anchor.y,
					"id":building_id,"rot":rotation_index})
				brush_anchor = Vector2.INF
				sound.play_cue("tool")
				get_viewport().set_input_as_handled()
			return
		var args: Dictionary = {"x":mouse.x,"y":mouse.y}
		if chosen=="guard_patrol":
			if event.button_index==MOUSE_BUTTON_LEFT and patrol_points.size()<8:
				var point: Vector2 = ZoneManager.center(ZoneManager.tile_at(mouse))
				patrol_points.append([point.x,point.y])
			elif event.button_index==MOUSE_BUTTON_RIGHT:
				NetworkManager.act("guard_patrol",{"id":building_id,"points":patrol_points.duplicate(true)})
				_reset_tool()
			get_viewport().set_input_as_handled()
			return
		if not chosen.is_empty():
			if event.button_index==MOUSE_BUTTON_RIGHT:
				_reset_tool()
			else:
				if chosen in ["place","move_building"]:
					if chosen=="place" and Construction.brushable(_selected_building()):
						brush_anchor = mouse
						get_viewport().set_input_as_handled()
						return
					args.id = building_id
					args.rot = rotation_index
				elif chosen=="demolish":
					args.id = str(_aim_building(mouse).get("id",""))
					args.floor_only = Input.is_physical_key_pressed(KEY_SHIFT)
				elif chosen=="claim_plot" and not painter.selection_error.is_empty():
					get_viewport().set_input_as_handled()
					return
				NetworkManager.act(chosen,args)
				if chosen=="claim_plot":
					_reset_tool()
				if chosen=="move_building" and painter.selection_error.is_empty():
					_reset_tool()
				sound.play_cue("tool")
		else:
			args.heavy = event.button_index==MOUSE_BUTTON_RIGHT
			NetworkManager.act("attack",args)
		get_viewport().set_input_as_handled()

