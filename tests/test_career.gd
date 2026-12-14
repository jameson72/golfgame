## Headless tests for career mode (scripts/career/). Run from the project folder:
##   godot --headless --path . --script res://tests/test_career.gd
## Prints PASS/FAIL per test and a summary; exits 1 on any failure.
extends SceneTree

var T = load("res://scripts/sim/terrain.gd")
var CourseData = load("res://scripts/sim/course_data.gd")
var Club = load("res://scripts/sim/club.gd")
var Career = load("res://scripts/career/career.gd")
var Sites = load("res://scripts/career/sites.gd")
var SiteGen = load("res://scripts/career/site_gen.gd")
var Tournament = load("res://scripts/career/tournament.gd")

var _passed := 0
var _failed := 0
var _failed_names: Array = []
var _errs: Array = []


func _initialize() -> void:
	print("== career tests ==")
	_run("14 sites, holes climb from 3 to 18", _test_ladder)
	_run("every site's land is walkable, with flat water and room to build", _test_land)
	_run("site land is the same every time", _test_land_repeatable)
	_run("pro levels up and spends points", _test_pro)
	_run("goals tick and the site is won", _test_win)
	_run("three days in the red fails the site", _test_bankrupt)
	_run("the deadline fails the site", _test_deadline)
	_run("rival: stay ahead for the streak", _test_rival)
	_run("celebrity: impressed or back in a week", _test_celebrity)
	_run("tournament: leaderboard, prizes, goal", _test_tournament)
	_run("tournament is put back when the course isn't ready", _test_postpone)
	_run("career saves and loads", _test_save)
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


func _new_site(i: int) -> Array:
	var c = CourseData.new()
	var club = Club.new()
	var car = Career.new()
	car.new_career("walt", "Tester")
	car.unlocked = i
	car.start_site(i, c, club)
	return [car, c, club]


## Puts a simple playable hole (tee, fairway, green) in a row of the map.
func _add_hole(c, row: int) -> void:
	if c.hole_ready(c.current) or c.hole_count() == 0:
		c.add_hole()
	for x in range(4, 40):
		for y in range(row - 1, row + 2):
			c.set_cell(Vector2i(x, y), T.FAIRWAY)
	for x in range(36, 42):
		for y in range(row - 2, row + 3):
			c.set_cell(Vector2i(x, y), T.GREEN)
	c.level_cells(c.cells_in_brush(Vector2i(22, row), 3) + c.cells_in_brush(Vector2i(39, row), 3), 0)
	c.tee = Vector2i(6, row)
	c.cup = Vector2i(39, row)


func _test_ladder() -> bool:
	_expect(Sites.count() == 14, "14 sites")
	var last := 0
	for i in Sites.count():
		var s: Dictionary = Sites.get_site(i)
		_expect(int(s.holes) > last, "%s has more holes than the site before" % s.name)
		last = int(s.holes)
		_expect(s.goals.size() == 3 and s.goals[0].kind == "holes" and int(s.goals[0].n) == int(s.holes), "%s: 3 goals, first is its holes" % s.name)
		_expect(s.goals[2].kind == "event", "%s: last goal is the big moment" % s.name)
		if s.event.has("day"):
			_expect(int(s.event.day) < int(s.days), "%s: event before the deadline" % s.name)
	_expect(int(Sites.get_site(0).holes) == 3 and last == 18, "3 to 18 holes")
	return true


func _test_land() -> bool:
	for i in Sites.count():
		var s: Dictionary = Sites.get_site(i)
		var c = CourseData.new()
		SiteGen.generate(c, s)
		var bad := 0
		for y in c.H + 1:
			for x in c.W:
				if absi(c.vertex_height(Vector2i(x, y)) - c.vertex_height(Vector2i(x + 1, y))) > 1:
					bad += 1
		for y in c.H:
			for x in c.W + 1:
				if absi(c.vertex_height(Vector2i(x, y)) - c.vertex_height(Vector2i(x, y + 1))) > 1:
					bad += 1
		_expect(bad == 0, "%s: no cliffs over one step (%d)" % [s.name, bad])
		var counts := {}
		var tilted_water := 0
		for y in c.H:
			for x in c.W:
				var t: int = c.get_cell(Vector2i(x, y))
				counts[t] = counts.get(t, 0) + 1
				if t == T.WATER and not c.cell_level(Vector2i(x, y)):
					tilted_water += 1
		_expect(tilted_water == 0, "%s: water lies flat (%d)" % [s.name, tilted_water])
		var open_share: float = float(counts.get(T.ROUGH, 0)) / (c.W * c.H)
		_expect(open_share > 0.3, "%s: at least 30%% open rough (%.2f)" % [s.name, open_share])
		_expect(c.hole_count() == 1 and not c.hole_ready(0), "%s: starts with one empty hole" % s.name)
		print("      %-20s rough %.2f trees %.2f sand %.2f water %.2f hills %s" % [s.name, open_share,
			counts.get(T.TREES, 0) / float(c.W * c.H), counts.get(T.SAND, 0) / float(c.W * c.H),
			counts.get(T.WATER, 0) / float(c.W * c.H), c.has_hills()])
	return true


func _test_land_repeatable() -> bool:
	var a = CourseData.new()
	var b = CourseData.new()
	SiteGen.generate(a, Sites.get_site(7))
	SiteGen.generate(b, Sites.get_site(7))
	_expect(a.tiles == b.tiles and a.heights == b.heights, "same seed, same land")
	return true


func _test_pro() -> bool:
	var car = Career.new()
	car.new_career("rosa", "Me")
	var base: float = car.pro_stats().power
	_expect(is_equal_approx(base, 0.95 * Career.ROOKIE), "rookie power is 70%% of Rosa's")
	_expect(car.pro_stats().name == "Me", "your name")
	_expect(car.add_xp(99) == 0, "99 XP isn't a level")
	_expect(car.add_xp(1) == 1 and int(car.pro.level) == 2, "100 XP reaches level 2")
	_expect(car.spend_point("power"), "spend a point")
	_expect(is_equal_approx(car.pro_stats().power, base + Career.POINT_VALUE), "power went up")
	_expect(not car.spend_point("power"), "no points left")
	car.add_xp(1000000)
	_expect(int(car.pro.level) == Career.MAX_LEVEL, "level caps at %d" % Career.MAX_LEVEL)
	for k in 30:
		car.spend_point("power")
	_expect(car.pro_stats().power <= 1.0, "stats cap at 100")
	_expect(Career.hole_xp(3, 4, true) > Career.hole_xp(4, 4, true) and Career.hole_xp(4, 4, true) > Career.hole_xp(6, 4, true), "better scores earn more")
	_expect(Career.hole_xp(10, 4, false) == 0, "no XP for a pick-up")
	return true


func _test_win() -> bool:
	var r := _new_site(0)
	var car = r[0]
	var c = r[1]
	var club = r[2]
	_expect(club.money == 25000 and club.reputation == 1.0, "site's bank and stars")
	_add_hole(c, 6)
	_add_hole(c, 14)
	_add_hole(c, 22)
	_expect(club.playable_holes(c).size() == 3, "three playable holes (%d)" % club.playable_holes(c).size())
	var notes: Array = car.check_goals(club, c)
	_expect(car.run.met[0] and notes.size() == 1, "holes goal ticks")
	club.reputation = 1.6
	car.check_goals(club, c)
	_expect(car.run.met[1] and not car.all_met(), "stars goal ticks; event still to do")
	club.reputation = 1.0
	car.check_goals(club, c)
	_expect(car.run.met[1], "a met goal stays met")
	car.run.event_done = true
	notes = car.check_goals(club, c)
	_expect(car.run.status == "won" and notes[-1].kind == "won", "all three: site won")
	club.money = 60000
	var reward: Dictionary = car.claim_win(club)
	_expect(car.unlocked == 1 and car.completed.has("thistle_hollow"), "next site unlocked")
	_expect(reward.carry == 6000 and car.carry == 6000, "10%% of the bank carries over (%d)" % reward.carry)
	_expect(int(car.pro.level) >= 2, "site XP levels the pro")
	_expect(not car.in_site(), "back to the map")
	var club2 = Club.new()
	car.start_site(1, c, club2)
	_expect(club2.money == 30000 + 6000, "carry added to next start (%d)" % club2.money)
	return true


func _test_bankrupt() -> bool:
	var r := _new_site(0)
	var car = r[0]
	var club = r[2]
	club.money = -100
	for d in 2:
		car.end_of_day(club, r[1], {"day": club.day})
		club.day += 1
	_expect(car.run.status == "playing" and int(car.run.bankrupt_days) == 2, "two days in the red: warned")
	club.money = 10
	car.end_of_day(club, r[1], {"day": club.day})
	_expect(int(car.run.bankrupt_days) == 0, "back in the black resets the count")
	club.money = -1
	for d in 3:
		car.end_of_day(club, r[1], {"day": club.day})
	_expect(car.run.status == "failed", "three in a row fails the site")
	return true


func _test_deadline() -> bool:
	var r := _new_site(0)
	var car = r[0]
	var club = r[2]
	club.day = 28
	car.end_of_day(club, r[1], {"day": 27})
	_expect(car.run.status == "playing", "still the last day")
	club.day = 29
	var notes: Array = car.end_of_day(club, r[1], {"day": 28})
	_expect(car.run.status == "failed" and notes[-1].kind == "failed", "past the deadline: failed")
	_expect(car.days_left(club) == 0, "no days left")
	return true


func _test_rival() -> bool:
	var r := _new_site(2) # Pinecrest Glen vs Fernwood
	var car = r[0]
	var club = r[2]
	_expect(club.arrival_mult < 1.0, "rival rated higher draws golfers (%.2f)" % club.arrival_mult)
	club.reputation = 2.5
	for d in 6:
		car.end_of_day(club, r[1], {"day": club.day})
		club.day += 1
	_expect(not bool(car.run.event_done) and int(car.run.rival_streak) == 6, "six days ahead")
	_expect(is_equal_approx(club.arrival_mult, 1.0), "no pull while you lead")
	car.end_of_day(club, r[1], {"day": club.day})
	_expect(bool(car.run.event_done) and car.run.met[2], "seven days: rival beaten")
	return true


func _test_celebrity() -> bool:
	var r := _new_site(1) # Copperbrook, celebrity on day 18 needing 60
	var car = r[0]
	var club = r[2]
	club.day = 18
	_expect(car.celebrity_today(club), "celebrity is today")
	var rep: float = club.reputation
	car.end_of_day(club, r[1], {"day": 18, "avg_satisfaction": 50.0, "closed": false})
	_expect(not bool(car.run.event_done) and int(car.run.event_day) == 25, "not impressed: back on day 25")
	_expect(club.reputation < rep, "and it cost reputation")
	club.day = 25
	car.end_of_day(club, r[1], {"day": 25, "avg_satisfaction": 70.0, "closed": false})
	_expect(bool(car.run.event_done), "impressed the second time")
	return true


func _test_tournament() -> bool:
	var r := _new_site(0)
	var car = r[0]
	var c = r[1]
	var club = r[2]
	_add_hole(c, 6)
	_add_hole(c, 14)
	_add_hole(c, 22)
	club.day = 14
	_expect(car.due_event(club) == "tournament" and car.tournament_ready(club, c), "tournament due and ready")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var holes: Array = club.playable_holes(c)
	var field: Array = Tournament.make_field(0.35, rng)
	_expect(field.size() == Tournament.FIELD_SIZE, "a full field")
	var fs: Array = []
	for f in field:
		fs.append(Tournament.sim_round(c, holes, f.skill, rng))
	var par := 0
	for i in holes:
		par += c.par_of(i)
	# You shoot a hole in one on every hole: you win.
	var rows: Array = Tournament.leaderboard(field, fs, "Tester", [1, 1, 1], par, 3000)
	_expect(rows[0].you and rows[0].place == 1 and rows[0].prize == 1500, "you top the board and take half the purse")
	_expect(rows.size() == 12, "12 on the board")
	var money: int = club.money
	var day: int = club.day
	var res: Dictionary = car.finish_tournament(club, c, rows, holes)
	_expect(club.money > money + 1500 - 500, "prize and gate paid (%d -> %d)" % [money, club.money])
	_expect(club.day == day + 1, "the day passes")
	_expect(bool(car.run.event_done) and res.xp == Career.XP_TOURNEY_WIN, "event done, win XP")
	car.check_goals(club, c)
	_expect(car.run.met[2], "host goal ticks")
	# Ties: a tie with your pro goes to the field.
	var tied: Array = Tournament.leaderboard([{"name": "A", "skill": 0.5}], [[3, 3, 3]], "Me", [3, 3, 3], 9, 100)
	_expect(not tied[0].you and tied[1].place == 1, "a tie shares the place")
	_expect(tied[0].prize == 38 and tied[1].prize == 38, "and splits 1st and 2nd prize (%d, %d)" % [tied[0].prize, tied[1].prize])
	return true


func _test_postpone() -> bool:
	var r := _new_site(0)
	var car = r[0]
	var club = r[2]
	club.day = 14
	_expect(not car.tournament_ready(club, r[1]), "no holes: not ready")
	var rep: float = club.reputation
	_expect(car.postpone_event(club) == 21 and club.reputation < rep, "put back a week, with a knock")
	_expect(car.due_event(club) == "", "not due today any more")
	return true


func _test_save() -> bool:
	var r := _new_site(2)
	var car = r[0]
	car.add_xp(500)
	car.spend_point("putting")
	car.run.met[0] = true
	car.run.rival_streak = 3
	car.completed = ["thistle_hollow", "copperbrook"]
	var d: Dictionary = JSON.parse_string(JSON.stringify(car.to_dict()))
	var b = Career.new()
	_expect(b.from_dict(d) == "", "loads")
	_expect(b.pro.name == "Tester" and int(b.pro.level) == int(car.pro.level) and int(b.pro.points.putting) == 1, "pro kept")
	_expect(b.in_site() and int(b.run.index) == 2 and b.run.met[0] and int(b.run.rival_streak) == 3, "site in progress kept")
	_expect(b.completed.size() == 2 and b.unlocked == 2, "progress kept")
	_expect(is_equal_approx(b.pro_stats().putting, car.pro_stats().putting), "same stats")
	_expect(Career.new().from_dict({"version": 99}) != "", "rejects unknown versions")
	return true
