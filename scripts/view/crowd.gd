## Replays a simulated day on screen: every golfer from the day report walks
## the course, swings, watches the ball and shares a thought after each hole.
##
## The shots and the timeline (sim/day_timeline.gd) were already worked out by
## club.simulate_day(); this only draws them as time passes.
extends Node2D

const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const OverlayScript = preload("res://scripts/view/overlay.gd")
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

signal finished

var view # course_view.gd
var objects # objects_layer.gd
var speed := 1.0
var time := 0.0
var running := false
var actors: Array = []
var end_time := 0.0


func setup(v, o) -> void:
	view = v
	objects = o


## Builds every golfer's timeline from a report made with keep_shots = true.
func start(report: Dictionary, course) -> void:
	actors.clear()
	time = 0.0
	end_time = 0.0
	var tl: Dictionary = report.get("timeline", {})
	if tl.is_empty():
		tl = DayTimeline.build(report.golfers, course)
	for a in tl.actors:
		a.chars = CharacterSprites.load_set(a.get("look", CHARACTERS[absi(hash(a.name)) % CHARACTERS.size()]))
		a.seg_i = 0
		a.ball_i = 0
		actors.append(a)
	end_time = tl.end_time
	running = not actors.is_empty()
	set_process(running)
	if not running:
		finished.emit()


func stop() -> void:
	running = false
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
		var feet: Vector2 = view.tile_to_screen(s.pos) + Vector2(-8, 0)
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
	var ahead: Vector2 = pos + face.normalized() * 0.45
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
	var top_left := p - Vector2(floorf(tex.get_width() * 0.5), tex.get_height() - 4)
	return {"texture": tex, "rect": Rect2(top_left, tex.get_size()), "src": Rect2(Vector2.ZERO, tex.get_size()),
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
	for actor in actors:
		var s := _current_seg(actor)
		if s.is_empty() or s.thought == "":
			continue
		var feet: Vector2 = view.tile_to_screen(s.pos) + Vector2(-8, 0)
		var alpha := clampf(minf(s.age * 4.0, s.left * 3.0), 0.0, 1.0)
		OverlayScript.draw_thought(self, feet + Vector2(0, -48), s.thought, alpha)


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
