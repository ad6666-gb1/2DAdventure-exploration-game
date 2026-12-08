extends RefCounted

# Habitat, food, waking period, territory, appetite per active second, and meal duration.
const HABITS: Dictionary = {
	"slime":["wetland","plant","day",92,.43,2.3],
	"boar":["woodland","root","day",185,.76,2.9],
	"hare":["meadow","plant","day",120,.82,1.6],
	"wasp":["meadow","plant","day",128,.49,1.2],
	"meadow_elite":["ridge","plant","day",212,.53,2.4],
	"boss_meadow":["woodland","root","day",225,.46,4.1],
	"spore":["cavern","spore","night",99,.46,1.9],
	"mush":["woodland","spore","always",126,.39,2.1],
	"bat":["cavern","hunt","night",164,.68,1.8],
	"crawler":["wetland","spore","night",118,.62,2.0],
	"fungal_elite":["cavern","spore","always",177,.56,2.6],
	"boss_fungal":["cavern","spore","night",178,.44,4.3],
	"crab":["shore","tide","day",114,.56,1.9],
	"eel":["wetland","tide","always",147,.62,1.7],
	"shade":["shore","tide","night",161,.37,2.6],
	"coral":["shore","tide","day",86,.30,3.0],
	"ruins_elite":["ridge","root","always",183,.54,2.4],
	"boss_ruins":["shore","tide","always",229,.44,4.2],
	"sparker":["waste","ember","day",113,.46,1.6],
	"golem":["ridge","ember","always",102,.31,3.5],
	"ram":["ridge","plant","day",244,.71,2.7],
	"salamander":["waste","ember","day",125,.64,2.3],
	"volcanic_elite":["ridge","ember","always",185,.52,2.9],
	"boss_volcanic":["waste","ember","always",263,.53,4.4],
	"wolf":["woodland","hunt","night",236,.81,2.8],
	"owl":["woodland","hunt","night",211,.65,2.0],
	"mammoth":["meadow","root","day",196,.76,3.6],
	"iceworm":["waste","frost","always",151,.54,2.9],
	"winter_elite":["ridge","frost","night",179,.59,2.6],
	"boss_winter":["woodland","hunt","night",250,.47,3.9],
	"seeker":["ridge","astral","always",178,.45,2.2],
	"mote":["meadow","astral","night",109,.39,1.4],
	"oracle":["waste","astral","night",154,.58,2.8],
	"shell":["ridge","astral","always",92,.32,3.3],
	"void_elite":["waste","astral","night",219,.58,2.5],
	"boss_void":["waste","astral","always",248,.43,4.1],
	"siege":["meadow","root","night",186,.67,2.9],
	"looter":["woodland","plant","day",157,.71,2.1],
	"raider_runner":["meadow","root","night",212,.72,2.6],
	"raider_hex":["ridge","astral","night",165,.56,2.9],
}
const FOOD_STOPS: Array[Vector2i] = [
	Vector2i.ZERO,Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),
]

static func habitat(kind: String) -> String:
	return str(HABITS.get(kind,["meadow"])[0])

static func territory(kind: String) -> float:
	return float(HABITS.get(kind,HABITS.slime)[3])

static func prime(animal: Dictionary, energy: float, clock: float) -> void:
	animal.satiety = energy
	animal.food_time = clock
	animal.routine = "rest"

static func clock_tick(zone: Dictionary,delta: float) -> void:
	zone.ecology_clock = float(zone.get("ecology_clock",0.0))+delta
	if zone.ecology_clock<float(zone.get("ecology_cleanup",35.0)):
		return
	zone.ecology_cleanup = zone.ecology_clock+35.0
	var reserved: Dictionary = zone.get("food_regrowth",{})
	for key: String in reserved.keys():
		if float(reserved[key])<=zone.ecology_clock:
			reserved.erase(key)

static func interrupt(animal: Dictionary) -> void:
	if animal.has("feeding"):
		animal.erase("feeding")
		animal.erase("food_goal")
		animal.routine_due = 0.0
	if animal.has("eat_left"):
		animal.erase("eat_left")
		animal.erase("eat_duration")

static func advance(zone: Dictionary,animal: Dictionary,model: Dictionary,delta: float,night: bool,
		move: Callable,prey_caught: Callable) -> void:
	var now: float = float(zone.get("ecology_clock",0.0))
	var profile: Array = HABITS.get(str(animal.kind),HABITS.slime)
	var awake: bool = profile[2]=="always" or (profile[2]=="night")==night
	var before: float = float(animal.get("food_time",now))
	animal.food_time = now
	animal.satiety = clampf(float(animal.get("satiety",68.0))-float(profile[4])*(now-before)*(1.0 if awake else 0.40),0.0,100.0)
	var spot: Vector2 = IslandPlayer.point(animal)
	var origin: Vector2 = Vector2(float(animal.origin_x),float(animal.origin_y))
	var territory: float = float(profile[3])
	var hunter: Dictionary = zone.enemies.get(animal.get("predator",""),{})
	if not hunter.is_empty() and hunter.get("food_goal",{}).get("prey","")==animal.id and spot.distance_squared_to(IslandPlayer.point(hunter))<95.0*95.0:
		interrupt(animal)
		if hunter.get("feeding",{}).get("prey","")==animal.id:
			animal.routine = "caught"
			animal.action = "hurt"
		else:
			animal.routine = "flee"
			move.call(zone,animal,spot-IslandPlayer.point(hunter),float(model.move_speed)*0.82,delta)
			if animal.action=="walk":
				animal.action = "run"
		return
	animal.erase("predator")
	if animal.has("feeding"):
		_eat(zone,animal,delta,now,prey_caught)
		return
	var goal: Dictionary = animal.get("food_goal",{})
	if not goal.is_empty() and not str(goal.get("prey","")).is_empty():
		var prey: Dictionary = zone.enemies.get(goal.prey,{})
		if prey.is_empty() or spot.distance_squared_to(IslandPlayer.point(prey))>260.0*260.0:
			goal = {}
			animal.erase("food_goal")
		else:
			var prey_at: Vector2 = IslandPlayer.point(prey)
			goal.point = [prey_at.x,prey_at.y]
			if spot.distance_squared_to(prey_at)<64.0*64.0:
				prey.predator = animal.id
	if not awake and (animal.satiety>18.0 or goal.is_empty()):
		animal.erase("food_goal")
		animal.routine = "sleep"
		animal.action = "sleep"
		return
	if now>=float(animal.get("routine_due",0.0)):
		animal.routine_due = now+1.1+float(posmod(str(animal.id).hash(),7))*0.08
		if animal.satiety<41.0 and goal.is_empty():
			goal = _food(zone,animal,spot,str(profile[1]),now)
			if not goal.is_empty():
				animal.food_goal = goal
	if not goal.is_empty():
		var food_at: Vector2 = Vector2(float(goal.point[0]),float(goal.point[1]))
		if spot.distance_squared_to(food_at)<=13.0*13.0:
			animal.feeding = goal
			animal.eat_duration = float(profile[5])
			animal.eat_left = animal.eat_duration
			animal.routine = "eat"
			animal.action = "eat"
		else:
			var hunting: bool = not str(goal.get("prey","")).is_empty()
			animal.routine = "hunt" if hunting else "forage"
			move.call(zone,animal,food_at-spot,float(model.move_speed)*(1.10 if hunting else 0.56),delta)
			if hunting and animal.action=="walk":
				animal.action = "run"
		return
	if spot.distance_squared_to(origin)>territory*territory:
		animal.routine = "return"
		move.call(zone,animal,origin-spot,float(model.move_speed)*0.53,delta)
		return
	_patrol(zone,animal,model,spot,origin,territory,now,delta,move)

static func _eat(zone: Dictionary,animal: Dictionary,delta: float,now: float,prey_caught: Callable) -> void:
	animal.eat_left = maxf(0.0,float(animal.eat_left)-delta)
	animal.action = "eat"
	if animal.eat_left>0.0:
		return
	var meal: Dictionary = animal.feeding
	var stock: Dictionary = zone.get("food_regrowth",{})
	var key: String = str(meal.key)
	var prize: bool = float(stock.get(key,0.0))<=now
	var prey_id: String = str(meal.get("prey",""))
	if not prey_id.is_empty():
		var prey: Dictionary = zone.enemies.get(prey_id,{})
		prize = prize and not prey.is_empty() and IslandPlayer.point(prey).distance_squared_to(IslandPlayer.point(animal))<=24.0*24.0
		if prize:
			prey_caught.call(zone,prey_id)
	if prize:
		animal.satiety = minf(100.0,float(animal.satiety)+(63.0 if not prey_id.is_empty() else 49.0))
		stock[key] = now+(110.0 if not prey_id.is_empty() else 72.0)
		zone.food_regrowth = stock
	animal.erase("feeding")
	animal.erase("food_goal")
	animal.erase("eat_left")
	animal.erase("eat_duration")
	animal.routine_due = now+2.5
	animal.routine = "rest"
	animal.action = "idle"

static func _patrol(zone: Dictionary,animal: Dictionary,model: Dictionary,spot: Vector2,origin: Vector2,
		territory: float,now: float,delta: float,move: Callable) -> void:
	if now<float(animal.get("rest_until",0.0)):
		animal.routine = "rest"
		animal.action = "idle"
		return
	var route: Array = animal.get("patrol_goal",[])
	var target: Vector2 = Vector2(float(route[0]),float(route[1])) if route.size()==2 else Vector2.INF
	if not target.is_finite() or spot.distance_squared_to(target)<11.0*11.0 or now>=float(animal.get("patrol_until",0.0)):
		if target.is_finite():
			animal.erase("patrol_goal")
			animal.rest_until = now+1.4+float(posmod(str(animal.id).hash(),15))*0.23
			animal.routine = "rest"
			animal.action = "idle"
			return
		var serial: int = int(animal.get("patrol_index",0))+1
		animal.patrol_index = serial
		var bearing: float = float(posmod(str(animal.id).hash(),360))*PI/180.0+serial*2.39996
		target = origin
		for attempt: int in range(5):
			var sample: Vector2 = origin+Vector2.from_angle(bearing+float(attempt)*1.26)*territory*(0.44+float(serial%3)*0.17)
			if _open_route(zone,spot,sample):
				target = sample
				break
		animal.patrol_goal = [target.x,target.y]
		animal.patrol_until = now+12.0
	animal.routine = "patrol"
	move.call(zone,animal,target-spot,float(model.move_speed)*(0.36 if model.is_boss else 0.43),delta)

static func _food(zone: Dictionary,animal: Dictionary,spot: Vector2,diet: String,now: float) -> Dictionary:
	var stock: Dictionary = zone.get("food_regrowth",{})
	if diet=="hunt":
		var chosen: Dictionary = {}
		var gap: float = 160.0*160.0
		for prey: Dictionary in zone.enemies.values():
			if prey.id==animal.id or prey.kind not in ["hare","mote","slime","spore"]:
				continue
			var point: Vector2 = IslandPlayer.point(prey)
			var d: float = spot.distance_squared_to(point)
			if d<gap and _open_route(zone,spot,point):
				gap = d
				chosen = {"prey":prey.id,"point":[point.x,point.y],"key":"prey:"+str(prey.id)}
		if not chosen.is_empty():
			return chosen
	var at: Vector2i = ZoneManager.tile_at(spot)
	var best: Dictionary = {}
	var nearest: float = INF
	for y: int in range(-5,6):
		for x: int in range(-5,6):
			if x*x+y*y>29:
				continue
			var tile: Vector2i = at+Vector2i(x,y)
			var key: String = ZoneManager.key(tile)
			if float(stock.get(key,0.0))>now or not _edible(diet,zone.props.get(key,{}),WorldMap.surface(zone,ZoneManager.unkey(key))):
				continue
			for step: Vector2i in FOOD_STOPS:
				var point: Vector2 = ZoneManager.center(tile+step)
				var distance: float = spot.distance_squared_to(point)
				if distance>=nearest or not _open_route(zone,spot,point):
					continue
				nearest = distance
				best = {"point":[point.x,point.y],"key":key}
	return best

static func _edible(diet: String,prop: Dictionary,ground: String) -> bool:
	var kind: String = str(prop.get("kind",""))
	match diet:
		"plant": return kind in ["bush","flowers"]
		"root": return kind in ["tree","bush","flowers"]
		"spore": return kind in ["bush","flowers"] or ground=="hazard"
		"tide": return ground in ["water","sand"] or kind=="rock"
		"ember","astral": return ground=="hazard" or kind=="rock"
		"frost": return ground=="hazard" or kind in ["bush","tree"]
		_:
			# Hunters also dig for small prey at exposed banks and stones.
			return ground in ["sand","hazard"] or kind in ["rock","bush"]

static func _open_route(zone: Dictionary,start: Vector2,end: Vector2) -> bool:
	for step: int in range(1,6):
		if not WorldMap.walkable(zone,start.lerp(end,float(step)*0.20)):
			return false
	return true
