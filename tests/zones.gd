extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	if not ResourceLoader.exists("res://src/core/world_map.gd"):
		printerr("FAIL: world generation missing")
		quit(1)
		return
	var maps: Script = load("res://src/core/world_map.gd")
	var signatures: Dictionary = {}
	var db: Node = root.get_node("ConfigDB")
	if not _frontier_maps(maps,db):
		quit(1)
		return
	if not _sailing_maps(maps,db):
		quit(1)
		return
	for biome: Dictionary in db.call("rows","biomes"):
		var first: Dictionary = maps.call("generate",biome.id,251,0,1)
		var same: Dictionary = maps.call("generate",biome.id,251,0,1)
		var reset: Dictionary = maps.call("generate",biome.id,251,1,4)
		if first == reset or first != same or first.props == reset.props or first.portals.size()!=1:
			printerr("FAIL deterministic seed/reset/return portal: ",biome.id)
			quit(1)
			return
		for layout: Array in [[251,0],[251,1],[49831,0],[163,3],[199,7],[55611,4]]:
			var zone: Dictionary = first if layout==[251,0] else (reset if layout==[251,1] else maps.call("generate",biome.id,layout[0],layout[1],5))
			if not _route(maps,zone):
				printerr("FAIL route, arena or landmark access: ",biome.id," ",layout)
				quit(1)
				return
		signatures[first.id] = first.palette
	if signatures.size()!=6:
		printerr("FAIL 6 distinct zone ids")
		quit(1)
		return
	print("PASS 36 zone layouts across six biomes, safe routes to arenas, landmarks and gathering sites")
	quit()

func _frontier_maps(maps: Script, db: Node) -> bool:
	var methods: Array[Dictionary] = maps.get_script_method_list()
	var generator: Array[Dictionary] = methods.filter(func(method: Dictionary) -> bool: return method.name=="generate")
	if generator.is_empty() or generator[0].args.size()<6:
		printerr("FAIL world generation must support an opt-in frontier layout")
		return false
	var manager: Node = root.get_node("ZoneManager")
	for seed: int in [7,49831,55611]:
		var home: Dictionary = maps.call("generate","home_island",seed,0,1,true)
		var spawn: Vector2i = manager.call("tile_at",maps.call("spawn_point",home))
		var legacy: Dictionary = maps.call("generate","home_island",seed,0,1)
		if not home.get("frontier",false) or int(home.width)*int(home.height)<int(legacy.width)*int(legacy.height)*3 or home.portals.size()!=6:
			printerr("FAIL frontier home size, flag or expedition gates")
			return false
		if not home.buildings.is_empty() or not home.occupancy.is_empty() or not home.farms.is_empty() or not home.visitors.is_empty():
			printerr("FAIL frontier home contains prebuilt facilities, soil or people")
			return false
		var nearby: Dictionary = {}
		for key: String in home.props:
			var tile: Vector2i = manager.call("unkey",key)
			if absi(tile.x-spawn.x)<=5 and absi(tile.y-spawn.y)<=5:
				printerr("FAIL resource blocks the starting building ground")
				return false
			if tile.distance_to(spawn)<=12.0:
				var id: String = home.props[key].id
				nearby[id] = int(nearby.get(id,0))+1
		for resource: String in ["wood","stone","berry","fiber"]:
			if int(nearby.get(resource,0))<3:
				printerr("FAIL starter resource unavailable near frontier camp: ", resource)
				return false
		var entry := Vector2i(int(home.visitor_entry[0]),int(home.visitor_entry[1]))
		var connected: Dictionary = _reachable(maps,home,spawn,false)
		if entry.distance_to(spawn)<6.0 or entry.distance_to(spawn)>8.0 or not connected.has(entry):
			printerr("FAIL frontier visitor entrance is blocked or overlaps the camp")
			return false
		for gate: String in home.portals:
			if not connected.has(manager.call("unkey",gate)):
				printerr("FAIL expedition gate is cut off from the starting camp: ",gate)
				return false
	for biome: Dictionary in db.call("rows","biomes"):
		for layout: Array in [[7,0],[49831,1],[55611,4]]:
			var zone: Dictionary = maps.call("generate",biome.id,layout[0],layout[1],1,true)
			if not zone.get("frontier",false) or int(zone.width)*int(zone.height)<int(biome.width)*int(biome.height)*3 or not _route(maps,zone):
				printerr("FAIL expanded route, arena or return gate: ",biome.id," ",layout)
				return false
	print("PASS empty expanded frontier homes and 18 enlarged expedition routes with connected landmarks")
	return true

func _sailing_maps(maps: Script,db: Node) -> bool:
	var ids: Array = ["home_island"]
	for biome: Dictionary in db.call("rows","biomes"):
		ids.append(biome.id)
	var json_bytes: int = 0
	var largest_packet: int = 0
	for index: int in range(ids.size()):
		var id: String = ids[index]
		var legacy: Dictionary = maps.call("generate",id,49831,index,4,true)
		var voyage: Dictionary = maps.call("generate",id,49831,index,4,true,true)
		var area: int = int(voyage.width)*int(voyage.height)
		var harbor: Vector2i = maps.call("harbor_tile",voyage)
		var berth: Vector2i = Vector2i(int(voyage.anchorage[0]),int(voyage.anchorage[1]))
		if area<int(legacy.width)*int(legacy.height)*10 or not voyage.voyage or not voyage.portals.is_empty():
			printerr("FAIL sailing zone area or harbor layout: ",id)
			return false
		if voyage.terrain.get(_key(harbor))!="boards" or voyage.terrain.get(_key(berth))!="water" or not voyage.dock_tiles.has(_key(harbor)):
			printerr("FAIL coast dock is out of the water or unreachable: ",id," ",harbor," ",berth)
			return false
		var connected: Dictionary = _reachable(maps,voyage,harbor,true)
		var landmark: Vector2i = IslandLandmark.tile(voyage)
		var target: Vector2i = Vector2i(int(voyage.visitor_entry[0]),int(voyage.visitor_entry[1])) if id=="home_island" else maps.call("boss_tile",voyage)
		if not connected.has(target) or not connected.has(landmark+Vector2i.DOWN):
			printerr("FAIL sailing routes cannot reach landmarks, camp or arena: ",id," ",target," ",landmark," ",connected.size())
			return false
		if not _charted_tiles(maps,voyage,[harbor,berth,target,landmark]):
			printerr("FAIL sailing chart or render raster surface mismatch: ",id)
			return false
		var habitats: Dictionary = {}
		var manager: Node = root.get_node("ZoneManager")
		for key: String in voyage.props:
			var tile: Vector2i = manager.call("unkey",key)
			if voyage.terrain.get(key)=="water":
				printerr("FAIL natural resource placed in water: ",id," ",tile)
				return false
			var habitat: String = maps.call("habitat",voyage,tile)
			habitats[habitat] = int(habitats.get(habitat,0))+1
		if habitats.size()<4:
			printerr("FAIL sailing habitats lack region diversity: ",id," ",habitats)
			return false
		json_bytes += JSON.stringify(voyage).to_utf8_buffer().size()
		largest_packet = maxi(largest_packet,var_to_bytes(voyage).size())
		for expanded: bool in [false,true]:
			var previous: Dictionary = legacy if expanded else maps.call("generate",id,49831,index,4)
			var protected: Array[Dictionary] = [previous.props.duplicate(),previous.farms.duplicate(),previous.buildings.duplicate()]
			maps.call("register_legacy_harbor",previous)
			var dock: Vector2i = maps.call("harbor_tile",previous)
			if dock.x<0 or not previous.portals.is_empty() or previous.props!=protected[0] or previous.farms!=protected[1] or previous.buildings!=protected[2] or not maps.call("walkable",previous,manager.call("center",dock)):
				printerr("FAIL legacy harbor migration blocked or otherwise overwrote settlement: ",id," frontier=",expanded," ",dock)
				return false
	if json_bytes>=32*1024*1024 or largest_packet>=16*1024*1024:
		printerr("FAIL sailing map serialization exceeds world save / network decode limits")
		return false
	print("PASS seven 12.25× sailing maps, coastal routes, habitat groups, chart matching and legacy docks. JSON: ",json_bytes," bytes; largest zone packet: ",largest_packet," bytes")
	return true

func _charted_tiles(maps: Script,zone: Dictionary,tiles: Array[Vector2i]) -> bool:
	var width: int = zone.width
	var height: int = zone.height
	var stride: int = (width+1)*4
	var raster: PackedByteArray = Marshalls.base64_to_raw(zone.voyage_surface).decompress(stride*(height+1),FileAccess.COMPRESSION_DEFLATE)
	var chart: PackedByteArray = Marshalls.base64_to_raw(zone.voyage_chart).decompress(width*height*4,FileAccess.COMPRESSION_DEFLATE)
	var codes: Dictionary = maps.get_script_constant_map().SURFACE_CODE
	for tile: Vector2i in tiles:
		var index: int = tile.y*stride+tile.x*4
		var surface: String = zone.terrain.get(_key(tile),"grass")
		var code: int = codes[surface]
		if raster[index+3]!=code or raster[index+6]!=code or raster[index+stride+1]!=code or raster[index+stride+4]!=code:
			return false
		if chart[(tile.y*width+tile.x)*4+3]!=(0 if surface=="water" else 255):
			return false
	return true

func _key(tile: Vector2i) -> String:
	return root.get_node("ZoneManager").call("key",tile)

func _route(maps: Script,zone: Dictionary) -> bool:
	var manager: Node = root.get_node("ZoneManager")
	var start: Vector2i = manager.call("unkey",zone.portals.keys()[0])
	var landmark: Vector2i = IslandLandmark.tile(zone)
	var arena := Vector2i(int(zone.width/2.0),5)
	var network: Dictionary = _reachable(maps,zone,start,true)
	var base: Vector2 = manager.call("center",landmark)
	var passes_center: bool = maps.call("walkable",zone,base)
	if landmark.x<0 or not network.has(arena) or not network.has(landmark+Vector2i.DOWN) \
		or passes_center!=(zone.biome=="ruins") or maps.call("walkable",zone,base+Vector2(20,0)):
		return false
	var finds: Dictionary = {}
	for key: String in zone.props:
		var spot: Vector2i = manager.call("unkey",key)
		if spot.distance_squared_to(landmark)>400:
			continue
		for step: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			if network.has(spot+step):
				finds[zone.props[key].id] = true
	var expected: Array = maps.get_script_constant_map().FINDS[zone.biome]
	return expected.all(func(find: Array) -> bool: return finds.has(find[1]))

func _reachable(maps: Script, zone: Dictionary, start: Vector2i, road_only: bool) -> Dictionary:
	var manager: Node = root.get_node("ZoneManager")
	var visited: Dictionary = {start:true}
	var queue: Array[Vector2i] = [start]
	var index: int = 0
	while index<queue.size():
		var tile: Vector2i = queue[index]
		index += 1
		for step: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var next: Vector2i = tile+step
			if visited.has(next):
				continue
			if road_only and zone.terrain.get(manager.call("key",next),"grass") not in ["path","boards","stone_paving"]:
				continue
			if not maps.call("walkable",zone,manager.call("center",next)):
				continue
			visited[next] = true
			queue.append(next)
	return visited
