## Headless tests for inspecting golfers live: per-golfer profiles from the
## club's day, shot reactions on the timeline, and what the crowd reports about
## a golfer as the replay runs. Run from the project folder:
##   godot --headless --path . --script res://tests/test_golfers_live.gd
extends SceneTree

var CourseData = load("res://scripts/sim/course_data.gd")
var Club = load("res://scripts/sim/club.gd")
var Opinions = load("res://scripts/sim/opinions.gd")
var Crowd = load("res://scripts/view/crowd.gd")
var CourseView = load("res://scripts/view/course_view.gd")

var _passed := 0
var _failed := 0
var _errs: Array = []


func _initialize() -> void:
	print("== live golfer tests ==")
	_run("profiles: one per golfer, mood ends on satisfaction", _test_profiles)
	_run("timeline: golfers linked, holes timed, reactions in order", _test_timeline)
	_run("shot reactions", _test_reactions)
	_run("crowd: info and picking follow the replay", _test_crowd)
	print("== %d passed, %d failed ==" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _day() -> Array:
	var c = CourseData.new()
	c.build_sample_nine()
	var club = Club.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return [c, club.simulate_day(c, rng, true)]


func _test_profiles() -> bool:
	var r: Dictionary = _day()[1]
	_expect(r.golfers.size() > 0, "golfers came")
	for g in r.golfers:
		_expect(g.has("profile"), "profile for %s" % g.name)
		var p: Dictionary = g.profile
		_expect_eq(p.holes.size(), g.rounds.size(), "a view per hole played")
		_expect(p.start_mood >= 0.0 and p.start_mood <= 100.0, "start mood in range")
		for h in p.holes:
			_expect(h.mood >= 0.0 and h.mood <= 100.0, "mood in range")
			_expect(h.verdict != "", "verdict")
		_expect_eq(roundi(p.holes[-1].mood), g.satisfaction, "last mood = satisfaction")
		_expect(p.comment != "" and not p.club_notes.is_empty(), "club comment and notes")
	# Without keep_shots nothing extra is stored.
	var c = CourseData.new()
	c.build_sample_nine()
	var plain: Dictionary = Club.new().simulate_day(c, RandomNumberGenerator.new(), false)
	_expect(plain.golfers.is_empty() or not plain.golfers[0].has("profile"), "no profile without keep_shots")
	return true


func _test_timeline() -> bool:
	var r: Dictionary = _day()[1]
	var n_react := 0
	for a in r.timeline.actors:
		if a.has("staff"):
			continue
		_expect(a.gi >= 0 and r.golfers[a.gi].name == a.name, "actor linked to its golfer")
		_expect_eq(a.holes.size(), r.golfers[a.gi].rounds.size(), "timed holes")
		var last := -1.0
		for h in a.holes:
			_expect(h.t1 >= h.t0 and h.t0 >= last, "hole times in order")
			last = h.t1
		var lt := -1.0
		for x in a.reacts:
			_expect(x.t >= lt and x.text != "" and x.good in [-1, 0, 1], "reaction ok")
			lt = x.t
		n_react += a.reacts.size()
	_expect(n_react > 0, "someone reacted to something")
	return true


func _test_reactions() -> bool:
	var water := {"kind": "full", "outcome": "Water, +1", "holed": false}
	_expect_eq(Opinions.shot_reaction(water, 1, 4, 2).good, -1, "water annoys")
	var ace := {"kind": "full", "outcome": "Holed out!", "holed": true}
	_expect_eq(Opinions.shot_reaction(ace, 1, 3, 1).text, "ACE!!", "ace")
	var drive := {"kind": "full", "outcome": "Fairway", "holed": false}
	_expect_eq(Opinions.shot_reaction(drive, 1, 4, 1).good, 1, "fairway drive pleases")
	var tap := {"kind": "putt", "outcome": "Holed", "holed": true, "feet": 2}
	_expect(Opinions.shot_reaction(tap, 2, 4, 4).is_empty(), "par tap-in: nothing to say")
	_expect_eq(Opinions.mood_word(90.0), "Delighted", "mood word")
	return true


func _test_crowd() -> bool:
	var d := _day()
	var c = d[0]
	var r: Dictionary = d[1]
	var view = CourseView.new()
	view.set_course(c)
	var crowd = Crowd.new()
	crowd.setup(view, null)
	crowd.start(r, c)
	_expect(crowd.running, "replay running")
	var i := -1
	for k in crowd.actors.size():
		if not crowd.actors[k].has("staff"):
			i = k
			break
	var a: Dictionary = crowd.actors[i]
	crowd.time = a.segs[0].t0 + 0.01
	var info: Dictionary = crowd.info_of(i)
	_expect_eq(info.name, a.name, "info name")
	_expect_eq(info.done, 0, "no holes done at the start")
	_expect(is_equal_approx(info.mood, a.profile.start_mood), "start mood")
	crowd.time = a.holes[0].t1 + 0.01
	info = crowd.info_of(i)
	_expect_eq(info.done, 1, "one hole done")
	_expect(is_equal_approx(info.mood, a.profile.holes[0].mood), "mood after hole 1")
	_expect(info.doing != "", "doing text")
	# Clicking on the golfer's feet picks them.
	var feet: Vector2 = view.tile_to_screen(crowd._current_seg(a).pos) + Vector2(-8, -10)
	var picked: int = crowd.pick(feet)
	_expect(picked >= 0, "picked someone at the golfer's feet")
	crowd.select(i)
	_expect_eq(crowd.selected, i, "selected")
	crowd.time = a.end + 1.0
	_expect(crowd.info_of(i).doing.begins_with("Finished"), "finished at the end")
	crowd.stop()
	_expect_eq(crowd.selected, -1, "stop clears selection")
	crowd.free()
	view.free()
	return true


func _run(name: String, test: Callable) -> void:
	_errs = []
	if test.call() != true:
		_errs.append("test did not finish (script error?)")
	if _errs.is_empty():
		_passed += 1
		print("PASS  " + name)
	else:
		_failed += 1
		print("FAIL  " + name)
		for e in _errs.slice(0, 8):
			print("      - " + str(e))


func _expect(cond: bool, msg: String) -> void:
	if not cond:
		_errs.append(msg)


func _expect_eq(got, want, msg: String) -> void:
	if typeof(got) != typeof(want) or got != want:
		_errs.append("%s: got %s, want %s" % [msg, str(got), str(want)])
