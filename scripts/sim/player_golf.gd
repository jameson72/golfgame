## The player's own golfer: clubs, the pros to choose from, and turning a swing
## (aim, club, power and timing) into a shot. Full shots go through the same
## flight and roll code as the simulated golfers (golfer_sim.gd resolve_flight),
## so a player's ball and an AI golfer's ball behave the same. Putts roll for
## real across the green's slope, so the player reads the break.
## Pure logic, no drawing. Numbers marked GUESS are first-pass tuning.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")
const GolferSim = preload("res://scripts/sim/golfer_sim.gd")

## Full-power carry in tiles (10 yds) for a golfer with power 1.0. GUESS
const CLUBS: Array = [
	{"name": "Driver", "carry": 25.0, "loft": 0.22},
	{"name": "3 Wood", "carry": 22.0, "loft": 0.25},
	{"name": "5 Iron", "carry": 18.5, "loft": 0.3},
	{"name": "7 Iron", "carry": 15.5, "loft": 0.34},
	{"name": "9 Iron", "carry": 12.5, "loft": 0.38},
	{"name": "Wedge", "carry": 9.5, "loft": 0.42},
	{"name": "Chipper", "carry": 5.0, "loft": 0.3},
	{"name": "Putter", "carry": 0.0, "loft": 0.0},
]
const PUTTER := 7
const DRIVER := 0
## A driver off the ground (not a tee) goes shorter and wilder. GUESS
const DRIVER_DECK_DISTANCE := 0.85
const DRIVER_DECK_SPREAD := 1.4

## The pros the player can take out. Stats are 0..1. Original characters.
const PROS: Array = [
	{"id": "rosa", "name": "Rosa Quill", "character": "golfer_b", "power": 0.95, "accuracy": 0.45, "putting": 0.5,
		"blurb": "Hits it a mile. Doesn't always know where."},
	{"id": "walt", "name": "Walt Brindle", "character": "golfer_c", "power": 0.55, "accuracy": 0.9, "putting": 0.55,
		"blurb": "Fairways and greens, every time. Short off the tee."},
	{"id": "june", "name": "June Marlowe", "character": "golfer_d", "power": 0.7, "accuracy": 0.65, "putting": 0.9,
		"blurb": "A magician on the greens. Solid elsewhere."},
]

## Swing meter: power above 1.0 is an overswing, longer but wilder. GUESS
const OVERSWING_MAX := 1.1
const OVERSWING_SPREAD := 25.0 # extra degrees of scatter per 1.0 of overswing
## Degrees the ball curves off line at the worst timing (accuracy error 1). GUESS
const TIMING_CURVE := 14.0
## Timing error beyond this is a mishit (topped or chunked). GUESS
const MISHIT_TIMING := 0.85

## Putting, in tiles and seconds. GUESS. The ball slows by ROLL_DECEL[lie] and is
## pulled downhill by SLOPE_PULL per step of slope per tile.
const PUTT_DECEL: Array = [5.0, 1.8, 1.0, 12.0, 30.0, 8.0, 1.4]
const SLOPE_PULL := 0.6
const CUP_RADIUS := 0.08 # about 2.4 ft: generous, for fun
const CAPTURE_SPEED := 0.6 # faster than this and the ball lips out
## A slow ball is caught from further out: the cup's pull grows to this much
## wider as the ball's speed drops to nothing. GUESS
const CUP_SLOW_BONUS := 0.7
## The power mark aims a putt to die this far past the cup, so a putt struck at
## the mark has pace to drop. Tiles. GUESS
const PUTT_PAST := 0.06
const PUTT_DT := 1.0 / 60.0
const PUTT_MAX_TIME := 12.0
## The putter's full-power distance scales with how far away the aim is, so
## short and long putts both use the whole meter. Tiles. GUESS
const PUTT_SCALE_MIN := 1.0
const PUTT_SCALE_MAX := 6.0
const PUTT_SCALE_FACTOR := 1.5

var pro: Dictionary = PROS[0]
var _sim = GolferSim.new()


func _init(p: Dictionary = {}) -> void:
	if not p.is_empty():
		pro = p


## Lie name the ball sits on (Tee on the first stroke).
static func lie_at(course, pos: Vector2, on_tee: bool) -> int:
	if on_tee:
		return T.FAIRWAY
	return course.play_at(pos)


## Full-power carry in tiles (as it plays, ignoring the climb) for club c here.
func max_carry(course, pos: Vector2, c: int, on_tee: bool) -> float:
	if c == PUTTER:
		return 0.0
	var lie := lie_at(course, pos, on_tee)
	var d: float = CLUBS[c].carry * lerpf(0.85, 1.05, pro.power)
	if not on_tee:
		d *= T.LIE_DISTANCE[lie]
		if c == DRIVER:
			d *= DRIVER_DECK_DISTANCE
	return d


## Base scatter in degrees for this club and lie.
func spread_deg(course, pos: Vector2, c: int, on_tee: bool) -> float:
	var lie := lie_at(course, pos, on_tee)
	var s: float = lerpf(5.0, 1.5, pro.accuracy) * (1.0 if on_tee else T.LIE_SPREAD[lie])
	if c == DRIVER and not on_tee:
		s *= DRIVER_DECK_SPREAD
	return s


## The club a caddie would hand over for a target this many tiles away (as it plays).
func suggest_club(course, pos: Vector2, target: Vector2, on_tee: bool) -> int:
	var lie := lie_at(course, pos, on_tee)
	if not on_tee and lie == T.GREEN:
		return PUTTER
	var plays := pos.distance_to(target) + GolferSim.climb(course, pos, target)
	var best := DRIVER if on_tee else 1
	for c in range(CLUBS.size() - 2, -1, -1): # shortest first, putter skipped
		if c == DRIVER and not on_tee:
			continue
		if max_carry(course, pos, c, on_tee) >= plays:
			return c
	return best


## Flat-map carry for a shot that plays `plays` tiles along dir: uphill shots come
## down short, downhill ones carry further (same rule as the simulated golfers).
static func flat_carry(course, pos: Vector2, dir: Vector2, plays: float) -> float:
	var d := plays
	for i in 4:
		d = maxf(0.2, plays - GolferSim.climb(course, pos, pos + dir * d))
	return d


## Power (0..1) needed for club c to land at target. May be above 1 (out of range).
func power_for(course, pos: Vector2, target: Vector2, c: int, on_tee: bool) -> float:
	if c == PUTTER:
		return putt_power_for(pos, target)
	var mc := max_carry(course, pos, c, on_tee)
	if mc <= 0.0:
		return 1.0
	var plays := pos.distance_to(target) + GolferSim.climb(course, pos, target)
	return maxf(0.05, plays / mc)


## What a perfect swing at this power would do: {land, rest, holed, lie, spread_r,
## out_of_range, trees}. No randomness, for the aiming preview.
func preview(course, pos: Vector2, cup: Vector2, target: Vector2, c: int, power: float, on_tee: bool) -> Dictionary:
	var dir := (target - pos).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(1, 0)
	var plays := max_carry(course, pos, c, on_tee) * minf(power, OVERSWING_MAX)
	var carry := flat_carry(course, pos, dir, plays)
	var land := pos + dir * carry
	var land_lie: int = course.play_at(land)
	var r := {"land": land, "rest": land, "holed": false, "lie": land_lie,
		"spread_r": maxf(0.3, carry * tan(deg_to_rad(spread_deg(course, pos, c, on_tee) * 1.5))),
		"trees": _sim.tree_hit(course, pos, land) != Vector2(-1, -1)}
	if land_lie >= 0 and land_lie != T.WATER and course.building_at(Vector2i(floori(land.x), floori(land.y))) == -1:
		var settled: Dictionary = _sim.roll_out(course, land, dir, carry, cup)
		r.rest = settled.rest
		r.holed = settled.holed
	return r


## Strike a full shot. power: 0..OVERSWING_MAX from the meter; timing: -1..1 from
## the meter (0 is perfect, + pushes right of the aim, - pulls left).
func full_shot(course, pos: Vector2, cup: Vector2, target: Vector2, c: int, power: float, timing: float,
		on_tee: bool, rng: RandomNumberGenerator) -> Dictionary:
	var lie := lie_at(course, pos, on_tee)
	var lie_spread: float = 1.0 if on_tee else T.LIE_SPREAD[lie]
	var aim := (target - pos).normalized()
	if aim == Vector2.ZERO:
		aim = Vector2(1, 0)
	power = clampf(power, 0.02, OVERSWING_MAX)
	timing = clampf(timing, -1.0, 1.0)
	var scatter := spread_deg(course, pos, c, on_tee) * 0.5 + maxf(0.0, power - 1.0) * OVERSWING_SPREAD
	var curve := timing * TIMING_CURVE * lie_spread * lerpf(1.3, 0.8, pro.accuracy)
	var dir := aim.rotated(deg_to_rad(curve + rng.randfn(0.0, scatter)))
	var plays := max_carry(course, pos, c, on_tee) * power * (1.0 + rng.randfn(0.0, 0.025 * lie_spread))
	var mishit := absf(timing) > MISHIT_TIMING
	if mishit:
		plays *= rng.randf_range(0.35, 0.6)
	# Off-centre timing also costs a little distance.
	plays *= 1.0 - absf(timing) * 0.12
	var carry := flat_carry(course, pos, dir, plays)
	var shot := {
		"from": pos, "land": pos, "rest": pos, "kind": "full", "club": CLUBS[c].name,
		"lie": "Tee" if on_tee else T.NAMES[lie], "outcome": "", "yards": 0, "holed": false,
		"penalty": 0, "mishit": mishit, "tree_hit": false, "loft": CLUBS[c].loft,
	}
	return _sim.resolve_flight(course, pos, cup, dir, carry, shot, rng)


# --- Putting -----------------------------------------------------------------

## Full-power putt distance (on a flat green) for an aim this far away.
static func putt_scale(pos: Vector2, target: Vector2) -> float:
	return clampf(pos.distance_to(target) * PUTT_SCALE_FACTOR, PUTT_SCALE_MIN, PUTT_SCALE_MAX)


static func putt_power_for(pos: Vector2, target: Vector2) -> float:
	return (pos.distance_to(target) + PUTT_PAST) / putt_scale(pos, target)


## Rolls a putt. speed0 in tiles/s along dir. Returns {path: PackedVector2Array
## (one point per PUTT_DT), rest, holed}. Pure physics: slope pulls the ball
## downhill, the ground slows it, the cup catches it if slow enough.
static func roll_putt(course, from: Vector2, dir: Vector2, speed0: float, cup: Vector2) -> Dictionary:
	var p := from
	var v := dir.normalized() * speed0
	var path := PackedVector2Array([p])
	var t := 0.0
	while t < PUTT_MAX_TIME:
		var lie: int = course.play_at(p)
		if lie == -1 or lie == T.WATER:
			break
		var decel: float = PUTT_DECEL[lie]
		var pull: Vector2 = -course.slope_at(p) * SLOPE_PULL
		var speed := v.length()
		if speed < 0.04:
			# At rest unless the slope is steeper than the grass can hold.
			if pull.length() <= decel:
				break
			v = pull.normalized() * 0.05
			speed = 0.05
		var nv := v + (pull - v / speed * decel) * PUTT_DT
		# Friction can stop the ball but never push it backwards.
		if nv.dot(v) <= 0.0 and pull.length() <= decel:
			v = Vector2.ZERO
		else:
			v = nv
		var np := p + v * PUTT_DT
		# Did the ball pass over the cup slowly enough to drop? Slow balls are
		# caught from a little further out.
		var sp := v.length()
		var radius := CUP_RADIUS * (1.0 + CUP_SLOW_BONUS * clampf(1.0 - sp / CAPTURE_SPEED, 0.0, 1.0))
		if _seg_dist(p, np, cup) < radius and sp < CAPTURE_SPEED:
			path.append(cup)
			return {"path": path, "rest": cup, "holed": true}
		var nlie: int = course.play_at(np)
		if nlie == -1 or course.building_at(Vector2i(floori(np.x), floori(np.y))) != -1:
			break
		if nlie == T.WATER:
			p = np
			path.append(p)
			break
		p = np
		path.append(p)
		t += PUTT_DT
		if v == Vector2.ZERO:
			break
	return {"path": path, "rest": p, "holed": false}


static func _seg_dist(a: Vector2, b: Vector2, c: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-9:
		return a.distance_to(c)
	var u := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * u).distance_to(c)


## Starting speed so a putt would roll `dist` tiles on a flat green.
static func putt_speed(dist: float) -> float:
	return sqrt(2.0 * PUTT_DECEL[T.GREEN] * maxf(dist, 0.0))


## Strike a putt. power 0..OVERSWING_MAX of putt_scale; timing -1..1 pushes or pulls.
func putt(course, pos: Vector2, cup: Vector2, target: Vector2, power: float, timing: float,
		rng: RandomNumberGenerator) -> Dictionary:
	var aim := (target - pos).normalized()
	if aim == Vector2.ZERO:
		aim = (cup - pos).normalized()
	var skill_err: float = lerpf(1.5, 0.4, pro.putting)
	var dir := aim.rotated(deg_to_rad(clampf(timing, -1.0, 1.0) * 4.0 * skill_err + rng.randfn(0.0, 0.4 * skill_err)))
	var dist := putt_scale(pos, target) * clampf(power, 0.02, OVERSWING_MAX) * (1.0 + rng.randfn(0.0, 0.02 * skill_err))
	var lie: int = course.play_at(pos)
	var r := roll_putt(course, pos, dir, putt_speed(dist), cup)
	var shot := {
		"from": pos, "land": pos, "rest": r.rest, "kind": "putt", "club": "Putter",
		"lie": T.NAMES[lie] if lie >= 0 else "Rough", "outcome": "", "yards": 0, "holed": r.holed,
		"penalty": 0, "feet": roundi(pos.distance_to(cup) * 30.0), "path": r.path,
	}
	var rest_lie: int = course.play_at(r.rest)
	if r.holed:
		shot.outcome = "Holed"
	elif rest_lie == T.WATER or rest_lie == -1:
		shot.penalty = 1
		shot.rest = _sim._drop_from_water(course, r.rest, pos) if rest_lie == T.WATER else pos
		shot.outcome = "Rolled into the water, +1" if rest_lie == T.WATER else "Out of bounds, +1"
	else:
		shot.outcome = "%d ft left" % roundi(r.rest.distance_to(cup) * 30.0)
	return shot


## The caddie's read: an aim point (its direction is the line, its distance sets
## the power mark) that holes the putt on a perfect stroke, allowing for break.
## Falls back to the cup itself when nothing drops.
func caddie_putt_aim(course, pos: Vector2, cup: Vector2) -> Vector2:
	if pos.distance_to(cup) < 0.05:
		return cup
	# Roll a putt at the aim point, see where it passes the cup, and move the
	# aim by the miss. A few rounds of that settle on a line that drops.
	var aim := cup
	for i in 16:
		var r := roll_putt(course, pos, (aim - pos).normalized(),
			putt_speed(pos.distance_to(aim) + PUTT_PAST), cup)
		if r.holed:
			return aim
		var path: PackedVector2Array = r.path
		var closest := path[0]
		for q in path:
			if q.distance_to(cup) < closest.distance_to(cup):
				closest = q
		if closest.distance_to(cup) < CUP_RADIUS:
			# On line but racing past (often downhill): hit it softer.
			aim = pos + (aim - pos) * 0.88
		else:
			aim += (cup - closest) * 0.9
		if aim.distance_to(pos) < 0.05:
			return cup
	return aim


## The first part of a putt's line, for reading the break (a perfect stroke at power).
func putt_read(course, pos: Vector2, cup: Vector2, target: Vector2, power: float, share: float = 0.5) -> PackedVector2Array:
	var dist := putt_scale(pos, target) * power
	var r := roll_putt(course, pos, (target - pos).normalized(), putt_speed(dist), cup)
	var path: PackedVector2Array = r.path
	var n := maxi(2, int(path.size() * share))
	return path.slice(0, n)
