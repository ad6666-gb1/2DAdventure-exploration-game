extends RefCounted

const ProfessionShops = preload("res://src/systems/market/profession_shops.gd")

const HOUSE_ART: String = "res://assets/sprites/buildings/capital-"
const CITY_NAME: String = "潮汐城"
const CITY_SIZE := Vector2i(29,23)
const ENCOUNTER_REACH: float = 114.0
const REFUGEE_NAMES: Array[String] = ["洛苇","杉岚","苔青","浅礁","槐舟","麦穗","沐岩","阿栎","林沙","初汐","白芦","晚枫"]
# Year-round parcels front onto the streets. Each courtyard includes fixtures for its trade.
const HOUSEHOLDS: Array[Dictionary] = [
	{"kind":"merchant","name":"潮汐商会","cell":Vector2i(4,-4),"size":Vector2i(5,4),"day":1,"fixtures":[["market_sign",Vector2i(3,1)],["counter",Vector2i(2,2)]]},
	{"kind":"smith","name":"石炉铁工坊","cell":Vector2i(-9,-4),"size":Vector2i(4,3),"day":1,"fixtures":[["anvil",Vector2i(2,1)],["furnace",Vector2i(-3,0)]]},
	{"kind":"farmer","name":"金穗农舍","cell":Vector2i(-9,6),"size":Vector2i(4,3),"day":1,"fixtures":[["scarecrow",Vector2i(-2,1)],["garden_plot",Vector2i(2,2)]]},
	{"kind":"guard","name":"望潮岗舍","cell":Vector2i(9,6),"size":Vector2i(3,3),"day":1,"fixtures":[["arrow_tower",Vector2i(3,0)],["banner",Vector2i(-2,1)]]},
	{"kind":"chef","name":"海盐食坊","cell":Vector2i(-5,-8),"size":Vector2i(4,3),"day":3,"fixtures":[["oven",Vector2i(2,1)],["stool",Vector2i(-2,1)]]},
	{"kind":"herbalist","name":"薄荷药房","cell":Vector2i(10,-8),"size":Vector2i(4,3),"day":5,"fixtures":[["alchemy_table",Vector2i(2,1)],["fern",Vector2i(-2,1)]]},
	{"kind":"clerk_0","name":"林鸮货栈","cell":Vector2i(4,7),"size":Vector2i(4,3),"day":7,"fixtures":[["stock_chest",Vector2i(2,1)],["rack",Vector2i(-2,1)]]},
	{"kind":"clerk_2","name":"灯笼茶舍","cell":Vector2i(-4,7),"size":Vector2i(4,3),"day":9,"fixtures":[["paper_lamp",Vector2i(2,1)],["bench",Vector2i(-2,1)]]},
]

var clock: float = 0.0
var routes: Dictionary = {}
var navigation: Dictionary = {}

static func install_capital(home: Dictionary) -> void:
	if home.has("capital"):
		return
	var camp: Vector2i = ZoneManager.tile_at(WorldMap.spawn_point(home))
	var center: Vector2i = _capital_site(home,camp)
	if center.x<0:
		return
	var district := Rect2i(center-CITY_SIZE/2,CITY_SIZE)
	var origin: Vector2 = ZoneManager.center(center)
	home.capital = {"name":CITY_NAME,"x":origin.x,"y":origin.y,
		"bounds":[district.position.x,district.position.y,district.size.x,district.size.y]}
	home.town_reserved = {}
	home.town_solids = {}
	home.town_houses = {}
	home.settlers = {}
	for y: int in range(district.position.y,district.end.y):
		for x: int in range(district.position.x,district.end.x):
			var cell := Vector2i(x,y)
			var local: Vector2i = cell-center
			var key: String = ZoneManager.key(cell)
			home.town_reserved[key] = true
			home.props.erase(key)
			if absi(local.x)<=4 and local.y>=-2 and local.y<=3:
				home.terrain[key] = "stone_paving"
			elif absi(local.x)<=1 or absi(local.y)<=1 or (absi(local.x)==6 and local.y>=-8 and local.y<=10):
				home.terrain[key] = "path"
	_pave_approach(home,center,camp,district)
	for fixture: Array in [["noticeboard",Vector2i(2,-1)],["fountain",Vector2i(-2,1)],["torch",Vector2i(-3,3)],["torch",Vector2i(3,3)]]:
		var civic: Dictionary = Construction.install(home,str(fixture[0]),ZoneManager.center(center+fixture[1]),"",0)
		civic.civic = true
	new_day(home,int(home.get("generated_day",1)))

static func _capital_site(home: Dictionary, camp: Vector2i) -> Vector2i:
	for offset: Vector2i in [Vector2i(0,-27),Vector2i(26,-15),Vector2i(-26,-15),Vector2i(0,27),Vector2i(28,0),Vector2i(-28,0)]:
		var center: Vector2i = camp+offset
		var area := Rect2i(center-CITY_SIZE/2,CITY_SIZE)
		if not Construction.bounds(home,area.position) or not Construction.bounds(home,area.end-Vector2i.ONE):
			continue
		var clear: bool = true
		for y: int in range(area.position.y,area.end.y):
			for x: int in range(area.position.x,area.end.x):
				var cell := Vector2i(x,y)
				var key: String = ZoneManager.key(cell)
				if WorldMap.surface(home,cell) in ["water","hazard"] or home.get("portals",{}).has(key) or IslandLandmark.reserves(home,cell) or home.get("dock_tiles",{}).has(key) or home.get("farms",{}).has(key) or not Construction.at(home,cell,true).is_empty():
					clear = false
					break
			if not clear:
				break
		if clear:
			return center
	return Vector2i(-1,-1)

static func _pave_approach(home: Dictionary, center: Vector2i, camp: Vector2i, district: Rect2i) -> void:
	var exit_y: int = district.end.y if camp.y>center.y else district.position.y-1
	var target_y: int = camp.y-7*signi(camp.y-center.y)
	for y: int in range(mini(exit_y,target_y),maxi(exit_y,target_y)+1):
		_pave_road_tile(home,Vector2i(center.x,y))
	for x: int in range(mini(center.x,camp.x),maxi(center.x,camp.x)+1):
		_pave_road_tile(home,Vector2i(x,target_y))

static func _pave_road_tile(home: Dictionary, cell: Vector2i) -> void:
	var key: String = ZoneManager.key(cell)
	if WorldMap.surface(home,cell) in ["grass","sand","path"] and not home.get("farms",{}).has(key) and Construction.at(home,cell,true).is_empty():
		home.terrain[key] = "path"
		if not home.props.get(key,{}).get("food_patch",false):
			home.props.erase(key)

static func new_day(home: Dictionary, day: int) -> void:
	if not home.has("capital"):
		return
	var center: Vector2i = ZoneManager.tile_at(IslandPlayer.point(home.capital))
	for parcel: Dictionary in HOUSEHOLDS:
		var id: String = "capital:"+str(parcel.kind)
		if day<int(parcel.day) or home.town_houses.has(id):
			continue
		var cell: Vector2i = center+Vector2i(parcel.cell)
		var size: Vector2i = Vector2i(parcel.size)
		var frontage: Vector2 = ZoneManager.center(cell)+Vector2(0,11)
		var footprint := Rect2i(cell-Vector2i(size.x/2,size.y-1),size)
		for y: int in range(footprint.position.y,footprint.end.y):
			for x: int in range(footprint.position.x,footprint.end.x):
				var key: String = ZoneManager.key(Vector2i(x,y))
				home.town_solids[key] = id
				home.terrain[key] = "footing_stone"
		var height: float = float(size.x)*32.0+8.0
		if parcel.kind=="guard":
			height = 167.0
		home.town_houses[id] = {"id":id,"kind":parcel.kind,"name":parcel.name,"x":frontage.x,"y":frontage.y,
			"width":float(size.x)*32.0+12.0,"height":height,"tint":"#ffffff","art":HOUSE_ART+str(parcel.kind)+".png"}
		var door: Vector2 = ZoneManager.center(cell+Vector2i.DOWN)
		var resident: Dictionary = _actor(id,str(parcel.kind),str(ConfigDB.entry("npcs",str(parcel.kind)).get("name",parcel.name)),door)
		resident.home_x = door.x
		resident.home_y = door.y
		resident.district_index = home.settlers.size()
		resident.role = "resident"
		home.settlers[id] = resident
		_pave_road_tile(home,cell+Vector2i.DOWN)
		for fixture: Array in parcel.fixtures:
			var location: Vector2i = cell+Vector2i(fixture[1])
			if not home.town_solids.has(ZoneManager.key(location)) and Construction.at(home,location,true).is_empty():
				var civic: Dictionary = Construction.install(home,str(fixture[0]),ZoneManager.center(location),"",0)
				civic.civic = true

static func refugee_capacity(plot: Dictionary) -> int:
	return clampi(2*int(plot.get("level",1))-1,1,5)

func discover(home: Dictionary, zones: Dictionary, players: Dictionary, land: Dictionary, day: int, rng: RandomNumberGenerator) -> void:
	if not home.get("expansion_enabled",false) or land.get("plots",{}).is_empty():
		return
	if not land.has("refugees"):
		land.refugees = {}
	if not land.has("refugee_rolls"):
		land.refugee_rolls = {}
	var people: Dictionary = land.refugees
	var counts: Dictionary = {}
	for id: String in people.keys():
		var row: Dictionary = people[id]
		var zone: Dictionary = zones.get(row.zone,{})
		if not land.plots.has(row.plot) or (row.role=="candidate" and not zone.is_empty() and int(zone.get("cycle",0))!=int(row.cycle)):
			people.erase(id)
			continue
		counts[row.plot] = int(counts.get(row.plot,0))+1
	for plot_id: String in land.plots:
		var plot: Dictionary = land.plots[plot_id]
		var player: Dictionary = players.get(plot.owner,{})
		var area: Dictionary = zones.get(player.get("zone",ZoneManager.HOME),{})
		if player.is_empty() or area.is_empty() or area.id==ZoneManager.HOME or float(player.get("downed",0))>0.0 or player.get("sleeping",false) or player.has("voyage_trip"):
			continue
		if int(counts.get(plot_id,0))>=refugee_capacity(plot) or int(land.refugee_rolls.get(plot_id,0))>=day:
			continue
		var from: Vector2 = IslandPlayer.point(player)
		if from.distance_squared_to(WorldMap.spawn_point(area))<154.0*154.0:
			continue
		land.refugee_rolls[plot_id] = day
		if rng.randf()>0.18+0.035*float(int(plot.level)-1):
			continue
		var point: Vector2 = _encounter_point(area,from,rng)
		if not point.is_finite():
			continue
		var sequence: int = int(land.get("refugee_seq",0))+1
		land.refugee_seq = sequence
		var id: String = "refugee:%d" % sequence
		var name: String = REFUGEE_NAMES[rng.randi_range(0,REFUGEE_NAMES.size()-1)]
		var row: Dictionary = _actor(id,"guard",name,point)
		row.merge({"role":"candidate","owner":plot.owner,"plot":plot_id,"zone":area.id,"cycle":int(area.get("cycle",0)),
			"power":rng.randi_range(6,14),"agility":rng.randi_range(58,84),"armor":rng.randi_range(0,8),
			"hp":rng.randi_range(72,115),"equipment":{},"patrol":[],"patrol_index":0,"purpose":"等待救助的难民"})
		row.max_hp = row.hp
		people[id] = row

func tick(home: Dictionary,land: Dictionary,combat: IslandCombat,delta: float,attendees: Dictionary={}) -> void:
	clock += delta
	var capital: Dictionary = home.get("capital",{})
	if not capital.is_empty():
		for resident: Dictionary in home.settlers.values():
			var rank: int = int(resident.district_index)
			var home_at: Vector2 = Vector2(resident.home_x,resident.home_y)
			var shop: Dictionary = land.get("professions",{}).get(str(resident.id),{})
			var offer: Dictionary = shop.get("offer",{})
			var offered: Dictionary = attendees.get(str(offer.get("target","")),{})
			if not offered.is_empty() and offered.zone==home.id and TimeManager.elapsed<860.0:
				var customer: Vector2 = IslandPlayer.point(offered)
				if customer.distance_to(home_at)<1440.0:
					resident.purpose = "送来稀有商品"
					var gap: float = IslandPlayer.point(resident).distance_to(customer)
					if gap<=88.0:
						resident.action = "greet"
						_person_heading(resident,IslandPlayer.point(resident).direction_to(customer))
						continue
					var position: Vector2 = customer.move_toward(IslandPlayer.point(resident),54.0)
					if _move(resident,home,position,54.0,delta):
						continue
			var elapsed: float = TimeManager.elapsed
			var aim: Vector2 = home_at
			var duty: String = "idle"
			resident.purpose = "返回住处"
			if elapsed>=38.0+float(rank%4)*6.0 and elapsed<750.0:
				var workstation: Vector2 = home_at+Vector2(-44.0 if rank%2==0 else 42.0,29.0)
				if WorldMap.walkable(home,workstation):
					aim = workstation
				duty = "work"
				resident.purpose = str(ProfessionShops.CAREERS.get(resident.kind,{}).get("work","处理职业事务"))
			elif elapsed>=750.0 and elapsed<1030.0:
				aim = Vector2(resident.get("shop_x",home_at.x),resident.get("shop_y",home_at.y))
				duty = "operate"
				resident.purpose = "在自家货架整理库存"
			elif elapsed>=1030.0:
				duty = "rest"
				resident.purpose = "在住处歇息"
			if not _move(resident,home,aim,45.0+float(rank%3)*4.0,delta):
				resident.action = duty if IslandPlayer.point(resident).distance_to(aim)<12.0 else "look"
	var living: Dictionary = land.get("refugees",{})
	for person: Dictionary in living.values():
		if person.role=="guard" and person.zone==home.id:
			var plot: Dictionary = land.plots.get(str(person.plot),{})
			if not plot.is_empty():
				_guard(person,home,plot,combat,delta)
	for id: String in routes.keys():
		if not living.has(id) and not home.get("settlers",{}).has(id):
			routes.erase(id)

func _guard(person: Dictionary,home: Dictionary,plot: Dictionary,combat: IslandCombat,delta: float) -> void:
	var lot: Rect2 = Construction.plot_rect(plot)
	var here: Vector2 = IslandPlayer.point(person)
	person.action_left = maxf(0.0,float(person.get("action_left",0.0))-delta)
	var foe: Dictionary = {}
	var distance: float = 152.0*152.0
	for mob: Dictionary in home.enemies.values():
		var target: Vector2 = IslandPlayer.point(mob)
		var gap: float = here.distance_squared_to(target)
		if lot.grow(18.0).has_point(target) and gap<distance:
			distance = gap
			foe = mob
	if float(person.get("recovery",0.0))>0.0:
		person.recovery = maxf(0.0,float(person.recovery)-delta)
	if float(person.get("windup_left",0.0))>0.0:
		person.windup_left = maxf(0.0,float(person.windup_left)-delta)
		person.action = "attack"
		if person.windup_left<=0.0:
			var locked: Dictionary = home.enemies.get(str(person.get("foe","")),{})
			if not locked.is_empty() and here.distance_squared_to(IslandPlayer.point(locked))<=68.0*68.0:
				var weapon: Dictionary = person.equipment.get("weapon",{}).get("stack",{})
				var damage: float = float(person.power)
				if not weapon.is_empty():
					var model: Dictionary = ConfigDB.entry("items",str(weapon.id))
					damage += float(model.get("stats",{}).get("damage",0.0))*QualityTier.power(int(weapon.q))*IslandGear.upgrade_power(weapon)*0.66
				combat.hurt_enemy(home,str(locked.id),damage,str(person.owner),here)
			person.recovery = 0.46
		return
	if person.action_left>0.0:
		return
	if not foe.is_empty():
		var aimed: Vector2 = IslandPlayer.point(foe)
		if distance<58.0*58.0 and _clear_path(home,here,aimed):
			_person_heading(person,here.direction_to(aimed))
			if float(person.get("recovery",0.0))<=0.0:
				person.windup_left = 0.41
				person.combat_windup = 0.41
				person.combat_span = 0.87
				person.action_left = person.combat_span
				person.action_seq = int(person.get("action_seq",0))+1
				person.actor_item = str(person.equipment.get("weapon",{}).get("stack",{}).get("id",""))
				person.attack_mode = "melee"
				person.foe = foe.id
				person.action = "attack"
			person.purpose = "保护地皮"
			return
		var approach: Vector2 = lot.get_center()+((aimed-lot.get_center()).clamp(-lot.size*0.5+Vector2(16,16),lot.size*0.5-Vector2(16,16)))
		if _move(person,home,approach,float(person.agility),delta,lot):
			person.purpose = "上前拦截"
			return
	var route: Array = person.patrol
	if route.is_empty():
		var top: Vector2 = lot.position+Vector2(23,23)
		var bottom: Vector2 = lot.end-Vector2(23,23)
		route = [top,Vector2(bottom.x,top.y),bottom,Vector2(top.x,bottom.y)]
	var index: int = posmod(int(person.patrol_index),route.size())
	var raw: Variant = route[index]
	var goal: Vector2 = WorldMap.array_point(raw) if raw is Array else Vector2(raw)
	if not WorldMap.walkable(home,goal):
		goal = _open_near(home,lot,goal)
	if goal.is_finite() and _move(person,home,goal,float(person.agility)*0.74,delta,lot):
		person.purpose = "巡逻地皮"
		return
	person.action = "idle"
	if not goal.is_finite() or here.distance_squared_to(goal)<13.0*13.0:
		person.patrol_index = (index+1)%route.size()

func _move(person: Dictionary,zone: Dictionary,goal: Vector2,speed: float,delta: float,within: Rect2=Rect2()) -> bool:
	var start: Vector2 = IslandPlayer.point(person)
	if start.distance_squared_to(goal)<8.0*8.0:
		return false
	var waypoint: Vector2 = goal
	var route: Dictionary = routes.get(str(person.id),{})
	var direct: Vector2 = start.move_toward(goal,96.0)
	if not _clear_path(zone,start,direct):
		var goal_tile: Vector2i = ZoneManager.tile_at(goal)
		if route.get("goal",Vector2i(-1,-1))!=goal_tile or clock>=float(route.get("expires",0.0)):
			route = {"goal":goal_tile,"cells":_path(zone,ZoneManager.tile_at(start),goal_tile,within),"expires":clock+1.1}
			routes[person.id] = route
		while not route.cells.is_empty() and ZoneManager.center(route.cells[0]).distance_squared_to(start)<12.0*12.0:
			route.cells.pop_front()
		if route.cells.is_empty():
			return false
		waypoint = ZoneManager.center(route.cells[0])
	var next: Vector2 = start.move_toward(waypoint,speed*delta)
	if (within.has_area() and not within.has_point(next)) or not WorldMap.walkable(zone,next):
		return false
	_person_heading(person,start.direction_to(next))
	IslandPlayer.move_to(person,next)
	person.action = "walk"
	return true

static func _clear_path(zone: Dictionary,start: Vector2,finish: Vector2) -> bool:
	for step: int in range(1,6):
		if not WorldMap.walkable(zone,start.lerp(finish,float(step)*0.2)):
			return false
	return true

static func _path(zone: Dictionary,start: Vector2i,goal: Vector2i,within: Rect2) -> Array[Vector2i]:
	var scope: Rect2i = Rect2i(start.min(goal)-Vector2i(4,4),(start-goal).abs()+Vector2i(9,9))
	if scope.size.x>46 or scope.size.y>46:
		return []
	var grid: AStarGrid2D = AStarGrid2D.new()
	grid.region = scope
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for y: int in range(scope.position.y,scope.end.y):
		for x: int in range(scope.position.x,scope.end.x):
			var cell: Vector2i = Vector2i(x,y)
			var middle: Vector2 = ZoneManager.center(cell)
			if cell!=start and ((within.has_area() and not within.has_point(middle)) or not WorldMap.walkable(zone,middle)):
				grid.set_point_solid(cell)
	return grid.get_id_path(start,goal,true)

static func _person_heading(person: Dictionary,aim: Vector2) -> void:
	person.dx = aim.x
	person.dy = aim.y
	if absf(aim.x)>0.05:
		person.facing = 1 if aim.x>0 else -1

static func _encounter_point(area: Dictionary, origin: Vector2, rng: RandomNumberGenerator) -> Vector2:
	for attempt: int in range(24):
		var offset: Vector2 = Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(90.0,181.0)
		var at: Vector2 = ZoneManager.center(ZoneManager.tile_at(origin+offset))
		if not WorldMap.walkable(area,at) or WorldMap.surface(area,ZoneManager.tile_at(at))=="hazard":
			continue
		if not area.get("enemies",{}).values().any(func(enemy: Dictionary) -> bool: return IslandPlayer.point(enemy).distance_squared_to(at)<72.0*72.0):
			return at
	return Vector2.INF

static func _actor(id: String, kind: String, name: String, point: Vector2) -> Dictionary:
	return {"id":id,"kind":kind,"name":name,"x":point.x,"y":point.y,"action":"idle","state":"idle",
		"facing":1,"dx":0.0,"dy":1.0,"purpose":"在城内活动"}

static func recruit(home: Dictionary, land: Dictionary, player: Dictionary, id: String) -> String:
	var guest: Dictionary = land.get("refugees",{}).get(id,{})
	if guest.is_empty() or guest.role!="candidate" or str(guest.owner)!=str(player.id):
		return "附近没有等待你救助的难民"
	if str(guest.zone)!=str(player.get("zone","")) or IslandPlayer.point(guest).distance_to(IslandPlayer.point(player))>ENCOUNTER_REACH:
		return "请靠近难民"
	var plot: Dictionary = land.get("plots",{}).get(guest.plot,{})
	if plot.is_empty() or str(plot.owner)!=str(player.id):
		return "请先认领地皮"
	var rect: Rect2 = Construction.plot_rect(plot)
	var open: Vector2 = _open_near(home,rect,rect.get_center())
	if not open.is_finite():
		return "地皮内没有可以站立的地方"
	guest.role = "guard"
	guest.zone = home.id
	guest.cycle = int(home.get("cycle",0))
	guest.purpose = "巡逻地皮"
	IslandPlayer.move_to(guest,open)
	return "已招募 %s，正在地皮执勤" % str(guest.name)

static func equip(land: Dictionary, player: Dictionary, id: String, key: String) -> String:
	var guard: Dictionary = _owned_guard(land,player,id)
	if guard.is_empty():
		return "请选择自己的警卫"
	var bag: Dictionary = player.get("bag",{})
	var stack: Dictionary = bag.get(key,{})
	if stack.is_empty() or not key in bag:
		return "行囊里没有该装备"
	var item: Dictionary = ConfigDB.entry("items",str(stack.id))
	var slot: String = _gear_slot(item)
	if slot.is_empty() or player.get("equipment",{}).values().has(key):
		return "请选择行囊中未穿戴的武器或防具"
	var proposed: Dictionary = bag.duplicate(true)
	var chosen: Dictionary = stack.duplicate(true)
	chosen.n = 1
	if not Inventory.remove(proposed,key,1):
		return "行囊里没有该装备"
	var previous: Dictionary = guard.equipment.get(slot,{})
	if not previous.is_empty() and not _return_equipment(proposed,previous):
		return "行囊空间不足，无法换下原有装备"
	player.bag = proposed
	guard.equipment[slot] = {"key":key,"stack":chosen}
	return "已为 %s 装备%s" % [guard.name,item.name]

static func dismiss(land: Dictionary, player: Dictionary, id: String) -> String:
	var guard: Dictionary = _owned_guard(land,player,id)
	if guard.is_empty():
		return "请选择自己的警卫"
	var proposed: Dictionary = player.bag.duplicate(true)
	for gear: Dictionary in guard.equipment.values():
		if not _return_equipment(proposed,gear):
			return "行囊空间不足，无法退回全部装备"
	player.bag = proposed
	land.refugees.erase(id)
	return "已解雇 %s，装备已全部退回" % str(guard.name)

static func _owned_guard(land: Dictionary, player: Dictionary, id: String) -> Dictionary:
	var guard: Dictionary = land.get("refugees",{}).get(id,{})
	return guard if guard.get("role","")=="guard" and guard.get("owner","")==player.id else {}

static func _gear_slot(item: Dictionary) -> String:
	if item.get("category","")=="weapon":
		return "weapon"
	if str(item.get("equip_slot","")) in ["head","body","legs","boots","cape","offhand","ring","neck"]:
		return str(item.equip_slot)
	var tags: Array = item.get("tags",[])
	if item.get("category","")=="armor":
		for slot: String in ["head","body","legs","boots","cape","offhand","ring","neck"]:
			if slot in tags:
				return slot
		return "body"
	return ""

static func _return_equipment(bag: Dictionary, gear: Dictionary) -> bool:
	var key: String = str(gear.key)
	var stack: Dictionary = gear.stack
	var item: Dictionary = ConfigDB.entry("items",str(stack.id))
	var limit: int = int(item.get("max_stack",1))
	if bag.has(key):
		var existing: Dictionary = bag[key].duplicate(true)
		existing.n = 1
		if existing==stack and int(bag[key].n)<limit and not stack.has("instance_uuid"):
			bag[key].n = int(bag[key].n)+1
			return true
	if bag.size()>=Inventory.CAPACITY:
		return false
	if bag.has(key):
		var suffix: int = 2
		while bag.has("%s:%d" % [gear.key,suffix]):
			suffix += 1
		key = "%s:%d" % [gear.key,suffix]
	bag[key] = stack.duplicate(true)
	return true

static func set_patrol(home: Dictionary, land: Dictionary, player: Dictionary, id: String, points: Array) -> String:
	var guard: Dictionary = _owned_guard(land,player,id)
	if guard.is_empty():
		return "请选择自己的警卫"
	var plot: Dictionary = land.get("plots",{}).get(guard.plot,{})
	if plot.is_empty() or points.size()>8:
		return "最多设置八个地皮内的巡逻点"
	var rect: Rect2 = Construction.plot_rect(plot)
	var route: Array = []
	for raw: Variant in points:
		var point: Vector2 = WorldMap.array_point(raw) if raw is Array else raw if raw is Vector2 else Vector2.INF
		if not point.is_finite() or not rect.has_point(point) or not WorldMap.walkable(home,point):
			return "巡逻点必须位于可通行的地皮内"
		route.append([point.x,point.y])
	guard.patrol = route
	guard.patrol_index = 0
	return "已恢复全地皮巡逻" if route.is_empty() else "已设置 %d 个巡逻点" % route.size()

static func _open_near(home: Dictionary, rect: Rect2, desired: Vector2) -> Vector2:
	var original: Vector2i = ZoneManager.tile_at(desired)
	var limit: int = ceili(maxf(rect.size.x,rect.size.y)/32.0)
	for radius: int in range(limit):
		for y: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:
					continue
				var point: Vector2 = ZoneManager.center(original+Vector2i(x,y))
				if rect.has_point(point) and WorldMap.walkable(home,point):
					return point
	return Vector2.INF
