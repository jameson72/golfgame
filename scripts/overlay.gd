## Draws the ball, the golfer and the shot trails on top of the course.
extends Node2D

var course: Node2D
var ball := Vector2.ZERO # tile units
var ball_height := 0.0 # tile units above the ground
var show_ball := false
var golfer := Vector2.ZERO
var show_golfer := false
var trails: Array = [] # [from, land, rest, is_penalty]
var splash := Vector2.ZERO
var splash_time := 0.0


func set_ball(p: Vector2, h: float) -> void:
	ball = p
	ball_height = h
	show_ball = true
	queue_redraw()


func set_golfer(p: Vector2) -> void:
	golfer = p
	show_golfer = true
	queue_redraw()


func add_trail(from: Vector2, land: Vector2, rest: Vector2, penalty: bool) -> void:
	trails.append([from, land, rest, penalty])
	queue_redraw()


func show_splash(p: Vector2) -> void:
	splash = p
	splash_time = 0.6
	queue_redraw()


func clear() -> void:
	trails.clear()
	show_ball = false
	show_golfer = false
	queue_redraw()


func _process(delta: float) -> void:
	if splash_time > 0.0:
		splash_time -= delta
		queue_redraw()


func _draw() -> void:
	for tr in trails:
		var a: Vector2 = course.tile_to_screen(tr[0])
		var b: Vector2 = course.tile_to_screen(tr[1])
		var c: Vector2 = course.tile_to_screen(tr[2])
		var col := Color(1.0, 0.4, 0.3, 0.8) if tr[3] else Color(1, 1, 1, 0.75)
		draw_line(a, b, col, 2.0)
		if b != c and not tr[3]:
			draw_dashed_line(b, c, Color(1, 1, 1, 0.5), 1.5, 4.0)
		draw_circle(b, 2.5, col)

	if show_golfer:
		var g: Vector2 = course.tile_to_screen(golfer) + Vector2(-9, 0)
		draw_line(g, g + Vector2(-2, -8), Color("26364a"), 3.0)
		draw_line(g, g + Vector2(2, -8), Color("26364a"), 3.0)
		draw_line(g + Vector2(0, -8), g + Vector2(0, -17), Color("d84b3a"), 5.0)
		draw_circle(g + Vector2(0, -21), 3.5, Color("f0c8a0"))
		draw_line(g + Vector2(1, -15), g + Vector2(8, -2), Color("bbbbbb"), 1.5)

	if splash_time > 0.0:
		var s: Vector2 = course.tile_to_screen(splash)
		var r := (0.6 - splash_time) * 30.0
		draw_arc(s, r, 0.0, TAU, 24, Color(1, 1, 1, splash_time), 2.0)

	if show_ball:
		var p: Vector2 = course.tile_to_screen(ball)
		draw_circle(p, 3.0, Color(0, 0, 0, 0.35))
		var lifted := p + Vector2(0, -ball_height * course.TILE_H * 1.5)
		draw_circle(lifted, 3.0 + ball_height * 0.25, Color.WHITE)
		draw_arc(lifted, 3.0 + ball_height * 0.25, 0.0, TAU, 12, Color(0, 0, 0, 0.4), 1.0)
