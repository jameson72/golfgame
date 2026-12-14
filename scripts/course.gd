## The course map: a grid of terrain tiles, plus the tee and cup of one hole.
## Positions used by the simulation are in tile units (floats); (0.5, 0.5) is the
## center of the top-left tile. Drawing projects tile units to an isometric view.
extends Node2D

const T = preload("res://scripts/terrain.gd")

const W := 48
const H := 30
const TILE_W := 32.0 # isometric diamond width in pixels
const TILE_H := 16.0 # isometric diamond height in pixels
const YARDS_PER_TILE := 10.0 # GUESS: one tile is 10 yards

var tiles := PackedByteArray()
var tee := Vector2i(-1, -1)
var cup := Vector2i(-1, -1)


func _init() -> void:
	clear()


# --- Coordinates -------------------------------------------------------------

func tile_to_screen(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * TILE_W * 0.5, (p.x + p.y) * TILE_H * 0.5)


func screen_to_tile(s: Vector2) -> Vector2:
	var a := s.x / (TILE_W * 0.5)
	var b := s.y / (TILE_H * 0.5)
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


func screen_to_cell(s: Vector2) -> Vector2i:
	var p := screen_to_tile(s)
	return Vector2i(floori(p.x), floori(p.y))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(c.x + 0.5, c.y + 0.5)


func map_center_screen() -> Vector2:
	return tile_to_screen(Vector2(W * 0.5, H * 0.5))


# --- Tile access -------------------------------------------------------------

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


func paint(center: Vector2i, t: int, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= radius * radius + radius:
				set_cell(center + Vector2i(dx, dy), t)
	queue_redraw()


func clear() -> void:
	tiles.resize(W * H)
	tiles.fill(T.ROUGH)
	tee = Vector2i(-1, -1)
	cup = Vector2i(-1, -1)
	queue_redraw()


func has_hole() -> bool:
	return in_bounds(tee) and in_bounds(cup)


func hole_yards() -> int:
	return roundi(cell_center(tee).distance_to(cell_center(cup)) * YARDS_PER_TILE)


## GUESS: par from straight-line length, roughly like real course guidelines.
func par() -> int:
	var y := hole_yards()
	if y <= 250:
		return 3
	if y <= 470:
		return 4
	return 5


# --- Sample hole -------------------------------------------------------------

func _paint_capsule(a: Vector2, b: Vector2, r: float, t: int) -> void:
	for y in H:
		for x in W:
			var p := Vector2(x + 0.5, y + 0.5)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(q) <= r:
				set_cell(Vector2i(x, y), t)


func _paint_disc(c: Vector2, r: float, t: int) -> void:
	_paint_capsule(c, c, r, t)


## A dogleg par 4 so there is something to play straight away.
func build_sample_hole() -> void:
	clear()
	var path: Array[Vector2] = [Vector2(5, 22), Vector2(20, 22), Vector2(30, 14), Vector2(41, 9)]
	for i in path.size() - 1:
		_paint_capsule(path[i], path[i + 1], 2.6, T.FAIRWAY)
	_paint_disc(Vector2(42.5, 8.5), 3.2, T.GREEN)
	_paint_disc(Vector2(39.0, 12.5), 1.4, T.SAND)
	_paint_disc(Vector2(45.5, 5.5), 1.2, T.SAND)
	_paint_disc(Vector2(23.5, 25.5), 1.3, T.SAND)
	_paint_capsule(Vector2(24, 17), Vector2(27, 19), 2.0, T.WATER)
	_paint_capsule(Vector2(2, 27), Vector2(30, 27), 1.2, T.TREES)
	_paint_capsule(Vector2(10, 17), Vector2(18, 15), 1.5, T.TREES)
	_paint_capsule(Vector2(30, 4), Vector2(36, 3), 1.6, T.TREES)
	_paint_disc(Vector2(34, 18), 2.0, T.TREES)
	tee = Vector2i(4, 22)
	cup = Vector2i(42, 8)
	queue_redraw()


# --- Drawing -----------------------------------------------------------------

func _diamond(c: Vector2i) -> PackedVector2Array:
	var p := Vector2(c)
	return PackedVector2Array([
		tile_to_screen(p),
		tile_to_screen(p + Vector2(1, 0)),
		tile_to_screen(p + Vector2(1, 1)),
		tile_to_screen(p + Vector2(0, 1)),
	])


func _draw() -> void:
	var edge := Color(0, 0, 0, 0.08)
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var t := get_cell(c)
			var col: Color = T.COLORS[t]
			# Light checker so the grid reads without heavy lines.
			if (x + y) % 2 == 0 and t != T.WATER:
				col = col.lightened(0.04)
			var poly := _diamond(c)
			draw_colored_polygon(poly, col)
			draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), edge, 1.0)
			if t == T.WATER:
				var m := tile_to_screen(cell_center(c))
				draw_line(m + Vector2(-6, 0), m + Vector2(2, 0), Color(1, 1, 1, 0.25), 1.0)
			elif t == T.SAND:
				var m2 := tile_to_screen(cell_center(c))
				draw_circle(m2 + Vector2(-4, 1), 1.0, Color(0.6, 0.5, 0.3, 0.5))
				draw_circle(m2 + Vector2(5, -1), 1.0, Color(0.6, 0.5, 0.3, 0.5))

	if in_bounds(tee):
		var tp := tile_to_screen(cell_center(tee))
		draw_circle(tp + Vector2(-7, 0), 2.5, Color.WHITE)
		draw_circle(tp + Vector2(7, 0), 2.5, Color.WHITE)

	# Trees back to front so nearer trees overlap farther ones.
	for s in range(W + H - 1):
		for x in range(maxi(0, s - H + 1), mini(W, s + 1)):
			var y := s - x
			if get_cell(Vector2i(x, y)) == T.TREES:
				_draw_tree(tile_to_screen(cell_center(Vector2i(x, y))), (x * 7 + y * 13) % 5)

	if in_bounds(cup):
		var cp := tile_to_screen(cell_center(cup))
		draw_circle(cp, 3.0, Color(0.05, 0.05, 0.05))
		draw_line(cp, cp + Vector2(0, -30), Color(0.95, 0.95, 0.95), 2.0)
		draw_colored_polygon(PackedVector2Array([
			cp + Vector2(1, -30), cp + Vector2(15, -25), cp + Vector2(1, -20)]), Color("e23b3b"))


func _draw_tree(base: Vector2, variant: int) -> void:
	var h := 18.0 + variant * 2.0
	draw_line(base, base + Vector2(0, -6), Color("5a3b22"), 3.0)
	draw_circle(base + Vector2(0, -h * 0.55), 7.5, Color("1f4d1f"))
	draw_circle(base + Vector2(-1.5, -h * 0.7), 5.5, Color("2c6a28"))
	draw_circle(base + Vector2(-2.5, -h * 0.8), 2.5, Color("4b8f3c"))
