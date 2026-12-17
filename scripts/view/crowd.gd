## Replays a simulated day on screen: every golfer from the day report walks
## the course, swings, watches the ball and shares a thought after each hole.
##
## The shots and the timeline (sim/day_timeline.gd) were already worked out by
## club.simulate_day(); this only draws them as time passes.
extends Node2D

const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const OverlayScript = preload("res://scripts/view/overlay.gd")
const Opinions = preload("res://scripts/sim/opinions.gd")
const BALL = preload("res://assets/objects/ball.png")
const BALL_SHADOW = preload("res://assets/objects/ball_shadow.png")

const CHARACTERS := ["golfer_a", "golfer_b", "golfer_c", "golfer_d"]
const DayTimeline = preload("res://scripts/sim/day_timeline.gd")
const MOWERS := [
	preload("res://assets/objects/mower_push_se.png"), preload("res://assets/objects/mower_push_sw.png"),
	preload("res://assets/objects/mower_push_nw.png"), preload("res://assets/objects/mower_push_ne.png"),
]
const FRAME_TIME := DayTimeline.FRAME_TIME
const WALK_FRAME_TIME := 0.12
## How long a shot reaction floats above a golfer, in replay seconds.
const REACT_TIME := 1.8

signal finished
## The selected golfer changed (index into actors, or -1 for none).
signal selected_changed(index: int)

var view # course_view.gd
var objects # objects_layer.gd
var speed := 1.0
var time := 0.0
var running := false
var actors: Array = []
var end_time := 0.0
## The day report's golfers (with profiles), matched to actors by actor.gi.
var golfers: Array = []
## Index into actors of the golfer being inspected, or -1.
var selected := -1


func setup(v, o) -> void:
	view = v
	objects = o


## Builds every golfer's timeline from a report made with keep_shots = true.
func start(report: Dictionary, course) -> void:
	actors.clear()
	_select(-1)
	time = 0.0
	end_time = 0.0
	golfers = report.get("golfers", [])
	var tl: Dictionary = report.get("timeline", {})
	if tl.is_empty():
		tl = DayTimeline.build(report.golfers, course)
	for a in tl.actors:
		a.chars = CharacterSprites.load_set(a.get("look", CHARACTERS[absi(hash(a.name)) % CHARACTERS.size()]))
		a.seg_i = 0
		a.ball_i = 0
		a.react_i = 0
		var gi: int = a.get("gi", -1)
		a.profile = golfers[gi].get("profile", {}) if gi >= 0 and gi < golfers.size() else {}
		if not a.has("reacts"):
			a.reacts = []
		if not a.has("holes"):
			a.holes = []
		actors.append(a)
	end_time = tl.end_time
	running = not actors.is_empty()
	set_process(running)
	if not running:
		finished.emit()


func stop() -> void:
	running = false
	_select(-1)
	actors.clear()
	set_process(false)
	queue_redraw()
	if objects != null:
		objects.queue_redraw()


func _process(delta: float) -> void:
	if not running:
		return
	time += delta * speed
	queue_redraw()
	if objects != null:
		objects.queue_redraw()
	if time > end_time + 0.5:
		running = false
		set_process(false)
		_select(-1)
		actors.clear()
		queue_redraw()
		finished.emit()


## The segment an actor is in at the current time, or {} before or after their day.
func _current_seg(actor: Dictionary) -> Dictionary:
	var segs: Array = actor.segs
	if segs.is_empty() or time < segs[0].t0 or time > actor.end:
		return {}
	var i: int = actor.seg_i
	while i + 1 < segs.size() and segs[i + 1].t0 <= time:
		i += 1
	actor.seg_i = i
	var s: Dictionary = segs[i]
	if time > s.t1:
		# Between segments: standing where the last one ended.
		return {"anim": "idle", "pos": s.b, "face": s.face, "frame": 0, "thought": "", "age": 0.0}
	var u: float = 0.0 if s.t1 <= s.t0 else (time - s.t0) / (s.t1 - s.t0)
	var frame := 0
	if s.anim == "walk":
		frame = int((time - s.t0) / WALK_FRAME_TIME)
	elif s.anim != "idle":
		frame = int((time - s.t0) / FRAME_TIME)
	return {"anim": s.anim, "pos": s.a.lerp(s.b, u), "face": s.face, "frame": frame,
		"thought": s.thought, "age": time - s.t0, "left": s.t1 - time, "tool": s.get("tool", "")}


## Golfer sprites for the objects layer, so they sort among the trees.
func sprites() -> Array:
	var out: Array = []
	if not running:
		return out
	for actor in actors:
		var s := _current_seg(actor)
		if s.is_empty():
			continue
		var feet: Vector2 = view.tile_to_screen(s.pos) + CharacterSprites.BESIDE_BALL
		var face: Vector2 = view.tile_to_screen(s.pos + s.face) - view.tile_to_screen(s.pos)
		var anim: String = s.anim
		var frame: int = s.frame
		if anim == "walk":
			frame = frame % CharacterSprites.strip_length(actor.chars, "walk")
		var f := CharacterSprites.frame(actor.chars, feet, face, anim, frame)
		f.depth = view.depth_of(s.pos)
		out.append(f)
		if s.get("tool", "") == "mower":
			out.append(_mower(s.pos, s.face))
	return out


## A push mower just ahead of a greenskeeper, facing the way they walk.
func _mower(pos: Vector2, face: Vector2) -> Dictionary:
	var ahead: Vector2 = pos + face.normalized() * 0.3
	var p: Vector2 = view.tile_to_screen(ahead)
	var d: Vector2 = view.tile_to_screen(pos + face) - view.tile_to_screen(pos)
	var q := 0 # se
	if d.x < 0.0 and d.y >= 0.0:
		q = 1 # sw
	elif d.x < 0.0:
		q = 2 # nw
	elif d.y < 0.0:
		q = 3 # ne
	var tex: Texture2D = MOWERS[q]
	# Drawn at the characters' scale so it matches the greenskeeper pushing it.
	var sz: Vector2 = tex.get_size() * CharacterSprites.SCALE
	var top_left := p - Vector2(floorf(sz.x * 0.5), sz.y - 4 * CharacterSprites.SCALE)
	return {"texture": tex, "rect": Rect2(top_left, sz), "src": Rect2(Vector2.ZERO, tex.get_size()),
		"depth": view.depth_of(ahead)}


func _draw() -> void:
	if not running or view == null:
		return
	# Balls, then thought bubbles on top of everything.
	for actor in actors:
		var b := _ball_at(actor)
		if b.is_empty():
			continue
		var p: Vector2 = view.tile_to_screen(b.pos)
		draw_texture(BALL_SHADOW, p - BALL_SHADOW.get_size() * 0.5)
		var lifted := p + Vector2(0, -b.h * view.TILE_H * 1.5)
		draw_texture(BALL, lifted - BALL.get_size() * 0.5 - Vector2(0, 1))
	for i in actors.size():
		var actor: Dictionary = actors[i]
		var s := _current_seg(actor)
		if s.is_empty():
			continue
		var feet: Vector2 = view.tile_to_screen(s.pos) + CharacterSprites.BESIDE_BALL
		if i == selected:
			_draw_marker(feet, actor, s.thought == "")
		var r := _reaction_at(actor)
		if not r.is_empty() and s.thought == "":
			_draw_reaction(feet, r)
		if s.thought == "":
			continue
		var alpha := clampf(minf(s.age * 4.0, s.left * 3.0), 0.0, 1.0)
		OverlayScript.draw_thought(self, feet + Vector2(0, -CharacterSprites.HEAD - 4), s.thought, alpha)


## The reaction a golfer is showing now, with its age, or {}.
func _reaction_at(actor: Dictionary) -> Dictionary:
	var reacts: Array = actor.get("reacts", [])
	var i: int = actor.get("react_i", 0)
	while i < reacts.size() and reacts[i].t + REACT_TIME < time:
		i += 1
	actor.react_i = i
	if i < reacts.size() and reacts[i].t <= time:
		var r: Dictionary = reacts[i]
		return {"text": r.text, "good": r.good, "age": time - r.t}
	return {}


## A short shout that pops up over a golfer's head, drifts up and fades.
func _draw_reaction(feet: Vector2, r: Dictionary) -> void:
	var font := ThemeDB.fallback_font
	var size := 10
	var u: float = r.age / REACT_TIME
	var alpha := clampf(minf(r.age * 6.0, (1.0 - u) * 4.0), 0.0, 1.0)
	var tw := font.get_string_size(r.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var centre := feet + Vector2(0, -CharacterSprites.HEAD - 6 - u * 10.0)
	var box := Rect2(centre - Vector2(tw * 0.5 + 4, 8), Vector2(tw + 8, 13))
	var col: Color = Color("9be36a") if r.good > 0 else (Color("ff9a7a") if r.good < 0 else Color("f2e8cf"))
	col.a = alpha
	OverlayScript.draw_plate(self, box.grow(2), alpha)
	draw_string(font, box.position + Vector2(4, 10), r.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Marks the golfer being inspected: a ring at the feet and a mood-coloured
## arrow with their name over the head.
func _draw_marker(feet: Vector2, actor: Dictionary, show_name: bool) -> void:
	var col := Color(1, 1, 1)
	var info := info_of(selected)
	if info.has("mood"):
		col = Opinions.mood_color(info.mood)
	var pts := PackedVector2Array()
	for k in 25:
		var a := TAU * k / 24.0
		pts.append(feet + Vector2(cos(a) * 8.0, sin(a) * 4.0))
	draw_polyline(pts, Color(0, 0, 0, 0.6), 3.0)
	draw_polyline(pts, col, 1.5)
	var bob := sin(time * 4.0) * 1.5
	var tip := feet + Vector2(0, -CharacterSprites.HEAD - 10 + bob)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, -7), tip + Vector2(5, -7)]), col)
	if not show_name:
		return # a thought bubble is in the way
	var font := ThemeDB.fallback_font
	var name_w := font.get_string_size(actor.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	draw_string_outline(font, tip + Vector2(-name_w * 0.5, -10), actor.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0, 0, 0, 0.8))
	draw_string(font, tip + Vector2(-name_w * 0.5, -10), actor.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1))


# --- Inspecting golfers ---------------------------------------------------------

## The actor under world point p (the crowd's canvas), or -1. Picks the one
## whose feet are closest when sprites overlap.
func pick(p: Vector2) -> int:
	if not running or view == null:
		return -1
	var best := -1
	var best_d := INF
	for i in actors.size():
		var s := _current_seg(actors[i])
		if s.is_empty():
			continue
		var feet: Vector2 = view.tile_to_screen(s.pos) + CharacterSprites.BESIDE_BALL
		if not Rect2(feet + Vector2(-9, -CharacterSprites.HEAD - 4), Vector2(18, CharacterSprites.HEAD + 8)).has_point(p):
			continue
		var d := p.distance_to(feet + Vector2(0, -CharacterSprites.HEAD * 0.4))
		if d < best_d:
			best_d = d
			best = i
	return best


func select(i: int) -> void:
	_select(i if i >= 0 and i < actors.size() else -1)


func _select(i: int) -> void:
	if i == selected:
		return
	selected = i
	selected_changed.emit(i)
	queue_redraw()


## Where actor i is on screen now (world coordinates), or null when not out.
func screen_pos_of(i: int):
	if i < 0 or i >= actors.size():
		return null
	var s := _current_seg(actors[i])
	if s.is_empty():
		return null
	return view.tile_to_screen(s.pos) + Vector2(-8, -16)


## What golfer i is up to right now: {name, staff, profile, doing, hole, done
## (holes finished), score (strokes vs par so far), mood, thought, react}. {} if none.
func info_of(i: int) -> Dictionary:
	if i < 0 or i >= actors.size():
		return {}
	var actor: Dictionary = actors[i]
	var out := {"name": actor.name, "staff": actor.get("staff", ""), "profile": actor.profile}
	var s := _current_seg(actor)
	out.thought = s.get("thought", "")
	var r := _reaction_at(actor)
	out.react = r.get("text", "")
	# Which hole: the last one they've set off for.
	var hole := -1
	var done := 0
	for h in actor.holes:
		if time >= h.t0:
			hole = h.hole
		if time >= h.t1:
			done += 1
	out.hole = hole
	out.done = done
	out.playing = hole >= 0 and done < actor.holes.size() and actor.holes[done].hole == hole
	var prof: Dictionary = actor.profile
	var ph: Array = prof.get("holes", [])
	var strokes := 0
	var par := 0
	for k in mini(done, ph.size()):
		strokes += int(ph[k].strokes)
		par += int(ph[k].par)
	out.score = strokes - par
	out.strokes = strokes
	if not prof.is_empty():
		out.mood = prof.start_mood if done == 0 or ph.is_empty() else ph[mini(done, ph.size()) - 1].mood
	var anim: String = s.get("anim", "")
	if s.is_empty():
		out.doing = "Finished for the day." if time > actor.get("end", 0.0) else "On the way to the first tee."
	elif out.staff == "greenskeeper":
		out.doing = "Mowing." if s.get("tool", "") == "mower" else ("Walking to the next green." if anim == "walk" else "Tending a green.")
	elif out.staff == "marshal":
		out.doing = "Walking to the next tee." if anim == "walk" else "Keeping play moving."
	elif anim == "swing":
		out.doing = "Taking a swing."
	elif anim == "putt":
		out.doing = "Putting."
	elif anim == "walk":
		out.doing = "Walking to the ball." if out.playing else "Walking to the next tee."
	elif s.thought != "":
		out.doing = "Thinking about that hole."
	elif out.playing and actor.waits.has(hole) and not _past_wait(actor, hole):
		out.doing = "Waiting for the group ahead."
	else:
		out.doing = "Lining up a shot." if out.playing else "Standing about."
	return out


## True once the golfer has teed off on hole (their wait there is over).
func _past_wait(actor: Dictionary, hole: int) -> bool:
	for h in actor.holes:
		if h.hole == hole:
			# The first ball of a hole is teed up when the wait ends.
			for b in actor.balls:
				if b.t0 >= h.t0 and b.peak == 0.0 and b.a == b.b:
					return time >= b.t0
	return true


## Ball position and height at the current time, or {} when it's not in view.
func _ball_at(actor: Dictionary) -> Dictionary:
	var balls: Array = actor.balls
	if balls.is_empty() or time < balls[0].t0 or time > actor.end:
		# Before the first shot the ball sits on the first tee with the golfer.
		if not balls.is_empty() and time < balls[0].t0 and time >= actor.segs[0].t0:
			return {"pos": balls[0].a, "h": 0.0}
		return {}
	var i: int = actor.ball_i
	while i + 1 < balls.size() and balls[i + 1].t0 <= time:
		i += 1
	actor.ball_i = i
	var b: Dictionary = balls[i]
	if time >= b.t1:
		if b.lost:
			return {}
		return {"pos": b.b, "h": 0.0}
	var u: float = (time - b.t0) / maxf(0.001, b.t1 - b.t0)
	if b.peak > 0.0:
		return {"pos": b.a.lerp(b.b, u), "h": sin(PI * u) * b.peak}
	return {"pos": b.a.lerp(b.b, ease(u, 0.4)), "h": 0.0}
