extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_settlement_navigation()
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var network: Node = root.get_node("NetworkManager")
	network.call("attach",session,"48d75b87ccf442c7a2a1c3503c412ffe","定价巡检")
	session.call("begin",rules,49782)
	var id: String = network.get("local_id")
	var player: Dictionary = session.call("add_player",id,"定价巡检")
	var home: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	var stock: Dictionary = home.buildings["31,19"]
	player.x = stock.x
	player.y = stock.y+28.0
	var market: RefCounted = session.get("market")
	var key: String = "wheat_1"
	var quote: String = session.call("command",id,"put",{"container":stock.id,"key":key,"count":3,"unit_price":7})
	_expect(quote.contains("使用权"),"exact prices respect container leases")
	network.call("request_lock",stock.id)
	quote = session.call("command",id,"put",{"container":stock.id,"key":key,"count":3,"unit_price":7})
	_expect(quote.contains("放入") and stock.get("ask_prices",{}).get(key,0)==7,"stocking applies exact integer asking price")
	quote = session.call("command",id,"price",{"container":stock.id,"key":key,"unit_price":4.5})
	_expect(quote.contains("整数") and stock.get("ask_prices",{}).get(key,0)==7,"fractional requests leave exact price unchanged")
	var customer: Dictionary = {"id":"buyer","x":player.x,"y":player.y,"kind":"farmer","state":"queue",
		"shelf":stock.id,"key":key,"budget":45,"offer":1,"patience":8.0,"round":0}
	home.visitors[customer.id] = customer
	var gold: int = int(market.get("data").gold)
	var receipt: String = market.call("haggle",home,session.get("players"),player,customer.id,"checkout")
	_expect(receipt.contains("+7") and stock.goods[key].n==2 and market.get("data").gold==gold+7,
		"checkout debits stock and credits current posted price, not stale offer")
	var credited: int = int(market.get("data").gold)
	_expect(market.has_method("sale_count") and market.call("sale_count",player)==1,"actual sales are counted for the voyage quest")
	session.call("command",id,"price",{"container":stock.id,"key":key,"unit_price":995})
	customer.state = "queue"
	customer.offer = 1
	receipt = market.call("haggle",home,session.get("players"),player,customer.id,"checkout")
	_expect(receipt.contains("预算") and customer.state=="decline" and stock.goods[key].n==2 and market.get("data").gold==credited,
		"changed price beyond budget produces a decline without debiting stock")
	if market.has_method("shop_reports"):
		var feedback: Array = market.call("shop_reports",player)
		_expect(feedback.size()==1 and feedback[0].reason.contains("预算"),"declined sale becomes readable market feedback")
	else:
		_expect(false,"declined sale becomes readable market feedback")
	var farmer: Dictionary = root.get_node("ConfigDB").call("entry","npcs","farmer")
	var fair: int = int(market.call("_buyer_profile",farmer,stock.goods[key],45).fair)
	var markup: int = fair+1
	session.call("command",id,"price",{"container":stock.id,"key":key,"unit_price":markup})
	customer.state = "queue"
	receipt = market.call("haggle",home,session.get("players"),player,customer.id,"checkout")
	_expect(receipt.contains("愿意出的高") and stock.goods[key].n==2 and market.get("data").gold==credited,
		"a buyer can afford an item and still decline its excessive markup")
	customer.state = "haggle"
	customer.listed_quote = markup
	customer.offer = markup
	receipt = market.call("haggle",home,session.get("players"),player,customer.id,"discount")
	var negotiated: int = maxi(1,roundi(float(markup)*0.90))
	_expect(receipt.contains("议价成功") and customer.offer==negotiated and stock.ask_prices[key]==markup,
		"an agreed one-time discount preserves the asking price for future customers")
	receipt = market.call("haggle",home,session.get("players"),player,customer.id,"checkout")
	_expect(receipt.contains("+%d" % negotiated) and stock.goods[key].n==1 and market.call("sale_count",player)==2,
		"the agreed discount is charged exactly once")
	session.call("command",id,"price",{"container":stock.id,"key":key,"unit_price":0})
	_expect(not stock.get("ask_prices",{}).has(key),"zero restores adaptive pricing")
	network.call("release_lock")
	network.call("disconnect_game")
	print("Voyage pricing failures: ",failures)
	quit(failures)

func _test_settlement_navigation() -> void:
	var map_script: Script = load("res://src/core/world_map.gd")
	var island_life: RefCounted = load("res://src/systems/market/island_life.gd").new()
	var home: Dictionary = map_script.call("generate","home_island",49782,0,1,true,true)
	var spawn: Vector2 = map_script.call("spawn_point",home)
	island_life.call("_refresh_navigation",home)
	var grid: AStarGrid2D = island_life.get("grid")
	var initial: Rect2i = grid.region
	var dock: Vector2 = island_life.call("arrival",home,{},"buyer")
	var goal: Vector2 = island_life.call("open_stop",home,spawn)
	_expect(initial.get_area()<2500 and island_life.call("can_reach",dock,goal),
		"voyage customers route from the visitor entrance without allocating a full-island grid")
	for cell: Vector2i in (island_life.get("static_solids") as Dictionary):
		_expect(grid.is_point_solid(cell),"tide and other fixed obstacles remain solid")
	var far: Vector2 = spawn+Vector2(-1024,-320)
	var buildings: Script = load("res://src/systems/building/construction.gd")
	var shelf: Dictionary = buildings.call("install",home,"shelf",far,"owner",0)
	island_life.call("_refresh_navigation",home)
	var zones: Node = root.get_node("ZoneManager")
	var cell: Vector2i = zones.call("tile_at",Vector2(shelf.x,shelf.y))
	_expect(grid.region.encloses(initial) and grid.region.has_point(cell),
		"settlement navigation expands to new commerce locations")

func _expect(ok: bool,description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",description)
