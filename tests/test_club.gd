## Headless tests for the club (money, fees, reputation, the day loop) and
## golfer types. Run from the project folder:
##   godot --headless --path . --script res://tests/test_club.gd
## Prints PASS/FAIL per test and a summary; exits 1 on any failure.
extends SceneTree

var T = load("res://scripts/sim/terrain.gd")
var CourseData = load("res://scripts/sim/course_data.gd")
var Club = load("res://scripts/sim/club.gd")
var GolferTypes = load("res://scripts/sim/golfer_types.gd")

var _passed := 0
var _failed := 0
var _failed_names: Array = []
var _errs: Array = []


func _initialize() -> void:
	print("== club tests ==")
	_run("golfer_types table and helpers", _test_types)
	_run("golfer_types pros only at high reputation", _test_pro_shares)
	_run("club paint_cost basics", _test_paint_cost)
	_run("club try_spend", _test_try_spend)
	_run("club upkeep positive on sample course", _test_upkeep)
	_run("club simulate_day on sample course", _test_simulate_day)
	_run("club huge fee turns everyone away", _test_huge_fee)
	_run("club closed course", _test_closed)
	_run("club to_dict/from_dict round trip", _test_dict)
	_run("club ten days (tuning table)", _test_ten_days)
	_run("buildings place, block, save and help", _test_buildings)
	_run("balls never rest inside buildings", _test_balls_not_in_buildings)
	_run("pace of play: busy days mean longer tee waits", _test_pace)
	_run("staff: condition wears, greenskeepers restore, marshals speed up", _test_staff)
	_run("memberships: join, pay dues, play free, cancel, save", _test_members)
	_run("goals: rewards once, samples don't pay, saved", _test_goals)
	_run("decor brightens holes; every building has its sprites", _test_decor)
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


func _expect_eq(got, want, msg: String) -> void:
	if typeof(got) != typeof(want) or got != want:
		_errs.append("%s: got %s, want %s" % [msg, str(got), str(want)])


func _sample():
	var c = CourseData.new()
	c.build_sample_course()
	return c


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


# --- golfer_types ------------------------------------------------------------

func _test_types() -> bool:
	_expect_eq(GolferTypes.TYPES.size(), 5, "five golfer types")
	_expect(GolferTypes.FIRST_NAMES.size() >= 40, "40+ first names")
	_expect(GolferTypes.LAST_NAMES.size() >= 40, "40+ last names")
	for t in GolferTypes.TYPES:
		_expect_eq(t.share.size(), 6, "%s share per star 0..5" % t.id)
		for k in ["challenge", "scenery", "length", "easy"]:
			_expect(t.taste.has(k), "%s taste has %s" % [t.id, k])
	var rng := _rng(7)
	for id in GolferTypes.ids():
		var t: Dictionary = GolferTypes.get_type(id)
		for n in 20:
			var g: Dictionary = GolferTypes.make_golfer(id, rng)
			_expect_eq(g.type, id, "golfer type")
			_expect(g.skill >= t.skill[0] and g.skill <= t.skill[1], "skill in range")
			_expect(g.budget > 0, "budget positive")
			_expect(g.temperament >= 0.0 and g.temperament <= 1.0, "temperament 0..1")
			_expect(g.name.split(" ").size() == 2, "first and last name")
	for stars in [0.0, 0.5, 2.3, 5.0]:
		var s: Dictionary = GolferTypes.shares_at(stars)
		var total := 0.0
		for k in s:
			total += s[k]
		_expect(absf(total - 1.0) < 1e-5, "shares sum to 1 at %s stars" % stars)
		_expect(GolferTypes.ids().has(GolferTypes.pick_type(stars, rng)), "pick_type returns a known id")
	return true


func _test_pro_shares() -> bool:
	var rng := _rng(11)
	var pros_low := 0
	var pros_high := 0
	for n in 2000:
		if GolferTypes.pick_type(1.0, rng) == "touring_pro":
			pros_low += 1
		if GolferTypes.pick_type(5.0, rng) == "touring_pro":
			pros_high += 1
	_expect_eq(pros_low, 0, "no pros at 1 star")
	_expect(pros_high > 100, "pros show up at 5 stars (%d/2000)" % pros_high)
	return true


# --- club --------------------------------------------------------------------

func _test_paint_cost() -> bool:
	var c = CourseData.new()
	var club = Club.new()
	var cells := [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)]
	_expect_eq(club.paint_cost(c, cells, T.ROUGH), 0, "rough to rough is free")
	_expect_eq(club.paint_cost(c, cells, T.GREEN), 3 * Club.BUILD_COST[T.GREEN], "three greens")
	_expect(Club.BUILD_COST[T.GREEN] > Club.BUILD_COST[T.FAIRWAY], "green costs more than fairway")
	_expect(Club.BUILD_COST[T.WATER] > Club.BUILD_COST[T.SAND], "water costs more than sand")
	c.set_cell(Vector2i(2, 1), T.GREEN)
	_expect_eq(club.paint_cost(c, cells, T.GREEN), 2 * Club.BUILD_COST[T.GREEN], "existing green is free")
	_expect_eq(club.paint_cost(c, cells, T.ROUGH), Club.BUILD_COST[T.ROUGH], "clearing fee back to rough")
	_expect(Club.BUILD_COST[T.ROUGH] > 0, "clearing is not free")
	_expect_eq(club.paint_cost(c, [Vector2i(-1, 0), Vector2i(c.W, 0)], T.WATER), 0, "off-map cells are free")
	_expect_eq(club.paint_cost(c, [], T.WATER), 0, "no cells")
	return true


func _test_try_spend() -> bool:
	var club = Club.new()
	_expect_eq(club.money, 50000, "start money")
	_expect(club.try_spend(1000), "affordable spend")
	_expect_eq(club.money, 49000, "money after spend")
	_expect(not club.try_spend(49001), "too expensive")
	_expect_eq(club.money, 49000, "money unchanged after refused spend")
	_expect(club.try_spend(49000), "spend exactly everything")
	_expect_eq(club.money, 0, "broke")
	_expect(not club.try_spend(-5), "negative spend refused")
	return true


func _test_upkeep() -> bool:
	var club = Club.new()
	var empty = CourseData.new()
	var c = _sample()
	var u: int = club.daily_upkeep(c)
	print("      upkeep: empty map %d/day, sample course %d/day" % [club.daily_upkeep(empty), u])
	_expect(u > 0, "upkeep positive")
	_expect(u > club.daily_upkeep(empty), "built course costs more than bare rough")
	return true


func _test_simulate_day() -> bool:
	var c = _sample()
	c.current = 2
	var club = Club.new()
	var money0: int = club.money
	var t0 := Time.get_ticks_msec()
	var r: Dictionary = club.simulate_day(c, _rng(42))
	var ms := Time.get_ticks_msec() - t0
	print("      day took %d ms for %d visitors on 3 holes" % [ms, r.visitors])
	for k in ["day", "closed", "visitors", "turned_away", "by_type", "avg_satisfaction", "income",
			"upkeep", "profit", "money", "reputation", "feed", "hole_stats", "golfers"]:
		_expect(r.has(k), "report has %s" % k)
	_expect_eq(r.day, 1, "report day")
	_expect_eq(club.day, 2, "day advanced")
	_expect(not r.closed, "open")
	_expect(r.visitors > 0, "visitors > 0")
	_expect_eq(r.fees, club.green_fee_per_hole * 3 * r.visitors, "fees = fee * holes * payers")
	_expect_eq(r.income, r.fees + r.shop_income, "income = fees + shop income")
	_expect_eq(r.profit, r.income - r.upkeep, "profit")
	_expect_eq(club.money, money0 + r.profit, "money changes by profit")
	_expect_eq(r.money, club.money, "report money")
	_expect_eq(c.current, 2, "course.current restored")
	_expect(club.reputation >= 0.0 and club.reputation <= 5.0, "reputation in range")
	_expect(r.avg_satisfaction >= 0.0 and r.avg_satisfaction <= 100.0, "satisfaction in range")
	_expect_eq(r.golfers.size(), r.visitors, "one golfer row per visitor")
	var by := 0
	for k in r.by_type:
		by += r.by_type[k]
	_expect_eq(by, r.visitors, "by_type sums to visitors")
	_expect_eq(r.hole_stats.size(), 3, "three hole stats")
	for h in r.hole_stats:
		_expect(h.avg_strokes >= 1.0, "avg strokes sane")
		_expect(h.rating >= 0.0 and h.rating <= 5.0, "hole rating 0..5")
	_expect(r.feed.size() > 0 and r.feed.size() <= 8, "feed has 1..8 lines")
	for i in range(1, r.feed.size()):
		_expect(r.feed[i - 1][1] >= r.feed[i][1], "feed sorted by count")
	_expect_eq(club.history.size(), 1, "history has the day")
	_expect(ms < 1000, "day runs in under a second (%d ms)" % ms)
	print("      feed: %s" % str(r.feed))
	print("      holes: %s" % str(r.hole_stats.map(func(h): return "H%d par %d avg %.2f rating %.1f" % [h.hole, h.par, h.avg_strokes, h.rating])))
	return true


func _test_huge_fee() -> bool:
	var c = _sample()
	var club = Club.new()
	club.green_fee_per_hole = 100000
	var r: Dictionary = club.simulate_day(c, _rng(3))
	_expect_eq(r.visitors, 0, "nobody plays")
	_expect(r.turned_away > 0, "golfers turned away")
	_expect_eq(r.income, 0, "no income")
	_expect_eq(r.profit, -r.upkeep, "only upkeep")
	_expect(r.feed.size() > 0 and str(r.feed[0][0]).contains("pricey"), "feed says too pricey")
	return true


func _test_closed() -> bool:
	var c = _sample()
	c.clear()
	var club = Club.new()
	var r: Dictionary = club.simulate_day(c, _rng(1))
	_expect(r.closed, "closed")
	_expect(str(r.reason) != "", "reason given")
	_expect_eq(r.visitors, 0, "no visitors")
	_expect_eq(r.income, 0, "no income")
	_expect_eq(club.day, 2, "day still advances")
	return true


func _test_dict() -> bool:
	var a = Club.new()
	a.money = 1234
	a.green_fee_per_hole = 9
	a.reputation = 3.25
	a.day = 17
	var parsed = JSON.parse_string(JSON.stringify(a.to_dict()))
	var b = Club.new()
	_expect_eq(b.from_dict(parsed), "", "from_dict ok")
	_expect_eq(b.money, 1234, "money")
	_expect_eq(b.green_fee_per_hole, 9, "fee")
	_expect(absf(b.reputation - 3.25) < 1e-6, "reputation")
	_expect_eq(b.day, 17, "day")
	_expect_eq(b.from_dict({"version": 99}), "unknown club save version", "bad version rejected")
	return true


func _test_ten_days() -> bool:
	var c = _sample()
	var club = Club.new()
	var rng := _rng(2024)
	print("      day visitors away income upkeep profit   money   rep  sat")
	for i in 10:
		var r: Dictionary = club.simulate_day(c, rng)
		print("      %3d %8d %4d %6d %6d %6d %7d  %.2f %4.1f" % [r.day, r.visitors, r.turned_away,
			r.income, r.upkeep, r.profit, r.money, r.reputation, r.avg_satisfaction])
		_expect(r.reputation >= 0.0 and r.reputation <= 5.0, "rep in range day %d" % r.day)
	_expect_eq(club.day, 11, "ten days passed")
	_expect_eq(club.history.size(), 10, "history size")
	return true


func _test_buildings() -> bool:
	var c = CourseData.new()
	_expect_eq(c.building_problem("clubhouse", Vector2i(10, 10), 0), "", "free spot is fine")
	_expect(c.add_building("clubhouse", Vector2i(10, 10), 0), "placed")
	_expect_eq(c.building_at(Vector2i(12, 12)), 0, "covers its 3x3 footprint")
	_expect_eq(c.building_at(Vector2i(13, 12)), -1, "not beyond it")
	_expect(c.building_problem("restroom_hut", Vector2i(11, 11), 0) != "", "no overlap")
	_expect(c.building_problem("clubhouse", Vector2i(c.W - 2, 0), 0) != "", "not off the map")
	c.set_cell(Vector2i(20, 20), T.WATER)
	_expect(c.building_problem("restroom_hut", Vector2i(20, 20), 0) != "", "not on water")
	_expect_eq(c.play_at(Vector2(11.5, 11.5)), T.TREES, "plays like trees")
	# Odd facings swap the footprint.
	_expect(c.add_building("pro_shop", Vector2i(30, 5), 1), "pro shop turned")
	_expect_eq(c.building_at(Vector2i(31, 7)), 1, "2x3 when turned")
	var d = JSON.parse_string(JSON.stringify(c.to_dict()))
	var c2 = CourseData.new()
	_expect_eq(c2.from_dict(d), "", "loads")
	_expect_eq(c2.buildings.size(), 2, "buildings saved")
	_expect_eq(c2.building_at(Vector2i(31, 7)), 1, "footprint rebuilt on load")
	c2.remove_building(0)
	_expect_eq(c2.building_at(Vector2i(10, 10)), -1, "removed")
	# Facilities make golfers happier on the sample course.
	var Buildings = load("res://scripts/sim/buildings.gd")
	var none: Dictionary = Buildings.effects({}, 9)
	var some: Dictionary = Buildings.effects({"clubhouse": 1, "restroom_hut": 2, "snack_stand": 2}, 9)
	_expect(some.happiness > none.happiness, "facilities add happiness")
	_expect(some.spend > 0, "golfers spend at facilities")
	_expect(none.notes.size() > 0, "missing restrooms get noticed on 9 holes")
	return true


func _test_balls_not_in_buildings() -> bool:
	var c = CourseData.new()
	c.build_sample_course()
	# Buildings right where shots on holes 1 and 2 come down, and behind a pond.
	_expect(c.add_building("pro_shop", Vector2i(36, 27), 0), "pro shop placed")
	_expect(c.add_building("cart_barn", Vector2i(50, 24), 0), "cart barn placed")
	var GS = load("res://scripts/sim/golfer_sim.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var bad := 0
	for h in c.hole_count():
		c.current = h
		for i in 300:
			var g = GS.new()
			g.skill = rng.randf()
			for s in g.play(c, rng).shots:
				if c.building_at(Vector2i(floori(s.rest.x), floori(s.rest.y))) != -1:
					bad += 1
	_expect_eq(bad, 0, "shots resting inside a building")
	c.current = 0
	c.set_cell(c.tee, T.WATER)
	_expect_eq(c.hole_problem(0), "tee can't be in water", "tee in water is flagged")
	return true


func _test_pace() -> bool:
	var c = _sample()
	var quiet_wait := 0.0
	var busy_wait := 0.0
	for i in 6:
		var quiet = Club.new()
		quiet.reputation = 0.0
		var rq: Dictionary = quiet.simulate_day(c, _rng(100 + i))
		quiet_wait += rq.avg_wait * rq.visitors
		var busy = Club.new()
		busy.reputation = 5.0
		var rb: Dictionary = busy.simulate_day(c, _rng(100 + i), true)
		busy_wait += rb.avg_wait * rb.visitors
		_expect(rb.has("timeline"), "keep_shots stores the timeline")
		var golfer_actors := 0
		var keepers := 0
		for a in rb.timeline.actors:
			if a.has("staff"):
				keepers += 1 if a.staff == "greenskeeper" else 0
			else:
				golfer_actors += 1
		_expect_eq(golfer_actors, rb.visitors, "one timeline actor per visitor")
		_expect_eq(keepers, busy.staff.greenskeeper, "greenskeepers appear in the replay")
		for g in rb.golfers:
			_expect(g.wait >= 0.0, "wait is never negative")
		_expect(rb.golfers[0].wait == 0.0, "first golfer out never waits")
		_expect(not rq.has("timeline"), "no timeline without keep_shots")
	_expect(busy_wait > quiet_wait, "busy days have more total waiting (%.1f vs %.1f)" % [busy_wait, quiet_wait])
	var w = load("res://scripts/ui/day_report.gd")
	_expect(w.pace_text(0.0).begins_with("brisk"), "pace text for no waiting")
	return true


func _test_staff() -> bool:
	var club = Club.new()
	_expect_eq(club.staff.greenskeeper, 1, "one greenskeeper to start")
	var base: int = club.daily_upkeep(_sample())
	club.set_staff("marshal", 2)
	_expect_eq(club.daily_upkeep(_sample()) - base, Club.STAFF.marshal.wage * 2, "wages are part of daily costs")
	club.set_staff("marshal", 999)
	_expect_eq(club.staff.marshal, Club.MAX_STAFF, "staff count is capped")
	club.set_staff("nobody", 3)
	_expect(not club.staff.has("nobody"), "unknown staff ignored")
	_expect(club.pace_speed() > 1.0, "marshals speed golfers up")

	# Wear and repair.
	var c = _sample()
	var none = Club.new()
	none.set_staff("greenskeeper", 0)
	none.update_condition(c, {0: 60, 1: 60, 2: 60})
	_expect(c.holes[0].condition < 75.0, "60 rounds wear a hole (%.1f)" % c.holes[0].condition)
	var worn: float = c.holes[0].condition
	var keepers = Club.new()
	keepers.set_staff("greenskeeper", 3)
	keepers.update_condition(c, {})
	_expect(c.holes[0].condition > worn, "greenskeepers restore condition")
	for h in c.holes:
		_expect(h.condition >= 0.0 and h.condition <= 100.0, "condition stays in 0-100")

	# A worn course makes golfers unhappier than a pristine one.
	var sat_good := 0.0
	var sat_bad := 0.0
	for i in 4:
		var good_course = _sample()
		var bad_course = _sample()
		for h in bad_course.holes:
			h.condition = 10.0
		sat_good += Club.new().simulate_day(good_course, _rng(200 + i)).avg_satisfaction
		sat_bad += Club.new().simulate_day(bad_course, _rng(200 + i)).avg_satisfaction
	_expect(sat_good > sat_bad + 5.0, "worn holes cost happiness (%.1f vs %.1f)" % [sat_good / 4, sat_bad / 4])

	# Course save keeps condition; club save keeps staff; old saves still load.
	c.holes[1].condition = 42.5
	var c2 = CourseData.new()
	_expect_eq(c2.from_dict(JSON.parse_string(JSON.stringify(c.to_dict()))), "", "course loads")
	_expect(absf(c2.holes[1].condition - 42.5) < 0.01, "condition saved")
	var d: Dictionary = c.to_dict()
	d.version = 2
	for a in d.holes:
		a.resize(4)
	_expect_eq(c2.from_dict(d), "", "version 2 course loads")
	_expect_eq(c2.holes[1].condition, 100.0, "old saves start pristine")
	var b = Club.new()
	_expect_eq(b.from_dict(JSON.parse_string(JSON.stringify(club.to_dict()))), "", "club loads")
	_expect_eq(int(b.staff.marshal), Club.MAX_STAFF, "staff saved")
	_expect_eq(b.from_dict({"version": 1, "money": 5}), "", "version 1 club loads")
	_expect_eq(int(b.staff.greenskeeper), 1, "old club saves get the default keeper")
	return true


func _test_members() -> bool:
	# No dues: nobody ever joins.
	var c = _sample()
	var club = Club.new()
	var rng = _rng(11)
	for d in 6:
		club.simulate_day(c, rng)
	_expect(club.members.is_empty(), "no members without dues")

	# Cheap dues on a well-kept course: some join, and dues come in.
	c = _sample()
	club = Club.new()
	club.membership_dues = 20
	club.set_staff("greenskeeper", 3)
	rng = _rng(11)
	var joined := 0
	var dues := 0
	var played := 0
	for d in 14:
		var r: Dictionary = club.simulate_day(c, rng)
		joined += r.joined
		dues += r.dues
		played += r.members_played
		_expect(r.fees == club.green_fee_per_hole * playable(c) * (r.visitors - r.members_played),
			"members pay no green fee (day %d)" % d)
	_expect(joined > 0, "someone joined")
	_expect(dues > 0, "dues were paid")
	_expect(played > 0, "members came back to play")
	_expect(club.members.size() <= Club.MEMBERS_PER_HOLE * 3, "membership cap")

	# Dues far above what anyone would pay: nobody joins.
	var g := {"budget": 110}
	_expect(Club.max_dues(g, 3) < 100.0, "a duffer won't pay $100 a week for 3 holes")

	# Members are saved with the club.
	var b = Club.new()
	_expect_eq(b.from_dict(JSON.parse_string(JSON.stringify(club.to_dict()))), "", "club loads")
	_expect_eq(b.members.size(), club.members.size(), "members saved")
	_expect_eq(b.membership_dues, 20, "dues saved")

	# Unhappy members cancel: a worn-out course with very slow play.
	var worn = _sample()
	for h in worn.holes:
		h.condition = 0.0
	var grumpy = Club.new()
	grumpy.membership_dues = 20
	for i in 30:
		grumpy.members.append({"name": "Member %d" % i, "type": "weekend_duffer", "skill": 0.2,
			"budget": 110, "temperament": 0.1})
	grumpy.set_staff("greenskeeper", 0)
	var quit := 0
	rng = _rng(5)
	for d in 3:
		quit += grumpy.simulate_day(worn, rng).quit
	_expect(quit > 0, "members cancel on a worn course")

	# Raising the dues far past what members would pay drives them out.
	var greedy = Club.new()
	for i in 20:
		greedy.members.append({"name": "Member %d" % i, "type": "weekend_duffer", "skill": 0.5,
			"budget": 110, "temperament": 0.9})
	greedy.membership_dues = 1000
	var gc = _sample()
	rng = _rng(8)
	for d in 7:
		greedy.simulate_day(gc, rng)
	_expect(greedy.members.size() < 3, "members leave when dues are hiked (%d left)" % greedy.members.size())

	# A closed day still charges dues, and the members notice.
	var shut = Club.new()
	shut.membership_dues = 70
	shut.members = [{"name": "A", "type": "retired_regular", "skill": 0.5, "budget": 9999, "temperament": 0.5}]
	var empty = _sample()
	empty.clear()
	var rc: Dictionary = shut.simulate_day(empty, _rng(1))
	_expect(rc.closed, "closed")
	_expect(rc.dues + rc.quit * 10 > 0, "dues charged or the member left")
	return true


func playable(c) -> int:
	return Club.new().playable_holes(c).size()


func _test_goals() -> bool:
	var Goals = load("res://scripts/sim/goals.gd")
	var c = CourseData.new()
	c.clear()
	var club = Club.new()
	_expect(Goals.update(club, c, {}).is_empty(), "empty course meets no goals")
	c.holes[0].tee = Vector2i(10, 10)
	c.holes[0].cup = Vector2i(20, 10)
	c._paint_disc(Vector2(20.5, 10.5), 2.0, T.GREEN)
	var before: int = club.money
	var done: Array = Goals.update(club, c, {})
	_expect_eq(done.size(), 1, "first hole goal")
	_expect_eq(club.money - before, Goals.GOALS[0].reward, "reward paid")
	_expect(Goals.update(club, c, {}).is_empty(), "paid only once")
	var r: Dictionary = club.simulate_day(c, _rng(3))
	var ids: Array = []
	for g in Goals.update(club, c, r):
		ids.append(g.id)
	_expect(ids.has("open_day"), "open for a day goal")

	# A loaded sample course is marked without paying.
	var nine = CourseData.new()
	nine.build_sample_nine()
	var fresh = Club.new()
	Goals.mark_met_without_reward(fresh, nine)
	_expect(fresh.goals_done.has("nine_holes") and fresh.goals_done.has("island_green"), "sample goals marked")
	_expect_eq(fresh.money, Club.START_MONEY, "no money for a sample")
	_expect(not fresh.goals_done.has("open_day"), "play goals still open")

	var b = Club.new()
	b.from_dict(JSON.parse_string(JSON.stringify(club.to_dict())))
	_expect_eq(b.goals_done, club.goals_done, "goals saved")
	_expect(not b.goals_backfill, "new saves need no backfill")

	# An old save (no goals) gets its met goals marked, not paid.
	var old = Club.new()
	old.from_dict({"version": 2, "money": 80000, "reputation": 4.2, "day": 30})
	_expect(old.goals_backfill, "old save flagged")
	Goals.mark_met_without_reward(old, _sample(), false)
	_expect(Goals.update(old, _sample(), {}).is_empty(), "nothing paid after backfill")
	_expect(old.goals_done.has("four_stars") and old.goals_done.has("rich"), "club goals marked")

	# A closed day doesn't count as opening.
	var shut = Club.new()
	var empty = CourseData.new()
	empty.clear()
	var rc: Dictionary = shut.simulate_day(empty, _rng(2))
	var got: Array = []
	for g in Goals.update(shut, empty, rc):
		got.append(g.id)
	_expect(not got.has("open_day"), "closed day is not an open day")
	return true


func _test_decor() -> bool:
	var B = load("res://scripts/sim/buildings.gd")
	var c = _sample()
	var before: float = Club.scenery_of(c, 0)
	_expect(c.add_building("fountain", Vector2i(7, 35), 0), "fountain placed")
	_expect(c.add_building("flower_bed", Vector2i(9, 35), 0), "flower bed placed")
	_expect(Club.scenery_of(c, 0) > before, "decor raises scenery")
	var far: float = Club.scenery_of(c, 2)
	var c2 = _sample()
	_expect(absf(Club.scenery_of(c2, 2) - far) < 0.001, "decor far away changes nothing")
	for id in B.ORDER:
		_expect(B.TYPES.has(id), "%s in TYPES" % id)
		if B.TYPES[id].get("facings", true):
			for f in ["se", "sw", "nw", "ne"]:
				_expect(ResourceLoader.exists("res://assets/buildings/%s_%s.png" % [id, f]), "%s_%s sprite" % [id, f])
		else:
			_expect(ResourceLoader.exists("res://assets/buildings/%s.png" % id), "%s sprite" % id)
	return true

