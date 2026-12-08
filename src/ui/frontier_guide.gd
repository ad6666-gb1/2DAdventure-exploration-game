class_name FrontierGuide
extends RefCounted

const COMPLETE: int = 5
const LESSONS: Array[Array] = [
	["踏上灰帆岛","按 WASD 或方向键走出营地。饿了在营地两侧找野浆果，按 E 采集，再按 I 找到食物。"],
	["收集第一批建材","跟着金色路标。指向树或石头按 E，等工具落下再继续，收集 4 木材和 1 石料。"],
	["搭起第一座松木货架","按 B，在商贸分类选松木货架。朝空地放置，R 旋转。占地标记会显示能否摆放。"],
	["把货物摆上架","对货架按 E，选择背包里的木材、石料或采到的浆果，再上架。"],
	["接待第一位顾客","白天有货时顾客会沿路来挑货。等顾客排队后，靠近按 E 完成交易。影响力上升后会有更多访客。"],
]

static func instruction(step: int,state: Dictionary) -> String:
	if step==2 and not state.market.shared:
		for plot: Dictionary in state.market.plots.values():
			if plot.owner==state.self.id:
				return "按 M 查看金色地皮。在自己地皮里用 B 放置松木货架。R 旋转，左键确认。"
		return "用 B 建造招募板，需 8 木材、3 石料。对招募板按 E，在地契页领取第一块地皮，再到地皮内建造货架。"
	return str(LESSONS[step][1])

static func marker(state: Dictionary) -> Dictionary:
	var player: Dictionary = state.self
	var zone: Dictionary = state.zone
	if zone.id!=ZoneManager.HOME:
		return {}
	var lesson: int = int(player.get("frontier_lesson",COMPLETE))
	var origin: Vector2 = IslandPlayer.point(player)
	var nearest: float = INF
	var goal: Dictionary = {}
	if lesson==1:
		var item: String = "wood" if Inventory.count(player.bag,"wood")<4 else "stone"
		var center: Vector2i = ZoneManager.tile_at(origin)
		var tiles: Array[String] = []
		for dy: int in range(-15,16):
			for dx: int in range(-15,16):
				var cell: String = ZoneManager.key(center+Vector2i(dx,dy))
				if zone.props.get(cell,{}).get("id","")==item:
					tiles.append(cell)
		for key: String in tiles:
			var distance: float = center.distance_squared_to(ZoneManager.unkey(key))
			if distance>=nearest:
				continue
			var point: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
			nearest = distance
			goal = {"pos":point,"name":"采木材" if item=="wood" else "采石料"}
	elif lesson==3:
		for fixture: Dictionary in zone.buildings.values():
			if ConfigDB.entry("buildings",fixture.kind).get("kind")!="shelf" or (not state.market.shared and fixture.owner!=player.id):
				continue
			var point: Vector2 = IslandPlayer.point(fixture)
			var distance: float = origin.distance_squared_to(point)
			if distance<nearest:
				nearest = distance
				goal = {"pos":point,"name":"上架货物"}
	elif lesson==4:
		for visitor: Dictionary in zone.visitors.values():
			if visitor.state not in ["queue","haggle"]:
				continue
			var point: Vector2 = IslandPlayer.point(visitor)
			var distance: float = origin.distance_squared_to(point)
			if distance<nearest:
				nearest = distance
				goal = {"pos":point,"name":"接待顾客"}
	return goal
