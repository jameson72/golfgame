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
	course.changed.connect(queue_redraw)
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


func tile_to_screen(p: Vector2) -> Vector2:
	return iso(to_view(p))


func screen_to_tile(s: Vector2) -> Vector2:
	return from_view(iso_inverse(s))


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

	# A darker margin so the edge of the property reads as out of bounds.
	var m := 3.0
	draw_colored_polygon(PackedVector2Array([
		iso(Vector2(-m, -m)), iso(Vector2(vw + m, -m)),
		iso(Vector2(vw + m, vh + m)), iso(Vector2(-m, vh + m))]), Color("14211a"))

	# Base rough, one diamond per cell.
	var rough_src := Rect2(0, 0, TILE_W, TILE_H)
	for b in vh:
		for a in vw:
			var top := iso(Vector2(a, b))
			draw_texture_rect_region(ATLAS, Rect2(top - Vector2(TILE_W * 0.5, 0), Vector2(TILE_W, TILE_H)), rough_src)

	_has_water = course.tiles.has(T.WATER)

	# Cache terrain per view cell, padded by one so lookups past the edge read -1.
	var grid := PackedInt32Array()
	grid.resize((vw + 2) * (vh + 2))
	for b in range(-1, vh + 1):
		for a in range(-1, vw + 1):
			grid[(b + 1) * (vw + 2) + a + 1] = _view_cell(a, b)

	for layer in LAYERS:
		var row: int = layer[0]
		var on: Array = layer[1]
		for j in vh + 1:
			for i in vw + 1:
				# Corners of the vertex tile (i, j): the four cells around vertex (i, j).
				var t_top := grid[j * (vw + 2) + i] # cell (i-1, j-1)
				var t_right := grid[j * (vw + 2) + i + 1] # cell (i, j-1)
				var t_left := grid[(j + 1) * (vw + 2) + i] # cell (i-1, j)
				var t_bottom := grid[(j + 1) * (vw + 2) + i + 1] # cell (i, j)
				var mask := 0
				if on.has(t_top):
					mask |= 8
				if on.has(t_right):
					mask |= 4
				if on.has(t_left):
					mask |= 2
				if on.has(t_bottom):
					mask |= 1
				if mask == 0:
					continue
				var top := iso(Vector2(i - 0.5, j - 0.5))
				var dest := Rect2(top - Vector2(TILE_W * 0.5, 0), Vector2(TILE_W, TILE_H))
				if row == WATER_ROW:
					draw_texture_rect_region(WATER_ANIM, dest,
						Rect2(mask * TILE_W, water_frame * TILE_H, TILE_W, TILE_H))
				else:
					draw_texture_rect_region(ATLAS, dest, Rect2(mask * TILE_W, row * TILE_H, TILE_W, TILE_H))

	_draw_wear()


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

