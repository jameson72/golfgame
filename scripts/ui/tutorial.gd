## First-time tips: walks a new player through building and playing one hole.
## Each step moves on by itself once the course shows it's done.
extends PanelContainer

signal finished

var host # main.gd
var step := -1
var _text: RichTextLabel
var _next: Button
## Counts of fairway and green cells when the step began.
var _base := {}

const STEPS := [
	"[b]1 of 5: a fairway.[/b] Pick [b]Fairway[/b] from [b]Terrain[/b] on the top bar (or key 2) and drag out a long rectangle where the hole will run. Shift+drag paints freehand.",
	"[b]2 of 5: a green.[/b] Pick [b]Green[/b] from [b]Terrain[/b] (key 3) and paint a green at the far end of the fairway.",
	"[b]3 of 5: the tee.[/b] Pick [b]Tee[/b] from [b]Hole[/b] (key 8) and click at the start of the fairway.",
	"[b]4 of 5: the cup.[/b] Pick [b]Cup[/b] from [b]Hole[/b] (key 9) and click on your green.",
	"[b]5 of 5: try it.[/b] Press [b]Space[/b] to watch a golfer play your hole, or [b]P[/b] to play it yourself.",
	"[b]That's a hole![/b] Add more with [b]+[/b] in the hole box (bottom right), set a fee and press [b]x1[/b] to start the clock. F1 lists every control.",
]


func _ready() -> void:
	visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(520, 0)
	row.add_child(_text)
	_next = Button.new()
	_next.focus_mode = Control.FOCUS_NONE
	_next.text = "Skip tips"
	_next.pressed.connect(stop)
	row.add_child(_next)


func start() -> void:
	step = 0
	visible = true
	_begin_step()


func stop() -> void:
	if step < 0:
		return
	step = -1
	visible = false
	finished.emit()


func running() -> bool:
	return step >= 0


func _begin_step() -> void:
	_text.text = STEPS[step]
	_next.text = "Done" if step == STEPS.size() - 1 else "Skip tips"
	_base = {"fairway": _count(1), "green": _count(2)}
	reset_size()
	_place()


func _place() -> void:
	var vp := get_viewport_rect().size
	position = Vector2((vp.x - size.x) * 0.5, host.TOP_H + 4)


func _count(t: int) -> int:
	var n := 0
	for v in host.course.tiles:
		if v == t:
			n += 1
	return n


## Checks the course after each change (and when the host reports something happened).
func check(event: String = "") -> void:
	if step < 0 or step >= STEPS.size() - 1:
		return
	var course = host.course
	var h: Dictionary = course.holes[course.current]
	var done := false
	match step:
		0: done = _count(1) >= _base.fairway + 12
		1: done = _count(2) >= _base.green + 6
		2: done = course.in_bounds(h.tee)
		3: done = course.hole_ready(course.current) and course.hole_problem(course.current) == ""
		4: done = event == "played"
	if done:
		step += 1
		host.sfx.play("build_place")
		_begin_step()
