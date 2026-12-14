## The course: a grid of terrain tiles plus a list of holes (tee and cup each).
## Pure data and rules, no drawing. Positions used by the simulation are in tile
## units (floats); (0.5, 0.5) is the center of the top-left tile.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")

const W := 64
const H := 44
const YARDS_PER_TILE := 10.0 # GUESS: one tile is 10 yards
const MAX_HOLES := 18
const SAVE_VERSION := 4 # 2 buildings, 3 hole condition, 4 heights; older saves still load
## Ground height: whole steps on the grid vertices (the tile corners), 0 to MAX_HEIGHT.
## Neighbouring vertices differ by at most one step, so the ground is all slopes,
## no cliffs. The view draws one step as 8 pixels.
const MAX_HEIGHT := 12
## How much longer a shot plays per step uphill (shorter downhill). GUESS
const YARDS_PER_STEP := 3.0
const Buildings = preload("res://scripts/sim/buildings.gd")

## Emitted whenever terrain or holes change, so views can redraw.
signal changed

var tiles := PackedByteArray()
## Vertex heights, (W + 1) x (H + 1), row by row. Vertex (x, y) is the top-left
## corner of cell (x, y).
var heights := PackedByteArray()
## Each hole is {"tee": Vector2i, "cup": Vector2i, "condition": float}; (-1, -1) means
## not placed yet. condition (0-100) is how well kept the hole is: play wears it
## down and greenskeepers restore it (see club.gd).
var holes: Array = []
## Club buildings: {"type": id, "cell": Vector2i top-left of the footprint, "facing": 0-3}.
var buildings: Array = []
## Map cell -> index into buildings, for every covered cell.
var _occupied := {}
## The hole the editor and the single-hole play button work on.
var current := 0

## Tee and cup of the current hole. The golfer simulation reads these.
var tee: Vector2i:
	get:
		return _hole().tee
	set(v):
		_hole().tee = v
		changed.emit()
var cup: Vector2i:
	get:
		return _hole().cup
	set(v):
		_hole().cup = v
		changed.emit()


func _init() -> void:
	clear()


func _hole() -> Dictionary:
	if holes.is_empty():
		holes.append(_empty_hole())
	current = clampi(current, 0, holes.size() - 1)
	return holes[current]


static func _empty_hole() -> Dictionary:
	return {"tee": Vector2i(-1, -1), "cup": Vector2i(-1, -1), "condition": 100.0}


# --- Tiles -------------------------------------------------------------------

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H


func point_in_bounds(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x < W and p.y < H


func get_cell(c: Vector2i) -> int:
	if not in_bounds(c):
		return -1
	return tiles[c.y * W + c.x]


## Terrain under a point in tile units, or -1 when off the map.
func get_at(p: Vector2) -> int:
	return get_cell(Vector2i(floori(p.x), floori(p.y)))


func set_cell(c: Vector2i, t: int) -> void:
	if in_bounds(c):
		tiles[c.y * W + c.x] = t


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c.x + 0.5, c.y + 0.5)


## The cells a round brush of this radius covers, clipped to the map.
func cells_in_brush(center: Vector2i, radius: int) -> Array:
	var out: Array = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var c := center + Vector2i(dx, dy)
			if dx * dx + dy * dy <= radius * radius + radius and in_bounds(c):
				out.append(c)
	return out


func paint(center: Vector2i, t: int, radius: int) -> void:
	paint_cells(cells_in_brush(center, radius), t)


func paint_cells(cells: Array, t: int) -> void:
	var painted: Array = []
	for c in cells:
		# Ground under buildings stays as it was.
		if building_at(c) == -1:
			set_cell(c, t)
			painted.append(c)
	if t == T.WATER and not painted.is_empty():
		# Water lies flat: level the painted cells to their lowest corner.
		var low := MAX_HEIGHT
		for c in painted:
			for v in cell_corners(c):
				low = mini(low, vertex_height(v))
		_set_vertices(_corners_of(painted), low)
	changed.emit()


func clear() -> void:
	tiles.resize(W * H)
	tiles.fill(T.ROUGH)
	heights.resize((W + 1) * (H + 1))
	heights.fill(0)
	buildings = []
	_reindex_buildings()
	holes = [_empty_hole()]
	current = 0
	changed.emit()


# --- Buildings ---------------------------------------------------------------

func _reindex_buildings() -> void:
	_occupied.clear()
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		for c in Buildings.cells(b.type, b.cell, b.facing):
			_occupied[c] = i


## Index of the building covering cell c, or -1.
func building_at(c: Vector2i) -> int:
	return _occupied.get(c, -1)


## Why a building can't go here, or "" if it can.
func building_problem(type_id: String, origin: Vector2i, facing: int) -> String:
	for c in Buildings.cells(type_id, origin, facing):
		if not in_bounds(c):
			return "off the map"
		if building_at(c) != -1:
			return "on top of another building"
		var t := get_cell(c)
		if t == T.WATER or t == T.GREEN or t == T.SAND:
			return "on water, a green or sand"
		if not cell_level(c):
			return "on sloping ground (level it first)"
		for h in holes:
			if h.tee == c or h.cup == c:
				return "on a tee or cup"
	return ""


## paid: what the player paid (0 in sandbox), so removing it refunds fairly.
func add_building(type_id: String, origin: Vector2i, facing: int, paid: int = 0) -> bool:
	if building_problem(type_id, origin, facing) != "":
		return false
	buildings.append({"type": type_id, "cell": origin, "facing": posmod(facing, 4), "paid": paid})
	_reindex_buildings()
	changed.emit()
	return true


func remove_building(i: int) -> Dictionary:
	if i < 0 or i >= buildings.size():
		return {}
	var b: Dictionary = buildings[i]
	buildings.remove_at(i)
	_reindex_buildings()
	changed.emit()
	return b


func building_counts() -> Dictionary:
	var out := {}
	for b in buildings:
		out[b.type] = out.get(b.type, 0) + 1
	return out


## Terrain as the golfer simulation sees it: buildings play like trees
## (the ball stops against them). -1 off the map.
func play_at(p: Vector2) -> int:
	var c := Vector2i(floori(p.x), floori(p.y))
	if building_at(c) != -1:
		return T.TREES
	return get_cell(c)


# --- Holes -------------------------------------------------------------------

func hole_count() -> int:
	return holes.size()


func add_hole() -> int:
	if holes.size() >= MAX_HOLES:
		return current
	holes.append(_empty_hole())
	current = holes.size() - 1
	changed.emit()
	return current


func remove_current_hole() -> void:
	if holes.size() <= 1:
		holes = [_empty_hole()]
	else:
		holes.remove_at(current)
	current = clampi(current, 0, holes.size() - 1)
	changed.emit()


func hole_ready(i: int) -> bool:
	var h: Dictionary = holes[i]
	return in_bounds(h.tee) and in_bounds(h.cup)


func has_hole() -> bool:
	return hole_ready(current)


## Why hole i can't be played, or "" if it can.
func hole_problem(i: int) -> String:
	if not hole_ready(i):
		return "needs a tee and a cup"
	if get_cell(holes[i].cup) != T.GREEN:
		return "cup must sit on a green"
	if get_cell(holes[i].tee) == T.WATER:
		return "tee can't be in water"
	if building_at(holes[i].tee) != -1 or building_at(holes[i].cup) != -1:
		return "tee or cup is under a building"
	return ""


func hole_yards_of(i: int) -> int:
	var h: Dictionary = holes[i]
	return roundi(cell_center(h.tee).distance_to(cell_center(h.cup)) * YARDS_PER_TILE)


## GUESS: par from straight-line length, roughly like real course guidelines.
## Yards the hole plays, counting the climb from tee to green (par uses the flat yards).
func plays_like_of(i: int) -> int:
	var h: Dictionary = holes[i]
	return roundi(hole_yards_of(i) + elevation_yards(cell_center(h.tee), cell_center(h.cup)))


func par_of(i: int) -> int:
	var y := hole_yards_of(i)
	if y <= 250:
		return 3
	if y <= 470:
		return 4
	return 5


func hole_yards() -> int:
	return hole_yards_of(current)


func par() -> int:
	return par_of(current)


# --- Height --------------------------------------------------------------------

func vertex_in_bounds(v: Vector2i) -> bool:
	return v.x >= 0 and v.y >= 0 and v.x <= W and v.y <= H


## Height of a grid vertex in steps; vertices off the map read as the nearest edge.
func vertex_height(v: Vector2i) -> int:
	return heights[clampi(v.y, 0, H) * (W + 1) + clampi(v.x, 0, W)]


## The four corners of a cell: top-left, top-right, bottom-right, bottom-left.
static func cell_corners(c: Vector2i) -> Array:
	return [c, c + Vector2i(1, 0), c + Vector2i(1, 1), c + Vector2i(0, 1)]


func cell_level(c: Vector2i) -> bool:
	var h := vertex_height(c)
	for v in cell_corners(c):
		if vertex_height(v) != h:
			return false
	return true


## Ground height in steps at any point (tile units), blended from the corners.
func height_at(p: Vector2) -> float:
	var fx := clampf(p.x, 0.0, W)
	var fy := clampf(p.y, 0.0, H)
	var x0 := mini(floori(fx), W - 1)
	var y0 := mini(floori(fy), H - 1)
	var u := fx - x0
	var v := fy - y0
	var h00 := float(heights[y0 * (W + 1) + x0])
	var h10 := float(heights[y0 * (W + 1) + x0 + 1])
	var h01 := float(heights[(y0 + 1) * (W + 1) + x0])
	var h11 := float(heights[(y0 + 1) * (W + 1) + x0 + 1])
	return lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)


## Uphill direction and steepness at p: steps of height per tile in x and y.
func slope_at(p: Vector2) -> Vector2:
	var c := Vector2i(clampi(floori(p.x), 0, W - 1), clampi(floori(p.y), 0, H - 1))
	var h00 := float(vertex_height(c))
	var h10 := float(vertex_height(c + Vector2i(1, 0)))
	var h01 := float(vertex_height(c + Vector2i(0, 1)))
	var h11 := float(vertex_height(c + Vector2i(1, 1)))
	return Vector2(((h10 - h00) + (h11 - h01)) * 0.5, ((h01 - h00) + (h11 - h10)) * 0.5)


func has_hills() -> bool:
	for h in heights:
		if h != heights[0]:
			return true
	return false


## Every distinct corner of these cells.
static func _corners_of(cells: Array) -> Array:
	var seen := {}
	for c in cells:
		for v in cell_corners(c):
			seen[v] = true
	return seen.keys()


## Raises (delta > 0) or lowers the corners of these cells by one step, and lets
## the ground around follow so no two neighbours differ by more than one step.
## Returns how many vertex steps changed in all (for the cost).
func raise_cells(cells: Array, delta: int) -> int:
	var targets := {}
	for v in _corners_of(cells):
		if vertex_in_bounds(v):
			targets[v] = clampi(vertex_height(v) + signi(delta), 0, MAX_HEIGHT)
	var n := _apply_heights(targets)
	if n > 0:
		changed.emit()
	return n


## Raises (delta > 0) or lowers grid vertices by one step, the ground around
## following. Returns steps changed.
func raise_vertices(verts: Array, delta: int) -> int:
	var targets := {}
	for v in verts:
		if vertex_in_bounds(v):
			targets[v] = clampi(vertex_height(v) + signi(delta), 0, MAX_HEIGHT)
	var n := _apply_heights(targets)
	if n > 0:
		changed.emit()
	return n


## The distinct corners of these cells.
static func corners_of(cells: Array) -> Array:
	return _corners_of(cells)


## Sets the corners of these cells to one height (the height of the first cell's
## top-left corner if target < 0), with the ground around following. Returns steps changed.
func level_cells(cells: Array, target: int = -1) -> int:
	if cells.is_empty():
		return 0
	var h: int = target if target >= 0 else vertex_height(cells[0])
	var n := _set_vertices(_corners_of(cells), clampi(h, 0, MAX_HEIGHT))
	if n > 0:
		changed.emit()
	return n


func _set_vertices(verts: Array, h: int) -> int:
	var targets := {}
	for v in verts:
		if vertex_in_bounds(v):
			targets[v] = h
	return _apply_heights(targets)


## Sets fixed vertex heights, then moves neighbours (breadth first) until no two
## neighbouring vertices differ by more than one step. Fixed vertices win.
func _apply_heights(targets: Dictionary) -> int:
	var changed_steps := 0
	var todo: Array = []
	for v in targets:
		var old := vertex_height(v)
		if old != targets[v]:
			changed_steps += absi(old - targets[v])
			heights[v.y * (W + 1) + v.x] = targets[v]
		todo.append(v)
	var i := 0
	while i < todo.size():
		var v: Vector2i = todo[i]
		i += 1
		var hv := vertex_height(v)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = v + d
			if not vertex_in_bounds(n) or targets.has(n):
				continue
			var hn := vertex_height(n)
			var want := clampi(hn, hv - 1, hv + 1)
			if want != hn:
				heights[n.y * (W + 1) + n.x] = want
				changed_steps += absi(want - hn)
				todo.append(n)
	return changed_steps


## How many yards longer (+) or shorter (-) a shot from a to b plays because of
## the climb. GUESS
func elevation_yards(a: Vector2, b: Vector2) -> float:
	return (height_at(b) - height_at(a)) * YARDS_PER_STEP


# --- Save and load -----------------------------------------------------------

func to_dict() -> Dictionary:
	var hs: Array = []
	for h in holes:
		hs.append([h.tee.x, h.tee.y, h.cup.x, h.cup.y, snappedf(h.get("condition", 100.0), 0.1)])
	var bs: Array = []
	for b in buildings:
		bs.append([b.type, b.cell.x, b.cell.y, b.facing, b.get("paid", 0)])
	return {
		"version": SAVE_VERSION, "w": W, "h": H,
		"tiles": Marshalls.raw_to_base64(tiles), "holes": hs, "buildings": bs,
		"heights": Marshalls.raw_to_base64(heights),
	}


## Returns "" on success, or an error message.
func from_dict(d: Dictionary) -> String:
	var version := int(d.get("version", 0))
	if version < 1 or version > SAVE_VERSION:
		return "unknown save version"
	if int(d.get("w", 0)) != W or int(d.get("h", 0)) != H:
		return "saved map is a different size"
	var raw: PackedByteArray = Marshalls.base64_to_raw(str(d.get("tiles", "")))
	if raw.size() != W * H:
		return "tile data is damaged"
	for v in raw:
		if v >= T.NAMES.size():
			return "tile data has an unknown terrain"
	var hraw := PackedByteArray()
	if d.has("heights"):
		hraw = Marshalls.base64_to_raw(str(d.heights))
		if hraw.size() != (W + 1) * (H + 1):
			return "height data is damaged"
		for v in hraw:
			if v > MAX_HEIGHT:
				return "height data is out of range"
	else:
		hraw.resize((W + 1) * (H + 1))
		hraw.fill(0)
	tiles = raw
	heights = hraw
	holes = []
	for a in d.get("holes", []):
		var cond: float = clampf(float(a[4]), 0.0, 100.0) if a.size() > 4 else 100.0
		holes.append({"tee": Vector2i(int(a[0]), int(a[1])), "cup": Vector2i(int(a[2]), int(a[3])),
			"condition": cond})
	if holes.is_empty():
		holes.append(_empty_hole())
	buildings = []
	for a in d.get("buildings", []):
		if Buildings.TYPES.has(str(a[0])):
			buildings.append({"type": str(a[0]), "cell": Vector2i(int(a[1]), int(a[2])),
				"facing": posmod(int(a[3]), 4), "paid": int(a[4]) if a.size() > 4 else 0})
	_reindex_buildings()
	current = 0
	changed.emit()
	return ""


func save_to(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(to_dict(), "\t"))
	return ""


func load_from(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "no saved course yet"
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "save file is not valid JSON"
	return from_dict(parsed)


# --- Sample course -----------------------------------------------------------

func _paint_capsule(a: Vector2, b: Vector2, r: float, t: int) -> void:
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(q) <= r:
				set_cell(Vector2i(x, y), t)


func _paint_disc(c: Vector2, r: float, t: int) -> void:
	_paint_capsule(c, c, r, t)


func _paint_path(path: Array, r: float, t: int) -> void:
	for i in path.size() - 1:
		_paint_capsule(path[i], path[i + 1], r, t)


## Three sample holes so there is something to play straight away:
## a dogleg par 4, a par 3 over water and a long par 5.
func build_sample_course() -> void:
	tiles.fill(T.ROUGH)
	heights.fill(0)

	# Hole 1: dogleg par 4 along the bottom of the map.
	_paint_path([Vector2(6, 38), Vector2(22, 38), Vector2(32, 31), Vector2(40, 27)], 2.6, T.FAIRWAY)
	_paint_disc(Vector2(42.5, 26.5), 3.0, T.GREEN)
	_paint_disc(Vector2(39.5, 30.5), 1.3, T.SAND)
	_paint_disc(Vector2(23.5, 41.5), 1.3, T.SAND)
	_paint_capsule(Vector2(25, 33), Vector2(28, 34.5), 1.8, T.WATER)
	_paint_capsule(Vector2(10, 33), Vector2(19, 32), 1.4, T.TREES)
	_paint_capsule(Vector2(2, 43), Vector2(34, 43), 1.0, T.TREES)

	# Hole 2: par 3 over a pond.
	_paint_disc(Vector2(52.5, 14.5), 2.8, T.GREEN)
	_paint_disc(Vector2(55.5, 17.5), 1.2, T.SAND)
	_paint_capsule(Vector2(49, 21), Vector2(53, 22), 2.4, T.WATER)
	_paint_disc(Vector2(48.5, 31.5), 1.5, T.FAIRWAY)
	_paint_capsule(Vector2(56, 24), Vector2(60, 34), 1.3, T.TREES)

	# Hole 3: long par 5 back along the top.
	_paint_path([Vector2(57, 8), Vector2(42, 11), Vector2(26, 6), Vector2(12, 8)], 2.4, T.FAIRWAY)
	_paint_disc(Vector2(9.5, 8.5), 3.0, T.GREEN)
	_paint_disc(Vector2(13.5, 4.5), 1.3, T.SAND)
	_paint_disc(Vector2(30.5, 10.5), 1.4, T.SAND)
	_paint_capsule(Vector2(18, 14), Vector2(40, 17), 1.6, T.TREES)
	_paint_capsule(Vector2(30, 1), Vector2(46, 2), 1.2, T.TREES)
	_paint_disc(Vector2(4, 20), 2.5, T.WATER)

	# Cart paths from each green to the next tee.
	_paint_path([Vector2(45.5, 28.5), Vector2(47.5, 30.5)], 1.0, T.PATH)
	_paint_path([Vector2(55.5, 13.5), Vector2(57.5, 10.5)], 1.0, T.PATH)

	buildings = [
		{"type": "clubhouse", "cell": Vector2i(2, 29), "facing": 1, "paid": 0},
		{"type": "restroom_hut", "cell": Vector2i(50, 27), "facing": 2, "paid": 0},
	]
	_reindex_buildings()

	holes = [
		{"tee": Vector2i(5, 38), "cup": Vector2i(42, 26), "condition": 100.0},
		{"tee": Vector2i(48, 31), "cup": Vector2i(52, 14), "condition": 100.0},
		{"tee": Vector2i(58, 8), "cup": Vector2i(9, 8), "condition": 100.0},
	]
	current = 0
	changed.emit()


## A 9-hole showcase course: an island green, a dogleg, a reachable par 5, a
## bunkered green, a pond to carry, tree-lined and wide-open holes, and the
## buildings a 9-hole course needs.
func build_sample_nine() -> void:
	tiles.fill(T.ROUGH)
	heights.fill(0)

	# 1. Par 4 between two lines of trees.
	_paint_capsule(Vector2(4, 38.5), Vector2(32, 38.5), 0.8, T.TREES)
	_paint_capsule(Vector2(4, 43.5), Vector2(32, 43.5), 0.9, T.TREES)
	_paint_capsule(Vector2(6, 41.5), Vector2(31, 41.5), 1.8, T.FAIRWAY)
	_paint_disc(Vector2(34.5, 41.5), 2.2, T.GREEN)
	_paint_disc(Vector2(37.5, 41.5), 1.1, T.SAND)

	# 2. Par 3 to an island green.
	_paint_disc(Vector2(50.5, 32.5), 4.2, T.WATER)
	_paint_disc(Vector2(50.5, 32.5), 2.2, T.GREEN)

	# 3. Par 4 dogleg left around a stand of trees.
	_paint_path([Vector2(60.5, 40), Vector2(60.5, 26), Vector2(54, 21), Vector2(49, 20.5)], 2.0, T.FAIRWAY)
	_paint_disc(Vector2(57, 31), 1.8, T.TREES)
	_paint_disc(Vector2(46.5, 20.5), 2.2, T.GREEN)
	_paint_disc(Vector2(44, 18), 1.1, T.SAND)
	_paint_disc(Vector2(48.5, 22.6), 1.0, T.SAND)

	# 4. Par 5 along the top, reachable in two if you dare the pond by the green.
	_paint_capsule(Vector2(14, 0.5), Vector2(50, 0.5), 0.9, T.TREES)
	_paint_capsule(Vector2(20, 12), Vector2(38, 13), 1.2, T.TREES)
	_paint_path([Vector2(54, 6.5), Vector2(40, 9), Vector2(24, 7), Vector2(11, 4.5)], 2.2, T.FAIRWAY)
	_paint_disc(Vector2(6.5, 4.5), 2.4, T.GREEN)
	_paint_disc(Vector2(10, 7.5), 1.6, T.WATER)
	_paint_disc(Vector2(3.5, 2.5), 1.1, T.SAND)

	# 5. Par 3 to a green ringed with sand.
	_paint_disc(Vector2(8.5, 24.5), 2.2, T.GREEN)
	_paint_disc(Vector2(5.2, 24.8), 1.0, T.SAND)
	_paint_disc(Vector2(11.8, 24.2), 1.0, T.SAND)
	_paint_disc(Vector2(8.5, 27.8), 1.0, T.SAND)

	# 6. Par 4 over the corner of a pond.
	_paint_path([Vector2(19, 29), Vector2(24, 27), Vector2(33, 27.5), Vector2(38.5, 30.5)], 1.8, T.FAIRWAY)
	_paint_disc(Vector2(28, 31.5), 2.0, T.WATER)
	_paint_disc(Vector2(41.5, 31.5), 2.2, T.GREEN)

	# 7. Short, open par 3.
	_paint_disc(Vector2(34.5, 24.5), 2.0, T.GREEN)

	# 8. Par 4 heading home.
	_paint_capsule(Vector2(35, 19), Vector2(16, 17.5), 1.8, T.FAIRWAY)
	_paint_disc(Vector2(12.5, 17.5), 2.2, T.GREEN)
	_paint_disc(Vector2(15.5, 14.8), 1.0, T.SAND)

	# 9. Par 3 finishing by the clubhouse.
	_paint_disc(Vector2(10.5, 35.5), 2.2, T.GREEN)
	_paint_disc(Vector2(13.4, 33.6), 1.0, T.SAND)

	# Cart paths.
	_paint_path([Vector2(5.5, 33.5), Vector2(3.5, 40)], 0.9, T.PATH)
	_paint_path([Vector2(37, 39.5), Vector2(40, 40.5)], 0.9, T.PATH)
	_paint_path([Vector2(54, 37.5), Vector2(59, 41)], 0.9, T.PATH)
	_paint_path([Vector2(48, 17.5), Vector2(55, 8.5)], 0.9, T.PATH)
	_paint_path([Vector2(43, 29), Vector2(44.5, 25.5)], 0.9, T.PATH)

	buildings = [
		{"type": "clubhouse", "cell": Vector2i(4, 30), "facing": 1, "paid": 0},
		{"type": "restroom_hut", "cell": Vector2i(15, 11), "facing": 1, "paid": 0},
		{"type": "snack_stand", "cell": Vector2i(44, 36), "facing": 2, "paid": 0},
		{"type": "cart_barn", "cell": Vector2i(0, 33), "facing": 1, "paid": 0},
	]
	_reindex_buildings()

	holes = []
	for a in [[3, 41, 34, 41], [40, 40, 50, 32], [60, 42, 46, 20], [56, 6, 6, 4], [4, 10, 8, 24],
			[16, 29, 41, 31], [44, 24, 34, 24], [38, 19, 12, 17], [13, 21, 10, 35]]:
		holes.append({"tee": Vector2i(a[0], a[1]), "cup": Vector2i(a[2], a[3]), "condition": 100.0})

	# Hills: a high tee for the par 5, an uphill par 4, a rolling rise in the
	# middle and a tilted green on the 5th. Then water and buildings are levelled.
	for k in 6:
		raise_cells(cells_in_brush(Vector2i(57, 7), 6 - k), 1)
	for k in 4:
		raise_cells(cells_in_brush(Vector2i(42, 29), 4 - k), 1)
	for k in 2:
		raise_cells(cells_in_brush(Vector2i(26, 20), 6 - k * 2), 1)
	raise_cells(cells_in_brush(Vector2i(6, 22), 2), 1)
	_level_water()
	for b in buildings:
		var cells := Buildings.cells(b.type, b.cell, b.facing)
		_set_vertices(_corners_of(cells), vertex_height(b.cell))
	current = 0
	changed.emit()


## Levels every pond to its lowest corner, so water lies flat.
func _level_water() -> void:
	var seen := {}
	for y in H:
		for x in W:
			var start := Vector2i(x, y)
			if seen.has(start) or get_cell(start) != T.WATER:
				continue
			var body: Array = []
			var todo: Array = [start]
			seen[start] = true
			while not todo.is_empty():
				var c: Vector2i = todo.pop_back()
				body.append(c)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if not seen.has(n) and get_cell(n) == T.WATER:
						seen[n] = true
						todo.append(n)
			var low := MAX_HEIGHT
			for v in _corners_of(body):
				low = mini(low, vertex_height(v))
			_set_vertices(_corners_of(body), low)

