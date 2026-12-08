class_name AvatarArt
extends RefCounted

const WORLD_SCALE: float = 0.93
const FIELDS: Dictionary = {
	"gender":["男","女","不限"],
	"hair":["短碎发","齐肩发","卷发","侧刘海","长辫"],
	"face":["圆脸","椭圆脸","棱角脸"],
	"eyes":["平静","眯眼","神采","腼腆"],
	"skin":["浅桃","蜜色","褐铜","深棕","冷米色"],
	"hair_color":["栗褐","乌墨","金亚麻","枫红","雾银","暗樱"],
	"outfit":["亚麻农衫","行商罩袍","游侠斗篷","侍从软甲","术士长袍","学徒围裙"],
	"outfit_color":["灰绿","海石蓝","赭红","藤紫","沙棕","煤灰"],
	"accessory":["无","软呢帽","头巾","短围巾","铜别针"],
}
const LABELS: Dictionary = {
	"gender":"性别","hair":"发型","face":"脸型","eyes":"眼神","skin":"肤色",
	"hair_color":"发色","outfit":"服装","outfit_color":"衣色","accessory":"饰物",
}
const DEFAULT: Dictionary = {"gender":2,"hair":0,"face":0,"eyes":0,"skin":0,"hair_color":5,"outfit":0,"outfit_color":0,"accessory":1}
# gender, hair, face, eyes, skin, hair color, clothing, fabric, accessory
const ISLANDERS: Dictionary = {
	"farmer":[0,0,0,2,0,2,0,0,4],
	"merchant":[1,4,1,0,1,3,1,2,4],
	"chef":[1,1,0,1,1,0,5,4,2],
	"smith":[0,2,2,0,3,1,5,5,4],
	"guard":[1,0,2,2,4,1,3,1,3],
	"herbalist":[1,4,1,3,2,1,2,0,2],
	"clerk_0":[1,1,1,0,0,4,2,3,4],
	"clerk_1":[1,2,0,2,3,1,0,0,0],
	"clerk_2":[1,3,1,0,1,3,5,2,2],
	"clerk_3":[0,2,2,0,3,2,0,4,0],
	"clerk_4":[2,1,0,3,2,0,5,4,2],
	"clerk_5":[1,4,1,2,3,1,0,1,3],
	"clerk_6":[1,4,0,2,0,5,0,0,1],
	"clerk_7":[1,2,1,1,4,3,5,0,1],
	"clerk_8":[1,4,2,0,1,4,1,3,4],
	"clerk_9":[0,0,2,2,3,1,2,1,3],
	"clerk_10":[1,2,0,1,4,3,1,3,4],
	"clerk_11":[1,1,2,3,2,0,3,4,3],
}

static func npc_style(id: String) -> Dictionary:
	if not ISLANDERS.has(id):
		return DEFAULT.duplicate()
	var fields: Array = FIELDS.keys()
	var design: Array = ISLANDERS[id]
	var choice: Dictionary = {}
	for i: int in range(fields.size()):
		choice[fields[i]] = design[i]
	return choice

static func normalize(data: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in FIELDS:
		var value: Variant = data.get(key,DEFAULT[key])
		if not value is int and not value is float:
			value = DEFAULT[key]
		if not is_finite(float(value)):
			value = DEFAULT[key]
		result[key] = clampi(int(value),0,FIELDS[key].size()-1)
	return result

static func random_style(random: RandomNumberGenerator) -> Dictionary:
	var look: Dictionary = {}
	for field: String in FIELDS:
		look[field] = random.randi_range(0,FIELDS[field].size()-1)
	var cloth: Array = [[0,1,4],[1,2,5],[0,4,5],[1,3,5],[0,2,3],[2,4,5]][int(look.outfit)]
	look.outfit_color = cloth[random.randi_range(0,cloth.size()-1)]
	# Long styles can sit under the bandana or peek out from beneath the cap.
	var ornaments: Array = [0,1,1,2,3,4]
	look.accessory = ornaments[random.randi_range(0,ornaments.size()-1)]
	return look

static func draw_at(canvas: CanvasItem, raw: Dictionary, at: Vector2, scale_by: float,
		direction: int=0, cycle: float=0.0, pose: String="idle", flash: bool=false, held: Texture2D=null,
		person: String="", gait: float=0.0, pace: float=0.0, time: float=0.0, tool_move: Dictionary={}) -> void:
	PaintedAvatar.draw(canvas,normalize(raw),at,scale_by,direction,cycle,pose,flash,held,person,gait,pace,time,tool_move)
