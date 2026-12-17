## The club: money, green fee, reputation and the day-by-day core loop.
## Golfers arrive, pay, play every open hole, and leave happy or not.
## Pure logic, no drawing. Every tuning number is a first-pass GUESS.
extends RefCounted

const T = preload("res://scripts/sim/terrain.gd")
const GolferSim = preload("res://scripts/sim/golfer_sim.gd")
const Thoughts = preload("res://scripts/sim/thoughts.gd")
const Opinions = preload("res://scripts/sim/opinions.gd")
const GolferTypes = preload("res://scripts/sim/golfer_types.gd")
const Buildings = preload("res://scripts/sim/buildings.gd")
const DayTimeline = preload("res://scripts/sim/day_timeline.gd")
const HoleTraits = preload("res://scripts/sim/hole_traits.gd")

const SAVE_VERSION := 2 # 2 added staff; version 1 saves still load

const START_MONEY := 50000 # GUESS
const DEFAULT_FEE := 5 # GUESS: dollars per hole
const START_REPUTATION := 1.0 # GUESS
const MAX_REPUTATION := 5.0
const HISTORY_DAYS := 30

## Cost to turn one tile into each terrain, in T order:
## ROUGH, FAIRWAY, GREEN, SAND, WATER, TREES, PATH.
## The ROUGH entry is the clearing fee for turning anything back to rough.
const BUILD_COST: Array = [2, 10, 40, 15, 40, 20, 12] # GUESS
## Daily upkeep per tile, in dollars, in T order. Summed as floats, then rounded.
const UPKEEP: Array = [0.01, 0.1, 0.8, 0.15, 0.05, 0.02, 0.03] # GUESS

## Potential arrivals per day before scaling. GUESS
const BASE_ARRIVALS := 24.0
## Arrival scale = REP_BASE + REP_PER_STAR * stars. GUESS
const ARRIVAL_REP_BASE := 0.5
const ARRIVAL_REP_PER_STAR := 0.25
## Arrival scale from hole count: lerp(min, max, holes / 18). GUESS
const ARRIVAL_HOLES_MIN := 0.6
const ARRIVAL_HOLES_MAX := 1.4
## Random day-to-day wobble in arrivals, +/- this fraction. GUESS
const ARRIVAL_WOBBLE := 0.15

const START_SATISFACTION := 60.0 # GUESS
## Strokes over par a golfer expects: lerp(beginner, expert, skill). GUESS:
## roughly the sim's average on the sample course, so an average round is neutral.
const EXPECT_OVER_PAR_BEGINNER := 1.3
const EXPECT_OVER_PAR_EXPERT := -0.4
## Per-hole satisfaction points (before averaging over the round). GUESS
const PTS_PER_STROKE_VS_EXPECT := 3.0
const PTS_SCORE_CAP := 8.0
const PTS_PENALTY := -4.0 # each water or out-of-bounds penalty
const PTS_THREE_PUTT := -2.0
const PTS_BIRDIE := 4.0
const PTS_EAGLE := 6.0
const PTS_PICKED_UP := -5.0
const PTS_TASTE := 8.0 # full-weight taste for a perfect match
## Bad-hole points are multiplied by lerp(IMPATIENT, PATIENT, temperament). GUESS
const TEMPER_IMPATIENT := 1.5
const TEMPER_PATIENT := 0.6
## Round satisfaction = START + mean hole points * this + price term. GUESS
const HOLE_POINTS_SCALE := 4.0
## Price term: + PRICE_BONUS when paying nothing, falling to PRICE_PENALTY at
## the golfer's full budget. GUESS
const PRICE_BONUS := 8.0
const PRICE_PENALTY := -10.0
## Pace of play. Waiting on a tee for the group ahead costs happiness. Seconds are
## replay seconds from day_timeline.gd (a whole hole takes about 40-60 of them).
## A wait shorter than WAIT_FREE is not noticed. GUESS
const WAIT_FREE := 3.0
## Satisfaction lost per second waited past WAIT_FREE, times temper (impatient
## golfers mind more). GUESS
const WAIT_PENALTY_PER_SEC := 0.35
## Most satisfaction one round can lose to waiting. GUESS
const WAIT_PENALTY_MAX := 20.0
## A single wait this long gets a remark in the feed. GUESS
const WAIT_REMARK_SECS := 12.0
## Scenery: trees/water tiles within this many tiles of the tee-cup line. GUESS
const SCENERY_RADIUS := 3.0
## Tiles closer than this to the line count as "in play", not scenery. GUESS
const SCENERY_IN_PLAY := 1.0
## Share of nearby scenery tiles that counts as "fully scenic". GUESS
const SCENERY_FULL := 0.35
## Length taste: 0 at LENGTH_SHORT yards, 1 at LENGTH_LONG yards. GUESS
const LENGTH_SHORT := 150.0
const LENGTH_LONG := 550.0
## Challenge: average strokes over par across today's golfers that counts as
## "very hard" (challenge 1.0). GUESS
const CHALLENGE_FULL_OVER_PAR := 2.5
## Fraction of the gap to the target rating that reputation closes each day. GUESS
const REPUTATION_RATE := 0.2
const FEED_SIZE := 8
## Price ratios (fee paid / budget for the holes played) for course comments. GUESS
## Staff. Wages are dollars per day per person. GUESS
const STAFF := {
	"greenskeeper": {"label": "Greenskeepers", "wage": 30,
		"blurb": "Restore worn holes. Each one brings back about 50 condition points a day, worst hole first."},
	"marshal": {"label": "Marshals", "wage": 25,
		"blurb": "Keep golfers moving, so there is less waiting on tees."},
}
const MAX_STAFF := 20
## Course condition (0-100 per hole). Every round played wears a hole down; the
## weather takes a little each day; grass grows back a little on its own; each
## greenskeeper restores KEEPER_POINTS a day, worst hole first. GUESS
const WEAR_PER_ROUND := 0.5
const WEAR_PER_DAY := 2.0
const REGROW_PER_DAY := 3.0
const KEEPER_POINTS := 50.0
## Below CONDITION_OK a hole costs happiness, up to PTS_CONDITION at 0. At or above
## CONDITION_GREAT golfers notice how nice it is. GUESS
const CONDITION_OK := 75.0
const CONDITION_GREAT := 90.0
const PTS_CONDITION := -8.0
const PTS_GREAT_CONDITION := 1.0
## Marshals make golfers walk and dawdle less. The first ones help most: the
## speed-up approaches MARSHAL_MAX_BOOST, closing MARSHAL_TAPER of the remaining
## gap with each marshal. GUESS
const MARSHAL_MAX_BOOST := 0.7
const MARSHAL_TAPER := 0.22
## Wait penalties are worked out per hole and scaled to this many holes, so an
## 18-hole round isn't punished six times as hard as a 3-hole one. GUESS
const WAIT_REF_HOLES := 3.0

## Memberships. Members pay weekly dues (charged a seventh each day) instead of
## green fees, and come back often. Happy visitors may join if they can afford
## the dues; unhappy members cancel. Members mind condition and waiting more. GUESS
const MEMBER_PLAY_CHANCE := 0.35 # chance each member plays on a given day
const MEMBER_JOIN_SAT := 75.0 # a visitor this happy may join
const MEMBER_JOIN_CHANCE := 0.15
const MEMBER_QUIT_SAT := 55.0 # a member this unhappy may cancel
const MEMBER_QUIT_CHANCE := 0.5
const MEMBERS_PER_HOLE := 8 # the club fills up at this many members per open hole
## Most a golfer will pay in weekly dues: what they'd spend on the rounds they
## expect to play in a week (at their budget), times this discount. GUESS
const DUES_DISCOUNT := 0.8
## Members feel condition and waiting this much more than visitors.
const MEMBER_FUSSINESS := 1.5
## Extra unhappiness for members when the worst hole is completely worn out.
const MEMBER_WORN_PENALTY := 10.0
## With a cart barn, golfers ride between shots: everyone gets round faster.
const CART_SPEED := 1.25

const VALUE_RATIO := 0.6
const PRICEY_RATIO := 0.85

var money := START_MONEY
var green_fee_per_hole := DEFAULT_FEE
var reputation := START_REPUTATION
var day := 1
var history: Array = []
## Weekly membership dues in dollars; 0 means memberships aren't offered.
var membership_dues := 0
## Members: golfer dicts from GolferTypes.make_golfer, kept between days.
var members: Array = []
## Ids of goals reached (see goals.gd).
var goals_done: Array = []
## Set by from_dict when the save predates goals, so the game can mark goals
## already met without paying for them.
var goals_backfill := false
## Staff on the payroll, by STAFF id.
var staff := {"greenskeeper": 1, "marshal": 0}
## Scales the day's arrivals (career mode: a rival club drawing golfers away).
## Not saved: the career sets it.
var arrival_mult := 1.0


# --- Building and upkeep -----------------------------------------------------

## Cost of changing the given Vector2i cells to new_terrain. Cells that are
## already that terrain, or off the map, cost nothing.
func paint_cost(course, cells: Array, new_terrain: int) -> int:
	var total := 0
	for c in cells:
		var cur: int = course.get_cell(c)
		if cur == -1 or cur == new_terrain:
			continue
		total += BUILD_COST[new_terrain]
	return total


## Earthworks: dollars per step of height moved at one grid vertex. GUESS
const EARTH_COST_PER_STEP := 6


func earth_cost(steps: int) -> int:
	return steps * EARTH_COST_PER_STEP


func can_afford(amount: int) -> bool:
	return amount <= money


func try_spend(amount: int) -> bool:
	if amount < 0 or amount > money:
		return false
	money -= amount
	return true


func daily_upkeep(course) -> int:
	var counts: Array = []
	counts.resize(T.NAMES.size())
	counts.fill(0)
	for t in course.tiles:
		counts[t] += 1
	var total := 0.0
	for i in counts.size():
		total += counts[i] * UPKEEP[i]
	for b in course.buildings:
		total += Buildings.TYPES[b.type].upkeep
	return roundi(total) + daily_wages()


## Wages for everyone on the payroll, per day.
func daily_wages() -> int:
	var total := 0
	for id in STAFF:
		total += STAFF[id].wage * int(staff.get(id, 0))
	return total


func set_staff(id: String, count: int) -> void:
	if STAFF.has(id):
		staff[id] = clampi(count, 0, MAX_STAFF)


## How much faster golfers get round with the marshals on duty (1 = no marshals).
func pace_speed() -> float:
	var m := int(staff.get("marshal", 0))
	return 1.0 + MARSHAL_MAX_BOOST * (1.0 - pow(1.0 - MARSHAL_TAPER, m))


## End of day: play wears each played hole, the weather takes a little, grass
## regrows, and greenskeepers fix the worst holes first. rounds[i] = rounds played on hole i.
func update_condition(course, rounds: Dictionary) -> void:
	for i in course.holes.size():
		var h: Dictionary = course.holes[i]
		var c: float = h.get("condition", 100.0)
		c -= WEAR_PER_ROUND * rounds.get(i, 0) + WEAR_PER_DAY
		c += REGROW_PER_DAY
		h.condition = clampf(c, 0.0, 100.0)
	var budget := KEEPER_POINTS * int(staff.get("greenskeeper", 0))
	# Hand out repairs in small chunks to whichever hole is worst right now.
	while budget > 0.0:
		var worst := -1
		for i in course.holes.size():
			if course.hole_ready(i) and course.holes[i].condition < 100.0 and (worst == -1 or course.holes[i].condition < course.holes[worst].condition):
				worst = i
		if worst == -1:
			break
		var fix := minf(minf(5.0, budget), 100.0 - course.holes[worst].condition)
		course.holes[worst].condition += fix
		budget -= fix


# --- The day -----------------------------------------------------------------

func playable_holes(course) -> Array:
	var out: Array = []
	for i in course.hole_count():
		if course.hole_problem(i) == "":
			out.append(i)
	return out


## keep_shots: also store every golfer's shots per hole in report.golfers[i].rounds
## ([{hole, shots, thought, strokes, par}]), so the day can be replayed on screen.
func simulate_day(course, rng: RandomNumberGenerator, keep_shots: bool = false) -> Dictionary:
	var upkeep := daily_upkeep(course)
	var report := {
		"day": day, "closed": false, "reason": "", "visitors": 0, "turned_away": 0,
		"turned_away_by_type": {}, "by_type": {}, "avg_satisfaction": 0.0,
		"income": 0, "upkeep": upkeep, "profit": 0, "money": money,
		"reputation": reputation, "feed": [], "hole_stats": [], "golfers": [],
		"fees": 0, "shop_income": 0, "dues": 0, "members": members.size(), "members_played": 0,
		"joined": 0, "quit": 0, "avg_wait": 0.0, "avg_wait_per_hole": 0.0, "wages": daily_wages(),
	}
	for id in GolferTypes.ids():
		report.by_type[id] = 0
		report.turned_away_by_type[id] = 0

	var open := playable_holes(course)
	var feed := {}
	# Members who no longer think the dues are worth it (or whose course is
	# closed) may cancel. Dues are paid by whoever is still a member this morning.
	_review_members(open.size(), report, feed, rng)
	var dues_today := roundi(float(membership_dues) * members.size() / 7.0)
	report.dues = dues_today
	if open.is_empty():
		# Closed: no golfers, but the grass still needs mowing.
		report.closed = true
		report.reason = "No playable holes. Every hole needs a tee and a cup on a green."
		report.members = members.size()
		report.feed = top_feed(feed, FEED_SIZE)
		update_condition(course, {})
		_finish_day(report, dues_today, upkeep)
		return report

	var n_holes := open.size()

	# 1. Arrivals.
	var hole_scale := lerpf(ARRIVAL_HOLES_MIN, ARRIVAL_HOLES_MAX, minf(n_holes, 18) / 18.0)
	var rep_scale := ARRIVAL_REP_BASE + ARRIVAL_REP_PER_STAR * reputation
	var wobble := rng.randf_range(1.0 - ARRIVAL_WOBBLE, 1.0 + ARRIVAL_WOBBLE)
	var arrivals := maxi(1, roundi(BASE_ARRIVALS * rep_scale * hole_scale * wobble * arrival_mult))
	var price := green_fee_per_hole * n_holes
	var players: Array = []
	# Members who fancy a round today come first; they pay no green fee.
	for m in members:
		if rng.randf() < MEMBER_PLAY_CHANCE:
			var g: Dictionary = m.duplicate()
			g.member = true
			g.member_ref = m
			g.price_ratio = 0.0
			report.by_type[g.type] += 1
			players.append(g)
	report.members_played = players.size()
	for i in arrivals:
		var g := GolferTypes.make_golfer(GolferTypes.pick_type(reputation, rng), rng)
		var budget_here: float = g.budget * n_holes / 18.0
		if price > budget_here:
			report.turned_away += 1
			report.turned_away_by_type[g.type] += 1
			_add(feed, "Too pricey for me.")
			continue
		g.price_ratio = price / maxf(1.0, budget_here)
		report.by_type[g.type] += 1
		players.append(g)

	# 2. Everyone plays every open hole. Keep raw results for the second pass.
	var saved_current: int = course.current
	var sim := GolferSim.new()
	var results: Array = [] # results[p][h] = {strokes, par, holed, facts}
	for g in players:
		sim.skill = g.skill
		var row: Array = []
		for hi in n_holes:
			course.current = open[hi]
			var r := sim.play(course, rng)
			var f := Thoughts.summarize(r)
			var entry := {"strokes": r.strokes, "par": r.par, "facts": f, "thought": Thoughts.hole_thought(r, rng)}
			entry.shots = r.shots
			entry.hole = open[hi]
			row.append(entry)
		results.append(row)
	course.current = saved_current

	# 2b. Walk the day through: who waited on which tee for the group ahead.
	var tl_golfers: Array = []
	for p in players.size():
		var rounds: Array = []
		for h in results[p]:
			rounds.append({"hole": h.hole, "shots": h.shots, "thought": h.thought})
		tl_golfers.append({"name": players[p].name, "rounds": rounds})
	var speed := pace_speed() * (CART_SPEED if course.building_counts().get("cart_barn", 0) > 0 else 1.0)
	var timeline := DayTimeline.build(tl_golfers, course, speed)
	var total_wait := 0.0
	for a in timeline.actors:
		total_wait += a.total_wait
	report.avg_wait = total_wait / maxf(1.0, players.size())
	report.avg_wait_per_hole = report.avg_wait / n_holes
	if keep_shots:
		DayTimeline.add_staff(timeline, course, staff)
		report.timeline = timeline

	# 3. Per-hole character: length, scenery and how hard it played today.
	var hole_info: Array = []
	for hi in n_holes:
		var i: int = open[hi]
		var over := 0.0
		for row in results:
			over += row[hi].strokes - row[hi].par
		over /= maxf(1.0, results.size())
		hole_info.append({
			"length": clampf((course.hole_yards_of(i) - LENGTH_SHORT) / (LENGTH_LONG - LENGTH_SHORT), 0.0, 1.0),
			"scenery": scenery_of(course, i),
			"challenge": clampf(over / CHALLENGE_FULL_OVER_PAR, 0.0, 1.0),
			"points": 0.0, "strokes": 0, "water": 0, "sand": 0, "three_putt": 0,
			"condition": float(course.holes[i].get("condition", 100.0)),
			"traits": HoleTraits.traits_of(course, i),
		})

	# 4. Satisfaction. Buildings add (or their absence takes away) happiness for everyone.
	var facilities := Buildings.effects(course.building_counts(), n_holes)
	var sat_total := 0.0
	for p in players.size():
		var g: Dictionary = players[p]
		var taste: Dictionary = GolferTypes.get_type(g.type).taste
		var temper := lerpf(TEMPER_IMPATIENT, TEMPER_PATIENT, g.temperament)
		var expect_over := lerpf(EXPECT_OVER_PAR_BEGINNER, EXPECT_OVER_PAR_EXPERT, g.skill)
		var pts_sum := 0.0
		var total := 0
		var par_total := 0
		var hole_pts: Array = []
		for hi in n_holes:
			var h: Dictionary = results[p][hi]
			var info: Dictionary = hole_info[hi]
			var pts := hole_points(h, info, taste, temper, expect_over)
			hole_pts.append(pts)
			pts_sum += pts
			total += h.strokes
			par_total += h.par
			info.points += pts
			info.strokes += h.strokes
			if h.facts.water > 0:
				info.water += 1
			if h.facts.sand > 0:
				info.sand += 1
			if h.facts.putts >= 3:
				info.three_putt += 1
			_add(feed, "Hole %d: %s" % [open[hi] + 1, h.thought])
			var remark := condition_remark(info.condition, rng)
			if remark != "":
				_add(feed, "Hole %d: %s" % [open[hi] + 1, remark])
		var price_term := lerpf(PRICE_BONUS, PRICE_PENALTY, clampf(g.price_ratio, 0.0, 1.0))
		var waits: Dictionary = timeline.actors[p].waits if p < timeline.actors.size() else {}
		var wait_term := 0.0
		for hole_i in waits:
			var secs: float = waits[hole_i]
			wait_term += maxf(0.0, secs - WAIT_FREE) * WAIT_PENALTY_PER_SEC * temper
			if secs >= WAIT_REMARK_SECS:
				_add(feed, "Hole %d: %s" % [hole_i + 1, wait_remark(g.temperament, rng)])
		wait_term = minf(wait_term * WAIT_REF_HOLES / n_holes, WAIT_PENALTY_MAX)
		var is_member: bool = g.get("member", false)
		if is_member:
			# Dues are paid already; members judge the course on its upkeep and pace.
			price_term = 0.0
			wait_term *= MEMBER_FUSSINESS
			var worst := 100.0
			for info in hole_info:
				worst = minf(worst, info.condition)
			if worst < CONDITION_OK:
				wait_term += (CONDITION_OK - worst) / CONDITION_OK * MEMBER_WORN_PENALTY
		var sat := clampf(START_SATISFACTION + pts_sum / n_holes * HOLE_POINTS_SCALE + price_term
			+ facilities.happiness - wait_term, 0.0, 100.0)
		_membership_update(g, sat, n_holes, open.size(), report, feed, rng)
		for note in facilities.notes:
			if rng.randf() < 0.3:
				_add(feed, note)
		sat_total += sat
		_add(feed, course_comment(sat, g.price_ratio))
		var golfer_report := {
			"name": g.name, "type": g.type, "total": total, "par_total": par_total,
			"satisfaction": roundi(sat),
			"member": is_member,
			"wait": timeline.actors[p].total_wait if p < timeline.actors.size() else 0.0,
		}
		if keep_shots:
			var rounds: Array = []
			for h in results[p]:
				rounds.append({"hole": h.hole, "shots": h.shots, "thought": h.thought,
					"strokes": h.strokes, "par": h.par})
			golfer_report.rounds = rounds
			golfer_report.profile = _profile(g, results[p], hole_info, hole_pts, waits, taste, temper,
				expect_over, START_SATISFACTION + price_term + facilities.happiness, sat, facilities.notes, n_holes)
		report.golfers.append(golfer_report)

	report.visitors = players.size()
	report.avg_satisfaction = sat_total / players.size() if players.size() > 0 else 0.0

	for hi in n_holes:
		var info: Dictionary = hole_info[hi]
		var n := maxf(1.0, players.size())
		report.hole_stats.append({
			"hole": open[hi] + 1,
			"par": course.par_of(open[hi]),
			"avg_strokes": info.strokes / n,
			"water_share": info.water / n,
			"sand_share": info.sand / n,
			"three_putt_share": info.three_putt / n,
			"condition": info.condition,
			"traits": info.traits,
			# GUESS: 2.5 stars for a neutral hole, one star per 3 points.
			"rating": clampf(2.5 + info.points / n / 3.0, 0.0, 5.0) if players.size() > 0 else 0.0,
		})

	report.feed = top_feed(feed, FEED_SIZE)

	# 5. Money and reputation.
	var paying := players.size() - int(report.members_played)
	var income: int = price * paying + int(facilities.spend) * players.size() + dues_today
	report.fees = price * paying
	report.members = members.size()
	report.shop_income = facilities.spend * players.size()
	if players.size() > 0:
		var target := clampf(report.avg_satisfaction / 100.0 * MAX_REPUTATION, 0.0, MAX_REPUTATION)
		reputation = clampf(reputation + (target - reputation) * REPUTATION_RATE, 0.0, MAX_REPUTATION)
	var played := {}
	for i in open:
		played[i] = players.size()
	update_condition(course, played)
	_finish_day(report, income, upkeep)
	return report


## Everything the golfer panel shows about one golfer: who they are, their mood
## after each hole (ending on their day's satisfaction) and what they made of
## each hole and the club. base: satisfaction before any golf is played.
func _profile(g: Dictionary, row: Array, hole_info: Array, hole_pts: Array, waits: Dictionary,
		taste: Dictionary, temper: float, expect_over: float, base: float, sat: float,
		notes: Array, n_holes: int) -> Dictionary:
	var holes: Array = []
	var pts_sum := 0.0
	var wait_sum := 0.0
	for hi in row.size():
		var h: Dictionary = row[hi]
		var w: float = waits.get(h.hole, 0.0)
		pts_sum += hole_pts[hi]
		wait_sum += maxf(0.0, w - WAIT_FREE) * WAIT_PENALTY_PER_SEC * temper
		var mood := clampf(base + pts_sum / n_holes * HOLE_POINTS_SCALE
			- minf(wait_sum * WAIT_REF_HOLES / n_holes, WAIT_PENALTY_MAX), 0.0, 100.0)
		if hi == row.size() - 1:
			mood = sat # the last hole lands on the day's satisfaction exactly
		var hv := Opinions.hole_view(h, hole_info[hi], taste, hole_pts[hi], w, expect_over)
		hv.hole = h.hole
		hv.strokes = h.strokes
		hv.par = h.par
		hv.thought = h.thought
		hv.mood = mood
		hv.wait = w
		holes.append(hv)
	var club_notes: Array = []
	var ratio: float = g.get("price_ratio", 0.0)
	if g.get("member", false):
		club_notes.append("A member: plays for free on dues.")
	elif ratio <= VALUE_RATIO:
		club_notes.append("Green fee: a bargain.")
	elif ratio > PRICEY_RATIO:
		club_notes.append("Green fee: steep for my budget.")
	else:
		club_notes.append("Green fee: fair.")
	for note in notes:
		club_notes.append(note)
	return {
		"type_name": GolferTypes.get_type(g.type).get("name", g.type),
		"skill": g.get("skill", 0.5), "temperament": g.get("temperament", 0.5),
		"start_mood": clampf(base, 0.0, 100.0), "holes": holes,
		"comment": course_comment(sat, ratio), "club_notes": club_notes,
	}


func _finish_day(report: Dictionary, income: int, upkeep: int) -> void:
	money += income - upkeep
	report.income = income
	report.profit = income - upkeep
	report.money = money
	report.reputation = reputation
	day += 1
	history.append(report)
	while history.size() > HISTORY_DAYS:
		history.pop_front()


## Satisfaction points for one played hole. h: {strokes, par, facts}.
## info: {length, scenery, challenge} each 0..1. Positive is good.
static func hole_points(h: Dictionary, info: Dictionary, taste: Dictionary, temper: float, expect_over: float) -> float:
	var f: Dictionary = h.facts
	var diff: int = h.strokes - h.par
	# Score against what this golfer expects of themself.
	var vs_expect := expect_over - diff
	var score_pts := clampf(vs_expect * PTS_PER_STROKE_VS_EXPECT, -PTS_SCORE_CAP, PTS_SCORE_CAP)
	var bad := 0.0
	var good := 0.0
	if score_pts < 0.0:
		bad += score_pts
	else:
		good += score_pts
	bad += (f.water + f.oob) * PTS_PENALTY
	if f.putts >= 3:
		bad += PTS_THREE_PUTT
	if not f.holed:
		bad += PTS_PICKED_UP
	if f.holed and diff <= -2:
		good += PTS_EAGLE
	elif f.holed and diff == -1:
		good += PTS_BIRDIE
	# Taste. Challenge and length are centred so a middling hole is neutral.
	var t := 0.0
	t += taste.challenge * (info.challenge - 0.35) # GUESS centre
	t += taste.length * (info.length - 0.4) # GUESS centre
	if f.water == 0 and f.trees == 0:
		t += taste.scenery * info.scenery
	t += taste.easy * clampf(vs_expect / 2.0, -1.0, 1.0)
	# Design traits (island green, dogleg...) please some golfers and worry others.
	t += HoleTraits.points_for(info.get("traits", []), taste) / PTS_TASTE
	# Condition: a worn hole annoys everyone; a pristine one is a small treat.
	var cond: float = info.get("condition", 100.0)
	if cond < CONDITION_OK:
		bad += PTS_CONDITION * (CONDITION_OK - cond) / CONDITION_OK
	elif cond >= CONDITION_GREAT:
		good += PTS_GREAT_CONDITION
	return good + bad * temper + t * PTS_TASTE


## 0..1: how much trees and water frame the tee-cup line without being on it.
static func scenery_of(course, i: int) -> float:
	var a: Vector2 = course.cell_center(course.holes[i].tee)
	var b: Vector2 = course.cell_center(course.holes[i].cup)
	var r := SCENERY_RADIUS
	var x0 := maxi(0, floori(minf(a.x, b.x) - r))
	var x1 := mini(course.W - 1, ceili(maxf(a.x, b.x) + r))
	var y0 := maxi(0, floori(minf(a.y, b.y) - r))
	var y1 := mini(course.H - 1, ceili(maxf(a.y, b.y) + r))
	var near := 0
	var pretty := 0
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d > r:
				continue
			near += 1
			if d < SCENERY_IN_PLAY:
				continue
			var t: int = course.get_cell(Vector2i(x, y))
			if t == T.TREES or t == T.WATER:
				pretty += 1
	if near == 0:
		return 0.0
	# Decor (benches, flower beds, fountains) near the line of play counts too.
	var extra := 0.0
	for bld in course.buildings:
		var sc: float = Buildings.TYPES[bld.type].get("scenery", 0.0)
		if sc <= 0.0:
			continue
		var p := Vector2(bld.cell) + Vector2(0.5, 0.5)
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if d <= r + 1.0 and d >= SCENERY_IN_PLAY:
			extra += sc
	return clampf((pretty + extra) / near / SCENERY_FULL, 0.0, 1.0)


## The most this golfer would pay per week to be a member of an n-hole course.
static func max_dues(g: Dictionary, n_holes: int) -> float:
	return g.budget * n_holes / 18.0 * MEMBER_PLAY_CHANCE * 7.0 * DUES_DISCOUNT


## Each morning: a member who thinks the dues are no longer worth it for this
## course (fewer holes, higher dues, or closed) cancels, half the time. GUESS
func _review_members(n_holes: int, report: Dictionary, feed: Dictionary, rng: RandomNumberGenerator) -> void:
	for i in range(members.size() - 1, -1, -1):
		if membership_dues > max_dues(members[i], n_holes) and rng.randf() < 0.5:
			members.remove_at(i)
			report.quit += 1
			_add(feed, "The dues aren't worth it any more. I'm out.")


## After a round: a happy visitor may join, an unhappy member may cancel.
func _membership_update(g: Dictionary, sat: float, n_holes: int, _open: int, report: Dictionary,
		feed: Dictionary, rng: RandomNumberGenerator) -> void:
	if g.get("member", false):
		if sat < MEMBER_QUIT_SAT and rng.randf() < MEMBER_QUIT_CHANCE:
			for i in members.size():
				if is_same(members[i], g.get("member_ref")):
					members.remove_at(i)
					report.quit += 1
					_add(feed, "I'm cancelling my membership.")
					break
		return
	if membership_dues <= 0 or sat < MEMBER_JOIN_SAT:
		return
	if members.size() >= MEMBERS_PER_HOLE * n_holes:
		return
	if membership_dues > max_dues(g, n_holes):
		return
	if rng.randf() < MEMBER_JOIN_CHANCE:
		var m := {}
		for k in ["name", "type", "skill", "budget", "temperament"]:
			m[k] = g[k]
		members.append(m)
		report.joined += 1
		_add(feed, "Loved it. I'm joining the club!")


## What a golfer might say about a hole's condition ("" most of the time).
static func condition_remark(cond: float, rng: RandomNumberGenerator) -> String:
	if cond < 50.0 and rng.randf() < 0.5:
		return ["These greens are like a ploughed field.", "Does anyone mow this place?"][rng.randi() % 2]
	if cond < CONDITION_OK and rng.randf() < 0.3:
		return ["Bumpy greens today.", "The grass is looking tired."][rng.randi() % 2]
	if cond >= 97.0 and rng.randf() < 0.1:
		return "Lovely smooth greens."
	return ""


## What a golfer says after a long wait on a tee. temperament 0 = impatient.
static func wait_remark(temperament: float, rng: RandomNumberGenerator) -> String:
	var calm := ["Bit of a wait on the tee.", "Had time for a sandwich on the tee."]
	var cross := ["Waited ages on the tee!", "Slow group ahead. So slow.", "Is anyone running this place?"]
	var pool: Array = calm if temperament >= 0.5 else cross
	return pool[rng.randi() % pool.size()]


## One course-level remark from a golfer, given satisfaction and price ratio.
static func course_comment(sat: float, price_ratio: float) -> String:
	if price_ratio > PRICEY_RATIO and sat < 55.0: # GUESS
		return "Too expensive for what it is."
	if sat >= 70.0: # GUESS
		return "I'd come back." if price_ratio > VALUE_RATIO else "Great value for money."
	if sat < 40.0: # GUESS
		return "Not coming back here."
	if price_ratio <= VALUE_RATIO:
		return "Great value for money."
	return "It was all right."


static func top_feed(feed: Dictionary, n: int) -> Array:
	var keys: Array = feed.keys()
	keys.sort_custom(func(a, b): return feed[a] > feed[b] or (feed[a] == feed[b] and a < b))
	var out: Array = []
	for k in keys.slice(0, n):
		out.append([k, feed[k]])
	return out


static func _add(feed: Dictionary, text: String) -> void:
	feed[text] = feed.get(text, 0) + 1


# --- Save and load -----------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION, "money": money, "green_fee_per_hole": green_fee_per_hole,
		"reputation": reputation, "day": day, "staff": staff.duplicate(),
		"membership_dues": membership_dues, "members": members.duplicate(true),
		"goals_done": goals_done.duplicate(),
	}


## Returns "" on success, or an error message. History is not saved.
func from_dict(d: Dictionary) -> String:
	var version := int(d.get("version", 0))
	if version < 1 or version > SAVE_VERSION:
		return "unknown club save version"
	money = int(d.get("money", START_MONEY))
	green_fee_per_hole = maxi(0, int(d.get("green_fee_per_hole", DEFAULT_FEE)))
	reputation = clampf(float(d.get("reputation", START_REPUTATION)), 0.0, MAX_REPUTATION)
	day = maxi(1, int(d.get("day", 1)))
	staff = {"greenskeeper": 1, "marshal": 0}
	var saved_staff = d.get("staff", {"greenskeeper": 1})
	if saved_staff is Dictionary:
		for id in STAFF:
			set_staff(id, int(saved_staff.get(id, 0)))
	goals_done = []
	goals_backfill = not d.has("goals_done")
	var saved_goals = d.get("goals_done", [])
	if saved_goals is Array:
		for id in saved_goals:
			goals_done.append(str(id))
	membership_dues = maxi(0, int(d.get("membership_dues", 0)))
	members = []
	var saved_members = d.get("members", [])
	if saved_members is Array:
		for m in saved_members:
			if m is Dictionary and GolferTypes.ids().has(str(m.get("type", ""))):
				members.append({"name": str(m.get("name", "Member")), "type": str(m.type),
					"skill": clampf(float(m.get("skill", 0.5)), 0.0, 1.0),
					"budget": maxi(0, int(m.get("budget", 0))),
					"temperament": clampf(float(m.get("temperament", 0.5)), 0.0, 1.0)})
	history = []
	return ""
