## Main scene: builds the UI, handles painting and camera, and plays holes.
extends Node2D

const T = preload("res://scripts/terrain.gd")
const CourseScript = preload("res://scripts/course.gd")
const OverlayScript = preload("res://scripts/overlay.gd")
const GolferSim = preload("res://scripts/golfer_sim.gd")

const TOOL_TEE := 6
const TOOL_CUP := 7
const PAN_SPEED := 700.0

var course: Node2D
var overlay: Node2D
var camera: Camera2D
var rng := RandomNumberGenerator.new()

var current_tool: int = T.FAIRWAY
var brush := 1
var painting := false
var erasing := false
var panning := false
var busy := false
var skill := 0.5

var tool_buttons: Array = []
var status_label: Label
var log_label: RichTextLabel
var skill_label: Label


func _ready() -> void:
	rng.randomize()
	RenderingServer.set_default_clear_color(Color("1b2a1d"))
	course = CourseScript.new()
	add_child(course)
	overlay = OverlayScript.new()
	overlay.course = course
	add_child(overlay)
	camera = Camera2D.new()
	camera.zoom = Vector2(0.88, 0.88)
	camera.position = course.map_center_screen() + Vector2(150, -20)
	add_child(camera)
	camera.make_current()
	course.build_sample_hole()
	_build_ui()
	_update_status()
	_log("[b]Welcome![/b] Paint terrain, place a tee and a cup, then press [b]Play hole[/b].")


# --- UI ----------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var top := PanelContainer.new()
	top.position = Vector2(0, 0)
	top.custom_minimum_size = Vector2(1400, 0)
	layer.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	top.add_child(bar)

	var group := ButtonGroup.new()
	var names: Array = T.NAMES.duplicate()
	names.append("Tee")
	names.append("Cup")
	for i in names.size():
		var b := Button.new()
		b.text = "%d %s" % [i + 1, names[i]]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = (i == current_tool)
		if i < T.COLORS.size():
			b.icon = _swatch(T.COLORS[i])
		b.pressed.connect(_select_tool.bind(i))
		bar.add_child(b)
		tool_buttons.append(b)

	bar.add_child(VSeparator.new())
	var brush_opt := OptionButton.new()
	brush_opt.focus_mode = Control.FOCUS_NONE
	for s in [1, 2, 3]:
		brush_opt.add_item("Brush %d" % s)
	brush_opt.item_selected.connect(func(idx: int) -> void: brush = idx + 1)
	bar.add_child(brush_opt)
	_add_button(bar, "Sample hole", _on_sample)
	_add_button(bar, "Clear", _on_clear)
	bar.add_child(VSeparator.new())
	_add_button(bar, "Play hole", _on_play)
	_add_button(bar, "Sim 50 golfers", _on_sim_many)

	var side_bg := PanelContainer.new()
	side_bg.position = Vector2(1140, 44)
	side_bg.custom_minimum_size = Vector2(256, 750)
	layer.add_child(side_bg)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 6)
	side_bg.add_child(side)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(240, 0)
	side.add_child(status_label)

	skill_label = Label.new()
	side.add_child(skill_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = skill
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(v: float) -> void:
		skill = v
		_update_skill_label())
	side.add_child(slider)
	_update_skill_label()

	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(240, 480)
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(log_label)

	var help := Label.new()
	help.text = "Left drag: paint / place\nRight drag: erase to rough\nMiddle drag or WASD: pan\nWheel: zoom   Space: play"
	help.add_theme_font_size_override("font_size", 12)
	help.modulate = Color(1, 1, 1, 0.7)
	side.add_child(help)


func _swatch(c: Color) -> Texture2D:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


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
	tool_buttons[i].button_pressed = true


func _update_status() -> void:
	if not course.has_hole():
		status_label.text = "Place a tee (7) and a cup (8) to make a hole."
		return
	var text := "Hole: %d yards, par %d" % [course.hole_yards(), course.par()]
	if course.get_cell(course.cup) != T.GREEN:
		text += "\nThe cup must sit on a green."
	status_label.text = text


func _log(text: String) -> void:
	log_label.append_text(text + "\n")


# --- Input -------------------------------------------------------------------

func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1
	if move != Vector2.ZERO:
		camera.position += move.normalized() * PAN_SPEED * delta / camera.zoom.x


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_8:
			_select_tool(k - KEY_1)
		elif k == KEY_SPACE:
			_on_play()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					camera.zoom = (camera.zoom * 1.1).clamp(Vector2(0.4, 0.4), Vector2(3, 3))
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					camera.zoom = (camera.zoom / 1.1).clamp(Vector2(0.4, 0.4), Vector2(3, 3))
			MOUSE_BUTTON_MIDDLE:
				panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				painting = mb.pressed
				erasing = false
				if mb.pressed:
					_apply_at_mouse()
			MOUSE_BUTTON_RIGHT:
				painting = mb.pressed
				erasing = true
				if mb.pressed:
					_apply_at_mouse()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if panning:
			camera.position -= mm.relative / camera.zoom.x
		elif painting:
			_apply_at_mouse()


func _apply_at_mouse() -> void:
	if busy:
		return
	var cell: Vector2i = course.screen_to_cell(course.get_local_mouse_position())
	if not course.in_bounds(cell):
		return
	if erasing:
		course.paint(cell, T.ROUGH, brush - 1)
	elif current_tool < TOOL_TEE:
		course.paint(cell, current_tool, brush - 1)
	elif current_tool == TOOL_TEE:
		course.tee = cell
		course.queue_redraw()
		painting = false
	else:
		course.cup = cell
		course.queue_redraw()
		painting = false
	overlay.clear()
	_update_status()


# --- Actions -----------------------------------------------------------------

func _on_sample() -> void:
	if busy:
		return
	course.build_sample_hole()
	overlay.clear()
	_update_status()


func _on_clear() -> void:
	if busy:
		return
	course.clear()
	overlay.clear()
	_update_status()


func _hole_ready() -> bool:
	if not course.has_hole():
		_log("[color=orange]Place a tee and a cup first.[/color]")
		return false
	if course.get_cell(course.cup) != T.GREEN:
		_log("[color=orange]The cup must sit on a green.[/color]")
		return false
	return true


func _on_play() -> void:
	if busy or not _hole_ready():
		return
	busy = true
	overlay.clear()
	var sim = GolferSim.new()
	sim.skill = skill
	var result: Dictionary = sim.play(course, rng)
	_log("\n[b]New golfer tees off[/b] (%d yds, par %d)" % [course.hole_yards(), result.par])
	var n := 0
	for shot in result.shots:
		n += 1
		await _animate_shot(shot)
		_log(_describe(n, shot))
	var score_text: String = GolferSim.score_name(result.strokes, result.par)
	if not result.holed:
		score_text = "Picked up"
	_log("[b]Score: %d (%s)[/b]" % [result.strokes, score_text])
	busy = false


func _describe(n: int, shot: Dictionary) -> String:
	if shot.kind == "putt":
		return "%d. Putt from %d ft: %s" % [n, shot.feet, shot.outcome]
	var col := "white"
	if shot.penalty > 0:
		col = "salmon"
	return "[color=%s]%d. %s from %s, %d yds: %s[/color]" % [col, n, shot.club, shot.lie, shot.yards, shot.outcome]


func _animate_shot(shot: Dictionary) -> void:
	var from: Vector2 = shot.from
	var land: Vector2 = shot.land
	var rest: Vector2 = shot.rest
	overlay.set_golfer(from)
	overlay.set_ball(from, 0.0)
	await get_tree().create_timer(0.25).timeout

	var tw := create_tween()
	var carry := from.distance_to(land)
	if shot.kind == "putt":
		tw.tween_method(func(t: float) -> void: overlay.set_ball(from.lerp(rest, ease(t, 0.4)), 0.0),
			0.0, 1.0, 0.4 + from.distance_to(rest) * 1.5)
		await tw.finished
		overlay.add_trail(from, rest, rest, false)
	else:
		var peak := clampf(carry * 0.3, 0.3, 5.0)
		tw.tween_method(func(t: float) -> void: overlay.set_ball(from.lerp(land, t), sin(PI * t) * peak),
			0.0, 1.0, 0.35 + carry * 0.035)
		if shot.penalty == 0 and rest != land:
			tw.tween_method(func(t: float) -> void: overlay.set_ball(land.lerp(rest, ease(t, 0.4)), 0.0),
				0.0, 1.0, 0.2 + land.distance_to(rest) * 0.15)
		await tw.finished
		overlay.add_trail(from, land, rest, shot.penalty > 0)
		if shot.penalty > 0:
			if shot.outcome.begins_with("Water"):
				overlay.show_splash(land)
			overlay.show_ball = false
			await get_tree().create_timer(0.6).timeout
			overlay.set_ball(rest, 0.0)
	await get_tree().create_timer(0.3).timeout


func _on_sim_many() -> void:
	if busy or not _hole_ready():
		return
	var count := 50
	var total := 0
	var best := 999
	var worst := 0
	var tally := {}
	var par: int = course.par()
	for i in count:
		var sim = GolferSim.new()
		sim.skill = skill
		var r: Dictionary = sim.play(course, rng)
		total += r.strokes
		best = mini(best, r.strokes)
		worst = maxi(worst, r.strokes)
		var key: String = GolferSim.score_name(r.strokes, par) if r.holed else "Picked up"
		tally[key] = tally.get(key, 0) + 1
	_log("\n[b]%d golfers at skill %d%%[/b]" % [count, roundi(skill * 100.0)])
	_log("Average %.2f on a par %d (best %d, worst %d)" % [float(total) / count, par, best, worst])
	var parts: Array = []
	for k in tally:
		parts.append("%s %d" % [k, tally[k]])
	_log(", ".join(parts))
