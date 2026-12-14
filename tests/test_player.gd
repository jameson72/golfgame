## Headless tests for playing the course yourself (player_golf.gd). Run from
## the project folder:
##   godot --headless --path . --script res://tests/test_player.gd
## Prints PASS/FAIL per test and a summary; exits 1 on any failure.
extends SceneTree

var T = load("res://scripts/sim/terrain.gd")
var CourseData = load("res://scripts/sim/course_data.gd")
var PlayerGolf = load("res://scripts/sim/player_golf.gd")
var GolferSim = load("res://scripts/sim/golfer_sim.gd")

var _passed := 0
var _failed := 0
var _failed_names: Array = []
var _errs: Array = []


func _initialize() -> void:
	print("== player tests ==")
	_run("caddie picks a club that reaches", _test_suggest_club)
	_run("a pure full-power strike lands where the preview says", _test_preview_matches)
	_run("bad timing curves the ball off line", _test_timing_curves)
	_run("uphill shots come down short", _test_uphill_short)
	_run("perfect putt on a flat green drops", _test_flat_putt)
	_run("putts break downhill", _test_putt_break)
	_run("putter power scale and read", _test_putt_scale)
	_run("a whole hole can be played out", _test_play_out)
	print("== %d passed, %d failed ==" % [_passed, _failed])
	if _failed > 0:
		print("Failed: " + ", ".join(PackedStringArray(_failed_names)))
		quit(1)
	else:
		quit(0)


func _run(name: String, test: Callable) -> void:
	_errs = []
	var finished = test.call()
	if finished != true:
		_errs.append("test did not finish (script error?)")
	if _errs.is_empty():
		_passed += 1
		print("PASS  " + name)
	else:
		_failed += 1
		_failed_names.append(name)
		print("FAIL  " + name)
		for e in _errs:
			print("      - " + str(e))


func _expect(cond: bool, msg: String) -> void:
	if not cond:
		_errs.append(msg)


## A flat open course: fairway across the middle, a green around (40, 20).
func _flat_course():
	var c = CourseData.new()
	c.clear()
	for y in range(14, 27):
		for x in range(4, 60):
			c.set_cell(Vector2i(x, y), T.FAIRWAY)
	for y in range(16, 25):
		for x in range(36, 46):
			c.set_cell(Vector2i(x, y), T.GREEN)
	c.tee = Vector2i(10, 20)
	c.cup = Vector2i(40, 20)
	return c


func _test_suggest_club() -> bool:
	var c = _flat_course()
	var g = PlayerGolf.new(PlayerGolf.PROS[1])
	var pos := Vector2(10.5, 20.5)
	for d in [4.0, 8.0, 12.0, 16.0, 20.0]:
		var target := pos + Vector2(d, 0)
		var club: int = g.suggest_club(c, pos, target, false)
		_expect(club != PlayerGolf.PUTTER, "no putter from the fairway (%d tiles)" % d)
		_expect(g.max_carry(c, pos, club, false) >= d or club == 1, "club %d reaches %d tiles" % [club, d])
		var p: float = g.power_for(c, pos, target, club, false)
		_expect(p > 0.0 and (p <= 1.0 or club == 1), "power %.2f for %d tiles" % [p, d])
	_expect(g.suggest_club(c, Vector2(39.5, 20.5), Vector2(40.5, 20.5), false) == PlayerGolf.PUTTER, "putter on the green")
	_expect(g.suggest_club(c, pos, pos + Vector2(24, 0), true) == PlayerGolf.DRIVER, "driver for a long tee shot")
	return true


func _test_preview_matches() -> bool:
	var c = _flat_course()
	var g = PlayerGolf.new(PlayerGolf.PROS[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pos := Vector2(10.5, 20.5)
	var target := pos + Vector2(15, 0)
	var club: int = g.suggest_club(c, pos, target, true)
	var p: float = g.power_for(c, pos, target, club, true)
	var pv: Dictionary = g.preview(c, pos, c.cell_center(c.cup), target, club, p, true)
	_expect(pv.land.distance_to(target) < 0.05, "preview lands on the aim point (%s vs %s)" % [pv.land, target])
	var err := 0.0
	for i in 30:
		var s: Dictionary = g.full_shot(c, pos, c.cell_center(c.cup), target, club, p, 0.0, true, rng)
		err += s.land.distance_to(target)
	err /= 30.0
	print("      mean landing error of a pure strike: %.2f tiles" % err)
	_expect(err < 1.2, "pure strikes land close to the preview (%.2f tiles)" % err)
	return true


func _test_timing_curves() -> bool:
	var c = _flat_course()
	var g = PlayerGolf.new(PlayerGolf.PROS[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var pos := Vector2(10.5, 20.5)
	var target := pos + Vector2(15, 0)
	var club: int = g.suggest_club(c, pos, target, true)
	var right := 0.0
	var left := 0.0
	var pure := 0.0
	for i in 20:
		right += g.full_shot(c, pos, c.cell_center(c.cup), target, club, 1.0, 0.7, true, rng).land.y - pos.y
		left += g.full_shot(c, pos, c.cell_center(c.cup), target, club, 1.0, -0.7, true, rng).land.y - pos.y
		pure += g.full_shot(c, pos, c.cell_center(c.cup), target, club, 1.0, 0.0, true, rng).land.y - pos.y
	_expect(right / 20.0 > 1.0, "late timing pushes right (+y when hitting +x): %.2f" % (right / 20.0))
	_expect(left / 20.0 < -1.0, "early timing pulls left: %.2f" % (left / 20.0))
	_expect(absf(pure / 20.0) < 0.6, "pure timing stays on line: %.2f" % (pure / 20.0))
	var mis: Dictionary = g.full_shot(c, pos, c.cell_center(c.cup), target, club, 1.0, 1.0, true, rng)
	_expect(mis.mishit, "a needle that runs out is a mishit")
	return true


func _test_uphill_short() -> bool:
	var c = _flat_course()
	# A ridge: everything from x = 20 on is 6 steps up (one step per tile ramp).
	for vy in c.H + 1:
		for vx in c.W + 1:
			c.heights[vy * (c.W + 1) + vx] = clampi(vx - 14, 0, 6)
	var g = PlayerGolf.new(PlayerGolf.PROS[1])
	var pos := Vector2(10.5, 20.5)
	var dir := Vector2(1, 0)
	var flat: float = PlayerGolf.flat_carry(c, pos, dir, 15.0)
	_expect(flat < 15.0 - 1.0, "uphill 15-tile shot comes down short (%.2f)" % flat)
	var target := pos + Vector2(15, 0)
	_expect(g.power_for(c, pos, target, 3, false) > 15.0 / g.max_carry(c, pos, 3, false),
		"uphill aim needs more power")
	return true


func _test_flat_putt() -> bool:
	var c = _flat_course()
	var g = PlayerGolf.new(PlayerGolf.PROS[2])
	var cup: Vector2 = c.cell_center(c.cup)
	var made := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 20:
		var from := cup + Vector2(-1.0, 0.0)
		# Aim at the cup and hit it a touch firm (as a good putter does).
		var s: Dictionary = g.putt(c, from, cup, cup, 1.08 / 1.5, 0.0, rng)
		if s.holed:
			made += 1
	print("      perfect 30 ft putts made: %d of 20" % made)
	_expect(made >= 12, "a perfect 30 ft putt usually drops (%d of 20)" % made)
	var short: Dictionary = PlayerGolf.roll_putt(c, cup + Vector2(-1, 0), Vector2(1, 0), PlayerGolf.putt_speed(0.5), cup)
	_expect(not short.holed and short.rest.x < cup.x, "a short putt stays short")
	var bomb: Dictionary = PlayerGolf.roll_putt(c, cup + Vector2(-1, 0), Vector2(1, 0), PlayerGolf.putt_speed(4.0), cup)
	_expect(not bomb.holed, "a putt racing past lips out")
	return true


func _test_putt_break() -> bool:
	var c = _flat_course()
	# Green tilts: ground rises toward -y (uphill is -y), 1 step per tile (as steep as the map allows).
	for vy in c.H + 1:
		for vx in c.W + 1:
			c.heights[vy * (c.W + 1) + vx] = clampi(30 - vy, 0, 12)
	var cup: Vector2 = c.cell_center(c.cup)
	var r: Dictionary = PlayerGolf.roll_putt(c, cup + Vector2(-2, 0), Vector2(1, 0), PlayerGolf.putt_speed(2.0), cup)
	_expect(not r.holed, "a straight putt on a side slope misses")
	_expect(r.rest.y > cup.y + 0.1, "it breaks downhill (+y): rest %s" % r.rest)
	var stopped: bool = r.path.size() > 2
	_expect(stopped, "the putt has a path")
	# The caddie's line allows for the break: a perfect stroke on it drops.
	var g = PlayerGolf.new()
	var from := cup + Vector2(-2, 0)
	var aim: Vector2 = g.caddie_putt_aim(c, from, cup)
	_expect(aim.y < cup.y, "the caddie aims above the cup, uphill of the break: %s" % aim)
	var read: Dictionary = PlayerGolf.roll_putt(c, from, (aim - from).normalized(),
		PlayerGolf.putt_speed(from.distance_to(aim) + PlayerGolf.PUTT_PAST), cup)
	_expect(read.holed, "a perfect stroke on the caddie's line drops")
	return true


func _test_putt_scale() -> bool:
	var a := Vector2(10, 10)
	_expect(is_equal_approx(PlayerGolf.putt_scale(a, a + Vector2(0.2, 0)), PlayerGolf.PUTT_SCALE_MIN), "short putts use the minimum scale")
	_expect(is_equal_approx(PlayerGolf.putt_scale(a, a + Vector2(10, 0)), PlayerGolf.PUTT_SCALE_MAX), "long putts are capped")
	_expect(absf(PlayerGolf.putt_power_for(a, a + Vector2(2, 0)) - (2.0 + PlayerGolf.PUTT_PAST) / 3.0) < 0.01, "aiming 2 tiles away needs about two thirds power")
	var c = _flat_course()
	var g = PlayerGolf.new()
	var cup: Vector2 = c.cell_center(c.cup)
	var read: PackedVector2Array = g.putt_read(c, cup + Vector2(-2, 0), cup, cup, 1.0 / 1.5)
	_expect(read.size() >= 2 and read[read.size() - 1].x < cup.x, "the read shows only the start of the line")
	return true


func _test_play_out() -> bool:
	# Strike everything perfectly at the caddie's aim and the hole gets finished.
	var c = CourseData.new()
	c.build_sample_course()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for h in c.hole_count():
		c.current = h
		var g = PlayerGolf.new(PlayerGolf.PROS[1])
		var cup: Vector2 = c.cell_center(c.cup)
		var pos: Vector2 = c.cell_center(c.tee)
		var on_tee := true
		var strokes := 0
		var holed := false
		while strokes < 15:
			var shot: Dictionary
			if not on_tee and c.play_at(pos) == T.GREEN:
				shot = g.putt(c, pos, cup, cup, PlayerGolf.putt_power_for(pos, cup) * 1.05, 0.0, rng)
			else:
				var sim = GolferSim.new()
				sim.skill = 0.9
				var longest: int = 0 if on_tee else 1
				var aim: Vector2 = sim.choose_target(c, pos, cup, g.max_carry(c, pos, longest, on_tee), 3.0)
				var club: int = g.suggest_club(c, pos, aim, on_tee)
				if club == PlayerGolf.PUTTER:
					shot = g.putt(c, pos, cup, cup, PlayerGolf.putt_power_for(pos, cup) * 1.05, 0.0, rng)
				else:
					shot = g.full_shot(c, pos, cup, aim, club, minf(g.power_for(c, pos, aim, club, on_tee), 1.0), 0.0, on_tee, rng)
			strokes += 1 + shot.penalty
			_expect(c.play_at(shot.rest) != T.WATER and c.play_at(shot.rest) != -1, "ball rests on dry land")
			pos = shot.rest
			on_tee = false
			if shot.holed:
				holed = true
				break
		print("      hole %d (par %d): %d strokes with perfect swings" % [h + 1, c.par(), strokes])
		_expect(holed, "hole %d gets finished" % (h + 1))
		_expect(strokes <= c.par() + 3, "perfect swings score reasonably on hole %d (%d)" % [h + 1, strokes])
	return true
