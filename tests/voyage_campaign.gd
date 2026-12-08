extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	var network: Node = root.get_node("NetworkManager")
	var maps: Node = root.get_node("ZoneManager")
	var saves: Node = root.get_node("SaveManager")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var map_script: Script = load("res://src/core/world_map.gd")
	var inventory: Script = load("res://src/core/inventory.gd")
	var plan: Script = load("res://src/core/voyage_campaign.gd")
	network.call("attach",session,"b5b0d8ff9f8f7ba854fca91dd2ecf1ee","海图巡检")
	var id: String = network.get("local_id")
	session.call("begin",rules,49831,{},true,true)
	var player: Dictionary = session.call("add_player",id,"海图巡检")
	var home: Dictionary = maps.get("zones").home_island
	var spawn: Vector2 = map_script.call("spawn_point",home)
	var shelves: Vector2 = spawn+Vector2(0,-32)
	var bench: Vector2 = spawn+Vector2(64,32)
	var quay: Vector2 = maps.call("center",map_script.call("harbor_tile",home))
	var market: RefCounted = session.get("market")
	_expect(home.portals.is_empty(),"new worlds have no travel portals")
	_expect(not session.call("command",id,"sail",{"id":"meadow"}).is_empty() and not player.has("voyage_trip"),"remote boarding is rejected")
	_expect(session.call("command",id,"place",{"id":"workbench","x":bench.x,"y":bench.y}).contains("潮线上的第一单"),"workbench starts locked")
	_expect(session.call("command",id,"place_brush",{"id":"copper_floor","x":bench.x,"y":bench.y}).contains("造船凭证"),"brush building uses the same blueprint gate")
	var existing_station: Dictionary = load("res://src/systems/building/construction.gd").call("install",home,"furnace",spawn+Vector2(-64,32),id,0)
	network.call("request_lock",existing_station.id)
	_expect(session.call("command",id,"craft",{"container":existing_station.id,"id":"bar_bronze"}).contains("造船凭证"),"crafting checks the blueprint even at an existing station")
	network.call("release_lock")
	inventory.call("give",player.bag,"wood",48,1)
	inventory.call("give",player.bag,"stone",12,1)
	var placement: String = session.call("command",id,"place",{"id":"shelf","x":shelves.x,"y":shelves.y})
	_expect(placement.begins_with("已建造"),"starter shelf can be built")
	var shelf: Dictionary = home.buildings[maps.call("key",maps.call("tile_at",shelves))]
	network.call("request_lock",shelf.id)
	var put: String = session.call("command",id,"put",{"container":shelf.id,"key":"wood_1","count":20,"unit_price":1})
	network.call("release_lock")
	_expect(put.contains("放入"),"stocking goes through the normal command")
	_sells(session,market,home,player,shelf,1)
	session.call("_update_campaign",home)
	_expect(session.get("campaign").chapter==1,"real sales unlock carpentry")
	placement = session.call("command",id,"place",{"id":"workbench","x":bench.x,"y":bench.y})
	_expect(placement.begins_with("已建造"),"newly unlocked carpentry can be built")
	player.x = quay.x
	player.y = quay.y
	_expect(session.call("command",id,"travel",{"x":quay.x,"y":quay.y}).contains("航线") and player.zone==home.id,
		"the old travel command cannot activate a portal at a dock")
	_expect(session.call("command",id,"interact",{"x":quay.x,"y":quay.y}).contains("航线") and player.zone==home.id,
		"old interaction cannot bypass the crossing")
	_expect(session.call("command",id,"sail",{"id":"meadow"}).contains("造船凭证"),"the first route requires settlement trade")
	_sells(session,market,home,player,shelf,2)
	session.call("_update_campaign",home)
	_expect(session.get("campaign").chapter==2,"three sales and bench open the first route")
	var embarked: String = session.call("command",id,"sail",{"id":"meadow"})
	_expect(embarked=="已登船" and player.zone==home.id and player.has("voyage_trip"),"legal embarkation starts the crossing")
	if not player.has("voyage_trip"):
		quit(1)
		return
	var combat: RefCounted = session.get("combat")
	session.call("_advance_voyage",player,4.0)
	_expect(player.zone==home.id,"crossing honors its duration")
	session.call("_finish_zone_work",true)
	session.call("_advance_voyage",player,0.6)
	var first_island: Dictionary = maps.get("zones").get("biome_meadow_1",{})
	_expect(player.zone=="biome_meadow_1" and not player.has("voyage_trip") and not first_island.is_empty(),"crossing arrives in the expanded meadow")
	if first_island.is_empty():
		quit(1)
		return
	_expect(Vector2(player.x,player.y)==maps.call("center",map_script.call("harbor_tile",first_island)),"passengers land on the quay contact tile")
	var routes: Array[String] = ["meadow","fungal","ruins","volcanic","winter","void"]
	for index: int in range(routes.size()):
		var biome: String = routes[index]
		var zone: Dictionary = first_island if index==0 else map_script.call("generate",biome,49831,0,1,true,true)
		var boss_id: String = ""
		if index==0:
			for enemy: Dictionary in zone.enemies.values():
				if enemy.kind=="boss_meadow":
					boss_id = enemy.id
		else:
			var boss: Dictionary = combat.call("create_enemy",zone,"boss_"+biome,maps.call("center",map_script.call("boss_tile",zone)))
			boss_id = boss.id
		_expect(not boss_id.is_empty(),"a territory boss is present in "+biome)
		combat.call("hurt_enemy",zone,boss_id,99999.0,id)
		if index+1<routes.size():
			_expect(not plan.call("route_open",session.get("campaign"),session.get("unlocks"),routes[index+1]),"defeating a boss alone does not open "+routes[index+1])
		_sells(session,market,home,player,shelf,1 if index==0 else 2)
		session.call("_update_campaign",home)
		_expect(int(session.get("campaign").chapter)==index+3,"combat and trade jointly advance after "+biome)
		if index+1<routes.size():
			_expect(plan.call("route_open",session.get("campaign"),session.get("unlocks"),routes[index+1]),"next route opens after combat and trade")
	var path: String = "user://voyage-campaign-"+str(Time.get_ticks_usec())+".save"
	session.set("active_slot",path)
	_expect(session.call("save")==OK,"the campaign saves")
	var restored: Dictionary = saves.call("read_world",path)
	session.call("begin",rules,49831,restored,true,true)
	_expect(session.get("campaign").chapter==8 and session.get("unlocks").has("key_void"),"all chapters and keys survive reload")
	_expect(session.get("market").call("sale_count",session.get("players")[id])==14,"lifetime sales survive reload")
	DirAccess.remove_absolute(path)
	_test_commission(session,maps,rules,id,map_script,inventory)
	_test_migration(session,maps,rules,id,map_script,plan)
	print("Voyage campaign failures: ",failures)
	quit(failures)

func _test_commission(session: Node,maps: Node,rules: Resource,id: String,map_script: Script,inventory: Script) -> void:
	session.call("begin",rules,49831,{},true,true)
	var player: Dictionary = session.call("add_player",id,"商会巡检")
	var home: Dictionary = maps.get("zones").home_island
	var origin: Vector2 = map_script.call("spawn_point",home)
	var construction: Script = load("res://src/systems/building/construction.gd")
	construction.call("install",home,"workbench",origin+Vector2(64,32),id,0)
	construction.call("install",home,"noticeboard",origin+Vector2(0,-32),id,0)
	session.get("campaign").chapter = 1
	var order: String = "order_frontier_timber"
	var definition: Dictionary = root.get_node("ConfigDB").call("entry","npcs",order)
	inventory.call("give",player.bag,str(definition.item_id),int(definition.count)-1,1)
	var receipt: String = session.call("command",id,"order",{"id":order})
	_expect(receipt.begins_with("已交付") and session.get("campaign").orders==0,"partial commissions do not unlock sailing")
	inventory.call("give",player.bag,str(definition.item_id),1,1)
	receipt = session.call("command",id,"order",{"id":order})
	session.call("_update_campaign",home)
	_expect(receipt.begins_with("商会结算") and session.get("campaign").chapter==2,"a completed commission substitutes for three sales")

func _test_migration(session: Node,maps: Node,rules: Resource,id: String,map_script: Script,plan: Script) -> void:
	session.call("begin",rules,5572,{},true,false)
	var home: Dictionary = maps.get("zones").home_island
	var origin: Vector2 = map_script.call("spawn_point",home)
	var scene: Script = load("res://src/systems/building/construction.gd")
	var shelf: Dictionary = scene.call("install",home,"shelf",origin+Vector2(0,-32),id,0)
	var saved: Dictionary = session.call("_save_snapshot").duplicate(true)
	saved.erase("campaign")
	session.call("begin",rules,5572,saved,true,true)
	var migrated: Dictionary = maps.get("zones").home_island
	var campaign: Dictionary = session.get("campaign")
	_expect(migrated.width==home.width and migrated.buildings.has(shelf.id) and migrated.has("anchorage"),"migration adds a dock without resizing or clearing the settlement")
	_expect(migrated.portals.is_empty(),"migration retires all old portal markers")
	var dock: Array = migrated.harbor.duplicate()
	migrated.portals[maps.call("key",Vector2i(int(dock[0]),int(dock[1])))] = "meadow"
	map_script.call("register_legacy_harbor",migrated)
	_expect(migrated.harbor==dock and migrated.portals.is_empty(),"a previous sailing save retains its dock while dropping the old marker")
	_expect(campaign.adopted and plan.call("permits",campaign,7) and plan.call("route_open",campaign,{},"meadow"),"old saves retain unlocked construction and the existing first route")

func _sells(session: Node,market: RefCounted,home: Dictionary,player: Dictionary,shelf: Dictionary,count: int) -> void:
	for index: int in range(count):
		var buyer: String = "buyer"+str(market.call("sale_count",player))
		home.visitors[buyer] = {"id":buyer,"x":player.x,"y":player.y,"kind":"farmer","state":"queue",
			"shelf":shelf.id,"key":"wood_1","budget":45,"offer":1,"patience":8.0}
		var receipt: String = market.call("haggle",home,session.get("players"),player,buyer,"checkout")
		_expect(receipt.contains("+1"),"checkout credits the posted price")
		home.visitors.erase(buyer)

func _expect(ok: bool,description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",description)
