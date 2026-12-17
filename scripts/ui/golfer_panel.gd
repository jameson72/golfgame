## A small popup about one golfer on the course: who they are, how they feel
## right now, what they're doing and what they've made of each hole so far.
## Click a golfer while the day is running to open it. It follows the crowd
## replay live, so the mood bar and comments change as they play.
extends PanelContainer

const Opinions = preload("res://scripts/sim/opinions.gd")
const GolferSim = preload("res://scripts/sim/golfer_sim.gd")

const WIDTH := 310.0
const REFRESH := 0.2

var host # main.gd: camera and camera_target_for, for Follow
var crowd # crowd.gd

var _title: Label
var _sub: Label
var _mood_bar: Control
var _mood_label: Label
var _doing: Label
var _said: Label
var _log: RichTextLabel
var _sep: HSeparator
var _follow: CheckBox
var _mood := -1.0
var _wait := 0.0
var _hover := false
var _last_done := -1


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(WIDTH, 0)
	position = Vector2(8, host.TOP_H + 4)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 15)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	_follow = CheckBox.new()
	_follow.text = "Follow"
	_follow.focus_mode = Control.FOCUS_NONE
	_follow.tooltip_text = "Keep the camera on this golfer."
	head.add_child(_follow)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close"
	close.pressed.connect(func() -> void:
		if crowd != null:
			crowd.select(-1))
	head.add_child(close)

	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 11)
	_sub.add_theme_color_override("font_color", Color(0.8, 0.85, 0.8))
	box.add_child(_sub)

	var mood_row := HBoxContainer.new()
	box.add_child(mood_row)
	var ml := Label.new()
	ml.text = "Mood"
	ml.add_theme_font_size_override("font_size", 12)
	mood_row.add_child(ml)
	_mood_bar = Control.new()
	_mood_bar.custom_minimum_size = Vector2(150, 12)
	_mood_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mood_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mood_bar.draw.connect(_draw_mood)
	mood_row.add_child(_mood_bar)
	_mood_label = Label.new()
	_mood_label.add_theme_font_size_override("font_size", 12)
	_mood_label.custom_minimum_size.x = 92
	mood_row.add_child(_mood_label)

	_doing = Label.new()
	_doing.add_theme_font_size_override("font_size", 12)
	_doing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_doing)
	_said = Label.new()
	_said.add_theme_font_size_override("font_size", 12)
	_said.add_theme_color_override("font_color", Color(1, 0.95, 0.7))
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_said)

	_sep = HSeparator.new()
	box.add_child(_sep)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.fit_content = false
	_log.scroll_following = true
	_log.custom_minimum_size = Vector2(WIDTH - 20, 190)
	_log.add_theme_font_size_override("normal_font_size", 11)
	_log.add_theme_font_size_override("bold_font_size", 11)
	_log.add_theme_font_size_override("italics_font_size", 11)
	box.add_child(_log)

	if crowd != null:
		crowd.selected_changed.connect(_on_selected)


## Called by main on a left click over the course (world point p). Opens the
## panel on the golfer there and returns true, or returns false to let the
## click paint or build as usual.
func try_pick(p: Vector2) -> bool:
	if crowd == null:
		return false
	var i: int = crowd.pick(p)
	if i < 0:
		return false
	crowd.select(i)
	return true


func _on_selected(i: int) -> void:
	visible = i >= 0
	_mood = -1.0
	_last_done = -1
	if visible:
		_refresh()


func _process(delta: float) -> void:
	if crowd == null:
		return
	# A pointing hand over golfers says they can be clicked.
	var over: bool = crowd.running and crowd.pick(crowd.get_global_mouse_position()) >= 0
	if over != _hover:
		_hover = over
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)
	if not visible:
		return
	if _follow.button_pressed and host != null:
		var p = crowd.screen_pos_of(crowd.selected)
		var tw = host.camera_tween
		if p != null and not (tw != null and tw.is_valid() and tw.is_running()):
			var target: Vector2 = host.camera_target_for(p, host.camera.zoom.x)
			host.camera.position = host.camera.position.lerp(target, minf(1.0, delta * 6.0))
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH
		_refresh()


func _refresh() -> void:
	var info: Dictionary = crowd.info_of(crowd.selected)
	if info.is_empty():
		visible = false
		return
	var prof: Dictionary = info.profile
	_title.text = info.name
	if info.staff != "":
		_sub.text = "Staff: %s" % ("greenskeeper" if info.staff == "greenskeeper" else "marshal")
	elif prof.is_empty():
		_sub.text = "Here for the tournament."
	else:
		var member := ", member" if _is_member(info) else ""
		_sub.text = "%s%s. %s, %s." % [prof.type_name, member, _skill_word(prof.skill), _temper_word(prof.temperament)]
	var has_mood: bool = info.has("mood")
	_mood_bar.get_parent().visible = has_mood
	if has_mood:
		_mood = info.mood
		_mood_label.text = "%s %d" % [Opinions.mood_word(_mood), roundi(_mood)]
		_mood_label.add_theme_color_override("font_color", Opinions.mood_color(_mood))
		_mood_bar.queue_redraw()
	var doing: String = info.doing
	if info.staff == "" and info.hole >= 0:
		var where := "Hole %d" % (info.hole + 1) if info.playing else "Through %d" % info.done
		if info.done > 0:
			where += ", %s after %d" % [_score_text(info.score), info.done] if info.playing else ", %s" % _score_text(info.score)
		doing = "%s. %s" % [where, doing]
	_doing.text = doing
	var said: String = info.thought if info.thought != "" else info.react
	_said.text = "\"%s\"" % said if said != "" else ""
	_said.visible = said != ""
	_log.visible = info.staff == "" and not prof.is_empty()
	_sep.visible = _log.visible
	if _log.visible and info.done != _last_done:
		_last_done = info.done
		_log.text = _hole_log(prof, info.done)


func _hole_log(prof: Dictionary, done: int) -> String:
	var holes: Array = prof.get("holes", [])
	var lines: PackedStringArray = []
	if done == 0:
		lines.append("[i]No holes played yet.[/i]")
	for k in mini(done, holes.size()):
		var h: Dictionary = holes[k]
		var col: String = Opinions.mood_color(50.0 + h.points * 4.0).to_html(false)
		var line := "[b]Hole %d[/b] (par %d): %d, %s. [color=#%s]%s.[/color]" % [
			h.hole + 1, h.par, h.strokes, GolferSim.score_name(h.strokes, h.par).to_lower(), col, h.verdict]
		if not h.likes.is_empty():
			line += "\n   [color=#8fd98f]+ %s[/color]" % ", ".join(PackedStringArray(h.likes))
		if not h.gripes.is_empty():
			line += "\n   [color=#e89090]- %s[/color]" % ", ".join(PackedStringArray(h.gripes))
		if h.thought != "":
			line += "\n   [i]\"%s\"[/i]" % h.thought
		lines.append(line)
	if done >= holes.size() and not holes.is_empty():
		lines.append("\n[b]The club[/b]")
		for n in prof.get("club_notes", []):
			lines.append("   " + n)
		lines.append("   [i]\"%s\"[/i]" % prof.get("comment", ""))
	return "\n".join(lines)


func _draw_mood() -> void:
	var r := Rect2(Vector2.ZERO, _mood_bar.size)
	_mood_bar.draw_rect(r, Color(0.08, 0.1, 0.08))
	if _mood >= 0.0:
		var w := r.size.x * clampf(_mood / 100.0, 0.0, 1.0)
		_mood_bar.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), Opinions.mood_color(_mood))
	_mood_bar.draw_rect(r, Color(0, 0, 0), false, 1.0)


func _is_member(info: Dictionary) -> bool:
	var notes: Array = info.profile.get("club_notes", [])
	return not notes.is_empty() and String(notes[0]).begins_with("A member")


static func _score_text(d: int) -> String:
	if d == 0:
		return "level par"
	return "%d %s par" % [absi(d), "over" if d > 0 else "under"]


static func _skill_word(s: float) -> String:
	if s >= 0.85:
		return "Plays like a pro"
	if s >= 0.6:
		return "A strong player"
	if s >= 0.35:
		return "A steady player"
	return "A beginner"


static func _temper_word(t: float) -> String:
	if t >= 0.7:
		return "very patient"
	if t >= 0.45:
		return "fairly patient"
	return "short-tempered"
