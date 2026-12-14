## Headless test suite. Run from the project folder:
##   godot --headless --path . --script res://tests/run_tests.gd
## Prints PASS/FAIL per test and a summary; exits 1 on any failure.
extends SceneTree

var T = load("res://scripts/sim/terrain.gd")
var CourseData = load("res://scripts/sim/course_data.gd")
var GolferSim = load("res://scripts/sim/golfer_sim.gd")
var Thoughts = load("res://scripts/sim/thoughts.gd")
var CourseView = load("res://scripts/view/course_view.gd")
var HoleTraits = load("res://scripts/sim/hole_traits.gd")

var _passed := 0
var _failed := 0
var _failed_names: Array = []
var _errs: Array = []


func _initialize() -> void:
	print("== golfgame tests ==")
	_run("terrain tables have one entry per terrain", _test_terrain_tables)
	_run("course_data clear()", _test_clear)
	_run("course_data paint()", _test_paint)
	_run("course_data tee/cup on current hole", _test_tee_cup)
	_run("course_data add_hole/remove_current_hole", _test_add_remove_holes)
	_run("course_data hole_problem messages", _test_hole_problem)
	_run("course_data par_of thresholds", _test_par_thresholds)
	_run("course_data to_dict/from_dict round trip", _test_dict_round_trip)
	_run("course_data save_to/load_from round trip", _test_save_load)
	_run("course_data from_dict rejects bad saves", _test_from_dict_rejects)
	_run("course_view to_view/from_view inverse", _test_view_inverse)
	_run("course_view screen_to_tile(tile_to_screen(p))", _test_screen_round_trip)
	_run("course_view view_size swaps for odd rotations", _test_view_size)
	_run("course_view map corners map to view corners", _test_view_corners)
	_run("golfer_sim sample course holes are playable", _test_sample_playable)
	_run("golfer_sim result fields are sensible", _test_result_fields)
	_run("golfer_sim shots never rest off map or in water", _test_rest_positions)
	_run("golfer_sim water drop lands on dry ground", _test_water_drop)
	_run("golfer_sim experts beat beginners on every hole", _test_skill_averages)
	_run("thoughts hole_thought gives a line", _test_hole_thought)
	_run("thoughts summarize counts water/sand", _test_summarize)
	_run("hole_traits spots island greens, doglegs, trees and open holes", _test_hole_traits)
	_run("9-hole showcase course is complete and varied", _test_sample_nine)
	_run("hills: heights, slopes, levelling, saves", _test_hills)
	_run("hills: uphill plays longer, putts break, picking works", _test_hill_play)
	print("== %d passed, %d failed ==" % [_passed, _failed])
	if _failed > 0:
		print("Failed: " + ", ".join(PackedStringArray(_failed_names)))
		quit(1)
	else:
		quit(0)


# --- Harness -----------------------------------------------------------------

func _run(name: String, test: Callable) -> void:
	_errs = []
	# A test returns true when it ran to the end. A script error aborts the test
	# function and returns null, which counts as a failure.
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


func _expect_eq(got, want, msg: String) -> void:
	if typeof(got) != typeof(want) or got != want:
		_errs.append("%s: got %s, want %s" % [msg, str(got), str(want)])


func _new_course():
	return CourseData.new()


## Finds a tee/cup pair on an empty course whose rounded yardage is closest to
## the target. Returns [tee, cup, yards].
func _pair_for_yards(c, target: int) -> Array:
	var tee := Vector2i(0, 0)
	var best := [tee, tee, -1]
	var best_err := INF
	for y in c.H:
		for x in c.W:
			var cup := Vector2i(x, y)
			var yd := roundi(c.cell_center(tee).distance_to(c.cell_center(cup)) * c.YARDS_PER_TILE)
			var err := absi(yd - target)
			if err < best_err:
				best_err = err
				best = [tee, cup, yd]
	return best


# --- terrain / course_data ---------------------------------------------------

func _test_terrain_tables() -> bool:
	var n: int = T.NAMES.size()
	_expect_eq(n, T.PATH + 1, "terrain count matches the enum")
	for arr in [T.COLORS, T.LIE_DISTANCE, T.LIE_SPREAD, T.ROLL, T.AVOID]:
		_expect_eq(arr.size(), n, "table size")
	return true


func _test_clear() -> bool:
	var c = _new_course()
	c.set_cell(Vector2i(3, 3), T.SAND)
	c.add_hole()
	c.clear()
	_expect_eq(c.tiles.size(), c.W * c.H, "tile count")
	var all_rough := true
	for t in c.tiles:
		if t != T.ROUGH:
			all_rough = false
	_expect(all_rough, "every tile is rough after clear()")
	_expect_eq(c.hole_count(), 1, "hole count after clear()")
	_expect_eq(c.current, 0, "current after clear()")
	_expect_eq(c.holes[0].tee, Vector2i(-1, -1), "empty tee")
	_expect_eq(c.holes[0].cup, Vector2i(-1, -1), "empty cup")
	_expect(not c.has_hole(), "cleared hole is not ready")
	_expect_eq(c.get_cell(Vector2i(-1, 0)), -1, "off-map cell")
	_expect_eq(c.get_at(Vector2(c.W + 0.1, 0.5)), -1, "off-map point")
	_expect_eq(c.get_at(Vector2(-0.01, 0.5)), -1, "point just left of the map")
	return true


func _test_paint() -> bool:
	var c = _new_course()
	var fired := [0]
	c.changed.connect(func(): fired[0] += 1)
	c.paint(Vector2i(10, 10), T.SAND, 0)
	_expect_eq(c.get_cell(Vector2i(10, 10)), T.SAND, "radius 0 paints the center")
	_expect_eq(c.get_cell(Vector2i(11, 10)), T.ROUGH, "radius 0 paints only the center")
	_expect(fired[0] >= 1, "paint emits changed")
	c.paint(Vector2i(20, 20), T.WATER, 2)
	for d in [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(1, 1), Vector2i(-1, -1)]:
		_expect_eq(c.get_cell(Vector2i(20, 20) + d), T.WATER, "radius 2 covers %s" % str(d))
	_expect_eq(c.get_cell(Vector2i(22, 22)), T.ROUGH, "radius 2 skips the far corner")
	_expect_eq(c.get_cell(Vector2i(23, 20)), T.ROUGH, "radius 2 stops at 2")
	# Painting at the edge must not wrap or crash.
	c.paint(Vector2i(0, 0), T.GREEN, 3)
	_expect_eq(c.get_cell(Vector2i(0, 0)), T.GREEN, "corner painted")
	_expect_eq(c.get_cell(Vector2i(c.W - 1, 0)), T.ROUGH, "no wrap to the right edge")
	_expect_eq(c.get_cell(Vector2i(c.W - 1, 1)), T.ROUGH, "no wrap to the previous row")
	_expect_eq(c.tiles.size(), c.W * c.H, "tile count unchanged")
	return true


func _test_tee_cup() -> bool:
	var c = _new_course()
	c.tee = Vector2i(2, 3)
	c.cup = Vector2i(12, 3)
	_expect_eq(c.holes[0].tee, Vector2i(2, 3), "tee stored in hole 0")
	_expect_eq(c.holes[0].cup, Vector2i(12, 3), "cup stored in hole 0")
	_expect(c.has_hole(), "hole 0 ready")
	_expect_eq(c.hole_yards(), 100, "10 tiles is 100 yards")
	c.add_hole()
	_expect_eq(c.current, 1, "add_hole selects the new hole")
	_expect_eq(c.tee, Vector2i(-1, -1), "new hole has no tee")
	c.tee = Vector2i(5, 5)
	c.cup = Vector2i(6, 6)
	_expect_eq(c.holes[1].tee, Vector2i(5, 5), "tee stored in hole 1")
	_expect_eq(c.holes[0].tee, Vector2i(2, 3), "hole 0 untouched")
	c.current = 0
	_expect_eq(c.cup, Vector2i(12, 3), "reading cup follows current")
	return true


func _test_add_remove_holes() -> bool:
	var c = _new_course()
	for i in 30:
		c.add_hole()
	_expect_eq(c.hole_count(), c.MAX_HOLES, "add_hole stops at MAX_HOLES")
	_expect_eq(c.current, c.MAX_HOLES - 1, "current on last hole")
	_expect_eq(c.add_hole(), c.MAX_HOLES - 1, "add_hole at max returns current")

	# Remove the last hole: current must stay in range.
	c.remove_current_hole()
	_expect_eq(c.hole_count(), c.MAX_HOLES - 1, "remove last hole")
	_expect_eq(c.current, c.MAX_HOLES - 2, "current clamped after removing the last hole")

	# Remove a middle hole: the next one slides into its place.
	c.clear()
	c.tee = Vector2i(1, 1)
	c.add_hole()
	c.tee = Vector2i(2, 2)
	c.add_hole()
	c.tee = Vector2i(3, 3)
	c.current = 1
	c.remove_current_hole()
	_expect_eq(c.hole_count(), 2, "middle hole removed")
	_expect_eq(c.current, 1, "current stays at index 1")
	_expect_eq(c.tee, Vector2i(3, 3), "next hole slid into place")
	_expect_eq(c.holes[0].tee, Vector2i(1, 1), "first hole untouched")

	# Removing the only hole leaves one empty hole.
	c.clear()
	c.tee = Vector2i(4, 4)
	c.cup = Vector2i(8, 4)
	c.remove_current_hole()
	_expect_eq(c.hole_count(), 1, "one hole remains after removing the only hole")
	_expect_eq(c.current, 0, "current is 0")
	_expect_eq(c.tee, Vector2i(-1, -1), "remaining hole is empty")
	_expect_eq(c.cup, Vector2i(-1, -1), "remaining hole cup is empty")
	return true


func _test_hole_problem() -> bool:
	var c = _new_course()
	_expect_eq(c.hole_problem(0), "needs a tee and a cup", "empty hole")
	c.tee = Vector2i(2, 2)
	_expect_eq(c.hole_problem(0), "needs a tee and a cup", "tee only")
	c.cup = Vector2i(20, 2)
	_expect_eq(c.hole_problem(0), "cup must sit on a green", "cup on rough")
	c.paint(Vector2i(20, 2), T.GREEN, 1)
	_expect_eq(c.hole_problem(0), "", "cup on green")
	c.cup = Vector2i(c.W, 2)
	_expect_eq(c.hole_problem(0), "needs a tee and a cup", "cup off the map")
	return true


func _test_par_thresholds() -> bool:
	var c = _new_course()
	var cases := [[250, 3], [251, 4], [470, 4], [471, 5], [100, 3], [600, 5]]
	for pc in cases:
		var pair := _pair_for_yards(c, pc[0])
		c.tee = pair[0]
		c.cup = pair[1]
		var yd: int = c.hole_yards_of(0)
		_expect_eq(yd, pair[2], "yardage helper agrees")
		if yd != pc[0]:
			print("      (note: %d yds not reachable, using %d)" % [pc[0], yd])
		var want := 3 if yd <= 250 else (4 if yd <= 470 else 5)
		_expect_eq(c.par_of(0), want, "par for %d yds" % yd)
		if yd == pc[0]:
			_expect_eq(c.par_of(0), pc[1], "par for exactly %d yds" % pc[0])
		_expect_eq(c.par(), c.par_of(0), "par() follows current")
	return true


func _test_dict_round_trip() -> bool:
	var a = _new_course()
	a.build_sample_course()
	a.paint(Vector2i(1, 1), T.TREES, 1)
	a.add_hole()
	a.tee = Vector2i(3, 4)
	var d: Dictionary = a.to_dict()
	# Go through JSON like the save file does, so numbers become floats.
	var parsed = JSON.parse_string(JSON.stringify(d))
	var b = _new_course()
	_expect_eq(b.from_dict(parsed), "", "from_dict succeeds")
	_expect(b.tiles == a.tiles, "tiles preserved")
	_expect_eq(b.hole_count(), a.hole_count(), "hole count preserved")
	for i in a.hole_count():
		_expect_eq(b.holes[i].tee, a.holes[i].tee, "hole %d tee" % i)
		_expect_eq(b.holes[i].cup, a.holes[i].cup, "hole %d cup" % i)
		_expect(typeof(b.holes[i].tee) == TYPE_VECTOR2I, "hole %d tee is Vector2i" % i)
	_expect_eq(b.current, 0, "current reset to 0")
	return true


func _test_save_load() -> bool:
	var path := "user://__test_course_%d.json" % Time.get_ticks_usec()
	var a = _new_course()
	a.build_sample_course()
	a.paint(Vector2i(30, 20), T.SAND, 2)
	_expect_eq(a.save_to(path), "", "save_to succeeds")
	_expect(FileAccess.file_exists(path), "save file exists")
	var b = _new_course()
	_expect_eq(b.load_from(path), "", "load_from succeeds")
	_expect(b.tiles == a.tiles, "tiles preserved through file")
	_expect_eq(b.hole_count(), a.hole_count(), "holes preserved through file")
	for i in mini(a.hole_count(), b.hole_count()):
		_expect_eq(b.holes[i].tee, a.holes[i].tee, "hole %d tee through file" % i)
		_expect_eq(b.holes[i].cup, a.holes[i].cup, "hole %d cup through file" % i)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_expect(not FileAccess.file_exists(path), "temp file deleted")
	_expect_eq(b.load_from(path), "no saved course yet", "missing file message")
	# Garbage file.
	print("      (a 'Parse JSON failed' engine error below is expected)")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("not json at all")
	f = null
	_expect_eq(b.load_from(path), "save file is not valid JSON", "garbage file message")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_expect(not FileAccess.file_exists(path), "garbage temp file deleted")
	return true


func _test_from_dict_rejects() -> bool:
	var a = _new_course()
	a.build_sample_course()
	var good: Dictionary = a.to_dict()
	var b = _new_course()
	b.paint(Vector2i(5, 5), T.WATER, 0)
	var before: PackedByteArray = b.tiles.duplicate()

	var d := good.duplicate()
	d.version = a.SAVE_VERSION + 1
	_expect_eq(b.from_dict(d), "unknown save version", "wrong version")
	d = good.duplicate()
	d.erase("version")
	_expect_eq(b.from_dict(d), "unknown save version", "missing version")
	d = good.duplicate()
	d.w = a.W + 1
	_expect_eq(b.from_dict(d), "saved map is a different size", "wrong width")
	d = good.duplicate()
	d.h = a.H - 1
	_expect_eq(b.from_dict(d), "saved map is a different size", "wrong height")
	d = good.duplicate()
	d.tiles = Marshalls.raw_to_base64(PackedByteArray([1, 2, 3]))
	_expect_eq(b.from_dict(d), "tile data is damaged", "short tile data")
	_expect(b.tiles == before, "rejected loads leave tiles alone")
	_expect_eq(b.hole_count(), 1, "rejected loads leave holes alone")
	return true


# --- course_view -------------------------------------------------------------

const VIEW_POINTS := [
	Vector2(0, 0), Vector2(0.5, 0.5), Vector2(10.25, 3.75), Vector2(63.9, 43.9),
	Vector2(64, 44), Vector2(31.5, 0.1), Vector2(1, 43), Vector2(-2.5, 7), Vector2(70, -3),
]


func _make_view():
	var v = CourseView.new()
	v.course = _new_course()
	return v


func _near(a: Vector2, b: Vector2, eps := 1e-3) -> bool:
	return a.distance_to(b) <= eps


func _test_view_inverse() -> bool:
	var v = _make_view()
	for r in 4:
		v.rotation_steps = r
		for p in VIEW_POINTS:
			var back: Vector2 = v.from_view(v.to_view(p))
			_expect(_near(back, p, 1e-5), "rot %d: from_view(to_view(%s)) = %s" % [r, p, back])
			var fwd: Vector2 = v.to_view(v.from_view(p))
			_expect(_near(fwd, p, 1e-5), "rot %d: to_view(from_view(%s)) = %s" % [r, p, fwd])
	v.rotation_steps = 5
	_expect_eq(v.rotation_steps, 1, "rotation_steps wraps 5 -> 1")
	v.rotation_steps = -1
	_expect_eq(v.rotation_steps, 3, "rotation_steps wraps -1 -> 3")
	v.free()
	return true


func _test_screen_round_trip() -> bool:
	var v = _make_view()
	for r in 4:
		v.rotation_steps = r
		for p in VIEW_POINTS:
			var back: Vector2 = v.screen_to_tile(v.tile_to_screen(p))
			_expect(_near(back, p), "rot %d: screen_to_tile(tile_to_screen(%s)) = %s" % [r, p, back])
		# Cell centres come back to the same cell.
		for cell in [Vector2i(0, 0), Vector2i(5, 9), Vector2i(63, 43), Vector2i(40, 2)]:
			var s: Vector2 = v.tile_to_screen(v.course.cell_center(cell))
			_expect_eq(v.screen_to_cell(s), cell, "rot %d: screen_to_cell of cell centre" % r)
	v.free()
	return true


func _test_view_size() -> bool:
	var v = _make_view()
	var c = v.course
	for r in 4:
		v.rotation_steps = r
		var want := Vector2(c.W, c.H) if r % 2 == 0 else Vector2(c.H, c.W)
		_expect_eq(v.view_size(), want, "view_size at rotation %d" % r)
	v.free()
	return true


func _test_view_corners() -> bool:
	var v = _make_view()
	var c = v.course
	var map_corners := [Vector2(0, 0), Vector2(c.W, 0), Vector2(c.W, c.H), Vector2(0, c.H)]
	for r in 4:
		v.rotation_steps = r
		var vs: Vector2 = v.view_size()
		var view_corners := [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]
		var hit := []
		for mc in map_corners:
			var vc: Vector2 = v.to_view(mc)
			var found := -1
			for i in 4:
				if _near(vc, view_corners[i], 1e-5):
					found = i
			_expect(found != -1, "rot %d: map corner %s -> %s is not a view corner" % [r, mc, vc])
			if found != -1:
				hit.append(found)
		var unique := {}
		for h in hit:
			unique[h] = true
		_expect_eq(unique.size(), 4, "rot %d: corners map one to one" % r)
		# Every map cell centre lands inside the view rectangle.
		for cell in [Vector2i(0, 0), Vector2i(c.W - 1, 0), Vector2i(0, c.H - 1), Vector2i(c.W - 1, c.H - 1)]:
			var vp: Vector2 = v.to_view(c.cell_center(cell))
			_expect(vp.x > 0 and vp.y > 0 and vp.x < vs.x and vp.y < vs.y, "rot %d: cell %s inside view" % [r, cell])
	v.free()
	return true


# --- golfer_sim --------------------------------------------------------------

func _sample():
	var c = _new_course()
	c.build_sample_course()
	return c


func _play(c, hole: int, skill: float, rng: RandomNumberGenerator) -> Dictionary:
	c.current = hole
	var g = GolferSim.new()
	g.skill = skill
	return g.play(c, rng)


func _test_sample_playable() -> bool:
	var c = _sample()
	_expect_eq(c.hole_count(), 3, "sample course has 3 holes")
	for i in c.hole_count():
		_expect_eq(c.hole_problem(i), "", "sample hole %d problem" % (i + 1))
		_expect(c.get_cell(c.holes[i].tee) != T.WATER, "sample hole %d tee not in water" % (i + 1))
	var pars := []
	for i in c.hole_count():
		pars.append(c.par_of(i))
	print("      sample pars: %s, yards: %s" % [pars, [c.hole_yards_of(0), c.hole_yards_of(1), c.hole_yards_of(2)]])
	_expect_eq(pars, [4, 3, 5], "sample pars match the comment (dogleg 4, par 3, par 5)")
	return true


func _test_result_fields() -> bool:
	var c = _sample()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for i in c.hole_count():
		for skill in [0.0, 0.5, 1.0]:
			for n in 20:
				var r := _play(c, i, skill, rng)
				for k in ["strokes", "par", "holed", "shots"]:
					_expect(r.has(k), "result has %s" % k)
				_expect_eq(r.par, c.par_of(i), "result par")
				_expect(r.shots.size() >= 1, "at least one shot")
				var pen := 0
				for s in r.shots:
					for k in ["from", "land", "rest", "kind", "club", "lie", "outcome", "yards", "holed", "penalty"]:
						_expect(s.has(k), "shot has %s" % k)
					_expect(s.kind == "full" or s.kind == "putt", "shot kind %s" % s.kind)
					_expect(s.outcome != "", "shot has an outcome")
					_expect(int(s.yards) >= 0, "shot yards >= 0")
					if s.kind == "putt":
						_expect(s.has("feet"), "putt has feet")
					pen += int(s.penalty)
				_expect(r.shots[0].kind == "full" and r.shots[0].lie == "Tee", "first shot is a full shot from the tee")
				_expect(r.shots[0].from == c.cell_center(c.holes[i].tee), "first shot starts at the tee")
				_expect_eq(r.strokes, r.shots.size() + pen, "strokes = shots + penalties")
				var holed_shots := 0
				for s in r.shots:
					if s.holed:
						holed_shots += 1
				_expect_eq(holed_shots, 1 if r.holed else 0, "holed shot count")
				if r.holed:
					_expect(r.shots[-1].holed, "last shot holed")
					_expect(r.shots[-1].rest == c.cell_center(c.holes[i].cup), "holed ball rests at the cup")
				else:
					_expect(r.strokes >= GolferSim.MAX_STROKES, "picked up only after MAX_STROKES")
				_expect(r.strokes <= GolferSim.MAX_STROKES + 1, "strokes %d within MAX_STROKES + one penalty" % r.strokes)
				# Each shot starts where the last one came to rest.
				for k in range(1, r.shots.size()):
					_expect(r.shots[k].from == r.shots[k - 1].rest, "shot %d starts at previous rest" % k)
	return true


func _test_rest_positions() -> bool:
	var c = _sample()
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var bad := 0
	var total := 0
	var golfers := 0
	var bad_golfers := 0
	for i in c.hole_count():
		for skill in [0.0, 0.25, 0.5, 0.75, 1.0]:
			for n in 100:
				var r := _play(c, i, skill, rng)
				golfers += 1
				var bad_before := bad
				for s in r.shots:
					total += 1
					var t: int = c.get_at(s.rest)
					if t == -1 or t == T.WATER:
						bad += 1
						if bad <= 5:
							_errs.append("hole %d skill %.2f: %s shot from %s rests at %s on %s (%s)" % [
								i + 1, skill, s.kind, s.from, s.rest, "off map" if t == -1 else "water", s.outcome])
				if bad > bad_before:
					bad_golfers += 1
	if bad > 0:
		_errs.append("%d bad rests in total, from %d of %d golfers" % [bad, bad_golfers, golfers])
	print("      checked %d shots from %d golfers" % [total, golfers])
	return true


## Every water tile centre on the sample course, dropped back towards each tee,
## must give a dry, on-map ball.
func _test_water_drop() -> bool:
	var c = _sample()
	var g = GolferSim.new()
	var froms: Array = []
	for h in c.holes:
		froms.append(c.cell_center(h.tee))
		froms.append(c.cell_center(h.cup))
	var checked := 0
	for y in c.H:
		for x in c.W:
			if c.get_cell(Vector2i(x, y)) != T.WATER:
				continue
			var land: Vector2 = c.cell_center(Vector2i(x, y))
			for f in froms:
				var p: Vector2 = g._drop_from_water(c, land, f)
				var t: int = c.get_at(p)
				checked += 1
				_expect(t != T.WATER and t != -1, "drop from %s back towards %s gives %s on %s" % [
					land, f, p, "water" if t == T.WATER else "off map" if t == -1 else T.NAMES[t]])
	print("      checked %d drops" % checked)
	return true


func _test_skill_averages() -> bool:
	var c = _sample()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var skills := [0.0, 0.5, 1.0]
	var n := 200
	var avg := {}
	print("      average strokes over %d golfers (picked-up count in brackets):" % n)
	print("      hole  par  yards  skill0.0       skill0.5       skill1.0")
	for i in c.hole_count():
		var line := "      %-4d  %-3d  %-5d" % [i + 1, c.par_of(i), c.hole_yards_of(i)]
		for skill in skills:
			var sum := 0
			var picked := 0
			for k in n:
				var r := _play(c, i, skill, rng)
				sum += r.strokes
				if not r.holed:
					picked += 1
			var a := float(sum) / n
			avg[[i, skill]] = a
			line += "  %5.2f (%3d)  " % [a, picked]
		print(line)
	for i in c.hole_count():
		_expect(avg[[i, 1.0]] < avg[[i, 0.0]], "hole %d: experts %.2f should beat beginners %.2f" % [i + 1, avg[[i, 1.0]], avg[[i, 0.0]]])
	return true


# --- thoughts ----------------------------------------------------------------

func _shot(kind: String, lie: String, outcome: String, holed := false, penalty := 0, feet := 0) -> Dictionary:
	var s := {"from": Vector2.ZERO, "land": Vector2.ZERO, "rest": Vector2.ZERO, "kind": kind,
		"club": "Putter" if kind == "putt" else "Driver", "lie": lie, "outcome": outcome,
		"yards": 0, "holed": holed, "penalty": penalty}
	if kind == "putt":
		s.feet = feet
	return s


func _test_hole_thought() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var ace := {"strokes": 1, "par": 3, "holed": true, "shots": [_shot("full", "Tee", "Holed out!", true)]}
	var water := {"strokes": 5, "par": 4, "holed": true, "shots": [
		_shot("full", "Tee", "Water, +1", false, 1),
		_shot("full", "Rough", "Green"),
		_shot("putt", "Green", "Missed, 3 ft left", false, 0, 12),
		_shot("putt", "Green", "Holed", true, 0, 3)]}
	var picked := {"strokes": 10, "par": 4, "holed": false, "shots": []}
	for k in 10:
		picked.shots.append(_shot("full", "Trees" if k > 0 else "Tee", "Trees"))
	var cases := {"hole in one": ace, "water": water, "picked up": picked}
	for name in cases:
		for k in 10:
			var line = Thoughts.hole_thought(cases[name], rng)
			_expect(typeof(line) == TYPE_STRING and line != "", "%s gives a non-empty line" % name)
	_expect(Thoughts.hole_thought(ace, rng).contains("hole in one"), "ace thought mentions the hole in one")
	var wl: String = Thoughts.hole_thought(water, rng).to_lower()
	_expect(wl.contains("water") or wl.contains("pond"), "water thought mentions water: %s" % wl)
	_expect_eq(Thoughts.scorecard_word(picked), "Picked up", "scorecard word for picked up")
	_expect_eq(Thoughts.scorecard_word(ace), "Hole in one!", "scorecard word for ace")
	_expect_eq(Thoughts.scorecard_word(water), "Bogey", "scorecard word for bogey")
	return true


func _test_summarize() -> bool:
	var r := {"strokes": 8, "par": 4, "holed": true, "shots": [
		_shot("full", "Tee", "Water, +1", false, 1),
		_shot("full", "Rough", "Sand"),
		_shot("full", "Sand", "Water, +1", false, 1),
		_shot("full", "Sand", "Out of bounds, +1", false, 1),
		_shot("full", "Sand", "Green"),
		_shot("putt", "Green", "Holed", true, 0, 25)]}
	var f: Dictionary = Thoughts.summarize(r)
	_expect_eq(f.water, 2, "water count")
	_expect_eq(f.sand, 3, "sand count")
	_expect_eq(f.oob, 1, "oob count")
	_expect_eq(f.trees, 0, "trees count")
	_expect_eq(f.putts, 1, "putt count")
	_expect_eq(f.long_putt_made, true, "long putt made")
	_expect_eq(f.diff, 4, "diff")
	_expect_eq(f.holed, true, "holed")
	return true


func _test_hole_traits() -> bool:
	var c = CourseData.new()
	c.clear()
	_expect(HoleTraits.traits_of(c, 0).is_empty(), "unfinished hole has no traits")
	c.holes[0].tee = Vector2i(10, 20)
	c.holes[0].cup = Vector2i(25, 20)
	c._paint_disc(Vector2(25.5, 20.5), 4.0, T.WATER)
	c._paint_disc(Vector2(25.5, 20.5), 2.0, T.GREEN)
	_expect(HoleTraits.traits_of(c, 0).has("island_green"), "island green")

	c.clear()
	c.holes[0].tee = Vector2i(5, 5)
	c.holes[0].cup = Vector2i(40, 5)
	c._paint_capsule(Vector2(8, 5.5), Vector2(38, 5.5), 2.0, T.FAIRWAY)
	c._paint_disc(Vector2(40.5, 5.5), 2.0, T.GREEN)
	_expect_eq(HoleTraits.traits_of(c, 0), ["wide_open"], "plain straight hole is wide open")
	c._paint_capsule(Vector2(8, 1.5), Vector2(38, 1.5), 1.0, T.TREES)
	c._paint_capsule(Vector2(8, 9.5), Vector2(38, 9.5), 1.0, T.TREES)
	_expect_eq(HoleTraits.traits_of(c, 0), ["tree_lined"], "woods both sides")

	c.clear()
	c.holes[0].tee = Vector2i(5, 30)
	c.holes[0].cup = Vector2i(30, 10)
	c._paint_capsule(Vector2(5.5, 28), Vector2(5.5, 12), 2.0, T.FAIRWAY)
	c._paint_capsule(Vector2(5.5, 10.5), Vector2(28, 10.5), 2.0, T.FAIRWAY)
	c._paint_disc(Vector2(30.5, 10.5), 2.0, T.GREEN)
	c._paint_disc(Vector2(30.5, 13.5), 1.2, T.SAND)
	c._paint_disc(Vector2(33.5, 10.5), 1.2, T.SAND)
	var tr: Array = HoleTraits.traits_of(c, 0)
	_expect(tr.has("dogleg") and tr.has("guarded_green"), "dogleg with bunkers: %s" % str(tr))

	# A pro likes a hard hole more than a weekend duffer does.
	var GT = load("res://scripts/sim/golfer_types.gd")
	var pro: float = HoleTraits.points_for(["island_green"], GT.get_type("touring_pro").taste)
	var duffer: float = HoleTraits.points_for(["island_green"], GT.get_type("weekend_duffer").taste)
	_expect(pro > 0.0 and duffer < 0.0, "island green: pro %.1f, duffer %.1f" % [pro, duffer])
	return true


func _test_sample_nine() -> bool:
	var c = CourseData.new()
	c.build_sample_nine()
	_expect_eq(c.hole_count(), 9, "nine holes")
	var pars := {}
	var all_traits := {}
	for i in 9:
		_expect_eq(c.hole_problem(i), "", "hole %d is playable" % (i + 1))
		pars[c.par_of(i)] = true
		for t in HoleTraits.traits_of(c, i):
			all_traits[t] = true
	_expect(pars.has(3) and pars.has(4) and pars.has(5), "pars 3, 4 and 5")
	for t in ["island_green", "dogleg", "tree_lined", "wide_open", "risk_reward", "guarded_green", "water_carry"]:
		_expect(all_traits.has(t), "has a %s hole" % t)
	_expect_eq(c.buildings.size(), 4, "four buildings placed")
	var counts: Dictionary = c.building_counts()
	_expect(counts.get("restroom_hut", 0) > 0 and counts.get("snack_stand", 0) > 0, "restrooms and food for 9 holes")
	var sim = GolferSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	sim.skill = 0.5
	for i in 9:
		c.current = i
		var r: Dictionary = sim.play(c, rng)
		_expect(r.strokes >= 1 and r.strokes <= 12, "hole %d plays in a sane number of strokes" % (i + 1))
	return true


func _neighbours_ok(c) -> bool:
	for y in c.H + 1:
		for x in c.W + 1:
			var h: int = c.vertex_height(Vector2i(x, y))
			if x < c.W and absi(h - c.vertex_height(Vector2i(x + 1, y))) > 1:
				return false
			if y < c.H and absi(h - c.vertex_height(Vector2i(x, y + 1))) > 1:
				return false
	return true


func _test_hills() -> bool:
	var c = CourseData.new()
	c.clear()
	_expect(not c.has_hills(), "new course is flat")
	for k in 5:
		c.raise_cells(c.cells_in_brush(Vector2i(20, 20), 2), 1)
	_expect_eq(c.vertex_height(Vector2i(20, 20)), 5, "raised five steps")
	_expect(_neighbours_ok(c), "no cliffs after raising")
	_expect(c.height_at(Vector2(20, 20)) > c.height_at(Vector2(10, 20)), "hill is higher than the flat")
	_expect(c.slope_at(Vector2(16.5, 20.5)).x > 0.0, "slope points uphill toward the hill")
	for k in 9:
		c.raise_cells(c.cells_in_brush(Vector2i(20, 20), 0), 1)
	_expect(c.vertex_height(Vector2i(20, 20)) <= c.MAX_HEIGHT, "height capped")
	_expect(_neighbours_ok(c), "no cliffs at the top")
	c.raise_cells(c.cells_in_brush(Vector2i(20, 20), 0), -1)
	_expect(_neighbours_ok(c), "no cliffs after lowering")
	c.level_cells(c.cells_in_brush(Vector2i(20, 20), 3), 2)
	_expect_eq(c.vertex_height(Vector2i(20, 20)), 2, "levelled to 2")
	_expect(c.cell_level(Vector2i(20, 20)), "levelled cell is level")
	_expect(_neighbours_ok(c), "no cliffs after levelling")

	# Water lies flat when painted.
	c.paint_cells(c.cells_in_brush(Vector2i(18, 22), 1), T.WATER)
	for cell in c.cells_in_brush(Vector2i(18, 22), 1):
		_expect(c.cell_level(cell), "water cell %s is level" % str(cell))

	# Buildings need level ground.
	c.raise_cells(c.cells_in_brush(Vector2i(41, 10), 0), 1)
	_expect(c.building_problem("restroom_hut", Vector2i(40, 10), 0) != "", "no building on a slope")
	_expect_eq(c.building_problem("restroom_hut", Vector2i(50, 30), 0), "", "building on the flat is fine")

	# Save and load keep heights; old saves load flat.
	var d: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 = CourseData.new()
	_expect_eq(c2.from_dict(d), "", "loads")
	_expect_eq(c2.heights, c.heights, "heights saved")
	d.erase("heights")
	d.version = 3
	_expect_eq(c2.from_dict(d), "", "version 3 loads")
	_expect(not c2.has_hills(), "old save is flat")
	d.heights = Marshalls.raw_to_base64(PackedByteArray([1, 2, 3]))
	d.version = 4
	_expect(c2.from_dict(d) != "", "damaged heights rejected")
	return true


func _test_hill_play() -> bool:
	var c = CourseData.new()
	c.build_sample_course()
	c.current = 0
	var tee: Vector2 = c.cell_center(c.holes[0].tee)
	var cup: Vector2 = c.cell_center(c.holes[0].cup)
	for k in 6:
		c.raise_cells(c.cells_in_brush(c.holes[0].cup, 6), 1)
	_expect(c.plays_like_of(0) > c.hole_yards_of(0), "uphill hole plays longer")
	_expect(c.elevation_yards(cup, tee) < 0.0, "downhill plays shorter")
	_expect(HoleTraits.traits_of(c, 0).has("uphill"), "uphill trait")

	# Picking: screen_to_tile undoes tile_to_screen on a hill, in every rotation.
	var v = CourseView.new()
	v.course = c
	for r in 4:
		v.rotation_steps = r
		for p in [cup, cup + Vector2(2.3, -1.7), tee]:
			var back: Vector2 = v.screen_to_tile(v.tile_to_screen(p))
			_expect(back.distance_to(p) < 0.05, "pick %s at rotation %d (got %s)" % [str(p), r, str(back)])
	v.free()

	# A green tilted across the line makes putts harder.
	var sim = GolferSim.new()
	sim.skill = 0.5
	var flat = CourseData.new()
	flat.build_sample_course()
	var tilted = CourseData.new()
	tilted.build_sample_course()
	for k in 2:
		tilted.raise_cells(tilted.cells_in_brush(tilted.holes[0].cup + Vector2i(0, -3), 2), 1)
	var putts_flat := 0
	var putts_tilt := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for k in 300:
		for s in sim.play(flat, rng).shots:
			putts_flat += 1 if s.kind == "putt" else 0
	rng.seed = 21
	for k in 300:
		for s in sim.play(tilted, rng).shots:
			putts_tilt += 1 if s.kind == "putt" else 0
	_expect(putts_tilt > putts_flat, "more putts on a tilted green (%d vs %d)" % [putts_tilt, putts_flat])
	return true

