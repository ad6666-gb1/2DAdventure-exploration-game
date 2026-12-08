extends SceneTree

var net: Node
var game: Node
var status: Dictionary = {}
var locks: Dictionary = {}
var port: int = 42735
var discovery: int = 42734
var role: String
var found: bool = false
var disconnected: bool = false
var frames: int = 0
var expanded_route: bool = false
var voyage_route: bool = false
var wide_route: bool = false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size()<2:
		quit(1)
		return
	role = args[0]
	port = args[1].to_int()
	expanded_route = "--expanded-route" in args
	voyage_route = "--voyage-route" in args
	wide_route = "--wide-route" in args
	discovery = port-1
	net = root.get_node("NetworkManager")
	game = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	net.connect("snapshot_received",func(packet: Dictionary) -> void:
		status=packet
		frames+=1)
	net.connect("lock_result",func(container: String, granted: bool) -> void: locks[container]=granted)
	root.get_node("EventBus").connect("session_ended",func(reason: String) -> void:
		disconnected=true
		print("Disconnected: ",reason))
	var index: int = role.to_int()
	net.call("attach",game,("%032d" % (index+190)),"测试 %s" % role)
	if role=="host":
		if voyage_route:
			await _host_voyage()
		else:
			await _host()
	else:
		await _client(index)

func _host() -> void:
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,5572)
	game.set("expanded_maps",expanded_route)
	game.set("active_slot","user://lan-test.save")
	game.call("add_player",net.get("local_id"),"房主")
	var result: int = net.call("host_game",port,"验收房间",discovery)
	if result!=OK:
		_fail("host create_bind %d" % result)
		return
	print("HOST READY")
	var until: int = Time.get_ticks_msec()+29000
	var observed: int = 0
	var tested_sleep: bool = false
	var sleep_done: bool = false
	var clock: Node = root.get_node("TimeManager")
	var move_seen: bool = false
	var builder_seen: bool = false
	var locked: bool = false
	var travel_seen: bool = false
	var join_events: int = 0
	var wrote: bool = false
	var roster_peak: int = 0
	var previous_count: int = 0
	var first: String = ("%032d" % 191).sha256_text().left(32)
	var second: String = ("%032d" % 192).sha256_text().left(32)
	var home: Dictionary = root.get_node("ZoneManager").get("zones")["home_island"]
	var shelf: Dictionary = home.buildings["31,19"]
	var initialized: Dictionary = {}
	while Time.get_ticks_msec()<until:
		await process_frame
		game.call("tick",0.016)
		var players: Dictionary = game.get("players")
		var roster: Dictionary = game.get("online")
		roster_peak = maxi(roster_peak,roster.size())
		if roster.size()>previous_count: join_events += roster.size()-previous_count
		previous_count = roster.size()
		for uuid: String in [first,second]:
			if roster.has(uuid) and not initialized.has(uuid):
				initialized[uuid] = true
				players[uuid].x = float(shelf.x)
				players[uuid].y = float(shelf.y)+34.0
		if players.has(first) and not travel_seen:
			var p: Dictionary = players[first]
			if p.zone=="biome_meadow_1": travel_seen=true
		if players.has(second):
			move_seen = move_seen or float(players[second].x) > float(shelf.x)+5.0
			var b: Dictionary = home.buildings.get("30,21",{})
			builder_seen = builder_seen or b.get("owner","")==second
		var leases: Dictionary = net.get("leases")
		if not locked and not leases.is_empty() and players.has(first):
			locked = leases.values()[0].owner==first
		if locked and builder_seen and leases.is_empty() and not wrote:
			var first_player: Dictionary = players[first]
			first_player.x = 528.0
			first_player.y = 432.0
			wrote = true
		if travel_seen and join_events>=9 and roster.size()==8:
			observed+=1
			if observed>=60 and not tested_sleep:
				tested_sleep = true
				for uuid: String in roster:
					players[uuid].zone = "home_island"
					players[uuid].x = 752.0
					players[uuid].y = 816.0
				game.call("command",net.get("local_id"),"interact",{"x":752.0,"y":784.0})
		if tested_sleep and int(clock.get("day"))==2:
			sleep_done = true
		if sleep_done and observed>=160:
			break
	var saved: int = game.call("save")
	var reloaded: Dictionary = root.get_node("SaveManager").call("read_world","user://lan-test.save")
	net.call("disconnect_game")
	if roster_peak != 8 or not move_seen or not builder_seen or not locked or not travel_seen or not sleep_done or join_events<9 or saved!=OK or reloaded.get("zones",{}).size()!=2 or int(reloaded.get("clock",{}).get("day",0))!=2:
		_fail("server: peak=%d move=%s build=%s lock=%s travel=%s joins=%d sleep=%s save=%d" % [roster_peak,move_seen,builder_seen,locked,travel_seen,join_events,sleep_done,saved])
		return
	print("PASS host: peak 8, movement, authority build, lock, zone travel, rejoin, synchronized sleep, save")
	quit(0)

func _client(index: int) -> void:
	if index==7:
		var result: int = net.call("start_discovery",discovery)
		if result!=OK:
			_fail("LAN discovery bind failed: %d" % result)
			return
		if not await _until(func() -> bool: return not net.get("rooms").is_empty(),7.0):
			_fail("LAN broadcast beacon not received")
			return
		found = true
		print("PASS LAN broadcast discovery")
	var connect_result: int = net.call("join_game","127.0.0.1",port)
	if connect_result!=OK:
		_fail("client create: %d" % connect_result)
		return
	if not await _until(func() -> bool: return not status.is_empty(),8.0):
		_fail("no authoritative snapshot")
		return
	if not status.zone.id=="home_island":
		_fail("initial zone wrong")
		return
	if voyage_route:
		await _client_voyage(index)
		return
	if not await _until(func() -> bool: return status.zone.visitors.values().any(func(row: Dictionary)->bool:return row.get("resident",false)),3.5):
		_fail("autonomous islanders did not appear in the client snapshot")
		return
	if index==1:
		if not await _until(func() -> bool: return status.self.x > 1000,4.0):
			_fail("fixture not applied")
			return
		net.call("request_lock","31,19")
		if not await _until(func() -> bool: return locks.get("31,19",false),4.0):
			_fail("first player could not lock shelf")
			return
		net.call("act","put",{"container":"31,19","key":"wheat_1","count":1,"ratio":1.0})
		await create_timer(0.22).timeout
		net.call("act","appearance",{"style":{"gender":1,"hair":4,"outfit":3}})
		if not await _until(func() -> bool: return int(status.self.get("appearance",{}).get("outfit",-1))==3,2.0):
			_fail("multiplayer appearance did not replicate")
			return
		await create_timer(1.55).timeout
		net.call("release_lock")
		if not await _until(func() -> bool: return status.self.x<600,5.0):
			_fail("portal fixture not applied")
			return
		net.call("act","travel",{"x":528.0,"y":400.0})
		if not await _until(func() -> bool: return status.zone.id=="biome_meadow_1",6.0):
			_fail("client did not receive zone change")
			return
		if status.actors.size()!=1 or status.zone.enemies.is_empty():
			_fail("cross-zone actors leaked or enemy snapshot missing")
			return
		if expanded_route and (int(status.zone.width)!=104 or int(status.zone.height)!=84 or not status.zone.get("frontier",false)):
			_fail("client did not receive the full expanded biome")
			return
		net.call("disconnect_game")
		status = {}
		await create_timer(0.6).timeout
		net.call("join_game","127.0.0.1",port)
		if not await _until(func() -> bool: return not status.is_empty() and status.zone.id=="biome_meadow_1",5.0):
			_fail("reconnect did not restore character zone")
			return
		if int(status.self.bag.wheat_1.n)!=3:
			_fail("reconnect rolled back inventory")
			return
		if int(status.self.get("appearance",{}).get("hair",-1))!=4:
			_fail("reconnect rolled back avatar customization")
			return
		print("PASS client 1: lock, stock, zone isolation, reconnect preserves bag, zone and customized appearance")
	elif index==2:
		if not await _until(func() -> bool: return status.self.x > 1000,4.0):
			_fail("fixture not applied")
			return
		await create_timer(0.68).timeout
		net.call("request_lock","31,19")
		if not await _until(func() -> bool: return locks.has("31,19"),4.0) or locks.get("31,19",true):
			_fail("concurrent lock was not denied")
			return
		net.call("act","place",{"x":976.0,"y":688.0,"id":"wood_floor","rot":0})
		await create_timer(0.12).timeout
		net.call("act","place",{"x":976.0,"y":688.0,"id":"wood_wall","rot":0})
		for i: int in range(7):
			net.call("send_move",Vector2.RIGHT,false)
			await create_timer(0.05).timeout
		if not await _until(func() -> bool: return status.zone.buildings.has("30,21"),5.0):
			_fail("authoritative remote building absent")
			return
		net.call("act","interact",{"x":976.0,"y":688.0,"target_id":"30,21"})
		if not await _until(func() -> bool: return status.zone.buildings.get("30,21",{}).get("use_kind","")=="masonry",4.0):
			_fail("the client did not receive the authoritative building interaction motion")
			return
		print("PASS client 2: duplicate lock denied, movement, building interaction and NPC snapshots acknowledged")
	else:
		if not await _until(func() -> bool: return int(status.online_count)==8,12.0):
			_fail("client failed to see eight players")
			return
		print("PASS client ",index," received ",frames," snapshots for eight-player room")
	if not await _until(func() -> bool: return not status.is_empty() and status.zone.id=="home_island" and is_equal_approx(float(status.self.x),752.0),15.0):
		_fail("sleep fixture not replicated")
		return
	net.call("act","interact",{"x":752.0,"y":784.0})
	if not await _until(func() -> bool: return int(status.clock.day)==2,8.0):
		_fail("shared morning was not replicated")
		return
	print("PASS client ",index," received synchronized morning")
	await create_timer(2.0).timeout
	net.call("disconnect_game")
	quit(0)

func _host_voyage() -> void:
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false,"map_scale":10 if wide_route else 1})
	game.call("begin",rules,5572,{},true,true,true)
	game.set("active_slot","user://lan-voyage-test.save")
	game.call("add_player",net.get("local_id"),"房主")
	game.get("campaign").chapter = 2
	var result: int = net.call("host_game",port,"航海验收",discovery)
	if result!=OK:
		_fail("voyage host create_bind %d" % result)
		return
	print("HOST READY")
	var maps: Node = root.get_node("ZoneManager")
	var zones: Dictionary = maps.get("zones")
	var home: Dictionary = zones.home_island
	var quay: Vector2 = maps.call("center",Vector2i(int(home.harbor[0]),int(home.harbor[1])))
	var first: String = ("%032d" % 191).sha256_text().left(32)
	var roster: Dictionary = game.get("online")
	var players: Dictionary = game.get("players")
	var placed: bool = false
	var left: bool = false
	var returned: bool = false
	var saw_room: bool = false
	var exited_room: bool = false
	var saw_cabin: bool = false
	var reached_eight: bool = false
	var expanded_capital: bool = false
	var expires: int = Time.get_ticks_msec()+23500
	while Time.get_ticks_msec()<expires:
		await process_frame
		reached_eight = reached_eight or roster.size()==8
		if reached_eight and not expanded_capital:
			expanded_capital = true
			game.call("_new_day",3,false)
		if roster.has(first):
			var captain: Dictionary = players[first]
			if not placed:
				captain.x = quay.x
				captain.y = quay.y
				placed = true
			saw_cabin = saw_cabin or captain.has("voyage_trip")
			if captain.zone=="biome_meadow_1" and not left:
				left = true
				var landing: Vector2 = Vector2(captain.x,captain.y)
				game.get("combat").call("create_enemy",zones.biome_meadow_1,"hare",landing+Vector2(0,-62))
			if left and captain.zone==home.id and not returned:
				returned = true
				var entrance: Dictionary = home.town_houses["capital:merchant"]
				captain.x = entrance.x
				captain.y = float(entrance.y)+20.0
			saw_room = saw_room or str(captain.zone).begins_with("interior:")
			exited_room = exited_room or (saw_room and captain.zone==home.id)
		game.call("tick",0.017)
		if exited_room and roster.size()==1:
			break
	if not (left and saw_cabin and returned and exited_room and reached_eight) or game.call("save")!=OK:
		_fail("voyage authority left=%s cabin=%s returned=%s indoor=%s peak_eight=%s" % [left,saw_cabin,returned,exited_room,reached_eight])
		return
	print("PASS host: eight peers, campaign authority, dock crossing, guild interior and save")
	net.call("disconnect_game")
	quit(0)

func _client_voyage(index: int) -> void:
	var factor: int = 10 if wide_route else 1
	var has_chart_source: bool = status.zone.has("wide") if wide_route else not str(status.zone.get("voyage_chart","")).is_empty()
	if int(status.zone.width)!=364*factor or int(status.zone.height)!=294*factor or not has_chart_source:
		_fail("initial voyage terrain packet was incomplete")
		return
	if not await _until(func() -> bool: return int(status.get("campaign",{}).get("chapter",-1))==2 and int(status.online_count)==8,10.0):
		_fail("voyage chapter or eight-player roster was not received")
		return
	if not await _until(func() -> bool: return status.zone.get("town_houses",{}).size()>=5 and status.zone.get("settlers",{}).size()>=5,4.0):
		_fail("capital buildings and live residents did not synchronize")
		return
	net.call("act","quick_select",{"slot":1})
	net.call("act","quest",{"id":"plot","mode":"track"})
	if not await _until(func() -> bool: return status.actors[status.self.id].get("held_item","")=="starter_axe" and status.self.get("quest_log",{}).get("tracking","")=="plot",4.0):
		_fail("selected tool or private quest tracking did not synchronize")
		return
	if index==1:
		var dock_y: float = float(status.zone.harbor[1])*32.0+16.0
		if not await _until(func() -> bool: return is_equal_approx(float(status.self.y),dock_y),4.0):
			_fail("voyage boarding position missing")
			return
		net.call("act","sail",{"id":"meadow"})
		if not await _until(func() -> bool: return status.self.has("voyage_trip"),3.0):
			_fail("voyage trip state was not received")
			return
		if not await _until(func() -> bool: return status.zone.id=="biome_meadow_1" and not status.zone.enemies.is_empty(),9.0):
			_fail("voyage peer did not receive arrival and nearby fauna")
			return
		if int(status.zone.width)!=364*factor or status.actors.size()!=1 or status.self.has("voyage_trip") or not status.zone.enemies.values().any(func(mob: Dictionary) -> bool: return mob.has("satiety")):
			_fail("voyage packet omitted terrain, isolation, trip clearance or ecology")
			return
		net.call("act","sail",{"id":"home_island"})
		if not await _until(func() -> bool: return status.zone.id=="home_island" and not status.self.has("voyage_trip"),9.0):
			_fail("voyage return did not replicate")
			return
		if not await _until(func() -> bool:
			var guild: Dictionary = status.zone.get("town_houses",{}).get("capital:merchant",{})
			return not guild.is_empty() and is_equal_approx(float(status.self.y),float(guild.y)+20.0),4.0):
			_fail("guild entrance position was not synchronized")
			return
		net.call("act","enter_room",{"id":"capital:merchant"})
		if not await _until(func() -> bool: return status.zone.get("interior",{}).get("theme","")=="guild" and status.zone.get("settlers",{}).size()==2,4.0):
			_fail("the guild layout and service staff did not arrive")
			return
		if status.actors.size()!=1 or not status.market.get("professions",{}).has("capital:merchant"):
			_fail("guild isolation or resident shop metadata was missing")
			return
		net.call("act","exit_room",{})
		if not await _until(func() -> bool: return status.zone.id=="home_island",4.0):
			_fail("guild exit did not synchronize")
			return
		print("PASS client 1: charter, %dx%d sailing destination, ecology, guild layout, shop and exit" % [364*factor,294*factor])
	else:
		await create_timer(11.4).timeout
		if status.zone.id!="home_island" or status.self.has("voyage_trip"):
			_fail("another player's crossing changed this peer's zone")
			return
		print("PASS client ",index,": large home chart and independent voyage state")
	net.call("disconnect_game")
	quit(0)

func _until(condition: Callable,seconds: float) -> bool:
	var stop: int = Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<stop:
		if condition.call(): return true
		await process_frame
	return false

func _fail(detail: String) -> void:
	printerr("FAIL ",role,": ",detail)
	net.call("disconnect_game")
	quit(1)

