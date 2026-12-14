## Replays a simulated day on screen: every golfer from the day report walks
## the course, swings, watches the ball and shares a thought after each hole.
##
## The shots were already decided by club.simulate_day(), so this is only a
## timeline: each golfer gets a list of segments (walk, swing, wait, think) and
## each ball a list of flights. Golfers tee off a few seconds apart and wait on a
## tee until the golfer ahead has played their second shot there (simple pace of
## play). All timings are in seconds at 1x speed and are GUESSES for feel.
extends Node2D

const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const OverlayScript = preload("res://scripts/view/overlay.gd")
const BALL = preload("res://assets/objects/ball.png")
const BALL_SHADOW = preload("res://assets/objects/ball_shadow.png")

const CHARACTERS := ["golfer_a", "golfer_b", "golfer_c", "golfer_d"]
const START_GAP := 4.0 # seconds between golfers arriving at the first tee
const WALK_SPEED := 5.0 # tiles per second
const FRAME_TIME := 0.08 # per swing or putt frame
const WALK_FRAME_TIME := 0.12
const IMPACT_FRAME := {"swing": 4, "putt": 3}
const THINK_TIME := 2.5
## Walking cost per terrain (T order: rough, fairway, green, sand, water, trees, path).
## Golfers prefer cart paths, keep off greens and sand, and never wade through water.
## 0 = can't walk there. GUESS
const WALK_COST := [1.2, 1.0, 2.5, 3.0, 0.0, 2.0, 0.4]

signal finished

var view # course_view.gd
var objects # objects_layer.gd
var speed := 1.0
var time := 0.0
var running := false
var actors: Array = []
var end_time := 0.0
var _astar: AStarGrid2D


func setup(v, o) -> void:
	view = v
	objects = o


## Builds every golfer's timeline from a report made with keep_shots = true.
func start(report: Dictionary, course) -> void:
	actors.clear()
	time = 0.0
	end_time = 0.0
	_build_paths(course)
	# For each hole, when the previous golfer played their second shot there.
	var hole_clear := {}
	var k := 0
	for g in report.golfers:
		if not g.has("rounds") or g.rounds.is_empty():
			continue
		var actor := {
			"name": g.name,
			"chars": CharacterSprites.load_set(CHARACTERS[absi(hash(g.name)) % CHARACTERS.size()]),
			"segs": [], "balls": [], "seg_i": 0, "ball_i": 0,
		}
		var t := k * START_GAP
		var pos: Vector2 = course.cell_center(course.holes[g.rounds[0].hole].tee) + Vector2(-1.5, 1.0)
		for rd in g.rounds:
			var hole: Dictionary = course.holes[rd.hole]
			var tee: Vector2 = course.cell_center(hole.tee)
			# Wait beside the tee until the golfer ahead has cleared it.
			var free_at: float = hole_clear.get(rd.hole, 0.0)
			if free_at > t:
				var side := tee + Vector2(-1.2, 1.2)
				t = _walk(actor, pos, side, t)
				pos = side
				if free_at > t:
					_seg(actor, t, free_at, "idle", pos, pos, course.cell_center(hole.cup) - pos)
					t = free_at
			t = _walk(actor, pos, tee, t)
			pos = tee
			# Tee up a ball.
			actor.balls.append({"t0": t, "t1": t, "a": tee, "b": tee, "peak": 0.0, "lost": false})
			var n := 0
			for shot in rd.shots:
				n += 1
				var from: Vector2 = shot.from
				var land: Vector2 = shot.land
				var rest: Vector2 = shot.rest
				t = _walk(actor, pos, from, t)
				var anim := "putt" if shot.kind == "putt" else "swing"
				var frames := CharacterSprites.strip_length(actor.chars, anim)
				var impact: float = t + IMPACT_FRAME[anim] * FRAME_TIME
				var aim: Vector2 = (rest if shot.kind == "putt" else land) - from
				_seg(actor, t, t + frames * FRAME_TIME, anim, from, from, aim)
				if n == 2 or rd.shots.size() == 1:
					hole_clear[rd.hole] = t + frames * FRAME_TIME
				var flight := 0.0
				if shot.kind == "putt":
					flight = 0.4 + from.distance_to(rest) * 1.5
					actor.balls.append({"t0": impact, "t1": impact + flight, "a": from, "b": rest, "peak": 0.0, "lost": false})
				else:
					var carry := from.distance_to(land)
					flight = 0.35 + carry * 0.035
					var lost: bool = shot.penalty > 0
					actor.balls.append({"t0": impact, "t1": impact + flight, "a": from, "b": land,
						"peak": clampf(carry * 0.3, 0.3, 5.0), "lost": lost})
					if not lost and rest != land:
						var roll := 0.2 + land.distance_to(rest) * 0.15
						actor.balls.append({"t0": impact + flight, "t1": impact + flight + roll, "a": land, "b": rest, "peak": 0.0, "lost": false})
						flight += roll
					elif lost:
						# The dropped ball appears at its new spot a moment later.
						actor.balls.append({"t0": impact + flight + 0.5, "t1": impact + flight + 0.6, "a": rest, "b": rest, "peak": 0.0, "lost": false})
						flight += 0.6
				t = maxf(t + frames * FRAME_TIME, impact + flight) + 0.2
				pos = from
				if shot.holed:
					actor.balls.append({"t0": t, "t1": t, "a": rest, "b": rest, "peak": 0.0, "lost": true, "holed": true})
				t = _walk(actor, pos, rest, t)
				pos = rest
			_seg(actor, t, t + THINK_TIME, "idle", pos, pos, Vector2(1, 1), rd.thought)
			t += THINK_TIME
		actor.end = t
		end_time = maxf(end_time, t)
		actors.append(actor)
		k += 1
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


func _seg(actor: Dictionary, t0: float, t1: float, anim: String, a: Vector2, b: Vector2,
		face: Vector2, thought: String = "") -> void:
	actor.segs.append({"t0": t0, "t1": t1, "anim": anim, "a": a, "b": b, "face": face, "thought": thought})


func _build_paths(course) -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, course.W, course.H)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for y in course.H:
		for x in course.W:
			var c := Vector2i(x, y)
			var cost: float = WALK_COST[course.get_cell(c)]
			if cost <= 0.0 or course.building_at(c) != -1:
				_astar.set_point_solid(c, true)
			else:
				_astar.set_point_weight_scale(c, cost)


## Walks from a to b along the cheapest route (paths, around water and buildings).
func _walk(actor: Dictionary, a: Vector2, b: Vector2, t: float) -> float:
	var d := a.distance_to(b)
	if d < 0.2:
		return t
	var points: Array = [a]
	var ca := Vector2i(floori(a.x), floori(a.y))
	var cb := Vector2i(floori(b.x), floori(b.y))
	if d > 2.0 and _astar != null and _astar.is_in_boundsv(ca) and _astar.is_in_boundsv(cb) \
			and not _astar.is_point_solid(ca) and not _astar.is_point_solid(cb):
		var cells: Array = _astar.get_id_path(ca, cb)
		# Keep only the corners of the route, at cell centres.
		var last_dir := Vector2i.ZERO
		for i in range(1, cells.size() - 1):
			var step: Vector2i = cells[i + 1] - cells[i]
			if step != last_dir:
				points.append(Vector2(cells[i]) + Vector2(0.5, 0.5))
				last_dir = step
	points.append(b)
	for i in points.size() - 1:
		var p: Vector2 = points[i]
		var q: Vector2 = points[i + 1]
		var dur := p.distance_to(q) / WALK_SPEED
		if dur <= 0.0:
			continue
		_seg(actor, t, t + dur, "walk", p, q, q - p)
		t += dur
	return t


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
		"thought": s.thought, "age": time - s.t0, "left": s.t1 - time}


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
		f.depth = feet.y
		out.append(f)
	return out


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
