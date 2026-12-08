class_name IslandUI
extends CanvasLayer

const IslandSettlement = preload("res://src/systems/market/settlement.gd")

signal start_requested(mode: String, options: Dictionary)
signal join_requested(address: String, port: int, display_name: String)
signal exit_requested
signal interaction(action: String, args: Dictionary)
signal game_menu
signal selection_changed(mode: String,id: String)
signal lock_closed
signal appearance_changed(style: Dictionary)
signal brightness_changed(value: float)
signal frame_limit_changed(value: int)
signal quick_selected(index: int)
signal option_changed(key: String,value: Variant)

const FRAME_LIMITS: Array[int] = [60,120,0]
const OPTION_DEFAULTS: Dictionary = {"fullscreen":false,"vsync":true,"show_fps":false,"aim_preview":true,
	"reduced_motion":false,"effects":0.8,"ambience":0.75}
const INK: Color = IslandTheme.INK
const MUTED: Color = IslandTheme.SOFT_INK
const TEAL: Color = IslandTheme.TEAL
const RED: Color = IslandTheme.DANGER
const RADIUS_SOFT: int = IslandTheme.RADIUS_SOFT
const RADIUS: int = IslandTheme.RADIUS
const BUYER_LINES: Dictionary = {
	"farmer":"我得在回田里前买齐东西。这件还不错。",
	"merchant":"我走过好几座港口。这一件有它的分量。",
	"chef":"让我再瞧一眼。今晚的餐桌就缺这点新鲜劲。",
	"smith":"做工看得过去。咱们谈个实在的价吧。",
	"guard":"下一班巡岛前还有点时间。就按这个价，你看如何？",
	"herbalist":"我在林边没找着合适的。这件愿意割爱吗？",
}
const GROUPS: Dictionary = {"all":"全部","structure":"结构","production":"工坊","market":"商铺","defense":"防御","decor":"家饰"}
const CHORES: Array = [
	["E","互动","use","hand"],["Z","播种","plant","seed"],["C","浇水","water","can"],
	["F","施肥","fertilize","soil"],["G","收获","harvest","wheat"],["B","建造","build","hammer"],
	["I","行囊","bag","bag"],["M","地图","map","map"],
]

var root: Control
var title_canvas: Control
var cover: TextureRect
var hud: Control
var modal: Control
var frame: PanelContainer
var content: VBoxContainer
var footer: HBoxContainer
var menu_status: Label
var modal_status: Label
var resume_button: Button
var clock_label: Label
var wallet_label: Label
var location_label: Label
var state_bar: Label
var guide_card: PanelContainer
var guide_heading: Label
var guide_hint: Label
var guide_direction: Label
var guide_attention: Button
var crossing_status: Label
var guide_marker: Dictionary = {}
var quick_buttons: Array[Button] = []
var quick_icons: Array[TextureRect] = []
var quick_counts: Array[Label] = []
var quick_signature: Array = []
var active_quick: int = -1
var journal_rows: VBoxContainer
var journal_category: OptionButton
var journal_filter: OptionButton
var journal_signature: int = 0
var service_rows: VBoxContainer
var service_signature: int = 0
var bag_buttons: Dictionary = {}
var hud_refresh_at: int = 0
var hint_label: Label
var action_label: Label
var notice: Label
var hp_meter: ProgressBar
var stamina_meter: ProgressBar
var food_meter: ProgressBar
var fps_label: Label
var options: Dictionary = OPTION_DEFAULTS.duplicate()
var tool_buttons: Dictionary = {}
var notice_left: float = 0.0
var view: Dictionary = {}
var mode: String = "menu"
var panel: String = ""
var context: String = ""
var appearance: Dictionary = AvatarArt.DEFAULT.duplicate()
var brightness: float = 0.77
var selection: String = ""
var previous_page: String = ""
var rows: VBoxContainer
var detail: VBoxContainer
var secondary: VBoxContainer
var search_term: String = ""
var section: String = "all"
var selected: String = ""
var selected_side: String = ""
var refresh_at: float = 0.0
var signature: int = 0
var qty: int = 1
var price_input: SpinBox
var setup_mode: String = "solo"
var rules_fields: Dictionary = {}
var name_field: LineEdit
var room_field: LineEdit
var ip_field: LineEdit
var discovery_field: SpinBox
var game_port: SpinBox
var save_available: bool = false
var current_save: String = ""
var world_name_field: LineEdit
var lobby_rooms: VBoxContainer
var last_map: Control
var haggle_timer: Label
var haggle_amount: Label

func _ready() -> void:
	layer = 8
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = IslandTheme.make()
	add_child(root)
	NetworkManager.lobby_changed.connect(_rooms_updated)
	_build_title()
	_build_hud()
	show_title()

func _label(text: String,size: int=17,color: Color=INK,wrap: bool=false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(text: String, callback: Callable, tall: int=36, primary: bool=false) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size.y = tall
	button.pressed.connect(callback)
	if primary:
		IslandTheme.primary(button)
	return button

func _stack(parent: Control,separation: int=8) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation",separation)
	parent.add_child(box)
	return box

func _strip(parent: Control,separation: int=8) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override("separation",separation)
	parent.add_child(box)
	return box

func _stretch(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL

func _line(parent: Control) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = Color("#a69476")
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _anchor_panel(parent: Control,anchor: Vector2,offsets: Rect2,style: StyleBox) -> PanelContainer:
	var node: PanelContainer = PanelContainer.new()
	parent.add_child(node)
	node.anchor_left = anchor.x
	node.anchor_right = anchor.x
	node.anchor_top = anchor.y
	node.anchor_bottom = anchor.y
	node.offset_left = offsets.position.x
	node.offset_top = offsets.position.y
	node.offset_right = offsets.end.x
	node.offset_bottom = offsets.end.y
	node.add_theme_stylebox_override("panel",style)
	return node

func _card(parent: Control,fill: Color=IslandTheme.LIGHT) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel",IslandTheme.lifted(fill,IslandTheme.LINE_STRONG,2,RADIUS,11,3.0))
	parent.add_child(box)
	return box

func _scroll(parent: Control,min_width: float=0.0) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = min_width
	_stretch(scroll)
	parent.add_child(scroll)
	var list: VBoxContainer = _stack(scroll,8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return list

func _clear(container: Control) -> void:
	if not is_instance_valid(container):
		return
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _texture(path: String,width: int,height: int) -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	if not path.is_empty():
		icon.texture = AssetLoader.texture(path,path.get_file().get_basename())
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(width,height)
	return icon

func _canonical_portrait(person: String,width: int,height: int) -> TextureRect:
	var image: TextureRect = _texture("",width,height)
	image.texture = AvatarArtwork.dialogue_portrait(person)
	return image

func _icon(row: Dictionary,size: int=40) -> TextureRect:
	var icon: TextureRect = _texture("",size,size)
	icon.texture = AssetLoader.item_icon(str(row.id),int(row.get("q",1)))
	return icon

func _build_title() -> void:
	title_canvas = Control.new()
	title_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(title_canvas)
	cover = _texture("res://assets/sprites/ui/title_coast.png",0,0)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	title_canvas.add_child(cover)
	var gradient: ColorRect = ColorRect.new()
	gradient.color = Color(0.12,0.16,0.12,0.08)
	gradient.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gradient.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_canvas.add_child(gradient)
	var hero: VBoxContainer = _stack(title_canvas,0)
	hero.anchor_left = 0.27
	hero.anchor_right = 0.72
	hero.offset_top = 81
	hero.offset_bottom = 245
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title: Label = _label("冒险与商业",70,Color("#f0e1bd"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("shadow_offset_x",1)
	title.add_theme_constant_override("shadow_offset_y",3)
	title.add_theme_color_override("font_shadow_color",Color("#302c30"))
	hero.add_child(title)
	var subtitle: Label = _label("应该挺累的",30,Color("#eaddc6"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero.add_child(subtitle)
	var left: PanelContainer = _anchor_panel(title_canvas,Vector2(0,0.5),Rect2(51,-233,347,472),IslandTheme.frame())
	left.name = "TitleMenu"
	var box: VBoxContainer = _stack(left,12)
	var menu_heading: Label = _label("灰帆岛",27,TEAL)
	menu_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(menu_heading)
	_line(box)
	resume_button = _button("存档管理 / 继续家园",func() -> void: open_saves(),45,true)
	box.add_child(resume_button)
	box.add_child(_button("开垦新家园",func() -> void: open_setup("solo"),43))
	box.add_child(_button("创建局域网房间",func() -> void: open_setup("host"),43))
	box.add_child(_button("加入局域网房间",open_lobby,43))
	var choices: HBoxContainer = _strip(box)
	for entry: Array in [["角色外观","avatar"],["显示设置","display"]]:
		var trigger: Button = _button(entry[0],open_appearance.bind("title") if entry[1]=="avatar" else open_display.bind("title"),38)
		trigger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choices.add_child(trigger)
	box.add_child(_button("离开游戏",func() -> void: exit_requested.emit(),38))
	menu_status = _label("",14,RED,true)
	menu_status.custom_minimum_size.y = 20
	box.add_child(menu_status)
	apply_brightness()

func apply_brightness() -> void:
	if is_instance_valid(cover):
		var shade: float = lerpf(0.53,0.94,clampf((brightness-0.45)/0.55,0,1))
		cover.modulate = Color(shade,shade,shade)

func show_title() -> void:
	_close(false)
	mode = "menu"
	title_canvas.show()
	hud.hide()
	save_available = not SaveManager.slots().is_empty()

func show_world() -> void:
	_close(false)
	mode = "world"
	title_canvas.hide()
	hud.show()
	hud_refresh_at = 0
	quick_signature.clear()
	select_quick(-1)

func open_arrival(player_name: String) -> void:
	_close()
	panel = "arrival"
	var body: VBoxContainer = _modal("渡海契约",756,426)
	var scene: Control = preload("res://src/ui/arrival_illustration.gd").new()
	scene.still = options.reduced_motion
	body.add_child(scene)
	body.add_child(_label("灰帆岛 · 第一天清晨",20,TEAL))
	body.add_child(_label("%s，你接下了商会的拓荒契约，把最后几枚金币付给了渡船。船夫当天返航，这里留给你的只有荒地和随身工具。" % player_name,16,INK,true))
	body.add_child(_label("先找吃的，再建一个能招待往来船客的摊位。左上角的任务会记录接下来要做的事。",15,MUTED,true))
	footer.add_child(_button("踏上灰帆岛",close_panel,39,true))
	if not options.reduced_motion:
		body.modulate.a = 0.0
		create_tween().bind_node(body).tween_property(body,"modulate:a",1.0,0.42)

func _build_hud() -> void:
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	var badge: PanelContainer = _anchor_panel(hud,Vector2(1,0),Rect2(-236,18,218,92),IslandTheme.lifted(IslandTheme.PAPER,IslandTheme.LINE_STRONG,2,9,13,5.0))
	badge.name = "TimeAndGold"
	var time: VBoxContainer = _stack(badge,5)
	var day: HBoxContainer = _strip(time,8)
	day.add_child(_texture("res://assets/sprites/ui/clock.png",20,22))
	clock_label = _label("",17)
	day.add_child(clock_label)
	var coins: HBoxContainer = _strip(time,8)
	coins.add_child(_texture("res://assets/sprites/ui/coin.png",20,22))
	wallet_label = _label("",19,IslandTheme.GOLD)
	wallet_label.add_theme_font_override("font",IslandTheme.bold())
	coins.add_child(wallet_label)
	fps_label = _label("",13,TEAL)
	time.add_child(fps_label)
	fps_label.hide()
	var place: PanelContainer = _anchor_panel(hud,Vector2.ZERO,Rect2(18,18,158,36),IslandTheme.lifted(Color("#cfc4a8f2"),IslandTheme.LINE_STRONG,1,RADIUS_SOFT,9,3.0))
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	location_label = _label("",16)
	location_label.add_theme_font_override("font",IslandTheme.bold())
	place.add_child(location_label)
	guide_card = _anchor_panel(hud,Vector2.ZERO,Rect2(18,64,330,158),IslandTheme.lifted(IslandTheme.PAPER,IslandTheme.LINE_STRONG,2,8,13,5.0))
	guide_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var guide: VBoxContainer = _stack(guide_card,6)
	guide_heading = _label("",17,TEAL,true)
	guide_heading.add_theme_font_override("font",IslandTheme.bold())
	guide_hint = _label("",14,INK,true)
	guide_direction = _label("",14,IslandTheme.GOLD,true)
	guide.add_child(guide_heading)
	guide.add_child(guide_hint)
	guide.add_child(guide_direction)
	guide_attention = _button("任务手册  F1",show_panel.bind("guide"),30)
	guide_attention.focus_mode = Control.FOCUS_NONE
	guide.add_child(guide_attention)
	guide_card.hide()
	var meters: PanelContainer = _anchor_panel(hud,Vector2(1,1),Rect2(-186,-141,168,123),IslandTheme.lifted(Color("#cfc2a6f5"),IslandTheme.LINE_STRONG,2,8,10,5.0))
	meters.name = "Vitals"
	var body: VBoxContainer = _stack(meters,8)
	hp_meter = _meter(body,"生命","health",Color("#b0625a"))
	stamina_meter = _meter(body,"体力","stamina",Color("#5f8f6c"))
	food_meter = _meter(body,"饥饿","hunger",Color("#c0903c"))
	var hotbar: PanelContainer = _anchor_panel(hud,Vector2(0.5,1),Rect2(-246,-97,492,79),IslandTheme.lifted(IslandTheme.SAND,IslandTheme.LINE_STRONG,2,9,7,5.0))
	hotbar.name = "QuickBar"
	var line: HBoxContainer = _strip(hotbar,5)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	for entry: Array in CHORES:
		var action: String = entry[2]
		var button: Button = _button("",_quick_action.bind(action),52)
		button.custom_minimum_size.x = 53
		button.tooltip_text = "%s  %s" % [entry[0],entry[1]]
		button.focus_mode = Control.FOCUS_NONE
		line.add_child(button)
		var visible_icon: TextureRect = _texture("res://assets/sprites/ui/%s.png" % entry[3],32,33)
		visible_icon.position = Vector2(11,7)
		button.add_child(visible_icon)
		var key: Label = _label(str(entry[0]),11,TEAL)
		key.add_theme_font_override("font",IslandTheme.bold())
		key.position = Vector2(5,2)
		button.add_child(key)
		var caption: Label = _label(str(entry[1]),12,INK)
		caption.position = Vector2(0,39)
		caption.custom_minimum_size.x = 53
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(caption)
		tool_buttons[action] = button
	var belt: PanelContainer = _anchor_panel(hud,Vector2(0.5,1),Rect2(-170,-160,340,58),IslandTheme.lifted(IslandTheme.SAND,IslandTheme.LINE_STRONG,2,9,6,5.0))
	belt.name = "ItemSlots"
	var item_row: HBoxContainer = _strip(belt,4)
	item_row.alignment = BoxContainer.ALIGNMENT_CENTER
	for index: int in range(5):
		var button: Button = _button("",func() -> void: quick_selected.emit(index),45)
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.x = 60
		item_row.add_child(button)
		quick_buttons.append(button)
		var key: Label = _label(str(index+1),12,TEAL)
		key.add_theme_font_override("font",IslandTheme.bold())
		key.position = Vector2(5,2)
		button.add_child(key)
		var icon: TextureRect = TextureRect.new()
		icon.position = Vector2(16,3)
		icon.size = Vector2(33,37)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		quick_icons.append(icon)
		var count: Label = _label("",12,INK)
		count.add_theme_font_override("font",IslandTheme.bold())
		count.position = Vector2(0,28)
		count.custom_minimum_size.x = 56
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.add_child(count)
		quick_counts.append(count)
	var menu: Button = _button("菜单  Esc",show_panel.bind("pause"),33)
	menu.focus_mode = Control.FOCUS_NONE
	var menu_host: PanelContainer = _anchor_panel(hud,Vector2(0,1),Rect2(18,-66,112,42),IslandTheme.lifted(IslandTheme.PAPER,IslandTheme.LINE_STRONG,1,8,3,4.0))
	menu_host.add_child(menu)
	hint_label = _floating_label(-208,-182,19,Color("#eee2c6"),true)
	action_label = _floating_label(-182,-158,14,Color("#e2d9b8"),true)
	notice = _floating_label(30,60,18,Color("#f1dfb4"),false)
	state_bar = _floating_label(62,90,18,Color("#f0d6ae"),false)

func _floating_label(top: float,bottom: float,size: int,color: Color,lower: bool) -> Label:
	var label: Label = _label("",size,color)
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.anchor_top = 1.0 if lower else 0.0
	label.anchor_bottom = label.anchor_top
	label.offset_left = -350
	label.offset_right = 350
	label.offset_top = top
	label.offset_bottom = bottom
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color",Color("#1c1d18"))
	label.add_theme_constant_override("outline_size",6)
	label.add_theme_color_override("font_shadow_color",Color(0,0,0,0.45))
	label.add_theme_constant_override("shadow_offset_x",0)
	label.add_theme_constant_override("shadow_offset_y",2)
	label.add_theme_font_override("font",IslandTheme.bold())
	hud.add_child(label)
	return label

func _meter(row_parent: VBoxContainer,text: String,icon: String,color: Color) -> ProgressBar:
	var row: HBoxContainer = _strip(row_parent,7)
	row.add_child(_texture("res://assets/sprites/ui/%s.png" % icon,19,19))
	row.add_child(_label(text,14))
	var meter: ProgressBar = ProgressBar.new()
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter.custom_minimum_size = Vector2(74,13)
	meter.show_percentage = false
	meter.add_theme_stylebox_override("background",IslandTheme.box(Color("#9c8d74"),Color("#6e5f49"),1,4,0))
	meter.add_theme_stylebox_override("fill",IslandTheme.box(color,color.darkened(0.28),1,4,0))
	row.add_child(meter)
	return meter

func _quick_action(action: String) -> void:
	if not panel.is_empty():
		return
	match action:
		"use": interaction.emit("use",{})
		"plant","water","fertilize","harvest": selection_changed.emit(action,"")
		_: show_panel(action)

func set_active_tool(action: String) -> void:
	for id: String in tool_buttons:
		_selection_style(tool_buttons[id],id==action)

func hints(text: String,tool: String) -> void:
	hint_label.text = text
	action_label.text = tool

func select_quick(index: int) -> void:
	if index==active_quick:
		return
	active_quick = index
	for i: int in range(quick_buttons.size()):
		_selection_style(quick_buttons[i],i==index)

func _selection_style(button: Button,enabled: bool) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed"]:
		if enabled:
			button.add_theme_stylebox_override(state,IslandTheme.selection())
		else:
			button.remove_theme_stylebox_override(state)

func _refresh_quick_slots(player: Dictionary) -> void:
	var layout: Array = player.get("quick_slots",[])
	var updated: Array = []
	for i: int in range(5):
		var key: String = str(layout[i]) if i<layout.size() else ""
		var stack: Dictionary = player.bag.get(key,{})
		updated.append([key,int(stack.get("n",0))])
	if updated==quick_signature:
		return
	quick_signature = updated
	for i: int in range(5):
		var stack: Dictionary = player.bag.get(updated[i][0],{})
		quick_icons[i].texture = AssetLoader.item_icon(str(stack.id),int(stack.q)) if not stack.is_empty() else null
		quick_counts[i].text = str(stack.n) if int(stack.get("n",0))>1 else ""
		quick_buttons[i].tooltip_text = Inventory.title(stack) if not stack.is_empty() else "空栏 · 在行囊分配"

func message(text: String) -> void:
	if is_instance_valid(modal_status):
		modal_status.text = text
	if mode=="menu" and not is_instance_valid(modal_status):
		menu_status.text = text
	elif mode=="world":
		notice.text = text
		notice_left = 3.6

func status(state: Dictionary,delta: float) -> void:
	view = state
	if mode!="world" or state.is_empty():
		return
	notice_left = maxf(0.0,notice_left-delta)
	notice.modulate.a = minf(notice_left*2.2,1.0)
	var now: int = Time.get_ticks_msec()
	if now<hud_refresh_at:
		return
	hud_refresh_at = now+80
	fps_label.visible = options.show_fps
	if fps_label.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var time: Dictionary = state.clock
	var minutes: int = posmod(360+int(time.elapsed),1440)
	var seasons: Array[String] = ["春","夏","秋","冬"]
	var season: String = seasons[posmod(floori(float(int(time.day)-1)/7.0),4)]
	clock_label.text = "%s · 第 %d 天   %02d:%02d" % [season,time.day,int(float(minutes)/60.0),minutes%60]
	wallet_label.text = "%d 金币" % int(state.market.gold)
	var settlement: bool = state.zone.id==ZoneManager.HOME and (state.zone.get("frontier",false) or state.zone.get("purposeful_life",false))
	if settlement:
		wallet_label.text += " · 影响 %d" % int(state.market.get("influence",0))
	wallet_label.tooltip_text = "声望 %.1f · %d 位旅人" % [state.market.reputation,state.online_count]
	if settlement:
		wallet_label.tooltip_text += "\n岛上访客 %d / %d" % [state.zone.visitors.size(),int(state.market.get("visitor_cap",0))]
	location_label.text = str(state.zone.get("interior",{}).get("title",ConfigDB.entry("biomes",str(state.zone.biome)).get("name","灰帆岛")))
	var p: Dictionary = state.self
	_refresh_quick_slots(p)
	if p.has("held_slot") and active_quick!=int(p.held_slot):
		select_quick(int(p.held_slot))
	hp_meter.value = 100.0*float(p.hp)/maxf(1.0,float(p.max_hp))
	stamina_meter.value = float(p.stamina)
	food_meter.value = float(p.hunger)
	var status_text: String = ""
	if float(time.countdown)>=0: status_text = "即将入睡  %.1f 秒" % time.countdown
	elif int(state.ready_count)>0: status_text = "准备入睡 %d / %d" % [state.ready_count,state.online_count]
	elif float(state.raid.warning)>0: status_text = "袭营警报  %.1f 秒" % state.raid.warning
	elif float(p.downed)>0: status_text = "等待救援  %.1f 秒" % p.downed
	elif float(p.hunger)<=0.0: status_text = "饥饿耗尽 · 攻速降低，体力停止恢复"
	elif float(p.hunger)<=20.0: status_text = "饥饿过低 · 攻速与体力恢复下降"
	state_bar.text = status_text
	var lesson: int = int(p.get("frontier_lesson",FrontierGuide.COMPLETE))
	var tutorial: bool = lesson>=0 and lesson<FrontierGuide.COMPLETE
	var route_story: Dictionary = state.get("campaign",{})
	var voyage: bool = route_story.get("active",false)
	var commerce: bool = not tutorial and p.has("frontier_lesson") and state.zone.get("frontier",false)
	guide_attention.text = "航海主线  F1" if voyage else "任务手册  F1"
	guide_card.visible = (tutorial or commerce or voyage) and (voyage or state.zone.id==ZoneManager.HOME)
	if guide_card.visible and p.has("held_slot") and state.zone.id==ZoneManager.HOME and not QuestJournal.owns_plot(state) and str(p.get("quest_log",{}).get("tracking","")) in ["","plot"]:
		guide_heading.text = "新手优先 · 圈定家园"
		guide_hint.text = "按 F1 选择地皮。自己的地皮可扩建、巡逻和快速维修。"
		_guide_bearing(IslandPlayer.point(p))
	elif guide_card.visible and tutorial and state.zone.id==ZoneManager.HOME:
		guide_heading.text = "当前任务  %d/%d  %s" % [lesson+1,FrontierGuide.COMPLETE,FrontierGuide.LESSONS[lesson][0]]
		guide_hint.text = FrontierGuide.instruction(lesson,state)
		_guide_bearing(IslandPlayer.point(p))
	elif guide_card.visible and voyage:
		guide_heading.text = "主线 · "+str(route_story.title)
		guide_hint.text = str(route_story.brief)
		_guide_bearing(IslandPlayer.point(p))
	elif guide_card.visible:
		guide_heading.text = "下一步 · 商会委托"
		guide_hint.text = "建造招募板并按 E 查看委托。交付所需货品可赚取金币和声望。"
		guide_direction.hide()
	if panel=="map" and is_instance_valid(last_map):
		last_map.set("state",state)
		last_map.queue_redraw()
	if Time.get_ticks_msec()<refresh_at:
		return
	refresh_at = Time.get_ticks_msec()+500
	if panel=="guide" and is_instance_valid(journal_rows):
		var revision: int = hash([state.self.get("quest_log",{}),state.self.get("frontier_lesson",-1),state.campaign,state.market.plots,state.market.get("order_progress",{}),state.clock.day])
		if revision!=journal_signature:
			journal_signature = revision
			_refresh_journal()
	if panel in ["merchant","homestead","guard","refugee","profession"] and is_instance_valid(service_rows):
		var updates: int = hash([panel,state.self.bag,state.market.gold,state.market.plots,state.zone.get("field_visitors",{}).get(context,{}).get("offers",[]),state.zone.get("field_visitors",{}).get(context,{}).get("equipment",{}),state.zone.get("field_visitors",{}).keys(),state.market.get("professions",{}).get(context,{})])
		if service_signature!=updates:
			service_signature = updates
			_refresh_service()
	var item: Dictionary = {}
	if panel in ["shop","storage","craft","haggle"]:
		item = state.zone.visitors.get(context,{}) if panel=="haggle" else state.zone.buildings.get(context,{})
		if item.is_empty() or IslandPlayer.point(p).distance_to(IslandPlayer.point(item))>155:
			close_panel()
			return
	if panel=="haggle" and is_instance_valid(haggle_timer):
		if item.state not in ["haggle","queue"]:
			close_panel()
			return
		haggle_timer.text = "耐心还有 %.0f 秒" % float(item.patience)
		haggle_amount.text = _haggle_price(item)
	if panel in ["shop","storage","craft","board","bag","build"]:
		var stock_revision: int = hash([item.get("goods",{}),item.get("storage",{}),item.get("prices",{}),item.get("ask_prices",{}),state.clock.day])
		var ledger_revision: int = hash([state.market.ledger,state.market.get("shop_reports",[])]) if panel=="board" and section=="ledger" else 0
		var fingerprint: int = hash([p.bag,p.get("equipment",{}),p.get("quick_slots",[]),stock_revision,item.get("job",{}).get("seconds",0)==0,state.market.gold,state.market.orders,state.market.get("order_progress",{}),state.market.get("demand",[]),state.unlocks,route_story.get("chapter",0),ledger_revision,p.get("accepted_orders",{}),state.clock.day])
		if fingerprint!=signature:
			signature = fingerprint
			_refresh_rows()

func _guide_bearing(origin: Vector2) -> void:
	guide_direction.visible = not guide_marker.is_empty()
	if guide_marker.is_empty():
		return
	var route: Vector2 = Vector2(guide_marker.pos)-origin
	var magnitude: float = route.length()
	if magnitude<32.0:
		guide_direction.text = str(guide_marker.name)+"  ·  已抵达"
		return
	var direction: String = ("向东" if route.x>0 else "向西") if absf(route.x)>absf(route.y) else ("向南" if route.y>0 else "向北")
	guide_direction.text = "%s  ·  %s %d 格" % [guide_marker.name,direction,ceili(magnitude/32.0)]

func close_panel() -> void:
	if panel in ["avatar","display"] and not previous_page.is_empty():
		var previous: String = previous_page
		_close()
		_restore_page(previous)
	else:
		_close()

func _close(release: bool=true) -> void:
	if release and panel in ["shop","storage","craft"]:
		lock_closed.emit()
	if is_instance_valid(modal):
		modal.hide()
		modal.queue_free()
	modal = null
	frame = null
	content = null
	panel = ""
	context = ""
	modal_status = null
	rows = null
	secondary = null
	detail = null
	footer = null
	last_map = null
	lobby_rooms = null
	haggle_timer = null
	haggle_amount = null
	price_input = null

func _modal(title: String,width: int,height: int,bottom: bool=false) -> VBoxContainer:
	modal = Control.new()
	modal.name = "Modal"
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(modal)
	var fade: ColorRect = ColorRect.new()
	fade.color = Color(0.10,0.14,0.11,0.44 if bottom else 0.62)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(fade)
	frame = PanelContainer.new()
	frame.name = "PaperFrame"
	frame.add_theme_stylebox_override("panel",IslandTheme.frame())
	modal.add_child(frame)
	var fit: Callable = _fit_modal.bind(frame,Vector2(width,height),bottom)
	modal.resized.connect(fit)
	frame.minimum_size_changed.connect(fit)
	var shell: VBoxContainer = _stack(frame,8)
	var banner: PanelContainer = PanelContainer.new()
	banner.add_theme_stylebox_override("panel",IslandTheme.brush("mint",13))
	shell.add_child(banner)
	var heading: HBoxContainer = _strip(banner)
	var header: Label = _label(title,28)
	header.add_theme_font_override("font",IslandTheme.bold())
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(header)
	var close: Button = _button("关闭  Esc",close_panel,34)
	close.custom_minimum_size.x = 101
	heading.add_child(close)
	close.visible = panel!="sailing"
	content = _stack(shell,9)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_line(shell)
	footer = _strip(shell,8)
	modal_status = _label("",14,TEAL,true)
	modal_status.custom_minimum_size.y = 28
	modal_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(modal_status)
	fit.call()
	if not options.reduced_motion:
		frame.modulate.a = 0.0
		create_tween().bind_node(frame).tween_property(frame,"modulate:a",1.0,0.11)
	return content

func _fit_modal(paper: PanelContainer,preferred: Vector2,bottom: bool) -> void:
	if paper!=frame:
		return
	var canvas: Vector2 = modal.size
	var available: Vector2 = (canvas-Vector2(36.0,52.0 if bottom else 36.0)).max(Vector2.ONE)
	paper.size = preferred.min(available).max(paper.get_combined_minimum_size())
	# Rigid columns keep their minimum widths. Scale only if their layout would overflow.
	var factor: float = minf(1.0,minf(available.x/paper.size.x,available.y/paper.size.y))
	paper.scale = Vector2.ONE*factor
	var space: Vector2 = canvas-paper.size*factor
	paper.position = Vector2(space.x*0.5,space.y-31.0 if bottom else space.y*0.5)

func _emit(action: String,args: Dictionary) -> void:
	interaction.emit(action,args)

func _field(parent: VBoxContainer,label: String,initial: String) -> LineEdit:
	parent.add_child(_label(label,15,MUTED))
	var field: LineEdit = LineEdit.new()
	field.text = initial
	field.custom_minimum_size.y = 38
	field.max_length = 90
	parent.add_child(field)
	return field

func _number(parent: Control,label: String,value: int,minimum: int,maximum: int) -> SpinBox:
	var row: HBoxContainer = _strip(parent)
	var caption: Label = _label(label,15,MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var field: SpinBox = SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value = value
	field.custom_minimum_size.x = 109
	row.add_child(field)
	return field

func _option(parent: Control,label: String,options: Array,initial: int) -> OptionButton:
	var row: HBoxContainer = _strip(parent)
	var caption: Label = _label(label,15,MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var field: OptionButton = OptionButton.new()
	field.custom_minimum_size = Vector2(142,34)
	for option: String in options:
		field.add_item(option)
	field.selected = initial
	row.add_child(field)
	return field

func open_setup(new_mode: String) -> void:
	_close()
	panel = "setup"
	setup_mode = new_mode
	var body: VBoxContainer = _modal("创建局域网房间" if new_mode=="host" else "开垦新家园",950,641)
	var spread: HBoxContainer = _strip(body,14)
	_stretch(spread)
	var identity_card: PanelContainer = _card(spread)
	identity_card.custom_minimum_size.x = 300
	var identity: VBoxContainer = _stack(identity_card,9)
	identity.add_child(_label("旅人",22,TEAL))
	name_field = _field(identity,"旅人昵称","岛主")
	world_name_field = _field(identity,"家园名称","灰帆岛")
	if new_mode=="host":
		room_field = _field(identity,"房间名称","灰帆岛")
		game_port = _number(identity,"游戏端口",41235,1024,65535)
		discovery_field = _number(identity,"发现端口",41234,1024,65535)
	else:
		room_field = null
	var portrait: AvatarPreview = AvatarPreview.new()
	portrait.appearance = appearance
	portrait.custom_minimum_size.y = 150
	identity.add_child(portrait)
	identity.add_child(_button("编辑角色外观",open_appearance.bind("setup"),36))
	var sheet: PanelContainer = _card(spread)
	_stretch(sheet)
	var settings: VBoxContainer = _scroll(sheet)
	settings.add_child(_label("世界规则",22,TEAL))
	rules_fields = {}
	rules_fields.map_scale = _number(settings,"地图长宽倍数（10 倍为 100 倍面积）",1,1,10)
	rules_fields.day_duration_sec = _number(settings,"游戏日长度（分钟）",15,5,120)
	rules_fields.enable_raid = _option(settings,"定期袭营",["开启","关闭"],0)
	rules_fields.raid_interval_days = _number(settings,"袭营间隔（天）",5,3,10)
	rules_fields.raid_trigger_mode = _option(settings,"袭营触发",["全员警报","家园有人才触发"],0)
	rules_fields.raid_difficulty = _option(settings,"袭营难度",["休闲","标准","硬核"],1)
	rules_fields.economy_mode = _option(settings,"经济模式",["共享金库","独立店铺"],0)
	rules_fields.max_shops_per_player = _option(settings,"每人最多地皮",["1","3","不限"],0)
	rules_fields.death_penalty = _option(settings,"死亡惩罚",["无惩罚","扣除 10% 金币","掉落未绑定物品","倒地待救"],3)
	rules_fields.dungeon_reset_days = _option(settings,"探索区刷新间隔",["1 天","3 天","7 天","仅手动"],1)
	rules_fields.loot_ownership = _option(settings,"怪物掉落",["公共拾取","个人掉落"],1)
	modal_status.text = "新家园使用独立存档"
	if new_mode=="host" and save_available:
		footer.add_child(_button("用已有家园开房",func() -> void: open_saves(_setup_values()),40))
	footer.add_child(_button("登岛",func() -> void: start_requested.emit(setup_mode,_setup_values()),42,true))

func _setup_values() -> Dictionary:
	var options: Dictionary = {}
	for key: String in rules_fields:
		var field: Control = rules_fields[key]
		options[key] = int((field as SpinBox).value) if field is SpinBox else (field as OptionButton).selected
	options.day_duration_sec = int(options.day_duration_sec)*60
	options.enable_raid = int(options.enable_raid)==0
	options.max_shops_per_player = [1,3,0][int(options.max_shops_per_player)]
	options.dungeon_reset_days = [1,3,7,0][int(options.dungeon_reset_days)]
	options.name = name_field.text.strip_edges()
	options.world_name = world_name_field.text.strip_edges()
	options.new_slot = true
	options.room = room_field.text if room_field!=null else "灰帆岛"
	options.port = int(game_port.value) if setup_mode=="host" else NetworkManager.GAME_PORT
	options.discovery = int(discovery_field.value) if setup_mode=="host" else NetworkManager.DISCOVERY_PORT
	return options

var setup_draft: Dictionary = {}

func _remember_setup() -> void:
	if panel!="setup":
		return
	setup_draft = {"name":name_field.text,"world_name":world_name_field.text}
	for key: String in rules_fields:
		var field: Control = rules_fields[key]
		setup_draft[key] = int((field as SpinBox).value) if field is SpinBox else (field as OptionButton).selected
	if setup_mode=="host":
		setup_draft.room = room_field.text
		setup_draft.port = game_port.value
		setup_draft.discovery = discovery_field.value

func _restore_page(previous: String) -> void:
	match previous:
		"pause":
			show_panel("pause")
		"setup":
			open_setup(setup_mode)
			name_field.text = str(setup_draft.get("name",name_field.text))
			world_name_field.text = str(setup_draft.get("world_name",world_name_field.text))
			for key: String in rules_fields:
				if setup_draft.has(key):
					var field: Control = rules_fields[key]
					if field is SpinBox: (field as SpinBox).value = setup_draft[key]
					else: (field as OptionButton).selected = setup_draft[key]
			if setup_mode=="host":
				room_field.text = str(setup_draft.get("room",room_field.text))
				game_port.value = float(setup_draft.get("port",game_port.value))
				discovery_field.value = float(setup_draft.get("discovery",discovery_field.value))
		"lobby":
			open_lobby()
			name_field.text = str(setup_draft.get("name",name_field.text))
			ip_field.text = str(setup_draft.get("ip",ip_field.text))
			discovery_field.value = float(setup_draft.get("discovery",discovery_field.value))

func open_appearance(previous: String="title") -> void:
	_remember_setup()
	if previous=="lobby":
		setup_draft = {"name":name_field.text,"ip":ip_field.text,"discovery":discovery_field.value}
	var initial: Dictionary = appearance
	if mode=="world" and not view.is_empty():
		initial = view.self.get("appearance",appearance)
	var draft: Dictionary = AvatarArt.normalize(initial)
	_close()
	panel = "avatar"
	previous_page = previous
	var body: VBoxContainer = _modal("角色外观",780,586)
	var columns: HBoxContainer = _strip(body,13)
	_stretch(columns)
	var stand: PanelContainer = _card(columns,Color("#b8bc9e"))
	stand.custom_minimum_size.x = 237
	var rig: VBoxContainer = _stack(stand,7)
	rig.add_child(_label("旅人预览",19,TEAL))
	var preview: AvatarPreview = AvatarPreview.new()
	preview.appearance = draft
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size.y = 230
	rig.add_child(preview)
	rig.add_child(_button("切换行走预览",func() -> void: preview.walking = not preview.walking))
	var sheet: PanelContainer = _card(columns)
	_stretch(sheet)
	var controls: VBoxContainer = _scroll(sheet)
	var selectors: Dictionary = {}
	for key: String in AvatarArt.FIELDS:
		var field: OptionButton = _option(controls,str(AvatarArt.LABELS[key]),AvatarArt.FIELDS[key],int(draft[key]))
		selectors[key] = field
		field.item_selected.connect(func(index: int) -> void:
			draft[key] = index
			preview.appearance = draft)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.randomize()
	rig.add_child(_button("随机外观",func() -> void:
		var roll: Dictionary = AvatarArt.random_style(random)
		for key: String in selectors:
			draft[key] = roll[key]
			(selectors[key] as OptionButton).select(int(roll[key]))
		preview.appearance = draft))
	footer.add_child(_button("应用外观",func() -> void:
		appearance = AvatarArt.normalize(draft)
		appearance_changed.emit(appearance)
		_close()
		_restore_page(previous),42,true))

func open_display(previous: String="title",page: String="video") -> void:
	_close()
	panel = "display"
	previous_page = previous
	var body: VBoxContainer = _modal("设置",630,444)
	var tabs: HBoxContainer = _strip(body,6)
	for row: Array in [["video","画面"],["audio","声音"],["access","辅助与按键"]]:
		var mode_key: String = row[0]
		var tab: Button = _button(str(row[1]),open_display.bind(previous,mode_key),33,mode_key==page)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	_line(body)
	match page:
		"audio":
			_setting_slider(body,"操作音效",0.0,1.0,float(options.effects),func(value: float) -> void: _set_option("effects",value))
			_setting_slider(body,"环境声音",0.0,1.0,float(options.ambience),func(value: float) -> void: _set_option("ambience",value))
		"access":
			_setting_toggle(body,"减少动态效果","reduced_motion")
			_setting_toggle(body,"显示远程瞄准线","aim_preview")
			body.add_child(_label("WASD 移动 · Shift 跑步 · E 互动",14,INK,true))
			body.add_child(_label("1–5 快捷栏 · I 行囊 · B 建造 · M 地图 · F1 任务",14,INK,true))
			body.add_child(_label("Z 播种 · C 浇水 · F 施肥 · G 收获",14,INK,true))
		_:
			_setting_slider(body,"亮度",0.45,1.0,brightness,func(value: float) -> void:
				brightness = value
				apply_brightness()
				brightness_changed.emit(value))
			var pacing: HBoxContainer = _strip(body)
			pacing.add_child(_label("帧率上限",16,TEAL))
			var frames: OptionButton = OptionButton.new()
			frames.custom_minimum_size = Vector2(125,32)
			for caption: String in ["60 帧","120 帧","不限"]:
				frames.add_item(caption)
			frames.select(maxi(0,FRAME_LIMITS.find(Engine.max_fps)))
			frames.item_selected.connect(func(index: int) -> void: frame_limit_changed.emit(FRAME_LIMITS[index]))
			pacing.add_child(frames)
			var display_modes: HBoxContainer = _strip(body,18)
			_setting_toggle(display_modes,"全屏","fullscreen")
			_setting_toggle(display_modes,"垂直同步","vsync")
			_setting_toggle(display_modes,"显示帧率","show_fps")
	footer.add_child(_button("恢复默认",func() -> void:
		brightness = 0.77
		apply_brightness()
		brightness_changed.emit(brightness)
		frame_limit_changed.emit(120)
		for key: String in OPTION_DEFAULTS:
			_set_option(key,OPTION_DEFAULTS[key])
		open_display(previous,page)))
	footer.add_child(_button("完成",close_panel,39,true))

func _set_option(key: String,value: Variant) -> void:
	options[key] = value
	option_changed.emit(key,value)

func _setting_toggle(body: Control,caption: String,key: String) -> void:
	var toggle: CheckButton = CheckButton.new()
	toggle.text = caption
	toggle.button_pressed = bool(options[key])
	toggle.toggled.connect(func(value: bool) -> void: _set_option(key,value))
	body.add_child(toggle)

func _setting_slider(body: Control,caption: String,minimum: float,maximum: float,value: float,action: Callable) -> void:
	body.add_child(_label(caption,17,TEAL))
	var line: HBoxContainer = _strip(body)
	var slider: HSlider = HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size.y = 29
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(slider)
	var percent: Label = _label("%d%%" % roundi(value*100.0))
	percent.custom_minimum_size.x = 51
	line.add_child(percent)
	slider.value_changed.connect(func(adjusted: float) -> void:
		percent.text = "%d%%" % roundi(adjusted*100.0)
		action.call(adjusted))

func open_lobby() -> void:
	_close()
	panel = "lobby"
	var body: VBoxContainer = _modal("局域网大厅",940,522)
	var columns: HBoxContainer = _strip(body,14)
	_stretch(columns)
	var found: PanelContainer = _card(columns)
	_stretch(found)
	var discovery: VBoxContainer = _stack(found)
	discovery.add_child(_label("附近房间",21,TEAL))
	lobby_rooms = _scroll(discovery,280)
	var direct: PanelContainer = _card(columns)
	direct.custom_minimum_size.x = 320
	var controls: VBoxContainer = _stack(direct,9)
	controls.add_child(_label("手动加入",21,TEAL))
	name_field = _field(controls,"旅人昵称","旅人")
	ip_field = _field(controls,"主机地址","")
	ip_field.placeholder_text = "192.168.1.20:41235"
	discovery_field = _number(controls,"广播发现端口",NetworkManager.DISCOVERY_PORT,1024,65535)
	controls.add_child(_button("编辑角色外观",open_appearance.bind("lobby")))
	footer.add_child(_button("刷新房间",func() -> void:
		if NetworkManager.start_discovery(int(discovery_field.value))!=OK:
			message("发现端口被占用，仍可输入主机地址加入。")
		_rooms_updated()))
	footer.add_child(_button("加入房间",_direct_join,41,true))
	NetworkManager.start_discovery()
	_rooms_updated()

func _rooms_updated() -> void:
	if panel!="lobby" or not is_instance_valid(lobby_rooms):
		return
	_clear(lobby_rooms)
	if NetworkManager.rooms.is_empty():
		lobby_rooms.add_child(_label("等待同一局域网的房间广播。",16,MUTED,true))
	for room: Dictionary in NetworkManager.rooms.values():
		var card: PanelContainer = _card(lobby_rooms,IslandTheme.PAPER)
		var row: HBoxContainer = _strip(card,9)
		var names: VBoxContainer = _stack(row,2)
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		names.add_child(_label(str(room.room_name),18))
		names.add_child(_label("第 %d 天 · %d / 8 人" % [room.day,room.player_count],14,MUTED))
		row.add_child(_button("加入",func() -> void: join_requested.emit(room.address,int(room.port),name_field.text),41,true))

func _direct_join() -> void:
	var text: String = ip_field.text.strip_edges()
	var port: int = NetworkManager.GAME_PORT
	if text.begins_with("[") and text.contains("]"):
		var ending: int = text.find("]")
		if ending+2<text.length(): port = text.substr(ending+2).to_int()
		text = text.substr(1,ending-1)
	elif text.count(":")==1:
		port = text.get_slice(":",1).to_int()
		text = text.get_slice(":",0)
	if text.is_empty() or port<1 or port>65535:
		message("请输入有效的主机地址和端口。")
	else:
		join_requested.emit(text,port,name_field.text)

func show_panel(name: String,id: String="") -> void:
	if view.is_empty():
		return
	_close()
	panel = name
	context = id
	search_term = ""
	section = "all"
	selected = ""
	selected_side = ""
	qty = 1
	signature = 0
	var titles: Dictionary = {"build":"建造手册","bag":"行囊","shop":"货架与定价","storage":"补货箱","guide":"任务手册","sail":"港口航线",
		"craft":"工坊","board":"商会账册","haggle":"与顾客交谈","map":"群岛地图","pause":"家园菜单",
		"merchant":"行脚商人","homestead":"地皮与警卫","guard":"警卫装备与巡逻","refugee":"旅途来客","profession":"住民货架"}
	match name:
		"pause":
			_pause(_modal(titles[name],465,588))
		"guide":
			_guide_book(_modal(titles[name],775,626))
		"sail":
			_route_manifest(_modal(titles[name],810,591))
		"map":
			var zone_name: String = str(view.zone.get("interior",{}).get("title",ConfigDB.entry("biomes",view.zone.biome).get("name","灰帆岛")))
			_map(_modal(zone_name+" · 地图",953,588))
		"haggle":
			_haggle(_modal(titles[name],895,322,true),id)
		"shop","storage":
			_container(_modal(titles[name],1020,651),name=="shop")
		"merchant","homestead","guard","refugee","profession":
			_service_panel(_modal(titles[name],820,610))
		"build","bag","craft","board":
			var body: VBoxContainer = _modal(titles[name],1030,652)
			_search(body)
			if name=="build":
				_tabs(body,GROUPS)
			elif name=="craft" and view.self.has("held_slot"):
				_tabs(body,{"all":"制作配方","gear":"重铸与成长"})
			elif name=="bag" and view.self.has("held_slot"):
				_tabs(body,{"all":"随身行囊","gear":"穿戴部位"})
			elif name=="board":
				_tabs(body,{"all":"委托","staff":"雇员","supplies":"补给","land":"地契","ledger":"账目","routes":"航线"})
			var columns: HBoxContainer = _strip(body,12)
			_stretch(columns)
			rows = _scroll(columns,510)
			var sheet: PanelContainer = _card(columns,Color("#d1c19f"))
			sheet.custom_minimum_size.x = 294
			detail = _scroll(sheet)
			_refresh_rows()

func _search(body: VBoxContainer) -> void:
	var search: LineEdit = LineEdit.new()
	search.placeholder_text = "搜索名称"
	search.name = "Search"
	search.custom_minimum_size.y = 34
	body.add_child(search)
	search.text_changed.connect(func(text: String) -> void:
		search_term = text.strip_edges().to_lower()
		_refresh_rows())

func _tabs(parent: VBoxContainer,categories: Dictionary) -> void:
	var line: HBoxContainer = _strip(parent,6)
	var group: ButtonGroup = ButtonGroup.new()
	for id: String in categories:
		var tab: Button = _button(str(categories[id]),_choose_section.bind(id),34)
		tab.button_group = group
		tab.toggle_mode = true
		tab.button_pressed = id==section
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(tab)

func _choose_section(id: String) -> void:
	section = id
	selected = ""
	_refresh_rows()

func _matches(value: String) -> bool:
	return search_term.is_empty() or value.to_lower().contains(search_term)

func _refresh_rows() -> void:
	if not is_instance_valid(rows) or view.is_empty():
		return
	var left_scroll: ScrollContainer = rows.get_parent()
	var before: int = left_scroll.scroll_vertical
	_clear(rows)
	match panel:
		"bag": _bag_rows()
		"build": _building_rows()
		"craft": _craft_rows()
		"board": _guild_rows()
		"shop","storage": _container_rows()
	left_scroll.set_deferred("scroll_vertical",before)

func _empty(parent: VBoxContainer,text: String) -> void:
	parent.add_child(_label(text,16,MUTED,true))

func _heading(parent: VBoxContainer,title: String,description: String="") -> void:
	parent.add_child(_label(title,22,TEAL,true))
	if not description.is_empty():
		parent.add_child(_label(description,15,MUTED,true))

func _art_button(parent: Control, caption: String, icon: Texture2D, action: Callable, wide: int=0, height: int=64) -> Button:
	var button: Button = _button(caption,action,height)
	button.custom_minimum_size.x = wide
	button.clip_text = true
	button.icon = icon
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",34)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = caption
	parent.add_child(button)
	return button

func _bag_rows() -> void:
	if section=="gear":
		_equipment_rows()
		return
	var bag: Dictionary = view.self.bag
	bag_buttons.clear()
	rows.add_child(_label("%d / %d 格" % [bag.size(),Inventory.CAPACITY],16,MUTED))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	rows.add_child(grid)
	var keys: Array = []
	for key: String in bag:
		if _matches(Inventory.title(bag[key])):
			keys.append(key)
	if not keys.has(selected):
		selected = str(keys[0]) if not keys.is_empty() else ""
	var count: int = maxi(keys.size(),Inventory.CAPACITY) if search_term.is_empty() else keys.size()
	for i: int in range(count):
		if i>=keys.size():
			var blank: Button = _button("",func() -> void: pass,54)
			blank.disabled = true
			blank.custom_minimum_size.x = 51
			grid.add_child(blank)
			continue
		var key: String = str(keys[i])
		var item: Dictionary = bag[key]
		var button: Button = _art_button(grid,"",AssetLoader.item_icon(item.id,int(item.q)),_select_record.bind(key),51,54)
		button.tooltip_text = Inventory.title(item)
		var n: Label = _label(str(item.n),11,INK)
		n.position = Vector2(33,36)
		button.add_child(n)
		bag_buttons[key] = button
		_selection_style(button,key==selected)
	_bag_detail()

func _select_record(key: String) -> void:
	selected = key
	match panel:
		"bag":
			for id: String in bag_buttons:
				_selection_style(bag_buttons[id],id==key)
			_bag_detail()
		"build": _building_detail()
		"craft": _craft_detail()
		"board": _guild_detail()

func _bag_detail() -> void:
	_clear(detail)
	var stack: Dictionary = view.self.bag.get(selected,{})
	if stack.is_empty():
		_empty(detail,"选择物品查看详情。")
		return
	var item: Dictionary = ConfigDB.entry("items",stack.id)
	detail.add_child(_icon(stack,102))
	detail.add_child(_label(Inventory.title(stack),22,_grade_tint(Inventory.rating(stack)),true))
	detail.add_child(_label("锻造品质 %s · %d 件" % [QualityTier.NAMES[int(stack.q)],stack.n] if not stack.affixes.is_empty() else "%d 件" % stack.n,15,MUTED))
	_line(detail)
	var labels: Dictionary = {"attack":"攻击","defense":"防御","hunger_restore":"饥饿恢复","hp_restore":"生命恢复","sell_price":"基础价值"}
	for field: String in labels:
		var value: float = float(item.stats.get(field,0))
		if value>0:
			detail.add_child(_label("%s  %s" % [labels[field],value],15))
	for trait_id: String in stack.affixes:
		var effect: Dictionary = ConfigDB.entry("affixes",trait_id)
		detail.add_child(_label(str(effect.get("name",trait_id)),15,TEAL,true))
	var verbs: Dictionary = {"seed":"选为种子","consumable":"食用","weapon":"装备","armor":"装备","tool":"装备"}
	if view.self.has("held_slot"):
		verbs = {"armor":"穿戴 / 卸下"}
		if not str(item.get("blueprint_type","" )).is_empty():
			verbs[item.category] = "研读图纸"
	if verbs.has(item.category):
		detail.add_child(_button(str(verbs[item.category]),func() -> void: _emit("bag_use",{"key":selected}),41,true))
	detail.add_child(_label("放入快捷栏",15,TEAL))
	var selector: HBoxContainer = _strip(detail,4)
	var assigned: Array = view.self.get("quick_slots",[])
	for index: int in range(5):
		var in_slot: bool = index<assigned.size() and assigned[index]==selected
		var button: Button = _button(str(index+1),func() -> void:
			_emit("quick_assign",{"slot":index,"key":"" if in_slot else selected}),31)
		selector.add_child(button)
		button.custom_minimum_size.x = 32
		_selection_style(button,in_slot)
	if view.self.has("held_slot"):
		detail.add_child(_label("1–5 选中物品，Q 使用手中物品。",14,MUTED,true))
	if not stack.affixes.is_empty():
		detail.add_child(_button("拆解",func() -> void: _emit("salvage",{"key":selected})))

func _building_rows() -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",7)
	rows.add_child(grid)
	var eligible: Array[String] = []
	for spec: Dictionary in ConfigDB.rows("buildings"):
		if (section!="all" and section!=spec.category) or not _matches(spec.name):
			continue
		eligible.append(str(spec.id))
		var asset: Texture2D = AssetLoader.texture(WorldArt.catalog_path("buildings",spec),str(spec.id))
		var locked: bool = not VoyageCampaign.permits(view.get("campaign",{}),VoyageCampaign.building_stage(str(spec.id)))
		_art_button(grid,str(spec.name)+(" · 待解锁" if locked else ""),asset,_select_record.bind(str(spec.id)),154,47)
	if not eligible.has(selected):
		selected = eligible[0] if not eligible.is_empty() else ""
	_building_detail()

func _building_detail() -> void:
	_clear(detail)
	var spec: Dictionary = ConfigDB.entry("buildings",selected)
	if spec.is_empty():
		_empty(detail,"当前分类中没有符合条件的建筑。")
		return
	detail.add_child(_texture(WorldArt.catalog_path("buildings",spec),110,98))
	_heading(detail,str(spec.name),"%s · %d × %d 地块" % [GROUPS.get(spec.category,"设施"),spec.grid_size[0],spec.grid_size[1]])
	_line(detail)
	var ready: bool = _ingredients(detail,spec.build_cost)
	var rank: int = VoyageCampaign.building_stage(str(spec.id))
	var plan: String = str(spec.get("unlock_blueprint_id",""))
	var missing_plan: bool = not plan.is_empty() and not view.unlocks.has(plan)
	var locked: bool = not VoyageCampaign.permits(view.get("campaign",{}),rank)
	if locked:
		detail.add_child(_label(VoyageCampaign.requirement(rank),15,RED,true))
	if missing_plan:
		detail.add_child(_label("先从行脚商人购入并研读限定图纸",15,RED,true))
	detail.add_child(_label("左键拖放 · R 旋转" if Construction.brushable(spec) else "左键放置 · R 旋转",14,MUTED))
	detail.add_child(_label("V 移动已有设施 · X 拆除",14,MUTED))
	var place: Button = _button("进入放置",func() -> void:
		selection_changed.emit("place",selected)
		close_panel(),41,true)
	place.disabled = not ready or locked or missing_plan
	detail.add_child(place)

func _ingredients(parent: VBoxContainer,ingredients: Array) -> bool:
	parent.add_child(_label("所需材料",16,TEAL))
	var ready: bool = true
	for part: Dictionary in ingredients:
		var item: Dictionary = ConfigDB.entry("items",part.item_id)
		var count: int = Inventory.count(view.self.bag,str(part.item_id))
		var need: bool = count>=int(part.count)
		ready = ready and need
		var row: HBoxContainer = _strip(parent,7)
		row.add_child(_icon({"id":part.item_id},26))
		var title: Label = _label(str(item.name),15)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		row.add_child(_label("%d / %d" % [count,part.count],14,TEAL if need else RED))
	return ready

func _craft_rows() -> void:
	var building: Dictionary = view.zone.buildings.get(context,{})
	if building.is_empty():
		return
	var station: Dictionary = ConfigDB.entry("buildings",building.kind)
	if section=="gear":
		_reforge_rows(station)
		return
	_heading(rows,str(station.name))
	if building.has("job"):
		var job: Dictionary = building.job
		var product: Dictionary = ConfigDB.entry("items",job.id)
		var label: String = "取出 %s ×%d" % [product.name,job.n] if float(job.seconds)<=0 else "%s 正在加工" % product.name
		var collect: Button = _art_button(rows,label,AssetLoader.item_icon(job.id,int(job.q)),func() -> void: _emit("collect_job",{"container":context}),0,49)
		collect.disabled = float(job.seconds)>0
	var eligible: Array[String] = []
	for recipe: Dictionary in ConfigDB.rows("recipes"):
		var product: Dictionary = ConfigDB.entry("items",recipe.output_item_id)
		if recipe.station_type!=station.get("station") or not _matches(product.name):
			continue
		eligible.append(str(recipe.id))
		var sealed: bool = not VoyageCampaign.permits(view.get("campaign",{}),VoyageCampaign.recipe_stage(str(recipe.id))) or (recipe.unlock_blueprint_id!=null and not view.unlocks.has(recipe.unlock_blueprint_id))
		_art_button(rows,"%s ×%d%s" % [product.name,recipe.output_count," · 待解锁" if sealed else ""],
			AssetLoader.item_icon(product.id,1),_select_record.bind(str(recipe.id)),0,42)
	if not eligible.has(selected):
		selected = eligible[0] if not eligible.is_empty() else ""
	_craft_detail()

func _craft_detail() -> void:
	_clear(detail)
	if section=="gear":
		_reforge_detail()
		return
	var recipe: Dictionary = ConfigDB.entry("recipes",selected)
	if recipe.is_empty():
		_empty(detail,"从清单中选择配方。")
		return
	var item: Dictionary = ConfigDB.entry("items",recipe.output_item_id)
	detail.add_child(_icon({"id":item.id},94))
	_heading(detail,"%s ×%d" % [item.name,recipe.output_count])
	_line(detail)
	var materials: bool = _ingredients(detail,recipe.inputs)
	if view.self.has("held_slot"):
		var building: Dictionary = view.zone.buildings.get(context,{})
		var estimate: Dictionary = Crafting.estimate(view.zone,view.self,building,str(recipe.id))
		if estimate.has("mastery"):
			detail.add_child(_label("配方熟练度 %d · 已制作 %d 件" % [int(estimate.mastery),int(estimate.completed)],15,TEAL,true))
			if estimate.has("minimum") and estimate.has("maximum"):
				detail.add_child(_label("预计品质 %s — %s" % [QualityTier.NAMES[int(estimate.minimum)],QualityTier.NAMES[int(estimate.maximum)]],14,MUTED,true))
	var rank: int = VoyageCampaign.recipe_stage(str(recipe.id))
	var chapter_locked: bool = not VoyageCampaign.permits(view.get("campaign",{}),rank)
	var locked: bool = recipe.unlock_blueprint_id!=null and not view.unlocks.has(recipe.unlock_blueprint_id)
	if chapter_locked:
		detail.add_child(_label(VoyageCampaign.requirement(rank),14,RED,true))
	elif locked:
		detail.add_child(_label("需要对应配方卷轴。",14,RED))
	var action: Button = _button("开始加工",func() -> void: _emit("craft",{"container":context,"id":selected}),40,true)
	action.disabled = not materials or chapter_locked or locked or view.zone.buildings.get(context,{}).has("job")
	detail.add_child(action)

func _container(body: VBoxContainer,shop: bool) -> void:
	_search(body)
	var layout: HBoxContainer = _strip(body,12)
	_stretch(layout)
	var a: PanelContainer = _card(layout)
	var b: PanelContainer = _card(layout,Color("#d1c19f"))
	_stretch(a)
	_stretch(b)
	var first: VBoxContainer = _stack(a)
	first.add_child(_label("随身行囊",20,TEAL))
	rows = _scroll(first,321)
	var second: VBoxContainer = _stack(b)
	second.add_child(_label("展示商品" if shop else "箱中物品",20,TEAL))
	secondary = _scroll(second,321)
	var tools: HBoxContainer = _strip(body,13)
	var n: SpinBox = _number(tools,"操作数量",1,1,99)
	n.value_changed.connect(func(value: float) -> void: qty = int(value))
	if shop:
		price_input = _number(tools,"每件金币",0,0,IslandMarket.MAX_UNIT_PRICE)
		price_input.name = "UnitPrice"
		price_input.tooltip_text = "输入整数金币。0 使用随供需浮动的市价。"
		price_input.get_line_edit().name = "UnitPriceEntry"
		tools.add_child(_label("0 随市价",14,MUTED))
		footer.add_child(_button("应用定价",_transfer.bind("price")))
	footer.add_child(_button("取回",_transfer.bind("take")))
	footer.add_child(_button("上架" if shop else "放入",_transfer.bind("put"),40,true))
	_refresh_rows()

func _container_rows() -> void:
	_clear(secondary)
	var facility: Dictionary = view.zone.buildings.get(context,{})
	if facility.is_empty():
		return
	var goods: Dictionary = facility.goods if panel=="shop" else facility.storage
	if selected_side=="stock" and not goods.has(selected) or selected_side=="bag" and not view.self.bag.has(selected):
		selected = ""
		selected_side = ""
	if goods.is_empty():
		_empty(secondary,"这里还没有物品。")
	for side: String in ["bag","stock"]:
		var stacks: Dictionary = view.self.bag if side=="bag" else goods
		var list: VBoxContainer = rows if side=="bag" else secondary
		for key: String in stacks:
			var item: Dictionary = stacks[key]
			var caption: String = "%s ×%d" % [Inventory.title(item),item.n]
			if not _matches(caption):
				continue
			if side=="stock" and panel=="shop":
				var source: String = "标价" if int(facility.get("ask_prices",{}).get(key,0))>0 else "市价"
				caption += " · %s %d 金币" % [source,_price(item,facility,key)]
			var button: Button = _art_button(list,caption,AssetLoader.item_icon(item.id,int(item.q)),_select_stock.bind(key,side),0,42)
			if side=="bag" and "bound" in ConfigDB.entry("items",item.id).tags:
				button.disabled = true
			elif key==selected and side==selected_side:
				IslandTheme.primary(button)

func _select_stock(key: String,side: String) -> void:
	if is_instance_valid(price_input) and (selected!=key or selected_side!=side):
		var facility: Dictionary = view.zone.buildings.get(context,{})
		price_input.value = int(facility.get("ask_prices",{}).get(key,0))
	selected = key
	selected_side = side
	_refresh_rows()

func _transfer(action: String) -> void:
	var needed: String = "bag" if action=="put" else "stock"
	if selected.is_empty() or selected_side!=needed:
		message("先选择左侧行囊中的物品。" if needed=="bag" else "先选择右侧容器中的物品。")
		return
	var request: Dictionary = {"container":context,"key":selected,"count":qty}
	if is_instance_valid(price_input) and action!="take":
		price_input.apply()
		var listed: int = int(price_input.value)
		var facility: Dictionary = view.zone.buildings.get(context,{})
		var legacy_ratio: float = float(facility.get("prices",{}).get(selected,1.0))
		if action=="put" and listed==0 and not facility.get("ask_prices",{}).has(selected) and not is_equal_approx(legacy_ratio,1.0):
			request.ratio = legacy_ratio
		else:
			request.unit_price = listed
	_emit(action,request)

func _price(row: Dictionary,shelf: Dictionary,key: String) -> int:
	return IslandMarket.posted_price(row,shelf,key,view.market.history,int(view.clock.day),view.market.get("demand",[]))

func _guild_rows() -> void:
	var ids: Array[String] = []
	match section:
		"all":
			var demand: PackedStringArray = []
			for tag: String in view.market.get("demand",[]):
				demand.append(str(IslandMarket.DEMAND_LABELS.get(tag,tag)))
			if not demand.is_empty():
				_heading(rows,"今日热销  "+ "、".join(demand),"热销商品的参考价上浮 15%。")
			rows.add_child(_label("%d / %d 座货架有货 · 访客上限 %d" % [
				int(view.market.get("stocked_shelves",0)),int(view.market.get("total_shelves",0)),int(view.market.visitor_cap)],15,MUTED))
			_line(rows)
			var sorted_orders: Array = view.market.orders.keys()
			sorted_orders.sort_custom(func(a: String,b: String) -> bool:
				return a.begins_with("order_frontier_") and not b.begins_with("order_frontier_"))
			for id: String in sorted_orders:
				var order: Dictionary = ConfigDB.entry("npcs",id)
				if _matches(order.name):
					ids.append(id)
					var count: int = int(view.market.get("order_progress",{}).get(id,0))
					var label: String = "%s  %d / %d" % [order.name,count,order.count]
					_art_button(rows,label,AssetLoader.item_icon(order.item_id,1),_select_record.bind(id),0,48)
		"staff":
			for actor: Dictionary in ConfigDB.rows("npcs"):
				if actor.type=="clerk" and _matches(actor.name):
					var id: String = str(actor.id)
					ids.append(id)
					_art_button(rows,str(actor.name),AvatarArtwork.dialogue_portrait(id),_select_record.bind(id),0,49)
		"supplies":
			for item: Dictionary in ConfigDB.rows("items"):
				if (item.category=="seed" or item.id in ["water","soil","berry","coal","fiber","wood","stone","hide"]) and _matches(item.name):
					var id: String = str(item.id)
					ids.append(id)
					_art_button(rows,"%s · %d 金币" % [item.name,item.base_price],AssetLoader.item_icon(id,1),_select_record.bind(id),0,44)
		"land":
			_heading(rows,"商铺地契","%d 金币 · 当前声望 %.1f" % [view.market.gold,view.market.reputation])
			if view.market.shared:
				_empty(rows,"这个世界使用共享经济，家园商铺由大家共用。")
			else:
				var owned: bool = view.market.plots.values().any(func(plot: Dictionary) -> bool: return plot.owner==view.self.id)
				var claim: String = "免费领取首块地皮" if view.zone.get("frontier",false) and not owned else "申请商铺地皮"
				rows.add_child(_button(claim,func() -> void: _emit("plot",{}),42,true))
				rows.add_child(_button("升级地皮",func() -> void: _emit("upgrade",{}),40))
		"ledger":
			for sale: Dictionary in view.market.ledger:
				rows.add_child(_label("第 %d 天    %s    +%s" % [sale.day,sale.item,sale.amount],17,TEAL))
			if view.market.ledger.is_empty():
				_empty(rows,"目前没有交易记录。")
			var reports: Array = view.market.get("shop_reports",[])
			if not reports.is_empty():
				_line(rows)
				_heading(rows,"顾客反馈")
				for visit: Dictionary in reports:
					rows.add_child(_label("第 %d 天 · %s %d 金币 · %s" % [visit.day,visit.item,visit.price,visit.reason],15,MUTED,true))
		"routes":
			for zone: Dictionary in ConfigDB.rows("biomes"):
				if _matches(zone.name):
					ids.append(str(zone.id))
					_art_button(rows,str(zone.name),AssetLoader.texture("res://assets/sprites/ui/arrival_sail.png"),_select_record.bind(str(zone.id)),0,45)
	if not ids.has(selected):
		selected = ids[0] if not ids.is_empty() else ""
	_guild_detail()

func _guild_detail() -> void:
	_clear(detail)
	if selected.is_empty():
		_heading(detail,"商会余额","%d 金币" % view.market.gold)
		return
	match section:
		"all":
			var row: Dictionary = ConfigDB.entry("npcs",selected)
			detail.add_child(_icon({"id":row.item_id},91))
			var progress: int = int(view.market.get("order_progress",{}).get(selected,0))
			var maximum: int = int(row.count)
			var minimum: int = int(row.minimum_quality)
			var ready: int = mini(maximum-progress,Inventory.count(view.self.bag,str(row.item_id),minimum))
			var supply: Dictionary = ConfigDB.entry("items",str(row.item_id))
			var pay: int = roundi(float(supply.base_price)*float(maximum)*float(row.price_mult))
			var done: bool = progress>=maximum
			_heading(detail,str(row.name),"%d / %d 已交付 · %s及以上" % [progress,maximum,QualityTier.NAMES[minimum]])
			detail.add_child(_label("集齐付 %d 金币。可分批交货，每天 06:00 更新委托。" % pay,15,MUTED,true))
			var accepted: bool = int(view.self.get("accepted_orders",{}).get(selected,0))==int(view.clock.day)
			if not done and not accepted:
				detail.add_child(_button("接取并追踪",func() -> void: _emit("guild_accept",{"id":selected}),39,true))
			var caption: String = "已结算" if done else ("交付 ×%d" % ready if ready>0 else "缺少合格货物")
			var deliver: Button = _button(caption,func() -> void: _emit("order",{"id":selected}),40,true)
			deliver.disabled = done or ready<=0 or (view.zone.has("interior") and not accepted)
			detail.add_child(deliver)
		"staff":
			var row: Dictionary = ConfigDB.entry("npcs",selected)
			var roles: Dictionary = {"stock":"理货","cashier":"收银","greeter":"招揽"}
			detail.add_child(_canonical_portrait(str(row.id),198,204))
			_heading(detail,str(row.name),"%s · 日薪 %d" % [roles[row.role],row.daily_wage])
			var kind: Dictionary = ConfigDB.entry("affixes",str(row.trait_ids[0]))
			detail.add_child(_label("特长  %s" % kind.name,15,MUTED,true))
			detail.add_child(_button("雇佣 · %d 金币" % row.hire_cost,func() -> void: _emit("hire",{"id":selected}),40,true))
		"supplies":
			var row: Dictionary = ConfigDB.entry("items",selected)
			detail.add_child(_icon({"id":row.id},91))
			_heading(detail,str(row.name),"%d 金币" % row.base_price)
			detail.add_child(_button("购买一件",func() -> void: _emit("supplies",{"id":selected}),40,true))
		"routes":
			var row: Dictionary = ConfigDB.entry("biomes",selected)
			detail.add_child(_texture("res://assets/sprites/ui/arrival_sail.png",126,102))
			_heading(detail,str(row.name))
			detail.add_child(_label("从灰帆岛码头登船。",15,MUTED,true))
			detail.add_child(_button("更新探险区域",func() -> void: _emit("reset_biome",{"id":selected}),40))

func _map(body: VBoxContainer) -> void:
	var spread: HBoxContainer = _strip(body,12)
	_stretch(spread)
	var chart: PanelContainer = _card(spread,Color("#c5b597"))
	_stretch(chart)
	last_map = preload("res://src/ui/minimap.gd").new()
	last_map.set("state",view)
	last_map.custom_minimum_size = Vector2(550,360)
	chart.add_child(last_map)
	var key: PanelContainer = _card(spread)
	key.custom_minimum_size.x = 211
	var list: VBoxContainer = _stack(key,7)
	list.add_child(_label("%d × %d 格" % [view.zone.width,view.zone.height],15,MUTED))
	list.add_child(_label("滚轮缩放，以你为中心",14,MUTED))
	if view.zone.has("interior"):
		list.add_child(_label(str(view.zone.interior.title),19,TEAL,true))
		list.add_child(_label("金点是你的位置，菱形标出房门。靠近门按 E 离开。",14,MUTED,true))
		return
	var home: bool = view.zone.id==ZoneManager.HOME
	var campaign: Dictionary = view.get("campaign",{})
	if home:
		list.add_child(_label("灰帆岛码头",19,TEAL))
		for route: Dictionary in ConfigDB.rows("biomes"):
			var open: bool = VoyageCampaign.route_open(campaign,view.unlocks,str(route.id))
			list.add_child(_label("%s   %s" % [route.name,"通航" if open else "待开放"],14,TEAL if open else MUTED))
	else:
		var boss: String = str(ConfigDB.entry("biomes",view.zone.biome).boss_id)
		list.add_child(_label("北部领主场地",19,TEAL))
		list.add_child(_label(str(ConfigDB.entry("enemies",boss).name),15,INK))
		list.add_child(_label("南侧码头可乘船返回灰帆岛",14,MUTED,true))
	var place: Dictionary = IslandLandmark.PLACES.get(view.zone.biome,{})
	if view.zone.has("landmark") and not place.is_empty():
		_line(list)
		list.add_child(_label(str(place.name),17,TEAL))
		var description: Label = _label(str(place.detail),14,MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(description)
	_line(list)
	list.add_child(_label("金点  你的位置    青锚  码头",14,MUTED))
	if view.zone.has("landmark"):
		list.add_child(_label("菱形  地标",14,MUTED))
	if view.zone.has("visitor_entry"):
		list.add_child(_label("棕方  访客入口",14,MUTED))
	if not home:
		list.add_child(_label("红方  领主场地    赭色  危险地面",14,MUTED))

func _haggle(body: VBoxContainer,id: String) -> void:
	var person: Dictionary = view.zone.visitors.get(id,{})
	if person.is_empty():
		close_panel()
		return
	var npc: Dictionary = ConfigDB.entry("npcs",person.kind)
	var line: HBoxContainer = _strip(body,22)
	_stretch(line)
	var portrait: PanelContainer = _card(line,Color("#bbbfa7"))
	var illustration: TextureRect = _canonical_portrait(str(person.kind),198,174)
	illustration.name = "DialoguePortrait"
	portrait.add_child(illustration)
	var info: VBoxContainer = _stack(line,8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading(info,str(npc.name))
	var dialogue: String = "我想买下这件，可以现在结账吗？" if person.state=="queue" else str(BUYER_LINES.get(person.kind,"这件看着合适。能谈谈价吗？"))
	info.add_child(_label(dialogue,18,INK,true))
	_line(info)
	var bargain: HBoxContainer = _strip(info,8)
	var shelf: Dictionary = view.zone.buildings.get(str(person.get("shelf","")),{})
	var stock: Dictionary = shelf.get("goods",{}).get(person.get("key",""),{})
	var item: Dictionary = ConfigDB.entry("items",str(stock.get("id",person.get("item",""))))
	if not item.is_empty():
		bargain.add_child(_icon(item,28))
	haggle_amount = _label(_haggle_price(person),17,TEAL)
	bargain.add_child(haggle_amount)
	haggle_timer = _label("耐心还有 %.0f 秒" % person.patience,14,RED)
	info.add_child(haggle_timer)
	var offers: Array = [["checkout","成交"]] if person.state=="queue" else [["quality","强调品质"],["discount","降价 10%"],["sample","附赠野浆果"]]
	for option: Array in offers:
		var choice: String = option[0]
		footer.add_child(_button(str(option[1]),func() -> void:
			_emit("haggle",{"id":id,"choice":choice})
			close_panel(),38,choice=="checkout"))

func _haggle_price(person: Dictionary) -> String:
	var shelf: Dictionary = view.zone.buildings.get(str(person.get("shelf","")),{})
	var stock: Dictionary = shelf.get("goods",{}).get(person.get("key",""),{})
	var item: Dictionary = ConfigDB.entry("items",str(stock.get("id",person.get("item",""))))
	var posted: int = _price(stock,shelf,person.key) if not stock.is_empty() else int(person.offer)
	var amount: int = int(person.get("agreed_price",posted)) if int(person.get("agreed_listing",0))==posted else posted
	return "%s · %d 金币" % [item.get("name","当前出价"),amount]

func _pause(body: VBoxContainer) -> void:
	body.add_child(_button("返回游戏",close_panel,41,true))
	body.add_child(_button("开拓者手册  F1",show_panel.bind("guide"),39))
	body.add_child(_button("角色外观",open_appearance.bind("pause"),39))
	body.add_child(_button("显示设置",open_display.bind("pause"),39))
	var saved: Button = _button("存档管理",func() -> void: open_saves(),39)
	saved.disabled = NetworkManager.enet!=null and not NetworkManager.host
	body.add_child(saved)
	var leave: String = "返回标题" if NetworkManager.enet!=null and not NetworkManager.host else "保存并返回标题"
	body.add_child(_button(leave,func() -> void: game_menu.emit(),39))
	body.add_child(_button("离开游戏",func() -> void: exit_requested.emit(),39))
	_line(body)
	body.add_child(_label("WASD 移动 · Shift 奔跑 · 空格翻滚",14,MUTED))
	body.add_child(_label("左键攻击 / 使用 · 右键重击 / 取消 · E 互动",14,MUTED,true))

func open_saves(host_options: Dictionary={}) -> void:
	_close()
	panel = "saves"
	var body: VBoxContainer = _modal("家园存档",830,575)
	body.add_child(_label(SaveManager.directory_path().replace("/","\\") if OS.get_name()=="Windows" else SaveManager.directory_path(),14,MUTED,true))
	var toolbar: HBoxContainer = _strip(body,7)
	toolbar.add_child(_button("打开存档目录",func() -> void: _emit("save_folder",{}),36))
	if mode=="world":
		toolbar.add_child(_button("保存当前",func() -> void: _emit("save",{}),36,true))
		toolbar.add_child(_button("另存为",_save_copy_dialog,36))
	toolbar.add_child(_button("新建家园",open_setup.bind("host" if not host_options.is_empty() else "solo"),36))
	var list: VBoxContainer = _scroll(body)
	var records: Array[Dictionary] = SaveManager.slots()
	if records.is_empty():
		list.add_child(_label("尚无家园存档",17,MUTED))
	for record: Dictionary in records:
		var row: HBoxContainer = _strip(_card(list),9)
		var identity: VBoxContainer = _stack(row,4)
		identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label: String = str(record.title)
		if record.id==current_save:
			label += " · 当前家园"
		identity.add_child(_label(label,21,TEAL,true))
		var filename: String = str(record.path).trim_prefix("user://")
		identity.add_child(_label(("第 %d 天 · " % int(record.day) if int(record.day)>0 else "")+filename,14,MUTED,true))
		row.add_child(_button("读取",_load_save.bind(str(record.id),host_options),36,true))
		var erase: Button = _button("删除",_delete_save_dialog.bind(record,host_options),36)
		IslandTheme.danger(erase)
		row.add_child(erase)

func _load_save(id: String,host_options: Dictionary) -> void:
	if mode=="world" and id==current_save:
		_close()
		panel = "save_reload"
		var body: VBoxContainer = _modal("重新读取当前家园",590,245)
		body.add_child(_label("继续将恢复最近已保存的进度。",17,INK,true))
		footer.add_child(_button("返回",func() -> void: open_saves(host_options),37))
		footer.add_child(_button("读取存档",func() -> void: _emit("save_load",{"slot":id,"host_options":host_options}),37,true))
		return
	_emit("save_load",{"slot":id,"host_options":host_options})

func _save_copy_dialog() -> void:
	_close()
	panel = "save_copy"
	var body: VBoxContainer = _modal("另存为家园",610,250)
	var field: LineEdit = _field(body,"家园名称","灰帆岛副本")
	field.max_length = 28
	footer.add_child(_button("保存副本",func() -> void: _emit("save_as",{"title":field.text}),39,true))

func _delete_save_dialog(record: Dictionary,host_options: Dictionary) -> void:
	_close()
	panel = "save_delete"
	var body: VBoxContainer = _modal("删除家园存档",590,250)
	var consequence: String = " 当前世界也会返回标题。" if record.id==current_save else ""
	body.add_child(_label("将「%s」移到存档目录的 deleted-saves 文件夹。%s" % [record.title,consequence],17,INK,true))
	footer.add_child(_button("取消",func() -> void: open_saves(host_options),38))
	var confirm_erase: Button = _button("删除存档",func() -> void:
		_emit("save_delete",{"slot":record.id,"host_options":host_options}),38)
	IslandTheme.danger(confirm_erase)
	footer.add_child(confirm_erase)

func _guide_book(body: VBoxContainer) -> void:
	if view.self.has("held_slot"):
		_quest_book(body)
		return
	var pages: VBoxContainer = _scroll(body)
	var main_story: Dictionary = view.get("campaign",{})
	if main_story.get("active",false):
		pages.add_child(_label("航海主线 · "+str(main_story.title),22,TEAL))
		pages.add_child(_label(str(main_story.brief),16,INK,true))
		for check: Dictionary in main_story.goals:
			pages.add_child(_label(("✓  " if check.done else "○  ")+str(check.text),16,TEAL if check.done else INK))
		if int(main_story.chapter)<VoyageCampaign.CHAPTERS.size():
			pages.add_child(_label("完成后开放下一章的图纸与航线。",15,MUTED,true))
		_line(pages)
	var progress: int = int(view.self.get("frontier_lesson",-1))
	for step: int in range(FrontierGuide.COMPLETE):
		var marker: String = "✓ " if progress>step else ""
		pages.add_child(_label("%s%d. %s" % [marker,step+1,FrontierGuide.LESSONS[step][0]],18,TEAL))
		pages.add_child(_label(FrontierGuide.instruction(step,view),15,INK,true))
	_line(pages)
	pages.add_child(_label("行囊与快捷栏",18,TEAL))
	pages.add_child(_label("按 I 打开行囊。选中物品后分配到 1–5，按对应数字即可食用、装备或选好种子。",15,INK,true))
	pages.add_child(_label("开垦田园",18,TEAL))
	pages.add_child(_label("建造招募板后可用金币购买种子。在行囊选择种子，按 Z 在空地播种，按 C 浇水，成熟后按 G 收获。",15,INK,true))
	pages.add_child(_label("向外探索",18,TEAL))
	var travel_tip: String = "完成「造船凭证」后，按 M 找到港口，到码头按 E 选择航线。探索岛屿后从登陆码头乘船返航。"
	if not main_story.get("active",false):
		travel_tip = "往北走到符文门，按 E 进入微风草甸。用 M 找到主路、地标与返回门。"
	pages.add_child(_label(travel_tip,15,INK,true))

func _quest_book(body: VBoxContainer) -> void:
	var filters: HBoxContainer = _strip(body,12)
	journal_category = _option(filters,"分类",["全部","主线","新手","委托"],0)
	journal_filter = _option(filters,"状态",["进行中","全部","已完成","归档"],0)
	journal_category.item_selected.connect(func(_index: int) -> void: _refresh_journal())
	journal_filter.item_selected.connect(func(_index: int) -> void: _refresh_journal())
	journal_rows = _scroll(body)
	journal_signature = 0
	_refresh_journal()
	body.add_child(_label("1–5 选中物品 · Q 使用 · ` 收起 · E 和目标交互",14,MUTED,true))

func _refresh_journal() -> void:
	if not is_instance_valid(journal_rows):
		return
	_clear(journal_rows)
	var category: String = ["","main","guide","daily"][journal_category.selected]
	var filter: int = journal_filter.selected
	var count: int = 0
	for entry: Dictionary in QuestJournal.entries(view):
		if not category.is_empty() and category!=entry.category:
			continue
		if (filter==3 and not entry.archived) or (filter!=3 and entry.archived) or (filter==0 and entry.done) or (filter==2 and not entry.done):
			continue
		count += 1
		var card: VBoxContainer = _stack(_card(journal_rows),5)
		var status_name: String = "已完成" if entry.done else ("追踪中" if entry.tracked else "进行中")
		_heading(card,str(entry.title),"%s · %s" % [{"main":"航海主线","guide":"开拓指南","daily":"商会委托"}[entry.category],status_name])
		card.add_child(_label(str(entry.detail),15,INK,true))
		for check: Dictionary in entry.get("goals",[]):
			card.add_child(_label(("✓  " if check.done else "○  ")+str(check.text),15,TEAL if check.done else MUTED,true))
		var controls: HBoxContainer = _strip(card,8)
		if entry.id=="plot" and not entry.done and view.zone.id==ZoneManager.HOME:
			controls.add_child(_button("选择地皮",func() -> void:
				selection_changed.emit("claim_plot","")
				close_panel(),36,true))
		var mode: String = "archive" if entry.done else "track"
		var label: String = ("恢复" if entry.archived else "归档") if entry.done else ("取消追踪" if entry.tracked else "追踪")
		controls.add_child(_button(label,_quest_action.bind(str(entry.id),mode,0),34))
		if not entry.done:
			var priority: String = ["普通","重要","优先"][clampi(int(entry.priority),0,2)]
			controls.add_child(_button(priority,_quest_action.bind(str(entry.id),"priority",(int(entry.priority)+1)%3),34))
	if count==0:
		_empty(journal_rows,"没有符合筛选条件的任务。")

func _quest_action(id: String,mode: String,priority: int) -> void:
	_emit("quest",{"id":id,"mode":mode,"priority":priority})

func _grade_tint(rank: int) -> Color:
	return [Color("#625f57"),INK,Color("#2c6a48"),Color("#275f9b"),Color("#956534")][clampi(rank,0,4)]

func _equipment_rows() -> void:
	var names: Dictionary = {"head":"头甲","body":"胸甲","legs":"裤甲","boots":"鞋履","cape":"披风","offhand":"副手","ring":"戒指","neck":"项链"}
	_heading(rows,"穿戴装备","点击已穿戴的装备可查看属性和卸下。武器和工具从快捷栏选用。")
	var keys: Array[String] = []
	for role: String in IslandGear.WEARABLE_SLOTS:
		var stack: Dictionary = IslandGear.equipped(view.self,role)
		var key: String = str(view.self.equipment.get(role,""))
		if stack.is_empty():
			rows.add_child(_label("%s  ·  空" % names[role],16,MUTED))
			continue
		keys.append(key)
		var line: Button = _art_button(rows,"%s  ·  %s" % [names[role],Inventory.title(stack)],AssetLoader.item_icon(stack.id,int(stack.q)),_select_record.bind(key),0,42)
		line.add_theme_color_override("font_color",_grade_tint(int(stack.q)))
	if selected not in keys:
		selected = keys[0] if not keys.is_empty() else ""
	_bag_detail()

func _reforge_rows(station: Dictionary) -> void:
	_heading(rows,str(station.name),"选择装备查看词条、保底进度与升级所需材料。")
	var eligible: Array[String] = []
	for key: String in view.self.bag:
		var stack: Dictionary = view.self.bag[key]
		var def: Dictionary = ConfigDB.entry("items",str(stack.id))
		if IslandGear.slot(def).is_empty() or not def.get("affix_eligible",true) or not _matches(Inventory.title(stack)):
			continue
		eligible.append(key)
		var button: Button = _art_button(rows,Inventory.title(stack),AssetLoader.item_icon(str(stack.id),int(stack.q)),_select_record.bind(key),0,44)
		button.add_theme_color_override("font_color",_grade_tint(Inventory.rating(stack)))
	if selected not in eligible:
		selected = eligible[0] if not eligible.is_empty() else ""
	_reforge_detail()

func _reforge_detail() -> void:
	_clear(detail)
	var stats: Dictionary = IslandGear.assessment(view.self,selected)
	if stats.is_empty():
		_empty(detail,"行囊里暂无可加工的装备。")
		return
	var row: Dictionary = view.self.bag[selected]
	detail.add_child(_icon(row,78))
	detail.add_child(_label(Inventory.title(row),19,_grade_tint(Inventory.rating(row)),true))
	detail.add_child(_label(str(stats.summary),15,INK,true))
	detail.add_child(_button("重铸词条",_gear_order.bind("reforge",selected),40,true))
	var growth: Button = _button("材料强化",_gear_order.bind("upgrade_gear",selected),40)
	growth.disabled = int(stats.upgrade)>=int(stats.max_upgrade)
	detail.add_child(growth)

func _gear_order(action: String,key: String) -> void:
	_emit(action,{"container":context,"key":key})

func _service_panel(body: VBoxContainer) -> void:
	service_rows = _scroll(body)
	service_signature = 0
	_refresh_service()

func _refresh_service() -> void:
	_clear(service_rows)
	match panel:
		"merchant": _merchant_service()
		"profession": _profession_service()
		"homestead": _homestead_service()
		"guard","refugee": _guard_service()

func _profession_service() -> void:
	var vendor: Dictionary = view.market.get("professions",{}).get(context,{})
	if vendor.is_empty():
		_empty(service_rows,"住民正在布置货架。")
		return
	var line: HBoxContainer = _strip(service_rows,12)
	line.add_child(_canonical_portrait(str(vendor.kind),108,104))
	var bio: VBoxContainer = _stack(line,6)
	bio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading(bio,str(vendor.title),"%s · 好感 %d · 钱袋 %d 金币" % [vendor.name,vendor.friendship,view.market.gold])
	bio.add_child(_label(str(vendor.work),15,INK,true))
	service_rows.add_child(_button("与住民打招呼",_service_order.bind("profession_greet",{"id":context}),34))
	if vendor.rows.is_empty():
		_empty(service_rows,"今天的成品会在收工时上架。")
	for row: Dictionary in vendor.rows:
		var item: Dictionary = ConfigDB.entry("items",str(row.id))
		var offer: String = "当面稀有货 · " if row.rare else ""
		var label: String = "%s%s · %d 金币 · 剩 %d" % [offer,item.name,row.price,row.n]
		var button: Button = _art_button(service_rows,label,AssetLoader.item_icon(row.id,int(row.q)),
			_service_order.bind("profession_buy",{"id":context,"key":row.key,"rare":row.rare}),0,43)
		button.disabled = int(view.market.gold)<int(row.price)

func _merchant_service() -> void:
	var trader: Dictionary = view.zone.get("field_visitors",{}).get(context,{})
	if trader.is_empty():
		_empty(service_rows,"行脚商人已经离开。")
		return
	var introduction: HBoxContainer = _strip(service_rows,10)
	introduction.add_child(_canonical_portrait("merchant",102,106))
	var copy: VBoxContainer = _stack(introduction,7)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading(copy,str(trader.name),"你的钱袋 · %d 金币" % view.market.gold)
	copy.add_child(_label("我沿着港路做生意。今天带来些补给和别处难得一见的图纸。",15,INK,true))
	for offer: Dictionary in trader.get("offers",[]):
		var item: Dictionary = ConfigDB.entry("items",str(offer.id))
		var note: String = " · 限定图纸" if not str(item.get("blueprint_type","" )).is_empty() else ""
		var line: Button = _art_button(service_rows,"%s%s  ·  %d 金币  ·  余 %d" % [item.name,note,offer.price,offer.n],AssetLoader.item_icon(str(offer.id),int(offer.q)),_service_order.bind("merchant_buy",{"id":str(offer.id)}),0,45)
		line.disabled = int(offer.n)<=0 or int(view.market.gold)<int(offer.price)
	_line(service_rows)
	_heading(service_rows,"卖给行商","按件出售。随身穿戴和绑定物品不在收购范围。")
	for key: String in view.self.bag:
		var quote: int = RoamingMerchant.sale_quote(view.self,key)
		if quote<=0:
			continue
		var row: Dictionary = view.self.bag[key]
		_art_button(service_rows,"卖出一件  %s  ·  +%d 金币" % [Inventory.title(row),quote],AssetLoader.item_icon(row.id,int(row.q)),_service_order.bind("merchant_sell",{"key":key}),0,42)

func _homestead_service() -> void:
	if view.zone.id!=ZoneManager.HOME:
		_empty(service_rows,"返航灰帆岛后可管理地皮与警卫。")
		return
	_heading(service_rows,"地皮地契","地皮内的建筑耐久翻倍。准备建材后可批量维修。")
	service_rows.add_child(_button("在地图上选择附近空地",_start_land_selection,39,true))
	for id: String in view.market.plots:
		var plot: Dictionary = view.market.plots[id]
		if plot.owner!=view.self.id:
			continue
		var card: VBoxContainer = _stack(_card(service_rows),7)
		var bounds: Rect2 = Construction.plot_rect(plot)
		_heading(card,"地皮 %s · %d 级" % [id,plot.level],"%d × %d 格 · 警卫上限 %d" % [roundi(bounds.size.x/32.0),roundi(bounds.size.y/32.0),IslandSettlement.refugee_capacity(plot)])
		var actions: HBoxContainer = _strip(card,7)
		var upgrade: Button = _button("升级 · %d 金币" % (70*int(plot.level)),_service_order.bind("plot_upgrade",{"id":id}),38,true)
		upgrade.disabled = int(plot.level)>=3
		actions.add_child(upgrade)
		actions.add_child(_button("批量维修",_service_order.bind("plot_repair",{"id":id}),38))
		var expansion: HBoxContainer = _strip(card,6)
		for side: String in ["north","east","south","west"]:
			var label: String = {"north":"北扩","east":"东扩","south":"南扩","west":"西扩"}[side]
			var button: Button = _button(label,_service_order.bind("plot_expand",{"id":id,"side":side}),32)
			button.disabled = int(plot.get("expansions",0))>=int(plot.level)-1
			expansion.add_child(button)
		for guard: Dictionary in view.zone.get("field_visitors",{}).values():
			if guard.get("role","")=="guard" and str(guard.get("plot",""))==id and guard.owner==view.self.id:
				card.add_child(_button("管理警卫 · "+str(guard.name),show_panel.bind("guard",str(guard.id)),34))

func _start_land_selection() -> void:
	selection_changed.emit("claim_plot","")
	close_panel()

func _guard_service() -> void:
	var guest: Dictionary = view.zone.get("field_visitors",{}).get(context,{})
	if guest.is_empty():
		_empty(service_rows,"这位旅人暂时不在附近。")
		return
	var intro: HBoxContainer = _strip(service_rows,10)
	intro.add_child(_canonical_portrait("guard",98,95))
	var stats: VBoxContainer = _stack(intro,6)
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heading(stats,str(guest.name),"力量 %d　灵敏 %d　护甲 %d　生命 %d/%d" % [guest.power,guest.agility,guest.armor,guest.hp,guest.max_hp])
	stats.add_child(_label(str(guest.get("purpose","")),15,INK,true))
	if panel=="refugee":
		service_rows.add_child(_button("招募为地皮警卫",_service_order.bind("recruit_guard",{"id":context}),44,true))
		return
	var commands: HBoxContainer = _strip(service_rows,8)
	commands.add_child(_button("设置巡逻点",_start_patrol.bind(context),39,true))
	commands.add_child(_button("恢复全地皮巡逻",_service_order.bind("guard_patrol",{"id":context,"points":[]}),39))
	commands.add_child(_button("解雇并退回装备",_service_order.bind("guard_dismiss",{"id":context}),39))
	for role: String in guest.equipment:
		var worn: Dictionary = guest.equipment[role].stack
		service_rows.add_child(_label("已穿戴 · "+Inventory.title(worn),15,_grade_tint(int(worn.q))))
	_line(service_rows)
	_heading(service_rows,"可交给警卫的装备")
	for key: String in view.self.bag:
		var row: Dictionary = view.self.bag[key]
		if IslandGear.slot(ConfigDB.entry("items",str(row.id))) not in IslandGear.WEARABLE_SLOTS+ ["weapon"]:
			continue
		_art_button(service_rows,"交给警卫 · "+Inventory.title(row),AssetLoader.item_icon(row.id,int(row.q)),_service_order.bind("guard_equip",{"id":context,"key":key}),0,40)

func _start_patrol(id: String) -> void:
	selection_changed.emit("guard_patrol",id)
	close_panel()

func _service_order(action: String,args: Dictionary) -> void:
	_emit(action,args)

func _route_manifest(body: VBoxContainer) -> void:
	var home: bool = view.zone.id==ZoneManager.HOME
	var listed: VBoxContainer = _scroll(body)
	if not home:
		listed.add_child(_label("停泊地 · "+str(ConfigDB.entry("biomes",view.zone.biome).get("name","")),19,TEAL))
		listed.add_child(_label("从登陆码头返回灰帆岛。",16,INK,true))
		listed.add_child(_button("返航灰帆岛",_choose_voyage.bind(ZoneManager.HOME),46,true))
		return
	var routes: Dictionary = view.get("campaign",{})
	for i: int in range(VoyageCampaign.ROUTES.size()):
		var id: String = VoyageCampaign.ROUTES[i]
		var route: Dictionary = ConfigDB.entry("biomes",id)
		var ready: bool = VoyageCampaign.route_open(routes,view.unlocks,id)
		var card: PanelContainer = _card(listed)
		var line: HBoxContainer = _strip(card,10)
		var summary: VBoxContainer = _stack(line,3)
		summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.add_child(_label(str(route.name),18,TEAL if ready else MUTED))
		summary.add_child(_label("码头可登船" if ready else VoyageCampaign.requirement(i+2),14,MUTED,true))
		var button: Button = _button("出航",_choose_voyage.bind(id),38,true)
		button.disabled = not ready
		line.add_child(button)

func _choose_voyage(id: String) -> void:
	_emit("sail",{"id":id})
	close_panel()

func sailing_status(trip: Dictionary) -> void:
	if panel!="sailing":
		_close()
		panel = "sailing"
		var body: VBoxContainer = _modal("海上航行",750,365)
		var scene: Control = preload("res://src/ui/arrival_illustration.gd").new()
		scene.still = options.reduced_motion
		body.add_child(scene)
		crossing_status = _label("",17,TEAL,true)
		body.add_child(crossing_status)
	var destination: String = str(trip.destination)
	var name: String = str(ConfigDB.entry("biomes",destination).get("name","灰帆岛"))
	if is_instance_valid(crossing_status):
		crossing_status.text = "航向 %s  ·  %s" % [name,"即将靠岸" if float(trip.left)<0.5 else "沿海岸航行"]
