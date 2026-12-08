extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	var world_map: Script = load("res://src/core/world_map.gd")
	var clock: Node = root.get_node("TimeManager")
	clock.call("reset",rules)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 49831
	var market: RefCounted = load("res://src/systems/market/market.gd").new(rules,random)
	var home: Dictionary = world_map.call("generate","home_island",49831,0,1)
	var models: Dictionary = {}
	var positions: Dictionary = {}
	var moves: Dictionary = {}
	var rested: Dictionary = {}
	var looked: Dictionary = {}
	var meeting: bool = false
	var chat_completed: bool = false
	var talked: Dictionary = {}
	var headings: Dictionary = {}
	var obstructed: bool = false
	for minute: int in [370,490,620,755,890,1000,1125,1220]:
		clock.set("elapsed",float(minute-360))
		for frame: int in range(560):
			market.call("tick",home,{},0.05)
			for person: Dictionary in home.visitors.values():
				if not person.get("resident",false):
					continue
				var id: String = person.id
				var at: Vector2 = Vector2(person.x,person.y)
				models[person.kind] = true
				if positions.has(id) and at.distance_to(positions[id])>0.08 and person.action in ["walk","run"]:
					moves[person.kind] = true
				positions[id] = at
				if person.action=="idle":
					rested[person.kind] = true
				if person.action=="look":
					looked[person.kind] = true
				var heading: Vector2 = Vector2(float(person.get("dx",0.0)),float(person.get("dy",0.0)))
				if heading.length_squared()>0.5:
					headings[Vector2i(signf(heading.x),signf(heading.y))] = true
				obstructed = obstructed or not world_map.call("walkable",home,at)
				if person.state=="chat":
					var peer: Dictionary = home.visitors.get(person.get("social_partner",""),{})
					if not peer.is_empty() and peer.get("social_partner","")==id and peer.state=="chat":
						var toward: Vector2 = Vector2(peer.x,peer.y)-at
						meeting = meeting or (toward.length()>=19.0 and toward.length()<=51.0 and heading.dot(toward.normalized())>0.95)
						talked[id] = talked.get(id,false) or person.action=="talk"
				elif talked.get(id,false) and person.action in ["walk","run"]:
					chat_completed = true
	_expect(models.size()==18,"daily schedule exposes all 18 NPC designs")
	_expect(moves.size()==18 and rested.size()==18 and looked.size()>=16 and headings.size()>3,"residents walk, idle and look around with different headings")
	_expect(meeting and talked.values().count(true)>=2 and chat_completed,"two residents face and talk, then continue walking")
	_expect(not obstructed,"no resident crosses solid buildings, tree trunks or water")
	clock.set("elapsed",1110.0)
	for frame: int in range(1500):
		market.call("tick",home,{},0.05)
	_expect(home.visitors.values().all(func(row: Dictionary)->bool:return not row.get("resident",false)),"visitors return home at night")
	_check_employee(world_map,clock,home,market)
	print("NPC life regression: ",models.size()," residents, ",moves.size()," moving, ",rested.size()," resting, ",looked.size()," looking, ",talked.values().count(true)," speakers, ",failures," failures")
	quit(failures)

func _check_employee(world_map: Script, clock: Node, home: Dictionary, market: RefCounted) -> void:
	var host: Dictionary = {"id":"npc-qa","x":0.0,"y":0.0}
	_expect(str(market.call("hire",host,"clerk_0",home)).contains("已雇佣"),"shop hire still succeeds")
	var employee: Dictionary = market.get("data").clerks.get(":clerk_0",{})
	if employee.is_empty():
		return
	market.call("tick",home,{},0.05)
	var start: Vector2 = Vector2(employee.x,employee.y)
	host.x = start.x+32.0
	host.y = start.y
	var greeting: String = market.call("chat_with",home,host,employee.id)
	_expect(greeting.contains("木雀") and employee.action=="talk" and float(employee.dx)>0.97,"a nearby hired NPC acknowledges and faces the player")
	host.x = start.x+220.0
	_expect(str(market.call("chat_with",home,host,employee.id)).contains("靠近"),"a distant player cannot trigger a greeting")
	clock.set("elapsed",140.0)
	var worked: bool = false
	var traveled: bool = false
	var blocked: bool = false
	var duplicate: bool = false
	for frame: int in range(980):
		market.call("tick",home,{},0.05)
		var point: Vector2 = Vector2(employee.x,employee.y)
		worked = worked or employee.action=="work"
		traveled = traveled or (point.distance_to(start)>14.0 and employee.action=="walk")
		blocked = blocked or not world_map.call("walkable",home,point)
		duplicate = duplicate or home.visitors.has("resident:clerk_0")
	_expect(worked and traveled and not blocked and not duplicate,"hired workers travel and work safely with a single field presence")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",message)
