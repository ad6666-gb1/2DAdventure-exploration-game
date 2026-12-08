class_name BuildingUse
extends RefCounted

const TILE_SIZE: float = 32.0
# Each profile drives the prompt, the actor pose, and the matching object animation.
const STRUCTURES: Dictionary = {
	"door":["开门","hinge","operate",0.54],
	"window":["开窗","shutter","operate",0.67],
	"wall":["检查墙体","masonry","inspect",0.84],
	"floor":["擦拭铺板","surface","operate",0.91],
	"bed":["休息","sleep","sleep",1.15],
	"station":["使用工坊","work","operate",1.21],
	"facility":["照料","garden","operate",1.10],
	"shelf":["查看货架","commerce","inspect",0.87],
	"counter":["查看收银台","commerce","operate",0.90],
	"storage":["查看储物","storage","operate",0.83],
	"board":["阅读商会通告","study","inspect",1.03],
	"sign":["读店招","fabric","inspect",1.11],
}
const DECOR: Dictionary = {
	"fern":["理一理叶片","leaf","operate",1.02,"叶背的细绒沾着晨露。"],
	"daisy":["闻雏菊","leaf","inspect",1.02,"花香很淡，靠近才闻得到。"],
	"bamboo":["拨开竹叶","leaf","operate",1.10,"细叶轻响，像海风拂过木窗。"],
	"torch":["点亮松脂灯","flame","operate",0.81],
	"lantern":["点亮提灯","flame","operate",0.81],
	"wayfarer_lantern":["点亮行灯","flame","operate",0.81],
	"paper_lamp":["点亮纸灯笼","flame","operate",0.96],
	"frost_lamp":["点亮冰霜灯","flame","operate",0.89],
	"carpet":["拍掉地毯灰尘","surface","operate",1.03,"掸掉了地毯上的碎草。"],
	"runner":["抚平长毯","fabric","operate",1.08,"抚平了磨卷的毯边。"],
	"canvas":["欣赏挂画","study","inspect",1.15,"海风从画里的白帆间穿过。"],
	"map":["查看拓荒地图","study","inspect",1.15,"图上标出了灰帆岛码头与六条航线。"],
	"framed_leaf":["查看压叶","study","inspect",1.03,"压干的蕨叶间还藏着一点青绿。"],
	"books":["翻阅旅行手记","study","inspect",1.25,"书页记着商船穿过雾礁的航线。"],
	"desk":["翻开账簿","study","operate",1.21,"摊开的账簿列着近日的进货账目。"],
	"stool":["坐下","seat","sit",0.62],
	"bench":["坐下","seat","sit",0.71],
	"chair":["坐下","seat","sit",0.62],
	"clock":["看时间","dial","inspect",1.03],
	"vase":["转正花瓶","pottery","operate",0.84,"把花瓶转到了正面。"],
	"bell":["敲响风铃","chime","operate",2.05,"铃声沿着庭院回响。"],
	"fountain":["开喷水阀","water","operate",1.18],
	"statue":["查看雕像铭牌","study","inspect",1.08,"铭牌上写着：献给守护草甸的鹿王。"],
	"totem":["辨认图腾","study","inspect",1.06,"刻纹描出一群泥地里冒头的蘑菇。"],
	"banner":["整理行会旗","fabric","operate",1.47,"把旗角从绳结上解了下来。"],
	"bath":["洗去风尘","rinse","operate",1.90,"木桶里的温水冲掉了一路风尘。"],
	"rack":["整理工具架","storage","operate",1.02,"把挂歪的工具放回了原位。"],
	"wheel":["试转水车","wheel","operate",2.20,"水车转过一圈，木轴轻轻吱响。"],
	"scarecrow":["扶正稻草人","fabric","operate",1.40,"扶正了草帽和扎歪的稻草手臂。"],
	"chime":["摇响星砂铃","chime","operate",2.10,"清脆的铃声渐渐散开。"],
	"teaset":["斟茶","tea","operate",1.55,"斟了一杯冒着热气的茶。"],
}

static func profile(spec: Dictionary) -> Dictionary:
	if spec.is_empty():
		return {}
	var id: String = str(spec.id)
	var row: Array = DECOR.get(id,STRUCTURES.get(spec.kind,[]))
	if spec.category=="defense":
		row = ["检查陷阱" if id in ["spikes","snare"] else "校验守备装置","defense","operate",1.18]
	if row.is_empty():
		return {}
	return {"verb":row[0],"effect":row[1],"pose":row[2],"duration":row[3],
		"detail":row[4] if row.size()>4 else ""}

static func prompt(spec: Dictionary,building: Dictionary,player_id: String="") -> String:
	var action: Dictionary = profile(spec)
	if action.is_empty():
		return ""
	var verb: String = action.verb
	match str(action.effect):
		"hinge": verb = "关门" if bool(building.get("open",false)) else "开门"
		"shutter": verb = "关窗" if bool(building.get("shutters_open",false)) else "开窗"
		"flame": verb = "熄灯" if is_lit(building) else verb
		"water": verb = "关喷水阀" if has_flow(building) else verb
		"seat":
			if building.get("seated_by","")==player_id and not player_id.is_empty():
				verb = "起身"
	return "%s · %s" % [verb,spec.name]

static func is_lit(building: Dictionary) -> bool:
	return bool(building.get("lit",false))

static func has_flow(building: Dictionary) -> bool:
	return bool(building.get("flowing",true))

static func seat_point(building: Dictionary) -> Vector2:
	return Vector2(float(building.x),float(building.y)+2.0)

static func distance_to(spec: Dictionary,building: Dictionary,point: Vector2) -> float:
	var origin: Vector2 = Vector2(float(building.x),float(building.y))
	if bool(spec.free_place):
		return point.distance_to(origin)
	var extent: Vector2 = Vector2(float(spec.grid_size[0]),float(spec.grid_size[1]))
	if posmod(int(building.rot),2)==1:
		extent = Vector2(extent.y,extent.x)
	var start: Vector2 = origin-Vector2.ONE*TILE_SIZE*0.5
	var finish: Vector2 = start+extent*TILE_SIZE
	return point.distance_to(point.clamp(start,finish))
