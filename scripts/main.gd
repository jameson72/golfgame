## Main scene: builds the UI, handles painting, camera and rotation, and plays holes.
extends Node2D

const T = preload("res://scripts/sim/terrain.gd")
const CourseData = preload("res://scripts/sim/course_data.gd")
const GolferSim = preload("res://scripts/sim/golfer_sim.gd")
const Thoughts = preload("res://scripts/sim/thoughts.gd")
const CourseView = preload("res://scripts/view/course_view.gd")
const OverlayScript = preload("res://scripts/view/overlay.gd")
const ObjectsLayer = preload("res://scripts/view/objects_layer.gd")
const Crowd = preload("res://scripts/view/crowd.gd")
const Scorecard = preload("res://scripts/ui/scorecard.gd")
const Club = preload("res://scripts/sim/club.gd")
const HoleTraits = preload("res://scripts/sim/hole_traits.gd")
const DayReport = preload("res://scripts/ui/day_report.gd")
const PixelTheme = preload("res://scripts/ui/pixel_theme.gd")
const Buildings = preload("res://scripts/sim/buildings.gd")
const Goals = preload("res://scripts/sim/goals.gd")
const PlayMode = preload("res://scripts/play/play_mode.gd")
const GolferPanel = preload("res://scripts/ui/golfer_panel.gd")
const Audio = preload("res://scripts/audio.gd")
const Settings = preload("res://scripts/settings.gd")
const Menus = preload("res://scripts/ui/menus.gd")
const Tutorial = preload("res://scripts/ui/tutorial.gd")
const Career = preload("res://scripts/career/career.gd")
const CareerUI = preload("res://scripts/career/career_ui.gd")
const CAREER_AUTOSAVE := "user://career_autosave.json"
## Toolbar icons, in tool order (terrains, then tee and cup).
const TOOL_ICONS := [
	preload("res://assets/ui/icon_rough.png"), preload("res://assets/ui/icon_fairway.png"),
	preload("res://assets/ui/icon_green.png"), preload("res://assets/ui/icon_bunker.png"),
	preload("res://assets/ui/icon_water.png"), preload("res://assets/ui/icon_tree.png"),
	preload("res://assets/ui/icon_path.png"), preload("res://assets/ui/icon_tee.png"),
	preload("res://assets/ui/icon_cup.png"), preload("res://assets/ui/icon_building.png"),
	preload("res://assets/ui/icon_raise.png"), preload("res://assets/ui/icon_lower.png"),
	preload("res://assets/ui/icon_level.png"),
]

const ICON_MUSIC_ON = preload("res://assets/ui/icon_music_on.png")
const ICON_MUSIC_OFF = preload("res://assets/ui/icon_music_off.png")
const TOOL_TEE := 7
const TOOL_CUP := 8
const TOOL_BUILD := 9
## Ground height tools: raise or lower the brush one step per click, or drag to
## level ground to the height where the drag started.
const TOOL_RAISE := 10
const TOOL_LOWER := 11
const TOOL_LEVEL := 12
const PAN_SPEED := 700.0
## Saves made before save slots; slot 1 falls back to it.
const LEGACY_SAVE_PATH := "user://course.json"
const SLOT_PATH := "user://slot_%d.json"
const SIM_COUNT := 50
## Width of the hole box at the bottom right, and the room the scorecard needs at the bottom.
const INFO_W := 360.0
## Height of the wooden top bar; panels under it start just below.
const TOP_H := 56.0
const SCORECARD_H := 148.0

var course = CourseData.new()
var club = Club.new()
## Sandbox: building is free (pure course design).
var sandbox := false
## Warn about money once per paint stroke, not on every tile.
var warned_money := false
var view: Node2D
var overlay: Node2D
var objects: Node2D
var crowd: Node2D
## Popup about the golfer you clicked on (ui/golfer_panel.gd).
var golfer_panel: PanelContainer
## The report of the day being replayed, shown when the replay ends.
var day_controls: HBoxContainer
## The clock: 0 = paused, 1-3 = speed. Days run on their own while it's going.
var clock := 0
## The speed to go back to when Tab resumes.
var clock_resume := 1
var clock_buttons: Array = []
var clock_label: Label
## The day being played out on screen ({} between days), and its profit, which
## lands in the bank when the day ends.
var day_live: Dictionary = {}
var day_profit_pending := 0
## Timeline seconds of the current day so far.
var closed_time := 0.0
var last_report: Dictionary = {}
## A tournament crowd is out (career): the clock waits for it.
var event_running := false
var camera_tween: Tween
var camera: Camera2D
var rng := RandomNumberGenerator.new()

var current_tool: int = T.FAIRWAY
var build_type: String = Buildings.ORDER[0]
var build_facing := 1
var brush := 1
var painting := false
var erasing := false
var panning := false
var busy := false
var skill := 0.5

## Last animated golfer's score per hole, and average from the last batch (null = none).
var last_scores: Array = []
## Snapshots of the course (to_dict) taken before each edit, newest last.
var undo_stack: Array = []
const UNDO_LIMIT := 40
var averages: Array = []

## The top bar's tool groups: each opens a list of its tools.
const TOOL_GROUPS := [
	{"name": "Terrain", "tools": [0, 1, 2, 3, 4, 5, 6], "tip": "Paint rough, fairway, green, sand, water, trees or path (keys 1-7)"},
	{"name": "Hole", "tools": [TOOL_TEE, TOOL_CUP], "tip": "Place the tee (8) and the cup (9)"},
	{"name": "Land", "tools": [TOOL_RAISE, TOOL_LOWER, TOOL_LEVEL], "tip": "Raise ( ] ), lower ( [ ) or level ( \\ ) the ground"},
	{"name": "Build", "tools": [TOOL_BUILD], "tip": "Buildings and decorations (0, R turns)"},
]
var tool_group_buttons: Array = []
var status_label: Label
var hole_label: Label
var log_label: RichTextLabel
var skill_label: Label
var scorecard: PanelContainer
var money_label: Label
var fee_box: SpinBox
var staff_boxes := {} # STAFF id -> SpinBox
var dues_box: SpinBox
## Height the Level tool drags the ground to (-1 until the drag starts).
var level_height := -1
## Brush strokes: the last cell painted, so a fast drag fills the gap between
## mouse positions, and the grid corners already raised or lowered this stroke
## (each moves one step per stroke, however often the brush passes).
var last_stroke_cell := Vector2i(-9999, -9999)
var stroke_vertices := {}
## Dragging with a ground tool fills a rectangle (Shift+drag paints freehand
## instead; for paths it is the other way round): where it started, or (-1, -1).
var rect_start := Vector2i(-1, -1)
## The rectangle being dragged is with the right button (fills with rough).
var rect_erase := false
const NO_RECT := Vector2i(-1, -1)
var brush_opt: OptionButton
const MAX_BRUSH := 6
## True while a sample course or save is being loaded, so goals aren't paid for it.
var suppress_goals := false
var goals_dialog: AcceptDialog
var day_report: AcceptDialog
## Playing the course yourself, as one of the pros.
var play: Node2D
## Sound effects, ambience and music.
var sfx: Node
## The hole box at the bottom right: hole picker, hole stats, clock and log
## (hidden while playing yourself).
var info_panel: PanelContainer
## The pixel-art UI theme (pixel_theme.gd), given to every UI root.
var ui_theme: Theme
var top_bar: PanelContainer
var ui_layer: CanvasLayer
var music_button: Button
var settings = Settings.new()
var menus: CanvasLayer
var tutorial: PanelContainer
## Save slot this course was loaded from or last saved to (0 = none yet).
var current_slot := 0
## Career mode state (career.gd), or null in free play.
var career = null
var career_ui: CanvasLayer
## Side-panel controls that only make sense in free play (samples, clear, sandbox).
var freeplay_controls: Array = []
var sandbox_box: CheckBox


func _ready() -> void:
	rng.randomize()
	# The pixel theme has to be set on each UI root: a theme on the window doesn't
	# reach controls under a CanvasLayer (they'd get Godot's see-through default).
	ui_theme = PixelTheme.make()
	get_tree().root.theme = ui_theme
	get_tree().node_added.connect(_theme_ui_root)
	RenderingServer.set_default_clear_color(Color("101a14"))
	view = CourseView.new()
	add_child(view)
	view.set_course(course)
	objects = ObjectsLayer.new()
	add_child(objects)
	overlay = OverlayScript.new()
	overlay.view = view
	overlay.objects = objects
	add_child(overlay)
	objects.setup(view, overlay)
	crowd = Crowd.new()
	add_child(crowd)
	crowd.setup(view, objects)
	objects.crowd = crowd
	crowd.finished.connect(_on_day_replay_done)
	crowd.finished.connect(func() -> void:
		if career_ui != null:
			career_ui.on_crowd_finished())
	sfx = Audio.new()
	add_child(sfx)
	play = PlayMode.new()
	play.host = self
	add_child(play)
	camera = Camera2D.new()
	camera.zoom = Vector2(1.6, 1.6)
	add_child(camera)
	camera.make_current()
	course.changed.connect(_on_course_changed)
	_build_ui()
	settings.load_file()
	settings.apply_window()
	sfx.set_volume("Music", settings.music)
	sfx.set_volume("SFX", settings.sfx)
	sfx.set_volume("Ambience", settings.ambience)
	tutorial = Tutorial.new()
	tutorial.host = self
	ui_layer.add_child(tutorial)
	tutorial.finished.connect(func() -> void:
		settings.tutorial_done = true
		settings.save_file())
	menus = Menus.new()
	menus.host = self
	menus.settings = settings
	add_child(menus)
	career_ui = CareerUI.new()
	career_ui.host = self
	add_child(career_ui)
	career_ui.build_panel(ui_layer)
	golfer_panel = GolferPanel.new()
	golfer_panel.host = self
	golfer_panel.crowd = crowd
	ui_layer.add_child(golfer_panel)
	play.hole_scored.connect(_on_pro_hole)
	play.stopped.connect(func(scores: Dictionary) -> void: career_ui.on_play_stopped(scores))
	# The 9-hole sample sits behind the title screen.
	suppress_goals = true
	course.build_sample_nine()
	Goals.mark_met_without_reward(club, course)
	suppress_goals = false
	_focus_hole(0, false)
	_update_money()
	menus.open_title()


## Starts a fresh game: "blank" (an empty map) or "nine" (the 9-hole sample).
func new_game(kind: String) -> void:
	if play.active:
		play.quit()
	_drop_day()
	career = null
	club = Club.new()
	_sync_club_ui()
	_set_career_ui()
	suppress_goals = true
	if kind == "nine":
		course.build_sample_nine()
	else:
		course.clear()
	Goals.mark_met_without_reward(club, course)
	suppress_goals = false
	undo_stack.clear()
	current_slot = 0
	overlay.clear()
	log_label.clear()
	_log("[b]Welcome![/b] Paint terrain, place tees and cups, then pick [b]Play > Watch a round[/b].")
	_log("Press [b]P[/b] to take a pro out and play the course yourself. [b]F1[/b] lists every control, [b]Esc[/b] opens the menu.")
	_log("Set a green fee and press [b]x1[/b] (top bar) to start the clock: golfers arrive and days roll by. [b]Goals[/b] (top bar) suggests what to aim for.")
	_update_money()
	_refresh_panels()
	view.queue_redraw()
	_focus_hole(0, false)
	if kind == "blank" and not settings.tutorial_done:
		start_tutorial()


func _toggle_music() -> void:
	var on: bool = sfx.toggle_music()
	music_button.icon = ICON_MUSIC_ON if on else ICON_MUSIC_OFF
	_log("Music %s (M)." % ("on" if on else "off"))


func start_tutorial() -> void:
	tutorial.start()


## Fee, dues and staff boxes show the club's values (after a new game or a load).
func _sync_club_ui() -> void:
	fee_box.set_value_no_signal(club.green_fee_per_hole)
	for id in staff_boxes:
		staff_boxes[id].set_value_no_signal(club.staff.get(id, 0))
	dues_box.set_value_no_signal(club.membership_dues)


# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	ui_layer = layer
	add_child(layer)

	var top := PanelContainer.new()
	top_bar = top
	top.custom_minimum_size = Vector2(1400, 0)
	top.theme_type_variation = "TopBar"
	layer.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 3)
	top.add_child(bar)

	# Building tools, grouped: each button opens a short list under it and shows
	# the tool last picked from it.
	var names: Array = T.NAMES.duplicate()
	names.append("Tee")
	names.append("Cup")
	names.append("Building")
	names.append("Raise ground")
	names.append("Lower ground")
	names.append("Level ground")
	var keys := {TOOL_RAISE: "]", TOOL_LOWER: "[", TOOL_LEVEL: "\\"}
	for g in TOOL_GROUPS:
		var box := _drop_button(bar, g.name, TOOL_ICONS[g.tools[0]], g.tip)
		var gb: Button = box.get_meta("button")
		tool_group_buttons.append(gb)
		if g.name == "Build":
			_build_list(box)
			continue
		for i in g.tools:
			var key: String = keys.get(i, str((i + 1) % 10))
			_popup_item(box, TOOL_ICONS[i], "%s  (%s)" % [names[i], key], func() -> void: _select_tool(i))
	brush_opt = OptionButton.new()
	brush_opt.focus_mode = Control.FOCUS_NONE
	brush_opt.fit_to_longest_item = false
	brush_opt.custom_minimum_size.x = 64
	brush_opt.tooltip_text = "Brush size (- and = keys) for clicks and Shift+drag freehand painting."
	for s in range(1, MAX_BRUSH + 1):
		brush_opt.add_item("%d" % s)
	brush_opt.item_selected.connect(func(idx: int) -> void:
		brush = idx + 1
		_update_hover())
	var brush_icon := TextureRect.new()
	brush_icon.texture = preload("res://assets/ui/icon_brush_size.png")
	brush_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	brush_icon.tooltip_text = brush_opt.tooltip_text
	brush_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_child(brush_icon)
	bar.add_child(brush_opt)
	bar.add_child(VSeparator.new())
	_add_icon_button(bar, preload("res://assets/ui/icon_rotate_left.png"), "Rotate left (Q)", _rotate.bind(-1))
	_add_icon_button(bar, preload("res://assets/ui/icon_rotate_right.png"), "Rotate right (E)", _rotate.bind(1))
	_add_icon_button(bar, preload("res://assets/ui/icon_undo.png"), "Undo (Ctrl+Z)", _undo)
	bar.add_child(VSeparator.new())

	# Play: watch a golfer, run a batch, or take a pro out yourself.
	var play_box := _drop_button(bar, "Play", preload("res://assets/ui/icon_play.png"), "Test the course or play it yourself")
	_popup_item(play_box, preload("res://assets/ui/icon_play.png"), "Play it yourself  (P)", _on_play_yourself)
	play_box.add_child(HSeparator.new())
	_popup_item(play_box, null, "Watch this hole  (Space)", _on_play_hole)
	_popup_item(play_box, null, "Watch a round", _on_play_round)
	_popup_item(play_box, null, "Sim %d rounds" % SIM_COUNT, _on_sim_many)
	skill_label = Label.new()
	skill_label.add_theme_font_size_override("font_size", 12)
	play_box.add_child(skill_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = skill
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size.x = 200
	slider.tooltip_text = "How good the golfers you watch are"
	slider.value_changed.connect(func(v: float) -> void:
		skill = v
		_update_skill_label())
	play_box.add_child(slider)
	_update_skill_label()

	# Club: prices, members and staff.
	var club_box := _drop_button(bar, "Club", preload("res://assets/ui/icon_money.png"), "Green fee, memberships, staff and the day report")
	var club_row := HBoxContainer.new()
	club_box.add_child(club_row)
	var fee_label := Label.new()
	fee_label.text = "Green fee $"
	fee_label.tooltip_text = "Green fee per hole"
	fee_label.custom_minimum_size.x = 125
	club_row.add_child(fee_label)
	var fee := SpinBox.new()
	fee_box = fee
	fee.min_value = 0
	fee.max_value = 100
	fee.value = club.green_fee_per_hole
	fee.suffix = "/hole"
	fee.focus_mode = Control.FOCUS_NONE
	fee.get_line_edit().focus_mode = Control.FOCUS_CLICK
	fee.value_changed.connect(func(v: float) -> void:
		club.green_fee_per_hole = int(v)
		_update_money())
	# Enter applies the typed fee and hands the keyboard back to the game.
	fee.get_line_edit().text_submitted.connect(func(_t: String) -> void:
		fee.apply()
		fee.get_line_edit().release_focus())
	club_row.add_child(fee)
	var dues_row := HBoxContainer.new()
	club_box.add_child(dues_row)
	var dues_label := Label.new()
	dues_label.text = "Member dues $"
	dues_label.custom_minimum_size.x = 125
	dues_label.tooltip_text = "Weekly membership dues. 0 = no memberships. Very happy visitors may join if the dues\nare worth it to them; members pay every week instead of green fees, play often,\nand cancel if the course is worn or slow."
	dues_label.mouse_filter = Control.MOUSE_FILTER_STOP
	dues_row.add_child(dues_label)
	dues_box = SpinBox.new()
	dues_box.min_value = 0
	dues_box.max_value = 1000
	dues_box.step = 5
	dues_box.value = club.membership_dues
	dues_box.suffix = "/wk"
	dues_box.tooltip_text = dues_label.tooltip_text
	dues_box.focus_mode = Control.FOCUS_NONE
	dues_box.get_line_edit().focus_mode = Control.FOCUS_NONE
	dues_box.value_changed.connect(func(v: float) -> void:
		club.membership_dues = int(v)
		_update_money())
	dues_row.add_child(dues_box)
	for id in Club.STAFF:
		var info: Dictionary = Club.STAFF[id]
		var staff_row := HBoxContainer.new()
		club_box.add_child(staff_row)
		var lbl := Label.new()
		lbl.text = info.label
		lbl.custom_minimum_size.x = 125
		lbl.tooltip_text = "%s: %s $%d a day each, paid with the upkeep." % [info.label, info.blurb, info.wage]
		lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		staff_row.add_child(lbl)
		var box := SpinBox.new()
		box.min_value = 0
		box.max_value = Club.MAX_STAFF
		box.value = club.staff.get(id, 0)
		box.tooltip_text = lbl.tooltip_text
		box.focus_mode = Control.FOCUS_NONE
		box.get_line_edit().focus_mode = Control.FOCUS_NONE
		box.value_changed.connect(func(v: float) -> void:
			club.set_staff(id, int(v))
			_update_money())
		staff_row.add_child(box)
		staff_boxes[id] = box
	sandbox_box = CheckBox.new()
	sandbox_box.text = "Sandbox (free building)"
	sandbox_box.focus_mode = Control.FOCUS_NONE
	sandbox_box.toggled.connect(func(on: bool) -> void:
		sandbox = on
		_update_money())
	club_box.add_child(sandbox_box)
	freeplay_controls.append(sandbox_box)
	club_box.add_child(HSeparator.new())
	_popup_item(club_box, null, "Last day's report", func() -> void:
		if not last_report.is_empty():
			day_report.show_report(last_report))

	# Course: samples, clearing, saving and loading.
	var course_box := _drop_button(bar, "Course", null, "Save, load, sample courses")
	freeplay_controls.append(_popup_item(course_box, null, "Load the 3-hole starter course", _on_sample.bind(0)))
	freeplay_controls.append(_popup_item(course_box, null, "Load the 9-hole showcase course", _on_sample.bind(1)))
	freeplay_controls.append(_popup_item(course_box, null, "Clear the map", _on_clear))
	_popup_item(course_box, null, "Save...", func() -> void: menus.open_slots("save"))
	_popup_item(course_box, null, "Load...", func() -> void:
		if not busy:
			menus.open_slots("load"))
	bar.add_child(VSeparator.new())

	# The clock: time runs on its own, days roll over, golfers play live.
	day_controls = HBoxContainer.new()
	day_controls.add_theme_constant_override("separation", 0)
	bar.add_child(day_controls)
	var clock_group := ButtonGroup.new()
	for spec in [["||", 0], ["x1", 1], ["x2", 2], ["x3", 3]]:
		var b := Button.new()
		b.text = spec[0]
		b.toggle_mode = true
		b.button_group = clock_group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = spec[1] == 0
		b.custom_minimum_size.x = 32
		b.tooltip_text = "Pause the clock (Tab)" if spec[1] == 0 else "Run the clock at %s speed (Tab pauses and resumes)" % spec[0]
		b.pressed.connect(set_clock.bind(spec[1]))
		day_controls.add_child(b)
		clock_buttons.append(b)
	bar.add_child(VSeparator.new())
	money_label = Label.new()
	bar.add_child(money_label)
	money_label.tooltip_text = "Money, reputation (stars out of 5) and the day"
	money_label.mouse_filter = Control.MOUSE_FILTER_STOP
	money_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_button(bar, "Goals", _show_goals)
	music_button = Button.new()
	music_button.icon = ICON_MUSIC_ON
	music_button.tooltip_text = "Music on / off (M)"
	music_button.focus_mode = Control.FOCUS_NONE
	music_button.pressed.connect(_toggle_music)
	bar.add_child(music_button)
	_add_icon_button(bar, preload("res://assets/ui/icon_help.png"), "Controls (F1)", func() -> void: menus.toggle_help())
	_add_icon_button(bar, preload("res://assets/ui/icon_menu.png"), "Menu: save, load, settings (Esc)", func() -> void:
		if not busy:
			menus.open_pause())
	# Everything on the bar uses the tighter button style.
	for c in bar.get_children():
		if c is Button and c.theme_type_variation == "":
			c.theme_type_variation = "BarButton"
	for c in day_controls.get_children():
		c.theme_type_variation = "BarButton"
	_select_tool(current_tool)

	# The hole box (bottom right): which hole, how it plays, the clock and the log.
	var info_bg := PanelContainer.new()
	info_panel = info_bg
	info_bg.custom_minimum_size = Vector2(INFO_W, 0)
	layer.add_child(info_bg)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 2)
	info_bg.add_child(side)
	var hole_row := HBoxContainer.new()
	side.add_child(hole_row)
	_add_button(hole_row, "<", _change_hole.bind(-1))
	hole_label = Label.new()
	hole_label.custom_minimum_size = Vector2(110, 0)
	hole_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hole_row.add_child(hole_label)
	_add_button(hole_row, ">", _change_hole.bind(1))
	_add_button(hole_row, "+", _on_add_hole)
	(hole_row.get_child(hole_row.get_child_count() - 1) as Button).tooltip_text = "Add a hole"
	_add_button(hole_row, "-", _on_remove_hole)
	(hole_row.get_child(hole_row.get_child_count() - 1) as Button).tooltip_text = "Remove this hole"
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.custom_minimum_size.x = INFO_W - 16
	side.add_child(status_label)
	clock_label = Label.new()
	clock_label.add_theme_font_size_override("font_size", 11)
	clock_label.modulate = Color(1, 1, 1, 0.8)
	clock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	clock_label.custom_minimum_size.x = INFO_W - 16
	side.add_child(clock_label)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(INFO_W - 16, 96)
	log_label.add_theme_font_size_override("normal_font_size", 12)
	log_label.add_theme_font_size_override("bold_font_size", 12)
	side.add_child(log_label)

	day_report = DayReport.new()
	layer.add_child(day_report)

	scorecard = Scorecard.new()
	scorecard.position = Vector2(4, 652)
	layer.add_child(scorecard)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()


## A top-bar button that opens a small panel of controls under it. Returns the
## panel's list (its button is in the "button" meta).
func _drop_button(bar: Control, text: String, icon: Texture2D, tip: String) -> VBoxContainer:
	var b := Button.new()
	b.text = text
	b.icon = icon
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "BarButton"
	bar.add_child(b)
	var pop := PopupPanel.new()
	b.add_child(pop)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.set_meta("button", b)
	box.set_meta("popup", pop)
	pop.add_child(box)
	# A click on the button while its panel is open just closes it.
	var hidden_at := [-1000]
	pop.popup_hide.connect(func() -> void: hidden_at[0] = Time.get_ticks_msec())
	b.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - hidden_at[0] < 250:
			return
		pop.reset_size()
		pop.position = Vector2i(b.get_screen_position() + Vector2(0, b.size.y + 2))
		pop.popup())
	return box


## A row in a drop-down panel; picking it closes the panel.
func _popup_item(box: VBoxContainer, icon: Texture2D, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = icon
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		(box.get_meta("popup") as PopupPanel).hide()
		cb.call())
	box.add_child(b)
	return b


## The Build list: every building and decoration with its cost.
func _build_list(box: VBoxContainer) -> void:
	var hint := Label.new()
	hint.text = "Key 0 picks the last one. R turns it."
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(1, 1, 1, 0.7)
	box.add_child(hint)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for id in Buildings.ORDER:
		var b := Button.new()
		b.text = "%s  $%d" % [Buildings.TYPES[id].name, Buildings.TYPES[id].cost]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void:
			(box.get_meta("popup") as PopupPanel).hide()
			build_type = id
			_select_tool(TOOL_BUILD))
		grid.add_child(b)


## Gives the pixel theme to a control or window that starts a UI tree (one whose
## parent is a CanvasLayer or other non-Control node).
func _theme_ui_root(n: Node) -> void:
	if n is Control and not (n.get_parent() is Control) and (n as Control).theme == null:
		(n as Control).theme = ui_theme
	elif n is Window and (n as Window).theme == null:
		(n as Window).theme = ui_theme


## Screen area the toolbar and the bottom row (scorecard, hole box) leave free for the course.
func view_free() -> Rect2:
	var vp := get_viewport_rect().size
	return Rect2(0, TOP_H, maxf(200.0, vp.x), maxf(200.0, vp.y - TOP_H - SCORECARD_H - 7.0))


## Keeps the panels at the window's edges when it is resized or maximized.
func _layout() -> void:
	var vp := get_viewport_rect().size
	top_bar.custom_minimum_size.x = vp.x
	top_bar.size.x = vp.x
	info_panel.reset_size()
	info_panel.position = Vector2(vp.x - INFO_W - 4, vp.y - info_panel.size.y - 4)
	scorecard.reset_size()
	scorecard.position = Vector2(4, vp.y - scorecard.size.y - 4)
	if play != null:
		play.layout(vp)
	if tutorial != null and tutorial.visible:
		tutorial._place()


func _swatch(c: Color) -> Texture2D:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


func _add_icon_button(parent: Control, icon: Texture2D, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.icon = icon
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)


func _add_button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)


func _update_skill_label() -> void:
	var level := "Beginner"
	if skill >= 0.8:
		level = "Expert"
	elif skill >= 0.55:
		level = "Good"
	elif skill >= 0.3:
		level = "Average"
	skill_label.text = "Golfer skill: %s (%d%%)" % [level, roundi(skill * 100.0)]


func _select_tool(i: int) -> void:
	current_tool = i
	for g in TOOL_GROUPS.size():
		var b: Button = tool_group_buttons[g]
		var has: bool = TOOL_GROUPS[g].tools.has(i)
		b.toggle_mode = true
		b.set_pressed_no_signal(has)
		if has:
			b.icon = TOOL_ICONS[i]


func _on_course_changed() -> void:
	# Any edit makes old scores stale.
	last_scores.resize(course.hole_count())
	last_scores.fill(null)
	averages.resize(course.hole_count())
	averages.fill(null)
	_refresh_panels()
	if not suppress_goals and not busy:
		_check_goals({})
	if tutorial != null:
		tutorial.check()


func _refresh_panels() -> void:
	if hole_label == null:
		return
	var i: int = course.current
	hole_label.text = "Hole %d of %d" % [i + 1, course.hole_count()]
	var problem: String = course.hole_problem(i)
	if not course.hole_ready(i):
		status_label.text = "Place a tee (8) and a cup (9) for this hole."
	else:
		var yards: int = course.hole_yards_of(i)
		var plays: int = course.plays_like_of(i)
		var plays_note := " (plays %d)" % plays if absi(plays - yards) >= 5 else ""
		status_label.text = "%d yards%s, par %d, condition %d%%" % [yards, plays_note, course.par_of(i),
			roundi(course.holes[i].get("condition", 100.0))]
		var traits: Array = HoleTraits.traits_of(course, i)
		if not traits.is_empty():
			status_label.text += "\n" + ", ".join(PackedStringArray(HoleTraits.names(traits)))
		if problem != "":
			status_label.text += "\nThe " + problem + "."
	var yards: Array = []
	var pars: Array = []
	for h in course.hole_count():
		yards.append(course.hole_yards_of(h) if course.hole_ready(h) else 0)
		pars.append(course.par_of(h) if course.hole_ready(h) else 0)
	scorecard.refresh(yards, pars, last_scores, averages, i)
	_layout.call_deferred()
	objects.queue_redraw()


func _update_money() -> void:
	if money_label == null:
		return
	var cost_note := "  Sandbox" if sandbox else ""
	var members := "  %d members" % club.members.size() if club.membership_dues > 0 or not club.members.is_empty() else ""
	money_label.text = "%s  %s %.1f  Day %d%s%s" % [
		DayReport.money_text(club.money), DayReport.stars(club.reputation), club.reputation, club.day, members, cost_note]


func _log(text: String) -> void:
	log_label.append_text(text + "\n")


# --- Camera and rotation -----------------------------------------------------

func _rotate(dir: int) -> void:
	# Keep the tile at the centre of the screen in the centre after turning.
	var moving := camera_tween != null and camera_tween.is_valid() and camera_tween.is_running()
	if moving:
		# A focus move was under way: redo it for the new view instead.
		camera_tween.kill()
		view.rotation_steps += dir
		if play.active:
			play.reframe(false)
		else:
			_focus_hole(course.current, false)
	else:
		var center_tile: Vector2 = view.screen_to_tile(camera.position)
		view.rotation_steps += dir
		camera.position = view.tile_to_screen(center_tile)
	overlay.queue_redraw()


## Centre the camera between the tee and cup of hole i.
func _focus_hole(i: int, smooth: bool = true) -> void:
	if course.hole_ready(i):
		var h: Dictionary = course.holes[i]
		await frame_tiles(course.cell_center(h.tee), course.cell_center(h.cup), smooth)
	else:
		await _move_camera(view.map_center_screen(), 1.0, smooth)


## Centre the camera on the map points a and b, zoomed to fit both (up to max_zoom).
func frame_tiles(a_tile: Vector2, b_tile: Vector2, smooth: bool = true, max_zoom: float = 2.0) -> void:
	var a: Vector2 = view.tile_to_screen(a_tile)
	var b: Vector2 = view.tile_to_screen(b_tile)
	# Fit both, with a margin, into the part of the screen the panels leave free.
	var extent := (a - b).abs() + Vector2(160, 140)
	var zoom := clampf(minf(view_free().size.x / extent.x, view_free().size.y / extent.y), 0.7, max_zoom)
	await _move_camera((a + b) * 0.5, zoom, smooth)


## Camera position that puts world point p in the middle of the free screen area.
func camera_target_for(p: Vector2, zoom: float) -> Vector2:
	var screen_mid := get_viewport_rect().size * 0.5
	return p - (view_free().get_center() - screen_mid) / zoom


func _move_camera(target: Vector2, zoom: float, smooth: bool) -> void:
	# Offset so the point sits in the middle of the free area, clear of the panels.
	target = camera_target_for(target, zoom)
	if camera_tween != null and camera_tween.is_valid():
		camera_tween.kill()
	if smooth:
		var tw := create_tween().set_parallel()
		camera_tween = tw
		tw.tween_property(camera, "position", target, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(camera, "zoom", Vector2(zoom, zoom), 0.6).set_trans(Tween.TRANS_SINE)
		await tw.finished
	else:
		camera.position = target
		camera.zoom = Vector2(zoom, zoom)


func _change_hole(dir: int) -> void:
	if busy:
		return
	course.current = posmod(course.current + dir, course.hole_count())
	overlay.clear()
	_refresh_panels()
	_focus_hole(course.current)


func _on_add_hole() -> void:
	if busy:
		return
	if course.hole_count() >= CourseData.MAX_HOLES:
		_log("[color=orange]A course can have at most %d holes.[/color]" % CourseData.MAX_HOLES)
		return
	if career != null and career.in_site() and course.hole_count() >= int(career.site().holes):
		_log("[color=orange]%s has room for %d holes.[/color]" % [career.site().name, int(career.site().holes)])
		return
	_push_undo()
	course.add_hole()
	_select_tool(TOOL_TEE)
	_log("Hole %d added. Place its tee, then its cup on a green." % (course.current + 1))


func _on_remove_hole() -> void:
	if busy:
		return
	_push_undo()
	course.remove_current_hole()
	overlay.clear()


# --- Input -------------------------------------------------------------------

func _process(delta: float) -> void:
	_tick_clock(delta)
	if menus != null and menus.is_open():
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return # typing a fee, not panning
	var move := Vector2.ZERO
	# While playing yourself, W and S change clubs: only the arrow keys pan.
	var wasd: bool = not play.active
	if (wasd and Input.is_key_pressed(KEY_A)) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if (wasd and Input.is_key_pressed(KEY_D)) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if (wasd and Input.is_key_pressed(KEY_W)) or Input.is_key_pressed(KEY_UP):
		move.y -= 1
	if (wasd and Input.is_key_pressed(KEY_S)) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1
	if move != Vector2.ZERO:
		camera.position += move.normalized() * PAN_SPEED * delta / camera.zoom.x


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		menus.toggle_help()
		return
	if menus.is_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			menus.back()
		return
	if career_ui.is_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			if career != null and career.in_site():
				career_ui.close()
			else:
				career_ui.close()
				menus.open_title()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and rect_start != NO_RECT:
		_cancel_rect()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and not play.active:
		if not busy:
			menus.open_pause()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_S and event.ctrl_pressed:
		_quick_save()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		_toggle_music()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and not play.active:
		toggle_clock()
		return
	if play.active:
		_play_mode_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k == KEY_P:
			_on_play_yourself()
		elif k == KEY_Z and event.ctrl_pressed:
			_undo()
		elif k >= KEY_1 and k <= KEY_9:
			_select_tool(k - KEY_1)
		elif k == KEY_0:
			_select_tool(TOOL_BUILD)
		elif k == KEY_BRACKETRIGHT:
			_select_tool(TOOL_RAISE)
		elif k == KEY_BRACKETLEFT:
			_select_tool(TOOL_LOWER)
		elif k == KEY_BACKSLASH:
			_select_tool(TOOL_LEVEL)
		elif k == KEY_MINUS or k == KEY_EQUAL or k == KEY_KP_SUBTRACT or k == KEY_KP_ADD:
			var up_size := k == KEY_EQUAL or k == KEY_KP_ADD
			brush = clampi(brush + (1 if up_size else -1), 1, MAX_BRUSH)
			brush_opt.select(brush - 1)
			_update_hover()
		elif k == KEY_R:
			build_facing = (build_facing + 1) % 4
			_update_hover()
		elif k == KEY_SPACE:
			_on_play_hole()
		elif k == KEY_Q:
			_rotate(-1)
		elif k == KEY_E:
			_rotate(1)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			# Clicking the map takes keyboard focus away from the fee box.
			if fee_box.get_line_edit().has_focus():
				fee_box.apply()
			get_viewport().gui_release_focus()
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					camera.zoom = (camera.zoom * 1.1).clamp(Vector2(0.5, 0.5), Vector2(4, 4))
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					camera.zoom = (camera.zoom / 1.1).clamp(Vector2(0.5, 0.5), Vector2(4, 4))
			MOUSE_BUTTON_MIDDLE:
				panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				# Clicking a golfer on the course opens their panel instead of painting.
				if mb.pressed and golfer_panel.try_pick(crowd.get_global_mouse_position()):
					return
				if _rect_button(mb, false):
					return
				painting = mb.pressed
				erasing = false
				level_height = -1
				_start_stroke()
				if mb.pressed:
					_push_undo()
					_apply_at_mouse()
					if current_tool != TOOL_BUILD and not busy:
						sfx.play("build_place", -4.0)
			MOUSE_BUTTON_RIGHT:
				if _rect_button(mb, true):
					return
				painting = mb.pressed
				erasing = true
				level_height = -1
				_start_stroke()
				if mb.pressed:
					_push_undo()
					_apply_at_mouse()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if panning:
			camera.position -= mm.relative / camera.zoom.x
		elif painting:
			_apply_at_mouse()
		_update_hover()


## While playing yourself: the round gets the input first; the camera keeps
## rotate, zoom and middle-drag pan.
func _play_mode_input(event: InputEvent) -> void:
	if play.handle_input(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			_rotate(-1)
		elif event.keycode == KEY_E:
			_rotate(1)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					camera.zoom = (camera.zoom * 1.1).clamp(Vector2(0.5, 0.5), Vector2(4, 4))
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					camera.zoom = (camera.zoom / 1.1).clamp(Vector2(0.5, 0.5), Vector2(4, 4))
			MOUSE_BUTTON_MIDDLE:
				panning = mb.pressed
	elif event is InputEventMouseMotion and panning:
		camera.position -= (event as InputEventMouseMotion).relative / camera.zoom.x


func _start_stroke() -> void:
	last_stroke_cell = Vector2i(-9999, -9999)
	stroke_vertices.clear()


## Ground tools fill a rectangle when dragged: press marks one corner, release
## fills up to the other (right button fills with rough). A click without moving
## paints the brush. Holding Shift swaps to freehand painting (paths are freehand
## by default and Shift gives the rectangle). Pressing the other button or Esc
## mid-drag cancels. Returns true when it took the click.
func _rect_button(mb: InputEventMouseButton, erase: bool) -> bool:
	var cell: Vector2i = view.screen_to_cell(view.get_local_mouse_position())
	if mb.pressed:
		if rect_start != NO_RECT:
			_cancel_rect()
			return true
		if busy or not _rect_mode(mb.shift_pressed) or not course.in_bounds(cell):
			return false
		rect_start = cell
		rect_erase = erase
		painting = false
		_update_hover()
		return true
	if rect_start == NO_RECT or erase != rect_erase:
		return rect_start != NO_RECT
	var start := rect_start
	rect_start = NO_RECT
	# Letting go past the edge of the map fills up to the edge.
	cell = cell.clamp(Vector2i.ZERO, Vector2i(CourseData.W - 1, CourseData.H - 1))
	var cells: Array = course.cells_in_brush(cell, brush - 1) if cell == start else _rect_cells(start, cell)
	_push_undo()
	_paint_cells_paid(cells, T.ROUGH if erase else current_tool)
	sfx.play("build_place", -4.0)
	overlay.clear()
	_update_hover()
	return true


## Whether a press with the current tool starts a rectangle.
func _rect_mode(shift: bool) -> bool:
	if current_tool >= TOOL_TEE:
		return false
	return (current_tool != T.PATH) != shift


func _cancel_rect() -> void:
	rect_start = NO_RECT
	_update_hover()


func _rect_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
			if course.in_bounds(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


## Paint the brush at cell with terrain t, paying for it unless in sandbox mode.
func _paint_paid(cell: Vector2i, t: int) -> void:
	_paint_cells_paid(course.cells_in_brush(cell, brush - 1), t)


## Paint these cells with terrain t, paying for it unless in sandbox mode.
func _paint_cells_paid(cells: Array, t: int) -> void:
	if not sandbox:
		var cost: int = club.paint_cost(course, cells, t)
		if cost > 0 and not club.try_spend(cost):
			if not warned_money:
				_log("[color=orange]Not enough money for that ($%d).[/color]" % cost)
				warned_money = true
			return
		_update_money()
	course.paint_cells(cells, t)


## Raise, lower or level the ground under the brush, paying for the earthworks.
## Raise and lower move one step per click (right click does the opposite);
## level drags the ground to the height where the drag began.
func _shape_ground(cell: Vector2i) -> void:
	var cells: Array = course.cells_in_brush(cell, brush - 1)
	var before: PackedByteArray = course.heights.duplicate()
	var steps := 0
	if current_tool == TOOL_LEVEL:
		if level_height < 0:
			level_height = course.vertex_height(cell)
		steps = course.level_cells(cells, level_height)
	else:
		var up := (current_tool == TOOL_RAISE) != erasing
		var fresh: Array = []
		for v in CourseData.corners_of(cells):
			if not stroke_vertices.has(v):
				stroke_vertices[v] = true
				fresh.append(v)
		steps = course.raise_vertices(fresh, 1 if up else -1)
	if steps == 0:
		return
	var touched_building := false
	for b in course.buildings:
		for c in Buildings.cells(b.type, b.cell, b.facing):
			if not course.cell_level(c):
				touched_building = true
	var cost: int = 0 if sandbox else club.earth_cost(steps)
	if touched_building or (cost > 0 and not club.try_spend(cost)):
		course.heights = before
		course.changed.emit()
		if touched_building:
			_log("[color=orange]Buildings need level ground: move them first.[/color]")
		elif not warned_money:
			_log("[color=orange]Not enough money for that earthwork ($%d).[/color]" % cost)
			warned_money = true
		painting = false
		return
	_update_money()


func _place_building(cell: Vector2i) -> void:
	var problem: String = course.building_problem(build_type, cell, build_facing)
	if problem != "":
		_log("[color=orange]Can't build there: %s.[/color]" % problem)
		return
	var cost: int = Buildings.TYPES[build_type].cost
	if not sandbox and not club.try_spend(cost):
		_log("[color=orange]A %s costs $%d.[/color]" % [Buildings.TYPES[build_type].name, cost])
		return
	course.add_building(build_type, cell, build_facing, 0 if sandbox else cost)
	sfx.play("build_place")
	_update_money()


func _remove_building_at(cell: Vector2i) -> void:
	var i: int = course.building_at(cell)
	if i == -1:
		return
	var b: Dictionary = course.remove_building(i)
	sfx.play("demolish")
	club.money += roundi(b.get("paid", 0) * Buildings.REFUND_SHARE)
	_update_money()


func _push_undo() -> void:
	if busy:
		return
	warned_money = false
	undo_stack.append({"course": course.to_dict(), "money": club.money, "goals": club.goals_done.duplicate()})
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()


func _undo() -> void:
	if busy or undo_stack.is_empty():
		return
	var keep: int = course.current
	var snap: Dictionary = undo_stack.pop_back()
	club.goals_done = snap.get("goals", club.goals_done)
	suppress_goals = true
	course.from_dict(snap.course)
	suppress_goals = false
	club.money = snap.money # undoing an edit refunds it
	_update_money()
	course.current = mini(keep, course.hole_count() - 1)
	overlay.clear()
	_refresh_panels()


## Outline the cells the brush (or tee/cup tool) would change.
func _update_hover() -> void:
	var cell: Vector2i = view.screen_to_cell(view.get_local_mouse_position())
	if rect_start != NO_RECT and not busy:
		_show_rect_preview(cell.clamp(Vector2i.ZERO, Vector2i(CourseData.W - 1, CourseData.H - 1)))
		return
	if busy or not course.in_bounds(cell):
		overlay.set_hover([], Color.WHITE)
		if not objects.ghost.is_empty():
			objects.ghost = {}
			objects.queue_redraw()
		return
	if current_tool == TOOL_BUILD:
		var ok: bool = course.building_problem(build_type, cell, build_facing) == ""
		objects.ghost = {"type": build_type, "cell": cell, "facing": build_facing, "ok": ok}
		objects.queue_redraw()
		overlay.set_hover(Buildings.cells(build_type, cell, build_facing), Color(0.5, 1, 0.5) if ok else Color(1, 0.4, 0.4))
		return
	if not objects.ghost.is_empty():
		objects.ghost = {}
		objects.queue_redraw()
	if rect_start != NO_RECT:
		_show_rect_preview(cell)
		return
	var cells: Array = []
	var r := 0 if current_tool >= TOOL_TEE and current_tool < TOOL_RAISE else brush - 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r + r and course.in_bounds(cell + Vector2i(dx, dy)):
				cells.append(cell + Vector2i(dx, dy))
	var col: Color = T.COLORS[current_tool] if current_tool < TOOL_TEE else Color.WHITE
	if current_tool >= TOOL_RAISE:
		col = Color(0.85, 0.7, 0.45)
	overlay.set_hover(cells, col.lightened(0.4))


## Rectangle being dragged from rect_start to cell: filled outline plus its size
## in yards and what it will cost (red when the club can't afford it).
func _show_rect_preview(cell: Vector2i) -> void:
	var t: int = T.ROUGH if rect_erase else current_tool
	var cells: Array = _rect_cells(rect_start, cell)
	var w := absi(cell.x - rect_start.x) + 1
	var h := absi(cell.y - rect_start.y) + 1
	var label := "%s  %d x %d yd" % [T.NAMES[t], w * 10, h * 10]
	var label_col := Color.WHITE
	if not sandbox:
		var cost: int = club.paint_cost(course, cells, t)
		label += "  $%d" % cost
		if cost > club.money:
			label_col = Color(1, 0.45, 0.4)
	overlay.set_area_hover(cells, T.COLORS[t].lightened(0.4), label, Vector2(cell) + Vector2(1, 1), label_col)


func _apply_at_mouse() -> void:
	if busy:
		return
	var cell: Vector2i = view.screen_to_cell(view.get_local_mouse_position())
	if not course.in_bounds(cell):
		return
	var brushing := current_tool < TOOL_TEE or current_tool >= TOOL_RAISE
	if current_tool < TOOL_TEE and last_stroke_cell.x > -9999:
		if last_stroke_cell != cell:
			_paint_stroke(last_stroke_cell, cell)
		last_stroke_cell = cell
		return
	if brushing and last_stroke_cell.x > -9999 and last_stroke_cell != cell:
		# A fast drag skips cells between mouse events: fill in the line between.
		var from := Vector2(last_stroke_cell)
		var to := Vector2(cell)
		var n := ceili(from.distance_to(to))
		for i in range(1, n):
			var c := Vector2i(from.lerp(to, float(i) / n).round())
			if c != last_stroke_cell and c != cell:
				_apply_cell(c)
				if not painting:
					return
	elif brushing and last_stroke_cell == cell and current_tool < TOOL_RAISE:
		return # same cell again: nothing new to paint
	last_stroke_cell = cell
	_apply_cell(cell)


## Freehand painting: everything the brush covers from one mouse position to the
## next (fast drags skip cells), painted and paid for in one go so the course
## and panels refresh once per mouse move rather than once per cell.
func _paint_stroke(from_cell: Vector2i, to_cell: Vector2i) -> void:
	var from := Vector2(from_cell)
	var to := Vector2(to_cell)
	var n := ceili(from.distance_to(to))
	var covered := {}
	for i in range(1, n + 1):
		var c := Vector2i(from.lerp(to, float(i) / n).round())
		for b in course.cells_in_brush(c, brush - 1):
			covered[b] = true
	_paint_cells_paid(covered.keys(), T.ROUGH if erasing else current_tool)


func _apply_cell(cell: Vector2i) -> void:
	if current_tool == TOOL_BUILD:
		painting = false
		if erasing:
			_remove_building_at(cell)
		else:
			_place_building(cell)
	elif current_tool >= TOOL_RAISE:
		_shape_ground(cell)
	elif erasing:
		_paint_paid(cell, T.ROUGH)
	elif current_tool < TOOL_TEE:
		_paint_paid(cell, current_tool)
	elif course.building_at(cell) != -1:
		_log("[color=orange]Tees and cups can't go under a building.[/color]")
		painting = false
	elif current_tool == TOOL_TEE:
		course.tee = cell
		painting = false
	else:
		course.cup = cell
		painting = false
	overlay.clear()


# --- Actions -----------------------------------------------------------------

func _on_sample(which: int = 0) -> void:
	if busy:
		return
	_push_undo()
	suppress_goals = true
	if which == 1:
		course.build_sample_nine()
	else:
		course.build_sample_course()
	Goals.mark_met_without_reward(club, course)
	suppress_goals = false
	overlay.clear()
	_focus_hole(0)


func _on_clear() -> void:
	if busy:
		return
	_push_undo()
	course.clear()
	overlay.clear()


func slot_path(n: int) -> String:
	return SLOT_PATH % n


func _slot_file(n: int) -> String:
	var p := slot_path(n)
	if not FileAccess.file_exists(p) and n == 1 and FileAccess.file_exists(LEGACY_SAVE_PATH):
		return LEGACY_SAVE_PATH
	return p


func slot_exists(n: int) -> bool:
	return FileAccess.file_exists(_slot_file(n))


## {name, holes, day, money_text, saved} for a save slot, or {} when it's empty.
func slot_info(n: int) -> Dictionary:
	if not slot_exists(n):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_slot_file(n)))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"name": "(unreadable save)"}
	var meta: Dictionary = parsed.get("meta", {})
	var c: Dictionary = parsed.get("course", parsed)
	var cl: Dictionary = parsed.get("club", {})
	return {
		"name": meta.get("name", "Course"),
		"holes": int(meta.get("holes", (c.get("holes", []) as Array).size())),
		"day": int(cl.get("day", 1)),
		"money_text": DayReport.money_text(int(cl.get("money", Club.START_MONEY))),
		"saved": meta.get("saved", "before slots"),
	}


func save_slot(n: int) -> String:
	var err := _save_game(slot_path(n))
	if err == "":
		current_slot = n
		settings.last_slot = n
		settings.save_file()
		_log("Saved to slot %d." % n)
	return err


func load_slot(n: int) -> String:
	if play.active:
		play.quit()
	_drop_day()
	suppress_goals = true
	var err := _load_game(_slot_file(n))
	if err == "" and club.goals_backfill:
		Goals.mark_met_without_reward(club, course, false)
		club.goals_backfill = false
	suppress_goals = false
	if err == "":
		# A loaded game has its own money and day, so earlier edits can't be undone.
		undo_stack.clear()
		overlay.clear()
		current_slot = n
		settings.last_slot = n
		settings.save_file()
		_log("Loaded slot %d (%d holes)." % [n, course.hole_count()])
		view.queue_redraw()
		_focus_hole(0)
		if career != null and not career.in_site():
			career_ui.open_map()
	return err


## Ctrl+S: save to the slot in use, or pick one.
func _quick_save() -> void:
	if current_slot > 0:
		var err := save_slot(current_slot)
		if err != "":
			_log("[color=orange]Could not save: %s[/color]" % err)
	else:
		menus.open_slots("save")


## Saves course and club together: {"meta": ..., "course": ..., "club": ...}.
func _save_game(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	var meta := {
		"name": "%d-hole course" % course.hole_count(),
		"holes": course.hole_count(),
		"saved": Time.get_datetime_string_from_system(false, true),
	}
	# A day in progress is saved as finished (its takings included).
	club.money += day_profit_pending
	var data := {"meta": meta, "course": course.to_dict(), "club": club.to_dict()}
	club.money -= day_profit_pending
	if career != null:
		meta.name = "Career: %s" % (career.site().name if career.in_site() else "map")
		data.career = career.to_dict()
	f.store_string(JSON.stringify(data, "\t"))
	return ""


## Loads a save made by _save_game, or an older course-only save.
func _load_game(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "no saved course yet"
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "save file is not valid JSON"
	if not parsed.has("course"):
		return course.from_dict(parsed)
	if parsed.has("club") and (int(parsed.club.get("version", 0)) < 1 or int(parsed.club.get("version", 0)) > Club.SAVE_VERSION):
		return "unknown club save version"
	var err: String = course.from_dict(parsed.course)
	if err == "" and parsed.has("club"):
		err = club.from_dict(parsed.club)
		_sync_club_ui()
	career = null
	if err == "" and parsed.get("career") is Dictionary:
		career = Career.new()
		err = career.from_dict(parsed.career)
		if err != "":
			career = null
		else:
			career.refresh(club)
	_set_career_ui()
	_update_money()
	return err


## Pays for any goals just reached, logs them, and returns them.
func _check_goals(last_report: Dictionary) -> Array:
	if career != null:
		# Career sites have their own goals (career.gd); checked as you build too.
		if career.in_site():
			career_ui.handle_notes(career.check_goals(club, course))
		return []
	if sandbox:
		# Free building doesn't earn course goals: mark them as met without paying.
		Goals.mark_met_without_reward(club, course)
		return []
	var done: Array = Goals.update(club, course, last_report)
	for g in done:
		_log("[color=gold]Goal reached: %s. Reward $%s.[/color]" % [g.text, DayReport._money(g.reward)])
	if not done.is_empty():
		_update_money()
	return done


func _show_goals() -> void:
	if career != null:
		if career.in_site():
			career_ui._select(int(career.run.index))
			career_ui.show_message("Goals: " + career.site().name, career_ui._detail.text)
		else:
			career_ui.open_map()
		return
	if goals_dialog == null:
		goals_dialog = AcceptDialog.new()
		goals_dialog.title = "Goals"
		goals_dialog.ok_button_text = "Close"
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.custom_minimum_size = Vector2(460, 330)
		t.name = "Text"
		goals_dialog.add_child(t)
		day_report.get_parent().add_child(goals_dialog)
	var s := "Reach goals for cash rewards. The next ones to aim for are in white.\n\n"
	var next: Array = Goals.next_goals(club, 3)
	for g in Goals.GOALS:
		if club.goals_done.has(g.id):
			s += "[color=gray][s]%s[/s]  done[/color]\n" % g.text
		elif next.has(g):
			s += "[b]%s[/b]  [color=gold]$%s[/color]\n" % [g.text, DayReport._money(g.reward)]
		else:
			s += "[color=gray]%s  $%s[/color]\n" % [g.text, DayReport._money(g.reward)]
	(goals_dialog.get_node("Text") as RichTextLabel).text = s
	goals_dialog.popup_centered()


func _check_hole(i: int) -> bool:
	var problem: String = course.hole_problem(i)
	if problem != "":
		_log("[color=orange]Hole %d %s.[/color]" % [i + 1, problem])
		return false
	return true


func _on_play_yourself() -> void:
	if busy:
		return
	var any := false
	for i in course.hole_count():
		if course.hole_ready(i) and course.hole_problem(i) == "":
			any = true
	if not any:
		_log("[color=orange]Finish a hole (tee and cup) before playing it.[/color]")
		return
	if career != null:
		play.start(career.pro_stats())
		tutorial.check("played")
		return
	play.choose_pro()
	tutorial.check("played")


func _on_play_hole() -> void:
	if busy or not _check_hole(course.current):
		return
	busy = true
	await _play_animated(course.current)
	busy = false
	tutorial.check("played")


func _on_play_round() -> void:
	if busy:
		return
	var playable: Array = []
	for i in course.hole_count():
		if _check_hole(i):
			playable.append(i)
	if playable.is_empty():
		return
	busy = true
	_log("\n[b]A golfer starts a round[/b] (skill %d%%)" % roundi(skill * 100.0))
	for i in playable:
		course.current = i
		_refresh_panels()
		overlay.clear()
		await _focus_hole(i)
		await _play_animated(i)
		await get_tree().create_timer(1.2).timeout
	var total := 0
	var par := 0
	for i in playable:
		total += last_scores[i]
		par += course.par_of(i)
	_log("[b]Round over: %d on a par %d (%+d)[/b]" % [total, par, total - par])
	busy = false


## One golfer plays hole i with animation, then shares a thought.
func _play_animated(i: int) -> void:
	overlay.clear()
	overlay.character = "golfer_a"
	var sim = GolferSim.new()
	sim.skill = skill
	course.current = i
	var result: Dictionary = sim.play(course, rng)
	_log("\n[b]Hole %d[/b] (%d yds, par %d)" % [i + 1, course.hole_yards_of(i), result.par])
	var n := 0
	for shot in result.shots:
		n += 1
		await _animate_shot(shot)
		_log(_describe(n, shot))
	last_scores[i] = result.strokes
	_log("[b]Score: %d (%s)[/b]" % [result.strokes, Thoughts.scorecard_word(result)])
	var thought: String = Thoughts.hole_thought(result, rng)
	overlay.think(thought)
	_log("[i]\"%s\"[/i]" % thought)
	_refresh_panels()
	# React: cheer a birdie or better, sulk at a double bogey or worse.
	var diff: int = result.strokes - result.par
	var reaction := ""
	if result.holed and diff <= -1:
		reaction = "celebrate"
	elif not result.holed or diff >= 2:
		reaction = "frustrated"
	if reaction != "":
		for f in overlay.strip_length(reaction):
			overlay.set_golfer_anim(reaction, f, true)
			await get_tree().create_timer(0.12).timeout
		await get_tree().create_timer(0.4).timeout
		overlay.set_golfer_anim("idle", 0)


func _describe(n: int, shot: Dictionary) -> String:
	if shot.kind == "putt":
		return "%d. Putt from %d ft: %s" % [n, shot.feet, shot.outcome]
	var col := "white"
	if shot.penalty > 0:
		col = "salmon"
	var how := " (mishit)" if shot.get("mishit", false) else ""
	return "[color=%s]%d. %s from %s, %d yds%s: %s[/color]" % [col, n, shot.club, shot.lie, shot.yards, how, shot.outcome]


func _animate_shot(shot: Dictionary) -> void:
	var from: Vector2 = shot.from
	var land: Vector2 = shot.land
	var rest: Vector2 = shot.rest
	overlay.set_golfer(from, land - from)
	overlay.set_ball(from, 0.0)
	await get_tree().create_timer(0.15).timeout

	var putt: bool = shot.kind == "putt"
	var anim := "putt" if putt else "swing"
	var frames: int = overlay.strip_length(anim)
	var impact := 3 if putt else 4 # frame where the club meets the ball
	if not putt:
		# The sound's strike lands about 0.27 s in; the club meets the ball after 5 frames.
		var whoosh := "swing_driver" if shot.club in ["Driver", "3 Wood"] else "swing_iron"
		get_tree().create_timer(maxf(0.0, (impact + 1) * 0.08 - 0.27)).timeout.connect(sfx.play.bind(whoosh))
	await _play_frames(anim, 0, impact, 0.08)
	if putt:
		sfx.play("putt_tap")
	_play_frames(anim, impact + 1, frames - 1, 0.08) # follow-through runs while the ball flies

	var tw := create_tween()
	var carry := from.distance_to(land)
	if putt and shot.has("path"):
		# A rolled putt: follow its real path (one point per physics step) at real speed.
		var path: PackedVector2Array = shot.path
		var dt: float = shot.get("path_dt", 1.0 / 60.0)
		var dur := dt * maxi(1, path.size() - 1)
		tw.tween_method(_set_ball_on_path.bind(path, dt), 0.0, dur, dur)
		await tw.finished
		overlay.add_trail(from, shot.rest, shot.rest, shot.penalty > 0)
		if shot.holed:
			sfx.play("ball_in_cup")
		if shot.penalty > 0:
			sfx.play("ball_splash")
			overlay.show_splash(path[path.size() - 1])
			overlay.show_ball = false
			await get_tree().create_timer(0.6).timeout
			overlay.set_ball(rest, 0.0)
	elif putt:
		tw.tween_method(func(t: float) -> void: overlay.set_ball(from.lerp(rest, ease(t, 0.4)), 0.0),
			0.0, 1.0, 0.4 + from.distance_to(rest) * 1.5)
		await tw.finished
		overlay.add_trail(from, rest, rest, false)
		if shot.holed:
			sfx.play("ball_in_cup")
	else:
		var peak := clampf(carry * shot.get("loft", 0.3), 0.3, 5.0)
		tw.tween_method(func(t: float) -> void: overlay.set_ball(from.lerp(land, t), sin(PI * t) * peak),
			0.0, 1.0, 0.35 + carry * 0.035)
		tw.tween_callback(_on_ball_landed.bind(shot))
		if shot.penalty == 0 and rest != land:
			tw.tween_method(func(t: float) -> void: overlay.set_ball(land.lerp(rest, ease(t, 0.4)), 0.0),
				0.0, 1.0, 0.2 + land.distance_to(rest) * 0.15)
		await tw.finished
		if shot.holed:
			sfx.play("ball_in_cup")
		overlay.add_trail(from, land, rest, shot.penalty > 0)
		if shot.penalty > 0:
			if shot.outcome.begins_with("Water"):
				overlay.show_splash(land)
			overlay.show_ball = false
			await get_tree().create_timer(0.6).timeout
			overlay.set_ball(rest, 0.0)
	await get_tree().create_timer(0.2).timeout
	await _walk(from, rest)


func _on_ball_landed(shot: Dictionary) -> void:
	if shot.outcome.begins_with("Water"):
		sfx.play("ball_splash")
	elif course.play_at(shot.land) == T.SAND:
		sfx.play("bunker_thud")


func _set_ball_on_path(t: float, path: PackedVector2Array, dt: float) -> void:
	overlay.set_ball(path[clampi(int(t / dt), 0, path.size() - 1)], 0.0)


## Plays frames first..last of a golfer animation strip.
func _play_frames(anim: String, first: int, last: int, frame_time: float) -> void:
	for f in range(first, last + 1):
		overlay.set_golfer_anim(anim, f)
		await get_tree().create_timer(frame_time).timeout


## The golfer walks from a to b at a brisk (sped up) pace.
func _walk(a: Vector2, b: Vector2) -> void:
	var dist := a.distance_to(b)
	if dist < 0.3:
		overlay.set_golfer(b, b - a)
		overlay.set_golfer_anim("idle", 0)
		return
	var speed := clampf(dist * 0.8, 4.0, 14.0) # tiles per second
	var steps: int = overlay.strip_length("walk")
	var t := 0.0
	var dur := dist / speed
	var frame := 0
	while t < dur:
		overlay.set_golfer(a.lerp(b, t / dur), b - a)
		overlay.set_golfer_anim("walk", frame % steps)
		frame += 1
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	overlay.set_golfer(b, b - a)
	overlay.set_golfer_anim("idle", 0)


func _on_sim_many() -> void:
	if busy:
		return
	var played := 0
	_log("\n[b]%d golfers at skill %d%%[/b]" % [SIM_COUNT, roundi(skill * 100.0)])
	var keep: int = course.current
	for i in course.hole_count():
		if not _check_hole(i):
			continue
		course.current = i
		var total := 0
		var tally := {}
		var results: Array = []
		for g in SIM_COUNT:
			var sim = GolferSim.new()
			sim.skill = skill
			var r: Dictionary = sim.play(course, rng)
			results.append(r)
			total += r.strokes
			var key: String = Thoughts.scorecard_word(r)
			tally[key] = tally.get(key, 0) + 1
		averages[i] = float(total) / SIM_COUNT
		played += 1
		var parts: Array = []
		for k in tally:
			parts.append("%s %d" % [k, tally[k]])
		_log("[b]Hole %d[/b]: average %.2f on a par %d. %s" % [i + 1, averages[i], course.par_of(i), ", ".join(parts)])
		var report: Dictionary = Thoughts.hole_report(results, rng)
		_log("  " + Thoughts.trouble_line(report.share))
		var quotes: Array = []
		for q in report.top_comments:
			quotes.append("\"%s\"" % q)
		_log("  [i]Heard most: %s[/i]" % ", ".join(quotes))
	course.current = keep
	_refresh_panels()


# --- Career mode ---------------------------------------------------------------

## Before a public day in career mode: hosts today's tournament instead (returns
## false), and announces a celebrity visit.
func _career_day_ok() -> bool:
	if career == null or not career.in_site():
		return true
	if career.run.status != "playing":
		return true
	if career.due_event(club) == "tournament":
		var ready: bool = career.tournament_ready(club, course)
		career_ui.tournament_prompt() # hosts it, or puts it back a week
		return not ready
	if career.celebrity_today(club):
		var ev: Dictionary = career.site().event
		_log("[color=violet][b]%s[/b], %s, is playing today![/color]" % [ev.who, ev.blurb])
	return true


## The title screen's New career: make the career and show the site map.
func begin_career(pro_id: String, pro_name: String) -> void:
	career = Career.new()
	career.new_career(pro_id, pro_name)
	current_slot = 0
	career_ui.open_map()
	_autosave_career()


func has_career_autosave() -> bool:
	return FileAccess.file_exists(CAREER_AUTOSAVE)


## The title screen's Continue career.
func continue_career() -> String:
	if play.active:
		play.quit()
	_drop_day()
	suppress_goals = true
	var err := _load_game(CAREER_AUTOSAVE)
	suppress_goals = false
	if err == "" and career == null:
		err = "the autosave has no career"
	if err != "":
		return err
	undo_stack.clear()
	overlay.clear()
	current_slot = 0
	if career.in_site():
		_enter_site_view()
		_log("Welcome back to [b]%s[/b]." % career.site().name)
	else:
		career_ui.open_map()
	return ""


## Starts (or restarts, or resumes) career site i.
func start_career_site(i: int) -> void:
	if play.active:
		play.quit()
	if career.in_site() and int(career.run.index) == i and career.run.status == "playing":
		_enter_site_view() # resume
		return
	_drop_day()
	suppress_goals = true
	club = Club.new()
	career.start_site(i, course, club)
	suppress_goals = false
	_sync_club_ui()
	undo_stack.clear()
	overlay.clear()
	log_label.clear()
	var s: Dictionary = career.site()
	_log("[b]%s[/b]: %s" % [s.name, s.blurb])
	_log("You have [b]%d days[/b]. Goals are on the left; the course has room for %d holes." % [int(s.days), int(s.holes)])
	_log("Press [b]P[/b] to play holes yourself: your pro earns experience on every one.")
	_enter_site_view()
	_autosave_career()


func _enter_site_view() -> void:
	career_ui.close()
	menus.at_title = false
	menus.close()
	ui_layer.visible = true
	_set_career_ui()
	_update_money()
	_refresh_panels()
	view.queue_redraw()
	_focus_hole(course.current, false)


## Shows or hides the free-play controls and the career panel.
func _set_career_ui() -> void:
	var in_career: bool = career != null
	for c in freeplay_controls:
		c.visible = not in_career
	if in_career and sandbox:
		sandbox = false
		sandbox_box.set_pressed_no_signal(false)
	if career_ui != null:
		career_ui.refresh_panel()


## The career changed (pro, goals, a site ended): refresh the panel and autosave.
func career_changed() -> void:
	career_ui.refresh_panel()
	_update_money()
	_autosave_career()


func _autosave_career() -> void:
	if career == null:
		return
	var err := _save_game(CAREER_AUTOSAVE)
	if err != "":
		_log("[color=orange]Career autosave failed: %s[/color]" % err)


## After any career day (public, closed or a tournament): events, goals, deadline.
func after_career_day(report: Dictionary) -> void:
	if career == null or not career.in_site():
		return
	var notes: Array = career.end_of_day(club, course, report)
	_update_money()
	career_ui.handle_notes(notes)
	_autosave_career()


## A hole you played yourself: experience for your career pro.
func _on_pro_hole(_hole: int, strokes: int, par: int, holed: bool) -> void:
	if career == null:
		return
	var xp: int = Career.hole_xp(strokes, par, holed)
	if xp <= 0:
		return
	var levels: int = career.add_xp(xp)
	_log("[color=lightblue]+%d XP for %s.[/color]" % [xp, career.pro.name])
	if levels > 0:
		sfx.play("crowd_cheer")
		_log("[color=gold][b]%s reached level %d! Spend the skill point on the Pro screen.[/b][/color]" % [
			career.pro.name, int(career.pro.level)])
	career_changed()


# --- The clock -------------------------------------------------------------------
## Crowd replay speed for x1, x2, x3 (timeline seconds per real second). x1 is the
## natural pace (golfers walk and swing at the speed the day was planned at), and
## Jameson found the old x1 (4.0) far too fast. A day is about 250 timeline
## seconds, so roughly 4 minutes at x1, 80 s at x2 and 30 s at x3. GUESS
const CLOCK_SPEEDS := [0.0, 1.0, 3.0, 8.0]
## While you play a hole yourself the course keeps going at this speed.
const PLAY_SPEED := 1.0
## Timeline seconds a closed day (no playable holes) lasts, and the least an open
## day lasts (a quiet day on a small course would otherwise flash by). GUESS
const CLOSED_DAY := 120.0
const MIN_DAY := 150.0


## 0 pauses, 1-3 runs the clock at that speed.
func set_clock(speed: int) -> void:
	clock = clampi(speed, 0, 3)
	if clock > 0:
		clock_resume = clock
	for i in clock_buttons.size():
		clock_buttons[i].set_pressed_no_signal(i == clock)
	_update_clock_label()


func toggle_clock() -> void:
	set_clock(0 if clock > 0 else clock_resume)


## Whether time stands still right now (paused, a menu or a big moment on screen).
func _clock_held() -> bool:
	if menus != null and menus.is_open():
		return true
	if career_ui != null and (career_ui.is_open() or career_ui.holds_clock()):
		return true
	if career != null and career.in_site() and career.run.status != "playing":
		return true
	return false


func _clock_speed() -> float:
	if _clock_held():
		return 0.0
	if play.active:
		# Your round: the day's golfers keep playing around you, at walking pace.
		return PLAY_SPEED
	return CLOCK_SPEEDS[clock]


func _tick_clock(delta: float) -> void:
	if crowd == null:
		return
	var sp := _clock_speed()
	crowd.speed = sp
	if event_running or sp <= 0.0:
		return
	if day_live.is_empty():
		# Between days: start the next one. Playing yourself starts one too, so
		# there are golfers about, but never a tournament day (that needs you).
		if clock > 0 or (play.active and (career == null or career.due_event(club) == "")):
			_start_day()
		return
	closed_time += delta * sp
	if day_live.closed and closed_time >= CLOSED_DAY:
		_end_day()
	elif day_live.get("crowd_done", false) and closed_time >= MIN_DAY:
		_end_day()


## Opens the club for the next day: works the day out and sends the golfers out.
func _start_day() -> void:
	if not _career_day_ok():
		set_clock(0) # a tournament is on: it takes over the day
		return
	var report: Dictionary = club.simulate_day(course, rng, true)
	# The day's takings land when it ends.
	day_profit_pending = report.profit
	club.money -= day_profit_pending
	day_live = report
	closed_time = 0.0
	_update_money()
	view.queue_redraw() # condition changed: show wear
	if report.closed:
		_log("[color=orange]Day %d: closed. %s[/color]" % [report.day, report.reason])
		return
	_log("\n[b]Day %d[/b]: %d golfers are out on the course." % [report.day, report.visitors])
	crowd.start(report, course)


## The crowd finished the day (or a closed day ran out): bank it and check goals.
func _on_day_replay_done() -> void:
	if event_running:
		return
	if day_live.is_empty():
		return
	# The last golfers are in; the day ends once its minimum length has passed.
	day_live.crowd_done = true
	if closed_time >= MIN_DAY:
		_end_day()


func _end_day() -> void:
	var report := day_live
	day_live = {}
	club.money += day_profit_pending
	day_profit_pending = 0
	last_report = report
	# Undo can't reach back past a day: its money and reputation are spent.
	undo_stack.clear()
	_update_money()
	_refresh_panels()
	report.goals = _check_goals(report)
	if not report.closed:
		if report.profit > 0:
			sfx.play("cash_register")
		_log("Day %d over: %d golfers, profit %s$%d, reputation %.1f stars." % [
			report.day, report.visitors, "" if report.profit >= 0 else "-", absi(report.profit), report.reputation])
	after_career_day(report)
	_update_clock_label()


## Stops the day on screen without banking it (new game, load, new site).
func _drop_day() -> void:
	if not day_live.is_empty():
		club.money += day_profit_pending
	day_live = {}
	day_profit_pending = 0
	event_running = false
	crowd.stop()
	set_clock(0)


func _update_clock_label() -> void:
	if clock_label == null:
		return
	var t := "Paused. Press x1 (or Tab) to let time run." if clock == 0 else "Day %d is running." % club.day
	if career != null and career.in_site() and career.run.status == "playing":
		var ev: Dictionary = career.site().event
		if ev.kind == "tournament" and not bool(career.run.event_done):
			t += " %s on day %d." % [ev.name, int(career.run.event_day)]
	clock_label.text = t
