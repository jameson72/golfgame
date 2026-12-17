## Title screen, pause menu, save slots, settings and the controls overlay.
## One page shows at a time over a dimmed course. The host (main.gd) does the
## actual new game / load / save work.
extends CanvasLayer

const Settings = preload("res://scripts/settings.gd")
const TITLE_PLATE := "res://assets/ui/title_plate.png"
const TITLE_BG := "res://assets/ui/title_bg.png"
const SLOT_COUNT := 3

var host # main.gd
var settings # settings.gd
## True on the title screen (no game to resume yet).
var at_title := true
var _root: Control
var _dim: ColorRect
var _pages := {}
var _page := ""
var _slot_mode := "load"
var _slot_box: VBoxContainer
var _slot_title: Label
var _menu_box: VBoxContainer
var _title_bg: TextureRect
## The controls page was opened from the menu (Back returns there) rather than with F1.
var _help_from_menu := false


func _ready() -> void:
	layer = 20
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	# The title screen's painting, behind everything (only on the title screen).
	_title_bg = TextureRect.new()
	_title_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists(TITLE_BG):
		_title_bg.texture = load(TITLE_BG)
	_root.add_child(_title_bg)
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.03, 0.06, 0.04, 0.55)
	_root.add_child(_dim)
	_pages.menu = _build_menu()
	_pages.slots = _build_slots()
	_pages.settings = _build_settings()
	_pages.help = _build_help()
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _center(child: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.add_child(child)
	_root.add_child(cc)
	cc.visible = false
	return cc


func _show_page(name: String) -> void:
	_title_bg.visible = at_title and _title_bg.texture != null
	_dim.color.a = 0.25 if _title_bg.visible else 0.55
	for k in _pages:
		_pages[k].visible = (k == name)
	_page = name
	_root.visible = true


func _button(parent: Control, text: String, cb: Callable, min_w: float = 260.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, 34)
	b.pressed.connect(func() -> void:
		if host != null:
			host.sfx.play("ui_click")
		cb.call())
	parent.add_child(b)
	return b


# --- Main / pause menu -------------------------------------------------------

func _build_menu() -> CenterContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	# The working title is written over the wooden plate's cream centre.
	var plate := TextureRect.new()
	plate.custom_minimum_size = Vector2(512, 192)
	plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if ResourceLoader.exists(TITLE_PLATE):
		plate.texture = load(TITLE_PLATE)
	box.add_child(plate)
	var title := Label.new()
	title.name = "Title"
	title.text = "Golf Course Builder"
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.3, 0.17, 0.08) if plate.texture != null else Color.WHITE)
	if plate.texture == null:
		title.add_theme_color_override("font_outline_color", Color(0.05, 0.15, 0.05))
		title.add_theme_constant_override("outline_size", 8)
	plate.add_child(title)
	var sub := Label.new()
	sub.text = "Design it. Run it. Play it."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.05))
	sub.add_theme_constant_override("outline_size", 6)
	box.add_child(sub)
	box.add_child(Control.new())
	var panel := PanelContainer.new()
	box.add_child(panel)
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 6)
	panel.add_child(_menu_box)
	# Wrap so the panel doesn't stretch to the art's width.
	var holder := CenterContainer.new()
	box.remove_child(panel)
	holder.add_child(panel)
	box.add_child(holder)
	return _center(box)


func _fill_menu() -> void:
	for c in _menu_box.get_children():
		_menu_box.remove_child(c)
		c.queue_free()
	if not at_title:
		_button(_menu_box, "Resume (Esc)", close)
		_button(_menu_box, "Save course...", func() -> void: open_slots("save"))
	elif settings.last_slot > 0 and host.slot_exists(settings.last_slot):
		_button(_menu_box, "Continue (slot %d)" % settings.last_slot, func() -> void: _load(settings.last_slot))
	if at_title:
		if host.has_career_autosave():
			_button(_menu_box, "Continue career", _continue_career)
		_button(_menu_box, "New career", func() -> void:
			_root.visible = false
			host.career_ui.open_new_career())
	elif host.career != null:
		_button(_menu_box, "Career map", func() -> void:
			close()
			host.career_ui.open_map())
	_button(_menu_box, "New course (free play)" if at_title else "New course", func() -> void: _new("blank"))
	_button(_menu_box, "Play the 9-hole sample", func() -> void: _new("nine"))
	_button(_menu_box, "Load course...", func() -> void: open_slots("load"))
	_button(_menu_box, "Settings", open_settings)
	_button(_menu_box, "Controls (F1)", func() -> void:
		_help_from_menu = true
		open_help())
	_button(_menu_box, "Building tips", func() -> void:
		close()
		host.start_tutorial())
	_button(_menu_box, "Quit", func() -> void: host.get_tree().quit())


func open_title() -> void:
	at_title = true
	host.ui_layer.visible = false
	_fill_menu()
	_show_page("menu")


func open_pause() -> void:
	at_title = false
	_fill_menu()
	_show_page("menu")


func close() -> void:
	if at_title:
		return # nothing to go back to: pick something from the menu
	_root.visible = false
	_page = ""


## Esc: back out of a sub-page, or close the pause menu.
func back() -> void:
	if _page == "help" and not _help_from_menu and not at_title:
		_root.visible = false
		_page = ""
	elif _page == "menu":
		close()
	elif _page != "":
		_fill_menu()
		_show_page("menu")


func _new(kind: String) -> void:
	at_title = false
	_root.visible = false
	host.ui_layer.visible = true
	host.new_game(kind)


func _continue_career() -> void:
	var err: String = host.continue_career()
	if err == "":
		at_title = false
		_root.visible = false
	else:
		_fill_menu()
		var l := Label.new()
		l.text = "Could not load the career: %s" % err
		_menu_box.add_child(l)


func _load(slot: int) -> void:
	var err: String = host.load_slot(slot)
	if err == "":
		at_title = false
		_root.visible = false
		host.ui_layer.visible = true
	else:
		_slot_title.text = "Could not load: %s" % err


# --- Save slots --------------------------------------------------------------

func _build_slots() -> CenterContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_slot_title = Label.new()
	_slot_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_slot_title)
	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 6)
	box.add_child(_slot_box)
	_button(box, "Back", back)
	return _center(panel)


func open_slots(mode: String) -> void:
	_slot_mode = mode
	_slot_title.text = "Save to which slot?" if mode == "save" else "Load which course?"
	for c in _slot_box.get_children():
		_slot_box.remove_child(c)
		c.queue_free()
	for n in range(1, SLOT_COUNT + 1):
		var info: Dictionary = host.slot_info(n)
		var text := "Slot %d: empty" % n
		if not info.is_empty():
			var holes: int = info.get("holes", 0)
			text = "Slot %d: %s\n%d hole%s, day %d, %s   saved %s" % [n, info.get("name", "Course"),
				holes, "" if holes == 1 else "s", info.get("day", 1), info.get("money_text", ""), info.get("saved", "")]
		var b := _button(_slot_box, text, _on_slot.bind(n), 420.0)
		b.custom_minimum_size.y = 52
		b.disabled = mode == "load" and info.is_empty()
	_show_page("slots")


func _on_slot(n: int) -> void:
	if _slot_mode == "save":
		var err: String = host.save_slot(n)
		if err == "":
			close()
		else:
			_slot_title.text = "Could not save: %s" % err
	else:
		_load(n)


# --- Settings ----------------------------------------------------------------

func _build_settings() -> CenterContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var t := Label.new()
	t.text = "Settings"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 20)
	box.add_child(t)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	for row in [["Music", "music", "Music"], ["Sound effects", "sfx", "SFX"], ["Birds and breeze", "ambience", "Ambience"]]:
		var l := Label.new()
		l.text = row[0]
		grid.add_child(l)
		var s := HSlider.new()
		s.name = row[1]
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.custom_minimum_size = Vector2(220, 24)
		s.focus_mode = Control.FOCUS_NONE
		var key: String = row[1]
		var bus: String = row[2]
		s.value_changed.connect(func(v: float) -> void:
			settings.set(key, v)
			host.sfx.set_volume(bus, v)
			settings.save_file())
		grid.add_child(s)
	var wl := Label.new()
	wl.text = "Window"
	grid.add_child(wl)
	var wm := OptionButton.new()
	wm.name = "window"
	wm.focus_mode = Control.FOCUS_NONE
	for m in Settings.WINDOW_MODES:
		wm.add_item(m)
	wm.item_selected.connect(func(i: int) -> void:
		settings.window_mode = i
		settings.apply_window()
		settings.save_file())
	grid.add_child(wm)
	_button(box, "Back", back)
	var cc := _center(panel)
	cc.name = "SettingsPage"
	return cc


func open_settings() -> void:
	var panel: Control = _pages.settings.get_child(0)
	var grid: GridContainer = panel.get_child(0).get_child(1)
	for key in ["music", "sfx", "ambience"]:
		(grid.get_node(key) as HSlider).set_value_no_signal(settings.get(key))
	(grid.get_node("window") as OptionButton).select(settings.window_mode)
	_show_page("settings")


# --- Controls overlay ------------------------------------------------------------

const HELP_LEFT := """[b]Building[/b]
[table=2]
[cell]1 - 9, toolbar[/cell][cell]Rough, fairway, green, sand, water, trees, path, tee, cup[/cell]
[cell]0, building list[/cell][cell]Build (R turns it, right-click removes it)[/cell]
[cell]Left drag[/cell][cell]Fill a rectangle of ground (paths: paint a line), or place the tee / cup[/cell]
[cell]Right drag[/cell][cell]Erase back to rough (a rectangle too)[/cell]
[cell]Shift + drag[/cell][cell]Paint freehand with the brush (paths: a rectangle). Esc cancels a rectangle[/cell]
[cell]- / =[/cell][cell]Brush size 1 to 6[/cell]
[cell]]   [   \\[/cell][cell]Raise, lower, level ground (drag for an area)[/cell]
[cell]Ctrl+Z[/cell][cell]Undo[/cell]
[cell]Ctrl+S[/cell][cell]Save to the current slot[/cell]
[/table]

[b]Watching and running the club[/b]
[table=2]
[cell]Space[/cell][cell]Watch a golfer play the current hole[/cell]
[cell]Side panel[/cell][cell]Holes (< > + -), fee, staff, clock (Pause, x1, x2, x3; Tab pauses)[/cell]
[/table]"""

const HELP_RIGHT := """[b]Playing it yourself (P)[/b]
[table=2]
[cell]Click / drag[/cell][cell]Aim (the caddie picks a club)[/cell]
[cell]W / S[/cell][cell]Longer / shorter club[/cell]
[cell]C[/cell][cell]Caddie's aim (on the green, the caddie's read)[/cell]
[cell]Space x3[/cell][cell]Start the power bar, set the power, set left / right[/cell]
[cell]Esc[/cell][cell]Stop playing[/cell]
[/table]

[b]Camera and general[/b]
[table=2]
[cell]WASD, arrows[/cell][cell]Pan (arrows only while playing)[/cell]
[cell]Middle drag[/cell][cell]Pan[/cell]
[cell]Mouse wheel[/cell][cell]Zoom[/cell]
[cell]Click a golfer[/cell][cell]See their mood, what they think of each hole, and follow them[/cell]
[cell]Q / E[/cell][cell]Rotate the view[/cell]
[cell]M[/cell][cell]Music on / off[/cell]
[cell]F1[/cell][cell]This list[/cell]
[cell]Esc[/cell][cell]Menu: save, load, settings[/cell]
[/table]"""


func _build_help() -> CenterContainer:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	panel.add_child(box)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)
	for txt in [HELP_LEFT, HELP_RIGHT]:
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.text = txt
		t.fit_content = true
		t.scroll_active = false
		t.custom_minimum_size = Vector2(470, 0)
		t.add_theme_constant_override("table_h_separation", 14)
		t.add_theme_font_size_override("normal_font_size", 13)
		t.add_theme_font_size_override("bold_font_size", 14)
		cols.add_child(t)
	_button(box, "Close (F1 / Esc)", back)
	return _center(panel)


func open_help() -> void:
	_show_page("help")


## F1: show the controls, or hide them again.
func toggle_help() -> void:
	if _page == "help" and _root.visible:
		if at_title:
			_fill_menu()
			_show_page("menu")
		else:
			_root.visible = false
			_page = ""
	else:
		_help_from_menu = at_title
		_show_page("help")
