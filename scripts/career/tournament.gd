## A career tournament: a field of touring pros plays every playable hole once,
## your pro's score is added, and the leaderboard decides the prize money.
## Pure logic.
extends RefCounted

const GolferSim = preload("res://scripts/sim/golfer_sim.gd")

const FIELD_SIZE := 11
## Skill spread around the site's field skill. GUESS
const FIELD_SPREAD := 0.1
## Shares of the purse for 1st, 2nd and 3rd.
const PRIZE_SHARES := [0.5, 0.25, 0.15]

const FIRST := ["Ash", "Bea", "Cormac", "Delia", "Emil", "Fran", "Gus", "Hana", "Ivo", "Jules", "Kit",
	"Lars", "Mina", "Nico", "Odette", "Pip", "Quinn", "Remy", "Saskia", "Teo", "Uma", "Vic", "Wren", "Yusuf"]
const LAST := ["Abernethy", "Blackwood", "Castellan", "Drummond", "Esterhay", "Fairlie", "Gorse",
	"Holloway", "Ingleby", "Jessop", "Kestrel", "Lindqvist", "Moorcroft", "Nettle", "Oakhurst",
	"Pell", "Quarrie", "Rookwood", "Strand", "Tarrant", "Underhill", "Voss", "Whitlock", "Yarrow"]


## The touring pros for this event: [{name, skill}].
static func make_field(field_skill: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var used := {}
	while out.size() < FIELD_SIZE:
		var name := "%s %s" % [FIRST[rng.randi() % FIRST.size()], LAST[rng.randi() % LAST.size()]]
		if used.has(name):
			continue
		used[name] = true
		out.append({"name": name,
			"skill": clampf(field_skill + rng.randf_range(-FIELD_SPREAD, FIELD_SPREAD), 0.05, 1.0)})
	return out


## Plays one simulated round over these holes; returns strokes per hole. Pass an
## array as rounds to also get each hole's shots ({hole, shots, thought}), for
## showing the round on the course.
static func sim_round(course, holes: Array, skill: float, rng: RandomNumberGenerator, rounds = null) -> Array:
	var keep: int = course.current
	var scores: Array = []
	var sim = GolferSim.new()
	sim.skill = skill
	for i in holes:
		course.current = i
		var r: Dictionary = sim.play(course, rng)
		scores.append(int(r.strokes))
		if rounds is Array:
			rounds.append({"hole": i, "shots": r.shots,
				"thought": GolferSim.score_name(int(r.strokes), int(r.par)) if r.strokes < r.par else ""})
	course.current = keep
	return scores


## The skill a simulated round uses for your pro (average of their three stats).
static func pro_sim_skill(stats: Dictionary) -> float:
	return (float(stats.power) + float(stats.accuracy) + float(stats.putting)) / 3.0


## Sorted leaderboard: [{name, total, vs_par, you, place, prize}]. Ties share a
## place and split its prize money (your pro is listed below the field on a tie).
static func leaderboard(field: Array, field_scores: Array, you_name: String, you_scores: Array,
		total_par: int, purse: int) -> Array:
	var rows: Array = []
	for k in field.size():
		var t := _sum(field_scores[k])
		rows.append({"name": field[k].name, "total": t, "vs_par": t - total_par, "you": false})
	var yt := _sum(you_scores)
	rows.append({"name": you_name, "total": yt, "vs_par": yt - total_par, "you": true})
	rows.sort_custom(func(a, b) -> bool:
		if a.total != b.total:
			return a.total < b.total
		return (not a.you) and b.you)
	# Tied players share the place and split the prizes of the spots they fill.
	var k := 0
	while k < rows.size():
		var n := 1
		while k + n < rows.size() and rows[k + n].total == rows[k].total:
			n += 1
		var pool := 0.0
		for j in range(k, k + n):
			pool += PRIZE_SHARES[j] if j < PRIZE_SHARES.size() else 0.0
		for j in range(k, k + n):
			rows[j].place = k + 1
			rows[j].prize = roundi(purse * pool / n)
		k += n
	return rows


static func your_row(rows: Array) -> Dictionary:
	for r in rows:
		if r.you:
			return r
	return {}


static func _sum(a: Array) -> int:
	var t := 0
	for v in a:
		t += int(v)
	return t
