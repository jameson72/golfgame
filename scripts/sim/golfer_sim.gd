## Simulates one golfer playing the course's hole. Pure logic, no drawing, so it
## can run instantly for many golfers or be replayed shot by shot with animation.
## All tuning numbers here are first-pass GUESSES.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")

const MAX_STROKES := 10 # golfer picks up after this many
const TEE_CARRY := 26.0 # tiles (260 yds) with a driver, for an expert
## Share of the flight at each end where the ball is below treetop height. GUESS
const LOW_FLIGHT := 0.12
## Chance a ball that meets a tree is stopped by it. GUESS
const TREE_HIT_CHANCE := 0.6
## How much the golfer dislikes a line through low trees (same units as AVOID x5). GUESS
const TREE_LINE_AVOID := 30.0
## Chance of a mishit on a full shot, for a beginner and an expert. GUESS
const MISHIT_BEGINNER := 0.18
const MISHIT_EXPERT := 0.01
## Putt make chance multiplier, beginner to expert. GUESS
const PUTT_SKILL_MIN := 0.7
const PUTT_SKILL_MAX := 1.05
## Hills. A landed ball's roll bends downhill by ROLL_PULL per step of slope and
## runs ROLL_SLOPE longer per step downhill (shorter uphill). Putts across a slope
## break: each step of side slope per tile cuts the chance by PUTT_BREAK, and a
## missed putt drifts downhill. All GUESSES.
const ROLL_PULL := 0.35
const ROLL_SLOPE := 0.6
const PUTT_BREAK := 0.45
const PUTT_DRIFT := 0.5
const FAIRWAY_CARRY := 21.0 # tiles (210 yds) longest club off the deck, for an expert

## 0 = beginner, 1 = expert.
var skill := 0.5
## How well kept the hole being played is, 0 to 1 (read from the hole in play()).
## Worn, bumpy greens make putts harder. GUESS
var condition := 1.0


## Returns {strokes, par, holed, shots: Array[Dictionary]}.
## Each shot: {from, land, rest, kind ("full"/"putt"), club, lie, outcome, yards, holed, penalty}.
func play(course, rng: RandomNumberGenerator) -> Dictionary:
	var cup: Vector2 = course.cell_center(course.cup)
	var pos: Vector2 = course.cell_center(course.tee)
	var strokes := 0
	var shots: Array = []
	var holed := false
	condition = clampf(float(course.holes[course.current].get("condition", 100.0)) / 100.0, 0.0, 1.0) \
		if course.current < course.holes.size() else 1.0

	while strokes < MAX_STROKES:
		var on_tee := shots.is_empty()
		var lie: int = course.play_at(pos)
		if lie == T.WATER:
			# Should not happen, but never make a golfer play out of water.
			pos = _drop_from_water(course, pos, course.cell_center(course.tee))
			lie = course.play_at(pos)
		var d := pos.distance_to(cup)
		var shot: Dictionary
		if not on_tee and (lie == T.GREEN or (lie == T.FAIRWAY and d < 1.5)):
			shot = _putt(course, pos, cup, lie, rng)
		else:
			shot = _full_shot(course, pos, cup, lie, on_tee, rng)
		strokes += 1 + int(shot.penalty)
		shots.append(shot)
		pos = shot.rest
		if shot.holed:
			holed = true
			break

	return {"strokes": strokes, "par": course.par(), "holed": holed, "shots": shots}


func _putt(course, pos: Vector2, cup: Vector2, lie: int, rng: RandomNumberGenerator) -> Dictionary:
	var d_ft: float = pos.distance_to(cup) * course.YARDS_PER_TILE * 3.0
	var p := 1.0 / (1.0 + pow(d_ft / 9.0, 2.0))
	p = clampf(p * lerpf(PUTT_SKILL_MIN, PUTT_SKILL_MAX, skill) * lerpf(0.75, 1.0, condition), 0.0, 0.99)
	var line := (cup - pos).normalized()
	var slope: Vector2 = course.slope_at(cup)
	if line != Vector2.ZERO:
		# Breaking putts (slope across the line) are harder to hole.
		p *= clampf(1.0 - absf(slope.cross(line)) * PUTT_BREAK, 0.4, 1.0)
	if d_ft < 1.0:
		p = 1.0
	var shot := {
		"from": pos, "land": pos, "rest": cup, "kind": "putt", "club": "Putter",
		"lie": T.NAMES[lie], "outcome": "", "yards": 0, "holed": false, "penalty": 0,
		"feet": roundi(d_ft),
	}
	if rng.randf() < p:
		shot.holed = true
		shot.outcome = "Holed"
		return shot
	var miss_ft := maxf(0.8, d_ft * rng.randf_range(0.03, 0.12) * lerpf(1.2, 0.8, skill) * lerpf(1.5, 1.0, condition)) # GUESS
	var past := 1.0 if rng.randf() < 0.6 else -1.0
	var rest := cup + line.rotated(rng.randf_range(-0.6, 0.6)) * past * (miss_ft / 30.0)
	# A miss on a slope keeps trickling downhill.
	rest -= slope.limit_length(1.0) * PUTT_DRIFT * (miss_ft / 30.0)
	var rest_lie: int = course.play_at(rest)
	if rest_lie == -1 or rest_lie == T.WATER:
		rest = cup - line * (miss_ft / 30.0)
	shot.rest = rest
	shot.outcome = "Missed, %d ft left" % roundi(rest.distance_to(cup) * 30.0)
	return shot


func _full_shot(course, pos: Vector2, cup: Vector2, lie: int, on_tee: bool, rng: RandomNumberGenerator) -> Dictionary:
	var lie_spread: float = 1.0 if on_tee else T.LIE_SPREAD[lie]
	var max_carry: float = TEE_CARRY if on_tee else FAIRWAY_CARRY * T.LIE_DISTANCE[lie]
	max_carry *= lerpf(0.8, 1.0, skill) # beginners hit about 20% shorter
	var spread_deg := lerpf(8.0, 2.5, skill) * lie_spread
	var dist_sd := lerpf(0.10, 0.035, skill) * lie_spread

	var target := choose_target(course, pos, cup, max_carry, spread_deg)
	var aim := target - pos
	var planned := aim.length()
	var dir := aim.normalized().rotated(deg_to_rad(rng.randfn(0.0, spread_deg)))
	# Hills: the golfer swings for the distance the shot plays (longer uphill),
	# and the ball comes down that much shorter on the flat map.
	var climb := climb(course, pos, target)
	var carry := maxf(0.2, (planned + climb) * (1.0 + rng.randfn(0.0, dist_sd)) - climb)
	# GUESS: weaker golfers sometimes mishit (top or chunk) and the ball goes nowhere near.
	var mishit := rng.randf() < lerpf(MISHIT_BEGINNER, MISHIT_EXPERT, skill)
	if mishit:
		carry *= rng.randf_range(0.3, 0.6)
		dir = dir.rotated(deg_to_rad(rng.randfn(0.0, spread_deg)))
	var shot := {
		"from": pos, "land": pos, "rest": pos, "kind": "full",
		"club": club_name(planned * course.YARDS_PER_TILE, on_tee),
		"lie": "Tee" if on_tee else T.NAMES[lie], "outcome": "",
		"yards": 0, "holed": false, "penalty": 0,
		"mishit": mishit, "tree_hit": false,
	}
	return resolve_flight(course, pos, cup, dir, carry, shot, rng)


## Flies a struck ball and settles it: trees, buildings, out of bounds, water and
## the roll out. Shared by the simulated golfers and the player's own shots, so
## both obey the same physics. dir: unit direction, carry: tiles on the flat map.
## Fills in land, rest, yards, holed, penalty, tree_hit and outcome of shot.
func resolve_flight(course, pos: Vector2, cup: Vector2, dir: Vector2, carry: float,
		shot: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var land := pos + dir * carry
	shot.land = land
	shot.rest = land
	shot.yards = roundi(carry * course.YARDS_PER_TILE)

	# Trees near the start or end of the flight, where the ball is low, can stop it.
	var hit := tree_hit(course, pos, land)
	if hit != Vector2(-1, -1) and rng.randf() < TREE_HIT_CHANCE:
		var back := (pos - hit).normalized()
		land = hit + back * rng.randf_range(0.2, 1.0)
		shot.land = land
		shot.rest = land
		shot.yards = roundi(pos.distance_to(land) * course.YARDS_PER_TILE)
		shot.tree_hit = true

	# A ball can't stay on a building: it drops just in front of it, towards the golfer.
	if _in_building(course, land):
		land = _out_of_building(course, land, pos)
		shot.land = land
		shot.rest = land

	var land_lie: int = course.play_at(land)
	if land_lie == -1:
		shot.penalty = 1
		shot.rest = pos # replay from the same spot
		shot.outcome = "Out of bounds, +1"
		return shot
	if land_lie == T.WATER:
		shot.penalty = 1
		shot.rest = _drop_from_water(course, land, pos)
		shot.outcome = "Water, +1"
		return shot

	var settled := roll_out(course, land, dir, carry, cup)
	shot.rest = settled.rest
	shot.holed = settled.holed
	if shot.holed:
		shot.outcome = "Holed out!"
	else:
		shot.outcome = T.NAMES[course.play_at(shot.rest)]
		if shot.tree_hit:
			shot.outcome = "Hit a tree, " + shot.outcome.to_lower()
	return shot


## Rolls a ball out from where it landed, stopping early in sand, trees, water
## edge or the map edge. On a slope the ball is pulled downhill and runs further
## downhill, less uphill. Returns {rest, holed}.
func roll_out(course, land: Vector2, dir: Vector2, carry: float, cup: Vector2) -> Dictionary:
	var land_lie: int = course.play_at(land)
	if land_lie < 0 or land_lie == T.WATER:
		return {"rest": land, "holed": false}
	var slope: Vector2 = course.slope_at(land)
	var roll_dir := (dir - slope * ROLL_PULL).normalized()
	var roll: float = carry * T.ROLL[land_lie] * clampf(1.0 - slope.dot(roll_dir) * ROLL_SLOPE, 0.3, 2.5)
	var rest := land
	var step := 0.2
	var travelled := 0.0
	while travelled < roll:
		var nxt := rest + roll_dir * minf(step, roll - travelled)
		var t: int = course.play_at(nxt)
		if t == -1 or t == T.WATER or _in_building(course, nxt):
			break
		rest = nxt
		travelled += step
		if rest.distance_to(cup) < 0.12:
			return {"rest": cup, "holed": true}
		if t == T.SAND or t == T.TREES:
			break
	if rest.distance_to(cup) < 0.12:
		return {"rest": cup, "holed": true}
	return {"rest": rest, "holed": false}


## Extra tiles a shot from a to b plays because of the climb (negative downhill).
static func climb(course, a: Vector2, b: Vector2) -> float:
	return course.elevation_yards(a, b) / course.YARDS_PER_TILE


## Picks where to aim: the spot that leaves the least distance to the cup,
## plus a cost for the terrain likely to be hit given the golfer's spread.
func choose_target(course, pos: Vector2, cup: Vector2, max_carry: float, spread_deg: float) -> Vector2:
	var to_cup := cup - pos
	var d := to_cup.length()
	var base := to_cup.angle()
	var candidates: Array[Vector2] = []
	if d + climb(course, pos, cup) <= max_carry:
		candidates.append(cup)
	for ai in range(-9, 10):
		var a := base + deg_to_rad(ai * 5.0)
		for di in range(1, 11):
			var dist := max_carry * (0.25 + 0.75 * di / 10.0)
			if dist > d + 1.5:
				continue
			var c := pos + Vector2.from_angle(a) * dist
			if dist + climb(course, pos, c) > max_carry * 1.02:
				continue # too far once the climb is counted
			candidates.append(c)

	var best := pos + to_cup.normalized() * minf(d, max_carry)
	var best_score := INF
	for c in candidates:
		var r := maxf(0.4, pos.distance_to(c) * tan(deg_to_rad(spread_deg)))
		var risk := 0.0
		for o in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
			risk += _avoid_at(course, c + o)
		if tree_hit(course, pos, c) != Vector2(-1, -1):
			risk += TREE_LINE_AVOID
		var score := c.distance_to(cup) + risk / 5.0
		if score < best_score:
			best_score = score
			best = c
	return best


## First tree the ball passes while it is low (near the start or the end of the
## flight), or (-1, -1). The golfer's own spot and the tile around it don't count,
## so a ball in the trees can be played out.
func tree_hit(course, from: Vector2, to: Vector2) -> Vector2:
	var d := from.distance_to(to)
	if d < 0.5:
		return Vector2(-1, -1)
	var steps := int(d / 0.25)
	# Only the low parts of the flight: the start and the end.
	var low := floori(LOW_FLIGHT * steps)
	var high := ceili((1.0 - LOW_FLIGHT) * steps)
	var idx: Array = range(1, mini(low, steps) + 1) + range(maxi(high, low + 1), steps + 1)
	for i in idx:
		var u := float(i) / steps
		var p := from.lerp(to, u)
		if p.distance_to(from) < 1.2:
			continue
		if course.play_at(p) == T.TREES:
			return p
	return Vector2(-1, -1)


func _in_building(course, p: Vector2) -> bool:
	return course.building_at(Vector2i(floori(p.x), floori(p.y))) != -1


## Walks back from p towards from until outside any building.
func _out_of_building(course, p: Vector2, from: Vector2) -> Vector2:
	var back := (from - p).normalized()
	if back == Vector2.ZERO:
		back = Vector2(0, 1)
	var q := p
	for i in 80:
		if not _in_building(course, q) and course.play_at(q) != -1:
			return q
		q += back * 0.25
	return from


func _avoid_at(course, p: Vector2) -> float:
	var t: int = course.play_at(p)
	if t == -1:
		return T.OUT_OF_BOUNDS_AVOID
	return T.AVOID[t]


func _drop_from_water(course, land: Vector2, from: Vector2) -> Vector2:
	var back := (from - land).normalized()
	if back == Vector2.ZERO:
		# Nowhere to walk back to (e.g. a tee in water): look outward for dry land.
		for r in range(1, 40):
			for k in 16:
				var q := land + Vector2.from_angle(TAU * k / 16.0) * r * 0.5
				var tq: int = course.play_at(q)
				if tq != T.WATER and tq != -1 and not _in_building(course, q):
					return q
		return from
	var p := land
	for i in 200:
		p += back * 0.25
		var t: int = course.play_at(p)
		if t != T.WATER and t != -1 and not _in_building(course, p):
			# Step a little further onto dry ground, but only if that spot is dry too.
			var q := p + back * 0.3
			var tq: int = course.play_at(q)
			if tq != T.WATER and tq != -1 and not _in_building(course, q):
				return q
			return p
	return from


static func club_name(yards: float, on_tee: bool) -> String:
	if on_tee and yards >= 220.0:
		return "Driver"
	if yards >= 200.0:
		return "3 Wood"
	if yards >= 170.0:
		return "5 Iron"
	if yards >= 140.0:
		return "7 Iron"
	if yards >= 110.0:
		return "9 Iron"
	if yards >= 45.0:
		return "Wedge"
	return "Chip"


static func score_name(strokes: int, par: int) -> String:
	if strokes == 1:
		return "Hole in one!"
	match strokes - par:
		-3: return "Albatross"
		-2: return "Eagle"
		-1: return "Birdie"
		0: return "Par"
		1: return "Bogey"
		2: return "Double bogey"
		3: return "Triple bogey"
	return "%+d" % (strokes - par)
