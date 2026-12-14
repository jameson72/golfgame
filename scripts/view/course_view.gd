## Draws the course ground in isometric pixel art and converts between tile units and
## screen positions. Supports four view rotations (0-3, a quarter turn each).
##
## Ground uses a "dual grid": the base rough is drawn once per map cell, then the
## fairway, green, sand and water overlays are drawn on tiles centred on the grid
## vertices. Each overlay tile's four corners sit on four cell centres, and its
## art is picked by which of those corners hold that terrain (a 4-bit mask, see
## assets/README.md). That is what gives the soft, natural edges.
extends Node2D

const T = preload("res://scripts/sim/terrain.gd")

const TILE_W := 32.0 # isometric diamond width in pixels
const TILE_H := 16.0 # isometric diamond height in pixels

const ATLAS = preload("res://assets/tiles/ground_atlas.png")
## Four frames of the water overlay (rows), same columns as the atlas.
const WATER_ANIM = preload("res://assets/tiles/water_anim.png")
const WATER_ROW := 4
const WATER_FPS := 4.0
## Greens of holes below this condition show wear, up to WEAR_MAX_ALPHA at 0%.
const WEAR_SHOWS_BELOW := 85.0
const WEAR_MAX_ALPHA := 0.55
const WEAR_COLOR := Color(0.55, 0.42, 0.18)
## Screen pixels per step of ground height (agreed with the art guide).
const STEP_PX := 8.0
## Earth wall under the front edges of the map: how far below height 0 it reaches,
## and its shade per side (art guide: SW faces -10%, SE faces -25%).
const EARTH_WALL = preload("res://assets/tiles/earth_wall.png")
const SKIRT_DEPTH := 2.0
## Slope light per step of rise per tile: +22% facing the light (top-left), -32% away. GUESS
const SHADE_TOWARD := 0.22
const SHADE_AWAY := 0.32
const WALL_SHADE_SW := 0.9
const WALL_SHADE_SE := 0.75
## Overlay layers in drawing order: atlas row, and which terrains switch the corner on.
## Woods (the floor under trees) go first. The fairway layer also runs under
## greens, so greens get a fairway apron. Water is drawn from WATER_ANIM.
const LAYERS := [
	[6, [T.TREES]],
	[1, [T.FAIRWAY, T.GREEN]],
	[2, [T.GREEN]],
	[3, [T.SAND]],
	[4, [T.WATER]],
	[5, [T.PATH]],
]

var course # course_data.gd
## View rotation, 0-3. Each step turns the map a quarter turn.
var rotation_steps := 0:
	set(v):
		rotation_steps = posmod(v, 4)
		queue_redraw()
		rotated.emit()

## Emitted after the view turns, so layers drawn on top can rebuild.
signal rotated


var water_frame := 0
## Ground triangles per screen diagonal (back to front), rebuilt when the course,
## its heights or the rotation change: [{atlas: batch, water: batch}].
var _diagonals: Array = []
var _skirt := {}
var _geometry_dirty := true
var _built_rotation := -1
var _water_clock := 0.0
var _has_water := false


func _process(delta: float) -> void:
	# Only redraw for the water animation when there is water to animate.
	if not _has_water:
		return
	_water_clock += delta
	if _water_clock >= 1.0 / WATER_FPS:
		_water_clock = 0.0
		water_frame = (water_frame + 1) % 4
		queue_redraw()


func set_course(c) -> void:
	course = c
	course.changed.connect(_on_course_changed)
	_on_course_changed()


func _on_course_changed() -> void:
	_geometry_dirty = true
	queue_redraw()


# --- Coordinates -------------------------------------------------------------

## Size of the map in view (rotated) tile units.
func view_size() -> Vector2:
	if rotation_steps % 2 == 0:
		return Vector2(course.W, course.H)
	return Vector2(course.H, course.W)


## Map tile units to rotated view tile units.
func to_view(p: Vector2) -> Vector2:
	var w: float = course.W
	var h: float = course.H
	match rotation_steps:
		1: return Vector2(h - p.y, p.x)
		2: return Vector2(w - p.x, h - p.y)
		3: return Vector2(p.y, w - p.x)
	return p


## Rotated view tile units back to map tile units.
func from_view(v: Vector2) -> Vector2:
	var w: float = course.W
	var h: float = course.H
	match rotation_steps:
		1: return Vector2(v.y, h - v.x)
		2: return Vector2(w - v.x, h - v.y)
		3: return Vector2(w - v.y, v.x)
	return v


static func iso(v: Vector2) -> Vector2:
	return Vector2((v.x - v.y) * TILE_W * 0.5, (v.x + v.y) * TILE_H * 0.5)


static func iso_inverse(s: Vector2) -> Vector2:
	var a := s.x / (TILE_W * 0.5)
	var b := s.y / (TILE_H * 0.5)
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


## Screen position of map point p, on the ground (lifted by its height).
func tile_to_screen(p: Vector2) -> Vector2:
	return iso(to_view(p)) - Vector2(0, course.height_at(p) * STEP_PX)


## Screen y used to sort sprites back to front: the flat position, so height
## doesn't change who stands in front of whom.
func depth_of(p: Vector2) -> float:
	return iso(to_view(p)).y


## Map point under screen position s, allowing for hills (a few refinement steps).
func screen_to_tile(s: Vector2) -> Vector2:
	var p := from_view(iso_inverse(s))
	for i in 6:
		var h: float = course.height_at(p)
		p = from_view(iso_inverse(s + Vector2(0, h * STEP_PX)))
	return p


func screen_to_cell(s: Vector2) -> Vector2i:
	var p := screen_to_tile(s)
	return Vector2i(floori(p.x), floori(p.y))


func map_center_screen() -> Vector2:
	return tile_to_screen(Vector2(course.W * 0.5, course.H * 0.5))


## Terrain of the cell at rotated view cell (a, b), or -1 off the map.
func _view_cell(a: int, b: int) -> int:
	return course.get_at(from_view(Vector2(a + 0.5, b + 0.5)))


# --- Drawing -----------------------------------------------------------------

func _draw() -> void:
	if course == null:
		return
	var vs := view_size()
	var vw := int(vs.x)
	var vh := int(vs.y)
	_has_water = course.tiles.has(T.WATER)
	if _geometry_dirty or _built_rotation != rotation_steps:
		_build_geometry()

	# A darker margin so the edge of the property reads as out of bounds.
	var m := 3.0
	draw_colored_polygon(PackedVector2Array([
		iso(Vector2(-m, -m)), iso(Vector2(vw + m, -m)),
		iso(Vector2(vw + m, vh + m)), iso(Vector2(-m, vh + m))]), Color("14211a"))

	# Ground, back to front one diagonal at a time so hills hide what is behind them.
	var ci := get_canvas_item()
	var water_shift := Vector2(0, float(water_frame) * TILE_H / WATER_ANIM.get_height())
	for d in _diagonals:
		if d.atlas.points.size() > 0:
			_emit(ci, d.atlas, ATLAS, Vector2.ZERO)
		if d.water.points.size() > 0:
			_emit(ci, d.water, WATER_ANIM, water_shift)
	if _skirt.points.size() > 0:
		_emit(ci, _skirt, EARTH_WALL, Vector2.ZERO)

	_draw_wear()


func _emit(ci: RID, batch: Dictionary, tex: Texture2D, uv_shift: Vector2) -> void:
	var uvs: PackedVector2Array = batch.uvs
	if uv_shift != Vector2.ZERO:
		uvs = uvs.duplicate()
		for i in uvs.size():
			uvs[i] += uv_shift
	RenderingServer.canvas_item_add_triangle_array(ci, batch.indices, batch.points, batch.colors, uvs,
		PackedInt32Array(), PackedFloat32Array(), tex.get_rid())


static func _new_batch() -> Dictionary:
	return {"points": PackedVector2Array(), "uvs": PackedVector2Array(), "colors": PackedColorArray(),
		"indices": PackedInt32Array()}


## Screen position of the ground at view point v (tile units), lifted by its height.
func ground_screen(v: Vector2) -> Vector2:
	return iso(v) - Vector2(0, course.height_at(from_view(v)) * STEP_PX)


## Light on the ground at view point v: brighter on slopes facing the top-left
## of the screen, darker on slopes facing away (see the art guide's Hills notes).
func _shade(v: Vector2) -> Color:
	# Central differences over two tiles, so stepped slopes shade smoothly.
	var p := from_view(v)
	var g_map := Vector2(course.height_at(p + Vector2(1, 0)) - course.height_at(p - Vector2(1, 0)),
		course.height_at(p + Vector2(0, 1)) - course.height_at(p - Vector2(0, 1))) * 0.5
	var g := to_view(g_map) - to_view(Vector2.ZERO) # turn the gradient with the view
	var k := g.x + 0.3 * g.y
	var b := 1.0 + (SHADE_TOWARD if k > 0.0 else SHADE_AWAY) * k
	b = clampf(b, 0.65, 1.2)
	return Color(b, b, b)


## Adds one ground tile: the diamond src (pixels in tex) laid over the view square
## whose top corner is v0, warped onto the ground height, as four triangles.
func _add_tile(batch: Dictionary, v0: Vector2, src: Rect2, tex_size: Vector2) -> void:
	var corners := [v0, v0 + Vector2(1, 0), v0 + Vector2(1, 1), v0 + Vector2(0, 1), v0 + Vector2(0.5, 0.5)]
	# Diamond corners in the source image: top, right, bottom, left, centre.
	var src_pts := [Vector2(0.5, 0.0), Vector2(1.0, 0.5), Vector2(0.5, 1.0), Vector2(0.0, 0.5), Vector2(0.5, 0.5)]
	var base: int = batch.points.size()
	for k in 5:
		batch.points.append(ground_screen(corners[k]))
		var sp: Vector2 = src.position + src_pts[k] * src.size
		batch.uvs.append(sp / tex_size)
		batch.colors.append(_shade(corners[k]))
	for k in 4:
		batch.indices.append(base + 4)
		batch.indices.append(base + k)
		batch.indices.append(base + (k + 1) % 4)


## Builds the ground triangles for the current course and rotation.
func _build_geometry() -> void:
	_geometry_dirty = false
	_built_rotation = rotation_steps
	var vs := view_size()
	var vw := int(vs.x)
	var vh := int(vs.y)
	var atlas_size := ATLAS.get_size()
	var water_size := WATER_ANIM.get_size()
	_diagonals = []
	for d in vw + vh + 2:
		_diagonals.append({"atlas": _new_batch(), "water": _new_batch()})

	# Cache terrain per view cell, padded by one so lookups past the edge read -1.
	var grid := PackedInt32Array()
	grid.resize((vw + 2) * (vh + 2))
	for b in range(-1, vh + 1):
		for a in range(-1, vw + 1):
			grid[(b + 1) * (vw + 2) + a + 1] = _view_cell(a, b)

	# Base rough, one diamond per cell, filed under its diagonal.
	var rough_src := Rect2(0, 0, TILE_W, TILE_H)
	for b in vh:
		for a in vw:
			_add_tile(_diagonals[a + b].atlas, Vector2(a, b), rough_src, atlas_size)

	# Overlays on the vertex tiles, layer by layer; vertex (i, j) goes with diagonal i + j.
	for layer in LAYERS:
		var row: int = layer[0]
		var on: Array = layer[1]
		for j in vh + 1:
			for i in vw + 1:
				var mask := 0
				if on.has(grid[j * (vw + 2) + i]): # cell (i-1, j-1)
					mask |= 8
				if on.has(grid[j * (vw + 2) + i + 1]): # cell (i, j-1)
					mask |= 4
				if on.has(grid[(j + 1) * (vw + 2) + i]): # cell (i-1, j)
					mask |= 2
				if on.has(grid[(j + 1) * (vw + 2) + i + 1]): # cell (i, j)
					mask |= 1
				if mask == 0:
					continue
				var dg: Dictionary = _diagonals[mini(i + j, _diagonals.size() - 1)]
				var v0 := Vector2(i - 0.5, j - 0.5)
				if row == WATER_ROW:
					_add_tile(dg.water, v0, Rect2(mask * TILE_W, 0, TILE_W, TILE_H), water_size)
				else:
					_add_tile(dg.atlas, v0, Rect2(mask * TILE_W, row * TILE_H, TILE_W, TILE_H), atlas_size)

	_build_skirt(vw, vh)


## Earth walls along the two front edges of the map, from the ground down to
## SKIRT_DEPTH steps below height 0, so hills at the edge don't float.
func _build_skirt(vw: int, vh: int) -> void:
	_skirt = _new_batch()
	var tex_size := EARTH_WALL.get_size()
	# Right-front edge: view x = vw, y from 0 to vh. Left-front edge: view y = vh, x from 0 to vw.
	for k in vh:
		_add_wall(Vector2(vw, k), Vector2(vw, k + 1), tex_size, WALL_SHADE_SE)
	for k in vw:
		_add_wall(Vector2(k, vh), Vector2(k + 1, vh), tex_size, WALL_SHADE_SW)


func _add_wall(a: Vector2, b: Vector2, tex_size: Vector2, shade: float) -> void:
	var top_a := ground_screen(a)
	var top_b := ground_screen(b)
	var bot_a := iso(a) + Vector2(0, SKIRT_DEPTH * STEP_PX)
	var bot_b := iso(b) + Vector2(0, SKIRT_DEPTH * STEP_PX)
	var base: int = _skirt.points.size()
	var col := Color(shade, shade, shade)
	# Texture runs one wall width (32 px) per tile edge and one step (8 px) per 8 px down.
	var ha := (bot_a.y - top_a.y) / tex_size.y
	var hb := (bot_b.y - top_b.y) / tex_size.y
	for pt in [[top_a, Vector2(0, 0)], [top_b, Vector2(1, 0)], [bot_b, Vector2(1, hb)], [bot_a, Vector2(0, ha)]]:
		_skirt.points.append(pt[0])
		_skirt.uvs.append(pt[1])
		_skirt.colors.append(col)
	for idx in [0, 1, 2, 0, 2, 3]:
		_skirt.indices.append(base + idx)


## Worn greens get a faint brown wash, stronger the lower the hole's condition.
func _draw_wear() -> void:
	for h in course.holes:
		var cond: float = h.get("condition", 100.0)
		if cond >= WEAR_SHOWS_BELOW or course.get_cell(h.cup) != T.GREEN:
			continue
		var col := WEAR_COLOR
		col.a = (1.0 - cond / WEAR_SHOWS_BELOW) * WEAR_MAX_ALPHA
		var seen := {h.cup: true}
		var todo: Array = [h.cup]
		while not todo.is_empty() and seen.size() < 400:
			var c: Vector2i = todo.pop_back()
			var p := Vector2(c)
			draw_colored_polygon(PackedVector2Array([tile_to_screen(p), tile_to_screen(p + Vector2(1, 0)),
				tile_to_screen(p + Vector2(1, 1)), tile_to_screen(p + Vector2(0, 1))]), col)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not seen.has(n) and course.get_cell(n) == T.GREEN:
					seen[n] = true
					todo.append(n)

