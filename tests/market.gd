extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	game.call("begin",rules,71019)
	var net: Node = root.get_node("NetworkManager")
	net.call("attach",game,"22222222222222222222222222222222","测试商人")
	var id: String = net.get("local_id")
	var p: Dictionary = game.call("add_player",id,"测试商人")
	var zones: Dictionary = root.get_node("ZoneManager").get("zones")
	var home: Dictionary = zones.home_island
	var shelf: Dictionary = home.buildings["31,19"]
	var market: RefCounted = game.get("market")
	p.x = float(shelf.x)
	p.y = float(shelf.y)+29.0
	var attempt: String = game.call("command",id,"put",{"container":shelf.id,"key":"wheat_1","count":1})
	_expect(attempt.contains("使用权"),"stocking without a lease is rejected")
	net.call("request_lock",shelf.id)
	attempt = game.call("command",id,"put",{"container":shelf.id,"key":"wheat_1","count":3,"ratio":1.30})
	_expect(attempt.contains("已放入") and int(shelf.goods.wheat_1.n)==3,"shelf stock is transferred exactly once")
	var buyer: Dictionary = {"id":"test-buyer","x":p.x,"y":p.y,"shelf":shelf.id,"key":"wheat_1","offer":20,
		"kind":"farmer","state":"haggle","patience":10.0,"round":0,"budget":45}
	home.visitors[buyer.id] = buyer
	attempt = market.call("haggle",home,game.get("players"),p,buyer.id,"sample")
	_expect(attempt.contains("成功") and buyer.state=="queue","sample strategy completes negotiation")
	var initial: int = int(market.get("data").gold)
	attempt = market.call("haggle",home,game.get("players"),p,buyer.id,"checkout")
	_expect(attempt.contains("售出") and int(market.get("data").gold)==initial+20 and int(shelf.goods.wheat_1.n)==2,"settlement debits shelf and credits shared ledger")
	_expect(int(p.gold)==90 and market.get("data").ledger.has("shared"),"shared sale leaves personal wallet alone")
	rules.call("apply",{"economy_mode":1})
	attempt = market.call("acquire",home,p)
	_expect(attempt.contains("已购置") and int(p.gold)==45,"competitive plot belongs to individual")
	var other: Dictionary = game.call("add_player","rival","对手")
	_expect(not market.call("allowed",shelf,other),"rival cannot use owned shelf")
	attempt = market.call("hire",p,"clerk_0",home)
	_expect(attempt.contains("已雇佣") and int(p.gold)==5,"stock clerk charges competitive wallet")
	market.call("new_day",2,game.get("players"))
	_expect(int(p.gold)==1,"daily wage debits individual account")
	_test_repeatable_trade(market,p,shelf,home)
	net.call("release_lock")
	net.call("disconnect_game")
	print("Market failures: ",failures)
	quit(failures)

func _test_repeatable_trade(market: RefCounted, player: Dictionary, shelf: Dictionary, home: Dictionary) -> void:
	var inventory: Script = load("res://src/core/inventory.gd")
	var clock: Node = root.get_node("TimeManager")
	clock.set("day",2)
	var order: Dictionary = root.get_node("ConfigDB").call("entry","npcs","order_frontier_berries")
	var data: Dictionary = market.get("data")
	if order.is_empty() or not market.has_method("order_progress"):
		_expect(false,"the guild offers reachable contracts with saved partial delivery progress")
		return
	_expect(data.orders.has(order.id),"starter gathering has a repeatable guild contract")
	inventory.call("consume",player.bag,[{"item_id":"berry","count":inventory.call("count",player.bag,"berry")}])
	inventory.call("give",player.bag,"berry",2,1)
	var gold: int = player.gold
	var reply: String = market.call("complete_order",player,order.id)
	_expect(reply.contains("2 /") and int(market.call("order_progress",player)[order.id])==2 and player.gold==gold,
		"two deliveries are recorded without paying for an unfinished contract")
	inventory.call("give",player.bag,"berry",int(order.count)-2,1)
	reply = market.call("complete_order",player,order.id)
	_expect(reply.contains("结算") and player.gold>gold and market.call("complete_order",player,order.id).contains("不可接"),
		"the last delivery pays exactly once")
	var demand: Array = data.get("demand",[])
	_expect(demand.size()==2 and market.call("stock_price",{"id":"berry","q":1},1.0)>0,"daily demand and market quote are available")
	var chest: Dictionary = load("res://src/systems/building/construction.gd").call("install",home,"stock_chest",Vector2(960.0,780.0),str(player.id),0)
	chest.storage.wheat_1 = {"id":"wheat","q":1,"n":8}
	shelf.goods.wheat_1.n = 1
	market.call("_restock",[chest],[shelf],{"owner":player.id},{"efficiency":1.0,"trait_ids":[]})
	_expect(shelf.goods.wheat_1.n==3 and chest.storage.wheat_1.n==6,"restock clerks top up a matching low shelf stack")

func _expect(condition: bool,message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",message)

