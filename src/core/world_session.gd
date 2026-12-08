class_name WorldSession
extends Node

const IslandSettlement = preload("res://src/systems/market/settlement.gd")
const Interiors = preload("res://src/core/building_interiors.gd")
const ProfessionShops = preload("res://src/systems/market/profession_shops.gd")

signal message(player_id: String, text: String)
signal joined_zone(player_id: String)
signal world_changed

var rules: WorldRulesConfig = WorldRulesConfig.new()
var players: Dictionary = {}
var online: Dictionary = {}
var unlocks: Dictionary = {}
var rng: RandomNumberGenerator
var combat: IslandCombat
var market: IslandMarket
var raid: RaidDirector
var seed_value: int
var expanded_maps: bool = false
var voyage_mode: bool = false
var expansion_mode: bool = false
var settlement: RefCounted = IslandSettlement.new()
var merchant: Dictionary = {}
var discovery_elapsed: float = 0.0
var campaign: Dictionary = {}
var campaign_view: Dictionary = {}
var campaign_elapsed: float = 0.0
var guide_elapsed: float = 0.0
var zone_worker: Thread
var zone_work_id: String = ""
var prepared_zone: Dictionary = {}
var running: bool = false
var autosave: float = 0.0
var active_slot: String = SaveManager.DEFAULT_SLOT
var slot_title: String = "灰帆岛"
var occupation_quotes: Dictionary = {}
var building_uses: Dictionary = {}
var use_serial: int = 0
const TOOL_SPANS: Dictionary = {"axe":1.04,"pick":0.98,"hand":0.76,"hoe":0.83,
	"water":0.91,"plant":0.83,"fertilize":0.84,"harvest":0.87,"till_plant":1.38}
const VOYAGE_SECONDS: float = 4.5

func _ready() -> void:
	EventBus.day_started.connect(_new_day)

func begin(config: WorldRulesConfig, world_seed: int, previous: Dictionary = {}, frontier: bool=false,voyage: bool=false, expansion: bool=false) -> void:
	_finish_zone_work(true)
	prepared_zone = {}
	rules = config
	slot_title = str(previous.get("slot_title","灰帆岛"))
	occupation_quotes.clear()
	seed_value = int(previous.get("seed",world_seed))
	if previous.has("rules"):
		rules.apply(previous.rules)
	expansion_mode = expansion or bool(previous.get("expansion",false))
	settlement = IslandSettlement.new()
	if expansion_mode:
		rules.natural_nights = true
	merchant = previous.get("merchant",{})
	merchant.path = []
	discovery_elapsed = 0.0
	ZoneManager.reset(seed_value)
	TimeManager.reset(rules)
	TimeManager.restore(previous.get("clock",{}))
	rng = RngUtil.seeded(seed_value,"session")
	if previous.has("rng_state"):
		rng.state = str(previous.rng_state).to_int()
	players = previous.get("players",{})
	online.clear()
	building_uses.clear()
	use_serial = 0
	for player: Dictionary in players.values():
		if expansion_mode:
			IslandGear.normalize_slots(player)
			player.held_slot = clampi(int(player.get("held_slot",-1)),-1,4)
		player.erase("seat_site")
		player.erase("use_target")
		player.erase("voyage_trip")
		_cancel_field_action(player)
		if player.get("action","") in ["sit","operate","inspect","talk"]:
			player.action = "idle"
			player.action_left = 0.0
	unlocks = previous.get("unlocks",{})
	campaign = previous.get("campaign",{})
	voyage_mode = voyage or bool(campaign.get("active",false))
	if voyage_mode and campaign.is_empty():
		campaign = {"active":true,"chapter":0,"orders":0,"adopted":not previous.is_empty()}
		if campaign.adopted and not unlocks.is_empty():
			var charted: int = 0
			for region: String in VoyageCampaign.ROUTES:
				if not unlocks.has("key_"+region):
					break
				charted += 1
			if charted>0:
				campaign.chapter = mini(8,charted+2)
	campaign_elapsed = 0.0
	combat = IslandCombat.new(rng,rules,_defeated,_damage)
	combat.serial = int(previous.get("serial",0))
	market = IslandMarket.new(rules,rng)
	market.data = previous.get("market",market.data)
	if market.data.orders.is_empty():
		market.new_day(TimeManager.day,players)
	else:
		market.prepare_day_market(TimeManager.day)
	raid = RaidDirector.new()
	raid.state = previous.get("raid",raid.state)
	ZoneManager.zones = previous.get("zones",{})
	if not ZoneManager.zones.has(ZoneManager.HOME):
		var home: Dictionary = WorldMap.generate(ZoneManager.HOME,seed_value,0,1,frontier,voyage_mode,rules.map_scale)
		ZoneManager.zones[ZoneManager.HOME] = home
		if frontier:
			market.data.gold = 0
	expanded_maps = frontier or bool(ZoneManager.zones[ZoneManager.HOME].get("frontier",false))
	if frontier:
		ZoneManager.zones[ZoneManager.HOME].purposeful_life = true
	guide_elapsed = 0.0
	for zone: Dictionary in ZoneManager.zones.values():
		zone.erase("outcomes")
		zone.erase("stream_chunks")
		if voyage_mode and not zone.has("interior"):
			_register_harbor(zone)
		Construction.reindex(zone)
		for building: Dictionary in zone.buildings.values():
			_clear_building_use(building)
			building.erase("seated_by")
	if expansion_mode:
		var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
		home.expansion_enabled = true
		if not home.has("capital"):
			IslandSettlement.install_capital(home)
			WorldMap.refresh_chart(home)
		Construction.apply_plot_bonuses(home,market.data.plots)
	_renew_home_food(TimeManager.day)
	campaign_view = VoyageCampaign.snapshot(campaign,ZoneManager.zones[ZoneManager.HOME],_campaign_sales(),unlocks) if voyage_mode else {}
	running = true
	autosave = 0.0

func add_player(uuid: String, display_name: String, appearance: Dictionary = {}) -> Dictionary:
	if not players.has(uuid):
		var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
		var spawn: Vector2 = WorldMap.spawn_point(home)
		var player: Dictionary = IslandPlayer.create(uuid,display_name,spawn)
		players[uuid] = player
		var kit: Array = [["starter_sword",1],["starter_pick",1],["starter_axe",1],["starter_hoe",1]]
		if home.get("frontier",false):
			player.gold = 0
			player.frontier_lesson = 0
		else:
			kit.append_array([["wood",26],["stone",24],["fiber",13],["soil",6],["berry",12],
				["water",4],["seed_wheat",8],["seed_carrot",6],["stock_honey",1],["wheat",4]])
		for pair: Array in kit:
			Inventory.give(player.bag,pair[0],pair[1])
		for entry: Array in [["weapon","starter_sword"],["pick","starter_pick"],["axe","starter_axe"],["hoe","starter_hoe"]]:
			player.equipment[entry[0]] = QualityTier.stack_key(entry[1],1)
	online[uuid] = true
	var current: Dictionary = players[uuid]
	if expansion_mode:
		current.held_slot = clampi(int(current.get("held_slot",-1)),-1,4)
	current.name = display_name
	current.appearance = AvatarArt.normalize(appearance if not appearance.is_empty() else current.get("appearance",{}))
	if not current.get("quick_slots") is Array or current.quick_slots.size()!=5:
		current.quick_slots = []
		for slot: String in ["weapon","axe","pick","hoe"]:
			current.quick_slots.append(str(current.equipment.get(slot,"")))
		current.quick_slots.append("")
	current.move = [0.0,0.0]
	current.sprint = false
	current.sleeping = false
	var current_zone: Dictionary = ZoneManager.zones[current.zone]
	WorldMap.stream(current_zone,_stream_points(current_zone,zone_players(str(current.zone))))
	return current

func drop_player(uuid: String) -> void:
	online.erase(uuid)
	TimeManager.ready_leases.erase(uuid)
	if players.has(uuid):
		_leave_seat(players[uuid])
		players[uuid].move = [0.0,0.0]
		players[uuid].sleeping = false
		players[uuid].erase("voyage_trip")
		_cancel_field_action(players[uuid])

func zone_players(zone_id: String) -> Array:
	var result: Array = []
	for uuid: String in online:
		if players[uuid].zone == zone_id:
			result.append(players[uuid])
	return result

func viewport_state(uuid: String) -> Dictionary:
	if not players.has(uuid):
		return {}
	var player: Dictionary = players[uuid]
	var id: String = str(player.zone)
	var zone: Dictionary = ZoneManager.zones[id]
	var visible: Dictionary = {}
	for member: Dictionary in zone_players(id):
		var actor: Dictionary = {}
		for field: String in ["id","name","x","y","action","facing","hp","max_hp","hunger","stamina","downed","impact","flash","dx","dy","appearance","use_target","seat_site","held_slot"]:
			if member.has(field):
				actor[field] = member[field]
		if float(member.get("contact_left",0.0))>0.0:
			actor.contact_kind = str(member.contact_kind)
			actor.contact_seq = int(member.contact_seq)
		if member.has("voyage_trip"):
			actor.voyage_trip = member.voyage_trip
		if member.has("held_slot"):
			actor.held_item = str(Inventory.held(member).get("id",""))
		if member.action in ["tool","eat"]:
			actor.actor_item = str(member.get("actor_item",""))
			for field: String in ["action_span","action_left","action_seq","tool_kind","tool_target_x","tool_target_y"]:
				if member.has(field):
					actor[field] = member[field]
		elif member.action=="attack":
			var stack: Dictionary = member.bag.get(member.equipment.get("weapon",""),{})
			actor.actor_item = str(member.get("attack_item",stack.get("id","starter_sword")))
			for field: String in ["action_left","action_seq","combat_span","combat_windup","combat_heavy","attack_mode","combat_aim_x","combat_aim_y"]:
				if member.has(field):
					actor[field] = member[field]
		visible[member.id] = actor
	var stores: Dictionary = market.account(player)
	var account_id: String = "shared" if market.shared() else uuid
	var stats: Dictionary = {"gold":stores.gold,"reputation":stores.reputation,"shared":market.shared(),
		"ledger":market.data.ledger.get(account_id,[]),"shop_reports":market.shop_reports(player),"orders":market.data.orders,
		"plots":market.data.plots,"clerks":market.data.clerks if id==ZoneManager.HOME else {},
		"history":market.data.history,"influence":market.data.get("influence",0),
		"visitor_cap":market.data.get("visitor_cap",0),"demand":market.data.get("demand",[]),
		"order_progress":market.order_progress(player),"stocked_shelves":market.stocked_shelves,
		"total_shelves":market.shelves.size()}
	stats.professions = _workshop_quotes(uuid,zone)
	return {"zone":zone,"self":player,"actors":visible,"clock":TimeManager.serialize(),
		"unlocks":unlocks,"market":stats,"raid":raid.state,"rules":rules.to_dict(),"campaign":campaign_view,
		"ready_count":TimeManager.ready_leases.size(),"online_count":online.size()}

func _workshop_quotes(uuid: String,zone: Dictionary) -> Dictionary:
	var selections: Dictionary = {}
	var occupations: Dictionary = market.data.get("professions",{})
	var fingerprint: Array = [zone.id,TimeManager.day]
	for resident: String in occupations:
		if zone.id==ZoneManager.HOME or zone.get("interior",{}).get("resident","")==resident:
			selections[resident] = occupations[resident]
			fingerprint.append([resident,occupations[resident].get("revision",0)])
	var cached: Dictionary = occupation_quotes.get(uuid,{})
	if cached.get("signature",[])==fingerprint:
		return cached.rows
	var result: Dictionary = {}
	for resident: String in selections:
		result[resident] = ProfessionShops.quote_shop(selections[resident],uuid,TimeManager.day)
	occupation_quotes[uuid] = {"signature":fingerprint,"rows":result}
	return result

func tick(delta: float) -> void:
	if not running:
		return
	_tick_building_uses(delta)
	var hours: float = TimeManager.advance(delta,online.keys())
	var occupied: Dictionary = {}
	for uuid: String in online:
		var player: Dictionary = players[uuid]
		if player.has("voyage_trip") and _advance_voyage(player,delta):
			continue
		var zone: Dictionary = ZoneManager.zones[player.zone]
		if not occupied.has(player.zone):
			occupied[player.zone] = []
		occupied[player.zone].append(player)
		if float(player.downed)>0:
			player.downed = maxf(0.0,float(player.downed)-delta)
			if float(player.downed)==0.0:
				_respawn(player,WorldRulesConfig.Death.DROP_GOLD_10)
		player.impact = maxf(0.0,float(player.get("impact",0.0))-delta)
		player.flash = maxf(0.0,float(player.get("flash",0.0))-delta)
		if player.has("contact_left"):
			player.contact_left = maxf(0.0,float(player.contact_left)-delta)
			if float(player.contact_left)<=0.0:
				_clear_contact(player)
		if player.has("seat_site"):
			if zone.buildings.has(str(player.seat_site)):
				player.action_left = delta+0.12
			else:
				_leave_seat(player)
		_resolve_meal(player,delta)
		IslandPlayer.pace(player,delta,hours,_walkable)
		_resolve_gather(player,zone,delta)
		if player.has("tool_kind") and player.action!="tool":
			_clear_tool(player)
		if player.has("use_target") and player.action not in ["operate","inspect","sit","sleep","talk"]:
			player.erase("use_target")
		combat.resolve_attack(zone,player,delta)
		_weather(player,zone,hours)
	for zone: Dictionary in ZoneManager.zones.values():
		FieldOutcome.tick(zone,delta)
		IslandFarm.tick(zone,hours)
		Crafting.tick(zone,hours*60.0)
		var locals: Array = occupied.get(zone.id,[])
		if zone.has("wide"):
			WorldMap.stream(zone,_stream_points(zone,locals))
			_stream_wildlife(zone)
		if zone.id==ZoneManager.HOME or not locals.is_empty():
			combat.tick(zone,locals,delta,TimeManager.elapsed>=900.0)
	var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
	raid.tick(home,occupied.get(ZoneManager.HOME,[]),delta,combat)
	market.tick(home,players,delta)
	if expansion_mode:
		_simulate_settlement(home,delta)
	if voyage_mode:
		campaign_elapsed += delta
		if campaign_elapsed>=0.30:
			campaign_elapsed = fmod(campaign_elapsed,0.30)
			_update_campaign(home)
	if home.get("frontier",false):
		guide_elapsed += delta
		if guide_elapsed>=0.2:
			guide_elapsed = fmod(guide_elapsed,0.2)
			for resident: Dictionary in occupied.get(ZoneManager.HOME,[]):
				_update_frontier_lesson(home,resident)
	autosave += delta
	if autosave >= 60.0:
		autosave = 0.0
		_queue_autosave()

func _simulate_settlement(home: Dictionary,delta: float) -> void:
	var attendees: Dictionary = {}
	for uuid: String in online:
		attendees[uuid] = players[uuid]
	RoamingMerchant.tick(merchant,seed_value,TimeManager.day,delta,ZoneManager.zones,attendees.values(),int(campaign.get("chapter",0)))
	settlement.tick(home,market.data,combat,delta,attendees)
	ProfessionShops.work(home,market.data,TimeManager.day,TimeManager.elapsed,seed_value,int(campaign.get("chapter",0)),attendees,delta)
	discovery_elapsed += delta
	if discovery_elapsed>=1.0:
		discovery_elapsed = 0.0
		settlement.discover(home,ZoneManager.zones,attendees,market.data,TimeManager.day,rng)
	for area: Dictionary in ZoneManager.zones.values():
		if area.has("field_visitors"):
			area.field_visitors.clear()
	for visitor: Dictionary in market.data.get("refugees",{}).values():
		_show_field_visitor(visitor)
	if merchant.get("active",false):
		_show_field_visitor(merchant)

func _show_field_visitor(visitor: Dictionary) -> void:
	var area: Dictionary = ZoneManager.zones.get(str(visitor.get("zone","")),{})
	if area.is_empty():
		return
	if not area.has("field_visitors"):
		area.field_visitors = {}
	area.field_visitors[visitor.id] = visitor

func _stream_points(zone: Dictionary,locals: Array) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if not zone.has("wide"):
		return points
	for local: Dictionary in locals:
		points.append(IslandPlayer.point(local))
	if zone.id==ZoneManager.HOME:
		points.append(WorldMap.spawn_point(zone))
	return points

func _stream_wildlife(zone: Dictionary) -> void:
	var record: Dictionary = zone.get("wildlife_live",{})
	var exhausted: Dictionary = zone.get("wildlife_dead",{})
	var chunks: Dictionary = zone.get("stream_chunks",{})
	for cell: String in record.keys():
		var animal: String = str(record[cell])
		if not animal.is_empty() and not zone.enemies.has(animal):
			exhausted[cell] = true
		if not chunks.has(cell):
			zone.enemies.erase(animal)
			record.erase(cell)
	var biome: Dictionary = ConfigDB.entry("biomes",zone.biome)
	var pool: Array = biome.get("enemy_pool",["hare","hare","slime","boar"])
	var camp: Vector2 = WorldMap.spawn_point(zone)
	var lair: Vector2 = ZoneManager.center(WorldMap.boss_tile(zone))
	for cell: String in chunks:
		if record.has(cell) or exhausted.has(cell):
			continue
		record[cell] = ""
		var seeded: RandomNumberGenerator = RngUtil.seeded(int(zone.wide.seed),"wildlife:"+cell)
		if seeded.randf()>0.78:
			continue
		var origin: Vector2i = ZoneManager.unkey(cell)*WorldMap.STREAM_SIZE
		for attempt: int in range(10):
			var tile: Vector2i = origin+Vector2i(seeded.randi_range(3,WorldMap.STREAM_SIZE-4),seeded.randi_range(3,WorldMap.STREAM_SIZE-4))
			var at: Vector2 = ZoneManager.center(tile)
			if at.distance_squared_to(camp)<360.0*360.0 or at.distance_squared_to(lair)<180.0*180.0 or not WorldMap.walkable(zone,at):
				continue
			var kind: String = str(pool[seeded.randi_range(0,pool.size()-1)])
			var creature: Dictionary = combat.create_enemy(zone,kind,at,0.52 if zone.id==ZoneManager.HOME else 1.0)
			creature.streamed = true
			record[cell] = creature.id
			break
	zone.wildlife_live = record
	zone.wildlife_dead = exhausted

func _campaign_sales() -> int:
	if players.is_empty():
		return 0
	if market.shared():
		return market.sale_count(players.values()[0])
	var sales: int = 0
	for resident: Dictionary in players.values():
		sales += market.sale_count(resident)
	return sales

func _update_campaign(home: Dictionary) -> void:
	campaign_view = VoyageCampaign.snapshot(campaign,home,_campaign_sales(),unlocks)
	if not campaign_view.ready:
		return
	var completed: String = campaign_view.title
	campaign.chapter = int(campaign.chapter)+1
	campaign_view = VoyageCampaign.snapshot(campaign,home,_campaign_sales(),unlocks)
	EventBus.notice.emit("主线完成 · %s   图纸与航线已更新" % completed)

func _update_frontier_lesson(home: Dictionary, player: Dictionary) -> void:
	var step: int = int(player.get("frontier_lesson",FrontierGuide.COMPLETE))
	var ready: bool = false
	match step:
		0: ready = IslandPlayer.point(player).distance_squared_to(WorldMap.spawn_point(home))>=40.0*40.0
		1: ready = Inventory.count(player.bag,"wood")>=4 and Inventory.count(player.bag,"stone")>=1
		2,3:
			for building: Dictionary in home.buildings.values():
				if ConfigDB.entry("buildings",building.kind).get("kind")=="shelf" and market.allowed(building,player):
					ready = step==2 or not building.goods.is_empty()
					if ready:
						break
		4: ready = not market.data.ledger.get("shared" if market.shared() else player.id,[]).is_empty()
	if ready:
		player.frontier_lesson = step+1

func _walkable(zone_id: String, p: Vector2) -> bool:
	return WorldMap.walkable(ZoneManager.zones[zone_id],p)

func _weather(player: Dictionary, zone: Dictionary, hours: float) -> void:
	if zone.id==ZoneManager.HOME or zone.has("interior") or float(player.downed)>0.0:
		return
	var hazard: String = ConfigDB.entry("biomes",zone.biome).ambient_hazard
	var tile: String = ZoneManager.key(ZoneManager.tile_at(IslandPlayer.point(player)))
	var patch: bool = WorldMap.surface(zone,ZoneManager.unkey(tile))=="hazard"
	if hazard=="cold" and not player.buffs.has("warmth"):
		player.stamina = maxf(0.0,float(player.stamina)-hours*(6.0 if patch else 2.0))
	if hazard=="heat":
		player.hunger = maxf(0.0,float(player.hunger)-hours*(8.0 if patch else 1.9))
	if hazard=="poison" and patch and not player.buffs.has("antidote"):
		player.hp = maxf(1.0,float(player.hp)-hours*7.0)

func move(uuid: String, axis: Vector2, sprint: bool) -> void:
	if not online.has(uuid) or not axis.is_finite():
		return
	var safe: Vector2 = axis.limit_length()
	var player: Dictionary = players[uuid]
	if player.has("voyage_trip"):
		return
	if safe.length_squared()>0.04 and player.has("seat_site"):
		_leave_seat(player)
	player.move = [safe.x,safe.y]
	player.sprint = sprint
	if player.sleeping and safe.length_squared()>0.2:
		player.sleeping = false
		TimeManager.ready_leases.erase(uuid)

func command(uuid: String, action: String, args: Dictionary) -> String:
	if not online.has(uuid):
		return ""
	var player: Dictionary = players[uuid]
	if action=="appearance":
		var choice: Variant = args.get("style",{})
		if choice is Dictionary:
			player.appearance = AvatarArt.normalize(choice)
			return "外观已应用"
		return "外观格式无效"
	var zone: Dictionary = ZoneManager.zones[player.zone]
	if player.has("voyage_trip"):
		return ""
	if float(player.downed)>0 or player.sleeping and action!="interact":
		return "当前无法行动"
	var p: Vector2 = IslandPlayer.point(player)
	var point: Vector2 = Vector2(float(args.get("x",p.x)),float(args.get("y",p.y)))
	if not point.is_finite():
		return ""
	var tile: Vector2i = ZoneManager.tile_at(point)
	var key: String = ZoneManager.key(tile)
	var building: Dictionary = zone.buildings.get(str(args.get("container","")),{})
	if not building.is_empty():
		var model: Dictionary = ConfigDB.entry("buildings",building.kind)
		if model.is_empty() or BuildingUse.distance_to(model,building,p)>120.0:
			return "离交互设施太远"
	match action:
		"enter_room":
			return _enter_room(player,zone,str(args.get("id","")))
		"exit_room":
			return _exit_room(player,zone)
		"interior_staff":
			return _ask_guild_staff(player,zone,str(args.get("id","")))
		"profession_buy","profession_greet":
			return _profession_trade(player,zone,action,args)
		"quest":
			return QuestJournal.update(viewport_state(uuid),args)
		"claim_plot":
			if zone.id!=ZoneManager.HOME or not expansion_mode or p.distance_to(point)>246.0:
				return "走到灰帆岛要申请的地皮附近"
			return market.acquire(zone,player,ZoneManager.center(tile))
		"plot_upgrade","plot_expand","plot_repair":
			var id: String = str(args.get("id",""))
			var plot: Dictionary = market.data.plots.get(id,{})
			if zone.id!=ZoneManager.HOME or plot.is_empty() or str(plot.owner)!=uuid or not Construction.plot_rect(plot).grow(115.0).has_point(p):
				return "请靠近自己的地皮"
			if action=="plot_repair":
				return Construction.repair_plot(zone,player,id,market.data.plots)
			if action=="plot_upgrade":
				return market.upgrade(player,zone,id)
			return market.expand(zone,player,id,str(args.get("side","")))
		"repair":
			var site: Dictionary = zone.buildings.get(str(args.get("id","")),{})
			if site.is_empty() or IslandPlayer.point(site).distance_to(p)>140.0:
				return "请靠近需要维修的建筑"
			return Construction.repair(zone,player,str(site.id))
		"merchant_buy","merchant_sell":
			if not expansion_mode:
				return ""
			var wallet: Dictionary = market.account(player)
			if action=="merchant_buy":
				return RoamingMerchant.buy(merchant,player,wallet,str(args.get("id","")),rng)
			return RoamingMerchant.sell(merchant,player,wallet,str(args.get("key","")),int(args.get("count",1)))
		"recruit_guard","guard_equip","guard_dismiss","guard_patrol":
			var id: String = str(args.get("id",""))
			var host: Dictionary = ZoneManager.zones[ZoneManager.HOME]
			if not expansion_mode:
				return ""
			if action=="recruit_guard":
				return IslandSettlement.recruit(host,market.data,player,id)
			if action=="guard_equip":
				return IslandSettlement.equip(market.data,player,id,str(args.get("key","")))
			if action=="guard_dismiss":
				return IslandSettlement.dismiss(market.data,player,id)
			var points: Variant = args.get("points",[])
			return IslandSettlement.set_patrol(host,market.data,player,id,points) if points is Array else "巡逻路线无效"
		"interact":
			return _interact(player,zone,point,str(args.get("target_id","")))
		"npc_chat":
			return _chat_with(player,zone,str(args.get("id","")))
		"attack":
			if zone.has("interior"):
				return "请在室外使用武器"
			_leave_seat(player)
			return combat.attack(zone,player,point,bool(args.get("heavy",false)))
		"roll":
			_leave_seat(player)
			if float(player.roll_left)<=0 and Survival.spend(player,8.0):
				_cancel_field_action(player)
				player.roll_left = 0.33
				player.action_left = 0.33
				player.action = "roll"
			return ""
		"till","plant","water","fertilize","harvest":
			if zone.id!=ZoneManager.HOME:
				return "耕作和养殖需要家园地块"
			return _work_farm(zone,player,tile,action)
		"seed":
			if not ConfigDB.entry("crops",str(args.get("id",""))).is_empty():
				player.seed = str(args.id)
			return ""
		"place":
			var id: String = str(args.get("id",""))
			var rank: int = VoyageCampaign.building_stage(id)
			if not VoyageCampaign.permits(campaign,rank):
				return VoyageCampaign.requirement(rank)
			var spec: Dictionary = ConfigDB.entry("buildings",id)
			var plan: String = str(spec.get("unlock_blueprint_id",""))
			if not plan.is_empty() and not unlocks.has(plan):
				return "先研读这座建筑的行商图纸"
			var error: String = Construction.place(zone,player,id,point,int(args.get("rot",0)),zone_players(str(zone.id)),
				{"shared":market.shared(),"plots":market.data.plots})
			if error.is_empty():
				return "已建造 " + str(spec.name)
			return error
		"place_brush":
			var id: String = str(args.get("id",""))
			var rank: int = VoyageCampaign.building_stage(id)
			if not VoyageCampaign.permits(campaign,rank):
				return VoyageCampaign.requirement(rank)
			var spec: Dictionary = ConfigDB.entry("buildings",id)
			var start: Vector2 = Vector2(float(args.get("start_x",p.x)),float(args.get("start_y",p.y)))
			if not Construction.brushable(spec) or not start.is_finite():
				return "这个设施需要逐件放置"
			if start.distance_to(p)>Construction.REACH+32.0 or point.distance_to(start)>1024.0:
				return "请靠近施工范围"
			var stamp: Dictionary = Construction.brush(spec,ZoneManager.tile_at(start),tile,int(args.get("rot",0)))
			var actors: Array = zone_players(str(zone.id))
			var land: Dictionary = {"shared":market.shared(),"plots":market.data.plots}
			var built: int = 0
			var first_error: String = ""
			for cell: Vector2i in stamp.cells:
				var error: String = Construction.place(zone,player,id,ZoneManager.center(cell),int(stamp.rotation),actors,land)
				if error.is_empty():
					built += 1
				elif first_error.is_empty():
					first_error = error
			if built==0:
				return first_error
			return "已建造 %s × %d%s" % [spec.name,built," · "+first_error if not first_error.is_empty() else ""]
		"move_building":
			var id: String = str(args.get("id",""))
			var held: Dictionary = NetworkManager.leases.get(str(zone.id)+"|"+id,{})
			if not held.is_empty() and Time.get_ticks_msec()<=int(held.deadline):
				return "设施正在使用，请稍后再移动"
			var old: Dictionary = zone.buildings.get(id,{})
			if _occupied_room(old):
				return "室内有人，请等他们离开"
			var spec: Dictionary = ConfigDB.entry("buildings",str(old.get("kind","")))
			var error: String = Construction.relocate(zone,player,id,point,int(args.get("rot",0)),zone_players(str(zone.id)),
				{"shared":market.shared(),"plots":market.data.plots})
			if error.is_empty() and old.has("room_key") and ZoneManager.zones.has(old.room_key):
				var linked: Dictionary = ZoneManager.zones[old.room_key].interior
				linked.site = old.id
				linked["return"] = [old.x,old.y]
			return "已移动 "+str(spec.name) if error.is_empty() else error
		"demolish":
			if p.distance_to(point)>126.0:
				return "请靠近建筑"
			var chosen: Dictionary = {}
			if bool(args.get("floor_only",false)):
				chosen = zone.buildings.get("floor:"+key,{})
			elif args.has("id"):
				chosen = zone.buildings.get(str(args.id),{})
			else:
				chosen = _near_building(zone,point,19)
				if chosen.is_empty():
					chosen = Construction.at(zone,tile,true)
			if chosen.is_empty() or chosen.owner!=uuid:
				return "只能拆除自己建造的设施"
			var spec: Dictionary = ConfigDB.entry("buildings",chosen.kind)
			if BuildingUse.distance_to(spec,chosen,p)>138.0:
				return "请靠近建筑"
			if not chosen.goods.is_empty() or not chosen.storage.is_empty() or chosen.has("job"):
				return "先清空容器或取走工坊成品"
			if not str(chosen.get("seated_by","")).is_empty():
				return "请等座位上的人起身"
			if _occupied_room(chosen):
				return "室内有人，请等他们离开"
			_retire_room(chosen,zone)
			zone.buildings.erase(chosen.id)
			Construction.reindex(zone)
			for cost: Dictionary in spec.build_cost:
				Inventory.give(player.bag,cost.item_id,maxi(1,int(float(cost.count)*0.5)))
			return "已拆除设施，返还部分材料"
		"bag_use","salvage":
			var item_key: String = str(args.get("key",""))
			if expansion_mode and action=="bag_use":
				var def: Dictionary = ConfigDB.entry("items",str(player.bag.get(item_key,{}).get("id","")))
				if def.get("category","") in ["weapon","tool","consumable","seed"]:
					return "请将物品分配到 1–5 栏并选中"
			return _use_item(player,item_key,action=="salvage")
		"quick_assign":
			var index: int = int(args.get("slot",-1))
			var key_for_slot: String = str(args.get("key",""))
			if index<0 or index>=5 or not player.get("quick_slots") is Array:
				return "快捷栏位置无效"
			if not key_for_slot.is_empty() and not player.bag.has(key_for_slot):
				return "行囊里找不到该物品"
			player.quick_slots[index] = key_for_slot
			return "已更新快捷栏 %d" % (index+1)
		"quick_select":
			var index: int = int(args.get("slot",-1))
			if not player.has("held_slot") or index< -1 or index>=5:
				return ""
			player.held_slot = index
			var stack: Dictionary = Inventory.held(player)
			if ConfigDB.entry("items",str(stack.get("id",""))).get("category","")=="seed":
				_select_seed(player,str(stack.id))
			return ""
		"quick_use":
			var index: int = int(args.get("slot",-1))
			if index<0 or index>=5 or not player.get("quick_slots") is Array:
				return ""
			if player.has("held_slot") and int(player.held_slot)!=index:
				return "请先选中该快捷栏"
			var key_for_slot: String = str(player.quick_slots[index])
			return _use_item(player,key_for_slot,false) if player.bag.has(key_for_slot) else ""
		"craft":
			if building.is_empty() or not NetworkManager.has_container_lease(uuid,str(zone.id),str(building.id)):
				return "请先打开工坊面板"
			var recipe_id: String = str(args.get("id",""))
			var rank: int = VoyageCampaign.recipe_stage(recipe_id)
			if not VoyageCampaign.permits(campaign,rank):
				return VoyageCampaign.requirement(rank)
			var result: String = Crafting.enqueue(zone,player,building,recipe_id,rng,unlocks)
			if result=="开始加工":
				_mark_building_used(zone,building,"work",1.3)
				_pose_for_building(player,building,"operate",0.9)
			return result
		"reforge","upgrade_gear":
			if not expansion_mode or building.is_empty() or not NetworkManager.has_container_lease(uuid,str(zone.id),str(building.id)):
				return "请先打开工坊"
			var item_key: String = str(args.get("key",""))
			return IslandGear.reforge(player,item_key,building,rng) if action=="reforge" else IslandGear.upgrade(player,item_key,building)
		"collect_job":
			if building.is_empty() or not NetworkManager.has_container_lease(uuid,str(zone.id),str(building.id)):
				return "请先打开工坊面板"
			return Crafting.collect(player,building,rng)
		"put","take","price":
			if building.is_empty() or not NetworkManager.has_container_lease(uuid,str(zone.id),str(building.id)):
				return "请先取得容器使用权"
			var item: String = str(args.get("key",""))
			var ratio: float = float(args.get("ratio",1.0))
			if not is_finite(ratio):
				return ""
			var unit_price: int = -1
			if action!="take" and args.has("unit_price"):
				var submitted: Variant = args.unit_price
				if not (submitted is int or submitted is float):
					return "单价须为 0 至 99999 的整数"
				var value: float = float(submitted)
				if not is_finite(value) or floorf(value)!=value or value<0.0 or value>IslandMarket.MAX_UNIT_PRICE:
					return "单价须为 0 至 99999 的整数"
				unit_price = int(value)
			if action=="price":
				return market.price(building,player,item,ratio,unit_price)
			return market.transfer(player,building,item,clampi(int(args.get("count",1)),1,99),ratio,action=="put",unit_price)
		"hire","order","plot","upgrade","reset_biome","supplies":
			if not _at_board(zone,p):
				return "请前往潮汐商会或招募板"
			var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
			var model: String = str(args.get("id",""))
			match action:
				"hire": return market.hire(player,model,home)
				"order":
					if zone.has("interior") and int(player.get("accepted_orders",{}).get(model,0))!=TimeManager.day:
						return "请先在委托板接取今日订单"
					var receipt: String = market.complete_order(player,model)
					if voyage_mode and receipt.begins_with("商会结算"):
						campaign.orders = int(campaign.orders)+1
					return receipt
				"plot": return market.acquire(home,player)
				"upgrade": return market.upgrade(player)
				"reset_biome": return reset_biome(model)
				"supplies": return _supplies(player,model)
		"guild_accept":
			if not _at_board(zone,p):
				return "请靠近商会委托板"
			var id: String = str(args.get("id",""))
			if not market.data.orders.has(id):
				return "该委托今天未发布"
			if not player.has("accepted_orders"):
				player.accepted_orders = {}
			player.accepted_orders[id] = TimeManager.day
			var journal: Dictionary = player.get("quest_log",{"entries":{}})
			journal.tracking = "order_%s/%d" % [id,TimeManager.day]
			player.quest_log = journal
			return "已接取并追踪 · "+str(ConfigDB.entry("npcs",id).name)
		"haggle":
			if zone.id==ZoneManager.HOME:
				return market.haggle(zone,players,player,str(args.get("id","")),str(args.get("choice","")))
		"gather":
			return _gather(player,zone,key)
		"travel":
			if voyage_mode:
				return "请到港口选择船只航线"
			if zone.portals.has(key) and p.distance_to(ZoneManager.center(tile)) < 115.0:
				return _travel(player,str(zone.portals[key]))
		"sail":
			if voyage_mode:
				return _board_ship(player,zone,str(args.get("id","")))
	return ""

func _at_board(zone: Dictionary,p: Vector2) -> bool:
	if zone.id!=ZoneManager.HOME and zone.get("interior",{}).get("theme","")!="guild":
		return false
	var capital: Dictionary = zone.get("capital",{})
	if expansion_mode and not capital.is_empty() and IslandPlayer.point(capital).distance_to(p)<132.0:
		return true
	for building: Dictionary in zone.buildings.values():
		if building.kind=="noticeboard" and IslandPlayer.point(building).distance_to(p) < 135:
			return true
	return false

func _enter_room(player: Dictionary,zone: Dictionary,id: String) -> String:
	if zone.id!=ZoneManager.HOME:
		return "请从灰帆岛的建筑门口进入"
	var site: Dictionary = Interiors.entry(zone,id)
	if site.is_empty() or IslandPlayer.point(player).distance_to(site.door)>124.0:
		return "请靠近建筑入口"
	var key: String = Interiors.room_key(site)
	var room: Dictionary = ZoneManager.zones.get(key,{})
	if room.is_empty():
		room = Interiors.layout(zone,site)
		if room.is_empty():
			return "先建好围墙、窗户和门，围出一间房"
		ZoneManager.zones[key] = room
		site.origin.room_key = key
	_enter_zone_at(player,room.id,WorldMap.spawn_point(room))
	return "进入 "+str(room.interior.title)

func _enter_zone_at(player: Dictionary,id: String,at: Vector2) -> void:
	NetworkManager.release_player_leases(str(player.id))
	_leave_seat(player)
	_cancel_field_action(player)
	player.zone = id
	player.move = [0.0,0.0]
	player.sprint = false
	IslandPlayer.move_to(player,at)
	joined_zone.emit(player.id)

func _exit_room(player: Dictionary,zone: Dictionary) -> String:
	var data: Dictionary = zone.get("interior",{})
	if data.is_empty() or IslandPlayer.point(player).distance_to(WorldMap.array_point(data.exit))>86.0:
		return "请靠近室内出口"
	var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
	var door: Vector2 = WorldMap.array_point(data["return"])
	var at: Vector2 = WorldMap.spawn_point(home)
	for offset: Vector2 in [Vector2(0,28),Vector2(32,0),Vector2(-32,0),Vector2(0,-32),Vector2.ZERO]:
		var candidate: Vector2 = door+offset
		if WorldMap.walkable(home,candidate):
			at = candidate
			break
	_enter_zone_at(player,home.id,at)
	return "返回灰帆岛"

func _occupied_room(building: Dictionary) -> bool:
	return not building.get("room_key","").is_empty() and not zone_players(str(building.room_key)).is_empty()

func _retire_room(building: Dictionary,home: Dictionary) -> void:
	var id: String = str(building.get("room_key",""))
	var area: Dictionary = ZoneManager.zones.get(id,{})
	if area.is_empty() or not area.has("interior"):
		return
	for member: Dictionary in players.values():
		if member.zone==id:
			member.zone = home.id
			IslandPlayer.move_to(member,WorldMap.spawn_point(home))
	ZoneManager.zones.erase(id)

func _ask_guild_staff(player: Dictionary,zone: Dictionary,id: String) -> String:
	var staff: Dictionary = zone.get("settlers",{}).get(id,{})
	if staff.get("role","")!="guild_staff" or IslandPlayer.point(staff).distance_to(IslandPlayer.point(player))>108.0:
		return "请走到商会人员面前"
	_pose_for_building(player,staff,"talk",1.2)
	if staff.service=="chair":
		return "商会会长：潮汐城以商铺成交和航线开拓评定声望。委托板上有今日的订单。"
	return "商会接待员：欢迎。请在右侧委托板查阅委托、交货和补给。"

func _profession_trade(player: Dictionary,zone: Dictionary,action: String,args: Dictionary) -> String:
	var id: String = str(args.get("id",""))
	var occupation: Dictionary = market.data.get("professions",{}).get(id,{})
	if occupation.is_empty():
		return "这一处货架尚未营业"
	var matching: bool = zone.id==ZoneManager.HOME or zone.get("interior",{}).get("resident","")==id
	if not matching:
		return "请到对应店铺或住民身边"
	var person: Dictionary = zone.get("settlers",{}).get(id,{})
	var near_person: bool = not person.is_empty() and IslandPlayer.point(player).distance_to(IslandPlayer.point(person))<=ProfessionShops.REACH
	var shelf: Dictionary = {}
	for fixture: Dictionary in zone.buildings.values():
		if fixture.get("npc_shop","")==id:
			shelf = fixture
			break
	var near_shelf: bool = not shelf.is_empty() and IslandPlayer.point(player).distance_to(IslandPlayer.point(shelf))<=ProfessionShops.REACH
	var rare: bool = bool(args.get("rare",false))
	if action=="profession_greet":
		return ProfessionShops.greet(occupation,str(player.id),TimeManager.day) if near_person else "请靠近这位住民打招呼"
	if (rare and not near_person) or (not rare and not near_shelf):
		return "请靠近送货的住民" if rare else "请靠近职业货架"
	return ProfessionShops.buy(occupation,player,market.account(player),str(args.get("key","")),rare,TimeManager.day)

func _supplies(player: Dictionary,id: String) -> String:
	var item: Dictionary = ConfigDB.entry("items",id)
	if item.is_empty() or not (item.category=="seed" or id in ["water","soil","berry","coal","fiber","wood","stone","hide"]):
		return "柜台没有这种补给"
	var wallet: Dictionary = market.account(player)
	var price: int = maxi(3,int(item.base_price))
	if int(wallet.gold)<price:
		return "金币不足"
	if Inventory.give(player.bag,id,1)==0:
		return "背包已满"
	wallet.gold = int(wallet.gold)-price
	return "买入 %s · −%d 金币" % [item.name,price]

func _interact(player: Dictionary,zone: Dictionary,point: Vector2,target_id: String="") -> String:
	var p: Vector2 = IslandPlayer.point(player)
	if not target_id.is_empty():
		if target_id.begins_with("resident:"):
			return _chat_with(player,zone,target_id)
		if target_id.begins_with("capital:"):
			var house: Dictionary = zone.get("town_houses",{}).get(target_id,{})
			if house.is_empty() or p.distance_to(IslandPlayer.point(house))>120.0:
				return "请走到建筑门前"
			_leave_seat(player)
			_pose_for_building(player,house,"inspect",0.9)
			var occupant: Dictionary = zone.get("settlers",{}).get(target_id,{})
			return "%s · %s的住处" % [house.name,occupant.get("name","城内住民")]
		if target_id==IslandLandmark.TARGET:
			var marker: Vector2i = IslandLandmark.tile(zone)
			var base: Vector2 = ZoneManager.center(marker)
			if marker.x<0 or player.sleeping or p.distance_to(base)>IslandLandmark.REACH:
				return "请靠近地标查看"
			_leave_seat(player)
			_pose_for_building(player,{"x":base.x,"y":base.y,"id":target_id},"inspect",0.9)
			return str(IslandLandmark.PLACES[zone.biome].detail)
		var target: Dictionary = zone.buildings.get(target_id,{})
		if target.is_empty():
			return "没有找到该设施"
		var model: Dictionary = ConfigDB.entry("buildings",target.kind)
		if model.is_empty():
			return "该设施目前无法交互"
		if BuildingUse.distance_to(model,target,point)>26.0 or BuildingUse.distance_to(model,target,p)>120.0:
			return "请靠近目标设施"
		return _use_building(player,zone,target,model)
	if p.distance_to(point)>128:
		return "请靠近目标"
	for member: Dictionary in zone_players(zone.id):
		if member.id!=player.id and float(member.downed)>0.0 and IslandPlayer.point(member).distance_to(point)<35:
			if p.distance_to(IslandPlayer.point(member))<86:
				member.downed = 0.0
				member.hp = 35.0
				return "已救起 " + str(member.name)
	for key: String in zone.drops.keys():
		var loot: Dictionary = zone.drops[key]
		if IslandPlayer.point(loot).distance_to(point)<31 and (loot.owner=="" or loot.owner==player.id):
			var amount: int = 0
			var original: Dictionary = loot.get("original",{})
			if original.has("instance_uuid"):
				var unique: String = str(original.instance_uuid)
				if not player.bag.has(unique) and player.bag.size()<Inventory.CAPACITY:
					original.erase("key")
					player.bag[unique] = original
					amount = 1
			else:
				amount = Inventory.give(player.bag,loot.item,int(loot.n),int(loot.q),rng)
			if amount==0:
				return "背包已满"
			loot.n = int(loot.n)-amount
			if int(loot.n)<=0:
				zone.drops.erase(key)
			return "拾取 %s ×%d" % [ConfigDB.entry("items",loot.item).name,amount]
	var tile: Vector2i = ZoneManager.tile_at(point)
	var key: String = ZoneManager.key(tile)
	if voyage_mode and tile==WorldMap.harbor_tile(zone):
		return "在码头选择船只航线"
	if not voyage_mode and zone.portals.has(key):
		return _travel(player,str(zone.portals[key]))
	var building: Dictionary = _near_building(zone,point,23.0)
	if not building.is_empty():
		var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
		if spec.get("kind")!="floor":
			return _use_building(player,zone,building,spec)
	if zone.props.has(key):
		return _gather(player,zone,key)
	if zone.farms.has(key):
		var crop: Dictionary = zone.farms[key]
		var model: Dictionary = ConfigDB.entry("crops",str(crop.seed))
		var operation: String = "plant" if model.is_empty() else ("harvest" if float(crop.hours)>=float(model.growth_hours) else "water")
		return _work_farm(zone,player,tile,operation)
	if not building.is_empty():
		return _use_building(player,zone,building,ConfigDB.entry("buildings",building.kind))
	return ""

func _chat_with(player: Dictionary,zone: Dictionary,id: String) -> String:
	if zone.id!=ZoneManager.HOME or player.sleeping or id.is_empty() or id.length()>75:
		return "附近没有可交谈的住民"
	_leave_seat(player)
	var citizen: Dictionary = zone.get("settlers",{}).get(id,{})
	if not citizen.is_empty():
		if IslandPlayer.point(player).distance_to(IslandPlayer.point(citizen))>108.0:
			return "请靠近这位住民"
		_pose_for_building(player,citizen,"talk",1.5)
		var voice: String = str(zone.town_houses.get(id,{}).get("name","我的住处"))
		return "%s：我平时就在%s一带，有空来坐坐。" % [citizen.name,voice]
	var caption: String = market.chat_with(zone,player,id)
	var person: Dictionary = zone.visitors.get(id,market.data.clerks.get(id,{}))
	if person.get("state","")=="attention" and IslandPlayer.point(player).distance_to(IslandPlayer.point(person))<=108:
		_pose_for_building(player,person,"talk",1.5)
	return caption

func _use_building(player: Dictionary,zone: Dictionary,building: Dictionary,spec: Dictionary) -> String:
	var profile: Dictionary = BuildingUse.profile(spec)
	if profile.is_empty():
		return "该设施目前无法交互"
	var effect: String = profile.effect
	if player.sleeping and effect!="sleep":
		return "先起床再使用设施"
	if spec.kind in ["station","counter","shelf","storage"] and not market.allowed(building,player):
		return "你没有使用这处商业设施的权限"
	var caption: String = profile.detail
	var pose: String = profile.pose
	var previous_tool: int = int(player.get("action_seq",0))
	var base: Vector2 = IslandPlayer.point(building)
	var tile: Vector2i = ZoneManager.tile_at(base)
	if player.has("seat_site") and effect!="seat":
		_leave_seat(player)
	match effect:
		"hinge":
			if bool(building.open) and _door_occupied(zone,tile):
				return "先等人通过门洞"
			building.open = not bool(building.open)
			caption = "门已打开" if building.open else "门已关上"
		"sleep":
			if expansion_mode:
				var now: float = float(TimeManager.day)*1440.0+float(TimeManager.elapsed)
				if now<float(player.get("rest_ready",0.0)):
					return "你刚刚休息过"
				player.rest_ready = now+90.0
				player.stamina = minf(float(player.stamina_cap),float(player.stamina)+30.0)
				_mark_building_used(zone,building,"sleep",2.2)
				_pose_for_building(player,building,"operate",2.2)
				return "在床边歇息，体力已恢复"
			player.sleeping = not bool(player.sleeping)
			if player.sleeping:
				TimeManager.ready_leases[player.id] = true
				caption = "已准备入睡"
			else:
				TimeManager.ready_leases.erase(player.id)
				caption = "已起床"
				pose = "idle"
		"flame":
			building.lit = not BuildingUse.is_lit(building)
			caption = "点亮了%s" % spec.name if building.lit else "熄灭了%s" % spec.name
		"shutter":
			building.shutters_open = not bool(building.get("shutters_open",false))
			caption = "推开了%s" % spec.name if building.shutters_open else "合上了%s" % spec.name
		"water":
			building.flowing = not BuildingUse.has_flow(building)
			caption = "打开了喷泉水阀" if building.flowing else "关上了喷泉水阀"
		"seat":
			caption = _take_seat(player,zone,building)
			if player.get("seat_site","")!=building.id:
				pose = "idle"
		"garden":
			caption = _tend_facility(player,zone,tile,spec)
		"masonry","defense":
			caption = "%s · 耐久 %d/%d" % [spec.name,roundi(float(building.hp)),roundi(Construction.max_hp(building))]
			if effect=="defense" and float(building.get("cooldown",0))>0:
				caption += " · 装填中"
		"dial":
			caption = "%s · %s" % [spec.name,TimeManager.clock()]
		"storage":
			if spec.kind=="storage":
				caption = "%s · %d 组物品" % [spec.name,building.storage.size()]
		"work":
			if building.has("job"):
				caption = "%s · %s" % [spec.name,"加工中" if float(building.job.seconds)>0 else "可领取成品"]
		"commerce":
			if spec.kind=="shelf":
				caption = "%s · %d 组货品" % [spec.name,building.goods.size()]
	_mark_building_used(zone,building,effect,float(profile.duration))
	if int(player.get("action_seq",0))==previous_tool:
		_pose_for_building(player,building,pose,minf(1.65,float(profile.duration)))
	return caption if not caption.is_empty() else BuildingUse.prompt(spec,building,str(player.id))

func _mark_building_used(zone: Dictionary,building: Dictionary,effect: String,duration: float) -> void:
	use_serial += 1
	building.use_serial = use_serial
	building.use_kind = effect
	building.use_left = duration
	building.use_span = duration
	building_uses["%s|%s" % [zone.id,building.id]] = {"building":building,"left":duration}

func _tick_building_uses(delta: float) -> void:
	for key: String in building_uses.keys():
		var use: Dictionary = building_uses[key]
		use.left = float(use.left)-delta
		if float(use.left)>0.0:
			continue
		_clear_building_use(use.building)
		building_uses.erase(key)

func _clear_building_use(building: Dictionary) -> void:
	for field: String in ["use_serial","use_kind","use_left","use_span"]:
		building.erase(field)

func _pose_for_building(player: Dictionary,building: Dictionary,pose: String,duration: float) -> void:
	var direction: Vector2 = (IslandPlayer.point(building)-IslandPlayer.point(player)).normalized()
	if pose=="sit":
		direction = [Vector2.DOWN,Vector2.LEFT,Vector2.UP,Vector2.RIGHT][posmod(int(building.rot),4)]
	if not direction.is_zero_approx():
		player.dx = direction.x
		player.dy = direction.y
		if absf(direction.x)>0.05:
			player.facing = 1 if direction.x>0.0 else -1
	player.use_target = str(building.id)
	player.action = pose
	player.action_left = duration if pose!="idle" else 0.0

func _door_occupied(zone: Dictionary,tile: Vector2i) -> bool:
	var actors: Array = zone_players(zone.id)+zone.visitors.values()
	if zone.id==ZoneManager.HOME:
		actors.append_array(market.data.clerks.values())
	for member: Dictionary in actors:
		if ZoneManager.tile_at(IslandPlayer.point(member))==tile:
			return true
	return false

func _take_seat(player: Dictionary,zone: Dictionary,building: Dictionary) -> String:
	if player.get("seat_site","")==building.id:
		_leave_seat(player)
		return "起身"
	if not str(building.get("seated_by","")).is_empty():
		return "这个位置已有住客"
	var seat: Vector2 = BuildingUse.seat_point(building)
	if IslandPlayer.point(player).distance_to(seat)>48.0 or not WorldMap.walkable(zone,seat):
		return "走近一些再坐下"
	_leave_seat(player)
	building.seated_by = str(player.id)
	player.seat_site = str(building.id)
	player.move = [0.0,0.0]
	player.sprint = false
	IslandPlayer.move_to(player,seat)
	return "坐下来歇一歇"

func _leave_seat(player: Dictionary) -> void:
	if not player.has("seat_site"):
		return
	var zone: Dictionary = ZoneManager.zones.get(str(player.zone),{})
	var building: Dictionary = zone.get("buildings",{}).get(str(player.seat_site),{})
	if building.get("seated_by","")==player.id:
		building.erase("seated_by")
	player.erase("seat_site")
	player.erase("use_target")
	player.action = "idle"
	player.action_left = 0.0

func _tend_facility(player: Dictionary,zone: Dictionary,tile: Vector2i,spec: Dictionary) -> String:
	var cell: Dictionary = zone.farms.get(ZoneManager.key(tile),{})
	var planted: Dictionary = ConfigDB.entry("crops",str(cell.get("seed","")))
	if not planted.is_empty():
		var harvestable: bool = float(cell.hours)>=float(planted.growth_hours)
		return _work_farm(zone,player,tile,"harvest" if harvestable else "water")
	var seed: String = str(player.seed)
	var desired: Dictionary = ConfigDB.entry("crops",seed)
	if not _fits_facility(desired,spec) or Inventory.count(player.bag,str(desired.seed_item_id))==0:
		desired = {}
		for crop: Dictionary in ConfigDB.rows("crops"):
			if _fits_facility(crop,spec) and Inventory.count(player.bag,str(crop.seed_item_id))>0:
				desired = crop
				break
	if desired.is_empty():
		return "%s · 等待投入可用的种子或种群" % spec.name
	player.seed = desired.id
	var result: String = _work_farm(zone,player,tile,"plant")
	player.seed = seed
	return result

func _fits_facility(crop: Dictionary,spec: Dictionary) -> bool:
	return not crop.is_empty() and (crop.facility==spec.facility if crop.husbandry else spec.facility=="garden")

func _near_building(zone: Dictionary, point: Vector2, distance: float) -> Dictionary:
	var selected: Dictionary = {}
	for b: Dictionary in zone.buildings.values():
		var gap: float = point.distance_to(IslandPlayer.point(b))
		if gap<distance:
			distance = gap
			selected = b
	return selected

func _start_tool(player: Dictionary, point: Vector2, kind: String, item: String, tempo: float=1.0) -> float:
	_leave_seat(player)
	var aim: Vector2 = IslandPlayer.point(player).direction_to(point)
	if not aim.is_zero_approx():
		player.dx = aim.x
		player.dy = aim.y
		if absf(aim.x)>0.05:
			player.facing = -1 if aim.x<0 else 1
	var span: float = float(TOOL_SPANS[kind])/clampf(tempo,0.75,1.36)
	player.action = "tool"
	player.action_left = span
	player.action_span = span
	player.action_seq = int(player.get("action_seq",0))+1
	player.tool_kind = kind
	player.tool_target_x = point.x
	player.tool_target_y = point.y
	player.actor_item = item
	return span*HeroToolMotion.contact_time(kind)

func _clear_tool(player: Dictionary) -> void:
	for field: String in ["action_span","tool_kind","tool_target_x","tool_target_y","actor_item"]:
		player.erase(field)

func _cancel_field_action(player: Dictionary) -> void:
	player.erase("strike")
	player.erase("gather_job")
	player.erase("eat_job")
	_clear_tool(player)
	_clear_contact(player)
	for field: String in ["combat_span","combat_windup","combat_heavy","attack_mode","attack_item","combat_aim_x","combat_aim_y"]:
		player.erase(field)
	if player.get("action","") in ["tool","attack","eat"]:
		player.action = "idle"
		player.action_left = 0.0

func _clear_contact(player: Dictionary) -> void:
	for field: String in ["contact_left","contact_kind","contact_seq"]:
		player.erase(field)

func _work_farm(zone: Dictionary,player: Dictionary,tile: Vector2i,action: String) -> String:
	if float(player.action_left)>0.0 and player.action in ["tool","attack","roll","eat"] and expansion_mode:
		return ""
	var key: String = ZoneManager.key(tile)
	var before: Dictionary = zone.farms.get(key,{})
	var reserved: String = Construction.public_ground_error(zone,tile)
	if not reserved.is_empty():
		return reserved
	if action in ["till","plant"] and str(before.get("seed","")).is_empty():
		var violation: String = Construction.plot_build_error(zone,player,market.data.plots,[tile])
		if not violation.is_empty():
			return violation
	if player.has("held_slot"):
		var held: Dictionary = Inventory.held(player)
		var crop: Dictionary = ConfigDB.entry("crops",str(player.seed if action=="plant" else before.get("seed","")))
		if action=="plant" and str(held.get("id",""))!=str(crop.get("seed_item_id","")):
			return "请选中要播种的种子或种群"
		if action=="plant" and before.is_empty() and not crop.get("husbandry",false):
			return "请先用锄头耕地，再换成种子"
		if action in ["till","harvest"] and not crop.get("husbandry",false) and Inventory.held_tool(player,"hoe").is_empty():
			return "请选中锄头"
		if action=="water" and Inventory.held_tool(player,"can").is_empty():
			return "请选中浇水壶"
		if action=="fertilize" and held.get("id","")!="soil":
			return "请选中腐殖肥"
	var old_seed: String = str(before.get("seed",""))
	var old_fertility: float = float(before.get("fertility",0.0))
	var old_stamina: float = float(player.stamina)
	var result: String = IslandFarm.operate(zone,player,tile,action,rng)
	var after: Dictionary = zone.farms.get(key,{})
	if after.is_empty():
		return result
	var model: Dictionary = ConfigDB.entry("crops",str(player.seed))
	var tool: String = str(Inventory.held_tool(player,"hoe").get("id","starter_hoe"))
	var point: Vector2 = ZoneManager.center(tile)
	match action:
		"till":
			if before.is_empty():
				_start_tool(player,point,"hoe",tool)
		"plant":
			if old_seed.is_empty() and not str(after.seed).is_empty():
				if before.is_empty() and not bool(model.get("husbandry",false)):
					_start_tool(player,point,"till_plant",tool)
				else:
					_start_tool(player,point,"plant",str(model.get("seed_item_id","seed_wheat")))
		"water":
			if float(player.stamina)<old_stamina:
				_start_tool(player,point,"water",str(Inventory.held_tool(player,"can").get("id","bronze_can")))
		"fertilize":
			if float(after.fertility)>old_fertility:
				_start_tool(player,point,"fertilize","soil")
		"harvest":
			if not old_seed.is_empty() and str(after.seed).is_empty():
				var crop: Dictionary = ConfigDB.entry("crops",old_seed)
				if crop.get("husbandry",false):
					_start_tool(player,point,"hand","")
				else:
					var contact: float = _start_tool(player,point,"harvest",tool)
					FieldOutcome.put(zone,"crop:"+key,{"type":"crop","key":key,"kind":old_seed,
						"x":point.x,"y":point.y,"collapse":false},contact,0.46)
	return result

func _gather(player: Dictionary,zone: Dictionary,key: String) -> String:
	if float(player.action_left)>0.0 and player.action in ["tool","attack","roll","eat"]:
		return ""
	var prop: Dictionary = zone.props.get(key,{})
	if prop.is_empty():
		return "请靠近可采集资源"
	var contact: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
	var reach: float = 66.0 if prop.kind in ["tree","rock"] else 46.0
	if contact.distance_to(IslandPlayer.point(player))>reach:
		return "请靠近可采集资源"
	var role: String = "axe" if prop.kind=="tree" else ("pick" if prop.kind=="rock" else "hoe")
	var tool: Dictionary = Inventory.held_tool(player,role)
	if player.has("held_slot") and role in ["axe","pick"] and tool.is_empty():
		return "请选中斧头" if role=="axe" else "请选中矿镐"
	if player.has("held_slot") and role=="hoe" and not Inventory.held(player).is_empty():
		return "空手才能采摘 · 按 ` 收起手持物"
	var model: Dictionary = ConfigDB.entry("items",str(tool.get("id","")))
	var stats: Dictionary = model.get("stats",{})
	var cost: float = 0.0 if prop.kind=="bush" and prop.id=="berry" else float(stats.get("stamina_cost",2))*(1.0+clampf(IslandGear.modifier(tool,"cost"),-0.45,0.3))
	if cost>0.0 and not Survival.spend(player,cost):
		return "体力不足"
	var swing: String = role if role in ["axe","pick"] else "hand"
	var delay: float = _start_tool(player,contact,swing,str(tool.get("id","starter_"+role)) if swing!="hand" else "",1.0+IslandGear.modifier(tool,"speed"))
	player.gather_job = {"zone":zone.id,"key":key,"resource":prop.id,"kind":prop.kind,"wait":delay,"reach":reach,
		"sequence":player.action_seq,"power":maxi(1,floori(float(stats.get("mining",1))*0.7*IslandGear.upgrade_power(tool)*(1.0+IslandGear.modifier(tool,"power")))),"tier":int(tool.get("q",0)),
		"yield":IslandGear.modifier(tool,"yield")+IslandGear.attuned(player,"yield"),"quality":IslandGear.modifier(tool,"quality")+IslandGear.attuned(player,"quality")}
	return ""

func _resolve_gather(player: Dictionary,zone: Dictionary,delta: float) -> void:
	if not player.has("gather_job"):
		return
	var job: Dictionary = player.gather_job
	if str(job.zone)!=str(zone.id) or int(job.sequence)!=int(player.action_seq) or player.sleeping or float(player.downed)>0.0:
		player.erase("gather_job")
		return
	var delay: float = float(job.wait)
	job.wait = delay-delta
	if float(job.wait)>0.001:
		return
	player.erase("gather_job")
	var key: String = str(job.key)
	var prop: Dictionary = zone.props.get(key,{})
	var contact: Vector2 = ZoneManager.center(ZoneManager.unkey(key))
	if prop.is_empty() or prop.id!=job.resource or prop.kind!=job.kind or contact.distance_to(IslandPlayer.point(player))>float(job.reach):
		return
	IslandCombat.mark_contact(player,str(player.get("tool_kind","hand")))
	prop.hp = maxi(0,int(prop.hp)-int(job.power))
	var result: String = ""
	var felled: bool = false
	if int(prop.hp)==0:
		var item: Dictionary = ConfigDB.entry("items",prop.id)
		var q: int = QualityTier.gathered(int(job.tier),0.1+float(job.get("quality",0)),0.0,rng)
		var amount: int = rng.randi_range(2,4) if prop.kind in ["tree","rock"] else rng.randi_range(1,3)
		if prop.get("food_patch",false):
			amount = rng.randi_range(3,5)
		amount = maxi(1,roundi(amount*(1.0+float(job.get("yield",0)))))
		var received: int = Inventory.give(player.bag,prop.id,amount,q,rng)
		felled = received>0
		if felled:
			zone.props.erase(key)
			result = "采集 %s ×%d · %s" % [item.name,received,QualityTier.NAMES[q]]
		else:
			result = "背包已满"
	WorldMap.remember_prop(zone,key,{} if felled else prop)
	var away: Vector2 = contact-IslandPlayer.point(player)
	var side: int = -1 if away.x < -0.8 else 1
	if absf(away.x)<=0.8:
		side = -1 if posmod(key.hash(),2)==0 else 1
	var span: float = (1.47 if prop.kind=="tree" else 0.88) if felled else 0.28
	FieldOutcome.put(zone,"prop:"+key,{"type":"prop","key":key,"kind":prop.kind,"x":contact.x,"y":contact.y,
		"resource":prop.id,"side":side,"collapse":felled},clampf(delay,0.0,delta),span)
	if not result.is_empty():
		message.emit(player.id,result)

func _use_item(player: Dictionary,key: String,salvage: bool) -> String:
	if not player.bag.has(key):
		return "背包没有该物品"
	var row: Dictionary = player.bag[key]
	var item: Dictionary = ConfigDB.entry("items",row.id)
	if salvage and not row.affixes.is_empty():
		var quality: int = int(row.q)
		var amount: int = row.affixes.size()+1
		Inventory.remove(player.bag,key,1)
		Inventory.give(player.bag,"dust",amount,quality)
		return "已拆解为强化粉尘"
	if item.category=="consumable":
		if expansion_mode:
			if float(player.action_left)>0.0 and player.action in ["eat","tool","roll","attack"]:
				return ""
			_leave_seat(player)
			IslandPlayer.start_eating(player,str(row.id))
			player.eat_job = {"key":key,"item":row.id,"wait":IslandPlayer.EAT_SPAN*0.56}
			return ""
		Survival.eat(player,item.stats,int(row.q))
		Inventory.remove(player.bag,key,1)
		return "食用 " + str(item.name)
	if expansion_mode and not str(item.get("blueprint_type","")).is_empty():
		return IslandGear.study(player,key,unlocks)
	if item.category in ["weapon","armor","tool","accessory","gear"]:
		if expansion_mode:
			var role: String = IslandGear.slot(item)
			if role in IslandGear.WEARABLE_SLOTS:
				if player.equipment.get(role,"")==key:
					player.equipment.erase(role)
					return "已卸下 "+str(item.name)
				player.equipment[role] = key
				return "已穿戴 "+str(item.name)
			return Inventory.title(row)
		var slot: String = "weapon" if item.category=="weapon" else str(item.tags.back())
		player.equipment[slot] = key
		return "已装备 " + str(item.name)
	if item.category=="seed":
		return _select_seed(player,str(row.id))
	return Inventory.title(row)

func _select_seed(player: Dictionary,id: String) -> String:
	for crop: Dictionary in ConfigDB.rows("crops"):
		if crop.seed_item_id==id:
			player.seed = crop.id
			return "已选择播种 " + str(ConfigDB.entry("items",crop.harvest_item_id).name)
	return ""

func _resolve_meal(player: Dictionary,delta: float) -> void:
	if not player.has("eat_job"):
		return
	if player.action!="eat" or float(player.downed)>0.0:
		player.erase("eat_job")
		return
	var job: Dictionary = player.eat_job
	job.wait = float(job.wait)-delta
	if float(job.wait)>0.0:
		return
	player.erase("eat_job")
	var row: Dictionary = player.bag.get(job.key,{})
	if row.is_empty() or row.id!=job.item:
		return
	var food: Dictionary = ConfigDB.entry("items",str(row.id))
	var remaining: float = float(player.action_left)
	Survival.eat(player,food.stats,int(row.q))
	player.action_left = remaining
	Inventory.remove(player.bag,str(job.key),1)
	IslandCombat.mark_contact(player,"eat")
	message.emit(player.id,"食用 "+str(food.name))

func _register_harbor(zone: Dictionary) -> void:
	WorldMap.register_legacy_harbor(zone)

func _board_ship(player: Dictionary,zone: Dictionary,destination: String) -> String:
	var harbor: Array = zone.get("harbor",[])
	if harbor.size()!=2 or IslandPlayer.point(player).distance_to(ZoneManager.center(Vector2i(int(harbor[0]),int(harbor[1]))))>115.0:
		return "请靠近码头"
	if zone.id==ZoneManager.HOME:
		if VoyageCampaign.ROUTES.find(destination)<0:
			return "请选择有效目的地"
		if not VoyageCampaign.route_open(campaign,unlocks,destination):
			return VoyageCampaign.requirement(VoyageCampaign.ROUTES.find(destination)+2)
	elif destination!=ZoneManager.HOME:
		return "此码头只开往灰帆岛"
	_leave_seat(player)
	_cancel_field_action(player)
	NetworkManager.release_player_leases(str(player.id))
	player.move = [0.0,0.0]
	player.sprint = false
	player.voyage_trip = {"destination":destination,"left":VOYAGE_SECONDS}
	prepare_biome(destination)
	return "已登船"

func _advance_voyage(player: Dictionary,delta: float) -> bool:
	var trip: Dictionary = player.voyage_trip
	trip.left = maxf(0.0,float(trip.left)-delta)
	if trip.left>0.0:
		return true
	var target: String = str(trip.destination)
	if target!=ZoneManager.HOME and not ZoneManager.zones.has("biome_%s_1" % target):
		prepare_biome(target)
		if zone_worker!=null:
			return true
	player.erase("voyage_trip")
	var arrival: String = _travel(player,target,true)
	message.emit(player.id,arrival)
	return false

func _travel(player: Dictionary, target: String,land_at_harbor: bool=false) -> String:
	var id: String = ZoneManager.HOME if target==ZoneManager.HOME else "biome_%s_1" % target
	if target!=ZoneManager.HOME:
		var biome: Dictionary = ConfigDB.entry("biomes",target)
		if biome.is_empty():
			return "无人知晓的区域"
		if biome.unlock_key_item!=null and not unlocks.has(biome.unlock_key_item):
			return "需要上一座岛的领主通行印"
		if not ZoneManager.zones.has(id):
			_finish_zone_work(zone_work_id==target)
			var created: Dictionary = prepared_zone if prepared_zone.get("id","")==id and int(prepared_zone.generated_day)==TimeManager.day else {}
			if created.is_empty():
				created = WorldMap.generate(target,seed_value,0,TimeManager.day,expanded_maps,voyage_mode,rules.map_scale)
			else:
				prepared_zone = {}
			if voyage_mode:
				_register_harbor(created)
			_populate_region(created)
			ZoneManager.zones[id] = created
	NetworkManager.release_player_leases(str(player.id))
	_leave_seat(player)
	player.erase("voyage_trip")
	player.zone = id
	player.move = [0.0,0.0]
	_cancel_field_action(player)
	var island: Dictionary = ZoneManager.zones[id]
	var spawn: Vector2 = WorldMap.spawn_point(island)
	var harbor: Array = island.get("harbor",[])
	if land_at_harbor and harbor.size()==2:
		spawn = ZoneManager.center(Vector2i(int(harbor[0]),int(harbor[1])))
	IslandPlayer.move_to(player,spawn)
	WorldMap.stream(island,_stream_points(island,zone_players(id)))
	joined_zone.emit(player.id)
	return "抵达 " + ("家园岛" if target==ZoneManager.HOME else str(ConfigDB.entry("biomes",target).name))

func prepare_biome(biome: String) -> void:
	if not running or biome==ZoneManager.HOME or ConfigDB.entry("biomes",biome).is_empty():
		return
	var id: String = "biome_%s_1" % biome
	_finish_zone_work()
	if zone_worker!=null or ZoneManager.zones.has(id) or prepared_zone.get("id","")==id:
		return
	zone_worker = Thread.new()
	zone_work_id = biome
	var error: Error = zone_worker.start(WorldMap.generate.bind(biome,seed_value,0,TimeManager.day,expanded_maps,voyage_mode,rules.map_scale),Thread.PRIORITY_LOW)
	if error!=OK:
		zone_worker = null
		zone_work_id = ""

func _finish_zone_work(wait: bool=false) -> void:
	if zone_worker!=null and (wait or not zone_worker.is_alive()):
		prepared_zone = zone_worker.wait_to_finish()
		zone_worker = null
		zone_work_id = ""

func _exit_tree() -> void:
	_finish_zone_work(true)

func reset_biome(id: String) -> String:
	var key: String = "biome_%s_1" % id
	if not ZoneManager.zones.has(key):
		return "该岛尚未探索"
	if not zone_players(key).is_empty():
		return "请等所有玩家离岛"
	var cycle: int = int(ZoneManager.zones[key].cycle)+1
	var zone: Dictionary = WorldMap.generate(id,seed_value,cycle,TimeManager.day,expanded_maps,voyage_mode,rules.map_scale)
	if voyage_mode:
		_register_harbor(zone)
	_populate_region(zone)
	ZoneManager.zones[key] = zone
	for player: Dictionary in players.values():
		if player.zone==key:
			IslandPlayer.move_to(player,WorldMap.spawn_point(zone))
	return "已重置 " + str(ConfigDB.entry("biomes",id).name)

func _populate_region(zone: Dictionary) -> void:
	if zone.has("wide"):
		var biome: Dictionary = ConfigDB.entry("biomes",zone.biome)
		combat.create_enemy(zone,str(biome.boss_id),ZoneManager.center(WorldMap.boss_tile(zone)))
	else:
		combat.populate(zone,seed_value)

func _defeated(biome: String,_point: Vector2) -> void:
	unlocks["key_" + biome] = true
	EventBus.notice.emit("领主已击败 · " + str(ConfigDB.entry("biomes",biome).name))
	if biome=="void":
		EventBus.notice.emit("星港核心已找到 · 商路贯通六界！")

func _damage(player: Dictionary, amount: float) -> void:
	if float(player.roll_left)>0.0 or float(player.downed)>0.0 or player.sleeping:
		return
	var armor: float = 0.0
	for slot: String in (["hood","coat","boots"] if not expansion_mode else []):
		var worn: Dictionary = Inventory.tool(player,slot)
		if not worn.is_empty():
			var protection: float = float(ConfigDB.entry("items",worn.id).stats.armor)*QualityTier.power(int(worn.q))
			for id: String in worn.affixes:
				protection *= 1.0+float(ConfigDB.entry("affixes",id).stat_modifiers.get("armor",0.0))
			armor += protection
	if expansion_mode:
		armor = IslandGear.protection(player)
		amount *= 1.0-clampf(IslandGear.attuned(player,"resist"),-0.4,0.55)
	player.hp = maxf(0.0,float(player.hp)-maxf(1.0,amount-armor*0.55))
	player.flash = 0.15
	player.regen_delay = 1.0
	if float(player.hp)>0.0:
		return
	_leave_seat(player)
	_cancel_field_action(player)
	if rules.death_penalty==WorldRulesConfig.Death.DOWNED_RESCUE and online.size()>1:
		player.downed = 30.0
		player.action = "downed"
		message.emit(player.id,"倒地 · 队友在 30 秒内可救援")
	else:
		var penalty: int = WorldRulesConfig.Death.DROP_GOLD_10 if rules.death_penalty==WorldRulesConfig.Death.DOWNED_RESCUE else rules.death_penalty
		_respawn(player,penalty)

func _respawn(player: Dictionary,penalty: int) -> void:
	var wallet: Dictionary = market.account(player)
	if penalty==WorldRulesConfig.Death.DROP_GOLD_10:
		wallet.gold = int(floor(float(wallet.gold)*0.9))
	if penalty==WorldRulesConfig.Death.DROP_UNBOUND_ITEMS:
		var zone: Dictionary = ZoneManager.zones[player.zone]
		for key: String in player.bag.keys():
			var row: Dictionary = player.bag[key]
			var tags: Array = ConfigDB.entry("items",row.id).tags
			if "bound" not in tags and not str(row.id).begins_with("starter_"):
				combat.spawn_loot(zone,row.id,int(row.n),int(row.q),IslandPlayer.point(player),str(player.id),row.duplicate(true))
				player.bag.erase(key)
				for slot: String in player.equipment.keys():
					if player.equipment[slot]==key:
						player.equipment.erase(slot)
	_travel(player,ZoneManager.HOME)
	player.hp = player.max_hp
	player.stamina = player.stamina_cap
	player.hunger = maxf(float(player.hunger),25.0)
	player.downed = 0.0
	message.emit(player.id,"已返回家园")

func _new_day(day: int,forced: bool) -> void:
	if not running:
		return
	for uuid: String in online:
		var p: Dictionary = players[uuid]
		_leave_seat(p)
		if forced and not p.sleeping and p.zone!=ZoneManager.HOME:
			_travel(p,ZoneManager.HOME)
		p.stamina_cap = 75.0 if forced and not p.sleeping else 100.0
		p.stamina = p.stamina_cap
		p.hp = minf(float(p.max_hp),float(p.hp)+22.0)
		p.sleeping = false
		p.downed = 0.0
		_cancel_field_action(p)
	_renew_home_food(day)
	if expansion_mode:
		var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
		var buildings_before: int = home.get("town_houses",{}).size()
		IslandSettlement.new_day(home,day)
		if home.get("town_houses",{}).size()!=buildings_before:
			WorldMap.refresh_chart(home)
	market.new_day(day,players)
	if rules.dungeon_reset_days>0:
		for zone: Dictionary in ZoneManager.zones.values():
			if zone.id!=ZoneManager.HOME and not zone.has("interior") and day-int(zone.generated_day)>=rules.dungeon_reset_days:
				reset_biome(str(zone.biome))
	_queue_autosave()

func _renew_home_food(day: int) -> void:
	var home: Dictionary = ZoneManager.zones[ZoneManager.HOME]
	for point: Vector2 in WorldMap.renew_home_food(home,day):
		var animal: Dictionary = combat.create_enemy(home,"hare",point,0.38)
		animal.wild_game = true

func save() -> Error:
	if not running:
		return ERR_UNCONFIGURED
	return SaveManager.write_world(_save_snapshot(),active_slot)

func _queue_autosave() -> void:
	if running:
		SaveManager.queue_world(_save_snapshot(),active_slot)

func _save_snapshot() -> Dictionary:
	var saved_zones: Dictionary = ZoneManager.zones.duplicate()
	for id: String in saved_zones.keys():
		if saved_zones[id].has("outcomes") or saved_zones[id].has("wide") or saved_zones[id].has("field_visitors"):
			var persisted: Dictionary = saved_zones[id].duplicate()
			persisted.erase("outcomes")
			persisted.erase("field_visitors")
			if persisted.has("wide"):
				persisted.props = {}
				persisted.erase("stream_chunks")
				persisted.erase("wildlife_live")
				var enemies: Dictionary = {}
				for key: String in persisted.enemies:
					if not persisted.enemies[key].get("streamed",false):
						enemies[key] = persisted.enemies[key]
				persisted.enemies = enemies
			saved_zones[id] = persisted
	var merchant_save: Dictionary = merchant.duplicate()
	merchant_save.erase("path")
	return {"rules":rules.to_dict(),"seed":seed_value,"clock":TimeManager.serialize(),"slot_title":slot_title,
		"players":players,"zones":saved_zones,"unlocks":unlocks,"market":market.data,"raid":raid.state,"campaign":campaign,
		"serial":combat.serial,"rng_state":str(rng.state),"expansion":expansion_mode,"merchant":merchant_save}
