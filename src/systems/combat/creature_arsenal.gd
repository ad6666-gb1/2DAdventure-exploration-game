extends RefCounted

# Each technique owns its reach, silhouette, anticipation and recovery.
# Reach and width are in world pixels. The last dictionary describes the payload.
const MOVES: Dictionary = {
	"slime": [["dew_belly","露团重落","circle",35,42,.53,.47,{"style":"bog"}]],
	"boar": [["tusk_rush","锯牙撞穿","dash",126,20,.72,.68,{"speed":295,"push":13}]],
	"hare": [["hare_kick","折返后蹬","cone",47,55,.35,.39,{"backstep":17}]],
	"wasp": [["needle_feint","折翅突刺","dash",83,11,.42,.42,{"speed":355,"status":"venom","style":"bog"}]],
	"meadow_elite": [["gold_antler","金角扫掠","paired",65,28,.65,.64,{"spread":34,"push":18}]],
	"boss_meadow": [
		["crown_break","踏林长驱","dash",179,30,.86,.78,{"speed":318,"push":25}],
		["root_tremor","撼地鹿鸣","ring",116,46,.88,.83,{"push":29}],
		["phantom_stampede","群角奔踏","parallel",212,13,1.15,.89,{"count":3,"spread":34,"speed":315}],
	],
	"spore": [["spore_glob","抛射菌囊","bolt",182,17,.62,.57,{"speed":228,"status":"venom","splash":28,"style":"bog"}]],
	"mush": [["button_ram","菌盖头锤","cone",46,72,.58,.58,{"push":23,"style":"bog"}]],
	"bat": [["echo_arc","贴顶回旋","cone",67,118,.41,.44,{"backstep":20,"style":"echo"}]],
	"crawler": [["shell_claw","伏地钩爪","dash",88,15,.56,.56,{"speed":232,"status":"chill","style":"echo"}]],
	"fungal_elite": [["gill_bloom","裂盖散孢","ring",103,29,.74,.64,{"status":"venom","style":"bog"}]],
	"boss_fungal": [
		["toadstool_line","三点毒孢","paired",150,41,.89,.79,{"count":3,"spread":48,"status":"venom","style":"bog","targeted":true}],
		["brood_feast","母巢育孢","circle",65,82,.99,.96,{"summon":"spore","style":"bog"}],
		["gill_spiral","菌褶螺旋","burst",206,11,1.10,.88,{"count":11,"speed":233,"status":"venom","style":"bog"}],
	],
	"crab": [["tide_shear","双钳夹潮","paired",49,23,.54,.53,{"spread":38,"style":"tide","push":15}]],
	"eel": [["forked_current","蓝电分岔","fan",164,12,.51,.47,{"count":3,"spread":29,"speed":354,"style":"tide"}]],
	"shade": [["lantern_glimmer","沉灯引浪","target",149,35,.66,.63,{"status":"chill","style":"tide"}]],
	"coral": [["reef_flare","珊瑚棘爆","cross",95,14,.76,.69,{"style":"tide"}]],
	"ruins_elite": [["stone_parry","遗兵架盾反斩","cone",75,60,.72,.68,{"guard":true,"push":20,"style":"tide"}]],
	"boss_ruins": [
		["drowned_crown","潮穴逆涌","target",186,62,.92,.81,{"status":"chill","push":21,"style":"tide"}],
		["sunken_rampart","沉卫十字守势","cross",148,26,1.04,.90,{"guard":true,"style":"tide"}],
		["three_tidal_cuts","三重截潮","fan",230,17,1.09,.93,{"count":3,"spread":52,"speed":268,"style":"tide","push":19}],
	],
	"sparker": [["rolling_cinder","滚火跳珠","bolt",157,13,.43,.46,{"speed":316,"splash":33,"style":"ember"}]],
	"golem": [["coal_anvil","双拳落砧","paired",59,31,.75,.70,{"spread":46,"push":25,"style":"ember"}]],
	"ram": [["ridge_ram","红角顶坡","dash",148,17,.57,.57,{"speed":334,"push":28,"style":"ember"}]],
	"salamander": [["furnace_breath","伏地吐焰","cone",79,89,.65,.54,{"style":"ember"}]],
	"volcanic_elite": [["forge_escort","赤岩巡炉","parallel",190,11,.72,.60,{"count":2,"spread":31,"speed":303,"style":"ember"}]],
	"boss_volcanic": [
		["kiln_fissure","火脊裂谷","cross",167,26,.96,.81,{"style":"ember","push":18}],
		["magma_geysers","岩浆连喷","paired",179,51,1.04,.86,{"targeted":true,"count":3,"spread":55,"style":"ember"}],
		["caldera_burst","熔炉外涌","ring",177,57,1.22,1.01,{"style":"ember","push":35}],
	],
	"wolf": [["wolf_flank","贴身扑咬","cone",71,73,.43,.47,{"push":13,"style":"frost"}]],
	"owl": [["snow_stoop","静羽俯扑","target",149,32,.72,.57,{"lunge":true,"style":"frost"}]],
	"mammoth": [["tusk_plow","象牙推雪","cone",86,91,.82,.80,{"push":39,"style":"frost"}]],
	"iceworm": [["ice_trace","穿冰破道","dash",124,14,.63,.60,{"speed":255,"status":"chill","style":"frost"}]],
	"winter_elite": [["frost_hook","霜钩折线","fan",149,12,.64,.58,{"count":2,"spread":44,"speed":301,"status":"chill","style":"frost"}]],
	"boss_winter": [
		["queen_shear","霜翼扫掠","cone",193,106,.90,.77,{"push":37,"style":"frost"}],
		["white_owl_ice","凝霜定点","target",193,61,1.01,.86,{"status":"chill","style":"frost"}],
		["white_out","暴雪穿襟","parallel",243,15,1.16,.92,{"count":5,"spread":29,"speed":266,"status":"chill","style":"frost"}],
	],
	"seeker": [["star_bearings","寻星折矢","fan",195,12,.52,.49,{"count":4,"spread":52,"speed":329,"style":"astral"}]],
	"mote": [["wisp_snap","微灵闪爆","circle",49,53,.40,.41,{"backstep":27,"style":"astral"}]],
	"oracle": [["eye_quadrant","织眼交针","cross",128,15,.67,.59,{"rotation":45,"style":"astral"}]],
	"shell": [["shell_refraction","甲壳折光","ring",110,37,.78,.67,{"guard":true,"push":23,"style":"astral"}]],
	"void_elite": [["rift_messenger","裂隙逐影","target",169,34,.75,.62,{"lunge":true,"status":"chill","style":"astral"}]],
	"boss_void": [
		["eclipse_gate","星蚀移辰","target",242,58,.89,.84,{"warp":true,"style":"astral"}],
		["orbits_outside","四宫星轨","ring",188,79,1.01,.97,{"status":"chill","style":"astral"}],
		["eclipse_bearings","十方落星","burst",251,13,1.26,1.05,{"count":10,"speed":294,"style":"astral"}],
	],
	"siege": [["beam_breaker","拆墙压砧","cone",65,75,.80,.75,{"push":28,"structure":true}]],
	"looter": [["shelf_steal","扫架顺手","paired",40,23,.56,.58,{"spread":27,"structure":true}]],
	"raider_runner": [["backroad_cut","割道快斩","dash",115,17,.49,.48,{"speed":302,"push":12}]],
	"raider_hex": [["rune_triplet","三响破契","target",173,44,.78,.71,{"status":"venom","style":"astral"}]],
}

static var decoded: Dictionary = {}

static func technique(kind: String, phase: int=0) -> Dictionary:
	var moves: Array = MOVES.get(kind,[])
	if moves.is_empty():
		return {}
	var row: Array = moves[clampi(phase,0,moves.size()-1)]
	var id: String = row[0]
	if not decoded.has(id):
		var data: Dictionary = {"id":id,"name":row[1],"pattern":row[2],"reach":row[3],"width":row[4],
			"windup":row[5],"recovery":row[6]}
		data.merge(row[7])
		decoded[id] = data
	return decoded[id]
