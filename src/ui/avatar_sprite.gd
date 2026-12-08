class_name AvatarSprite
extends Node2D

const CelPlayer = preload("res://src/ui/animated_figure.gd")

var appearance: Dictionary = {}
var pose: String = "idle"
var heading: int = 0
var phase: float = 0.0
var gait: float = 0.0
var pace: float = 0.0
var speed: float = 0.0
var bearing: Vector2 = Vector2.ZERO
var clock: float = 0.0
var action_clock: float = 0.0
var flash: bool = false
var held: Texture2D
var held_id: String = ""
var held_kind: String = "item"
var person: String = ""
var last_contact: Vector2 = Vector2.INF
var tool_move: Dictionary = {}
var action_seq: int = -1
var tool_span: float = 0.85
var cel_player: CelPlayer = CelPlayer.new()
var prepared_look: Dictionary = {}
var prepared_starts: int = 0
var wardrobe_sprite: Sprite2D
var stream_locomotion: bool = false
var combat_steps: bool = false
var rigged_steps: bool = false

func present(row: Dictionary, delta: float, costume: Dictionary={}, contact: Vector2=Vector2.INF) -> void:
	var elapsed: float = clampf(delta,0.0,0.10)
	var requested: String = str(row.get("action","idle"))
	if not person.is_empty() and requested=="idle":
		if float(row.get("activity_left",0.0))>0.0:
			requested = "work"
		elif row.get("state","") in ["haggle","queue"]:
			requested = "talk"
	var interpolated: bool = contact.is_finite()
	stream_locomotion = interpolated
	var target: Vector2 = contact if interpolated else IslandPlayer.point(row)
	var displaced: bool = not last_contact.is_finite() or last_contact.distance_to(target)>58.0
	var old_position: Vector2 = position
	position = target if displaced or interpolated else position.lerp(target,1.0-exp(-elapsed*33.0))
	last_contact = target
	var travel: Vector2 = Vector2.ZERO if displaced else position-old_position
	var distance: float = travel.length()
	if displaced:
		gait = 0.0
		speed = 0.0
		phase = 0.0
		bearing = Vector2.ZERO
	speed = lerpf(speed,distance/maxf(elapsed,0.001),1.0-exp(-elapsed*22.0))
	var is_step: bool = requested in ["walk","run"] and speed>5.0 and not displaced
	var striding_attack: bool = person.is_empty() and requested=="attack" and speed>10.0 and not displaced
	var leg_heading: int = heading
	if striding_attack and distance>0.06:
		bearing = AvatarGait.steady_bearing(bearing,travel,elapsed)
		leg_heading = AvatarGait.direction_of(bearing,heading)
	var next_pose: String = ("idle" if requested in ["walk","run"] else requested) if not is_step else requested
	var sequence: int = int(row.get("action_seq",-1))
	if next_pose!=pose or (next_pose in ["tool","attack","eat"] and sequence!=action_seq):
		action_clock = 0.0
		pose = next_pose
		if next_pose in ["tool","eat"]:
			tool_span = clampf(float(row.get("action_span",0.85)),0.2,2.5)
			action_clock = maxf(0.0,tool_span-float(row.get("action_left",tool_span)))
		elif next_pose=="attack":
			tool_span = maxf(0.1,float(row.get("combat_span",0.42)))
			action_clock = maxf(0.0,tool_span-float(row.get("action_left",tool_span)))
	action_seq = sequence
	action_clock += elapsed
	clock += elapsed
	if is_step and distance>0.06:
		bearing = AvatarGait.steady_bearing(bearing,travel,elapsed)
		heading = AvatarGait.direction_of(bearing,heading)
	else:
		var action_direction: Vector2 = Vector2(float(row.get("dx",0)),float(row.get("dy",0)))
		if action_direction.length_squared()>0.02:
			heading = AvatarGait.direction_of(action_direction,heading)
	var legs_pose: String = ("run" if speed>125.0 else "walk") if striding_attack else pose
	pace = lerpf(pace,1.0 if legs_pose=="run" else 0.0,1.0-exp(-elapsed*10.0))
	cel_player.advance(legs_pose,distance,CelPlayer.cycle_distance(pace,not person.is_empty()),elapsed,displaced)
	var cycle_length: float = lerpf(AvatarGait.WALK_CYCLE,AvatarGait.RUN_CYCLE,pace)
	if not person.is_empty():
		cycle_length = lerpf(IslanderMotion.NPC_WALK,IslanderMotion.NPC_RUN,pace)
	if is_step:
		phase += distance/cycle_length
	elif pose=="idle" and gait>0.025:
		var planted: float = roundf((phase-0.23)*2.0)*0.5+0.23
		phase = lerpf(phase,planted,1.0-exp(-elapsed*24.0))
	var amplitude: float = clampf((speed-5.0)/44.0,0.0,1.0) if is_step else 0.0
	gait = lerpf(gait,amplitude,1.0-exp(-elapsed*(13.0 if is_step else 20.0)))
	appearance = costume if not costume.is_empty() else row.get("appearance",{})
	if person.is_empty() or stream_locomotion:
		_prepare_cel_start()
	CelPlayer.poll_preparation()
	flash = float(row.get("flash",0))>0.055
	var item: String = str(row.get("actor_item","")) if pose in ["tool","attack","eat","operate"] else str(row.get("held_item",""))
	if held_id!=item:
		held_id = item
		held = AssetLoader.item_icon(item,1) if not item.is_empty() else null
		held_kind = _held_kind(item)
	if pose=="tool":
		var aim: Vector2 = Vector2(float(row.get("tool_target_x",INF)),float(row.get("tool_target_y",INF)))
		var at: Vector2 = to_local(aim) if aim.is_finite() else Vector2.INF
		tool_move = HeroToolMotion.resolved(str(row.get("tool_kind","hand")),item,clampf(action_clock/tool_span,0.0,1.0),at)
	elif pose=="attack" and row.has("combat_windup"):
		tool_move = {"kind":"unarmed" if item.is_empty() else str(row.get("attack_mode","melee")),"item":item,
			"elapsed":clampf(action_clock/tool_span,0.0,1.0),"contact":float(row.combat_windup)/tool_span,
			"heavy":bool(row.get("combat_heavy",false))}
	elif pose=="eat":
		tool_move = {"kind":"eat","item":item,"elapsed":clampf(action_clock/tool_span,0.0,1.0)}
	elif held!=null and pose in ["idle","walk","run"] and person.is_empty():
		tool_move = {"kind":"carry","item":item,"elapsed":clock,"step":phase,"gait":gait}
	else:
		tool_move.clear()
	if not tool_move.is_empty() and tool_move.get("item","")==item:
		tool_move.prop = held_kind
	combat_steps = false
	rigged_steps = false
	if person.is_empty() and not cel_player.clip.is_empty():
		if wardrobe_sprite==null:
			wardrobe_sprite = Sprite2D.new()
			add_child(wardrobe_sprite)
		var palette: Color = Color(1.12,1.09,1.06) if flash else Color.WHITE
		var upper_body: bool = striding_attack or tool_move.get("kind","")=="carry"
		wardrobe_sprite.visible = CelPlayer.present_player(wardrobe_sprite,AvatarArt.normalize(appearance),
			leg_heading if striding_attack else heading,cel_player.clip,cel_player.phase,palette,upper_body)
		combat_steps = striding_attack and wardrobe_sprite.visible
		rigged_steps = upper_body and wardrobe_sprite.visible
		if rigged_steps:
			tool_move.striding = true
	elif wardrobe_sprite!=null:
		CelPlayer.release_player(wardrobe_sprite)
	queue_redraw()

func _held_kind(item_id: String) -> String:
	if item_id=="hand_torch":
		return "torch"
	var item: Dictionary = ConfigDB.entry("items",item_id)
	var tags: Array = item.get("tags",[])
	match str(item.get("category","")):
		"tool":
			for tag: String in ["axe","pick","hoe","harvest"]:
				if tag in tags:
					return tag
			return "water" if "can" in tags else "item"
		"weapon":
			if "crossbow" in tags:
				return "crossbow"
			if "spear" in tags:
				return "spear"
			return str(tags.front()) if not tags.is_empty() else "item"
	return "item"

func _prepare_cel_start() -> void:
	if prepared_look!=appearance:
		prepared_look = appearance.duplicate()
		prepared_starts = 0
	if prepared_starts>=2:
		return
	var movement: String = "walk" if prepared_starts==0 else "run"
	if not person.is_empty():
		AssetLoader.animation_atlases.request(CelPlayer.PATH+person+"_"+movement+".png",0)
		prepared_starts += 1
	elif CelPlayer.prepare_start(AvatarArt.normalize(appearance),heading,movement):
		prepared_starts += 1

func _draw() -> void:
	if wardrobe_sprite!=null and wardrobe_sprite.visible and not rigged_steps:
		return
	if tool_move.is_empty() and not cel_player.clip.is_empty() and not person.is_empty():
		var palette: Color = Color(1.12,1.09,1.06) if flash else Color.WHITE
		if CelPlayer.draw(self,AvatarArt.normalize(appearance),person,Vector2.ZERO,AvatarArt.WORLD_SCALE,
			heading,cel_player.clip,cel_player.phase,palette,stream_locomotion):
			return
	if not cel_player.clip.is_empty() and person.is_empty() and tool_move.is_empty():
		AvatarArt.draw_at(self,appearance,Vector2.ZERO,AvatarArt.WORLD_SCALE,heading,phase,"idle",flash,held,person,0.0,0.0,clock)
		return
	if not person.is_empty() and tool_move.is_empty():
		var motion_clock: float = clock+float(posmod(person.hash(),43))*0.07 if pose=="idle" else action_clock
		var islander_pose: String = ("walk" if pace<0.53 else "run") if gait>0.19 and pose=="idle" else pose
		if IslanderMotion.render(self,person,islander_pose,heading,phase,motion_clock,AvatarArt.WORLD_SCALE,gait):
			return
	var elapsed: float = action_clock if pose in ["roll","attack","tool","eat","inspect","operate","sit"] else clock
	AvatarArt.draw_at(self,appearance,Vector2.ZERO,AvatarArt.WORLD_SCALE,heading,phase,pose,flash,held,person,gait,pace,elapsed,tool_move)

