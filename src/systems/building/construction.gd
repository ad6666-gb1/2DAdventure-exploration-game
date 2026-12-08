class_name Construction
extends RefCounted

const REACH: float = 174.0
const BRUSH_SPAN: int = 7
const PLOT_HALF_SIZE: Vector2 = Vector2(79,63)

static func footprint(spec: Dictionary, tile: Vector2i, rotation: int) -> Array[Vector2i]:
	var dimensions: Vector2i = Vector2i(int(spec.grid_size[0]), int(spec.grid_size[1]))
	if posmod(rotation, 2) == 1:
		dimensions = Vector2i(dimensions.y, dimensions.x)
	var result: Array[Vector2i] = []
	for y: int in range(dimensions.y):
		for x: int in range(dimensions.x):
			result.append(tile + Vector2i(x, y))
	return result

static func bounds(zone: Dictionary, tile: Vector2i) -> bool:
	return tile.x > 1 and tile.y > 1 and tile.x < int(zone.width)-2 and tile.y < int(zone.height)-2

static func at(zone: Dictionary, tile: Vector2i, include_floor: bool = false) -> Dictionary:
	var key: String = ZoneManager.key(tile)
	var occupancy: Dictionary = zone.get("occupancy", {})
	if occupancy.has(key):
		return zone.buildings.get(occupancy[key], {})
	if include_floor:
		return zone.buildings.get("floor:" + key, {})
	return {}

static func reindex(zone: Dictionary) -> void:
	var occupancy: Dictionary = {}
	for building: Dictionary in zone.buildings.values():
		var spec: Dictionary = ConfigDB.entry("buildings", building.kind)
		if spec.is_empty() or spec.get("kind", "") == "floor" or spec.free_place:
			continue
		for tile: Vector2i in footprint(spec, ZoneManager.tile_at(IslandPlayer.point(building)), int(building.rot)):
			occupancy[ZoneManager.key(tile)] = building.id
	zone.occupancy = occupancy

static func install(zone: Dictionary, id: String, point: Vector2, owner: String, rotation: int) -> Dictionary:
	var spec: Dictionary = ConfigDB.entry("buildings", id)
	var tile: Vector2i = ZoneManager.tile_at(point)
	var placed: Vector2 = placement_anchor(spec,point)
	var key: String = _position_key(spec,placed)
	var building: Dictionary = {"id": key, "kind": id, "owner": owner, "rot": posmod(rotation,4),
		"x": placed.x, "y": placed.y, "hp": spec.max_hp, "open": false,
		"goods": {}, "prices": {}, "storage": {}, "cooldown": 0.0,
	}
	zone.buildings[key] = building
	if not zone.has("occupancy"):
		zone.occupancy = {}
	if not spec.free_place and spec.get("kind", "") != "floor":
		for cell: Vector2i in footprint(spec, tile, rotation):
			zone.occupancy[ZoneManager.key(cell)] = key
	return building

static func placement_anchor(spec: Dictionary, point: Vector2) -> Vector2:
	return point if spec.get("free_place",false) else ZoneManager.center(ZoneManager.tile_at(point))

static func _position_key(spec: Dictionary, point: Vector2) -> String:
	if spec.get("free_place",false):
		return "decor:%d,%d" % [roundi(point.x),roundi(point.y)]
	var cell: String = ZoneManager.key(ZoneManager.tile_at(point))
	return ("floor:"+cell) if spec.get("kind","")=="floor" else cell

static func brushable(spec: Dictionary) -> bool:
	return not spec.get("free_place",false) and str(spec.get("kind","")) in ["wall","floor"]

static func brush(spec: Dictionary, start: Vector2i, finish: Vector2i, rotation: int) -> Dictionary:
	var offset: Vector2i = (finish-start).clamp(Vector2i.ONE*(1-BRUSH_SPAN),Vector2i.ONE*(BRUSH_SPAN-1))
	if spec.get("kind","")=="wall" and offset!=Vector2i.ZERO:
		var vertical: bool = absi(offset.y)>absi(offset.x)
		offset = Vector2i(0,offset.y) if vertical else Vector2i(offset.x,0)
		rotation = posmod(rotation,4)-posmod(rotation,2)+int(vertical)
	var cells: Array[Vector2i] = []
	for y: int in range(absi(offset.y)+1):
		for x: int in range(absi(offset.x)+1):
			cells.append(start+Vector2i(x*signi(offset.x),y*signi(offset.y)))
	return {"cells":cells,"rotation":rotation}

static func plot_at(plots: Dictionary,point: Vector2) -> String:
	for id: String in plots:
		var origin: Vector2 = IslandPlayer.point(plots[id])
		if Rect2(origin-PLOT_HALF_SIZE,PLOT_HALF_SIZE*2.0).has_point(point):
			return id
	return ""

static func placement_error(zone: Dictionary, player: Dictionary, spec: Dictionary, point: Vector2, rotation: int,
		actors: Array=[],market: Dictionary={},moving_id: String="",copies: int=1) -> String:
	if zone.get("id",ZoneManager.HOME)!=ZoneManager.HOME:
		return "请在家园岛建造"
	if spec.is_empty() or not point.is_finite() or point.distance_to(IslandPlayer.point(player))>REACH+32.0:
		return "请靠近有效建造位置"
	if float(player.get("downed",0.0))>0.0 or bool(player.get("sleeping",false)):
		return "当前无法行动"
	var anchor: Vector2 = placement_anchor(spec,point)
	if anchor.distance_to(IslandPlayer.point(player))>REACH:
		return "请靠近有效建造位置"
	if not moving_id.is_empty():
		var source_error: String = relocation_error(zone,player,moving_id)
		if not source_error.is_empty():
			return source_error
	var tile: Vector2i = ZoneManager.tile_at(point)
	var floor_layer: bool = spec.get("kind","")=="floor"
	var solid: bool = not spec.free_place and not floor_layer
	var exclusive: bool = not market.get("shared",true)
	var plots: Dictionary = market.get("plots",{})
	for cell: Vector2i in footprint(spec, tile, rotation):
		var key: String = ZoneManager.key(cell)
		if not bounds(zone, cell) or zone.get("terrain", {}).get(key, "") == "water":
			return "这里无法建造"
		if zone.get("dock_tiles",{}).has(key):
			return "请留出公共码头的通道"
		if exclusive:
			var plot: String = plot_at(plots,anchor if spec.free_place else ZoneManager.center(cell))
			if spec.get("category","")=="market" and spec.kind!="board" and (plot.is_empty() or plots[plot].owner!=player.id):
				return "商铺设施必须建在自己的地皮"
			if not plot.is_empty() and plots[plot].owner!=player.id:
				return "此处属于另一位店主"
		if zone.get("props", {}).has(key) or zone.get("portals", {}).has(key) or IslandLandmark.reserves(zone,cell):
			return "先清理地块上的障碍"
		if floor_layer:
			if zone.buildings.has("floor:"+key) and "floor:"+key!=moving_id:
				return "这里已经铺了地板"
		else:
			var occupant: String = str(at(zone,cell).get("id",""))
			if not occupant.is_empty() and occupant!=moving_id:
				return "地块已占用"
			var farm: Dictionary = zone.get("farms",{}).get(key,{})
			if not farm.is_empty() and not _fits_farm(spec,farm):
				return "地块已占用"
		if solid:
			if cell==ZoneManager.tile_at(IslandPlayer.point(player)):
				return "请让开施工范围"
			for actor: Dictionary in actors:
				if cell==ZoneManager.tile_at(IslandPlayer.point(actor)):
					return "请让开施工范围"
	if spec.free_place:
		for building: Dictionary in zone.buildings.values():
			if building.id!=moving_id and IslandPlayer.point(building).distance_squared_to(anchor)<196.0 and ConfigDB.entry("buildings", building.kind).get("free_place", false):
				return "装饰之间需要留空"
	if moving_id.is_empty():
		var demand: Dictionary = {}
		for entry: Dictionary in spec.build_cost:
			demand[entry.item_id] = int(demand.get(entry.item_id,0))+int(entry.count)
		for id: String in demand:
			if int(demand[id])<1 or Inventory.count(player.get("bag",{}),id)<int(demand[id])*copies:
				return "建造材料不足"
	return ""

static func _fits_farm(spec: Dictionary,farm: Dictionary) -> bool:
	if spec.kind!="facility":
		return false
	var crop: Dictionary = ConfigDB.entry("crops",str(farm.get("seed","")))
	if crop.is_empty():
		return true
	return crop.facility==spec.facility if crop.husbandry else spec.facility=="garden"

static func place(zone: Dictionary, player: Dictionary, id: String, point: Vector2, rotation: int, actors: Array=[],market: Dictionary={}) -> String:
	var spec: Dictionary = ConfigDB.entry("buildings",id)
	var error: String = placement_error(zone,player,spec,point,rotation,actors,market)
	if not error.is_empty():
		return error
	if Inventory.consume(player.bag, spec.build_cost) < 0.0:
		return "建造材料不足"
	install(zone, id, point, str(player.id), rotation)
	return ""

static func relocation_error(zone: Dictionary, player: Dictionary, id: String) -> String:
	var building: Dictionary = zone.buildings.get(id,{})
	if building.is_empty() or building.owner!=player.id:
		return "只能移动自己建造的设施"
	if IslandPlayer.point(building).distance_to(IslandPlayer.point(player))>REACH:
		return "请靠近要移动的设施"
	if building.has("job") or not str(building.get("seated_by","")).is_empty():
		return "设施正在使用，请稍后再移动"
	var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
	if spec.get("kind","")=="facility":
		for cell: Vector2i in footprint(spec,ZoneManager.tile_at(IslandPlayer.point(building)),int(building.rot)):
			var farm: Dictionary = zone.get("farms",{}).get(ZoneManager.key(cell),{})
			if not str(farm.get("seed","")).is_empty():
				return "请先收获或清理设施内的作物和家畜"
	return ""

static func relocate(zone: Dictionary, player: Dictionary, id: String, point: Vector2, rotation: int, actors: Array=[],market: Dictionary={}) -> String:
	var building: Dictionary = zone.buildings.get(id,{})
	var spec: Dictionary = ConfigDB.entry("buildings",str(building.get("kind","")))
	var error: String = placement_error(zone,player,spec,point,rotation,actors,market,id)
	if not error.is_empty():
		return error
	var anchor: Vector2 = placement_anchor(spec,point)
	var next_id: String = _position_key(spec,anchor)
	var solid: bool = not spec.free_place and spec.kind!="floor"
	if solid:
		for cell: Vector2i in footprint(spec,ZoneManager.tile_at(IslandPlayer.point(building)),int(building.rot)):
			var key: String = ZoneManager.key(cell)
			if zone.occupancy.get(key,"")==id:
				zone.occupancy.erase(key)
	zone.buildings.erase(id)
	building.id = next_id
	building.x = anchor.x
	building.y = anchor.y
	building.rot = posmod(rotation,4)
	zone.buildings[next_id] = building
	if solid:
		for cell: Vector2i in footprint(spec,ZoneManager.tile_at(anchor),rotation):
			zone.occupancy[ZoneManager.key(cell)] = next_id
	return ""

static func room_bonus(zone: Dictionary, start: Vector2i) -> float:
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var minimum: Vector2i = start
	var maximum: Vector2i = start
	var i: int = 0
	while i < queue.size():
		var tile: Vector2i = queue[i]
		i += 1
		if not bounds(zone, tile) or i > 400:
			return 0.0
		minimum = Vector2i(mini(minimum.x,tile.x), mini(minimum.y,tile.y))
		maximum = Vector2i(maxi(maximum.x,tile.x), maxi(maximum.y,tile.y))
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = tile + offset
			if visited.has(next):
				continue
			var wall: Dictionary = at(zone, next)
			if not wall.is_empty():
				var spec: Dictionary = ConfigDB.entry("buildings", wall.kind)
				if spec.is_wall or spec.is_door:
					continue
			visited[next] = true
			queue.append(next)
	var extent: Vector2i = maximum - minimum + Vector2i.ONE
	if extent.x < 4 or extent.y < 4 or extent.x > 20 or extent.y > 20 or i < 16:
		return 0.0
	var score: int = 0
	for building: Dictionary in zone.buildings.values():
		if visited.has(ZoneManager.tile_at(IslandPlayer.point(building))):
			score += int(ConfigDB.entry("buildings", building.kind).decor_score)
	return clampf(0.05 + score * 0.007, 0.05, 0.25)
