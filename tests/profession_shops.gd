extends SceneTree

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var market_script: Script = load("res://src/systems/market/market.gd")
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var market: RefCounted = market_script.new(rules,RandomNumberGenerator.new())
	if not market.has_method("daily_budget") or not ResourceLoader.exists("res://src/systems/market/profession_shops.gd"):
		_fail("vocational production and resident spending limits are missing")
		return
	var shops: Script = load("res://src/systems/market/profession_shops.gd")
	var land: Dictionary = market.get("data")
	var person: Dictionary = {"id":"capital:smith","kind":"smith","name":"铁匠","x":144,"y":144,"action":"work"}
	var buyer: Dictionary = {"id":"buyer","x":144,"y":174,"zone":"home_island","gold":210,"bag":{}}
	var home: Dictionary = {"id":"home_island","settlers":{person.id:person},"buildings":{}}
	shops.call("work",home,land,3,555.0,49831,4,{buyer.id:buyer},2.0)
	var business: Dictionary = land.professions[person.id]
	if business.pending.is_empty() or not business.stock.is_empty():
		_fail("a working smith must make goods before stocking the shop")
		return
	shops.call("work",home,land,3,1000.0,49831,4,{buyer.id:buyer},2.0)
	var normal: Dictionary = shops.call("quote_shop",business,buyer.id,3)
	var coupon: int = int(normal.rows[0].price)
	business.friendship[buyer.id] = 30
	var discounted: Dictionary = shops.call("quote_shop",business,buyer.id,3)
	if int(discounted.rows[0].price)>=coupon:
		_fail("friendship must affect the actual quote")
		return
	var bought: String = shops.call("buy",business,buyer,buyer,str(discounted.rows[0].key),false,3)
	if not bought.begins_with("已") or buyer.bag.is_empty() or buyer.gold!=210-int(discounted.rows[0].price):
		_fail("purchasing must transfer funds and one real unit")
		return
	var small: int = market.call("daily_budget","smith",3)
	land.influence = 80
	var bigger: int = market.call("daily_budget","smith",3)
	market.call("record_spending","smith",bigger,3)
	if bigger<=small or market.call("daily_budget","smith",3)!=0 or market.call("daily_budget","smith",4)!=bigger:
		_fail("daily spending resets tomorrow and rises with influence")
		return
	var rare: Dictionary = {}
	var seed: int = 1
	while rare.is_empty() and seed<=90:
		var sample: Dictionary = {}
		shops.call("work",home,sample,3,555.0,seed,4,{buyer.id:buyer},2.0)
		var trade: Dictionary = sample.professions[person.id]
		if not trade.offer.is_empty():
			rare = trade
		seed += 1
	if rare.is_empty() or rare.offer.target!=buyer.id:
		_fail("eligible rare production must find a nearby player before it reaches the shelf")
		return
	var stranger: Dictionary = {"id":"stranger","bag":{},"gold":1000}
	if shops.call("buy",rare,stranger,stranger,"offer",true,3).begins_with("已") or rare.offer.is_empty():
		_fail("the rare offer must be reserved for its selected player")
		return
	var rare_id: String = rare.offer.id
	shops.call("work",home,{"professions":{person.id:rare}},3,1000.0,49831,4,{buyer.id:buyer},2.0)
	if not rare.offer.is_empty() or not rare.stock.values().any(func(stock: Dictionary)->bool: return stock.id==rare_id):
		_fail("unsold rare offers must return to the NPC shelf at closing time")
		return
	var current_day: int = root.get_node("TimeManager").get("day")
	market.set("spending_limits",true)
	market.call("record_spending","smith",market.call("daily_budget","smith",current_day),current_day)
	var goods: Dictionary = {"berry_1":{"id":"berry","q":1,"n":3,"affixes":[]}}
	var checkout: String = market.call("_sale",{"id":"visitor","kind":"smith","key":"berry_1","budget":500,"state":"queue"},
		{"id":"qa-shelf","owner":buyer.id,"goods":goods,"ask_prices":{"berry_1":1}}, {buyer.id:buyer})
	if checkout.begins_with("售出") or goods.berry_1.n!=3:
		_fail("checkout bypassed the visitor's exhausted daily budget")
		return
	print("PASS vocational production, shelved stock, friendship prices and influence-based daily spending")
	quit()

func _fail(reason: String) -> void:
	printerr("FAIL professions: ",reason)
	quit(1)
