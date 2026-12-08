class_name IslandMarket
extends RefCounted

const IslandLife = preload("res://src/systems/market/island_life.gd")
const DEMAND_TAGS: Array[String] = ["forage","crafted","produce","ore","food","animal"]
const DEMAND_LABELS: Dictionary = {"forage":"野外采集","crafted":"手工制品","produce":"农产","ore":"矿产","food":"食品","animal":"畜产"}
const RESTOCK_TARGET: int = 4
const RESTOCK_RADIUS: float = 176.0
const MAX_UNIT_PRICE: int = 99999
const PRICE_REVIEW_DELAY: float = 44.0

var rules: WorldRulesConfig
var rng: RandomNumberGenerator
var data: Dictionary = {"gold":90,"reputation":0.0,"ledger":{},"history":{},"plots":{},"clerks":{},"orders":{},"customer_seq":0,
	"influence":0,"visitor_cap":0,"arrivals":0}
var next_customer: float = 4.0
var rtc: float = 0.0
var next_market_review: float = 0.0
var market_time: float = 0.0
var shelves: Array[Dictionary] = []
var registers: Dictionary = {}
var is_frontier: bool = false
var customer_routes: Dictionary = {}
var life: RefCounted = IslandLife.new()
var stocked_shelves: int = 0
var progress_cache: Dictionary = {}
var declined_offers: Dictionary = {}
var spending_limits: bool = false

func _init(config: WorldRulesConfig, generator: RandomNumberGenerator) -> void:
	rules = config
	rng = generator

func shared() -> bool:
	return rules.economy_mode == WorldRulesConfig.Economy.SHARED_TREASURY

func account(player: Dictionary) -> Dictionary:
	return data if shared() else player

func stock_price(stack: Dictionary, price_ratio: float) -> int:
	return quote(stack,price_ratio,data.history,TimeManager.day,data.get("demand",[]))

static func posted_price(stack: Dictionary,shelf: Dictionary,key: String,history: Dictionary,day: int,demand: Array=[]) -> int:
	var fixed: int = int(shelf.get("ask_prices",{}).get(key,0))
	return clampi(fixed,1,MAX_UNIT_PRICE) if fixed>0 else quote(stack,float(shelf.get("prices",{}).get(key,1.0)),history,day,demand)

func sale_count(player: Dictionary) -> int:
	var account_id: String = _order_account(player)
	return maxi(int(data.get("sale_totals",{}).get(account_id,0)),data.ledger.get(account_id,[]).size())

func shop_reports(player: Dictionary) -> Array:
	return data.get("shop_reports",{}).get(_order_account(player),[])

static func quote(stack: Dictionary,price_ratio: float,history: Dictionary,day: int,demand: Array=[]) -> int:
	var item: Dictionary = ConfigDB.entry("items", stack.id)
	var history_by_day: Dictionary = history.get(item.category,{})
	var sold: int = 0
	for days_ago: int in range(1,4):
		sold += int(history_by_day.get(str(day-days_ago),0))
	var coef: float = clampf(1.35 - float(sold) * 0.025,0.75,1.35)
	if favored(item,demand):
		coef *= 1.15
	return maxi(1,roundi(float(item.base_price) * QualityTier.PRICE[int(stack.q)] * coef * price_ratio))

static func favored(item: Dictionary,demand: Array) -> bool:
	for tag: String in item.tags:
		if tag in demand:
			return true
	return false

func allowed(building: Dictionary, player: Dictionary) -> bool:
	if building.has("npc_shop"):
		return false
	return shared() or str(building.owner).is_empty() and ConfigDB.entry("buildings",building.kind).get("kind") not in ["shelf","storage","counter"] or building.owner == player.id

func daily_budget(kind: String,day: int) -> int:
	var record: Dictionary = data.get("npc_spending",{}).get(kind,{})
	var spent: int = int(record.get("gold",0)) if int(record.get("day",0))==day else 0
	var influence: int = clampi(int(data.get("influence",0)),0,140)
	return maxi(0,22+influence*2-spent)

func record_spending(kind: String,amount: int,day: int) -> void:
	if not data.has("npc_spending"):
		data.npc_spending = {}
	var record: Dictionary = data.npc_spending.get(kind,{})
	var spent: int = int(record.get("gold",0)) if int(record.get("day",0))==day else 0
	data.npc_spending[kind] = {"gold":spent+amount,"day":day}

func plot_at(point: Vector2) -> String:
	return Construction.plot_at(data.plots,point)

func owned_land(point: Vector2, player: Dictionary) -> bool:
	var key: String = plot_at(point)
	return shared() or (not key.is_empty() and data.plots[key].owner == player.id)

func acquire(home: Dictionary, player: Dictionary, point: Vector2=Vector2.INF) -> String:
	if home.get("expansion_enabled",false):
		return _acquire_selected(home,player,point)
	if shared():
		return "当前使用共享店铺"
	var active: Array = data.plots.values().filter(func(plot: Dictionary) -> bool: return plot.owner == player.id)
	if rules.max_shops_per_player > 0 and active.size() >= rules.max_shops_per_player:
		return "已达可持有的地皮上限"
	var center: Vector2 = WorldMap.spawn_point(home)
	var rects: Array[Vector2] = [center+Vector2(224,-128),center+Vector2(-320,-128),center+Vector2(352,64),
		center+Vector2(-352,96),center+Vector2(-512,-64),center+Vector2(512,-96),
		center+Vector2(224,-480),center+Vector2(-224,-480),center+Vector2(480,128),center+Vector2(-448,224),
		center+Vector2(128,288),center+Vector2(-128,288),center+Vector2(420,288),center+Vector2(-420,288)]
	for i: int in range(rects.size()):
		var id: String = str(i)
		if data.plots.has(id):
			continue
		var frontier: bool = home.get("frontier",false)
		if frontier and not _claimable(home,rects[i]):
			continue
		var price: int = (0 if frontier else 45) if active.is_empty() else 120 + active.size()*70
		if int(player.gold)<price:
			return "买地需要 %d 金币" % price
		player.gold = int(player.gold)-price
		data.plots[id] = {"x":rects[i].x,"y":rects[i].y,"owner":player.id,"level":1}
		if frontier or i==0:
			for building: Dictionary in home.buildings.values():
				if str(building.owner).is_empty() and owned_land(IslandPlayer.point(building),player):
					building.owner = player.id
		else:
			for move: Vector2 in [Vector2.ZERO,Vector2(32,0),Vector2(-32,0)]:
				home.props.erase(ZoneManager.key(ZoneManager.tile_at(rects[i]+move)))
			Construction.install(home,"shelf",rects[i],player.id,0)
			Construction.install(home,"counter",rects[i]+Vector2(32,0),player.id,0)
			Construction.install(home,"stock_chest",rects[i]+Vector2(-32,0),player.id,0)
		Construction.apply_plot_bonuses(home,data.plots)
		return "已购置地皮 · 地图上有金色界线"
	return "商会地皮已售完"

func _acquire_selected(home: Dictionary, player: Dictionary, point: Vector2) -> String:
	if not point.is_finite() or point.distance_to(IslandPlayer.point(player))>Construction.REACH:
		return "请靠近要认领的地皮"
	var active: int = data.plots.values().filter(func(plot: Dictionary) -> bool: return plot.owner==player.id).size()
	if rules.max_shops_per_player>0 and active>=rules.max_shops_per_player:
		return "已达可持有的地皮上限"
	var cell: Vector2i = ZoneManager.tile_at(point)
	var rect := Rect2(Vector2(cell-Vector2i(2,2))*ZoneManager.TILE,Vector2(5,5)*ZoneManager.TILE)
	var error: String = _plot_error(home,player,rect,data.plots)
	if not error.is_empty():
		return error
	var price: int = 0 if active==0 else 120+active*70
	var wallet: Dictionary = account(player)
	if int(wallet.gold)<price:
		return "买地需要 %d 金币" % price
	var id: String = "land:"+ZoneManager.key(cell)
	var plot: Dictionary = {"id":id,"owner":player.id,"level":1,"expansions":0}
	_set_plot_rect(plot,rect)
	wallet.gold = int(wallet.gold)-price
	data.plots[id] = plot
	Construction.apply_plot_bonuses(home,data.plots)
	return "已认领地皮 · 地图已标出边界"

static func plot_preview(home: Dictionary, player: Dictionary, point: Vector2, plots: Dictionary) -> Dictionary:
	if not point.is_finite():
		return {"error":"请选择地皮位置","rect":Rect2()}
	var cell: Vector2i = ZoneManager.tile_at(point)
	var rect := Rect2(Vector2(cell-Vector2i(2,2))*ZoneManager.TILE,Vector2(5,5)*ZoneManager.TILE)
	var error: String = "请靠近要认领的地皮" if ZoneManager.center(cell).distance_to(IslandPlayer.point(player))>Construction.REACH else _plot_error(home,player,rect,plots)
	return {"error":error,"rect":rect}

static func _plot_error(home: Dictionary, player: Dictionary, rect: Rect2, plots: Dictionary, ignore: String="") -> String:
	for id: String in plots:
		if id!=ignore and rect.intersects(Construction.plot_rect(plots[id])):
			return "这片土地与已有地皮重叠"
	var first: Vector2i = ZoneManager.tile_at(rect.position)
	var last: Vector2i = ZoneManager.tile_at(rect.end-Vector2.ONE)
	for y: int in range(first.y,last.y+1):
		for x: int in range(first.x,last.x+1):
			var cell := Vector2i(x,y)
			var key: String = ZoneManager.key(cell)
			if not Construction.bounds(home,cell) or WorldMap.surface(home,cell) in ["water","hazard"]:
				return "地皮必须建在完整的安全陆地上"
			var reserved: String = Construction.public_ground_error(home,cell)
			if not reserved.is_empty():
				return reserved
			var building: Dictionary = Construction.at(home,cell,true)
			if not building.is_empty() and str(building.owner)!=str(player.id):
				return "地皮范围内有公共或他人的设施"
	for building: Dictionary in home.get("buildings",{}).values():
		if str(building.owner)!=str(player.id) and rect.has_point(IslandPlayer.point(building)):
			return "地皮范围内有公共或他人的设施"
	return ""

func _set_plot_rect(plot: Dictionary, rect: Rect2) -> void:
	plot.bounds = [rect.position.x,rect.position.y,rect.size.x,rect.size.y]
	plot.x = rect.get_center().x
	plot.y = rect.get_center().y

func _claimable(home: Dictionary, center: Vector2) -> bool:
	var half: Vector2 = Construction.PLOT_HALF_SIZE
	var boundary: Rect2 = Rect2(center-half,half*2.0)
	for plot: Dictionary in data.plots.values():
		if boundary.intersects(Construction.plot_rect(plot)):
			return false
	var tile: Vector2i = ZoneManager.tile_at(center)
	for y: int in range(-1,2):
		for x: int in range(-2,3):
			var cell: Vector2i = tile+Vector2i(x,y)
			var key: String = ZoneManager.key(cell)
			if not Construction.bounds(home,cell) or WorldMap.surface(home,cell) in ["water","hazard"]:
				return false
			if home.portals.has(key) or IslandLandmark.reserves(home,cell):
				return false
	return true

func upgrade(player: Dictionary, home: Dictionary={}, plot_id: String="") -> String:
	for id: String in data.plots:
		var plot: Dictionary = data.plots[id]
		if (plot_id.is_empty() or id==plot_id) and plot.owner==player.id and int(plot.level)<3:
			var price: int = 70*int(plot.level)
			var wallet: Dictionary = account(player) if home.get("expansion_enabled",false) else player
			if int(wallet.gold)<price:
				return "升级需要 %d 金币" % price
			wallet.gold = int(wallet.gold)-price
			plot.level = int(plot.level)+1
			return "已升级地皮至 %d 级 · 可扩建并接纳更多难民" % int(plot.level)
	return "没有可升级的地皮"

func expand(home: Dictionary, player: Dictionary, plot_id: String, side: String) -> String:
	var plot: Dictionary = data.plots.get(plot_id,{})
	if plot.is_empty() or str(plot.owner)!=str(player.id):
		return "请选择自己的地皮"
	var spent: int = int(plot.get("expansions",0))
	if spent>=int(plot.level)-1:
		return "当前等级的地皮扩建次数已用完"
	var rect: Rect2 = Construction.plot_rect(plot)
	var step: float = ZoneManager.TILE*2.0
	match side:
		"north": rect = rect.grow_side(SIDE_TOP,step)
		"south": rect = rect.grow_side(SIDE_BOTTOM,step)
		"west": rect = rect.grow_side(SIDE_LEFT,step)
		"east": rect = rect.grow_side(SIDE_RIGHT,step)
		_: return "请选择扩建方向"
	var error: String = _plot_error(home,player,rect,data.plots,plot_id)
	if not error.is_empty():
		return error
	var price: int = 45+spent*35
	var wallet: Dictionary = account(player)
	if int(wallet.gold)<price:
		return "扩建需要 %d 金币" % price
	wallet.gold = int(wallet.gold)-price
	plot.expansions = spent+1
	_set_plot_rect(plot,rect)
	Construction.apply_plot_bonuses(home,data.plots)
	return "已扩建地皮"

func claim_buff(player: Dictionary, plot_id: String, _which: String="") -> String:
	var plot: Dictionary = data.plots.get(plot_id,{})
	if plot.is_empty() or plot.owner!=player.id:
		return "请选择自己的地皮"
	return "地皮内的设施自动获得双倍耐久，可使用材料快速维修"

func transfer(player: Dictionary, building: Dictionary, key: String, count: int, ratio: float, put: bool, unit_price: int=-1) -> String:
	var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
	var kind: String = spec.get("kind","")
	if kind not in ["shelf","storage"] or not allowed(building,player):
		return "你没有该容器的使用权"
	var container: Dictionary = building.goods if kind=="shelf" else building.storage
	var from: Dictionary = player.bag if put else container
	var to: Dictionary = container if put else player.bag
	if not from.has(key) or count<1:
		return "物品不足"
	var actual: int = mini(count,int(from[key].n))
	var row: Dictionary = from[key]
	if not to.has(key) and to.size() >= (int(spec.capacity) if put else Inventory.CAPACITY):
		return "容器空间不足"
	if "bound" in ConfigDB.entry("items",row.id).tags:
		return "绑定物品不可交易"
	if kind=="shelf" and not put:
		for visitor: Dictionary in ZoneManager.zones[ZoneManager.HOME].visitors.values():
			if visitor.get("shelf","")==building.id and visitor.get("key","")==key and visitor.state in ["haggle","checkout_walk","queue"]:
				return "顾客正拿着这件商品"
	actual = mini(actual,int(ConfigDB.entry("items",row.id).max_stack)-int(to.get(key,{}).get("n",0)))
	if actual<=0:
		return "该格已满"
	if not to.has(key):
		to[key] = row.duplicate(true)
		to[key].n = 0
	to[key].n = int(to[key].n)+actual
	Inventory.remove(from,key,actual)
	if kind=="shelf" and put:
		_set_price(building,key,ratio,unit_price)
		var plan: Array = building.get("stock_plan",[])
		plan.erase(key)
		plan.append(key)
		if plan.size()>int(spec.capacity):
			plan.pop_front()
		building.stock_plan = plan
		if is_frontier:
			next_customer = minf(next_customer,4.0)
	return "已放入 ×%d" % actual if put else "已取出 ×%d" % actual

func price(building: Dictionary, player: Dictionary, key: String, ratio: float, unit_price: int=-1) -> String:
	if not allowed(building,player) or not building.goods.has(key) or not is_finite(ratio):
		return "无法设置该商品的标价"
	_set_price(building,key,ratio,unit_price)
	if unit_price<0:
		return "已更新标价"
	return "已设置 %d 金币 / 件" % unit_price if unit_price>0 else "已恢复市价"

func _set_price(building: Dictionary,key: String,ratio: float,unit_price: int) -> void:
	if unit_price<0:
		building.prices[key] = clampf(ratio,0.5,2.0)
		return
	var fixed: Dictionary = building.get("ask_prices",{})
	if unit_price==0:
		fixed.erase(key)
		building.prices[key] = 1.0
	else:
		fixed[key] = clampi(unit_price,1,MAX_UNIT_PRICE)
	building.ask_prices = fixed

func hire(player: Dictionary, id: String, home: Dictionary) -> String:
	var model: Dictionary = ConfigDB.entry("npcs",id)
	if model.get("type")!="clerk":
		return "招募名单无此人"
	var owner: String = "" if shared() else str(player.id)
	var team: Array = data.clerks.values().filter(func(row: Dictionary) -> bool: return row.owner==owner)
	if team.size()>=5 or data.clerks.has(owner + ":" + id):
		return "店员已雇佣或人数已满"
	var wallet: Dictionary = account(player)
	if int(wallet.gold)<int(model.hire_cost):
		return "雇佣资金不足"
	if not shared() and data.plots.values().all(func(row: Dictionary) -> bool: return row.owner!=owner):
		return "请先购置店铺"
	var point: Vector2 = WorldMap.spawn_point(home)+Vector2(108,-95)
	if IslandLife.purposeful(home):
		point = life.arrival(home,{},owner+":"+id)
	else:
		for marker: Dictionary in home.buildings.values():
			if (shared() or marker.owner == owner) and ConfigDB.entry("buildings",marker.kind).get("kind") == "counter":
				point = IslandPlayer.point(marker)+Vector2(-10.0,-23.0)
				break
	wallet.gold = int(wallet.gold)-int(model.hire_cost)
	data.clerks[owner + ":" + id] = {"kind":id,"owner":owner,"id":owner+":"+id,"x":point.x,"y":point.y,
		"facing":-1,"dx":0.0,"dy":1.0,"state":"idle","action":"idle"}
	return "已雇佣 " + str(model.name)

func new_day(day: int, players: Dictionary) -> void:
	data.orders.clear()
	data.order_deliveries = {}
	var orders: Array = ConfigDB.rows("npcs").filter(func(x: Dictionary) -> bool:
		return x.type=="order" and not str(x.id).begins_with("order_frontier_"))
	for i: int in range(4):
		data.orders[orders[(day*3+i) % orders.size()].id] = {}
	prepare_day_market(day)
	for uuid: String in data.clerks.keys():
		var clerk: Dictionary = data.clerks[uuid]
		var model: Dictionary = ConfigDB.entry("npcs",clerk.kind)
		var wallet: Dictionary = data if shared() else players.get(clerk.owner,{})
		var wage: int = maxi(1,roundi(float(model.daily_wage)*(1.0+_trait(model,"wage"))))
		if wallet.is_empty() or int(wallet.gold)<wage:
			data.clerks.erase(uuid)
			EventBus.notice.emit("%s因未收到薪资离开" % model.name)
		else:
			wallet.gold = int(wallet.gold)-wage
	for history: Dictionary in data.history.values():
		for key: String in history.keys():
			if key.to_int() < day-3:
				history.erase(key)

func prepare_day_market(day: int) -> void:
	progress_cache.clear()
	var index: int = posmod(day-1,DEMAND_TAGS.size())
	data.demand = [DEMAND_TAGS[index],DEMAND_TAGS[posmod(index+1,DEMAND_TAGS.size())]]
	var second: String = "order_frontier_timber" if day%2==1 else "order_frontier_game"
	for id: String in ["order_frontier_berries",second]:
		if not data.orders.has(id):
			data.orders[id] = {}

func order_progress(player: Dictionary) -> Dictionary:
	var account_id: String = _order_account(player)
	if progress_cache.has(account_id):
		return progress_cache[account_id]
	var ledger: Dictionary = data.get("order_deliveries",{}).get(account_id,{})
	var count: Dictionary = {}
	for id: String in data.orders:
		var order: Dictionary = ConfigDB.entry("npcs",id)
		if not order.is_empty():
			count[id] = int(order.count) if _order_settled(player,id) else int(ledger.get(id,0))
	progress_cache[account_id] = count
	return count

func _order_account(player: Dictionary) -> String:
	return "shared" if shared() else str(player.id)

func _order_settled(player: Dictionary,id: String) -> bool:
	var settled: Dictionary = data.orders.get(id,{})
	return not settled.is_empty() if shared() else settled.has(str(player.id))

func complete_order(player: Dictionary, id: String) -> String:
	var order: Dictionary = ConfigDB.entry("npcs",id)
	if order.is_empty() or not data.orders.has(id) or _order_settled(player,id):
		return "该订单今日不可接"
	var account_id: String = _order_account(player)
	var deliveries: Dictionary = data.get("order_deliveries",{})
	var counts: Dictionary = deliveries.get(account_id,{})
	var before: int = int(counts.get(id,0))
	var offered: int = mini(int(order.count)-before,Inventory.count(player.bag,order.item_id,int(order.minimum_quality)))
	if offered<=0 or Inventory.consume(player.bag,[{"item_id":order.item_id,"count":offered}],int(order.minimum_quality))<0.0:
		return "数量或品质不足"
	counts[id] = before+offered
	deliveries[account_id] = counts
	data.order_deliveries = deliveries
	progress_cache.erase(account_id)
	if int(counts[id])<int(order.count):
		return "已交付 %d / %d · 集齐后结算" % [counts[id],order.count]
	var item: Dictionary = ConfigDB.entry("items",order.item_id)
	var revenue: int = roundi(float(item.base_price) * float(order.count) * float(order.price_mult))
	var wallet: Dictionary = account(player)
	wallet.gold = int(wallet.gold)+revenue
	wallet.reputation = float(wallet.reputation)+0.75
	data.orders[id][account_id] = true
	return "商会结算 · +%d 金币" % revenue

func tick(home: Dictionary, players: Dictionary, delta: float) -> void:
	var minute: int = TimeManager.minute_of_day()
	is_frontier = IslandLife.purposeful(home)
	spending_limits = bool(home.get("expansion_enabled",false))
	var active: bool = minute>=(360 if is_frontier else 420) and minute<1260
	market_time += delta
	if market_time>=next_market_review:
		next_market_review = market_time+0.5
		_review(home,players)
	for shelf: Dictionary in shelves:
		if shelf.has("sold"):
			shelf.sold = maxf(0.0,float(shelf.sold)-delta)
	for clerk: Dictionary in data.clerks.values():
		if clerk.has("activity_left"):
			clerk.activity_left = maxf(0.0,float(clerk.activity_left)-delta)
	rtc += delta
	if rtc >= 5.0:
		rtc -= 5.0
		for clerk: Dictionary in data.clerks.values():
			var model: Dictionary = ConfigDB.entry("npcs",clerk.kind)
			if model.role=="stock" and (not is_frontier or clerk.action=="work"):
				_restock(home.buildings.values(),shelves,clerk,model,bool(home.get("voyage",false)))
	var cap: int = int(data.get("visitor_cap",0)) if is_frontier else 10
	var stocked: bool = shelves.any(func(shelf: Dictionary) -> bool: return not shelf.goods.is_empty())
	var arrivals: int = life.tick(home,data.clerks,delta,cap,stocked)
	if arrivals>0:
		data.arrivals = int(data.get("arrivals",0))+arrivals
	var customers: Array = home.visitors.values().filter(func(row: Dictionary) -> bool: return not row.get("resident",false))
	var attendance: int = home.visitors.size() if is_frontier else customers.size()
	var trade_slot: bool = attendance<cap or (home.get("expansion_enabled",false) and cap>0 and customers.is_empty())
	if active and stocked and trade_slot:
		next_customer -= delta
		if next_customer<=0:
			var draw: float = 0.0
			for shelf: Dictionary in shelves:
				draw = maxf(draw,_attraction(str(shelf.owner)))
			next_customer = (maxf(3.0,8.0-float(cap)*0.5) if is_frontier else 8.0)/(1.0+draw)
			_create_customer(home)
	for customer: Dictionary in customers:
		_walk_customer(home,customer,players,delta,active)
	for id: String in customer_routes.keys():
		if not home.visitors.has(id):
			customer_routes.erase(id)

func _review(home: Dictionary, players: Dictionary) -> void:
	shelves.clear()
	registers.clear()
	stocked_shelves = 0
	for id: String in declined_offers.keys():
		if float(declined_offers[id])<=market_time:
			declined_offers.erase(id)
	var attractions: Dictionary = {}
	for building: Dictionary in home.buildings.values():
		if building.get("civic",false):
			continue
		var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
		var role: String = str(spec.get("kind",""))
		if role=="shelf":
			shelves.append(building)
			stocked_shelves += int(not building.goods.is_empty())
		elif role=="counter":
			var owner: String = "" if shared() else building.owner
			if not registers.has(owner):
				registers[owner] = building
		if role in ["station","shelf","counter","facility","board","storage"] or building.kind in ["bed","bench","market_sign"]:
			attractions[building.kind] = true
	if not is_frontier:
		return
	var reputation: float = float(data.reputation)
	if not shared():
		for player: Dictionary in players.values():
			reputation += maxf(0.0,float(player.get("reputation",0)))
	var cultivation: int = mini(6,home.farms.size())
	var influence: int = attractions.size()*2+mini(6,shelves.size())*4+cultivation+roundi(maxf(0.0,reputation)*12.0)
	data.influence = influence
	data.visitor_cap = mini(10,1+floori(float(influence)/7.0)) if not attractions.is_empty() or cultivation>0 else 0

func chat_with(home: Dictionary, player: Dictionary, id: String) -> String:
	return life.chat_with(home,data.clerks,player,id)

func _create_customer(home: Dictionary) -> void:
	var present: Dictionary = {}
	for resident: Dictionary in home.visitors.values():
		present[resident.kind] = true
	var options: Array = ConfigDB.rows("npcs").filter(func(x: Dictionary) -> bool:
		return x.type=="customer" and not present.has(x.id) and (not spending_limits or daily_budget(x.id,TimeManager.day)>0))
	if options.is_empty():
		return
	var model: Dictionary = options[rng.randi_range(0,options.size()-1)]
	var budget: int = rng.randi_range(int(model.budget_range[0]),int(model.budget_range[1]))
	if spending_limits:
		budget = mini(budget,daily_budget(str(model.id),TimeManager.day))
	var selected: Dictionary = {}
	var key: String = ""
	var best: float = -INF
	for shelf: Dictionary in shelves:
		if not shared() and str(shelf.owner).is_empty():
			continue
		for k: String in shelf.goods:
			var row: Dictionary = shelf.goods[k]
			var item: Dictionary = ConfigDB.entry("items",row.id)
			var price_value: int = _posted(shelf,k)
			var refusal: String = _offer_key(str(model.id),shelf,k,price_value)
			if float(declined_offers.get(refusal,0.0))>market_time:
				continue
			var profile: Dictionary = _buyer_profile(model,row,budget)
			var perceived_cost: float = float(price_value)/maxf(1.0,float(profile.fair))
			var score: float = (38.0 if profile.preferred else 4.0)+(14.0 if profile.in_demand else 0.0)
			score += _attraction(shelf.owner)*20.0+float(row.q)*5.0-minf(100.0,perceived_cost*13.0)
			if price_value>int(profile.limit):
				score -= 24.0
			if score>best:
				key = k
				selected = shelf
				best = score
	if selected.is_empty():
		return
	var point: Vector2
	if is_frontier:
		point = life.arrival(home,home.visitors,"")
		var stall: Vector2 = life.open_stop(home,IslandPlayer.point(selected)+Vector2(0,26))
		if not stall.is_finite() or not life.can_reach(point,stall):
			return
	else:
		point = WorldMap.spawn_point(home)+Vector2(rng.randf_range(145.0,225.0),118.0)
		if not WorldMap.walkable(home,point):
			point = WorldMap.spawn_point(home)
	data.customer_seq = int(data.customer_seq)+1
	var id: String = "customer:%d" % data.customer_seq
	home.visitors[id] = {"id":id,"kind":model.id,"x":point.x,"y":point.y,"state":"browse","action":"walk","facing":-1,
		"shelf":str(selected.get("id","")),"key":key,"budget":budget,"patience":model.patience,
		"wait":6.0,"round":0,"offer":0,"owner":str(selected.get("owner","")),"purpose":"前往货架选购"}
	if is_frontier:
		data.arrivals = int(data.get("arrivals",0))+1

func _posted(shelf: Dictionary,key: String) -> int:
	return posted_price(shelf.goods[key],shelf,key,data.history,TimeManager.day,data.get("demand",[]))

func _buyer_profile(model: Dictionary,row: Dictionary,budget: int,bonus: float=0.0) -> Dictionary:
	var item: Dictionary = ConfigDB.entry("items",row.id)
	var reference: int = stock_price(row,1.0)
	var preferred: bool = item.tags.any(func(tag: String) -> bool: return tag in model.preferred_tags)
	var in_demand: bool = favored(item,data.get("demand",[]))
	var tolerance: float = float(model.price_tolerance)+bonus+(0.09 if preferred else 0.0)+(0.04 if in_demand else 0.0)
	var fair: int = maxi(1,roundi(float(reference)*tolerance))
	return {"fair":fair,"limit":mini(fair,budget),"preferred":preferred,"in_demand":in_demand}

func _offer_key(kind: String,shelf: Dictionary,key: String,amount: int) -> String:
	return "%s|%s|%s|%d" % [kind,shelf.id,key,amount]

func _reason(amount: int,budget: int,fair: int) -> String:
	return "超出我的预算" if amount>budget else ("这个标价比我愿意出的高" if amount>fair else "")

func _decline(customer: Dictionary,shelf: Dictionary,reason: String) -> String:
	customer.state = "decline"
	customer.purpose = "婉拒后离开"
	customer.social_line = reason+"，我先看看别的。"
	customer.speech_left = 1.85
	customer.decline_left = 1.85
	var key: String = str(customer.key)
	var amount: int = _posted(shelf,key) if shelf.goods.has(key) else int(customer.get("offer",0))
	declined_offers[_offer_key(str(customer.kind),shelf,key,amount)] = market_time+PRICE_REVIEW_DELAY
	var account_id: String = "shared" if shared() else str(shelf.owner)
	var reports: Dictionary = data.get("shop_reports",{})
	var account_reports: Array = reports.get(account_id,[])
	var item: Dictionary = ConfigDB.entry("items",str(shelf.goods.get(key,{}).get("id","")))
	account_reports.push_front({"day":TimeManager.day,"item":item.get("name","货品"),"price":amount,"reason":reason})
	if account_reports.size()>10:
		account_reports.resize(10)
	reports[account_id] = account_reports
	data.shop_reports = reports
	return "顾客婉拒 · "+reason

func _walk_customer(home: Dictionary, customer: Dictionary, players: Dictionary, delta: float, active: bool) -> void:
	var model: Dictionary = ConfigDB.entry("npcs",customer.kind)
	var shelf: Dictionary = home.buildings.get(customer.shelf,{})
	var p: Vector2 = IslandPlayer.point(customer)
	if not active or (customer.state!="exit" and (shelf.is_empty() or not shelf.goods.has(customer.key))):
		customer.state = "exit"
	match str(customer.state):
		"browse":
			customer.purpose = "前往货架选购"
			var target: Vector2 = _customer_stop(home,customer,IslandPlayer.point(shelf)+Vector2(0,26))
			if not target.is_finite() or p.distance_to(target)>12.0:
				_step(home,customer,target,delta)
				return
			_customer_pose(customer,"look",IslandPlayer.point(shelf)-p)
			customer.state = "inspect"
			customer.wait = 0.72
		"inspect":
			customer.purpose = "查看品质与标价"
			_customer_pose(customer,"look",IslandPlayer.point(shelf)-p)
			customer.wait = float(customer.wait)-delta
			if float(customer.wait)>0.0:
				return
			var posted: int = _posted(shelf,customer.key)
			var profile: Dictionary = _buyer_profile(model,shelf.goods[customer.key],int(customer.budget))
			customer.offer = posted
			customer.listed_quote = posted
			if posted<=int(profile.limit):
				_head_to_checkout(customer,_cashier(str(shelf.owner)),is_frontier)
			elif posted<=roundi(float(profile.limit)*1.19):
				customer.state = "haggle"
				customer.wait = 0.9
			else:
				_decline(customer,shelf,_reason(posted,int(customer.budget),int(profile.fair)))
		"haggle":
			customer.purpose = "与店主议价"
			_customer_pose(customer,"talk",IslandPlayer.point(shelf)-p)
			customer.patience = float(customer.patience)-delta
			var cashier: Dictionary = _cashier(str(shelf.owner))
			if not cashier.is_empty():
				var persuasion: float = float(cashier.persuasion)+_trait(cashier,"persuasion")
				customer.wait = float(customer.wait)-delta
				if float(customer.wait)<=0:
					customer.wait = 3.0
					var listed: int = _posted(shelf,customer.key)
					var profile: Dictionary = _buyer_profile(model,shelf.goods[customer.key],int(customer.budget),0.15)
					if listed<=int(profile.limit) and rng.randf()<persuasion:
						_remember_terms(customer,listed,listed,0.15)
						_head_to_checkout(customer,cashier,is_frontier)
			if float(customer.patience)<=0.0:
				var listed: int = _posted(shelf,customer.key)
				var profile: Dictionary = _buyer_profile(model,shelf.goods[customer.key],int(customer.budget))
				var reason: String = _reason(listed,int(customer.budget),int(profile.fair))
				_decline(customer,shelf,reason if not reason.is_empty() else "我没有等到议价")
		"decline":
			_customer_pose(customer,"talk",IslandPlayer.point(shelf)-p)
			customer.decline_left = float(customer.get("decline_left",0.0))-delta
			if float(customer.decline_left)<=0.0:
				customer.state = "exit"
		"checkout_walk","queue":
			var register: Dictionary = registers.get("" if shared() else shelf.owner,{})
			var origin: Vector2 = IslandPlayer.point(shelf)+Vector2(45,21) if register.is_empty() else IslandPlayer.point(register)+Vector2(0,25)
			var queue_index: int = 0
			if is_frontier:
				for waiting: Dictionary in home.visitors.values():
					if waiting.id==customer.id:
						break
					if waiting.state in ["checkout_walk","queue"] and (shared() or waiting.owner==customer.owner):
						queue_index += 1
				origin.y += 26.0*queue_index if not register.is_empty() else 0.0
			var target: Vector2 = _customer_stop(home,customer,origin)
			if not target.is_finite() or p.distance_to(target)>12.0:
				customer.purpose = "前往结账处"
				if is_frontier:
					customer.state = "checkout_walk"
				_step(home,customer,target,delta)
				return
			customer.state = "queue"
			customer.purpose = "等候结账"
			if queue_index==0 and not _cashier(str(shelf.owner)).is_empty():
				_customer_pose(customer,"talk",target-Vector2(0,25)-p)
				customer.wait = float(customer.wait)-delta
				if float(customer.wait)<=0.0:
					_sale(customer,shelf,players)
			else:
				_customer_pose(customer,"listen",target-Vector2(0,25)-p)
				customer.patience = float(customer.patience)-delta
				if float(customer.patience)<=0:
					customer.state = "exit"
		"exit":
			customer.purpose = "沿路离岛"
			var exit: Vector2 = life.arrival(home,{},customer.id) if is_frontier else WorldMap.spawn_point(home)+Vector2(250.0,126.0)
			var target: Vector2 = _customer_stop(home,customer,exit)
			if p.distance_to(target)<=9.0:
				home.visitors.erase(customer.id)
			else:
				_step(home,customer,target,delta)

func _head_to_checkout(customer: Dictionary,cashier: Dictionary,purposeful: bool) -> void:
	customer.state = "checkout_walk" if purposeful else "queue"
	customer.wait = 0.8 if cashier.is_empty() else 1.0/maxf(0.5,float(cashier.efficiency)+_trait(cashier,"efficiency"))

func _remember_terms(customer: Dictionary,listed: int,amount: int,bonus: float) -> void:
	customer.agreed_listing = listed
	customer.agreed_price = amount
	customer.agreed_bonus = bonus
	customer.offer = amount

func _trait(template: Dictionary, stat: String) -> float:
	var amount: float = 0.0
	for id: String in template.trait_ids:
		amount += float(ConfigDB.entry("affixes",id).stat_modifiers.get(stat,0.0))
	return amount

func _cashier(owner: String) -> Dictionary:
	for row: Dictionary in data.clerks.values():
		var model: Dictionary = ConfigDB.entry("npcs",row.kind)
		if (shared() or row.owner==owner) and model.role=="cashier" and (not is_frontier or row.action=="work"):
			return model
	return {}

func _attraction(owner: String) -> float:
	var total: float = 0.0
	for row: Dictionary in data.plots.values():
		if row.owner == owner:
			total += float(row.level-1)*0.11
	for row: Dictionary in data.clerks.values():
		var model: Dictionary = ConfigDB.entry("npcs",row.kind)
		if (shared() or row.owner==owner) and model.role=="greeter":
			total += clampf(0.25 + (float(model.efficiency)-1.0)*0.2+_trait(model,"attraction"),0.25,0.50)
	return total

func _customer_stop(home: Dictionary, visitor: Dictionary, desired: Vector2) -> Vector2:
	var plan: Dictionary = customer_routes.get(visitor.id,{})
	if plan.get("desired",Vector2.INF)!=desired or int(plan.get("layout",-1))!=life.navigation_revision:
		plan.desired = desired
		plan.layout = life.navigation_revision
		plan.destination = life.open_stop(home,desired)
		customer_routes[visitor.id] = plan
	return plan.destination

func _step(home: Dictionary, node: Dictionary, target: Vector2, delta: float) -> void:
	var plan: Dictionary = customer_routes[node.id]
	var point: Vector2 = IslandPlayer.point(node)
	if plan.get("goal",Vector2.INF)!=target or int(plan.get("revision",-1))!=life.navigation_revision:
		plan.goal = target
		plan.revision = life.navigation_revision
		plan.route = life.route(point,target)
		plan.stuck = 0.0
	var path: Array = plan.get("route",[])
	while not path.is_empty() and point.distance_squared_to(path[0])<5.0:
		path.pop_front()
	var next: Vector2 = target if path.is_empty() else path[0]
	if target.is_finite() and (not path.is_empty() or ZoneManager.tile_at(point)==ZoneManager.tile_at(target)):
		var proposed: Vector2 = point.move_toward(next,76.0*delta)
		if life.walkable(home,proposed) and proposed.distance_squared_to(point)>0.0001:
			_customer_pose(node,"walk",proposed-point)
			IslandPlayer.move_to(node,proposed)
			plan.stuck = 0.0
			return
	_customer_pose(node,"idle",Vector2.ZERO)
	plan.stuck = float(plan.get("stuck",0.0))+delta
	if float(plan.stuck)>5.0:
		if node.state=="exit":
			home.visitors.erase(node.id)
		else:
			node.state = "exit"
			plan.stuck = 0.0

func _customer_pose(customer: Dictionary, action: String, toward: Vector2) -> void:
	customer.action = action
	if toward.length_squared()>0.001:
		var facing: Vector2 = toward.normalized()
		customer.dx = facing.x
		customer.dy = facing.y
		if absf(facing.x)>0.1:
			customer.facing = 1 if facing.x>0.0 else -1

func _sale(customer: Dictionary, shelf: Dictionary, players: Dictionary) -> String:
	var key: String = str(customer.key)
	if not shelf.goods.has(key):
		customer.state = "exit"
		return "商品已售完"
	var wallet: Dictionary = data if shared() else players.get(shelf.owner,{})
	if wallet.is_empty():
		customer.state = "exit"
		return "店主暂时无法结账"
	var row: Dictionary = shelf.goods[key]
	var model: Dictionary = ConfigDB.entry("npcs",customer.kind)
	var posted: int = _posted(shelf,key)
	var terms_still_valid: bool = posted==int(customer.get("agreed_listing",0))
	var amount: int = int(customer.get("agreed_price",posted)) if terms_still_valid else posted
	var bonus: float = float(customer.get("agreed_bonus",0.0)) if terms_still_valid else 0.0
	var profile: Dictionary = _buyer_profile(model,row,int(customer.budget),bonus)
	var approved_legacy: bool = terms_still_valid and bool(customer.get("legacy_terms",false))
	var remaining: int = mini(int(customer.budget),daily_budget(str(customer.kind),TimeManager.day)) if spending_limits else int(customer.budget)
	var reason: String = _reason(amount,remaining,amount if approved_legacy else int(profile.fair))
	if not reason.is_empty():
		return _decline(customer,shelf,reason)
	var item: Dictionary = ConfigDB.entry("items",row.id)
	Inventory.remove(shelf.goods,key,1)
	if spending_limits:
		record_spending(str(customer.kind),amount,TimeManager.day)
	wallet.gold = int(wallet.gold)+amount
	wallet.reputation = float(wallet.reputation)+0.12
	var daily: Dictionary = data.history.get(item.category,{})
	var day: String = str(TimeManager.day)
	daily[day] = int(daily.get(day,0))+1
	data.history[item.category] = daily
	var account_id: String = "shared" if shared() else str(shelf.owner)
	var ledger: Array = data.ledger.get(account_id,[])
	var totals: Dictionary = data.get("sale_totals",{})
	totals[account_id] = maxi(int(totals.get(account_id,0)),ledger.size())+1
	data.sale_totals = totals
	ledger.push_front({"day":TimeManager.day,"item":item.name,"amount":amount})
	if ledger.size()>30:
		ledger.pop_back()
	data.ledger[account_id] = ledger
	customer.state = "exit"
	shelf.sold = 0.9
	return "售出%s · +%d 金币" % [item.name,amount]

func haggle(home: Dictionary, players: Dictionary, player: Dictionary, id: String, choice: String) -> String:
	var visitor: Dictionary = home.visitors.get(id,{})
	if visitor.is_empty() or IslandPlayer.point(player).distance_to(IslandPlayer.point(visitor))>114:
		return "请靠近顾客"
	var shelf: Dictionary = home.buildings.get(visitor.shelf,{})
	if shelf.is_empty() or not allowed(shelf,player):
		return "这是其他店主的顾客"
	if visitor.state=="queue" and choice=="checkout":
		return _sale(visitor,shelf,players)
	if not shelf.goods.has(visitor.key) or visitor.state!="haggle" or choice not in ["quality","discount","sample"]:
		return "顾客当前不在议价"
	var row: Dictionary = shelf.goods[visitor.key]
	var model: Dictionary = ConfigDB.entry("npcs",visitor.kind)
	var listed: int = _posted(shelf,visitor.key)
	var amount: int = listed
	var bonus: float = 0.0
	var legacy_quote: bool = not visitor.has("listed_quote") and not shelf.get("ask_prices",{}).has(visitor.key)
	match choice:
		"quality":
			bonus = 0.09 + int(row.q)*0.085
		"discount":
			amount = maxi(1,roundi(float(listed)*0.90))
		"sample":
			if Inventory.consume(player.bag,[{"item_id":"berry","count":1}])<0.0:
				return "需要一份野浆果作为试吃"
			bonus = 0.27
	visitor.round = int(visitor.get("round",0))+1
	var profile: Dictionary = _buyer_profile(model,row,int(visitor.budget),bonus)
	if amount<=int(profile.limit):
		var accepted: int = maxi(1,int(visitor.get("offer",amount))) if legacy_quote and choice!="discount" else amount
		visitor.legacy_terms = legacy_quote and accepted<=int(visitor.budget)
		_remember_terms(visitor,listed,accepted if visitor.legacy_terms else amount,bonus)
		_head_to_checkout(visitor,{},IslandLife.purposeful(home))
		return "议价成功 · 顾客前往收银台"
	visitor.patience = maxf(0.0,float(visitor.patience)-3.0)
	if int(visitor.round)>=2 or float(visitor.patience)==0.0:
		return _decline(visitor,shelf,_reason(amount,int(visitor.budget),int(profile.fair)))
	return "顾客仍有犹豫 · 还剩一轮"

func _restock(buildings: Array, shelves: Array, clerk: Dictionary, model: Dictionary,local_only: bool=false) -> void:
	for shelf: Dictionary in shelves:
		if not shared() and shelf.owner!=clerk.owner:
			continue
		var plan: Array = shelf.get("stock_plan",shelf.goods.keys())
		var capacity: int = int(ConfigDB.entry("buildings",shelf.kind).capacity)
		for chest: Dictionary in buildings:
			if ConfigDB.entry("buildings",chest.kind).get("kind") != "storage" or chest.storage.is_empty():
				continue
			if not shared() and chest.owner != clerk.owner:
				continue
			if local_only and (IslandPlayer.point(chest).distance_squared_to(IslandPlayer.point(shelf))>RESTOCK_RADIUS*RESTOCK_RADIUS
				or IslandPlayer.point(chest).distance_squared_to(IslandPlayer.point(clerk))>64.0*64.0):
				continue
			var choices: Array = plan if not plan.is_empty() else chest.storage.keys()
			var key: String = ""
			for candidate: String in choices:
				if not chest.storage.has(candidate):
					continue
				var amount: int = int(shelf.goods.get(candidate,{}).get("n",0))
				var ceiling: int = mini(RESTOCK_TARGET,int(ConfigDB.entry("items",chest.storage[candidate].id).max_stack))
				if amount<ceiling and (shelf.goods.has(candidate) or shelf.goods.size()<capacity):
					key = candidate
					break
			if key.is_empty():
				continue
			var row: Dictionary = chest.storage[key]
			var on_shelf: int = int(shelf.goods.get(key,{}).get("n",0))
			var rate: int = maxi(1,roundi(2.0*(float(model.efficiency)+_trait(model,"efficiency"))))
			var limit: int = mini(RESTOCK_TARGET,int(ConfigDB.entry("items",row.id).max_stack))
			var count: int = mini(mini(int(row.n),rate),limit-on_shelf)
			if count<=0:
				continue
			if not shelf.goods.has(key):
				shelf.goods[key] = row.duplicate(true)
			shelf.goods[key].n = on_shelf+count
			shelf.prices[key] = shelf.prices.get(key,1.0)
			Inventory.remove(chest.storage,key,count)
			clerk.activity_left = 1.05
			return
