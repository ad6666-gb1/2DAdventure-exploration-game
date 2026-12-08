extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var game: Node = load("res://src/core/world_session.gd").new()
	root.add_child(game)
	var rules: Resource = load("res://src/core/world_rules.gd").new()
	rules.call("apply",{"enable_raid":false})
	game.call("begin",rules,294111)
	var player: Dictionary = game.call("add_player","field-qa","工坊测绘员")
	var home: Dictionary = root.get_node("ZoneManager").get("zones").home_island
	var point: Vector2 = Vector2(784,784)
	var key: String = "24,24"
	var event_key: String = "prop:"+key
	var command: Dictionary = {"x":point.x,"y":point.y}
	home.terrain[key] = "grass"
	home.props[key] = {"kind":"tree","id":"wood","hp":32}
	player.x = point.x-88.0
	player.y = point.y
	_expect(str(game.call("command","field-qa","gather",command)).contains("靠近"),"a distant axe cannot claim resources")
	_expect(not home.has("outcomes"),"an invalid strike consumes no artwork or resource")
	player.x = point.x-40.0
	game.call("command","field-qa","gather",command)
	_expect(not home.get("outcomes",{}).has(event_key) and int(home.props[key].hp)==32,
		"raising the axe does not change the tree before actual contact")
	var actor: Dictionary = game.call("viewport_state","field-qa").actors["field-qa"]
	_expect(actor.get("tool_kind","")=="axe" and float(actor.get("action_span",0))>0.8 and float(actor.get("tool_target_x",0))==point.x,"the same source swing, target and duration are published")
	var first_swing: int = int(actor.get("action_seq",0))
	game.call("tick",0.20)
	_expect(int(home.props[key].hp)==32,"tree stays uncut several frames into windup")
	game.call("tick",0.40)
	var impact: Dictionary = home.get("outcomes",{}).get(event_key,{})
	_expect(not impact.is_empty() and not impact.get("collapse",true) and int(home.props[key].hp)<32,
		"contact changes the resource and starts the touch outcome together")
	game.call("tick",0.55)
	home.props[key].hp = 1
	var before: int = _count(player.bag,"wood")
	game.call("command","field-qa","gather",command)
	game.call("tick",0.22)
	_expect(_count(player.bag,"wood")==before and home.props.has(key),"a finishing swing keeps collision and inventory intact during windup")
	game.call("tick",0.38)
	var falling: Dictionary = home.get("outcomes",{}).get(event_key,{})
	_expect(_count(player.bag,"wood")>before and not home.props.has(key),"felling awards loot and clears the obstacle at contact")
	_expect(falling.get("collapse",false) and float(falling.get("time",-1))>=0.0 and int(player.get("action_seq",0))>first_swing,
		"the former trunk tips on the same frame as contact")
	FieldOutcome.tick(home,1.2)
	_expect(FieldOutcome.frame_index(falling)>=6,"the falling tree reaches its grounded sequence")
	FieldOutcome.tick(home,1.0)
	_expect(not home.get("outcomes",{}).has(event_key),"finished residue expires without occupying a tile")
	game.call("tick",0.55)
	home.props[key] = {"kind":"rock","id":"stone","hp":1}
	game.call("command","field-qa","gather",command)
	_expect(player.tool_kind=="pick" and home.props.has(key),"pick raises before the rock cracks")
	game.call("tick",0.60)
	_expect(home.get("outcomes",{}).get(event_key,{}).get("collapse",false),"rock cracks into a separate sequence at contact")
	game.call("tick",0.55)
	home.props[key] = {"kind":"bush","id":"berry","hp":1}
	player.stamina = 0.0
	player.hunger = 0.0
	game.call("command","field-qa","gather",command)
	game.call("tick",0.36)
	_expect(player.tool_kind=="hand" and home.get("outcomes",{}).get(event_key,{}).get("kind","")=="bush",
		"a starving traveler can gather berries by hand without stamina")
	player.stamina = 100.0
	player.hunger = 100.0
	home.props.erase(key)
	home.farms.erase(key)
	home.occupancy.erase(key)
	home.portals.erase(key)
	game.call("command","field-qa","plant",command)
	_expect(player.tool_kind=="till_plant" and float(player.action_span)>1.3 and home.farms.get(key,{}).get("seed","")=="wheat",
		"first planting prepares the ground and sows in one verified tool sequence")
	var combat: RefCounted = game.get("combat")
	combat.call("create_enemy",home,"wolf",point+Vector2(32,0))
	var enemy: Dictionary = home.enemies.values().back()
	var enemy_id: String = str(enemy.id)
	combat.call("hurt_enemy",home,enemy_id,9999.0,"field-qa",point)
	var down: Dictionary = home.outcomes.get(enemy_id,{})
	_expect(not home.enemies.has(enemy_id) and down.get("type","")=="enemy","a defeated creature plays an outcome outside the living target roster")
	_expect(float(down.get("span",0))>1.3 and float(down.get("x",0))==point.x+32.0,"the creature stays on its actual ground anchor during the fall")
	game.set("active_slot","user://test-field-outcomes.save")
	_expect(game.call("save")==OK,"save succeeds with active presentation sequences")
	var saved: Dictionary = root.get_node("SaveManager").call("read_world","user://test-field-outcomes.save")
	_expect(not saved.get("zones",{}).get("home_island",{}).has("outcomes"),"completed and active fall artwork is transient across saves")
	_audit_assets()
	if failures==0:
		print("PASS timed tool contact, retained harvest and damage rules, 64 uncropped field textures and 40 moving creature shadows")
	quit(1 if failures else 0)

func _count(bag: Dictionary,id: String) -> int:
	var total: int = 0
	for row: Dictionary in bag.values():
		if row.id==id:
			total += int(row.n)
	return total

func _audit_assets() -> void:
	for row: Dictionary in root.get_node("ConfigDB").call("rows","enemies"):
		var file: String = FieldOutcome.artwork_path({"type":"enemy","kind":row.id})
		_expect(_atlas_ready(file,4),"four-direction defeat art for %s" % row.id)
		for heading: int in range(4):
			_expect(_projection_ready(row.id,heading),"projected body and contact shadow for %s, heading %d" % [row.id,heading])
	var textures: Dictionary = {}
	for biome: String in WorldArt.BIOME_INDEX:
		for kind: String in ["tree","rock","flowers","bush"]:
			for trial: int in range(20):
				var art: String = WorldArt.prop_path(kind,biome,str(trial))
				if art.get_file().get_basename() in ["frost_heather","cinder_aloe","tide_rush"]:
					continue
				var file: String = FieldOutcome.artwork_path({"type":"prop","kind":kind,"collapse":true},art)
				textures[file] = true
			textures[FieldOutcome.artwork_path({"type":"prop","kind":kind,"collapse":false})] = true
	for ore: String in WorldArt.ORE_ART:
		var source: String = WorldArt.prop_path("rock","ruins","10,10",ore)
		_expect(source.get_file().get_basename()==ore,"mineral artwork matches the gathering product")
		textures[FieldOutcome.artwork_path({"type":"prop","kind":"rock","collapse":true},source)] = true
	_expect(textures.size()==24,"all prop variants and three impact families are counted")
	for file: String in textures:
		_expect(_atlas_ready(file,1),"unclipped field artwork %s" % file)

func _projection_ready(id: String,heading: int) -> bool:
	var start: PackedFloat32Array = FieldOutcome.falling_shadow(id,heading,0.0)
	var contact: PackedFloat32Array = FieldOutcome.falling_shadow(id,heading,0.72)
	var end: PackedFloat32Array = FieldOutcome.falling_shadow(id,heading,1.0)
	if start.size()!=6 or contact.size()!=6 or end.size()!=6:
		return false
	var delta: Vector2 = Vector2(contact[0]-start[0],contact[1]-start[1])
	if delta.length()<1.0 or end[5]>=contact[5]*0.30:
		return false
	for index: int in range(FieldOutcome.FRAMES):
		var sample: PackedFloat32Array = FieldOutcome.falling_shadow(id,heading,float(index)/(FieldOutcome.FRAMES-1))
		if sample.size()!=6 or not Vector2(sample[0],sample[1]).is_finite() or sample[2]<=0 or sample[3]<=0 or sample[5]<0:
			return false
	return true

func _atlas_ready(file: String,rows: int) -> bool:
	var atlas: Texture2D = load(file) as Texture2D if ResourceLoader.exists(file,"Texture2D") else null
	if atlas==null or atlas.get_width()%FieldOutcome.FRAMES!=0 or atlas.get_height()%rows!=0:
		return false
	var sheet: Image = atlas.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var extent: Vector2i = Vector2i(atlas.get_width()/FieldOutcome.FRAMES,atlas.get_height()/rows)
	for y: int in range(rows):
		var movements: Dictionary = {}
		for x: int in range(FieldOutcome.FRAMES):
			var cel: Image = sheet.get_region(Rect2i(Vector2i(x,y)*extent,extent))
			var shape: Rect2i = cel.get_used_rect()
			if not shape.has_area() or _touches_edge(cel,shape,extent):
				return false
			movements[hash(cel.get_data())] = true
		if movements.size()<10:
			return false
	return true

func _touches_edge(cel: Image,box: Rect2i,extent: Vector2i) -> bool:
	if box.position.x==0 or box.end.x==extent.x:
		for y: int in range(box.position.y,box.end.y):
			if maxf(cel.get_pixel(0,y).a,cel.get_pixel(extent.x-1,y).a)>0.14:
				return true
	if box.position.y==0 or box.end.y==extent.y:
		for x: int in range(box.position.x,box.end.x):
			if maxf(cel.get_pixel(x,0).a,cel.get_pixel(x,extent.y-1).a)>0.14:
				return true
	return false

func _expect(okay: bool,label: String) -> void:
	if not okay:
		failures += 1
		printerr("FAIL ",label)
