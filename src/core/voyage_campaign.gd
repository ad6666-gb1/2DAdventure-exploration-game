class_name VoyageCampaign
extends RefCounted

const ROUTES: Array[String] = ["meadow","fungal","ruins","volcanic","winter","void"]
const CHAPTERS: Array[Array] = [
	["潮线上的第一单","建造并经营货架，完成第一笔顾客交易。","松木货架","",1],
	["造船凭证","建造木工台，累计成交三笔，或结清一份商会委托。","木工台","",3],
	["草甸的铜印","出航击败草甸领主，并累计成交四笔。","","meadow",4],
	["菌林的船货","击败菌林领主，并累计成交六笔。","","fungal",6],
	["旧港的账册","击败遗迹领主，并累计成交八笔。","","ruins",8],
	["火山换航","击败矿脉领主，并累计成交十笔。","","volcanic",10],
	["霜线补给","击败雪原领主，并累计成交十二笔。","","winter",12],
	["星港通商","击败虚域领主，并累计成交十四笔。","","void",14],
]
const BUILD_UNLOCKS: Array[Array] = [
	["wood_wall","wood_floor","wood_door","wood_window","bedroll","shelf","noticeboard","lantern","torch","cooking_pot","stool","fern","daisy","market_sign"],
	["workbench","carpenter","counter","stock_chest","pack_chest","bed","bench","chair","desk","scarecrow","stone_floor","stone_wall","stone_door","stone_window","garden_plot"],
	["furnace","kiln","smelter","anvil","shelf_stone","apiary","animal_pen","fish_pond","silkworm_box","copper_floor","copper_wall","copper_door","copper_window","arrow_tower","spikes","snare"],
	["iron_floor","iron_wall","iron_door","iron_window","oven","smoker","alchemy_table","shelf_glass","longbow_tower"],
	["forge","distillery","counter_grand","shelf_cold","bed_tide","ballista","fountain"],
	["obsidian_floor","obsidian_wall","obsidian_door","obsidian_window","bed_ash","arcane_tower"],
	["silver_floor","silver_wall","silver_door","silver_window","shelf_gilded","frost_tower","frost_lamp"],
	["star_tower","totem"],
]
const MATERIAL_STAGE: Dictionary = {"bronze":2,"mycelium":3,"tidal":4,"ember":5,"glacier":6,"astral":7}
const PANTRY_STAGE: Dictionary = {"roast_game":0,"stew":1,"bread":3,"jam":3,"tonic":3,"broth":4,
	"tea_brew":4,"spore_antidote":3,"astral_pie":7}

static func building_stage(id: String) -> int:
	if id=="wayfarer_lantern":
		return 0
	for rank: int in range(BUILD_UNLOCKS.size()):
		if id in BUILD_UNLOCKS[rank]:
			return rank
	return 2

static func recipe_stage(id: String) -> int:
	if id=="hand_torch":
		return 1
	if PANTRY_STAGE.has(id):
		return PANTRY_STAGE[id]
	var material: String = id.trim_prefix("bar_").get_slice("_",0)
	return int(MATERIAL_STAGE.get(material,2))

static func permits(campaign: Dictionary,rank: int) -> bool:
	return not campaign.get("active",false) or campaign.get("adopted",false) or int(campaign.chapter)>=rank

static func route_open(campaign: Dictionary,unlocks: Dictionary,id: String) -> bool:
	var index: int = ROUTES.find(id)
	if index<0:
		return false
	var key: String = "" if index==0 else "key_"+ROUTES[index-1]
	if not key.is_empty() and not unlocks.has(key):
		return false
	return permits(campaign,index+2)

static func requirement(rank: int) -> String:
	return "完成主线「%s」" % CHAPTERS[clampi(rank-1,0,CHAPTERS.size()-1)][0]

static func marker(state: Dictionary) -> Dictionary:
	var voyage: Dictionary = state.get("campaign",{})
	var journey: String = str(voyage.get("destination",""))
	if journey.is_empty():
		return {}
	var zone: Dictionary = state.zone
	var slain: bool = state.unlocks.has("key_"+journey)
	var harbor: Array = zone.get("harbor",[])
	if harbor.size()==2 and ((zone.id==ZoneManager.HOME and not slain) or (zone.id!=ZoneManager.HOME and (zone.biome!=journey or slain))):
		return {"pos":ZoneManager.center(Vector2i(int(harbor[0]),int(harbor[1]))),"name":"前往码头"}
	if zone.biome==journey and not slain:
		var lair: Vector2i = WorldMap.boss_tile(zone)
		return {"pos":ZoneManager.center(lair),"name":"追踪领主"}
	return {}

static func snapshot(campaign: Dictionary,home: Dictionary,sales: int,unlocks: Dictionary) -> Dictionary:
	if not campaign.get("active",false):
		return {}
	var chapter: int = clampi(int(campaign.chapter),0,CHAPTERS.size())
	var result: Dictionary = {"active":true,"adopted":bool(campaign.get("adopted",false)),"chapter":chapter,
		"sales":sales,"orders":int(campaign.get("orders",0))}
	if chapter==CHAPTERS.size():
		result.merge({"title":"群岛通商","brief":"六条航线已通航，拓荒契约履行完毕。","goals":[],"ready":false})
		return result
	var current: Array = CHAPTERS[chapter]
	var goals: Array[Dictionary] = []
	if not str(current[2]).is_empty():
		var kind: String = "shelf" if chapter==0 else "workbench"
		var built: bool = home.buildings.values().any(func(site: Dictionary) -> bool: return site.kind==kind)
		goals.append({"text":"建造 "+str(current[2]),"done":built})
	var commerce: bool = sales>=int(current[4]) or (chapter==1 and result.orders>0)
	goals.append({"text":"顾客成交 %d/%d%s" % [mini(sales,int(current[4])),current[4],
		"  或完成一份商会委托" if chapter==1 else ""],"done":commerce})
	var biome: String = str(current[3])
	if not biome.is_empty():
		goals.append({"text":"击败"+str(ConfigDB.entry("biomes",biome).get("name",""))+"领主","done":unlocks.has("key_"+biome)})
	result.merge({"title":current[0],"brief":current[1],"goals":goals,
		"ready":goals.all(func(goal: Dictionary) -> bool: return goal.done),"destination":biome})
	return result
