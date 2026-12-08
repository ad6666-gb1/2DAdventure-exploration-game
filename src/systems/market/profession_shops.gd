extends RefCounted

const CAREERS: Dictionary = {
	"merchant":{"title":"商会补给架","work":"整理旅人补给","normal":["seed_wheat","fiber"],"rare":"stock_honey","rank":0},
	"smith":{"title":"铁工坊货架","work":"锻打金属与零件","normal":["copper","bar_bronze"],"rare":"bronze_pick","rank":1},
	"farmer":{"title":"农舍货架","work":"照料农田并收拣种子","normal":["wheat","seed_carrot"],"rare":"stock_honey","rank":0},
	"guard":{"title":"岗舍补给架","work":"整备巡逻口粮和兽皮","normal":["hide","roast_game"],"rare":"broth","rank":1},
	"chef":{"title":"食坊货架","work":"烘面包和煨炖肉汤","normal":["bread","broth"],"rare":"tonic","rank":2},
	"herbalist":{"title":"药房货架","work":"晾晒草药和调配药水","normal":["fiber","tonic"],"rare":"spore_antidote","rank":3},
	"clerk_0":{"title":"货栈货架","work":"检验、分拣并打包建材","normal":["wood","stone"],"rare":"dust","rank":2},
	"clerk_2":{"title":"茶舍货架","work":"拣茶、烘焙与冲泡","normal":["tea","tea_brew"],"rare":"tonic","rank":2},
}
const REACH: float = 100.0
const MAX_STOCK: int = 12
const FINISH: float = 860.0

static func work(home: Dictionary,land: Dictionary,day: int,elapsed: float,seed: int,rank: int,players: Dictionary,delta: float) -> void:
	if not land.has("professions"):
		land.professions = {}
	for person: Dictionary in home.get("settlers",{}).values():
		var model: Dictionary = CAREERS.get(person.kind,{})
		if model.is_empty():
			continue
		var trade: Dictionary = land.professions.get(person.id,{})
		if trade.is_empty():
			trade = {"id":person.id,"kind":person.kind,"name":person.name,"title":model.title,
				"stock":{},"pending":{},"offer":{},"friendship":{},"greeted":{},"day":day,"work_seconds":0.0}
			land.professions[person.id] = trade
		_install_shelf(home,person,trade)
		if int(trade.day)!=day:
			_shelve(trade)
			trade.day = day
			trade.work_seconds = 0.0
		if elapsed>=FINISH:
			_shelve(trade)
			continue
		if person.action=="work" and int(trade.get("produced",0))!=day:
			trade.work_seconds = float(trade.work_seconds)+delta
			if float(trade.work_seconds)>=1.5:
				_produce(trade,person,model,day,seed,rank,players)

static func _install_shelf(home: Dictionary,person: Dictionary,trade: Dictionary) -> void:
	if not home.has("town_reserved"):
		return
	var own: Dictionary = home.buildings.get(str(trade.get("shelf","")),{})
	if not own.is_empty() and own.get("npc_shop","")==person.id:
		return
	var origin: Vector2i = ZoneManager.tile_at(Vector2(float(person.get("home_x",person.x)),float(person.get("home_y",person.y))))
	for offset: Vector2i in [Vector2i(2,1),Vector2i(-2,1),Vector2i(2,2),Vector2i(-2,2),Vector2i(3,1),Vector2i(-3,1),Vector2i(0,2)]:
		var cell: Vector2i = origin+offset
		var access: Vector2 = ZoneManager.center(cell+Vector2i.DOWN)
		if not home.town_reserved.has(ZoneManager.key(cell)) or not WorldMap.walkable(home,ZoneManager.center(cell)) or not WorldMap.walkable(home,access):
			continue
		var shelf: Dictionary = Construction.install(home,"shelf",ZoneManager.center(cell),"",0)
		shelf.civic = true
		shelf.npc_shop = person.id
		trade.shelf = shelf.id
		person.shop_x = access.x
		person.shop_y = access.y
		return

static func _produce(trade: Dictionary,person: Dictionary,model: Dictionary,day: int,seed: int,rank: int,players: Dictionary) -> void:
	trade.produced = day
	var rng: RandomNumberGenerator = RngUtil.seeded(seed,"profession:"+str(person.id),day)
	for id: String in model.normal:
		Inventory.give(trade.pending,id,rng.randi_range(2,4),1)
	if rank<int(model.rank) or rng.randf()>0.17:
		return
	var selected: String = ""
	var best: float = INF
	var position: Vector2 = IslandPlayer.point(person)
	for candidate: Dictionary in players.values():
		if candidate.zone!=ZoneManager.HOME or candidate.get("sleeping",false) or float(candidate.get("downed",0.0))>0.0 or candidate.has("voyage_trip"):
			continue
		var distance: float = position.distance_to(IslandPlayer.point(candidate))
		var value: float = distance-3.0*float(trade.friendship.get(candidate.id,0))
		if distance<=1440.0 and value<best:
			selected = str(candidate.id)
			best = value
	var id: String = str(model.rare)
	var grade: int = 2
	if selected.is_empty():
		Inventory.give(trade.pending,id,1,grade)
	else:
		trade.offer = {"id":id,"q":grade,"n":1,"target":selected}
		trade.revision = int(trade.get("revision",0))+1

static func _shelve(trade: Dictionary) -> void:
	if trade.pending.is_empty() and trade.offer.is_empty():
		return
	for row: Dictionary in trade.pending.values():
		_stock(trade.stock,row)
	if not trade.offer.is_empty():
		_stock(trade.stock,trade.offer)
	trade.pending.clear()
	trade.offer.clear()
	trade.revision = int(trade.get("revision",0))+1

static func _stock(stock: Dictionary,row: Dictionary) -> void:
	var room: int = MAX_STOCK-Inventory.count(stock,str(row.id))
	if room>0:
		Inventory.give(stock,str(row.id),mini(room,int(row.n)),int(row.q))

static func quote_shop(trade: Dictionary,uuid: String,day: int) -> Dictionary:
	var bond: int = int(trade.friendship.get(uuid,0))
	var rows: Array[Dictionary] = []
	var offer: Dictionary = trade.offer
	if not offer.is_empty() and offer.target==uuid and int(trade.day)==day:
		rows.append(_quoted(offer,"offer",bond,true))
	for key: String in trade.stock:
		rows.append(_quoted(trade.stock[key],key,bond,false))
	return {"title":trade.title,"kind":trade.kind,"name":trade.name,"friendship":bond,"rows":rows,
		"work":str(CAREERS[trade.kind].work)}

static func _quoted(row: Dictionary,key: String,bond: int,rare: bool) -> Dictionary:
	var item: Dictionary = ConfigDB.entry("items",row.id)
	var quality: int = int(row.q)
	var ratio: float = 1.10 + (0.25 if rare else 0.0) - minf(float(bond)*0.008,0.28)
	var price: int = maxi(1,roundi(float(item.base_price)*QualityTier.PRICE[quality]*ratio))
	return {"key":key,"id":row.id,"q":quality,"n":int(row.n),"price":price,"rare":rare}

static func greet(trade: Dictionary,uuid: String,day: int) -> String:
	if int(trade.greeted.get(uuid,0))==day:
		return "今天已经打过招呼"
	trade.greeted[uuid] = day
	trade.friendship[uuid] = mini(40,int(trade.friendship.get(uuid,0))+2)
	trade.revision = int(trade.get("revision",0))+1
	return "与%s打了招呼 · 好感 +2" % str(trade.name)

static func buy(trade: Dictionary,player: Dictionary,wallet: Dictionary,key: String,rare: bool,day: int) -> String:
	var row: Dictionary = trade.offer if rare else trade.stock.get(key,{})
	if row.is_empty() or (rare and (key!="offer" or row.target!=player.id or int(trade.day)!=day)):
		return "这件商品已售罄"
	var value: int = int(_quoted(row,key,int(trade.friendship.get(player.id,0)),rare).price)
	if int(wallet.gold)<value:
		return "金币不足"
	if Inventory.give(player.bag,str(row.id),1,int(row.q))!=1:
		return "行囊已满"
	wallet.gold = int(wallet.gold)-value
	var name: String = str(ConfigDB.entry("items",row.id).name)
	if rare:
		trade.offer.clear()
	else:
		Inventory.remove(trade.stock,key,1)
	trade.revision = int(trade.get("revision",0))+1
	return "已购入 %s · %d 金币" % [name,value]
