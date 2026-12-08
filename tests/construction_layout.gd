extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var builder: Script = load("res://src/systems/building/construction.gd")
	for name: String in ["placement_error","brush","relocate"]:
		if not builder.has_method(name):
			printerr("FAIL missing construction interface: ",name)
			quit(1)
			return
	var zone: Dictionary = {"id":"home_island","width":24,"height":24,"buildings":{},"terrain":{},"props":{},"farms":{},"portals":{}}
	var player: Dictionary = {"id":"owner","x":144.0,"y":144.0,
		"bag":{"wood:1":{"id":"wood","q":1,"n":20},"stone:1":{"id":"stone","q":1,"n":8}}}
	var wall: Dictionary = root.get_node("ConfigDB").call("entry","buildings","wood_wall")
	var floor_spec: Dictionary = root.get_node("ConfigDB").call("entry","buildings","wood_floor")
	var shelf: Dictionary = root.get_node("ConfigDB").call("entry","buildings","shelf")
	var board: Dictionary = root.get_node("ConfigDB").call("entry","buildings","noticeboard")
	var at: Vector2 = Vector2(176,144)
	var initial: Dictionary = player.bag.duplicate(true)
	_expect(builder.call("placement_error",zone,player,wall,at,0)=="","legal wall preview")
	_expect(player.bag==initial and zone.buildings.is_empty(),"preview is read-only")
	var friend: Dictionary = {"id":"friend","x":at.x,"y":at.y}
	_expect(builder.call("placement_error",zone,player,wall,at,0,[friend])!="","actor on cell blocks wall")
	_expect(builder.call("placement_error",zone,player,floor_spec,at,0,[friend])=="","floor can go under an actor")
	zone.terrain["5,4"] = "water"
	var blocked: String = builder.call("placement_error",zone,player,wall,at,0)
	_expect(not blocked.is_empty() and builder.call("place",zone,player,"wood_wall",at,0)==blocked,"blocked preview and command agree")
	zone.terrain.clear()
	_expect(builder.call("placement_error",zone,player,wall,Vector2(80,80),0,[],{}, "",11)!="","brush preview detects cumulative materials")
	var wall_row: Dictionary = builder.call("brush",wall,Vector2i(5,4),Vector2i(7,8),0)
	_expect(wall_row.rotation==1 and wall_row.cells==[Vector2i(5,4),Vector2i(5,5),Vector2i(5,6),Vector2i(5,7),Vector2i(5,8)],"wall brush follows its line and paints the matching side")
	var floor_row: Dictionary = builder.call("brush",floor_spec,Vector2i(5,4),Vector2i(7,6),0)
	_expect(floor_row.cells.size()==9 and floor_row.cells.back()==Vector2i(7,6),"floor brush covers a rectangle")
	var plot: Dictionary = {"shared":false,"plots":{"rental":{"owner":"other","x":208.0,"y":144.0}}}
	_expect(builder.call("placement_error",zone,player,shelf,at,0,[],plot)=="商铺设施必须建在自己的地皮","market footprint belongs to the shop owner")
	_expect(builder.call("placement_error",zone,player,board,at,0,[],{"shared":false,"plots":{}})=="",
		"private-market players can build a first noticeboard before buying land")
	_expect(builder.call("placement_error",zone,player,board,at,0,[],plot)=="此处属于另一位店主",
		"noticeboards cannot be built on a rival plot")
	_expect(builder.call("place",zone,player,"wood_floor",at,0)=="","initial floor placed")
	var bench: Dictionary = builder.call("install",zone,"workbench",at,player.id,0)
	bench.hp = 53
	bench.storage["origin"] = {"id":"wood","n":2}
	var old_key: String = bench.id
	var moved_at: Vector2 = Vector2(208,176)
	var cost_before: Dictionary = player.bag.duplicate(true)
	_expect(builder.call("relocate",zone,player,old_key,moved_at,1)=="","owned workbench relocates")
	_expect(zone.buildings.has("floor:5,4") and not zone.buildings.has(old_key),"relocation leaves underfloor intact")
	_expect(zone.buildings["6,5"].hp==53 and zone.buildings["6,5"].storage.has("origin") and player.bag==cost_before,
		"relocation preserves condition, contents and inventory")
	_expect(builder.call("at",zone,Vector2i(6,6)).id=="6,5" and builder.call("at",zone,Vector2i(5,4)).is_empty(),
		"rotated occupancy changes with the building")
	_expect(builder.call("relocate",zone,{"id":"other","x":144.0,"y":144.0},"6,5",at,0)!="",
		"relocation requires ownership")
	var pen_at: Vector2 = Vector2(176,208)
	var pen: Dictionary = builder.call("install",zone,"animal_pen",pen_at,player.id,0)
	zone.farms["5,6"] = {"seed":"egg"}
	_expect(builder.call("relocation_error",zone,player,pen.id)!="","occupied livestock pen remains under its animals")
	_test_world_command(builder)
	if failures==0:
		print("PASS construction brush, matched preview, floor coexistence and safe relocation")
	quit(1 if failures>0 else 0)

func _test_world_command(builder: Script) -> void:
	var session: Node = load("res://src/core/world_session.gd").new()
	root.add_child(session)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	session.call("begin",rules,49831)
	var player: Dictionary = session.call("add_player","mason","砌屋旅人")
	var home: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	for y: int in range(9,13):
		for x: int in range(13,18):
			var key: String = "%d,%d" % [x,y]
			home.terrain[key] = "grass"
			home.props.erase(key)
	player.x = 464.0
	player.y = 336.0
	var first: Vector2 = Vector2(496,336)
	var last: Vector2 = Vector2(528,368)
	var reply: String = session.call("command","mason","place_brush",{"id":"wood_floor","rot":0,
		"start_x":first.x,"start_y":first.y,"x":last.x,"y":last.y})
	_expect(reply.ends_with("× 4") and home.buildings.has("floor:16,11"),"live command installs all four planned floor cells")
	var bench: Dictionary = builder.call("install",home,"workbench",first,"mason",0)
	reply = session.call("command","mason","move_building",{"id":bench.id,"rot":1,"x":432.0,"y":336.0})
	_expect(reply.begins_with("已移动") and home.buildings.has("floor:15,10"),"live command moves a bench off the floor")
	reply = session.call("command","mason","demolish",{"id":bench.id,"floor_only":true,"x":first.x,"y":first.y})
	_expect(reply.begins_with("已拆除") and home.buildings.has("13,10") and not home.buildings.has("floor:15,10"),
		"live floor removal uses the selected ground layer")
	session.queue_free()

func _expect(passed: bool,label: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL ",label)
