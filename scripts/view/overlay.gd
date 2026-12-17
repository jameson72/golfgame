## Draws the ball, shot trails and the golfer's thought bubble on top of the
## course, and keeps the golfer's state (the objects layer draws the golfer). Positions are in map tile units; the course view projects them.
extends Node2D

const BALL = preload("res://assets/objects/ball.png")
const BALL_SHADOW = preload("res://assets/objects/ball_shadow.png")
const CharacterSprites = preload("res://scripts/view/character_sprites.gd")
const PixelTheme = preload("res://scripts/ui/pixel_theme.gd")
## Small wooden plate behind labels drawn on the course.
static var _plate: StyleBoxTexture
const BUBBLE = preload("res://assets/ui/bubble.png")
const BUBBLE_TAIL = preload("res://assets/ui/bubble_tail.png")

var view # course_view.gd
var objects # objects_layer.gd, which draws the golfer sorted among trees
var ball := Vector2.ZERO # tile units
var ball_height := 0.0 # tile units above the ground
var show_ball := false
var golfer := Vector2.ZERO
var golfer_facing := Vector2(1, 0) # tile units, direction the golfer looks
var show_golfer := false
## Which character set the golfer is drawn with (see character_sprites.gd).
var character := "golfer_a"
## "idle", or an animation strip name (see character_sprites.gd); golfer_frame picks the frame.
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
## Area preview (drag a rectangle): hover_cells drawn filled with one outline
## round the whole area, and a size / cost label beside the mouse.
var hover_area := false
var hover_label := ""
var hover_label_at := Vector2.ZERO
var hover_label_color := Color.WHITE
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
	return CharacterSprites.strip_length(CharacterSprites.load_set(character), anim)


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
	return view.tile_to_screen(golfer) + CharacterSprites.BESIDE_BALL


## What the objects layer needs to draw the golfer among the trees:
## {depth, texture, rect, src}, or {} when there is no golfer.
func golfer_sprite() -> Dictionary:
	if not show_golfer or view == null:
		return {}
	var gs := _golfer_screen()
	var face: Vector2 = view.tile_to_screen(golfer + golfer_facing) - view.tile_to_screen(golfer)
	var f := CharacterSprites.frame(CharacterSprites.load_set(character), gs, face, golfer_anim, golfer_frame, face_viewer)
	f.depth = view.depth_of(golfer)
	return f


func _golfer_changed() -> void:
	queue_redraw()
	if objects != null:
		objects.queue_redraw()


func set_hover(cells: Array, color: Color) -> void:
	hover_cells = cells
	hover_color = color
	hover_area = false
	hover_label = ""
	queue_redraw()


## Preview of a rectangle being dragged out: a light fill, an outline round the
## edge, and label (e.g. "12 x 8  $960") drawn at tile point label_at.
func set_area_hover(cells: Array, color: Color, label: String, label_at: Vector2, label_color: Color) -> void:
	hover_cells = cells
	hover_color = color
	hover_area = true
	hover_label = label
	hover_label_at = label_at
	hover_label_color = label_color
	queue_redraw()


func _draw_area() -> void:
	var inside := {}
	for c in hover_cells:
		inside[c] = true
	var fill := Color(hover_color, 0.28)
	var sides := [[Vector2i(0, -1), Vector2(0, 0), Vector2(1, 0)], [Vector2i(1, 0), Vector2(1, 0), Vector2(1, 1)],
		[Vector2i(0, 1), Vector2(1, 1), Vector2(0, 1)], [Vector2i(-1, 0), Vector2(0, 1), Vector2(0, 0)]]
	for c in hover_cells:
		var p := Vector2(c)
		draw_colored_polygon(PackedVector2Array([
			view.tile_to_screen(p), view.tile_to_screen(p + Vector2(1, 0)),
			view.tile_to_screen(p + Vector2(1, 1)), view.tile_to_screen(p + Vector2(0, 1))]), fill)
		for side in sides:
			if not inside.has(c + side[0]):
				draw_line(view.tile_to_screen(p + side[1]), view.tile_to_screen(p + side[2]), hover_color, 1.5)
	if hover_label != "":
		var font := ThemeDB.fallback_font
		var size := 11
		var at: Vector2 = view.tile_to_screen(hover_label_at) + Vector2(10, -14)
		var w := font.get_string_size(hover_label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		draw_plate(self, Rect2(at + Vector2(-5, -font.get_ascent(size) - 3), Vector2(w + 10, font.get_height(size) + 6)))
		draw_string(font, at, hover_label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, hover_label_color)


func _draw() -> void:
	if view == null:
		return
	if hover_area:
		_draw_area()
	for c in (hover_cells if not hover_area else []):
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
		_draw_thought(_golfer_screen() + Vector2(0, -CharacterSprites.HEAD - 2))


func _draw_thought(anchor: Vector2) -> void:
	draw_thought(self, anchor, thought, clampf(thought_time * 2.0, 0.0, 1.0))


## Draws a thought bubble on any canvas item, its tail ending at anchor.
static func draw_thought(ci: CanvasItem, anchor: Vector2, text: String, alpha: float) -> void:
	var font := ThemeDB.fallback_font
	var size := 11
	var lines: PackedStringArray = _wrap(font, text, size, 150.0)
	var lh := font.get_height(size)
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var pad := 7.0
	var box := Rect2(anchor + Vector2(-w * 0.5 - pad, -lh * lines.size() - 2 * pad - 10),
		Vector2(w + 2 * pad, lh * lines.size() + 2 * pad))
	var sb := StyleBoxTexture.new()
	sb.texture = BUBBLE
	sb.set_texture_margin_all(9)
	sb.modulate_color = Color(1, 1, 1, alpha)
	ci.draw_style_box(sb, box)
	# Two small circles leading down to the golfer's head, like a thought.
	ci.draw_texture(BUBBLE_TAIL, anchor + Vector2(-8, -12), Color(1, 1, 1, alpha))
	for i in lines.size():
		ci.draw_string(font, box.position + Vector2(pad, pad + lh * (i + 1) - font.get_descent(size)),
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


## Draws the small wooden label plate on any canvas item.
static func draw_plate(ci: CanvasItem, rect: Rect2, alpha: float = 1.0) -> void:
	if _plate == null:
		_plate = PixelTheme.small_plate()
	_plate.modulate_color = Color(1, 1, 1, alpha)
	ci.draw_style_box(_plate, rect)
