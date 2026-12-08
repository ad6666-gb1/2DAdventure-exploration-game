extends RefCounted

const CITY: Dictionary = {
	"merchant":"guild","smith":"smithy","farmer":"farmhouse","guard":"watch",
	"chef":"kitchen","herbalist":"herbs","clerk_0":"warehouse","clerk_2":"tearoom",
}
const WORKSHOPS: Dictionary = {
	"workbench":"workshop","carpenter":"workshop","furnace":"smithy","kiln":"smithy",
	"smelter":"smithy","anvil":"smithy","forge":"smithy","cooking_pot":"kitchen",
	"oven":"kitchen","smoker":"kitchen","alchemy_table":"herbs","distillery":"herbs",
	"arrow_tower":"watch","longbow_tower":"watch","arcane_tower":"watch",
	"frost_tower":"watch","star_tower":"watch",
}
const LAYOUTS: Dictionary = {
	"guild":{"size":Vector2i(21,16),"stone":true,"fittings":[["counter",5,6],["noticeboard",14,5],["desk",10,3],
		["books",15,3],["bench",6,11],["banner",4,3],["banner",16,3],["runner",10,10],["torch",3,7],["torch",17,7]],
		"people":[["reception","clerk_1","商会接待员",5,8],["chair","merchant","潮汐商会会长",10,5]]},
	"smithy":{"size":Vector2i(18,14),"stone":true,"fittings":[["anvil",5,5],["furnace",9,4],["rack",13,4],
		["workbench",12,8],["shelf",4,9],["torch",14,6]],"people":[]},
	"farmhouse":{"size":Vector2i(17,14),"fittings":[["garden_plot",4,5],["stock_chest",11,3],["bed",12,5],
		["shelf",10,8],["bench",6,10],["fern",12,10]],"people":[]},
	"watch":{"size":Vector2i(17,14),"stone":true,"fittings":[["banner",5,3],["map",11,3],["bench",5,5],
		["rack",11,6],["bed",12,8],["torch",3,8],["shelf",6,8]],"people":[]},
	"kitchen":{"size":Vector2i(18,14),"stone":true,"fittings":[["oven",4,4],["cooking_pot",9,4],
		["shelf",13,6],["desk",6,8],["bench",8,10],["vase",3,9]],"people":[]},
	"herbs":{"size":Vector2i(18,15),"fittings":[["alchemy_table",5,4],["distillery",10,4],["shelf",13,6],
		["books",4,8],["fern",3,6],["fern",13,9],["desk",6,10]],"people":[]},
	"warehouse":{"size":Vector2i(19,15),"fittings":[["stock_chest",5,4],["rack",7,4],["rack",11,4],
		["shelf",13,7],["pack_chest",5,8],["counter",10,10]],"people":[]},
	"tearoom":{"size":Vector2i(17,14),"fittings":[["teaset",6,7],["desk",6,7],["chair",5,9],["chair",8,8],
		["shelf",11,4],["paper_lamp",13,7],["bench",10,9],["carpet",8,8]],"people":[]},
	"workshop":{"size":Vector2i(17,14),"fittings":[["workbench",5,4],["rack",11,4],["stock_chest",10,8],
		["bench",5,8],["torch",13,8]],"people":[]},
}

static func entry_kind(row: Dictionary) -> String:
	var id: String = str(row.get("kind",""))
	var spec: Dictionary = ConfigDB.entry("buildings",id)
	if spec.get("kind","")=="door":
		return "cabin"
	return str(WORKSHOPS.get(id,""))

static func entry(home: Dictionary,id: String) -> Dictionary:
	var city: Dictionary = home.get("town_houses",{}).get(id,{})
	if not city.is_empty():
		var door: Vector2 = IslandPlayer.point(city)+Vector2(0,20)
		return {"site":id,"resident":id,"title":city.name,"theme":CITY[str(city.kind)],"door":door,"owner":"","origin":city}
	var structure: Dictionary = home.buildings.get(id,{})
	if structure.is_empty():
		return {}
	var theme: String = entry_kind(structure)
	if theme.is_empty():
		return {}
	var name: String = str(ConfigDB.entry("buildings",str(structure.kind)).name)
	return {"site":id,"resident":"","title":"家园内室" if theme=="cabin" else name+"内室",
		"theme":theme,"door":IslandPlayer.point(structure),"owner":structure.owner,"origin":structure}

static func room_key(site: Dictionary) -> String:
	return str(site.origin.get("room_key","interior:"+str(site.site).sha256_text().left(16)))

static func layout(home: Dictionary,site: Dictionary) -> Dictionary:
	var theme: String = site.theme
	var custom: Dictionary = {}
	if theme=="cabin":
		custom = _room_shape(home,ZoneManager.tile_at(site.door))
		if custom.is_empty():
			return {}
	var authored: Dictionary = LAYOUTS.get(theme,{})
	var size: Vector2i = Vector2i(custom.size) if not custom.is_empty() else Vector2i(authored.size)
	var center := Vector2i(size.x/2,size.y/2)
	var exit_tile := Vector2i(size.x/2,size.y-4)
	if not custom.is_empty():
		exit_tile = custom.start
	var spawn_tile: Vector2i = exit_tile+Vector2i.UP if custom.is_empty() else exit_tile
	var start: Vector2 = ZoneManager.center(exit_tile)
	var key: String = room_key(site)
	var room: Dictionary = {"id":key,"biome":"home_island","width":size.x,"height":size.y,"spawn":[spawn_tile.x,spawn_tile.y],
		"terrain":{},"props":{},"buildings":{},"occupancy":{},"farms":{},"portals":{},"enemies":{},
		"projectiles":{},"drops":{},"visitors":{},"settlers":{},"palette":WorldMap.HOME_PALETTE,"cycle":0,
		"generated_day":TimeManager.day,"interior":{"site":site.site,"resident":site.resident,"theme":theme,"title":site.title,
			"owner":site.owner,"exit":[start.x,start.y],"return":[site.door.x,site.door.y]}}
	var open_cells: Dictionary = custom.get("cells",{})
	var floor: String = "stone_paving" if authored.get("stone",false) else "boards"
	for y: int in range(size.y):
		for x: int in range(size.x):
			var cell := Vector2i(x,y)
			var inside: bool = open_cells.has(cell) if not custom.is_empty() else x>=3 and x<size.x-3 and y>=3 and y<size.y-3
			room.terrain[ZoneManager.key(cell)] = floor if inside else "water"
	if not custom.is_empty():
		_room_walls(room,open_cells,exit_tile,"wood_wall")
	else:
		var wall: String = "stone_wall" if authored.get("stone",false) else "wood_wall"
		for x: int in range(2,size.x-2):
			_fixture(room,wall,Vector2i(x,2))
		for y: int in range(3,size.y-3):
			_fixture(room,wall,Vector2i(2,y),1)
			_fixture(room,wall,Vector2i(size.x-3,y),1)
		for fitting: Array in authored.fittings:
			_fixture(room,str(fitting[0]),Vector2i(int(fitting[1]),int(fitting[2])))
		for member: Array in authored.people:
			var id: String = "interior:"+str(member[0])
			var at: Vector2 = ZoneManager.center(Vector2i(int(member[3]),int(member[4])))
			room.settlers[id] = {"id":id,"name":member[2],"kind":member[1],"x":at.x,"y":at.y,"dx":0.0,"dy":1.0,
				"action":"idle","facing":1,"role":"guild_staff","service":member[0]}
		if not site.resident.is_empty():
			var shelf: Dictionary = {}
			for part: Dictionary in room.buildings.values():
				if part.kind=="shelf":
					shelf = part
					break
			if shelf.is_empty():
				var tabletile := Vector2i(size.x-5,8)
				_fixture(room,"shelf",tabletile)
				shelf = Construction.at(room,tabletile)
			if not shelf.is_empty():
				shelf.npc_shop = site.resident
		if site.resident.is_empty():
			var original: String = str(site.origin.kind)
			if ConfigDB.entry("buildings",original).get("kind","")=="station" and not room.buildings.values().any(func(row: Dictionary)->bool: return row.kind==original):
				_fixture(room,original,Vector2i(center.x+3,5))
	return room

static func _fixture(room: Dictionary,id: String,tile: Vector2i,rotation: int=0) -> void:
	var spec: Dictionary = ConfigDB.entry("buildings",id)
	var solid: bool = not spec.free_place and spec.kind!="floor"
	if solid:
		for footprint: Vector2i in Construction.footprint(spec,tile,rotation):
			if not Construction.at(room,footprint).is_empty():
				return
	var at: Vector2 = ZoneManager.center(tile)
	if id=="teaset":
		at += Vector2(6,0)
	if id=="desk" and room.interior.theme=="tearoom":
		at += Vector2(-7,0)
	var part: Dictionary = Construction.install(room,id,at,"",rotation)
	part.civic = true
	if id.begins_with("torch"):
		part.lit = true

static func _room_walls(room: Dictionary,cells: Dictionary,exit: Vector2i,wall: String) -> void:
	for cell: Vector2i in cells:
		var north: Vector2i = cell+Vector2i.UP
		var west: Vector2i = cell+Vector2i.LEFT
		var east: Vector2i = cell+Vector2i.RIGHT
		if not cells.has(north):
			_fixture(room,wall,north)
		if not cells.has(west):
			_fixture(room,wall,west,1)
		if not cells.has(east):
			_fixture(room,wall,east,1)
	room.interior.exit = [ZoneManager.center(exit).x,ZoneManager.center(exit).y]

static func _room_shape(home: Dictionary,door: Vector2i) -> Dictionary:
	var best: Dictionary = {}
	var entrance: Vector2i
	for direction: Vector2i in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
		var start: Vector2i = door+direction
		if _barrier(home,start):
			continue
		var shape: Dictionary = _enclosure(home,start)
		if not shape.is_empty() and (best.is_empty() or shape.size()<best.size()):
			best = shape
			entrance = start
	if best.is_empty():
		return {}
	var lo: Vector2i = entrance
	var hi: Vector2i = entrance
	for cell: Vector2i in best:
		lo = lo.min(cell)
		hi = hi.max(cell)
	var origin: Vector2i = lo-Vector2i(3,3)
	var cells: Dictionary = {}
	for cell: Vector2i in best:
		cells[cell-origin] = true
	return {"size":hi-lo+Vector2i(7,7),"start":entrance-origin,"cells":cells}

static func _enclosure(home: Dictionary,start: Vector2i) -> Dictionary:
	var known: Dictionary = {start:true}
	var queue: Array[Vector2i] = [start]
	var index: int = 0
	while index<queue.size():
		var at: Vector2i = queue[index]
		index += 1
		if not Construction.bounds(home,at) or WorldMap.surface(home,at)=="water" or queue.size()>256:
			return {}
		for direction: Vector2i in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
			var cell: Vector2i = at+direction
			if not known.has(cell) and not _barrier(home,cell):
				known[cell] = true
				queue.append(cell)
	return known if known.size()>=4 else {}

static func _barrier(home: Dictionary,cell: Vector2i) -> bool:
	var structure: Dictionary = Construction.at(home,cell)
	var spec: Dictionary = ConfigDB.entry("buildings",str(structure.get("kind","")))
	return spec.get("kind","") in ["wall","door","window"]
