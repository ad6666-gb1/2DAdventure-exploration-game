extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var maps: Script = load("res://src/core/world_map.gd")
	var market_type: Script = load("res://src/systems/market/market.gd")
	var builds: Script = load("res://src/systems/building/construction.gd")
	var clock: Node = root.get_node("TimeManager")
	clock.call("reset",rules)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 52893
	var market: RefCounted = market_type.new(rules,random)
	var home: Dictionary = maps.call("generate","home_island",52893,0,1,true)
	_step(market,home,120)
	var data: Dictionary = market.get("data")
	_expect(home.visitors.is_empty() and data.influence==0 and data.visitor_cap==0,"empty settlement does not attract visits")
	var point: Vector2 = maps.call("spawn_point",home)
	var shop: Dictionary = builds.call("install",home,"shelf",point+Vector2(0,-32),"owner",0)
	shop.goods.wood_1 = {"id":"wood","q":1,"n":20}
	builds.call("install",home,"wood_wall",point+Vector2(0,64),"owner",0)
	_step(market,home,120)
	_expect(data.influence>0 and data.visitor_cap==1 and data.arrivals==1,"stocked shelf attracts a first buyer at opening")
	var entrant: Dictionary = _buyer(home)
	_expect(not entrant.is_empty() and entrant.state in ["browse","checkout_walk"],"first visitor starts an active route")
	var buyer_id: String = str(entrant.get("id",""))
	var start: Vector2 = Vector2(float(entrant.get("x",0)),float(entrant.get("y",0)))
	var moved: bool = false
	var reached: bool = false
	var collision: bool = false
	for frame: int in range(520):
		market.call("tick",home,{},0.05)
		var buyer: Dictionary = home.visitors.get(buyer_id,{})
		if buyer.is_empty():
			break
		var current: Vector2 = Vector2(buyer.x,buyer.y)
		moved = moved or current.distance_to(start)>40.0 and buyer.action=="walk"
		collision = collision or not maps.call("walkable",home,current)
		if buyer.state=="queue":
			reached = true
			var host: Dictionary = {"id":"owner","x":buyer.x,"y":buyer.y}
			var receipt: String = market.call("haggle",home,{},host,buyer.id,"checkout")
			_expect(receipt.contains("售出") and int(shop.goods.wood_1.n)==19,"customer pays for actual stock")
			break
	_expect(moved and reached and not collision,"buyer follows a navigable route around the wall to checkout")
	var starting_influence: int = data.influence
	_step(market,home,20)
	_expect(data.influence>starting_influence and data.visitor_cap>1,"a successful sale grows lasting influence")
	builds.call("install",home,"noticeboard",point+Vector2(-96,0),"owner",0)
	builds.call("install",home,"workbench",point+Vector2(96,0),"owner",0)
	builds.call("install",home,"counter",point+Vector2(96,-96),"owner",0)
	builds.call("install",home,"garden_plot",point+Vector2(-96,-96),"owner",0)
	var peak: int = 0
	var purpose: bool = false
	for frame: int in range(850):
		market.call("tick",home,{},0.05)
		peak = maxi(peak,home.visitors.size())
		for visitor: Dictionary in home.visitors.values():
			purpose = purpose or (visitor.get("resident",false) and visitor.state=="look_at_site" and home.buildings.has(visitor.visit_site))
	_expect(data.influence>starting_influence and data.visitor_cap>1 and peak>1,"trade and added amenities grow visitor capacity")
	_expect(purpose,"a day visitor travels to inspect an existing facility")
	clock.set("elapsed",1100.0)
	_step(market,home,1000)
	_expect(home.visitors.is_empty(),"guests leave when trading closes")
	rules.call("apply",{"economy_mode":1})
	var player: Dictionary = {"id":"first-owner","gold":0}
	var before: int = home.buildings.size()
	var claim: String = market.call("acquire",home,player)
	_expect(claim.contains("已购置") and player.gold==0 and data.plots.size()==1 and home.buildings.size()==before,
		"first competitive claim works without money or prefab buildings")
	var original: Dictionary = maps.call("generate","home_island",52893,0,1)
	var old_count: int = original.buildings.size()
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	session.call("begin",rules,52893,{"zones":{"home_island":original}},true)
	_expect(original.width==52 and original.buildings.size()==old_count and bool(original.get("purposeful_life",false)),
		"old settlement keeps its terrain and fixtures while switching to purposeful visits")
	print("Frontier market coverage: peak ",peak," visitors, ",data.arrivals," arrivals, ",failures," failures")
	quit(failures)

func _buyer(home: Dictionary) -> Dictionary:
	for row: Dictionary in home.visitors.values():
		if not row.get("resident",false):
			return row
	return {}

func _step(market: RefCounted, home: Dictionary, frames: int) -> void:
	for frame: int in range(frames):
		market.call("tick",home,{},0.05)

func _expect(satisfied: bool, description: String) -> void:
	if not satisfied:
		failures += 1
		printerr("FAIL ",description)
