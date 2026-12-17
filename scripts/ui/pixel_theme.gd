## Builds the game's UI theme from the pixel-art nine-slice pieces in assets/ui/.
## Applied to the whole window in main.gd, so every panel, button and dialog
## picks it up.
extends RefCounted

const PANEL_DARK = preload("res://assets/ui/panel_dark.png")
const BUTTON_NORMAL = preload("res://assets/ui/button_normal.png")
const BUTTON_HOVER = preload("res://assets/ui/button_hover.png")
const BUTTON_PRESSED = preload("res://assets/ui/button_pressed.png")
## Wood-framed panels (PixelLab), opaque so text never sits on see-through black.
const PANEL_WOOD = preload("res://assets/ui/panel_wood.png")
const TOPBAR_WOOD = preload("res://assets/ui/topbar_wood.png")
const PLATE_SMALL = preload("res://assets/ui/plate_small.png")
const FIELD_PARCHMENT = preload("res://assets/ui/field_parchment.png")
const CHECK_ON = preload("res://assets/ui/check_on.png")
const CHECK_OFF = preload("res://assets/ui/check_off.png")
## Frame thickness of panel_wood.png, and the text colours that sit on it.
const WOOD_EDGE := 16
const TEXT := Color(0.96, 0.92, 0.82)
const TEXT_DARK := Color(0.24, 0.14, 0.1)


static func _box(tex: Texture2D, margin: int, pad_x: float, pad_y: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.set_texture_margin_all(margin)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make() -> Theme:
	var th := Theme.new()
	var panel := wood_panel()
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("panel", "Panel", panel)
	# Windows (dialogs) draw the wood frame inside themselves: the embedded
	# border Godot draws around a window doesn't show up in this project, so the
	# title sits just above the frame with an outline to stay readable.
	var border := StyleBoxEmpty.new()
	border.content_margin_top = 28
	border.content_margin_left = 2
	border.content_margin_right = 2
	border.content_margin_bottom = 2
	th.set_stylebox("embedded_border", "Window", border)
	th.set_stylebox("embedded_unfocused_border", "Window", border)
	th.set_color("title_color", "Window", Color(1, 0.93, 0.7))
	th.set_color("title_outline_modulate", "Window", Color(0.13, 0.08, 0.05))
	th.set_constant("title_outline_size", "Window", 6)
	th.set_constant("title_height", "Window", 26)
	th.set_stylebox("panel", "AcceptDialog", wood_panel())
	th.set_stylebox("panel", "Window", wood_panel())
	th.set_stylebox("panel", "PopupPanel", wood_panel())
	var menu := wood_panel()
	menu.content_margin_left = 12
	menu.content_margin_right = 12
	th.set_stylebox("panel", "PopupMenu", menu)
	th.set_stylebox("hover", "PopupMenu", _box(BUTTON_HOVER, 4, 6, 3))
	th.set_color("font_color", "PopupMenu", TEXT)
	th.set_color("font_hover_color", "PopupMenu", Color(1, 1, 0.85))
	th.set_color("font_separator_color", "PopupMenu", TEXT)
	# The top bar: dark wood with the plank frame along its bottom edge.
	th.set_type_variation("TopBar", "PanelContainer")
	var bar := StyleBoxTexture.new()
	bar.texture = TOPBAR_WOOD
	bar.texture_margin_left = WOOD_EDGE
	bar.texture_margin_right = WOOD_EDGE
	bar.texture_margin_bottom = WOOD_EDGE
	bar.texture_margin_top = 0
	bar.content_margin_left = 10
	bar.content_margin_right = 10
	bar.content_margin_top = 3
	bar.content_margin_bottom = 12
	th.set_stylebox("panel", "TopBar", bar)
	th.set_stylebox("panel", "TooltipPanel", small_plate(6, 4))
	th.set_color("font_color", "TooltipLabel", TEXT)
	th.set_color("font_color", "Label", TEXT)
	th.set_color("default_color", "RichTextLabel", TEXT)
	var sep := StyleBoxLine.new()
	sep.color = Color(0.41, 0.25, 0.17)
	sep.thickness = 2
	th.set_stylebox("separator", "HSeparator", sep)
	var vsep := StyleBoxLine.new()
	vsep.color = Color(0.41, 0.25, 0.17)
	vsep.thickness = 2
	vsep.vertical = true
	th.set_stylebox("separator", "VSeparator", vsep)
	th.set_icon("checked", "CheckBox", CHECK_ON)
	th.set_icon("unchecked", "CheckBox", CHECK_OFF)
	for sb_type in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.13, 0.09, 0.07)
		track.set_content_margin_all(3)
		th.set_stylebox("scroll", sb_type, track)
		th.set_stylebox("grabber", sb_type, _box(BUTTON_NORMAL, 4, 3, 3))
		th.set_stylebox("grabber_highlight", sb_type, _box(BUTTON_HOVER, 4, 3, 3))
		th.set_stylebox("grabber_pressed", sb_type, _box(BUTTON_PRESSED, 4, 3, 3))
	# The top bar's buttons are a little tighter so everything fits on one row.
	th.set_type_variation("BarButton", "Button")
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var tex: Texture2D = BUTTON_NORMAL if k in ["normal", "disabled"] else (BUTTON_HOVER if k == "hover" else BUTTON_PRESSED)
		th.set_stylebox(k, "BarButton", _box(tex, 4, 4, 2))
	th.set_constant("h_separation", "BarButton", 3)
	th.set_font_size("font_size", "BarButton", 14)
	# Text fields (the spin boxes) look like parchment with dark ink.
	var field := _box(FIELD_PARCHMENT, 3, 5, 2)
	th.set_stylebox("normal", "LineEdit", field)
	th.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	th.set_stylebox("read_only", "LineEdit", field)
	th.set_color("font_color", "LineEdit", TEXT_DARK)
	th.set_color("font_uneditable_color", "LineEdit", TEXT_DARK)
	th.set_color("caret_color", "LineEdit", TEXT_DARK)
	th.set_color("selection_color", "LineEdit", Color(0.5, 0.7, 0.35, 0.6))

	for type in ["Button", "OptionButton", "CheckBox"]:
		var normal: StyleBox = _box(BUTTON_NORMAL, 4, 6, 3)
		var hover: StyleBox = _box(BUTTON_HOVER, 4, 6, 3)
		var pressed: StyleBox = _box(BUTTON_PRESSED, 4, 6, 3)
		if type == "CheckBox":
			# Check boxes keep a flat look; the box itself is the control.
			normal = StyleBoxEmpty.new()
			hover = StyleBoxEmpty.new()
			pressed = StyleBoxEmpty.new()
		th.set_stylebox("normal", type, normal)
		th.set_stylebox("hover", type, hover)
		th.set_stylebox("pressed", type, pressed)
		th.set_stylebox("hover_pressed", type, pressed)
		th.set_stylebox("disabled", type, normal)
		th.set_stylebox("focus", type, StyleBoxEmpty.new())
		th.set_color("font_color", type, Color(1, 1, 1))
		th.set_color("font_hover_color", type, Color(1, 1, 0.85))
		th.set_color("font_pressed_color", type, Color(1, 0.95, 0.6))
		th.set_color("font_hover_pressed_color", type, Color(1, 0.95, 0.6))
	th.set_color("font_outline_color", "Button", Color(0.1, 0.2, 0.1))
	th.set_constant("outline_size", "Button", 2)
	return th


## The wood-framed panel used for every box and window.
static func wood_panel() -> StyleBoxTexture:
	var sb := _box(PANEL_WOOD, WOOD_EDGE, 14, 12)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return sb


## A small wooden plate for tooltips and for labels drawn on the course.
static func small_plate(pad_x: float = 5, pad_y: float = 3) -> StyleBoxTexture:
	return _box(PLATE_SMALL, 4, pad_x, pad_y)
