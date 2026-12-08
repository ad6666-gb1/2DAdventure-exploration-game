extends Node

signal notice(message: String)
signal clock_warning(message: String)
signal day_started(day: int, forced: bool)
signal roster_changed
signal joined
signal session_ended(message: String)
signal zone_changed(zone_id: String)
signal container_lock_changed(container_id: String, peer_id: int)
