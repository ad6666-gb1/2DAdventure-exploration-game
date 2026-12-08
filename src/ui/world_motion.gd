class_name WorldMotion
extends RefCounted

# Render between committed simulation samples. This never changes collision or save coordinates.
const SNAP_DISTANCE_SQUARED: float = 58.0 * 58.0
const SNAPSHOT_INTERVAL: float = 0.05
const SNAPSHOT_USEC: int = 50000
const BUFFER_USEC: int = 75000
var zone_id: String = ""
var previous: Dictionary = {}
var current: Dictionary = {}
var received_at: int = 0
var network_samples: Array[Dictionary] = []
var network_origin: float = 0.0
var network_draw_time: int = 0

func capture(zone: String, groups: Array) -> void:
	previous = current if zone==zone_id else {}
	current = _positions(groups)
	zone_id = zone
	received_at = Time.get_ticks_usec()

func _positions(groups: Array) -> Dictionary:
	var positions: Dictionary = {}
	for group: Dictionary in groups:
		for id: String in group:
			positions[id] = IslandPlayer.point(group[id])
	return positions

func capture_network(zone: String,groups: Array,frame: int,arrived_at: int=-1) -> void:
	var arrival: int = arrived_at if arrived_at>=0 else Time.get_ticks_usec()
	var stamp: int = frame*SNAPSHOT_USEC
	if zone!=zone_id or network_samples.is_empty():
		network_samples.clear()
		network_draw_time = stamp
		network_origin = float(arrival-stamp)
	elif stamp<=int(network_samples.back().stamp):
		return
	else:
		# Slow correction leaves short packet jitter in the buffer instead of the pose.
		var correction: float = clampf(float(arrival-stamp)-network_origin,-2200.0,2200.0)*0.08
		network_origin += correction
	zone_id = zone
	network_samples.append({"stamp":stamp,"positions":_positions(groups)})
	if network_samples.size()>5:
		network_samples.pop_front()

func network_weight(time_usec: int=-1) -> float:
	var now: int = time_usec if time_usec>=0 else Time.get_ticks_usec()
	if network_samples.is_empty():
		return clampf((now-received_at)*0.000001/SNAPSHOT_INTERVAL,0.0,1.0)
	var last_index: int = network_samples.size()-1
	var newest: Dictionary = network_samples[last_index]
	var oldest: Dictionary = network_samples[0]
	network_draw_time = clampi(maxi(network_draw_time,int(now-network_origin)-BUFFER_USEC),int(oldest.stamp),int(newest.stamp))
	for index: int in range(1,network_samples.size()):
		var finish: Dictionary = network_samples[index]
		if network_draw_time<=int(finish.stamp):
			var start: Dictionary = network_samples[index-1]
			previous = start.positions
			current = finish.positions
			return float(network_draw_time-int(start.stamp))/float(int(finish.stamp)-int(start.stamp))
	previous = newest.positions
	current = newest.positions
	return 1.0

func locate(zone: String,id: String,committed: Vector2,weight: float) -> Vector2:
	if zone!=zone_id or not current.has(id):
		return committed
	var end: Vector2 = current[id]
	var start: Vector2 = previous.get(id,end)
	if end.distance_squared_to(committed)>SNAP_DISTANCE_SQUARED or start.distance_squared_to(end)>SNAP_DISTANCE_SQUARED:
		return committed
	return start.lerp(end,weight)

func clear() -> void:
	zone_id = ""
	previous = {}
	current = {}
	network_samples.clear()
	network_origin = 0.0
	network_draw_time = 0
	received_at = 0
