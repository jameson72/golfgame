## The day as a timeline: every golfer's walks, swings, waits and thoughts, and
## every ball's flights, in seconds from the first tee time. Pure data: the club
## uses it to measure waiting on tees (pace of play) and the crowd view replays it.
##
## Golfers tee off START_GAP seconds apart and wait beside a tee until the golfer
## ahead has played their second shot there. Walks follow the cheapest route over
## the map (paths preferred, around water and buildings). Think of one second as
## about one minute of game time. All timings are GUESSES for feel.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")
const Opinions = preload("res://scripts/sim/opinions.gd")

const START_GAP := 8.0 # seconds between golfers arriving at the first tee
const WALK_SPEED := 5.0 # tiles per second
const FRAME_TIME := 0.08 # per swing or putt frame
const STRIP_FRAMES := {"swing": 9, "putt": 7}
const IMPACT_FRAME := {"swing": 4, "putt": 3}
const THINK_TIME := 2.5
## Extra walking cost per step of slope per tile, so golfers go round hills. GUESS
const HILL_WALK_COST := 0.8
## Walking speed multiplier for this build (marshals keep golfers moving).
static var _speed := 1.0
## Walking cost per terrain (T order: rough, fairway, green, sand, water, trees, path).
## Golfers prefer cart paths, keep off greens and sand, and never wade through water.
## 0 = can't walk there.
const WALK_COST := [1.2, 1.0, 2.5, 3.0, 0.0, 2.0, 0.4]


## golfers: Array of {name, rounds: [{hole, shots, thought}]}, in tee-time order.
## Returns {actors: [{name, gi, segs, balls, holes, reacts, end, waits: {hole: seconds}, total_wait}], end_time}.
## gi is the golfer's index in golfers. holes: [{hole, t0, t1}], from setting off
## for the tee to finishing the hole. reacts: [{t, text, good}], what they say
## as each notable shot comes to rest (good: 1 pleased, -1 annoyed, 0 neither).
## A seg is {t0, t1, anim, a, b, face, thought}; a ball is {t0, t1, a, b, peak, lost}.
## speed > 1 means golfers walk faster and dawdle less (marshals on duty).
static func build(golfers: Array, course, speed: float = 1.0) -> Dictionary:
	_speed = maxf(0.1, speed)
	var out := {"actors": [], "end_time": 0.0}
	var astar := _build_paths(course)
	# For each hole, when the previous golfer played their second shot there.
	var hole_clear := {}
	var k := 0
	for gi in golfers.size():
		var g: Dictionary = golfers[gi]
		if not g.has("rounds") or g.rounds.is_empty():
			continue
		var actor := {"name": g.name, "gi": gi, "segs": [], "balls": [], "holes": [], "reacts": [],
			"waits": {}, "total_wait": 0.0}
		var t := k * START_GAP
		var pos: Vector2 = course.cell_center(course.holes[g.rounds[0].hole].tee) + Vector2(-1.5, 1.0)
		for rd in g.rounds:
			var hole: Dictionary = course.holes[rd.hole]
			var tee: Vector2 = course.cell_center(hole.tee)
			var hole_t0 := t
			var par: int = course.par_of(rd.hole)
			var strokes := 0
			# Wait beside the tee until the golfer ahead has cleared it.
			var free_at: float = hole_clear.get(rd.hole, 0.0)
			if free_at > t:
				var side := tee + Vector2(-1.2, 1.2)
				t = _walk(astar, actor, pos, side, t)
				pos = side
				if free_at > t:
					_seg(actor, t, free_at, "idle", pos, pos, course.cell_center(hole.cup) - pos)
					if free_at - t >= 10.0:
						actor.reacts.append({"t": t + (free_at - t) * 0.5, "text": "Slow group ahead...", "good": -1})
					actor.waits[rd.hole] = free_at - t
					actor.total_wait += free_at - t
					t = free_at
			t = _walk(astar, actor, pos, tee, t)
			pos = tee
			# Tee up a ball.
			actor.balls.append({"t0": t, "t1": t, "a": tee, "b": tee, "peak": 0.0, "lost": false})
			var n := 0
			for shot in rd.shots:
				n += 1
				var from: Vector2 = shot.from
				var land: Vector2 = shot.land
				var rest: Vector2 = shot.rest
				t = _walk(astar, actor, pos, from, t)
				var anim := "putt" if shot.kind == "putt" else "swing"
				var frames: int = STRIP_FRAMES[anim]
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
				strokes += 1 + int(shot.get("penalty", 0))
				var react := Opinions.shot_reaction(shot, n, par, strokes)
				if not react.is_empty():
					react.t = impact + flight
					actor.reacts.append(react)
				t = maxf(t + frames * FRAME_TIME, impact + flight) + 0.2
				pos = from
				if shot.holed:
					actor.balls.append({"t0": t, "t1": t, "a": rest, "b": rest, "peak": 0.0, "lost": true, "holed": true})
				t = _walk(astar, actor, pos, rest, t)
				pos = rest
			_seg(actor, t, t + THINK_TIME / _speed, "idle", pos, pos, Vector2(1, 1), rd.get("thought", ""))
			actor.holes.append({"hole": rd.hole, "t0": hole_t0, "t1": t})
			t += THINK_TIME / _speed
		actor.end = t
		out.end_time = maxf(out.end_time, t)
		out.actors.append(actor)
		k += 1
	return out


## Adds staff to a built timeline so they can be seen at work during the replay.
## Greenskeepers go from green to green, worst-kept first; marshals stand by the
## tees. Staff actors have "look" (sprite set) and "staff" (their job) and no balls.
## They don't change anyone's timings: the club applies their effects itself.
static func add_staff(tl: Dictionary, course, staff: Dictionary) -> void:
	var end_time: float = tl.get("end_time", 0.0)
	if end_time <= 0.0:
		return
	var ready: Array = []
	for i in course.holes.size():
		if course.hole_ready(i):
			ready.append(i)
	if ready.is_empty():
		return
	_speed = 1.0
	var astar := _build_paths(course)
	var home := Vector2(course.cell_center(course.holes[ready[0]].tee)) + Vector2(-2.5, 2.0)
	for b in course.buildings:
		if b.type == "clubhouse":
			home = Vector2(b.cell) + Vector2(1.5, 3.5)
			break
	# Greenskeepers: worst greens first.
	var by_condition := ready.duplicate()
	by_condition.sort_custom(func(x, y): return course.holes[x].get("condition", 100.0) < course.holes[y].get("condition", 100.0))
	for k in int(staff.get("greenskeeper", 0)):
		var actor := _staff_actor("greenskeeper", k)
		var pos := home
		var t := 2.0 + k * 3.0
		var j := k
		while t < end_time:
			var hole: Dictionary = course.holes[by_condition[j % by_condition.size()]]
			# Mow the approach: a few slow passes back and forth with a push mower,
			# a little short of the green so golfers aren't crowded.
			var dir := Vector2(1, 0) if j % 2 == 0 else Vector2(0, 1)
			var cup_c: Vector2 = course.cell_center(hole.cup)
			var centre: Vector2 = cup_c + (course.cell_center(hole.tee) - cup_c).normalized() * 4.5
			for pass_i in 4:
				var off := Vector2(-dir.y, dir.x) * (pass_i - 1.5) * 0.7
				var a: Vector2 = centre + off - dir * 1.6
				var b: Vector2 = centre + off + dir * 1.6
				if pass_i % 2 == 1:
					var tmp := a
					a = b
					b = tmp
				if not _mowable(course, a) or not _mowable(course, b) or not _mowable(course, (a + b) * 0.5):
					continue
				t = _walk(astar, actor, pos, a, t)
				_seg(actor, t, t + 2.4, "walk", a, b, b - a)
				actor.segs[-1].tool = "mower"
				pos = b
				t += 2.4
			var said := "Fixing ball marks." if j % 3 == 0 else ""
			_seg(actor, t, t + 3.0, "idle", pos, pos, Vector2(-1, -1), said)
			t += 3.0
			j += 1
		actor.end = end_time
		tl.actors.append(actor)
	# Marshals: wait at a tee, then move on to the next one.
	for k in int(staff.get("marshal", 0)):
		var actor := _staff_actor("marshal", k)
		var pos := home
		var t := 1.0 + k * 2.0
		var j := k
		while t < end_time:
			var hole: Dictionary = course.holes[ready[j % ready.size()]]
			var spot: Vector2 = course.cell_center(hole.tee) + Vector2(1.5, -1.5)
			t = _walk(astar, actor, pos, spot, t)
			pos = spot
			var said := "Keep it moving, folks!" if j % 2 == 1 else ""
			_seg(actor, t, t + 18.0, "idle", pos, pos, course.cell_center(hole.tee) - pos, said)
			t += 18.0
			j += 1
		actor.end = end_time
		tl.actors.append(actor)


## Somewhere a mower can go: on the map, dry, not in trees, sand or a building.
static func _mowable(course, p: Vector2) -> bool:
	var t: int = course.play_at(p)
	return t != -1 and WALK_COST[t] > 0.0 and t != T.SAND and t != T.TREES


static func _staff_actor(job: String, k: int) -> Dictionary:
	var label := "Greenskeeper" if job == "greenskeeper" else "Marshal"
	return {"name": "%s %d" % [label, k + 1], "segs": [], "balls": [], "holes": [], "reacts": [],
		"waits": {}, "total_wait": 0.0, "look": job, "staff": job}


static func _seg(actor: Dictionary, t0: float, t1: float, anim: String, a: Vector2, b: Vector2,
		face: Vector2, thought: String = "") -> void:
	actor.segs.append({"t0": t0, "t1": t1, "anim": anim, "a": a, "b": b, "face": face, "thought": thought})


static func _build_paths(course) -> AStarGrid2D:
	var _astar := AStarGrid2D.new()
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
				# Hills are harder going: steeper cells cost more to cross.
				var steep: float = course.slope_at(Vector2(c) + Vector2(0.5, 0.5)).length()
				_astar.set_point_weight_scale(c, cost * (1.0 + steep * HILL_WALK_COST))
	return _astar


## Walks from a to b along the cheapest route (paths, around water and buildings).
static func _walk(_astar: AStarGrid2D, actor: Dictionary, a: Vector2, b: Vector2, t: float) -> float:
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
		var dur := p.distance_to(q) / (WALK_SPEED * _speed)
		if dur <= 0.0:
			continue
		_seg(actor, t, t + dur, "walk", p, q, q - p)
		t += dur
	return t
