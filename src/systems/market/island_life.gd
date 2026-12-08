extends RefCounted

const SHIFT_STARTS: Array[int] = [360,440,520,615,720,825]
const SHIFT_LENGTH: int = 360
const SETTLEMENT_ROUTE_MARGIN: int = 10
const WORKPLACES: Dictionary = {
	"farmer":["garden_plot","shelf"], "merchant":["counter","market_sign"],
	"chef":["cooking_pot"], "smith":["anvil","forge"],
	"guard":["noticeboard","arrow_tower"], "herbalist":["silkworm_box","apiary"],
	"stock":["stock_chest","shelf"], "cashier":["counter","counter_grand"],
	"greeter":["market_sign","shelf"],
}
const PUBLIC_STOPS: Dictionary = {
	"farmer":["garden_plot","farm_plot","shelf"], "merchant":["market_sign","noticeboard","shelf","counter"],
	"chef":["cooking_pot"], "smith":["anvil","forge","workbench"], "guard":["noticeboard","gate","arrow_tower"],
	"herbalist":["silkworm_box","apiary","herb_rack","garden_plot"],
	"stock":["stock_chest","shelf","workbench"], "cashier":["counter","shelf"], "greeter":["market_sign","noticeboard","bench"],
}
const WORDS: Dictionary = {
	"farmer":["今年的小麦出苗很匀。","收割后我会带一篮去集市。"],
	"merchant":["码头的商船刚靠岸。","等摊位摆好，我去问问船上的货。"],
	"chef":["南边的鱼塘有新鲜鳟鱼。","晚些时候来尝尝我的炖菜。"],
	"smith":["等炉火稳了就能打下一批铁件。","有空帮我留意结实的木柄。"],
	"guard":["我刚巡过广场北边。","路上碰见麻烦就来找我。"],
	"herbalist":["露水退了，草药正适合采摘。","煮药的时候别把火烧得太旺。"],
	"stock":["我刚去看了补货箱。","空出来的货架很快就会补上。"],
	"cashier":["我把今天的账理好了。","结账时记得把零钱备着。"],
	"greeter":["今天广场上来了些新面孔。","我打算去路口和他们打声招呼。"],
}
const STOPS: Array[Vector2] = [
	Vector2(-78,-104),Vector2(40,-92),Vector2(106,-41),Vector2(143,-98),
	Vector2(-142,-91),Vector2(-40,-159),Vector2(72,-162),Vector2(161,-15),
	Vector2(-34,-35),Vector2(19,26),Vector2(95,-12),Vector2(-127,18),
]
const TOWN_ROUTES: Dictionary = {
	"farmer":[[8,"查看田间"],[9,"沿农圃送货"],[1,"到广场布摊"]],
	"merchant":[[2,"到摊位提货"],[3,"确认商道"],[1,"到广场交接货物"]],
	"chef":[[11,"走访灶坊"],[2,"寻找食材"],[10,"到市场问价"]],
	"smith":[[4,"到工坊选料"],[5,"查看工坊入口"],[0,"查看商会委托"]],
	"guard":[[6,"巡视北路"],[9,"巡视南路"],[0,"回招募板交班"]],
	"herbalist":[[8,"查看药圃"],[7,"寻找采集者"],[2,"查看草药货架"]],
	"stock":[[2,"检查货架"],[10,"回仓库取货"],[3,"检查卸货通道"]],
	"cashier":[[3,"前往结账区"],[2,"查看队伍"],[1,"回市场交账"]],
	"greeter":[[0,"到广场迎客"],[7,"招呼来访者"],[9,"回南路迎客"]],
}

var roster: Array[Dictionary] = []
var plans: Dictionary = {}
var elapsed: float = 0.0
var next_roster_check: float = 0.0
var next_meeting_check: float = 0.0
var navigation_revision: int = 0
var next_navigation_check: float = 0.0
var grid: AStarGrid2D = AStarGrid2D.new()
var nav_home: Dictionary = {}
var static_solids: Dictionary = {}
var changing_solids: Dictionary = {}
var decor: Dictionary = {}
var lease_window: float = 0.0
var nav_props: Dictionary = {}
var nav_prop_count: int = -1
var prop_solids: Dictionary = {}

static func purposeful(home: Dictionary) -> bool:
	return bool(home.get("frontier",false) or home.get("purposeful_life",false))

func tick(home: Dictionary, clerks: Dictionary, delta: float, capacity: int=0, stocked: bool=false) -> int:
	if roster.is_empty():
		for row: Dictionary in ConfigDB.rows("npcs"):
			if row.type!="order":
				roster.append(row)
	elapsed += delta
	var frontier: bool = purposeful(home)
	# An empty arrival area needs no path grid until it has someone to navigate it.
	if frontier and capacity==0 and home.visitors.is_empty() and clerks.is_empty():
		return 0
	if elapsed>=next_navigation_check:
		next_navigation_check = elapsed+0.55
		_refresh_navigation(home)
	var arrivals: int = 0
	if elapsed>=next_roster_check:
		next_roster_check = elapsed+0.35
		if frontier:
			arrivals = _schedule_frontier(home,clerks,capacity,stocked)
		else:
			_schedule(home,clerks)
	var people: Dictionary = _participants(home,clerks)
	for id: String in plans.keys():
		if not people.has(id):
			plans.erase(id)
	for person: Dictionary in people.values():
		var plan: Dictionary = _plan(person)
		var other: String = str(person.get("social_partner",""))
		if not other.is_empty() and not people.has(other):
			_release(person,plan)
		if not _walkable(home,IslandPlayer.point(person)):
			var clear: Vector2 = _open_near(home,IslandPlayer.point(person),people,person.id)
			if clear.is_finite():
				IslandPlayer.move_to(person,clear)
		if frontier:
			_step_frontier(home,person,plan,people,delta)
		else:
			_step(home,person,plan,people,delta)
	for person: Dictionary in people.values():
		var partner: Dictionary = people.get(person.get("social_partner",""),{})
		if not partner.is_empty() and str(person.id)<str(partner.id):
			_update_pair(person,partner)
	if not frontier and elapsed>=next_meeting_check:
		next_meeting_check = elapsed+0.32
		_arrange_meeting(home,people)
	return arrivals

func _participants(home: Dictionary, clerks: Dictionary) -> Dictionary:
	var people: Dictionary = {}
	for person: Dictionary in home.visitors.values():
		if person.get("resident",false):
			people[person.id] = person
	for person: Dictionary in clerks.values():
		people[person.id] = person
	return people

func _schedule(home: Dictionary, clerks: Dictionary) -> void:
	var minute: int = TimeManager.minute_of_day()
	var origin: Vector2 = WorldMap.spawn_point(home)
	var people: Dictionary = _participants(home,clerks)
	var elsewhere: Dictionary = {}
	for customer: Dictionary in home.visitors.values():
		if not customer.get("resident",false):
			elsewhere[customer.kind] = true
	for employee: Dictionary in clerks.values():
		elsewhere[employee.kind] = true
	for index: int in range(roster.size()):
		var model: Dictionary = roster[index]
		var id: String = "resident:"+str(model.id)
		var starts: int = SHIFT_STARTS[index%SHIFT_STARTS.size()]
		var on_shift: bool = minute>=starts and minute<starts+SHIFT_LENGTH and not elsewhere.has(model.id)
		var person: Dictionary = home.visitors.get(id,{})
		if on_shift and person.is_empty():
			var slot: int = posmod(index*7+(TimeManager.day-1)*3,STOPS.size())
			var desired: Vector2 = origin+STOPS[slot]
			var point: Vector2 = _open_near(home,desired,people,id)
			if point.is_finite():
				person = {"id":id,"kind":model.id,"resident":true,"state":"idle","action":"idle",
					"x":point.x,"y":point.y,"dx":0.0,"dy":1.0,"facing":1,"shelf":"","key":""}
				home.visitors[id] = person
				people[id] = person
				_face(person,origin-point)
		elif not person.is_empty() and not on_shift and person.state!="exit":
			var peer: Dictionary = people.get(person.get("social_partner",""),{})
			if not peer.is_empty():
				_release(peer,_plan(peer))
			var plan: Dictionary = _plan(person)
			_release(person,plan)
			var exit: Vector2 = origin+Vector2(177.0+float(index%3)*34.0,153.0)
			_go(person,plan,_open_near(home,exit,people,id),false,"exit")
			plan.until = elapsed+17.0

func _schedule_frontier(home: Dictionary, clerks: Dictionary, capacity: int, stocked: bool) -> int:
	var minute: int = TimeManager.minute_of_day()
	var active: bool = minute>=360 and minute<1170
	var visitors: Dictionary = {}
	var roles_in_town: Dictionary = {}
	for person: Dictionary in home.visitors.values():
		roles_in_town[person.kind] = true
		if person.get("resident",false):
			visitors[person.id] = person
	for person: Dictionary in clerks.values():
		roles_in_town[person.kind] = true
	# Leave room for at least one real buyer when the shop is operating.
	var slots: int = maxi(0,capacity-1) if stocked else capacity
	if not active or elapsed<lease_window or visitors.size()>=slots or home.visitors.size()>=capacity:
		return 0
	lease_window = elapsed+maxf(4.0,10.0-float(capacity)*0.6)
	var people: Dictionary = _participants(home,clerks)
	for visitor: Dictionary in home.visitors.values():
		people[visitor.id] = visitor
	var point: Vector2 = arrival(home,people,"")
	var start: int = posmod(TimeManager.day*5+floori(elapsed/7.0),roster.size())
	for offset: int in range(roster.size()):
		var model: Dictionary = roster[(start+offset)%roster.size()]
		if roles_in_town.has(model.id):
			continue
		var person: Dictionary = {"id":"resident:"+str(model.id),"kind":model.id,"resident":true,"state":"idle","action":"idle",
			"x":point.x,"y":point.y,"dx":0.0,"dy":-1.0,"facing":1,"shelf":"","key":""}
		var destination: Dictionary = _public_stop(home,person,people)
		if destination.is_empty():
			continue
		person.visit_site = destination.site
		person.visit_label = destination.label
		person.purpose = "拜访"+str(destination.label)
		home.visitors[person.id] = person
		var plan: Dictionary = _plan(person)
		_go(person,plan,destination.point,false,"visit")
		plan.until = elapsed+maxf(12.0,point.distance_to(destination.point)/36.0+7.0)
		return 1
	return 0

func _public_stop(home: Dictionary, person: Dictionary, people: Dictionary) -> Dictionary:
	var at: Vector2 = IslandPlayer.point(person)
	var role: String = _role(person)
	var best: Dictionary = {}
	var distance: float = INF
	for building: Dictionary in home.buildings.values():
		var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
		var itinerary: Array = PUBLIC_STOPS.get(role,[])
		if building.kind not in itinerary and spec.kind not in itinerary:
			continue
		if spec.kind=="shelf" and building.goods.is_empty():
			continue
		var point: Vector2 = _open_near(home,IslandPlayer.point(building)+Vector2(0,28),people,person.id)
		var gap: float = at.distance_squared_to(point)
		if point.is_finite() and gap<distance and _connects(at,point):
			best = {"point":point,"site":str(building.id),"label":str(spec.name)}
			distance = gap
	if best.is_empty() and role in ["farmer","herbalist"]:
		for key: String in home.farms:
			var edge: Vector2 = ZoneManager.center(ZoneManager.unkey(key))+Vector2(0,32)
			var point: Vector2 = _open_near(home,edge,people,person.id)
			var gap: float = at.distance_squared_to(point)
			if point.is_finite() and gap<distance and _connects(at,point):
				best = {"point":point,"site":"farm:"+key,"label":"农圃"}
				distance = gap
	return best

func _step_frontier(home: Dictionary, person: Dictionary, plan: Dictionary, people: Dictionary, delta: float) -> void:
	var minute: int = TimeManager.minute_of_day()
	if person.state=="attention":
		if elapsed<float(plan.until):
			return
		_release(person,plan)
	var current: Vector2 = IslandPlayer.point(person)
	if person.get("resident",false):
		var site: String = str(person.get("visit_site",""))
		var exists: bool = home.farms.has(site.trim_prefix("farm:")) if site.begins_with("farm:") else home.buildings.has(site)
		if person.state=="exit":
			if elapsed>=float(plan.until) or _travel(home,person,plan,people,delta):
				home.visitors.erase(person.id)
			return
		if minute<360 or minute>=1170 or not exists or person.state in ["visit","look_at_site"] and elapsed>=float(plan.until):
			person.purpose = "沿路离岛"
			_go(person,plan,arrival(home,{},person.id),false,"exit")
			plan.until = elapsed+maxf(12.0,current.distance_to(plan.goal)/34.0+5.0)
			return
		if person.state=="visit" and _travel(home,person,plan,people,delta):
			person.state = "look_at_site"
			person.action = "look"
			person.purpose = "察看"+str(person.visit_label)
			plan.until = elapsed+5.5
		elif person.state=="idle":
			var stop: Dictionary = _public_stop(home,person,people)
			if not stop.is_empty():
				person.visit_site = stop.site
				person.visit_label = stop.label
				_go(person,plan,stop.point,false,"visit")
				plan.until = elapsed+maxf(12.0,current.distance_to(stop.point)/36.0+7.0)
		return
	_step_worker(home,person,plan,people,delta,minute)

func _step_worker(home: Dictionary, person: Dictionary, plan: Dictionary, people: Dictionary, delta: float, minute: int) -> void:
	var station: Dictionary = home.buildings.get(plan.get("assignment",""),{})
	if elapsed>=float(plan.until):
		# Recheck changes to work sites only on assignment review or navigation changes.
		station = _station(home,person) if minute>=360 and minute<1230 else {}
		var assignment: String = str(station.get("id",""))
		plan.until = elapsed+1.0
		var point: Vector2 = IslandPlayer.point(person)
		if not person.has("rest_tile"):
			var rest: Vector2i = ZoneManager.tile_at(arrival(home,people,person.id))
			person.rest_tile = [rest.x,rest.y]
		var prior: String = str(plan.get("assignment",""))
		if prior!=assignment or not (plan.goal as Vector2).is_finite():
			var desired: Vector2 = ZoneManager.center(Vector2i(int(person.rest_tile[0]),int(person.rest_tile[1]))) if station.is_empty() else IslandPlayer.point(station)+Vector2(0,24)
			var point_at: Vector2 = _open_near(home,desired,people,person.id)
			if point_at.is_finite() and _connects(point,point_at):
				_go(person,plan,point_at,not station.is_empty(),"walk_to_duty")
				plan.assignment = assignment
				plan.until = elapsed+1.0
			else:
				person.state = "idle"
				person.action = "idle"
				person.purpose = "等候通往岗位的路"
				plan.goal = Vector2.INF
				return
	person.purpose = "回到休息处" if station.is_empty() else "前往"+str(ConfigDB.entry("buildings",station.kind).name)+"上工"
	if person.state=="walk_to_duty" and _travel(home,person,plan,people,delta):
		if station.is_empty():
			person.state = "idle"
			person.action = "idle"
		else:
			person.state = "work"
			person.action = "work"
			person.work_target = station.id
			_face(person,IslandPlayer.point(station)-IslandPlayer.point(person))
	if person.state=="work":
		person.purpose = "正在工作"
	elif person.state=="idle":
		person.purpose = "休息，等待工作"

func _plan(person: Dictionary) -> Dictionary:
	var id: String = person.id
	if not plans.has(id):
		var offset: float = float(posmod(id.hash(),47))*0.027
		plans[id] = {"goal":Vector2.INF,"until":elapsed+0.9+offset,"chat_due":elapsed+2.2+offset,
			"stop":posmod(id.hash(),STOPS.size()),"visits":0,"work":false,"route":[],"revision":-1}
		person.state = "idle"
		person.action = "idle"
		person.erase("social_partner")
		person.erase("social_line")
	return plans[id]

func _step(home: Dictionary, person: Dictionary, plan: Dictionary, people: Dictionary, delta: float) -> void:
	if person.state in ["chat","attention"]:
		if person.state=="attention" and elapsed>=float(plan.until):
			_release(person,plan)
		return
	var aim: Vector2 = plan.goal
	if person.state=="exit" and (elapsed>=float(plan.until) or not aim.is_finite() or IslandPlayer.point(person).distance_to(aim)<=3.0):
		home.visitors.erase(person.id)
		return
	if person.state in ["roam","meet","exit"]:
		if _travel(home,person,plan,people,delta):
			if person.state=="roam":
				var at_work: bool = bool(plan.work)
				person.state = "work" if at_work else "idle"
				person.action = "work" if at_work else "look"
				plan.until = elapsed+(2.6 if at_work else 2.25)
				if at_work:
					var workstation: Vector2 = plan.get("workstation",Vector2.INF)
					if workstation.is_finite():
						_face(person,workstation-IslandPlayer.point(person))
					if home.buildings.has(plan.get("work_target","")):
						person.work_target = plan.work_target
				else:
					plan.look_turned = false
		elif person.state=="roam" and elapsed>=float(plan.until):
			_release(person,plan)
		return
	if elapsed>=float(plan.until):
		_choose_destination(home,person,plan,people)
	elif person.action=="look":
		var pause: float = float(plan.until)-elapsed
		if pause<0.9:
			person.action = "idle"
		elif pause<1.45 and not plan.get("look_turned",false):
			var turn: float = -1.0 if int(plan.visits)%2==0 else 1.0
			_face(person,Vector2(float(person.dx),float(person.dy)).rotated(turn*PI/2.0))
			plan.look_turned = true

func _choose_destination(home: Dictionary, person: Dictionary, plan: Dictionary, people: Dictionary) -> void:
	plan.visits = int(plan.visits)+1
	var assigned: bool = not person.get("resident",false)
	var wants_work: bool = (int(plan.visits)%3==0) if not assigned else (int(plan.visits)%3!=0)
	var point: Vector2 = IslandPlayer.point(person)
	var preferred: Vector2 = Vector2.INF
	if wants_work:
		var fixture: Dictionary = _station(home,person)
		if not fixture.is_empty():
			var station: Vector2 = IslandPlayer.point(fixture)
			preferred = _open_near(home,station+Vector2(0,29),people,person.id)
			if preferred.is_finite() and _connects(point,preferred):
				plan.workstation = station
				plan.work_target = fixture.id
				person.purpose = "到工作地点上工"
				_go(person,plan,preferred,true)
				return
	var origin: Vector2 = WorldMap.spawn_point(home)
	var itinerary: Array = TOWN_ROUTES.get(_role(person),TOWN_ROUTES.merchant)
	for attempt: int in range(itinerary.size()):
		plan.stop = posmod(int(plan.stop)+1,itinerary.size())
		var stop: Array = itinerary[int(plan.stop)]
		var desired: Vector2 = origin+STOPS[int(stop[0])]
		preferred = _open_near(home,desired,people,person.id)
		if preferred.is_finite() and point.distance_to(preferred)>=28.0 and _connects(point,preferred):
			person.purpose = str(stop[1])
			_go(person,plan,preferred)
			return
	_release(person,plan)

func _station(home: Dictionary, person: Dictionary) -> Dictionary:
	var key: String = _role(person)
	var candidates: Array = WORKPLACES.get(key,[])
	for facility: String in candidates:
		for entry: Dictionary in home.buildings.values():
			if entry.kind==facility and (person.get("owner","")=="" or entry.owner==person.owner):
				return entry
	return {}

func _role(person: Dictionary) -> String:
	var spec: Dictionary = ConfigDB.entry("npcs",person.kind)
	return str(spec.get("role",person.kind))

func _go(person: Dictionary, plan: Dictionary, destination: Vector2, work: bool=false, next_state: String="roam") -> void:
	person.erase("work_target")
	person.state = next_state
	plan.goal = destination
	plan.work = work
	plan.until = elapsed+12.0
	plan.route.clear()
	plan.revision = -1

func _release(person: Dictionary, plan: Dictionary) -> void:
	person.erase("work_target")
	person.state = "idle"
	person.action = "idle"
	person.erase("social_partner")
	person.erase("social_line")
	person.erase("speech_left")
	plan.goal = Vector2.INF
	plan.until = elapsed+0.95
	plan.chat_due = elapsed+9.0+float(posmod(person.id.hash(),9))*0.36
	plan.route.clear()

func _arrange_meeting(home: Dictionary, people: Dictionary) -> void:
	var candidates: Array[Dictionary] = []
	for person: Dictionary in people.values():
		if person.state not in ["idle","work"] or float(plans[person.id].chat_due)>elapsed:
			continue
		candidates.append(person)
	for i: int in range(candidates.size()):
		var first: Dictionary = candidates[i]
		var a: Vector2 = IslandPlayer.point(first)
		for j: int in range(i+1,candidates.size()):
			var second: Dictionary = candidates[j]
			var b: Vector2 = IslandPlayer.point(second)
			var gap: float = a.distance_to(b)
			if gap>121.0:
				continue
			var axis: Vector2 = Vector2.RIGHT if absf(a.x-b.x)>=absf(a.y-b.y) else Vector2.DOWN
			if (b-a).dot(axis)<0.0:
				axis = -axis
			var center: Vector2 = a.lerp(b,0.5)
			for offset: Vector2 in [Vector2.ZERO,axis.orthogonal()*18.0,-axis.orthogonal()*18.0]:
				var here: Vector2 = center+offset-axis*18.0
				var there: Vector2 = center+offset+axis*18.0
				if not _walkable(home,here) or not _walkable(home,there):
					continue
				if not _connects(a,here) or not _connects(b,there):
					continue
				first.social_partner = second.id
				second.social_partner = first.id
				_go(first,plans[first.id],here,false,"meet")
				_go(second,plans[second.id],there,false,"meet")
				return

func _update_pair(a: Dictionary, b: Dictionary) -> void:
	var first: Dictionary = plans[a.id]
	var second: Dictionary = plans[b.id]
	if a.state=="meet" and b.state=="meet":
		if elapsed>=float(first.until):
			_release(a,first)
			_release(b,second)
		elif IslandPlayer.point(a).distance_to(first.goal)<4.0 and IslandPlayer.point(b).distance_to(second.goal)<4.0:
			a.state = "chat"
			b.state = "chat"
			first.chat_start = elapsed
			second.chat_start = elapsed
		return
	if a.state!="chat" or b.state!="chat":
		_release(a,first)
		if b.state!="exit":
			_release(b,second)
		return
	var phase: float = elapsed-float(first.get("chat_start",elapsed))
	if phase>=5.5:
		_release(a,first)
		_release(b,second)
		return
	var facing: Vector2 = IslandPlayer.point(b)-IslandPlayer.point(a)
	_face(a,facing)
	_face(b,-facing)
	var first_turn: bool = phase<2.9
	a.action = "greet" if phase<0.62 else ("talk" if first_turn else "listen")
	b.action = "greet" if phase<0.62 else ("listen" if first_turn else "talk")
	a.social_line = _line(a,0) if a.action=="talk" else ""
	b.social_line = _line(b,1) if b.action=="talk" else ""

func _line(person: Dictionary, index: int) -> String:
	var lines: Array = WORDS.get(_role(person),["早上好。","回头广场上见。"])
	return str(lines[index%lines.size()])

func chat_with(home: Dictionary, clerks: Dictionary, player: Dictionary, id: String) -> String:
	var person: Dictionary = home.visitors.get(id,clerks.get(id,{}))
	if person.is_empty() or (not person.get("resident",false) and not clerks.has(id)):
		return "现在找不到这位岛民"
	var toward: Vector2 = IslandPlayer.point(player)-IslandPlayer.point(person)
	if toward.length()>108.0:
		return "请靠近岛民再交谈"
	var state: String = str(person.get("state","idle"))
	if state=="chat" or state=="meet":
		return "%s正在和同伴聊天。" % ConfigDB.entry("npcs",person.kind).name
	if state=="exit":
		return "%s正要回家。" % ConfigDB.entry("npcs",person.kind).name
	var plan: Dictionary = _plan(person)
	_face(person,toward)
	person.state = "attention"
	person.action = "talk"
	person.erase("work_target")
	var dialogue: String = _line(person,0)
	if purposeful(home):
		if person.get("resident",false):
			dialogue = "我沿南路过来的，想看看你这里的%s。" % str(person.get("visit_label","营地"))
		elif state=="work":
			dialogue = "我在岗位上。准备好的货物和器具，可以交给我。"
		else:
			dialogue = "我在这儿等候轮班。安排好工位，我会自己过去。"
	person.social_line = dialogue
	person.speech_left = 2.6
	plan.until = elapsed+2.6
	plan.route.clear()
	return "%s：%s" % [ConfigDB.entry("npcs",person.kind).name,dialogue]

func _face(person: Dictionary, toward: Vector2) -> void:
	if toward.length_squared()<0.01:
		return
	var heading: Vector2 = toward.normalized()
	person.dx = heading.x
	person.dy = heading.y
	if absf(heading.x)>0.1:
		person.facing = 1 if heading.x>0.0 else -1

func _travel(home: Dictionary, person: Dictionary, plan: Dictionary, people: Dictionary, delta: float) -> bool:
	var point: Vector2 = IslandPlayer.point(person)
	var aim: Vector2 = plan.goal
	if not aim.is_finite() or point.distance_to(aim)<3.0:
		person.action = "idle"
		return true
	if int(plan.revision)!=navigation_revision:
		plan.route = _route(point,aim)
		plan.revision = navigation_revision
	var route: Array = plan.route
	while not route.is_empty() and point.distance_to(route[0])<2.5:
		route.pop_front()
	if route.is_empty() and ZoneManager.tile_at(point)!=ZoneManager.tile_at(aim):
		person.action = "idle"
		return false
	var target: Vector2 = aim if route.is_empty() else route[0]
	var urgent: bool = person.state=="roam" and (_role(person)=="guard" or person.kind=="clerk_5") and point.distance_to(aim)>115.0
	var speed: float = 73.0 if urgent else 51.0+float(posmod(person.kind.hash(),12))
	var proposed: Vector2 = point.move_toward(target,speed*delta)
	if not _walkable(home,proposed):
		plan.revision = -1
		person.action = "idle"
		return false
	if not _separated(proposed,people,person.id,10.5,point):
		var side: Vector2 = (target-point).normalized().orthogonal()
		for bias: float in [1.0,-1.0]:
			var around: Vector2 = (proposed-point)+side*speed*delta*bias
			var detour: Vector2 = point+around.limit_length(speed*delta)
			if _walkable(home,detour) and _separated(detour,people,person.id,10.5,point):
				proposed = detour
				break
		if not _separated(proposed,people,person.id,10.5,point):
			person.action = "idle"
			return false
	_face(person,proposed-point)
	person.action = "run" if urgent else "walk"
	IslandPlayer.move_to(person,proposed)
	return false

func _refresh_navigation(home: Dictionary) -> void:
	var same_home: bool = is_same(home,nav_home)
	var region: Rect2i = _navigation_bounds(home)
	if same_home and bool(home.get("voyage",false)):
		region = grid.region.merge(region)
	var new_site: bool = not same_home or grid.region!=region
	if new_site:
		nav_home = home
		grid.region = region
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		grid.update()
		static_solids.clear()
		changing_solids.clear()
		if region.get_area()<home.terrain.size():
			for y: int in range(region.position.y,region.end.y):
				for x: int in range(region.position.x,region.end.x):
					var cell: Vector2i = Vector2i(x,y)
					if home.terrain.get(ZoneManager.key(cell),"")=="water":
						static_solids[cell] = true
		else:
			for key: String in home.terrain:
				if home.terrain[key]=="water":
					var cell: Vector2i = ZoneManager.unkey(key)
					if region.has_point(cell):
						static_solids[cell] = true
		var marker: Vector2i = IslandLandmark.tile(home)
		for x: int in range(marker.x-2,marker.x+3):
			var cell: Vector2i = Vector2i(x,marker.y)
			if grid.is_in_boundsv(cell) and IslandLandmark.blocks(home,ZoneManager.center(cell)):
				static_solids[cell] = true
		for cell: Vector2i in static_solids:
			grid.set_point_solid(cell)
	var obstacles: Dictionary = {}
	# Existing land only loses natural obstacles. New seeds and regenerated zones
	# supply another property table, so update the cached trunks on identity/count.
	if new_site or not is_same(home.props,nav_props) or home.props.size()!=nav_prop_count:
		nav_props = home.props
		nav_prop_count = nav_props.size()
		prop_solids.clear()
		if region.get_area()<nav_props.size():
			for y: int in range(region.position.y,region.end.y):
				for x: int in range(region.position.x,region.end.x):
					var cell: Vector2i = Vector2i(x,y)
					if nav_props.get(ZoneManager.key(cell),{}).get("kind","") in ["tree","rock"]:
						prop_solids[cell] = true
		else:
			for key: String in nav_props:
				if nav_props[key].kind in ["tree","rock"]:
					var cell: Vector2i = ZoneManager.unkey(key)
					if region.has_point(cell):
						prop_solids[cell] = true
	var solids: Dictionary = prop_solids.duplicate()
	for key: String in home.get("occupancy",{}):
		var cell: Vector2i = ZoneManager.unkey(key)
		if region.has_point(cell) and not WorldMap.walkable(home,ZoneManager.center(cell)):
			solids[cell] = true
	for building: Dictionary in home.buildings.values():
		var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
		if not spec.get("free_place",false) or building.kind in ["carpet","runner"]:
			continue
		var point: Vector2 = IslandPlayer.point(building)
		var cell: Vector2i = ZoneManager.tile_at(point)
		if not region.has_point(cell):
			continue
		var bucket: Array = obstacles.get(cell,[])
		bucket.append(point)
		obstacles[cell] = bucket
		if point.distance_squared_to(ZoneManager.center(cell))<104.0:
			solids[cell] = true
	if not new_site and solids==changing_solids and obstacles==decor:
		return
	navigation_revision += 1
	decor = obstacles
	for cell: Vector2i in changing_solids:
		if not solids.has(cell) and not static_solids.has(cell) and grid.is_in_boundsv(cell):
			grid.set_point_solid(cell,false)
	for cell: Vector2i in solids:
		if not changing_solids.has(cell) and grid.is_in_boundsv(cell):
			grid.set_point_solid(cell)
	changing_solids = solids

func _navigation_bounds(home: Dictionary) -> Rect2i:
	var full: Rect2i = Rect2i(2,2,int(home.width)-4,int(home.height)-4)
	if not bool(home.get("voyage",false)):
		return full
	var spawn: Vector2i = ZoneManager.tile_at(WorldMap.spawn_point(home))
	var stops: Rect2i = Rect2i(spawn-Vector2i(11,10),Vector2i(23,21))
	var entry: Array = home.get("visitor_entry",[])
	if entry.size()==2:
		stops = stops.expand(Vector2i(int(entry[0]),int(entry[1])))
	for building: Dictionary in home.buildings.values():
		var kind: String = str(building.kind)
		var spec: Dictionary = ConfigDB.entry("buildings",kind)
		if spec.get("kind","") in ["station","shelf","counter","facility","board","storage","farm"] or kind in ["market_sign","bench","bed","gate","arrow_tower"]:
			stops = stops.expand(ZoneManager.tile_at(IslandPlayer.point(building)))
	for visitor: Dictionary in home.visitors.values():
		stops = stops.expand(ZoneManager.tile_at(IslandPlayer.point(visitor)))
	return stops.grow(SETTLEMENT_ROUTE_MARGIN).intersection(full)

func _walkable(home: Dictionary, point: Vector2) -> bool:
	if not WorldMap.walkable(home,point):
		return false
	if not decor.is_empty():
		var center: Vector2i = ZoneManager.tile_at(point)
		for y: int in range(center.y-1,center.y+2):
			for x: int in range(center.x-1,center.x+2):
				for position: Vector2 in decor.get(Vector2i(x,y),[]):
					if position.distance_squared_to(point)<104.0:
						return false
	return true

func walkable(home: Dictionary, point: Vector2) -> bool:
	return _walkable(home,point)

func open_stop(home: Dictionary, desired: Vector2) -> Vector2:
	if not desired.is_finite():
		return Vector2.INF
	# Preserve the authored customer contact when it falls on a navigable tile.
	var cell: Vector2i = ZoneManager.tile_at(desired)
	if _walkable(home,desired) and grid.is_in_boundsv(cell) and not grid.is_point_solid(cell):
		return desired
	return _open_near(home,desired,{},"")

func arrival(home: Dictionary, people: Dictionary, id: String) -> Vector2:
	var point: Vector2 = WorldMap.spawn_point(home)
	var entrance: Array = home.get("visitor_entry",[])
	if entrance.size()==2:
		point = ZoneManager.center(Vector2i(int(entrance[0]),int(entrance[1])))
	else:
		point += Vector2(0,192.0)
	var open: Vector2 = _open_near(home,point,people,id)
	return open if open.is_finite() else WorldMap.spawn_point(home)

func _open_near(home: Dictionary, point: Vector2, people: Dictionary, id: String) -> Vector2:
	var tile: Vector2i = ZoneManager.tile_at(point)
	# Path endpoints use navigable tile centers. Search from the intended stop outward.
	for radius: int in range(4):
		for y: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:
					continue
				var cell: Vector2i = tile+Vector2i(x,y)
				var candidate: Vector2 = ZoneManager.center(cell)
				if _walkable(home,candidate) and _separated(candidate,people,id,23.0):
					return candidate
	return Vector2.INF

func _separated(point: Vector2, people: Dictionary, own: String, radius: float, previous: Vector2=Vector2.INF) -> bool:
	for person: Dictionary in people.values():
		if person.id==own:
			continue
		var other: Vector2 = IslandPlayer.point(person)
		if point.distance_squared_to(other)<radius*radius and (not previous.is_finite() or point.distance_squared_to(other)<previous.distance_squared_to(other)):
			return false
	return true

func _connects(point: Vector2, destination: Vector2) -> bool:
	return ZoneManager.tile_at(point)==ZoneManager.tile_at(destination) or not _route(point,destination).is_empty()

func can_reach(point: Vector2, destination: Vector2) -> bool:
	return point.is_finite() and destination.is_finite() and _connects(point,destination)

func route(point: Vector2, destination: Vector2) -> Array[Vector2]:
	return _route(point,destination)

func _route(point: Vector2, destination: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if not destination.is_finite():
		return result
	var start: Vector2i = ZoneManager.tile_at(point)
	var finish: Vector2i = ZoneManager.tile_at(destination)
	if not grid.is_in_boundsv(start) or not grid.is_in_boundsv(finish) or start==finish or grid.is_point_solid(finish):
		return result
	var was_solid: bool = grid.is_point_solid(start)
	if was_solid:
		grid.set_point_solid(start,false)
	var tiles: Array[Vector2i] = grid.get_id_path(start,finish)
	if was_solid:
		grid.set_point_solid(start,true)
	for tile: Vector2i in tiles:
		if tile!=start:
			result.append(ZoneManager.center(tile))
	return result
