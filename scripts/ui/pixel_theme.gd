## Builds the game's UI theme from the pixel-art nine-slice pieces in assets/ui/.
## Applied to the whole window in main.gd, so every panel, button and dialog
## picks it up.
extends RefCounted

const PANEL_DARK = preload("res://assets/ui/panel_dark.png")
const BUTTON_NORMAL = preload("res://assets/ui/button_normal.png")
const BUTTON_HOVER = preload("res://assets/ui/button_hover.png")
const BUTTON_PRESSED = preload("res://assets/ui/button_pressed.png")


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
	var panel := _box(PANEL_DARK, 6, 8, 6)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("panel", "Panel", panel)
	th.set_stylebox("embedded_border", "Window", _box(PANEL_DARK, 6, 8, 28))
	th.set_stylebox("panel", "AcceptDialog", _box(PANEL_DARK, 6, 8, 6))
	th.set_stylebox("panel", "PopupPanel", _box(PANEL_DARK, 6, 8, 6))
	th.set_stylebox("panel", "PopupMenu", _box(PANEL_DARK, 6, 6, 6))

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
