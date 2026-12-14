## Career mode state and rules: your pro (who levels up), which sites are open,
## and the site in progress (deadline, goals, bankruptcy, its big moment).
## Pure logic: career_ui.gd and main.gd show it. Numbers are GUESSES.
extends RefCounted

const Sites = preload("res://scripts/career/sites.gd")
const SiteGen = preload("res://scripts/career/site_gen.gd")
const Tournament = preload("res://scripts/career/tournament.gd")
const PlayerGolf = preload("res://scripts/sim/player_golf.gd")

const SAVE_VERSION := 1

# --- Pro progression -----------------------------------------------------------
## A career pro starts at this share of the free-play pro's stats.
const ROOKIE := 0.7
## Each skill point adds this much (out of 1.0) to one stat.
const POINT_VALUE := 0.04
const MAX_LEVEL := 20
const XP_HOLE := 10
const XP_PAR := 20
const XP_BIRDIE := 40
const XP_EAGLE := 80
const XP_TOURNEY_PLAYED := 60
const XP_TOURNEY_TOP3 := 150
const XP_TOURNEY_WIN := 300
const XP_SITE_BASE := 200
const XP_SITE_PER := 50
const STATS := ["power", "accuracy", "putting"]

# --- Site rules ----------------------------------------------------------------
const BANKRUPT_DAYS := 3
const CARRY_SHARE := 0.1
const CARRY_MAX := 20000
## Tournament: reputation for hosting on a course in good condition, or the knock
## for a worn one, and the knock when the event has to be put back.
const TOURNEY_REP_GOOD := 0.25
const TOURNEY_REP_WORN := -0.1
const TOURNEY_GOOD_CONDITION := 75.0
const POSTPONE_DAYS := 7
const POSTPONE_REP := -0.2
const CELEB_REP_WIN := 0.4
const CELEB_REP_LOSE := -0.2
const CELEB_RETRY_DAYS := 7
## While the rival rates higher, you lose up to this share of visitors.
const RIVAL_PULL := 0.3

## Your pro: {base (PROS id), name, character, xp, level, points {stat: n}, unspent}.
var pro: Dictionary = {}
## Highest site index you may start.
var unlocked := 0
var completed: Array = []
var carry := 0
var finished_career := false
## The site in progress ({} between sites):
## {index, deadline (last day), met [bool x3], bankrupt_days, status ("playing", "won",
##  "failed"), reason, event_day, event_done, rival_rep, rival_streak, celeb_tries}
var run: Dictionary = {}


func new_career(base_id: String, name: String) -> void:
	var base := _base(base_id)
	pro = {"base": base.id, "name": name if name.strip_edges() != "" else base.name,
		"character": base.character, "xp": 0, "level": 1,
		"points": {"power": 0, "accuracy": 0, "putting": 0}, "unspent": 0}
	unlocked = 0
	completed = []
	carry = 0
	finished_career = false
	run = {}


static func _base(id: String) -> Dictionary:
	for p in PlayerGolf.PROS:
		if p.id == id:
			return p
	return PlayerGolf.PROS[0]


## Your pro as a PlayerGolf pro dict (stats grow with skill points).
func pro_stats() -> Dictionary:
	var p: Dictionary = _base(pro.get("base", "")).duplicate()
	p.name = pro.get("name", p.name)
	for s in STATS:
		p[s] = clampf(float(p[s]) * ROOKIE + POINT_VALUE * int(pro.points.get(s, 0)), 0.05, 1.0)
	p.blurb = "Level %d" % int(pro.level)
	return p


## Total XP needed to reach level L.
static func xp_for_level(level: int) -> int:
	return 50 * (level - 1) * level


## Adds XP; returns how many levels were gained (each gives a skill point).
func add_xp(n: int) -> int:
	if pro.is_empty() or n <= 0:
		return 0
	pro.xp = int(pro.xp) + n
	var gained := 0
	while int(pro.level) < MAX_LEVEL and int(pro.xp) >= xp_for_level(int(pro.level) + 1):
		pro.level = int(pro.level) + 1
		pro.unspent = int(pro.unspent) + 1
		gained += 1
	return gained


## Spends a skill point on stat. False if there's none left or the stat is maxed.
func spend_point(stat: String) -> bool:
	if int(pro.get("unspent", 0)) <= 0 or not STATS.has(stat):
		return false
	if pro_stats()[stat] >= 1.0:
		return false
	pro.points[stat] = int(pro.points.get(stat, 0)) + 1
	pro.unspent = int(pro.unspent) - 1
	return true


## XP for one hole you played yourself.
static func hole_xp(strokes: int, par: int, holed: bool) -> int:
	if not holed:
		return 0
	var d := strokes - par
	if d <= -2:
		return XP_HOLE + XP_EAGLE
	if d == -1:
		return XP_HOLE + XP_BIRDIE
	if d == 0:
		return XP_HOLE + XP_PAR
	return XP_HOLE


# --- Sites -------------------------------------------------------------------------

func site() -> Dictionary:
	return Sites.get_site(int(run.get("index", 0))) if not run.is_empty() else {}


func in_site() -> bool:
	return not run.is_empty()


func site_open(i: int) -> bool:
	return i <= unlocked


## Starts site i fresh on course and club (a new Club): land, bank, reputation.
func start_site(i: int, course, club) -> void:
	var s := Sites.get_site(i)
	SiteGen.generate(course, s)
	club.money = int(s.money) + (carry if not completed.has(s.id) else 0)
	club.reputation = float(s.rep)
	club.day = 1
	club.goals_done = []
	club.arrival_mult = 1.0
	var ev: Dictionary = s.event
	run = {"index": i, "deadline": int(s.days), "met": [false, false, false], "bankrupt_days": 0,
		"status": "playing", "reason": "", "event_day": int(ev.get("day", 0)), "event_done": false,
		"rival_rep": float(ev.get("start", 0.0)), "rival_streak": 0, "celeb_tries": 0}
	_update_rival_pull(club)


## Days left including today.
func days_left(club) -> int:
	return int(run.deadline) - int(club.day) + 1


func goal_met_now(g: Dictionary, club, course) -> bool:
	match g.kind:
		"holes":
			return club.playable_holes(course).size() >= int(g.n)
		"rep":
			return club.reputation >= float(g.n) - 0.001
		"money":
			return club.money >= int(g.n)
		"members":
			return club.members.size() >= int(g.n)
		"event":
			return bool(run.event_done)
	return false


## Ticks goals met right now (a goal stays ticked). Returns texts of goals just met.
func update_goals(club, course) -> Array:
	var out: Array = []
	if run.is_empty() or run.status != "playing":
		return out
	var s := site()
	for k in s.goals.size():
		if not run.met[k] and goal_met_now(s.goals[k], club, course):
			run.met[k] = true
			out.append(Sites.goal_text(s, s.goals[k]))
	return out


func all_met() -> bool:
	for m in run.get("met", []):
		if not m:
			return false
	return not run.is_empty()


## Today's big moment needing a choice before the day runs: "tournament" or "".
func due_event(club) -> String:
	if run.is_empty() or run.status != "playing" or bool(run.event_done):
		return ""
	var ev: Dictionary = site().event
	if ev.kind == "tournament" and int(club.day) >= int(run.event_day):
		return "tournament"
	return ""


func celebrity_today(club) -> bool:
	if run.is_empty() or run.status != "playing" or bool(run.event_done):
		return false
	return site().event.kind == "celebrity" and int(club.day) == int(run.event_day)


## The course can't host a tournament: put it back a week. Returns the new day.
func postpone_event(club) -> int:
	run.event_day = int(club.day) + POSTPONE_DAYS
	club.reputation = clampf(club.reputation + POSTPONE_REP, 0.0, club.MAX_REPUTATION)
	return int(run.event_day)


func tournament_ready(club, course) -> bool:
	return club.playable_holes(course).size() >= int(site().holes)


## Runs the tournament day once the scores are in. you_played: you played it yourself.
## Returns {rows, place, prize, gate, rep_change, xp, levels, report}.
func finish_tournament(club, course, rows: Array, holes: Array) -> Dictionary:
	var ev: Dictionary = site().event
	var me := Tournament.your_row(rows)
	var prize: int = me.get("prize", 0)
	var gate := roundi(float(ev.crowd) * (0.5 + club.reputation / 5.0))
	var cond := 0.0
	for i in holes:
		cond += float(course.holes[i].get("condition", 100.0))
	cond /= maxf(1.0, holes.size())
	var rep_change := TOURNEY_REP_GOOD if cond >= TOURNEY_GOOD_CONDITION else TOURNEY_REP_WORN
	club.reputation = clampf(club.reputation + rep_change, 0.0, club.MAX_REPUTATION)
	var played := {}
	for i in holes:
		played[i] = 12 # the field wears the course like a busy day
	club.update_condition(course, played)
	var upkeep: int = club.daily_upkeep(course)
	var report := {"day": club.day, "closed": false, "tournament": ev.name, "income": 0, "upkeep": upkeep,
		"profit": 0, "money": club.money, "reputation": club.reputation, "visitors": 0}
	club._finish_day(report, gate + prize, upkeep)
	var xp := XP_TOURNEY_PLAYED
	if me.place == 1:
		xp = XP_TOURNEY_WIN
	elif me.place <= 3:
		xp = XP_TOURNEY_TOP3
	var levels := add_xp(xp)
	run.event_done = true
	return {"rows": rows, "place": me.place, "prize": prize, "gate": gate, "rep_change": rep_change,
		"xp": xp, "levels": levels, "report": report}


## Re-applies the site's effects on the club (after loading a save).
func refresh(club) -> void:
	_update_rival_pull(club)


func _update_rival_pull(club) -> void:
	if run.is_empty() or site().event.kind != "rival" or bool(run.event_done):
		club.arrival_mult = 1.0
		return
	var gap := clampf(float(run.rival_rep) - club.reputation, 0.0, 1.0)
	club.arrival_mult = 1.0 - RIVAL_PULL * gap


## After a public day (report from club.simulate_day). Returns notes for the
## player: [{kind: "goal"|"event"|"warn"|"won"|"failed", text}].
func end_of_day(club, course, report: Dictionary) -> Array:
	var notes: Array = []
	if run.is_empty() or run.status != "playing":
		return notes
	var ev: Dictionary = site().event
	# Celebrity: judged on the day's average happiness.
	if ev.kind == "celebrity" and not bool(run.event_done) and int(report.get("day", -1)) == int(run.event_day):
		run.celeb_tries = int(run.celeb_tries) + 1
		var sat := float(report.get("avg_satisfaction", 0.0))
		if not report.get("closed", false) and sat >= float(ev.needs):
			run.event_done = true
			club.reputation = clampf(club.reputation + CELEB_REP_WIN, 0.0, club.MAX_REPUTATION)
			notes.append({"kind": "event", "text": "%s loved the course (happiness %d, needed %d)! Word spreads: +%.1f stars." % [
				ev.who, roundi(sat), roundi(ev.needs), CELEB_REP_WIN]})
		else:
			run.event_day = int(report.day) + CELEB_RETRY_DAYS
			club.reputation = clampf(club.reputation + CELEB_REP_LOSE, 0.0, club.MAX_REPUTATION)
			notes.append({"kind": "warn", "text": "%s wasn't impressed (happiness %d, needed %d): %.1f stars. They'll give it another go on day %d." % [
				ev.who, roundi(sat), roundi(ev.needs), CELEB_REP_LOSE, run.event_day]})
	# Rival: their rating climbs; stay ahead for enough days in a row.
	if ev.kind == "rival" and not bool(run.event_done):
		run.rival_rep = minf(float(ev.cap), float(run.rival_rep) + float(ev.growth))
		if club.reputation > float(run.rival_rep):
			run.rival_streak = int(run.rival_streak) + 1
			if int(run.rival_streak) >= int(ev.streak):
				run.event_done = true
				notes.append({"kind": "event", "text": "%s can't keep up: their regulars are yours now." % ev.name})
		else:
			if int(run.rival_streak) > 0:
				notes.append({"kind": "warn", "text": "%s pulled level again (%.1f stars)." % [ev.name, run.rival_rep]})
			run.rival_streak = 0
	_update_rival_pull(club)
	return notes + check_end(club, course)


## Goals met right now (any time, e.g. after building a hole); marks the site won
## when all are met.
func check_goals(club, course) -> Array:
	var notes: Array = []
	if run.is_empty() or run.status != "playing":
		return notes
	for t in update_goals(club, course):
		notes.append({"kind": "goal", "text": "Goal met: %s." % t})
	if all_met():
		run.status = "won"
		notes.append({"kind": "won", "text": "%s is complete!" % site().name})
	return notes


## Goals, bankruptcy and the deadline, checked at the end of any day.
func check_end(club, course) -> Array:
	var notes := check_goals(club, course)
	if run.is_empty() or run.status != "playing":
		return notes
	if club.money < 0:
		run.bankrupt_days = int(run.bankrupt_days) + 1
		if int(run.bankrupt_days) >= BANKRUPT_DAYS:
			run.status = "failed"
			run.reason = "The bank took the land after %d days in the red." % BANKRUPT_DAYS
			notes.append({"kind": "failed", "text": run.reason})
			return notes
		notes.append({"kind": "warn", "text": "You're in the red. %d more day%s below $0 and the bank takes the land." % [
			BANKRUPT_DAYS - int(run.bankrupt_days), "" if BANKRUPT_DAYS - int(run.bankrupt_days) == 1 else "s"]})
	else:
		run.bankrupt_days = 0
	if int(club.day) > int(run.deadline):
		run.status = "failed"
		run.reason = "Time ran out: the deadline was day %d." % int(run.deadline)
		notes.append({"kind": "failed", "text": run.reason})
	return notes


## Pays out a won site: XP, unlock, carry-over. Returns {xp, levels, carry, last}.
func claim_win(club) -> Dictionary:
	var i := int(run.index)
	var s := site()
	var first_time := not completed.has(s.id)
	var xp := XP_SITE_BASE + XP_SITE_PER * (i + 1) if first_time else XP_SITE_BASE / 2
	var levels := add_xp(xp)
	var c := 0
	if first_time:
		completed.append(s.id)
		c = mini(CARRY_MAX, maxi(0, roundi(club.money * CARRY_SHARE)))
		carry = c
	unlocked = maxi(unlocked, mini(i + 1, Sites.count() - 1))
	var last := i == Sites.count() - 1
	if last:
		finished_career = true
	run = {}
	return {"xp": xp, "levels": levels, "carry": c, "last": last}


# --- Save -------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "pro": pro.duplicate(true), "unlocked": unlocked,
		"completed": completed.duplicate(), "carry": carry, "finished": finished_career,
		"run": run.duplicate(true)}


func from_dict(d: Dictionary) -> String:
	if int(d.get("version", 0)) < 1 or int(d.get("version", 0)) > SAVE_VERSION:
		return "unknown career save version"
	var p = d.get("pro", {})
	if not (p is Dictionary) or p.is_empty():
		return "career save has no pro"
	new_career(str(p.get("base", "")), str(p.get("name", "")))
	pro.xp = maxi(0, int(p.get("xp", 0)))
	pro.level = clampi(int(p.get("level", 1)), 1, MAX_LEVEL)
	pro.unspent = maxi(0, int(p.get("unspent", 0)))
	var pts = p.get("points", {})
	for s in STATS:
		pro.points[s] = maxi(0, int(pts.get(s, 0))) if pts is Dictionary else 0
	unlocked = clampi(int(d.get("unlocked", 0)), 0, Sites.count() - 1)
	completed = []
	for id in d.get("completed", []):
		if Sites.index_of(str(id)) >= 0:
			completed.append(str(id))
	carry = maxi(0, int(d.get("carry", 0)))
	finished_career = bool(d.get("finished", false))
	run = {}
	var r = d.get("run", {})
	if r is Dictionary and not r.is_empty():
		var idx := int(r.get("index", -1))
		if idx >= 0 and idx < Sites.count():
			run = r.duplicate(true)
			run.index = idx
			var met: Array = []
			for k in 3:
				met.append(bool((r.get("met", []) as Array)[k]) if (r.get("met", []) as Array).size() > k else false)
			run.met = met
			for key in ["deadline", "bankrupt_days", "event_day", "rival_streak", "celeb_tries"]:
				run[key] = int(r.get(key, 0))
			run.rival_rep = float(r.get("rival_rep", 0.0))
			run.event_done = bool(r.get("event_done", false))
			run.status = str(r.get("status", "playing"))
			run.reason = str(r.get("reason", ""))
	return ""
