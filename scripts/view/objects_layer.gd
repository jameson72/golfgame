## Draws everything that stands up off the ground (trees, flags, tee markers and
## the golfer), sorted back to front so nearer things cover farther ones.
## The static objects are collected once per course change or rotation; only the
## sort and draw run each time the golfer moves.
extends Node2D

const T = preload("res://scripts/sim/terrain.gd")

const TREE_TEXTURES := [
	preload("res://assets/objects/tree_round_a.png"),
	preload("res://assets/objects/tree_round_b.png"),
	preload("res://assets/objects/tree_round_c.png"),
	preload("res://assets/objects/tree_pine_a.png"),
	preload("res://assets/objects/tree_round_d.png"),
	preload("res://assets/objects/tree_pine_b.png"),
]
const FLAG = preload("res://assets/objects/flagstick.png")
const TEE_MARKERS = preload("res://assets/objects/tee_markers_red.png")
const Buildings = preload("res://scripts/sim/buildings.gd")
## Screen quadrant of a building's front -> file suffix.
const FACING_SUFFIX := ["se", "sw", "nw", "ne"]

var view # course_view.gd
var overlay # overlay.gd, which owns the golfer's position and animation
var crowd # crowd.gd, golfers replaying a simulated day
## Show hole numbers next to each tee.
var show_labels := true
## Building preview under the mouse: {type, cell, facing, ok}, or {} for none.
var ghost: Dictionary = {}

## Cached [depth, texture, top-left screen position] for static objects.
var _static: Array = []
var _dirty := true


func setup(v, o) -> void:
	view = v
	overlay = o
	view.course.changed.connect(_mark_dirty)
	view.rotated.connect(_mark_dirty)
	_mark_dirty()


func _mark_dirty() -> void:
	_dirty = true
	queue_redraw()


func _rebuild() -> void:
	_static.clear()
	var course = view.course
	var vs: Vector2 = view.view_size()
	for b in int(vs.y):
		for a in int(vs.x):
			var p: Vector2 = view.from_view(Vector2(a + 0.5, b + 0.5))
			var c := Vector2i(floori(p.x), floori(p.y))
			if course.get_cell(c) != T.TREES:
				continue
			# Pick the tree and a small offset from the cell, so the same cell always
			# gets the same tree and rows of trees don't look like a grid.
			var h := absi((c.x * 73856093) ^ (c.y * 19349663))
			var tex: Texture2D = TREE_TEXTURES[h % TREE_TEXTURES.size()]
			var jitter := Vector2(((h >> 4) % 7) - 3, ((h >> 8) % 5) - 2)
			var g: Vector2 = view.tile_to_screen(p) + jitter
			_static.append([view.depth_of(p) + jitter.y, tex, _anchor(tex, g)])

	for b in course.buildings:
		var item := building_item(b.type, b.cell, b.facing)
		_static.append([item.depth, item.texture, item.pos])

	for i in course.hole_count():
		var hole: Dictionary = course.holes[i]
		if course.in_bounds(hole.tee):
			var g: Vector2 = view.tile_to_screen(course.cell_center(hole.tee))
			_static.append([view.depth_of(course.cell_center(hole.tee)) - 0.1, TEE_MARKERS, _anchor(TEE_MARKERS, g)])
		if course.in_bounds(hole.cup):
			var g: Vector2 = view.tile_to_screen(course.cell_center(hole.cup)) + Vector2(0, 3)
			_static.append([view.depth_of(course.cell_center(hole.cup)) + 3.0, FLAG, _anchor(FLAG, g)])
	_dirty = false


## Texture, top-left position and sort depth for a building in the current view.
func building_item(type_id: String, origin: Vector2i, facing: int) -> Dictionary:
	var size: Vector2i = Buildings.size_for(type_id, facing)
	var corners := [Vector2(origin), Vector2(origin) + Vector2(size.x, 0),
		Vector2(origin) + Vector2(size), Vector2(origin) + Vector2(0, size.y)]
	var min_x := INF
	var max_x := -INF
	var max_y := -INF
	for c in corners:
		var p: Vector2 = view.tile_to_screen(c)
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		max_y = maxf(max_y, p.y)
	var center := Vector2(origin) + Vector2(size) * 0.5
	var front: Vector2 = view.iso(view.to_view(center + Buildings.facing_dir(facing))) - view.iso(view.to_view(center))
	var q := 0
	if front.x < 0.0 and front.y >= 0.0:
		q = 1
	elif front.x < 0.0:
		q = 2
	elif front.y < 0.0:
		q = 3
	var tex: Texture2D
	if Buildings.TYPES[type_id].get("facings", true):
		tex = load("res://assets/buildings/%s_%s.png" % [type_id, FACING_SUFFIX[q]])
	else:
		tex = load("res://assets/buildings/%s.png" % type_id)
	var g := Vector2((min_x + max_x) * 0.5, max_y)
	return {"texture": tex, "pos": _anchor(tex, g), "depth": view.depth_of(center)}


## Top-left position that puts a sprite's bottom centre on ground point g.
static func _anchor(tex: Texture2D, g: Vector2) -> Vector2:
	return g - Vector2(floorf(tex.get_width() * 0.5), tex.get_height())


func _draw() -> void:
	if view == null:
		return
	if _dirty:
		_rebuild()
	var items := _static.duplicate()
	var golfer: Dictionary = overlay.golfer_sprite() if overlay != null else {}
	if not golfer.is_empty():
		items.append([golfer.depth, golfer])
	if crowd != null:
		for g in crowd.sprites():
			items.append([g.depth, g])
	if not ghost.is_empty():
		var gi := building_item(ghost.type, ghost.cell, ghost.facing)
		items.append([gi.depth, gi.texture, gi.pos, Color(1, 1, 1, 0.7) if ghost.ok else Color(1, 0.4, 0.4, 0.6)])
	items.sort_custom(func(x, y): return x[0] < y[0])
	for it in items:
		if it[1] is Dictionary:
			var gs: Dictionary = it[1]
			draw_texture_rect_region(gs.texture, gs.rect, gs.src)
		elif it.size() > 3:
			draw_texture(it[1], it[2], it[3])
		else:
			draw_texture(it[1], it[2])

	if show_labels:
		var course = view.course
		var font := ThemeDB.fallback_font
		for i in course.hole_count():
			var hole: Dictionary = course.holes[i]
			if not course.in_bounds(hole.tee):
				continue
			var g: Vector2 = view.tile_to_screen(course.cell_center(hole.tee)) + Vector2(10, -6)
			var col := Color(1, 0.95, 0.5) if i == course.current else Color(1, 1, 1, 0.85)
			draw_string_outline(font, g, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.7))
			draw_string(font, g, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
