extends Node

const GAME_PORT: int = 41235
const DISCOVERY_PORT: int = 41234
const MAX_PLAYERS: int = 8
const VERSION: String = "1.18.0"
const SNAPSHOT_CHUNK_SIZE: int = 1160
const MAX_SNAPSHOT_CHUNKS: int = 128

signal snapshot_received(data: Dictionary)
signal lobby_changed
signal notified(text: String)
signal lock_result(container: String, granted: bool)
signal remote_pause
signal clients_ready

var enet: ENetMultiplayerPeer
var host: bool = false
var listener: PacketPeerUDP
var beacon: PacketPeerUDP
var game_port: int = GAME_PORT
var broadcast_port: int = DISCOVERY_PORT
var room_name: String = "灰帆岛"
var player_name: String = "岛主"
var secret: String = ""
var local_id: String = ""
var rooms: Dictionary = {}
var peers: Dictionary = {}
var leases: Dictionary = {}
var known_zone: Dictionary = {}
var known_map: Dictionary = {}
var map_signatures: Dictionary = {}
var zone_packets: Dictionary = {}
var known_inventory: Dictionary = {}
var input_at: Dictionary = {}
var command_at: Dictionary = {}
var session: Node
var tick_elapsed: float = 0.0
var ping_elapsed: float = 0.0
var client_zone: Dictionary = {}
var client_private: Dictionary = {}
var snapshot_sequence: int = -1
var snapshot_next_chunk: int = 0
var snapshot_parts: PackedByteArray = PackedByteArray()
var client_wait: float = 0.0
var frame_number: int = 0

func _ready() -> void:
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(func() -> void: _lost("无法连接房间，请检查主机 IP 和端口"))
	multiplayer.server_disconnected.connect(func() -> void: _lost("房主已关闭房间或离线"))
	multiplayer.peer_disconnected.connect(_departed)
	EventBus.notice.connect(_zone_notice)
	EventBus.clock_warning.connect(_zone_notice)

func attach(world: Node, profile: String, display_name: String) -> void:
	if is_instance_valid(session) and session.message.is_connected(_private_message):
		session.message.disconnect(_private_message)
	session = world
	secret = profile
	local_id = profile.sha256_text().left(32)
	player_name = display_name.strip_edges().left(18)
	if player_name.is_empty():
		player_name = "远行客"
	session.message.connect(_private_message)

func start_discovery(port: int = DISCOVERY_PORT) -> Error:
	if listener != null and listener.is_bound() and broadcast_port == port:
		return OK
	stop_discovery()
	listener = PacketPeerUDP.new()
	broadcast_port = port
	var result: Error = listener.bind(port,"*")
	if result != OK:
		listener = null
	return result

func stop_discovery() -> void:
	if listener != null:
		listener.close()
	listener = null
	rooms.clear()

func host_game(port: int = GAME_PORT, room: String = "灰帆岛", discovery: int = DISCOVERY_PORT) -> Error:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_server(port,MAX_PLAYERS-1)
	if error != OK:
		return error
	stop_discovery()
	game_port = port
	broadcast_port = discovery
	room_name = room.strip_edges().left(36)
	if room_name.is_empty():
		room_name = "灰帆岛"
	enet = peer
	multiplayer.multiplayer_peer = peer
	host = true
	peers[1] = local_id
	beacon = PacketPeerUDP.new()
	beacon.set_broadcast_enabled(true)
	beacon.set_dest_address("255.255.255.255",broadcast_port)
	ping_elapsed = 1.0
	return OK

func join_game(address: String, port: int = GAME_PORT) -> Error:
	if address.strip_edges().is_empty():
		return ERR_INVALID_PARAMETER
	stop_discovery()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: Error = peer.create_client(address,port)
	if error == OK:
		enet = peer
		multiplayer.multiplayer_peer = peer
		host = false
		client_wait = 9.0
	return error

func disconnect_game() -> void:
	var prior: ENetMultiplayerPeer = enet
	enet = null
	host = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if prior != null:
		prior.close()
	if beacon != null:
		beacon.close()
	beacon = null
	peers.clear()
	leases.clear()
	known_zone.clear()
	known_map.clear()
	known_inventory.clear()
	input_at.clear()
	command_at.clear()
	client_zone.clear()
	client_private.clear()
	snapshot_sequence = -1
	snapshot_next_chunk = 0
	snapshot_parts.clear()
	client_wait = 0.0
	frame_number = 0

func _process(delta: float) -> void:
	_discover()
	if client_wait>0.0:
		client_wait -= delta
		if client_wait<=0.0:
			_lost("连接超时")
	if not host or not is_instance_valid(session) or not session.running:
		return
	ping_elapsed += delta
	if ping_elapsed >= 1.0:
		ping_elapsed -= 1.0
		var announcement: Dictionary = {"room_name":room_name,"host_name":player_name,"player_count":peers.size(),
			"max_players":MAX_PLAYERS,"day":TimeManager.day,"economy_mode":session.rules.economy_mode,
			"version":VERSION,"port":game_port}
		if beacon != null:
			beacon.put_packet(JSON.stringify(announcement).to_utf8_buffer())
	_prune()
	tick_elapsed += delta
	if tick_elapsed>=0.05:
		tick_elapsed = fmod(tick_elapsed,0.05)
		frame_number += 1
		map_signatures.clear()
		zone_packets.clear()
		for peer_id: int in peers:
			if peer_id!=1 and _peer_connected(peer_id):
				_send_view(peer_id,peers[peer_id])

func _discover() -> void:
	if listener == null:
		return
	var updated: bool = false
	var ticks: int = Time.get_ticks_msec()
	for index: int in range(mini(listener.get_available_packet_count(),30)):
		var packet: PackedByteArray = listener.get_packet()
		if packet.size()>2048:
			continue
		var details: Variant = JSON.parse_string(packet.get_string_from_utf8())
		if not details is Dictionary or details.get("version","")!=VERSION or not details.has("room_name"):
			continue
		var address: String = listener.get_packet_ip()
		var port: int = clampi(int(details.get("port", GAME_PORT)),1024,65535)
		var key: String = "%s:%d" % [address,port]
		details = {"room_name":str(details.room_name).left(36),"host_name":str(details.get("host_name","")).left(18),
			"player_count":clampi(int(details.get("player_count",1)),1,8),"day":maxi(1,int(details.get("day",1))),
			"economy_mode":clampi(int(details.get("economy_mode",0)),0,1),"address":address,"port":port,"tick":ticks}
		updated = updated or not rooms.has(key) or int(rooms[key].player_count)!=int(details.player_count) or int(rooms[key].day)!=int(details.day)
		rooms[key] = details
	for key: String in rooms.keys():
		if ticks-int(rooms[key].tick)>3600:
			rooms.erase(key)
			updated = true
	if updated:
		lobby_changed.emit()

func _connected() -> void:
	rpc_hello.rpc_id(1,secret,player_name,VERSION)

func _lost(reason: String) -> void:
	disconnect_game()
	EventBus.session_ended.emit(reason)

func _departed(id: int) -> void:
	if not host or not peers.has(id):
		return
	var uuid: String = str(peers[id])
	session.drop_player(uuid)
	release_player_leases(uuid)
	peers.erase(id)
	known_zone.erase(id)
	known_map.erase(id)
	known_inventory.erase(id)
	input_at.erase(id)
	command_at.erase(id)
	EventBus.roster_changed.emit()

@rpc("any_peer","call_remote","reliable",0)
func rpc_hello(profile: String, display_name: String, version: String) -> void:
	if not host:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peers.has(peer):
		return
	var uuid: String = profile.sha256_text().left(32)
	if version!=VERSION or profile.length()!=32 or not profile.is_valid_hex_number() or peers.values().has(uuid) or peers.size()>=MAX_PLAYERS:
		enet.disconnect_peer(peer)
		return
	var display: String = display_name.strip_edges().left(18)
	peers[peer] = uuid
	input_at[peer] = Time.get_ticks_msec()
	session.add_player(uuid,display if not display.is_empty() else "旅人")
	rpc_admitted.rpc_id(peer,uuid)
	_send_view(peer,uuid)
	EventBus.roster_changed.emit()

@rpc("authority","call_remote","reliable",0)
func rpc_admitted(id: String) -> void:
	local_id = id
	client_wait = 0.0
	EventBus.joined.emit()

func send_move(vector: Vector2, sprint: bool) -> void:
	if enet!=null and not host:
		rpc_input.rpc_id(1,vector,sprint)
	elif is_instance_valid(session):
		session.move(local_id,vector,sprint)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func rpc_input(vector: Vector2, sprint: bool) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if host and peers.has(sender):
		input_at[sender] = Time.get_ticks_msec()
		session.move(peers[sender],vector,sprint)

func act(action: String, args: Dictionary = {}) -> void:
	if enet!=null and not host:
		if action=="place":
			rpc_request_place_building.rpc_id(1,str(client_zone.get("id","")),Vector2(float(args.x),float(args.y)),str(args.id),int(args.rot))
		else:
			rpc_action.rpc_id(1,action,args)
	else:
		_execute(local_id,action,args,-1)

@rpc("any_peer","call_remote","reliable",0)
func rpc_action(action: String,args: Dictionary) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if host and peers.has(peer) and action.length()<32 and args.size()<12 and _rate(peer):
		_execute(peers[peer],action,args,peer)

@rpc("any_peer","call_remote","reliable",0)
func rpc_request_place_building(zone_id: String,tile_pos: Vector2,building_id: String,rot: int) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if host and peers.has(peer) and building_id.length()<64 and _rate(peer):
		var id: String = peers[peer]
		if session.players[id].zone==zone_id:
			_execute(id,"place",{"x":tile_pos.x,"y":tile_pos.y,"id":building_id,"rot":rot},peer)

func _rate(peer: int) -> bool:
	var now: int = Time.get_ticks_msec()
	var window: Dictionary = command_at.get(peer,{})
	if window.is_empty() or now-int(window.start)>=250:
		window = {"start":now,"count":0}
		command_at[peer] = window
	if int(window.count)>=10:
		return false
	window.count = int(window.count)+1
	return true

func _execute(uuid: String,action: String,args: Dictionary,peer: int) -> void:
	if not is_instance_valid(session) or not session.running:
		return
	var response: String = session.command(uuid,action,args)
	if not response.is_empty():
		if peer<0:
			notified.emit(response)
		else:
			rpc_notice.rpc_id(peer,response)

func _private_message(id: String,text: String) -> void:
	if id==local_id:
		notified.emit(text)
	elif host:
		var peer: Variant = peers.find_key(id)
		if peer is int and _peer_connected(int(peer)):
			rpc_notice.rpc_id(int(peer),text)

func _zone_notice(text: String) -> void:
	notified.emit(text)
	if host:
		for peer: int in peers:
			if peer!=1 and _peer_connected(peer):
				rpc_notice.rpc_id(peer,text)

@rpc("authority","call_remote","reliable",0)
func rpc_notice(text: String) -> void:
	notified.emit(text)

func _compressed(data: Dictionary) -> PackedByteArray:
	return var_to_bytes(data).compress(FileAccess.COMPRESSION_DEFLATE)

func _decoded(bytes: PackedByteArray) -> Dictionary:
	var decoded: PackedByteArray = bytes.decompress_dynamic(16*1024*1024,FileAccess.COMPRESSION_DEFLATE)
	if decoded.size() < 4:
		return {}
	var payload: Variant = bytes_to_var(decoded)
	return payload if payload is Dictionary else {}

func _send_view(peer: int,uuid: String) -> void:
	var view: Dictionary = session.viewport_state(uuid)
	var zone: Dictionary = view.zone
	var id: String = str(zone.id)
	var changed_zone: bool = known_zone.get(peer,"")!=id
	if changed_zone:
		known_zone[peer] = id
		known_map[peer] = _map_signatures(id,zone)
		if not zone_packets.has(id):
			var published: Dictionary = zone.duplicate()
			for field: String in ["base_props","prop_changes","stream_chunks","wildlife_live","wildlife_dead","field_visitors"]:
				published.erase(field)
			zone_packets[id] = _compressed({"frame":frame_number,"zone":published})
		zone_changed_remote.rpc_id(peer,zone_packets[id])
	elif frame_number % 5==0:
		var signatures: Dictionary = _map_signatures(id,zone)
		var prior: Dictionary = known_map.get(peer,{})
		var changes: Dictionary = {"id":id}
		for layer: String in signatures:
			if prior.get(layer)!=signatures[layer]:
				changes[layer] = zone[layer]
		if changes.has("terrain_revision"):
			for layer: String in ["terrain","voyage_surface","voyage_chart"]:
				if zone.has(layer):
					changes[layer] = zone[layer]
		if changes.size()>1:
			map_changed_remote.rpc_id(peer,_compressed(changes))
			known_map[peer] = signatures
	var self_data: Dictionary = view.self
	var market_summary: Dictionary = view.market.duplicate()
	var clerk_motion: Dictionary = market_summary.get("clerks",{}) if id==ZoneManager.HOME else {}
	market_summary.erase("clerks")
	var lesson: int = int(self_data.get("frontier_lesson",FrontierGuide.COMPLETE))
	var quick_slots: Array = self_data.get("quick_slots",[])
	var campaign: Dictionary = view.get("campaign",{})
	var personal: Dictionary = {"quest_log":self_data.get("quest_log",{}),"accepted_orders":self_data.get("accepted_orders",{}),"mastery":self_data.get("mastery",{}),
		"craft_mastery":self_data.get("craft_mastery",{}),"reforge_pity":self_data.get("reforge_pity",{})}
	var signature: int = hash([self_data.bag,self_data.equipment,self_data.seed,self_data.buffs,self_data.stamina_cap,lesson,quick_slots,market_summary,view.unlocks,view.rules,campaign,personal])
	if int(known_inventory.get(peer,0))!=signature and (changed_zone or frame_number%3==0):
		private_changed_remote.rpc_id(peer,_compressed({"bag":self_data.bag,"equipment":self_data.equipment,
			"seed":self_data.seed,"buffs":self_data.buffs,"stamina_cap":self_data.stamina_cap,"frontier_lesson":lesson,"quick_slots":quick_slots,
			"market":market_summary,"rules":view.rules,"unlocks":view.unlocks,"campaign":campaign}.merged(personal)))
		known_inventory[peer] = signature
	var actors: Dictionary = view.actors
	# Compact motion state for the current zone only.
	var visitor_motion: Dictionary = {}
	for visitor: Dictionary in zone.visitors.values():
		var public_visitor: Dictionary = visitor.duplicate()
		public_visitor.erase("path")
		public_visitor.erase("path_goal")
		visitor_motion[visitor.id] = public_visitor
	var mobs: Dictionary = {}
	var interest_origin: Vector2 = IslandPlayer.point(self_data)
	for mob: Dictionary in zone.enemies.values():
		if zone.get("voyage",false) and interest_origin.distance_squared_to(IslandPlayer.point(mob))>1800.0*1800.0:
			continue
		var compact: Dictionary = {}
		for field: String in ["id","kind","x","y","hp","max_hp","action","flash","warning","target_x","target_y","phase","facing","dx","dy",
				"attack_duration","attack_left","eat_duration","eat_left","routine"]:
			if mob.has(field):
				compact[field] = mob[field]
		if mob.has("satiety"):
			compact.satiety = roundi(float(mob.satiety))
		if float(mob.get("warning",0.0))>0.0:
			for field: String in ["windup","warning_shape","warning_duration","warning_x","warning_y","warning_angle",
					"warning_length","warning_half_angle","warning_count","warning_inner","warning_points","warning_name","warning_style"]:
				if mob.has(field):
					compact[field] = mob[field]
		if mob.has("dash"):
			compact.charging = true
		mobs[mob.id] = compact
	var packet: Dictionary = {"zone_id":id,"frame":frame_number,"actors":actors,"clock":view.clock,
		"raid":view.raid,"ready_count":view.ready_count,"online_count":view.online_count}
	var entities: Dictionary = {"enemies":mobs,"projectiles":zone.projectiles,"drops":zone.drops,
		"visitors":visitor_motion,"clerks":clerk_motion,"outcomes":zone.get("outcomes",{}),
		"settlers":zone.get("settlers",{}),"field_visitors":_public_field_visitors(zone)}
	for field: String in entities:
		if not entities[field].is_empty():
			packet[field] = entities[field]
	var bytes: PackedByteArray = _compressed(packet)
	if bytes.size()<=SNAPSHOT_CHUNK_SIZE:
		rpc_snapshot.rpc_id(peer,bytes)
		return
	var chunks: int = ceili(float(bytes.size())/SNAPSHOT_CHUNK_SIZE)
	if chunks>MAX_SNAPSHOT_CHUNKS:
		return
	for index: int in range(chunks):
		var from: int = index*SNAPSHOT_CHUNK_SIZE
		rpc_snapshot_chunk.rpc_id(peer,frame_number,index,chunks,bytes.slice(from,mini(from+SNAPSHOT_CHUNK_SIZE,bytes.size())))

func _map_signatures(id: String,zone: Dictionary) -> Dictionary:
	if not map_signatures.has(id):
		map_signatures[id] = {"buildings":hash(zone.buildings),"farms":hash(zone.farms),"props":hash(zone.props)}
		for name: String in ["town_houses","town_solids","town_reserved","terrain_revision"]:
			if zone.has(name):
				map_signatures[id][name] = hash(zone[name])
	return map_signatures[id]

func _public_field_visitors(zone: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for visitor: Dictionary in zone.get("field_visitors",{}).values():
		var row: Dictionary = visitor.duplicate()
		row.erase("path")
		row.erase("path_goal")
		result[visitor.id] = row
	return result

@rpc("authority","call_remote","reliable",0)
func zone_changed_remote(bytes: PackedByteArray) -> void:
	var packet: Dictionary = _decoded(bytes)
	client_zone = packet.get("zone",{})
	frame_number = int(packet.get("frame",0))-1

@rpc("authority","call_remote","reliable",0)
func map_changed_remote(bytes: PackedByteArray) -> void:
	var payload: Dictionary = _decoded(bytes)
	if not client_zone.is_empty() and payload.get("id") == client_zone.id:
		for name: String in ["buildings","props","farms","town_houses","town_solids","town_reserved","terrain_revision","terrain","voyage_surface","voyage_chart"]:
			if payload.has(name):
				client_zone[name] = payload[name]
		if payload.has("buildings"):
			Construction.reindex(client_zone)

@rpc("authority","call_remote","reliable",0)
func private_changed_remote(bytes: PackedByteArray) -> void:
	client_private = _decoded(bytes)

@rpc("authority","call_remote","unreliable_ordered",2)
func rpc_snapshot_chunk(sequence: int,index: int,total: int,bytes: PackedByteArray) -> void:
	if sequence<=frame_number or sequence<snapshot_sequence or total<2 or total>MAX_SNAPSHOT_CHUNKS or bytes.size()>SNAPSHOT_CHUNK_SIZE:
		return
	if index==0:
		snapshot_sequence = sequence
		snapshot_next_chunk = 0
		snapshot_parts.clear()
	if sequence!=snapshot_sequence or index!=snapshot_next_chunk or index>=total:
		return
	snapshot_parts.append_array(bytes)
	snapshot_next_chunk += 1
	if snapshot_next_chunk==total:
		rpc_snapshot(snapshot_parts)
		snapshot_parts.clear()

@rpc("authority","call_remote","unreliable_ordered",2)
func rpc_snapshot(bytes: PackedByteArray) -> void:
	var packet: Dictionary = _decoded(bytes)
	if client_zone.is_empty() or client_zone.id!=packet.get("zone_id","") or int(packet.get("frame",0))<=frame_number:
		return
	var actors: Dictionary = packet.actors
	if not actors.has(local_id) or client_private.is_empty():
		return
	frame_number = int(packet.frame)
	for name: String in ["enemies","projectiles","drops","visitors","settlers","field_visitors"]:
		client_zone[name] = packet.get(name,{})
	client_zone.outcomes = packet.get("outcomes",{})
	packet.zone = client_zone
	var private_fields: Dictionary = client_private.duplicate()
	packet.self = actors[local_id].merged(private_fields,true)
	packet.market = private_fields.market.duplicate()
	packet.market.clerks = packet.get("clerks",private_fields.market.get("clerks",{}))
	packet.rules = private_fields.rules
	packet.unlocks = private_fields.unlocks
	packet.campaign = private_fields.get("campaign",{})
	snapshot_received.emit(packet)

func _prune() -> void:
	var now: int = Time.get_ticks_msec()
	for peer: int in input_at:
		if peers.has(peer) and now-int(input_at[peer])>350:
			session.move(peers[peer],Vector2.ZERO,false)
	for key: String in leases.keys():
		var lease: Dictionary = leases[key]
		if now>int(lease.deadline):
			leases.erase(key)
			_broadcast_lease(key,-1)

func request_lock(container: String) -> void:
	if enet!=null and not host:
		rpc_request_container_lock.rpc_id(1,container)
	else:
		lock_result.emit(container,_make_lease(local_id,container,1))

@rpc("any_peer","call_remote","reliable",0)
func rpc_request_container_lock(container_id: String) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if host and peers.has(peer) and container_id.length()<80:
		var allowed: bool = _make_lease(peers[peer],container_id,peer)
		rpc_lock_reply.rpc_id(peer,container_id,allowed)

@rpc("authority","call_remote","reliable",0)
func rpc_lock_reply(container_id: String,allowed: bool) -> void:
	lock_result.emit(container_id,allowed)

func _make_lease(uuid: String,container: String,peer: int) -> bool:
	if not is_instance_valid(session) or not session.online.has(uuid):
		return false
	var p: Dictionary = session.players[uuid]
	var zone: Dictionary = ZoneManager.zones[p.zone]
	var building: Dictionary = zone.buildings.get(container,{})
	if building.is_empty():
		return false
	var spec: Dictionary = ConfigDB.entry("buildings",building.kind)
	if spec.is_empty() or BuildingUse.distance_to(spec,building,IslandPlayer.point(p))>120.0:
		return false
	if not session.market.allowed(building,p):
		return false
	var key: String = str(zone.id)+"|"+container
	if leases.has(key) and leases[key].owner!=uuid:
		return false
	leases[key] = {"owner":uuid,"peer":peer,"deadline":Time.get_ticks_msec()+30000}
	_broadcast_lease(key,peer)
	return true

func has_container_lease(uuid: String,zone: String,container: String) -> bool:
	var lease: Dictionary = leases.get(zone+"|"+container,{})
	return not lease.is_empty() and lease.owner==uuid and Time.get_ticks_msec()<=int(lease.deadline)

func release_lock() -> void:
	if enet!=null and not host:
		rpc_release.rpc_id(1)
	else:
		release_player_leases(local_id)

@rpc("any_peer","call_remote","reliable",0)
func rpc_release() -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if host and peers.has(peer):
		release_player_leases(peers[peer])

func release_player_leases(uuid: String) -> void:
	for key: String in leases.keys():
		if leases[key].owner==uuid:
			leases.erase(key)
			_broadcast_lease(key,-1)

func _broadcast_lease(key: String,peer: int) -> void:
	EventBus.container_lock_changed.emit(key,peer)
	if host:
		var zone_id: String = key.get_slice("|",0)
		for id: int in peers:
			if id!=1 and _peer_connected(id) and session.players[peers[id]].zone==zone_id:
				rpc_lock_changed.rpc_id(id,key,peer)

@rpc("authority","call_remote","reliable",0)
func rpc_lock_changed(key: String,peer: int) -> void:
	EventBus.container_lock_changed.emit(key,peer)

func _peer_connected(id: int) -> bool:
	if enet==null or id not in multiplayer.get_peers():
		return false
	var packet_peer: ENetPacketPeer = enet.get_peer(id)
	return packet_peer!=null and packet_peer.get_state()==ENetPacketPeer.STATE_CONNECTED
