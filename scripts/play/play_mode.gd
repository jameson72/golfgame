## Play the course yourself as one of the pros. Pick a club, aim on the course,
## then swing with the meter: tap Space to start the power bar, tap again to set
## the power, and tap a third time as the needle crosses the sweet spot. Play each
## hole out to the cup; strokes go on the scorecard.
## Draws the aiming preview (in world space) and owns the swing HUD.
extends Node2D

const T = preload("res://scripts/sim/terrain.gd")
const PlayerGolf = preload("res://scripts/sim/player_golf.gd")
const GolferSim = preload("res://scripts/sim/golfer_sim.gd")
const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const OverlayScript = preload("res://scripts/view/overlay.gd")

enum { OFF, AIM, POWER, TIMING, BUSY, HOLE_DONE, ROUND_DONE }

## A hole was played out (career mode turns it into experience).
signal hole_scored(hole: int, strokes: int, par: int, holed: bool)
## Play ended (round over or Esc). scores: hole index -> strokes, for the holes
## played so far (career tournaments read it).
signal stopped(scores: Dictionary)

## Seconds for the power meter to go from empty to full. GUESS
const POWER_TIME := 1.0
## The putter's power bar moves this many times slower, for finer touch. GUESS
const PUTT_METER_SLOWER := 1.4
## Timing within this of the centre counts as a perfect strike.
const SWEET := 0.08
## Seconds for the timing needle to cross the gauge, for the least and most
## accurate pro (slower is easier). GUESS
const NEEDLE_TIME_MIN := 0.55
const NEEDLE_TIME_MAX := 0.95
## Width of the swing bars, and of the info box in the corner.
const METER_W := 420.0
const HUD_W := 236.0
## The swing meter's pixel-art pieces.
const METER_TRACK = preload("res://assets/ui/meter_track.png")
const FILL_GREEN = preload("res://assets/ui/meter_fill_green.png")
const FILL_GOLD = preload("res://assets/ui/meter_fill_gold.png")
const FILL_RED = preload("res://assets/ui/meter_fill_red.png")
const ZONE_RED = preload("res://assets/ui/meter_zone_red.png")
const ZONE_SWEET = preload("res://assets/ui/meter_zone_sweet.png")
const ZONE_OK = preload("res://assets/ui/meter_zone_ok.png")
const NEEDLE = preload("res://assets/ui/meter_needle.png")
## Bar heights and where they sit inside the meter.
const POWER_Y := 18.0
const POWER_H := 24.0
const TIMING_Y := 66.0
const TIMING_H := 18.0

var host # main.gd
var active := false
var state := OFF
var golf # player_golf.gd
var holes_to_play: Array = []
var hole_index := 0
var ball := Vector2.ZERO
var strokes := 0
var on_tee := true
var aim := Vector2.ZERO
var club := 0
## True once the player picks a club by hand; aiming then stops re-picking it.
var club_locked := false
var power := 0.0
## +1 while the power bar fills, -1 while it sweeps back down.
var power_dir := 1.0
## +1 while the timing needle moves right, -1 while it moves left.
var needle_dir := 1.0
var needle := -1.0
var shot_power := 0.0
var needed := 0.0
var aiming_drag := false
var following := false
var _preview: Dictionary = {}
var _read := PackedVector2Array()

var hud: PanelContainer
var info: RichTextLabel
var meter: Control
var meter_panel: PanelContainer
var hint: Label
## This hole's shots so far, shown under the meter.
var shots_label: RichTextLabel
var hole_lines: Array = []
var pro_dialog: AcceptDialog
var summary_dialog: AcceptDialog
## A short line over the ball after each shot ("212 yds, fairway").
var callout := ""
var callout_at := Vector2.ZERO
var callout_time := 0.0
const CALLOUT_SECONDS := 2.2


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = PanelContainer.new()
	# A compact swing box at the bottom right, in the hole box's place.
	hud.visible = false
	layer.add_child(hud)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	hud.add_child(box)
	var top_row := HBoxContainer.new()
	box.add_child(top_row)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.custom_minimum_size = Vector2(HUD_W - 70, 0)
	info.add_theme_font_size_override("normal_font_size", 12)
	info.add_theme_font_size_override("bold_font_size", 12)
	top_row.add_child(info)
	# Shot options live in a popup menu instead of a row of buttons.
	var opts := MenuButton.new()
	opts.text = "Shot..."
	opts.flat = false
	opts.focus_mode = Control.FOCUS_NONE
	opts.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	opts.tooltip_text = "Change club, caddie's aim, stop playing"
	var pm := opts.get_popup()
	pm.add_item("Longer club  (W)", 0)
	pm.add_item("Shorter club  (S)", 1)
	pm.add_item("Caddie's aim  (C)", 2)
	pm.add_separator()
	pm.add_item("Stop playing  (Esc)", 3)
	pm.id_pressed.connect(_on_shot_option)
	top_row.add_child(opts)
	# The swing bars get their own wooden box in the middle of the screen.
	meter_panel = PanelContainer.new()
	meter_panel.visible = false
	meter_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(meter_panel)
	meter = Control.new()
	meter.custom_minimum_size = Vector2(METER_W + 24, TIMING_Y + TIMING_H + 18)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_meter)
	meter_panel.add_child(meter)
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(HUD_W + 20, 0)
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(1, 1, 1, 0.8)
	box.add_child(hint)
	box.add_child(HSeparator.new())
	shots_label = RichTextLabel.new()
	shots_label.bbcode_enabled = true
	shots_label.scroll_following = true
	shots_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shots_label.custom_minimum_size = Vector2(HUD_W + 20, 90)
	shots_label.add_theme_font_size_override("normal_font_size", 12)
	shots_label.add_theme_font_size_override("bold_font_size", 12)
	box.add_child(shots_label)
	pro_dialog = _make_pro_dialog()
	layer.add_child(pro_dialog)
	summary_dialog = AcceptDialog.new()
	summary_dialog.title = "Your round"
	summary_dialog.ok_button_text = "Back to building"
	var t := RichTextLabel.new()
	t.name = "Text"
	t.bbcode_enabled = true
	t.custom_minimum_size = Vector2(420, 260)
	summary_dialog.add_child(t)
	summary_dialog.confirmed.connect(quit)
	summary_dialog.canceled.connect(quit)
	layer.add_child(summary_dialog)
	if host != null:
		host.view.rotated.connect(queue_redraw)


## Puts the swing box in the bottom-right corner, where the hole box sits.
func layout(vp: Vector2) -> void:
	hud.reset_size()
	hud.position = Vector2(vp.x - hud.size.x - 4, vp.y - hud.size.y - 4)
	# Swing bars: centred across the screen, just under the middle so the
	# golfer (framed in the centre) stays in view.
	meter_panel.reset_size()
	meter_panel.position = Vector2(roundf((vp.x - meter_panel.size.x) * 0.5), roundf(vp.y * 0.5 + 60.0))


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.pressed.connect(cb)
	parent.add_child(b)


func _make_pro_dialog() -> AcceptDialog:
	var d := AcceptDialog.new()
	d.title = "Pick your pro"
	d.ok_button_text = "Cancel"
	var box := VBoxContainer.new()
	d.add_child(box)
	var l := Label.new()
	l.text = "Who's taking the course on? Each pro plays differently."
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for p in PlayerGolf.PROS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.icon = CharacterSprites.load_set(p.character).idle[1]
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(190, 0)
		b.text = "%s\nPower %s\nAccuracy %s\nPutting %s\n%s" % [p.name, _bar(p.power), _bar(p.accuracy),
			_bar(p.putting), p.blurb]
		b.pressed.connect(func() -> void:
			d.hide()
			start(p))
		row.add_child(b)
	return d


static func _bar(v: float) -> String:
	var n := clampi(roundi(v * 10.0), 1, 10)
	return "%d/10" % n


func choose_pro() -> void:
	pro_dialog.popup_centered()


# --- Round flow --------------------------------------------------------------

## from_first: play every ready hole from hole 1 (a tournament round).
func start(pro: Dictionary, from_first: bool = false) -> void:
	var course = host.course
	holes_to_play.clear()
	# Start on the hole being looked at and play on to the last.
	for i in range(0 if from_first else course.current, course.hole_count()):
		if course.hole_ready(i) and course.hole_problem(i) == "":
			holes_to_play.append(i)
	if holes_to_play.is_empty():
		for i in course.hole_count():
			if course.hole_ready(i) and course.hole_problem(i) == "":
				holes_to_play.append(i)
	if holes_to_play.is_empty():
		return
	golf = PlayerGolf.new(pro)
	active = true
	host.busy = true
	host.overlay.set_hover([], Color.WHITE)
	host.last_scores.fill(null)
	host.overlay.character = pro.character
	hud.visible = true
	meter_panel.visible = true
	host.info_panel.visible = false
	host._log("\n[b]You're out with %s.[/b] Click to aim, tap Space to swing." % pro.name)
	_start_hole(0)


func _start_hole(k: int) -> void:
	var course = host.course
	hole_index = k
	course.current = holes_to_play[k]
	host._refresh_panels()
	host.overlay.clear()
	ball = course.cell_center(course.tee)
	strokes = 0
	on_tee = true
	hole_lines.clear()
	_show_lines()
	var cup: Vector2 = course.cell_center(course.cup)
	host.overlay.set_ball(ball, 0.0)
	host.overlay.set_golfer(ball, cup - ball)
	host.overlay.set_golfer_anim("idle", 0)
	host._log("\n[b]Hole %d[/b] (%d yds, par %d)" % [course.current + 1, course.hole_yards_of(course.current),
		course.par()])
	_new_stroke()


func _new_stroke() -> void:
	club_locked = false
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	if not on_tee and course.play_at(ball) == T.GREEN:
		club = PlayerGolf.PUTTER
		aim = golf.caddie_putt_aim(course, ball, cup)
	else:
		aim = _caddie_target()
		club = golf.suggest_club(course, ball, aim, on_tee)
		if club == PlayerGolf.PUTTER:
			aim = cup
	state = AIM
	host.overlay.set_golfer(ball, aim - ball)
	host.overlay.set_golfer_anim("idle", 0)
	_update_preview()
	reframe(true)


## Where the simulated golfers would aim from here, for this pro's longest club.
func _caddie_target() -> Vector2:
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	var longest := PlayerGolf.DRIVER if on_tee else 1
	var sim = GolferSim.new()
	sim.skill = golf.pro.accuracy
	return sim.choose_target(course, ball, cup, golf.max_carry(course, ball, longest, on_tee),
		golf.spread_deg(course, ball, longest, on_tee) * 1.5)


func _caddie_aim() -> void:
	if state != AIM:
		return
	club_locked = false
	var cup: Vector2 = host.course.cell_center(host.course.cup)
	if not on_tee and host.course.play_at(ball) == T.GREEN:
		club = PlayerGolf.PUTTER
		aim = golf.caddie_putt_aim(host.course, ball, cup)
	else:
		aim = _caddie_target()
		club = golf.suggest_club(host.course, ball, aim, on_tee)
		if club == PlayerGolf.PUTTER:
			aim = golf.caddie_putt_aim(host.course, ball, cup)
	_update_preview()


## Fit the ball and where it's going on screen.
func reframe(smooth: bool = true) -> void:
	if not active:
		return
	var other := aim
	if club != PlayerGolf.PUTTER and not _preview.is_empty():
		other = _preview.rest
	var near := ball.distance_to(other) < 4.0
	host.frame_tiles(ball, other, smooth, 2.6 if near else 2.2)


func quit() -> void:
	if not active or state == BUSY:
		return
	var scores := {}
	for i in holes_to_play:
		if i < host.last_scores.size() and host.last_scores[i] != null:
			scores[i] = host.last_scores[i]
	active = false
	state = OFF
	callout_time = 0.0
	if summary_dialog.visible:
		summary_dialog.hide()
	hud.visible = false
	meter_panel.visible = false
	host.info_panel.visible = true
	host.busy = false
	host.overlay.clear()
	host.overlay.character = "golfer_a"
	queue_redraw()
	host._refresh_panels()
	host._focus_hole(host.course.current)
	stopped.emit(scores)


func _change_club(d: int) -> void:
	if state != AIM:
		return
	club = clampi(club + d, 0, PlayerGolf.CLUBS.size() - 1)
	club_locked = true
	_update_preview()


func _set_aim_from_mouse() -> void:
	var course = host.course
	var p: Vector2 = host.view.screen_to_tile(host.view.get_local_mouse_position())
	p = p.clamp(Vector2(0.05, 0.05), Vector2(course.W - 0.05, course.H - 0.05))
	if p.distance_to(ball) < 0.05:
		return
	aim = p
	if not club_locked:
		var on_green: bool = not on_tee and course.play_at(ball) == T.GREEN
		club = PlayerGolf.PUTTER if on_green else golf.suggest_club(course, ball, aim, on_tee)
	host.overlay.set_golfer(ball, aim - ball)
	_update_preview()


func _update_preview() -> void:
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	needed = golf.power_for(course, ball, aim, club, on_tee)
	if club == PlayerGolf.PUTTER:
		_preview = {}
		_read = golf.putt_read(course, ball, cup, aim, minf(needed, 1.0), 0.7)
	else:
		_read = PackedVector2Array()
		_preview = golf.preview(course, ball, cup, aim, club, minf(needed, 1.0), on_tee)
	queue_redraw()
	_update_hud()


# --- Input -------------------------------------------------------------------

## Returns true when the round used the event.
func handle_input(event: InputEvent) -> bool:
	if not active:
		return false
	if event is InputEventKey:
		var k: int = event.keycode
		if k == KEY_SPACE or k == KEY_ENTER:
			if event.pressed and not event.echo:
				_on_swing_key()
			return true
		if not event.pressed or event.echo:
			return false
		match k:
			KEY_ESCAPE:
				quit()
				return true
			KEY_W:
				_change_club(-1)
				return true
			KEY_S:
				_change_club(1)
				return true
			KEY_C:
				_caddie_aim()
				return true
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		aiming_drag = event.pressed and state == AIM
		if aiming_drag:
			_set_aim_from_mouse()
		return true
	if event is InputEventMouseMotion and aiming_drag:
		if state == AIM:
			_set_aim_from_mouse()
		return true
	return false


func _on_swing_key() -> void:
	match state:
		AIM:
			state = POWER
			power = 0.0
			power_dir = 1.0
			aiming_drag = false
			_update_hud()
		POWER:
			_lock_power()
		TIMING:
			_strike(needle)
		HOLE_DONE:
			_start_hole(hole_index + 1)
		ROUND_DONE:
			quit()


func _lock_power() -> void:
	shot_power = power
	needle = -1.0
	needle_dir = 1.0
	state = TIMING
	_update_hud()


func _process(delta: float) -> void:
	if not active:
		return
	match state:
		POWER:
			# The bar fills to the end, sweeps back down to empty, and up again,
			# until Space stops it.
			var fill_time := POWER_TIME * (PUTT_METER_SLOWER if club == PlayerGolf.PUTTER else 1.0)
			power += power_dir * delta / fill_time
			if power >= PlayerGolf.OVERSWING_MAX:
				power = 2.0 * PlayerGolf.OVERSWING_MAX - power
				power_dir = -1.0
			elif power <= 0.0:
				power = -power
				power_dir = 1.0
			meter.queue_redraw()
		TIMING:
			var stat: float = golf.pro.putting if club == PlayerGolf.PUTTER else golf.pro.accuracy
			needle += needle_dir * 2.0 * delta / lerpf(NEEDLE_TIME_MIN, NEEDLE_TIME_MAX, stat)
			# The needle swings back and forth until Space is tapped.
			if needle >= 1.0:
				needle = 2.0 - needle
				needle_dir = -1.0
			elif needle <= -1.0:
				needle = -2.0 - needle
				needle_dir = 1.0
			meter.queue_redraw()
	if callout_time > 0.0:
		callout_time = maxf(0.0, callout_time - delta)
		queue_redraw()
	if following and host.overlay.show_ball:
		var cam: Camera2D = host.camera
		var want: Vector2 = host.camera_target_for(host.view.tile_to_screen(host.overlay.ball), cam.zoom.x)
		cam.position = cam.position.lerp(want, 1.0 - exp(-5.0 * delta))


# --- Striking the ball -------------------------------------------------------

func _strike(raw_timing: float) -> void:
	state = BUSY
	queue_redraw()
	_update_hud()
	var timing := 0.0 if absf(raw_timing) < SWEET else raw_timing
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	var shot: Dictionary
	if club == PlayerGolf.PUTTER:
		shot = golf.putt(course, ball, cup, aim, shot_power, timing, host.rng)
	else:
		shot = golf.full_shot(course, ball, cup, aim, club, shot_power, timing, on_tee, host.rng)
	shot.strike = _strike_word(timing, shot_power)
	_play_shot(shot)


static func _strike_word(timing: float, pw: float) -> String:
	var words: Array = []
	if absf(timing) > PlayerGolf.MISHIT_TIMING:
		words.append("Mishit")
	elif timing == 0.0:
		words.append("Pure strike")
	elif timing > 0.0:
		words.append("Pushed right")
	else:
		words.append("Pulled left")
	if pw > 1.0:
		words.append("overswing")
	return ", ".join(PackedStringArray(words))


func _play_shot(shot: Dictionary) -> void:
	var course = host.course
	var from: Vector2 = shot.from
	host.overlay.set_golfer(from, aim - from)
	following = shot.kind == "full" and from.distance_to(shot.land) > 3.0
	await host._animate_shot(shot)
	following = false
	if not active:
		return
	strokes += 1 + int(shot.penalty)
	var oob_from_tee: bool = on_tee and shot.penalty > 0 and shot.rest == from
	on_tee = oob_from_tee
	ball = shot.rest
	var line: String = host._describe(strokes, shot)
	host._log("%s  [color=gray](%s)[/color]" % [line, shot.strike])
	hole_lines.append("%s\n   [color=gray]%s[/color]" % [line, shot.strike])
	_show_lines()
	_show_callout(shot)
	if shot.holed:
		await _finish_hole(true)
	elif strokes >= GolferSim.MAX_STROKES:
		host._log("Out of strokes: picking up.")
		await _finish_hole(false)
	else:
		_new_stroke()


func _show_callout(shot: Dictionary) -> void:
	var course = host.course
	if shot.holed:
		callout = "In the hole!"
	elif shot.penalty > 0:
		callout = shot.outcome
	elif shot.kind == "putt":
		callout = "%d ft left" % roundi(shot.rest.distance_to(course.cell_center(course.cup)) * 30.0)
	else:
		var lie: int = course.play_at(shot.rest)
		callout = "%d yds, %s" % [roundi(shot.from.distance_to(shot.rest) * course.YARDS_PER_TILE),
			_lie_word(lie).to_lower()]
		if shot.get("mishit", false):
			callout = "Mishit! " + callout
	callout_at = shot.rest
	callout_time = CALLOUT_SECONDS
	queue_redraw()


func _finish_hole(holed: bool) -> void:
	var course = host.course
	var par: int = course.par()
	host.last_scores[course.current] = strokes
	host._refresh_panels()
	var word: String = GolferSim.score_name(strokes, par) if holed else "Picked up"
	host.overlay.think(word, 3.0)
	host._log("[b]You scored %d (%s)[/b]" % [strokes, word])
	hole_scored.emit(course.current, strokes, par, holed)
	hole_lines.append("[b]%d strokes: %s[/b]" % [strokes, word])
	_show_lines()
	var diff := strokes - par
	if holed and diff <= -1:
		host.sfx.play("crowd_cheer")
	elif not holed or diff >= 2:
		host.sfx.play("crowd_groan")
	var reaction := ""
	if holed and diff <= -1:
		reaction = "celebrate"
	elif not holed or diff >= 2:
		reaction = "frustrated"
	var ch: String = golf.pro.character
	if reaction != "" and ResourceLoader.exists("res://assets/characters/%s/%s_south-east_strip.png" % [ch, reaction]):
		for f in host.overlay.strip_length(reaction):
			host.overlay.set_golfer_anim(reaction, f, true)
			await get_tree().create_timer(0.12).timeout
		host.overlay.set_golfer_anim("idle", 0)
	if not active:
		return
	if hole_index + 1 < holes_to_play.size():
		state = HOLE_DONE
	else:
		state = ROUND_DONE
		var total := 0
		var total_par := 0
		for i in holes_to_play:
			total += host.last_scores[i]
			total_par += course.par_of(i)
		host._log("[b]Your round: %d on a par %d (%+d)[/b]" % [total, total_par, total - total_par])
		hole_lines.append("[color=gold][b]Round: %d on a par %d (%+d)[/b][/color]" % [total, total_par, total - total_par])
		_show_lines()
		_show_summary()
	_update_hud()


## The end-of-round card: each hole against par, totals and the highlights.
func _show_summary() -> void:
	var course = host.course
	var total := 0
	var total_par := 0
	var counts := {}
	var s := "[b]%s[/b]\n\n" % golf.pro.name
	for i in holes_to_play:
		var sc: int = host.last_scores[i]
		var par: int = course.par_of(i)
		total += sc
		total_par += par
		var word: String = GolferSim.score_name(sc, par)
		counts[word] = counts.get(word, 0) + 1
		var col := "white"
		if sc < par:
			col = "gold"
		elif sc > par:
			col = "salmon"
		s += "Hole %d  (par %d):  [color=%s]%d  %s[/color]\n" % [i + 1, par, col, sc, word]
	s += "\n[b]Total %d on a par %d (%s)[/b]\n" % [total, total_par, _vs_par(total - total_par)]
	var parts: Array = []
	for w in ["Hole in one!", "Albatross", "Eagle", "Birdie", "Par", "Bogey"]:
		if counts.has(w):
			var label: String = w.to_lower().trim_suffix("!")
			if counts[w] > 1:
				label = label.replace("hole in one", "holes in one") if label.begins_with("hole") else label + "s"
			parts.append("%d %s" % [counts[w], label])
	if not parts.is_empty():
		s += ", ".join(PackedStringArray(parts))
	(summary_dialog.get_node("Text") as RichTextLabel).text = s
	summary_dialog.popup_centered()


static func _vs_par(d: int) -> String:
	if d == 0:
		return "even"
	return "%+d" % d


# --- HUD -----------------------------------------------------------------------

func _show_lines() -> void:
	shots_label.text = "\n".join(PackedStringArray(hole_lines))


func _update_hud() -> void:
	# The box grows and shrinks with its text; keep it in the corner.
	_relayout.call_deferred()
	if not active:
		return
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	var yd: float = course.YARDS_PER_TILE
	var s := "[b]%s[/b]\nHole %d   Par %d   %d yds\n[b]Stroke %d[/b]\n" % [golf.pro.name, course.current + 1,
		course.par(), course.hole_yards_of(course.current), strokes + 1]
	if state == HOLE_DONE or state == ROUND_DONE:
		info.text = "[b]%s[/b]\nHole %d   Par %d\n[b]Holed in %d[/b]" % [golf.pro.name, course.current + 1,
			course.par(), strokes] if course.play_at(ball) >= 0 and ball == cup else \
			"[b]%s[/b]\nHole %d   Par %d\n[b]Picked up after %d[/b]" % [golf.pro.name, course.current + 1, course.par(), strokes]
		hint.text = "Space: next hole.   Esc: stop playing." if state == HOLE_DONE else \
			"Round complete! Your scores are on the scorecard. Space or Esc to go back to building."
		meter.queue_redraw()
		return
	var lie_name: String = "Tee" if on_tee else T.NAMES[course.play_at(ball)]
	var to_pin := ball.distance_to(cup)
	if club == PlayerGolf.PUTTER:
		s += "Lie: %s\nTo the cup: %d ft\n" % [lie_name, roundi(to_pin * 30.0)]
		s += "Club: [b]Putter[/b] (full meter rolls %d ft)\nAim: %d ft\n" % [
			roundi(PlayerGolf.putt_scale(ball, aim) * 30.0), roundi(ball.distance_to(aim) * 30.0)]
		s += "[color=gray]The caddie has lined you up for the break; the dotted line shows how it starts to curl. Click to aim your own line.[/color]"
	else:
		var plays := roundi((to_pin + GolferSim.climb(course, ball, cup)) * yd)
		var plays_note := " (plays %d)" % plays if absi(plays - roundi(to_pin * yd)) >= 3 else ""
		s += "Lie: %s\nTo the pin: %d yds%s\n" % [lie_name, roundi(to_pin * yd), plays_note]
		s += "Club: [b]%s[/b] (full %d yds)\nAim: %d yds\n" % [PlayerGolf.CLUBS[club].name,
			roundi(golf.max_carry(course, ball, club, on_tee) * yd), roundi(ball.distance_to(aim) * yd)]
		if not _preview.is_empty():
			var lands: String = _lie_word(_preview.lie)
			var rest_note := ""
			if _preview.holed:
				rest_note = ", could roll in!"
			elif _preview.lie >= 0 and _preview.lie != T.WATER:
				rest_note = ", stops on %s" % _lie_word(course.play_at(_preview.rest)).to_lower()
			s += "Lands: %s%s" % [lands, rest_note]
			if needed > 1.0:
				s += "\n[color=orange]Out of reach at full power[/color]"
			if _preview.trees:
				s += "\n[color=orange]Low trees on this line[/color]"
	info.text = s
	match state:
		AIM:
			hint.text = "Click or drag on the course to aim.  W/S: change club.  C: caddie's aim.\nTap Space to start the swing, tap again at the white mark for the distance you want."
		POWER:
			hint.text = "Tap Space at the white mark to set the power. Past full is an overswing: longer but wilder. The bar sweeps back down and up until you tap."
		TIMING:
			hint.text = "Tap Space as the needle crosses the green band. It swings back and forth until you do."
		BUSY:
			hint.text = ""
		HOLE_DONE:
			hint.text = "Space: next hole.   Esc: stop playing."
		ROUND_DONE:
			hint.text = "Round complete! Your scores are on the scorecard. Space or Esc to go back to building."
	meter.queue_redraw()


static func _lie_word(lie: int) -> String:
	if lie == -1:
		return "Out of bounds"
	return T.NAMES[lie]


func _on_shot_option(id: int) -> void:
	match id:
		0: _change_club(-1)
		1: _change_club(1)
		2: _caddie_aim()
		3: quit()


func _relayout() -> void:
	if hud.visible:
		layout(hud.get_viewport_rect().size)


func _meter_x(v: float) -> float:
	return 12.0 + METER_W * clampf(v / PlayerGolf.OVERSWING_MAX, 0.0, 1.0)


static var _track: StyleBoxTexture


## Bars in the game's pixel style: wooden grooves, shaded fills, a pixel needle.
func _draw_meter() -> void:
	if _track == null:
		_track = StyleBoxTexture.new()
		_track.texture = METER_TRACK
		_track.set_texture_margin_all(4)
	var font := ThemeDB.fallback_font
	var x0 := 12.0
	var full_x := _meter_x(1.0)
	var ink := Color(0.13, 0.08, 0.05)
	var text := Color(0.96, 0.92, 0.82)
	_label(font, Vector2(x0, POWER_Y - 4), "Power", 13, text, ink)
	# Power bar: groove, the overswing zone past full, then the fill.
	var bar := Rect2(x0, POWER_Y, METER_W, POWER_H)
	var inner := bar.grow(-3)
	meter.draw_style_box(_track, bar)
	meter.draw_texture_rect(ZONE_RED, Rect2(full_x, inner.position.y, inner.end.x - full_x, inner.size.y), false)
	var p := power if state == POWER else (shot_power if state == TIMING or state == BUSY else 0.0)
	if p > 0.0:
		var tex: Texture2D = FILL_GREEN if p < 0.75 else (FILL_GOLD if p <= 1.0 else FILL_RED)
		meter.draw_texture_rect(tex, Rect2(inner.position, Vector2(maxf(0.0, _meter_x(p) - inner.position.x), inner.size.y)), false)
	# Notches every quarter of a full swing.
	for k in range(1, 5):
		var nx := roundf(_meter_x(k * 0.25))
		meter.draw_rect(Rect2(nx, inner.position.y, 1, 4), ink)
		meter.draw_rect(Rect2(nx, inner.end.y - 4, 1, 4), ink)
	# The power the aim needs.
	if state == AIM or state == POWER:
		var tx := roundf(_meter_x(minf(needed, PlayerGolf.OVERSWING_MAX)))
		_needle(tx, POWER_Y - 8, POWER_H + 10)
	# Timing gauge: the green band in the middle is the sweet spot.
	var gx := x0 + 70.0
	var gw := METER_W - 140.0
	_label(font, Vector2(x0, TIMING_Y + 14), "Timing", 13, text, ink)
	var gauge := Rect2(gx, TIMING_Y, gw, TIMING_H)
	var gi := gauge.grow(-3)
	meter.draw_style_box(_track, gauge)
	var mid := roundf(gi.get_center().x)
	var mis := gi.size.x * 0.5 * PlayerGolf.MISHIT_TIMING
	meter.draw_texture_rect(ZONE_OK, gi, false)
	meter.draw_texture_rect(ZONE_RED, Rect2(gi.position, Vector2(gi.size.x * 0.5 - mis, gi.size.y)), false)
	meter.draw_texture_rect(ZONE_RED, Rect2(mid + mis, gi.position.y, gi.end.x - mid - mis, gi.size.y), false)
	var sw := maxf(4.0, gi.size.x * SWEET)
	meter.draw_texture_rect(ZONE_SWEET, Rect2(mid - sw * 0.5, gi.position.y, sw, gi.size.y), false)
	_label(font, Vector2(gx - 2, TIMING_Y + TIMING_H + 12), "left", 10, Color(text, 0.75), ink)
	_label(font, Vector2(gx + gw - 26, TIMING_Y + TIMING_H + 12), "right", 10, Color(text, 0.75), ink)
	if state == TIMING:
		var x := roundf(mid + gi.size.x * 0.5 * clampf(needle, -1.0, 1.0))
		_needle(x, TIMING_Y - 8, TIMING_H + 10)


func _needle(x: float, y: float, h: float) -> void:
	# The needle keeps its pixel size; only the shaft is cut to the bar's height.
	var tex_h := minf(h, float(NEEDLE.get_height()))
	meter.draw_texture_rect_region(NEEDLE, Rect2(x - 6, y, 13, tex_h), Rect2(0, 0, 13, tex_h))


func _label(font: Font, at: Vector2, t: String, size: int, col: Color, ink: Color) -> void:
	meter.draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, ink)
	meter.draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# --- Aiming preview (world space) ------------------------------------------------

func _draw() -> void:
	if not active:
		return
	if callout_time > 0.0 and callout != "":
		_draw_callout()
	if not (state == AIM or state == POWER or state == TIMING):
		return
	var view = host.view
	var course = host.course
	var cup: Vector2 = course.cell_center(course.cup)
	if club == PlayerGolf.PUTTER:
		draw_line(view.tile_to_screen(ball), view.tile_to_screen(aim), Color(1, 1, 1, 0.25), 1.0)
		_iso_circle(aim, 0.12, Color(1, 1, 1, 0.6), false)
		for i in range(0, _read.size(), 4):
			draw_circle(view.tile_to_screen(_read[i]), 1.2, Color(1, 1, 1, 0.9))
		_iso_circle(cup, 0.2, Color(1, 0.95, 0.4, 0.8), false)
		return
	if _preview.is_empty():
		return
	var land: Vector2 = _preview.land
	var rest: Vector2 = _preview.rest
	var col := _lie_color(_preview.lie)
	# Flight arc, dashed.
	var carry := ball.distance_to(land)
	var peak := clampf(carry * PlayerGolf.CLUBS[club].loft, 0.3, 5.0)
	var n := 28
	var prev: Vector2 = view.tile_to_screen(ball)
	for i in range(1, n + 1):
		var t := float(i) / n
		var pt: Vector2 = view.tile_to_screen(ball.lerp(land, t)) + Vector2(0, -sin(PI * t) * peak * view.TILE_H * 1.5)
		if i % 2 == 1:
			draw_line(prev, pt, Color(1, 1, 1, 0.85), 1.5)
		prev = pt
	# Where it should come down, and how wide the misses go.
	_iso_circle(land, _preview.spread_r, Color(col, 0.18), true)
	_iso_circle(land, _preview.spread_r, Color(col, 0.9), false)
	draw_circle(view.tile_to_screen(land), 1.8, col)
	if rest.distance_to(land) > 0.05:
		draw_dashed_line(view.tile_to_screen(land), view.tile_to_screen(rest), Color(1, 1, 1, 0.6), 1.0, 3.0)
		draw_circle(view.tile_to_screen(rest), 1.5, Color(1, 1, 1, 0.9))
	if needed > 1.0:
		# Aim point the club can't reach: a small cross.
		var a: Vector2 = view.tile_to_screen(aim)
		draw_line(a + Vector2(-3, -3), a + Vector2(3, 3), Color(1, 0.6, 0.3), 1.0)
		draw_line(a + Vector2(-3, 3), a + Vector2(3, -3), Color(1, 0.6, 0.3), 1.0)


func _draw_callout() -> void:
	var font := ThemeDB.fallback_font
	var size := 12
	var alpha := clampf(callout_time * 2.0, 0.0, 1.0)
	var w := font.get_string_size(callout, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p: Vector2 = host.view.tile_to_screen(callout_at) + Vector2(-w * 0.5, -CharacterSprites.HEAD - 14)
	OverlayScript.draw_plate(self, Rect2(p + Vector2(-6, -15), Vector2(w + 12, 21)), alpha)
	var col := Color(1, 0.9, 0.4, alpha) if callout == "In the hole!" else Color(1, 1, 1, alpha)
	draw_string(font, p, callout, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _iso_circle(center: Vector2, r: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(host.view.tile_to_screen(center + Vector2.from_angle(TAU * i / 24.0) * r))
	if filled:
		draw_colored_polygon(pts, col)
	else:
		pts.append(pts[0])
		draw_polyline(pts, col, 1.0)


static func _lie_color(lie: int) -> Color:
	match lie:
		T.FAIRWAY, T.GREEN:
			return Color(0.55, 1.0, 0.5)
		T.ROUGH, T.PATH:
			return Color(0.95, 0.95, 0.55)
		T.SAND, T.TREES:
			return Color(1.0, 0.7, 0.3)
	return Color(1.0, 0.35, 0.3) # water or out of bounds
