## Builds a career site's starting land from its terrain settings (sites.gd):
## noise hills, patches of trees and sand, ponds, a river, a coast or a sunken
## pit. The same seed always gives the same land.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")

## Fills course with fresh land for site (one empty hole, no buildings).
static func generate(course, site: Dictionary) -> void:
	var t: Dictionary = site.terrain
	var W: int = course.W
	var H: int = course.H
	var rng := RandomNumberGenerator.new()
	rng.seed = int(site.seed)
	course.clear()

	# --- Heights: smooth noise, shaped by coast / pit, then made walkable. ----
	var hills := int(t.get("hills", 0))
	var noise := FastNoiseLite.new()
	noise.seed = int(site.seed)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / maxf(4.0, float(t.get("hill_scale", 16.0)))
	noise.fractal_octaves = 3
	var coast: String = t.get("coast", "")
	var pit: bool = t.get("pit", false)
	var hv := PackedInt32Array()
	hv.resize((W + 1) * (H + 1))
	for y in H + 1:
		for x in W + 1:
			var n := (noise.get_noise_2d(x, y) + 1.0) * 0.5 # 0..1
			var h := n * hills
			if coast != "":
				# Land climbs away from the sea.
				var d := _coast_distance(coast, x, y, W, H) / float(W if coast == "east" else H)
				h = h * 0.5 + clampf(d * 2.2, 0.0, 1.0) * hills * 0.7
			if pit:
				var c := Vector2(W * 0.5, H * 0.5)
				var r := Vector2((x - c.x) / (W * 0.3), (y - c.y) / (H * 0.3)).length()
				h = h * 0.4 + (0.0 if r < 1.0 else 8.0)
			hv[y * (W + 1) + x] = clampi(roundi(h), 0, course.MAX_HEIGHT)
	_walkable(hv, W + 1, H + 1)
	for i in hv.size():
		course.heights[i] = hv[i]

	# --- Ground cover: trees and sand from their own noise. ----------------
	var tree_share := float(t.get("trees", 0.0))
	var sand_share := float(t.get("sand", 0.0))
	var tree_noise := FastNoiseLite.new()
	tree_noise.seed = int(site.seed) + 7
	tree_noise.frequency = 0.09
	var sand_noise := FastNoiseLite.new()
	sand_noise.seed = int(site.seed) + 13
	sand_noise.frequency = 0.07
	var tree_cut := _cutoff(tree_noise, W, H, tree_share)
	var sand_cut := _cutoff(sand_noise, W, H, sand_share)
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if tree_share > 0.0 and tree_noise.get_noise_2d(x, y) > tree_cut:
				course.tiles[y * W + x] = T.TREES
			elif sand_share > 0.0 and sand_noise.get_noise_2d(x, y) > sand_cut:
				course.tiles[y * W + x] = T.SAND

	# --- Water. ------------------------------------------------------------
	if coast != "":
		for y in H:
			for x in W:
				if _coast_distance(coast, x + 0.5, y + 0.5, W, H) < 3.0 + 1.5 * sin(float(x + y) * 0.35):
					course.tiles[y * W + x] = T.WATER
				elif _coast_distance(coast, x + 0.5, y + 0.5, W, H) < 6.0 and course.tiles[y * W + x] != T.WATER:
					course.tiles[y * W + x] = T.SAND # beach
	if t.get("river", false):
		var pts: Array = []
		var yy := rng.randf_range(H * 0.3, H * 0.7)
		for i in 9:
			pts.append(Vector2(W * i / 8.0, yy))
			yy = clampf(yy + rng.randf_range(-5.0, 5.0), 4.0, H - 4.0)
		course._paint_path(pts, 1.2, T.WATER)
	var ponds: Array = t.get("ponds", [0, 0.0])
	for i in int(ponds[0]):
		var r := float(ponds[1]) * rng.randf_range(0.8, 1.2)
		var at := Vector2(rng.randf_range(r + 2, W - r - 2), rng.randf_range(r + 2, H - r - 2))
		if pit and i == 0:
			at = Vector2(W * 0.5, H * 0.5)
		course._paint_disc(at, r, T.WATER)
	course._level_water()
	course.holes = [course._empty_hole()]
	course.current = 0
	course.changed.emit()


## Distance in tiles from the sea edge.
static func _coast_distance(coast: String, x: float, y: float, W: int, H: int) -> float:
	match coast:
		"south":
			return H - y
		"east":
			return W - x
		"north":
			return y
		"west":
			return x
	return 999.0


## The noise value above which `share` of the map lies.
static func _cutoff(noise: FastNoiseLite, W: int, H: int, share: float) -> float:
	if share <= 0.0:
		return 2.0
	var vals: Array = []
	for y in range(0, H, 2):
		for x in range(0, W, 2):
			vals.append(noise.get_noise_2d(x, y))
	vals.sort()
	return vals[clampi(int((1.0 - share) * vals.size()), 0, vals.size() - 1)]


## Lowers peaks until no two neighbouring vertices differ by more than one step
## (a forward and a backward sweep, repeated until nothing changes).
static func _walkable(h: PackedInt32Array, w: int, hh: int) -> void:
	var moved := true
	while moved:
		moved = false
		for y in hh:
			for x in w:
				var i := y * w + x
				var lim := h[i]
				if x > 0:
					lim = mini(lim, h[i - 1] + 1)
				if y > 0:
					lim = mini(lim, h[i - w] + 1)
				if lim < h[i]:
					h[i] = lim
					moved = true
		for y in range(hh - 1, -1, -1):
			for x in range(w - 1, -1, -1):
				var i := y * w + x
				var lim := h[i]
				if x < w - 1:
					lim = mini(lim, h[i + 1] + 1)
				if y < hh - 1:
					lim = mini(lim, h[i + w] + 1)
				if lim < h[i]:
					h[i] = lim
					moved = true
