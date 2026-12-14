## Goals: a short list of things to aim for, in order, each with a cash reward.
## They teach the game to new players and give the sandbox some direction until
## a real career mode is designed. Pure logic. Rewards are GUESSES.
extends RefCounted

const HoleTraits = preload("res://scripts/sim/hole_traits.gd")

## Each goal: id, text, reward (dollars). Checked by check() below.
const GOALS := [
	{"id": "first_hole", "text": "Finish a hole: a tee and a cup on a green", "reward": 500},
	{"id": "open_day", "text": "Get through a day open to the public", "reward": 500},
	{"id": "profit_day", "text": "Make a profit on a day", "reward": 1000},
	{"id": "two_stars", "text": "Reach 2 stars", "reward": 1500},
	{"id": "six_holes", "text": "Have 6 playable holes", "reward": 2000},
	{"id": "first_member", "text": "Get your first club member", "reward": 2000},
	{"id": "island_green", "text": "Build an island green", "reward": 2000},
	{"id": "nine_holes", "text": "Have 9 playable holes, with restrooms and somewhere to eat", "reward": 4000},
	{"id": "three_stars", "text": "Reach 3 stars", "reward": 4000},
	{"id": "rich", "text": "Have $75,000 in the bank", "reward": 5000},
	{"id": "four_stars", "text": "Reach 4 stars", "reward": 8000},
	{"id": "eighteen", "text": "Have 18 playable holes", "reward": 10000},
]


## Whether goal id is met right now. last_report is the latest day's report ({} if none).
static func check(id: String, club, course, last_report: Dictionary) -> bool:
	var playable: Array = club.playable_holes(course)
	match id:
		"first_hole":
			return playable.size() >= 1
		"open_day":
			return not last_report.is_empty() and not last_report.closed
		"profit_day":
			return not last_report.is_empty() and not last_report.closed and last_report.profit > 0
		"two_stars":
			return club.reputation >= 2.0
		"six_holes":
			return playable.size() >= 6
		"first_member":
			return club.members.size() >= 1
		"island_green":
			for i in playable:
				if HoleTraits.traits_of(course, i).has("island_green"):
					return true
			return false
		"nine_holes":
			var counts: Dictionary = course.building_counts()
			return playable.size() >= 9 and counts.get("restroom_hut", 0) > 0 \
				and (counts.get("snack_stand", 0) > 0 or counts.get("clubhouse", 0) > 0)
		"three_stars":
			return club.reputation >= 3.0
		"rich":
			return club.money >= 75000
		"four_stars":
			return club.reputation >= 4.0
		"eighteen":
			return playable.size() >= 18
	return false


## Marks every newly met goal as done, pays its reward, and returns the goals
## just completed (dicts from GOALS).
static func update(club, course, last_report: Dictionary) -> Array:
	var done: Array = []
	for g in GOALS:
		if club.goals_done.has(g.id):
			continue
		if check(g.id, club, course, last_report):
			club.goals_done.append(g.id)
			club.money += g.reward
			done.append(g)
	return done


## Goals about the course itself (what is built), as opposed to how the club does.
const COURSE_GOALS := ["first_hole", "six_holes", "island_green", "nine_holes", "eighteen"]


## Marks goals already met as done, with no reward, so they can't be cashed in:
## course goals after loading a sample or building in Sandbox; every goal
## (course_only = false) after loading a save from before goals existed.
static func mark_met_without_reward(club, course, course_only: bool = true) -> void:
	for g in GOALS:
		if club.goals_done.has(g.id):
			continue
		if course_only and not COURSE_GOALS.has(g.id):
			continue
		var met := check(g.id, club, course, {})
		if g.id == "open_day" and not course_only:
			met = club.day > 1
		if met:
			club.goals_done.append(g.id)


## The next few goals not done yet.
static func next_goals(club, n: int = 3) -> Array:
	var out: Array = []
	for g in GOALS:
		if not club.goals_done.has(g.id):
			out.append(g)
			if out.size() >= n:
				break
	return out
