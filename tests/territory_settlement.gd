extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var market_script: Script = load("res://src/systems/market/market.gd")
	var builder: Script = load("res://src/systems/building/construction.gd")
	var settlement: Script = load("res://src/systems/market/settlement.gd") if ResourceLoader.exists("res://src/systems/market/settlement.gd") else null
	if not builder.can_instantiate() or not market_script.can_instantiate() or settlement==null or not settlement.can_instantiate():
		printerr("FAIL territory, repair and settler interfaces are available")
		quit(1)
		return
	var home: Dictionary = {"id":"home_island","biome":"home_island","width":92,"height":76,"spawn":[45,41],
		"terrain":{},"props":{},"buildings":{},"occupancy":{},"farms":{},"portals":{},"enemies":{},"expansion_enabled":true}
	var player: Dictionary = {"id":"owner","x":1456.0,"y":1328.0,"gold":300,"bag":{},"equipment":{}}
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 65172
	var rules: Resource = WorldRulesConfig.new()
	var market: RefCounted = market_script.new(rules,rng)
	var point := Vector2(1488,1328)
	var wall: Dictionary = builder.call("install",home,"wood_wall",point,player.id,0)
	home.terrain["46,41"] = "path"
	_expect(str(market.call("acquire",home,player,point)).begins_with("已"),"first plot may be selected in shared economy")
	var land: Dictionary = market.get("data")
	var plot: String = market.call("plot_at",point)
	_expect(not plot.is_empty() and wall.hp==140 and builder.call("max_hp",wall)==140.0,"existing buildings receive twice their ordinary durability")
	wall.hp = 70
	_expect(str(builder.call("repair",home,player,wall.id)).contains("材料") and wall.hp==70,"unaffordable repair leaves durability untouched")
	var inventory: Script = load("res://src/core/inventory.gd")
	inventory.call("give",player.bag,"wood",8)
	_expect(str(builder.call("repair",home,player,wall.id)).begins_with("已") and wall.hp==140 and inventory.call("count",player.bag,"wood")<8,"repair spends resources and restores the boosted maximum")
	var original: Rect2 = builder.call("plot_rect",land.plots[plot])
	land.gold = 500
	_expect(str(market.call("upgrade",player,home,plot)).begins_with("已"),"a chosen plot upgrades")
	_expect(str(market.call("expand",home,player,plot,"east")).begins_with("已"),"an upgraded plot can expand on a selected side")
	var expanded: Rect2 = builder.call("plot_rect",land.plots[plot])
	_expect(expanded.size.x>original.size.x and expanded.position==original.position,"expansion extends only the chosen edge")
	var other: Dictionary = {"id":"other","x":player.x,"y":player.y,"gold":900,"bag":{}}
	_expect(not str(market.call("acquire",home,other,point)).begins_with("已"),"plot claims cannot overlap the owner's territory")
	_expect(home.terrain["46,41"]=="path","placement, bonuses and repair preserve the underlying terrain")
	_test_build_boundary(builder,home,land,player,expanded)
	_test_settlement(settlement,home,land,player,plot,rng)
	if failures==0:
		print("PASS plot selection, doubled durability, repairs, capital parcels and guard recruitment")
	quit(failures)

func _test_build_boundary(builder: Script,home: Dictionary,land: Dictionary,player: Dictionary,lot: Rect2) -> void:
	var db: Node = root.get_node("ConfigDB")
	var ordinary: Dictionary = db.call("entry","buildings","wood_floor")
	var station: Dictionary = db.call("entry","buildings","workbench").duplicate(true)
	station.grid_size = [2,1]
	var last: Vector2 = Vector2(lot.end.x-16.0,lot.get_center().y)
	var outside: Vector2 = last+Vector2(32,0)
	var former := Vector2(player.x,player.y)
	player.x = last.x
	player.y = last.y+32.0
	var permissions: Dictionary = {"shared":true,"plots":land.plots}
	_expect(str(builder.call("placement_error",home,player,ordinary,outside,0,[],permissions)).contains("地皮"),
		"shared treasury does not allow construction outside an owned plot")
	_expect(str(builder.call("placement_error",home,player,station,last,0,[],permissions)).contains("地皮"),
		"the entire footprint must fit inside the same owned plot")
	home.town_reserved = {"%d,%d" % [int(outside.x/32.0),int(outside.y/32.0)]:true}
	_expect(str(builder.call("placement_error",home,player,ordinary,outside,0,[],permissions)).contains("公共"),
		"public town grounds reject player flooring independently of the economy mode")
	home.erase("town_reserved")
	player.x = former.x
	player.y = former.y

func _test_settlement(settlement: Script, home: Dictionary, land: Dictionary, player: Dictionary, plot: String, rng: RandomNumberGenerator) -> void:
	settlement.call("install_capital",home)
	_expect(home.get("town_houses",{}).size()>=3 and home.get("settlers",{}).size()==home.town_houses.size(),"capital starts with a house per resident")
	var initial: int = home.town_houses.size()
	settlement.call("new_day",home,9)
	settlement.call("new_day",home,9)
	_expect(home.town_houses.size()>initial and home.settlers.size()==home.town_houses.size(),"later residents establish one permanent home each")
	var expedition: Dictionary = {"id":"biome_meadow_1","biome":"meadow","width":51,"height":51,"cycle":0,"spawn":[25,44],
		"terrain":{},"occupancy":{},"buildings":{},"props":{},"portals":{}}
	player.zone = expedition.id
	player.x = 816.0
	player.y = 816.0
	var state: RefCounted = settlement.new()
	for day: int in range(2,52):
		state.call("discover",home,{expedition.id:expedition},{player.id:player},land,day,rng)
	var refugees: Dictionary = land.get("refugees",{})
	_expect(refugees.size()==settlement.call("refugee_capacity",land.plots[plot]),"field encounters respect the plot's resident cap")
	if refugees.is_empty():
		return
	var refugee: Dictionary = refugees.values()[0]
	player.x = refugee.x
	player.y = refugee.y
	_expect(str(settlement.call("recruit",home,land,player,refugee.id)).begins_with("已") and refugee.role=="guard" and refugee.zone==home.id,
		"field recruits take up a real post in the home plot")
	load("res://src/core/inventory.gd").call("give",player.bag,"starter_sword",1,1)
	var key: String = QualityTier.stack_key("starter_sword",1)
	var exact: Dictionary = player.bag[key].duplicate(true)
	_expect(str(settlement.call("equip",land,player,refugee.id,key)).begins_with("已") and not player.bag.has(key),"equipping transfers the real bag item")
	_test_patrol(state,settlement,home,land,player,refugee)
	_expect(str(settlement.call("dismiss",land,player,refugee.id)).begins_with("已") and not refugees.has(refugee.id) and player.bag[key]==exact,
		"dismissing removes the guard and returns the original equipment")
	for day: int in range(52,102):
		state.call("discover",home,{expedition.id:expedition},{player.id:player},land,day,rng)
	_expect(refugees.size()==settlement.call("refugee_capacity",land.plots[plot]),"dismissing opens a later field encounter slot")

func _test_patrol(state: RefCounted,settlement: Script,home: Dictionary,land: Dictionary,player: Dictionary,guard: Dictionary) -> void:
	var start := Vector2(guard.x,guard.y)
	var goal := start+Vector2(0,32)
	var builder: Script = load("res://src/systems/building/construction.gd")
	if not builder.call("plot_rect",land.plots[guard.plot]).has_point(goal):
		goal = start-Vector2(0,32)
	_expect(str(settlement.call("set_patrol",home,land,player,guard.id,[[goal.x,goal.y]])).begins_with("已"),
		"the owner can set a patrol point within the plot")
	var combat: RefCounted = load("res://src/systems/combat/combat.gd").new(RandomNumberGenerator.new(),WorldRulesConfig.new(),
		func(_zone: Dictionary,_mob: Dictionary,_owner: String) -> void: pass,
		func(_player: Dictionary,_damage: float,_where: Vector2) -> void: pass)
	state.call("tick",home,land,combat,.24)
	var patrol := Vector2(guard.x,guard.y)
	_expect(patrol.distance_to(goal)<start.distance_to(goal) and guard.action=="walk","the guard follows its assigned route")
	var enemy: Dictionary = combat.call("create_enemy",home,"slime",patrol+Vector2.DOWN*9)
	var hp: float = enemy.hp
	state.call("tick",home,land,combat,.1)
	_expect(guard.action=="attack" and guard.actor_item=="starter_sword" and enemy.hp==hp,"guard raises its equipped weapon before striking")
	state.call("tick",home,land,combat,.43)
	_expect(enemy.hp<hp,"guard resolves damage after the windup")

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",label)
