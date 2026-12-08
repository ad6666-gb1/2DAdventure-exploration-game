class_name IslandLandmark
extends RefCounted

const ART: String = "res://assets/sprites/tiles/landmarks/"
const TARGET: String = "world_landmark"
const REACH: float = 110.0
const PLACES: Dictionary = {
	"home_island": {"name":"潮风信标","size":Vector2(67,101),"foot":Vector2(28,15),"detail":"岛南的小路通往这座旧航标。"},
	"meadow": {"name":"旅人石龛","size":Vector2(81,80),"foot":Vector2(29,14),"detail":"石龛旁可采集浆果、纤维和铜矿。"},
	"fungal": {"name":"伞菇环","size":Vector2(104,93),"foot":Vector2(33,16),"detail":"菌环外缘长着夜菇，旁边露出锡矿。"},
	"ruins": {"name":"潮痕古拱","size":Vector2(96,105),"foot":Vector2(46,14),"detail":"沿旧石路抵达古拱，附近有铁矿和海藻种子。"},
	"volcanic": {"name":"余烬旧炉","size":Vector2(101,105),"foot":Vector2(45,18),"detail":"旧炉外堆积着煤和铜矿，避开沿路的熔岩。"},
	"winter": {"name":"雪线棚屋","size":Vector2(103,105),"foot":Vector2(43,16),"detail":"积雪棚屋外可采集木料和冰铃种子。"},
	"void": {"name":"裂纹界碑","size":Vector2(102,115),"foot":Vector2(33,13),"detail":"界碑周围露出银矿和星藤种子。"},
}

static func tile(zone: Dictionary) -> Vector2i:
	var position: Array = zone.get("landmark",[])
	return Vector2i(int(position[0]),int(position[1])) if position.size()==2 else Vector2i(-1,-1)

static func reserves(zone: Dictionary, at: Vector2i) -> bool:
	var origin: Vector2i = tile(zone)
	return origin.x>=0 and at.y==origin.y and absi(at.x-origin.x)<=1

static func blocks(zone: Dictionary, point: Vector2) -> bool:
	var origin: Vector2i = tile(zone)
	if origin.x<0:
		return false
	var local: Vector2 = point-(Vector2(origin)*32.0+Vector2(16,17))
	var foot: Vector2 = PLACES[zone.biome].foot
	return absf(local.y)<foot.y and absf(local.x)<foot.x and (zone.biome!="ruins" or absf(local.x)>=13.0)
