class_name IslandTheme
extends RefCounted

const INK: Color = Color("#292b25")
const SOFT_INK: Color = Color("#504e40")
const PAPER: Color = Color("#e0d5bf")
const LIGHT: Color = Color("#e8dfcb")
const SAND: Color = Color("#cab89b")
const SAGE: Color = Color("#b6bfaa")
const WARM: Color = Color("#bd8065")
const GOLD: Color = Color("#966244")
const CREAM: Color = Color("#e1d3b8")
const TEAL: Color = Color("#3d695b")
const LINE: Color = Color("#94856f")
const DANGER: Color = Color("#853e35")

static func box(fill: Color,border: Color=LINE, line: int=1,radius: int=6,margin: int=8) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(line)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = maxi(3,margin-3)
	style.content_margin_bottom = maxi(3,margin-3)
	return style

static func brush(kind: String,margin: int=13) -> StyleBox:
	match kind:
		"mint": return box(SAGE,Color("#9aa48e"),1,4,margin)
		"hover": return box(Color("#c7cbb2"),Color("#8b9a83"),1,5,margin)
		"action": return box(Color("#486c61"),Color("#3d5b51"),1,5,margin)
		"sand": return box(SAND,LINE,1,5,margin)
		_: return box(PAPER,LINE,1,5,margin)

static func frame() -> StyleBox:
	var page: StyleBoxFlat = box(PAPER,Color("#98866e"),1,8,19)
	page.shadow_color = Color(0.10,0.12,0.12,0.28)
	page.shadow_offset = Vector2(0,6)
	page.shadow_size = 10
	return page

static func make() -> Theme:
	var result: Theme = Theme.new()
	result.default_font_size = 17
	for type: String in ["Label","Button","LineEdit","OptionButton","CheckButton","SpinBox"]:
		result.set_color("font_color",type,INK)
		result.set_color("font_hover_color",type,INK)
		result.set_color("font_focus_color",type,INK)
		result.set_color("font_pressed_color",type,INK)
		result.set_color("font_disabled_color",type,Color("#777262"))
	result.set_color("font_placeholder_color","LineEdit",SOFT_INK)
	result.set_color("caret_color","LineEdit",INK)
	result.set_stylebox("panel","PanelContainer",frame())
	for type: String in ["Button","OptionButton","CheckButton"]:
		result.set_stylebox("normal",type,brush("paper",10))
		result.set_stylebox("hover",type,brush("hover",10))
		result.set_stylebox("pressed",type,brush("mint",10))
		result.set_stylebox("disabled",type,box(Color("#c7b99d"),Color("#9a8b73"),1,6,10))
		result.set_stylebox("focus",type,box(Color.TRANSPARENT,Color("#624a30"),2,6,0))
	result.set_stylebox("normal","LineEdit",box(Color("#e2d4b9"),LINE,1,5,9))
	result.set_stylebox("focus","LineEdit",box(Color.TRANSPARENT,TEAL,2,5,0))
	result.set_stylebox("panel","PopupMenu",box(LIGHT,INK,2,6,6))
	result.set_stylebox("hover","PopupMenu",box(SAGE,Color.TRANSPARENT,0,4,3))
	result.set_color("font_color","PopupMenu",INK)
	result.set_color("font_hover_color","PopupMenu",INK)
	result.set_stylebox("scroll","VScrollBar",box(Color("#b4a286"),Color.TRANSPARENT,0,4,3))
	result.set_stylebox("grabber","VScrollBar",box(Color("#82765c"),Color.TRANSPARENT,0,4,3))
	result.set_stylebox("grabber_highlight","VScrollBar",box(TEAL,Color.TRANSPARENT,0,4,3))
	return result

static func primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal",brush("action",11))
	button.add_theme_stylebox_override("hover",box(Color("#587b6c"),Color("#3d5b51"),1,5,11))
	button.add_theme_stylebox_override("pressed",box(Color("#39594d"),Color("#3d5b51"),1,5,11))
	for key: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		button.add_theme_color_override(key,CREAM)

