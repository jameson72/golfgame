## Draws the ball, shot trails and the golfer's thought bubble on top of the
## course, and keeps the golfer's state (the objects layer draws the golfer). Positions are in map tile units; the course view projects them.
extends Node2D

const BALL = preload("res://assets/objects/ball.png")
const BALL_SHADOW = preload("res://assets/objects/ball_shadow.png")
## Golfer idle frames, indexed by screen direction: 0 = east, then clockwise in
## 45 degree steps (south-east, south, ...), matching Vector2.angle() on screen.
const GOLFER := [
	preload("res://assets/characters/golfer_a/idle_east.png"),
	preload("res://assets/characters/golfer_a/idle_south-east.png"),
	preload("res://assets/characters/golfer_a/idle_south.png"),
	preload("res://assets/characters/golfer_a/idle_south-west.png"),
	preload("res://assets/characters/golfer_a/idle_west.png"),
	preload("res://assets/characters/golfer_a/idle_north-west.png"),
	preload("res://assets/characters/golfer_a/idle_north.png"),
	preload("res://assets/characters/golfer_a/idle_north-east.png"),
]
## Golfer idle frames are 48x48; the feet sit about here.
const GOLFER_FEET := Vector2(24, 46)
## Animation strips, square frames side by side, for the four diagonal (grid)
## directions. "feet" is where the feet sit inside one frame.
const STRIPS := {
	"walk": {"feet": Vector2(40, 64), "dirs": [
		preload("res://assets/characters/golfer_a/walk_south-east_strip.png"),
		preload("res://assets/characters/golfer_a/walk_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/walk_north-west_strip.png"),
		preload("res://assets/characters/golfer_a/walk_north-east_strip.png")]},
	"swing": {"feet": Vector2(34, 56), "dirs": [
		preload("res://assets/characters/golfer_a/swing_south-east_strip.png"),
		preload("res://assets/characters/golfer_a/swing_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/swing_north-west_strip.png"),
		preload("res://assets/characters/golfer_a/swing_north-east_strip.png")]},
	"putt": {"feet": Vector2(34, 56), "dirs": [
		preload("res://assets/characters/golfer_a/putt_south-east_strip.png"),
		preload("res://assets/characters/golfer_a/putt_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/putt_north-west_strip.png"),
		preload("res://assets/characters/golfer_a/putt_north-east_strip.png")]},
	"celebrate": {"feet": Vector2(34, 56), "dirs": [
		preload("res://assets/characters/golfer_a/celebrate_south-east_strip.png"),
		preload("res://assets/characters/golfer_a/celebrate_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/celebrate_north-west_strip.png"),
		preload("res://assets/characters/golfer_a/celebrate_north-east_strip.png")]},
	# Only drawn facing the viewer (see face_viewer), so the back views repeat the front ones.
	"frustrated": {"feet": Vector2(34, 56), "dirs": [
		preload("res://assets/characters/golfer_a/frustrated_south-east_strip.png"),
		preload("res://assets/characters/golfer_a/frustrated_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/frustrated_south-west_strip.png"),
		preload("res://assets/characters/golfer_a/frustrated_south-east_strip.png")]},
}

var view # course_view.gd
var objects # objects_layer.gd, which draws the golfer sorted among trees
var ball := Vector2.ZERO # tile units
var ball_height := 0.0 # tile units above the ground
var show_ball := false
var golfer := Vector2.ZERO
var golfer_facing := Vector2(1, 0) # tile units, direction the golfer looks
var show_golfer := false
## "idle", or a key of STRIPS; golfer_frame picks the frame in the strip.
var golfer_anim := "idle"
var golfer_frame := 0
## Turn the golfer towards the viewer (south-east or south-west), for reactions.
var face_viewer := false
var trails: Array = [] # [from, land, rest, is_penalty]
var splash := Vector2.ZERO
var splash_time := 0.0
## Brush preview: cells under the mouse, drawn as outlines. Empty = none.
var hover_cells: Array = []
var hover_color := Color(1, 1, 1, 0.6)
var thought := ""
var thought_time := 0.0


func set_ball(p: Vector2, h: float) -> void:
	ball = p
	ball_height = h
	show_ball = true
	queue_redraw()


func set_golfer(p: Vector2, facing: Vector2) -> void:
	golfer = p
	if facing.length() > 0.001:
		golfer_facing = facing
	show_golfer = true
	_golfer_changed()


func set_golfer_anim(anim: String, frame: int, toward_viewer: bool = false) -> void:
	face_viewer = toward_viewer
	golfer_anim = anim
	golfer_frame = frame
	_golfer_changed()


func strip_length(anim: String) -> int:
	var tex: Texture2D = STRIPS[anim].dirs[0]
	return tex.get_width() / tex.get_height()


func add_trail(from: Vector2, land: Vector2, rest: Vector2, penalty: bool) -> void:
	trails.append([from, land, rest, penalty])
	queue_redraw()


func show_splash(p: Vector2) -> void:
	splash = p
	splash_time = 0.6
	queue_redraw()


func think(text: String, seconds: float = 2.5) -> void:
	thought = text
	thought_time = seconds
	queue_redraw()


func clear() -> void:
	trails.clear()
	show_ball = false
	show_golfer = false
	golfer_anim = "idle"
	thought_time = 0.0
	_golfer_changed()


func _process(delta: float) -> void:
	if splash_time > 0.0 or thought_time > 0.0:
		splash_time = maxf(0.0, splash_time - delta)
		thought_time = maxf(0.0, thought_time - delta)
		queue_redraw()


## Screen position of the golfer's feet. Drawn a little left of the ball.
func _golfer_screen() -> Vector2:
	return view.tile_to_screen(golfer) + Vector2(-8, 0)


## What the objects layer needs to draw the golfer among the trees:
## {depth, texture, rect, src}, or {} when there is no golfer.
func golfer_sprite() -> Dictionary:
	if not show_golfer or view == null:
		return {}
	var gs := _golfer_screen()
	var face: Vector2 = view.tile_to_screen(golfer + golfer_facing) - view.tile_to_screen(golfer)
	if golfer_anim == "idle" or not STRIPS.has(golfer_anim):
		var idx := posmod(roundi(face.angle() / (PI / 4.0)), 8)
		var tex: Texture2D = GOLFER[idx]
		return {"depth": gs.y, "texture": tex, "rect": Rect2(gs - GOLFER_FEET, tex.get_size()),
			"src": Rect2(Vector2.ZERO, tex.get_size())}
	# Strips only have the four diagonals: SE, SW, NW, NE by screen quadrant.
	var q := 0
	if face.x < 0.0 and face.y >= 0.0:
		q = 1
	elif face.x < 0.0:
		q = 2
	elif face.y < 0.0:
		q = 3
	if face_viewer:
		q = 1 if face.x < 0.0 else 0
	var strip: Dictionary = STRIPS[golfer_anim]
	var stex: Texture2D = strip.dirs[q]
	var cell := float(stex.get_height())
	var n := int(stex.get_width() / cell)
	return {"depth": gs.y, "texture": stex, "rect": Rect2(gs - strip.feet, Vector2(cell, cell)),
		"src": Rect2(clampi(golfer_frame, 0, n - 1) * cell, 0, cell, cell)}


func _golfer_changed() -> void:
	queue_redraw()
	if objects != null:
		objects.queue_redraw()


func set_hover(cells: Array, color: Color) -> void:
	hover_cells = cells
	hover_color = color
	queue_redraw()


func _draw() -> void:
	if view == null:
		return
	for c in hover_cells:
		var p := Vector2(c)
		var pts := PackedVector2Array([
			view.tile_to_screen(p), view.tile_to_screen(p + Vector2(1, 0)),
			view.tile_to_screen(p + Vector2(1, 1)), view.tile_to_screen(p + Vector2(0, 1))])
		pts.append(pts[0])
		draw_polyline(pts, hover_color, 1.0)
	for tr in trails:
		var a: Vector2 = view.tile_to_screen(tr[0])
		var b: Vector2 = view.tile_to_screen(tr[1])
		var c: Vector2 = view.tile_to_screen(tr[2])
		var col := Color(1.0, 0.4, 0.3, 0.8) if tr[3] else Color(1, 1, 1, 0.7)
		draw_line(a, b, col, 1.5)
		if b != c and not tr[3]:
			draw_dashed_line(b, c, Color(1, 1, 1, 0.5), 1.0, 3.0)
		draw_circle(b, 1.5, col)

	if splash_time > 0.0:
		var s: Vector2 = view.tile_to_screen(splash)
		var r := (0.6 - splash_time) * 20.0
		draw_arc(s, r, 0.0, TAU, 24, Color(1, 1, 1, splash_time), 1.5)

	if show_ball:
		var p: Vector2 = view.tile_to_screen(ball)
		draw_texture(BALL_SHADOW, p - BALL_SHADOW.get_size() * 0.5)
		var lifted := p + Vector2(0, -ball_height * view.TILE_H * 1.5)
		var bs := BALL.get_size() * (1.0 + ball_height * 0.08)
		draw_texture_rect(BALL, Rect2(lifted - bs * 0.5 - Vector2(0, 1), bs), false)

	if show_golfer and thought_time > 0.0 and thought != "":
		_draw_thought(_golfer_screen() + Vector2(0, -GOLFER_FEET.y - 2))


func _draw_thought(anchor: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var size := 11
	var lines: PackedStringArray = _wrap(font, thought, size, 150.0)
	var lh := font.get_height(size)
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var box := Rect2(anchor + Vector2(-w * 0.5 - 6, -lh * lines.size() - 14), Vector2(w + 12, lh * lines.size() + 6))
	var alpha := clampf(thought_time * 2.0, 0.0, 1.0)
	var bg := Color(1, 1, 1, 0.92 * alpha)
	var edge := Color(0.1, 0.1, 0.1, alpha)
	draw_rect(box, bg)
	draw_rect(box, edge, false, 1.0)
	# Little trail of circles down to the golfer's head, like a thought.
	draw_circle(anchor + Vector2(0, -5), 2.5, bg)
	draw_arc(anchor + Vector2(0, -5), 2.5, 0, TAU, 10, edge, 1.0)
	draw_circle(anchor + Vector2(2, 0), 1.5, bg)
	for i in lines.size():
		draw_string(font, box.position + Vector2(6, 3 + lh * (i + 1) - font.get_descent(size)),
			lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.1, 0.1, 0.1, alpha))


static func _wrap(font: Font, text: String, size: int, max_w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		var test := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
			out.append(line)
			line = word
		else:
			line = test
	if line != "":
		out.append(line)
	return out
