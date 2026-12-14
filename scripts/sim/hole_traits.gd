## Hole design traits: things a golfer would say about a hole's shape before
## playing it ("an island green", "a dogleg", "water to carry"). Worked out from
## the terrain, so they change as the player edits. Pure logic, no drawing.
##
## Each trait has an appeal per taste axis (challenge, scenery, length, easy).
## A golfer's taste times the appeal gives happiness points for that hole, so
## a pro enjoys an island green that a weekend duffer dreads. All GUESSES.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")

const TRAITS := {
	"island_green": {"name": "Island green", "blurb": "Water nearly all the way round the green.",
		"appeal": {"challenge": 1.0, "scenery": 0.8, "easy": -1.0}},
	"water_carry": {"name": "Water to carry", "blurb": "Water lies on the straight line from tee to cup.",
		"appeal": {"challenge": 0.6, "scenery": 0.5, "easy": -0.8}},
	"dogleg": {"name": "Dogleg", "blurb": "A par 4 or 5 whose fairway bends, so the straight line to the cup is mostly off it.",
		"appeal": {"challenge": 0.5, "scenery": 0.2, "easy": -0.2}},
	"guarded_green": {"name": "Bunkered green", "blurb": "Sand hugs the green.",
		"appeal": {"challenge": 0.4, "easy": -0.3}},
	"tree_lined": {"name": "Tree-lined", "blurb": "Woods along both sides of the hole.",
		"appeal": {"challenge": 0.3, "scenery": 0.8}},
	"risk_reward": {"name": "Risk and reward", "blurb": "A par 5 short enough to reach in two, with trouble by the green.",
		"appeal": {"challenge": 0.8, "length": 0.3, "easy": -0.2}},
	"elevated_tee": {"name": "Elevated tee", "blurb": "The tee sits well above the green: a view, and the ball flies further.",
		"appeal": {"scenery": 0.8, "easy": 0.3}},
	"uphill": {"name": "Uphill", "blurb": "The green sits well above the tee, so the hole plays long.",
		"appeal": {"challenge": 0.5, "length": 0.4, "easy": -0.5}},
	"sloping_green": {"name": "Sloping green", "blurb": "The green tilts, so putts break.",
		"appeal": {"challenge": 0.6, "easy": -0.6}},
	"wide_open": {"name": "Wide open", "blurb": "No water, sand or trees near the line of play.",
		"appeal": {"challenge": -0.6, "scenery": -0.4, "easy": 0.8}},
}
## Points per trait for a perfect taste match (taste 1.0 x appeal 1.0). GUESS
const PTS_PER_TRAIT := 2.5
## Island green: share of the green's edge that must be water. GUESS
const ISLAND_SHARE := 0.6
## Dogleg: share of samples on the tee-to-cup line that are fairway or green
## must be below this (and the hole needs a real fairway). GUESS
const DOGLEG_ON_FAIRWAY := 0.45
## Tree-lined: woods cells within this many tiles each side of the line. GUESS
const TREE_BAND := 3.0
const TREE_MIN_EACH_SIDE := 6
## Risk and reward: par 5s up to this many yards. GUESS
const RISK_REWARD_MAX_YARDS := 500
## Elevated tee / uphill: this many steps of height between tee and cup. GUESS
const ELEVATION_STEPS := 2.0
## Sloping green: side slope at the cup of at least this many steps per tile. GUESS
const GREEN_SLOPE := 0.4


## Trait ids for hole i, in TRAITS order. [] if the hole isn't ready.
static func traits_of(course, i: int) -> Array:
	if i < 0 or i >= course.holes.size() or not course.hole_ready(i):
		return []
	var tee: Vector2 = course.cell_center(course.holes[i].tee)
	var cup: Vector2 = course.cell_center(course.holes[i].cup)
	var out: Array = []
	var edge := _green_edge(course, course.holes[i].cup)
	var water_edge := 0
	var sand_edge := 0
	for t in edge:
		if t == T.WATER:
			water_edge += 1
		elif t == T.SAND:
			sand_edge += 1
	var green_trouble := sand_edge >= 2 or water_edge >= 2
	if edge.size() > 0 and float(water_edge) / edge.size() >= ISLAND_SHARE:
		out.append("island_green")

	# Walk the straight line from tee to cup.
	var steps := maxi(4, ceili(tee.distance_to(cup) * 2.0))
	var water_on_line := false
	var on_fairway := 0
	var counted := 0
	for s in range(1, steps):
		var p := tee.lerp(cup, float(s) / steps)
		var t: int = course.get_at(p)
		if t == T.WATER:
			water_on_line = true
		# Ignore the first few yards off the tee and the green itself.
		if p.distance_to(tee) > 3.0 and t != T.GREEN:
			counted += 1
			if t == T.FAIRWAY:
				on_fairway += 1
	if water_on_line and not out.has("island_green"):
		out.append("water_carry")
	var has_fairway := _fairway_near(course, tee, cup) >= 10
	if course.par_of(i) >= 4 and has_fairway and counted >= 6 and float(on_fairway) / counted < DOGLEG_ON_FAIRWAY:
		out.append("dogleg")
	if sand_edge >= 2:
		out.append("guarded_green")

	# Woods on both sides of the line.
	var left := 0
	var right := 0
	var trouble_near := water_on_line or water_edge > 0 or sand_edge > 0
	var dir := (cup - tee).normalized()
	var x0 := maxi(0, floori(minf(tee.x, cup.x) - TREE_BAND))
	var x1 := mini(course.W - 1, ceili(maxf(tee.x, cup.x) + TREE_BAND))
	var y0 := maxi(0, floori(minf(tee.y, cup.y) - TREE_BAND))
	var y1 := mini(course.H - 1, ceili(maxf(tee.y, cup.y) + TREE_BAND))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var closest := Geometry2D.get_closest_point_to_segment(p, tee, cup)
			if p.distance_to(closest) > TREE_BAND:
				continue
			var t: int = course.get_cell(Vector2i(x, y))
			if t == T.TREES:
				if dir.cross(p - tee) < 0.0:
					left += 1
				else:
					right += 1
			elif t == T.SAND or t == T.WATER:
				trouble_near = true
	if left >= TREE_MIN_EACH_SIDE and right >= TREE_MIN_EACH_SIDE:
		out.append("tree_lined")
	if course.par_of(i) == 5 and course.hole_yards_of(i) <= RISK_REWARD_MAX_YARDS and green_trouble:
		out.append("risk_reward")
	var rise: float = course.height_at(cup) - course.height_at(tee)
	if rise <= -ELEVATION_STEPS:
		out.append("elevated_tee")
	elif rise >= ELEVATION_STEPS:
		out.append("uphill")
	if course.slope_at(cup).length() >= GREEN_SLOPE:
		out.append("sloping_green")
	if not trouble_near and left + right < TREE_MIN_EACH_SIDE and absf(rise) < ELEVATION_STEPS:
		out.append("wide_open")
	# Keep TRAITS order so lists read the same way everywhere.
	var ordered: Array = []
	for id in TRAITS:
		if out.has(id):
			ordered.append(id)
	return ordered


## Happiness points a golfer with this taste gets from these traits.
static func points_for(traits: Array, taste: Dictionary) -> float:
	var pts := 0.0
	for id in traits:
		var appeal: Dictionary = TRAITS[id].appeal
		for axis in appeal:
			pts += float(taste.get(axis, 0.0)) * appeal[axis]
	return pts * PTS_PER_TRAIT


static func names(traits: Array) -> Array:
	var out: Array = []
	for id in traits:
		out.append(TRAITS[id].name)
	return out


## Terrain of every cell touching the green that holds the cup (not green itself).
static func _green_edge(course, cup: Vector2i) -> Array:
	var out: Array = []
	if course.get_cell(cup) != T.GREEN:
		return out
	var seen := {cup: true}
	var edge_seen := {}
	var todo: Array = [cup]
	while not todo.is_empty() and seen.size() < 400:
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or edge_seen.has(n):
				continue
			if not course.in_bounds(n):
				continue
			var t: int = course.get_cell(n)
			if t == T.GREEN:
				seen[n] = true
				todo.append(n)
			else:
				edge_seen[n] = true
				out.append(t)
	return out


static func _fairway_near(course, a: Vector2, b: Vector2) -> int:
	var n := 0
	var x0 := maxi(0, floori(minf(a.x, b.x) - 8.0))
	var x1 := mini(course.W - 1, ceili(maxf(a.x, b.x) + 8.0))
	var y0 := maxi(0, floori(minf(a.y, b.y) - 8.0))
	var y1 := mini(course.H - 1, ceili(maxf(a.y, b.y) + 8.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if course.get_cell(Vector2i(x, y)) == T.FAIRWAY:
				n += 1
	return n
