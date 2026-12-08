class_name IslandTheme
extends RefCounted

const INK: Color = Color("#25261f")
const SOFT_INK: Color = Color("#5a5749")
const FAINT_INK: Color = Color("#6b6454")

# Paper surfaces, ordered from the recessed page to the raised card
const SHEET: Color = Color("#d8cbb0")
const PAPER: Color = Color("#e6dcc6")
const LIGHT: Color = Color("#f1eada")
const SAND: Color = Color("#cbb78f")
const CREAM: Color = Color("#f6f0de")

# Accents
const SAGE: Color = Color("#a9bda4")
const SAGE_DEEP: Color = Color("#8fa68a")
const TEAL: Color = Color("#2f5f52")
const TEAL_SOFT: Color = Color("#4c7a6b")
const WARM: Color = Color("#bd8065")
const GOLD: Color = Color("#966244")
const DANGER: Color = Color("#8e3b30")

# Lines. The dark outline is what gives panels their drawn, retro edge.
const LINE: Color = Color("#8c7d66")
const LINE_SOFT: Color = Color("#a89a82")
const LINE_STRONG: Color = Color("#5d5243")
const OUTLINE: Color = Color("#3a3327")

const RADIUS: int = 7
const RADIUS_SOFT: int = 5

static var _bold_cache: Font
static var _frame_cache: StyleBoxTexture
static var _selection_cache: StyleBoxFlat

static func box(fill: Color,border: Color=LINE,line: int=1,radius: int=RADIUS,margin: int=8) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(line)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = maxi(4,margin-4)
	style.content_margin_bottom = maxi(4,margin-4)
	style.anti_aliasing = true
	return style

static func lifted(fill: Color,border: Color=LINE,line: int=1,radius: int=RADIUS,margin: int=8,depth: float=4.0) -> StyleBoxFlat:
	var style: StyleBoxFlat = box(fill,border,line,radius,margin)
	style.shadow_color = Color(0.08,0.09,0.08,0.28)
	style.shadow_offset = Vector2(0,depth)
	style.shadow_size = 2
	return style

static func frame() -> StyleBox:
	if _frame_cache==null:
		_frame_cache = _paper_frame()
	return _frame_cache

## A shared nine-slice panel with restrained grain and a hand-drawn edge.
static func _paper_frame() -> StyleBoxTexture:
	const radius: int = 10
	const margin: int = 20
	const depth: int = 5
	var edge: int = radius+4
	var plate: int = edge*2+24
	var image: Image = Image.create(plate,plate+depth,false,Image.FORMAT_RGBA8)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 11
	for y: int in plate+depth:
		for x: int in plate:
			if _plate_mask(x,y,plate,radius):
				var rim: int = 2 if sin(float(x+y)*0.9)>-0.45 else 1
				if not _plate_mask(x-rim,y-rim,plate-rim*2,radius-rim):
					image.set_pixel(x,y,OUTLINE)
				else:
					image.set_pixel(x,y,PAPER.lerp(SHEET,random.randf()*0.24))
			elif _plate_mask(x,y-depth,plate,radius):
				image.set_pixel(x,y,Color(0.07,0.08,0.07,0.38))
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = ImageTexture.create_from_image(image)
	style.texture_margin_left = edge
	style.texture_margin_right = edge
	style.texture_margin_top = edge
	style.texture_margin_bottom = edge+depth
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin-4
	style.content_margin_bottom = margin-4+depth
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return style

static func _plate_mask(x: int,y: int,plate: int,radius: int) -> bool:
	if x<0 or y<0 or x>=plate or y>=plate:
		return false
	var dx: int = mini(x,plate-1-x)
	var dy: int = mini(y,plate-1-y)
	if dx<radius and dy<radius:
		var ox: float = float(radius-dx)
		var oy: float = float(radius-dy)
		return ox*ox+oy*oy<=float(radius*radius)
	return true

static func brush(kind: String,margin: int=13) -> StyleBox:
	match kind:
		"mint": return lifted(SAGE,SAGE_DEEP,1,RADIUS_SOFT,margin,2.0)
		"hover": return lifted(Color("#d8e0ca"),TEAL,2,RADIUS_SOFT,margin,4.0)
		"pressed": return box(Color("#b9c6ad"),TEAL,2,RADIUS_SOFT,margin)
		"disabled": return box(Color("#cfc4ad"),LINE_SOFT,1,RADIUS_SOFT,margin)
		_: return lifted(PAPER,LINE_STRONG,2,RADIUS_SOFT,margin,3.0)

static func selection() -> StyleBox:
	if _selection_cache==null:
		_selection_cache = lifted(Color("#bdd0b0"),TEAL,3,RADIUS_SOFT,10,3.0)
	return _selection_cache

## Heavier weight for headings. Built from the engine fallback so no font file is shipped.
static func bold() -> Font:
	if _bold_cache==null:
		var variation: FontVariation = FontVariation.new()
		variation.base_font = ThemeDB.fallback_font
		variation.variation_embolden = 0.45
		variation.spacing_glyph = 1
		_bold_cache = variation
	return _bold_cache

static func _button_colors(button: Button,fill: Color,border: Color,text: Color,accent: Color) -> void:
	button.add_theme_stylebox_override("normal",lifted(fill,border,2,RADIUS_SOFT,11,3.0))
	button.add_theme_stylebox_override("hover",lifted(fill.lightened(0.12),accent,2,RADIUS_SOFT,11,4.0))
	var pressed: StyleBoxFlat = box(fill.darkened(0.12),accent,2,RADIUS_SOFT,11)
	button.add_theme_stylebox_override("pressed",pressed)
	button.add_theme_stylebox_override("hover_pressed",pressed)
	button.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,accent,2,RADIUS_SOFT,0))
	for key: String in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
		button.add_theme_color_override(key,text)
	button.add_theme_color_override("font_disabled_color",FAINT_INK)
	button.add_theme_font_override("font",bold())

static func make() -> Theme:
	var result: Theme = Theme.new()
	result.default_font_size = 17
	for type: String in ["Label","Button","LineEdit","OptionButton","CheckButton","SpinBox","RichTextLabel","TooltipLabel"]:
		result.set_color("font_color",type,INK)
		result.set_color("font_hover_color",type,INK)
		result.set_color("font_focus_color",type,INK)
		result.set_color("font_pressed_color",type,INK)
		result.set_color("font_hover_pressed_color",type,INK)
		result.set_color("font_disabled_color",type,FAINT_INK)
	result.set_color("font_placeholder_color","LineEdit",FAINT_INK)
	result.set_color("caret_color","LineEdit",TEAL)
	result.set_color("selection_color","LineEdit",Color(TEAL,0.26))
	result.set_color("font_selected_color","LineEdit",INK)
	result.set_color("font_uneditable_color","LineEdit",SOFT_INK)
	result.set_color("default_color","RichTextLabel",INK)
	result.set_constant("line_spacing","Label",1)
	result.set_constant("line_spacing","RichTextLabel",3)
	result.set_stylebox("panel","PanelContainer",frame())
	for type: String in ["Button","OptionButton","CheckButton"]:
		result.set_stylebox("normal",type,brush("paper",11))
		result.set_stylebox("hover",type,brush("hover",11))
		result.set_stylebox("pressed",type,brush("pressed",11))
		result.set_stylebox("hover_pressed",type,brush("pressed",11))
		result.set_stylebox("disabled",type,brush("disabled",11))
		result.set_stylebox("focus",type,box(Color.TRANSPARENT,TEAL,2,RADIUS_SOFT,0))
		result.set_constant("h_separation",type,7)
	result.set_stylebox("normal","LineEdit",box(LIGHT,LINE_STRONG,2,RADIUS_SOFT,10))
	result.set_stylebox("focus","LineEdit",box(CREAM,TEAL,2,RADIUS_SOFT,10))
	result.set_stylebox("read_only","LineEdit",box(SHEET,LINE_SOFT,1,RADIUS_SOFT,10))
	result.set_stylebox("panel","PopupMenu",lifted(LIGHT,OUTLINE,2,RADIUS,7,4.0))
	result.set_stylebox("hover","PopupMenu",box(SAGE,Color.TRANSPARENT,0,RADIUS_SOFT,4))
	result.set_stylebox("separator","PopupMenu",box(LINE_SOFT,Color.TRANSPARENT,0,0,2))
	result.set_color("font_color","PopupMenu",INK)
	result.set_color("font_hover_color","PopupMenu",INK)
	result.set_color("font_disabled_color","PopupMenu",FAINT_INK)
	result.set_constant("v_separation","PopupMenu",5)
	result.set_stylebox("slider","HSlider",box(SHEET,LINE_STRONG,1,4,0))
	result.set_stylebox("grabber_area","HSlider",box(TEAL_SOFT,TEAL,1,4,0))
	result.set_stylebox("grabber_area_highlight","HSlider",box(TEAL,TEAL,1,4,0))
	result.set_stylebox("scroll","VScrollBar",box(Color("#b9a98c"),Color.TRANSPARENT,0,4,3))
	result.set_stylebox("scroll_focus","VScrollBar",box(Color("#b9a98c"),Color.TRANSPARENT,0,4,3))
	result.set_stylebox("grabber","VScrollBar",box(Color("#857860"),Color.TRANSPARENT,0,4,3))
	result.set_stylebox("grabber_highlight","VScrollBar",box(TEAL_SOFT,Color.TRANSPARENT,0,4,3))
	result.set_stylebox("grabber_pressed","VScrollBar",box(TEAL,Color.TRANSPARENT,0,4,3))
	result.set_stylebox("panel","TooltipPanel",lifted(INK,OUTLINE,2,RADIUS_SOFT,8,3.0))
	result.set_color("font_color","TooltipLabel",CREAM)
	result.set_stylebox("background","ProgressBar",box(SHEET,LINE_STRONG,1,4,0))
	result.set_stylebox("fill","ProgressBar",box(TEAL_SOFT,TEAL,1,4,0))
	return result

static func primary(button: Button) -> void:
	_button_colors(button,TEAL,Color("#1f4338"),CREAM,CREAM)

static func danger(button: Button) -> void:
	_button_colors(button,Color("#ecdcd3"),Color("#a87a69"),DANGER,DANGER)
