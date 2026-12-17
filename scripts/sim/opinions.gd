## What one golfer makes of the course, in words: a verdict on each hole with
## the reasons behind it, a running mood through the round, and short live
## reactions to each shot. The club works these out alongside the day's
## numbers (club.simulate_day) so the golfer panel can show them as the day
## plays. Wording and thresholds are placeholder GUESSES.
extends RefCounted

const HoleTraits = preload("res://scripts/sim/hole_traits.gd")

## A hole worth at least this many points is "loved"; at most -LIKE_PTS "disliked". GUESS
const LOVE_PTS := 5.0
const LIKE_PTS := 1.5
## Taste weights that count as caring about something. GUESS
const CARES := 0.4


## Verdict and reasons for one played hole.
## h: {strokes, par, facts}; info: the club's hole_info entry; taste: golfer type
## taste; points: the hole's satisfaction points; wait: seconds waited on the tee.
static func hole_view(h: Dictionary, info: Dictionary, taste: Dictionary, points: float,
		wait: float, expect_over: float) -> Dictionary:
	var likes: Array = []
	var gripes: Array = []
	var f: Dictionary = h.facts
	var diff: int = h.strokes - h.par
	if not f.holed:
		gripes.append("had to pick up")
	elif h.strokes == 1:
		likes.append("a hole in one")
	elif diff <= -1:
		likes.append("made %s" % ("an eagle" if diff <= -2 else "a birdie"))
	elif diff < expect_over - 1.0:
		likes.append("played it well")
	elif diff > expect_over + 1.0:
		gripes.append("scored badly")
	if f.water > 0:
		gripes.append("lost a ball in the water")
	if f.oob > 0:
		gripes.append("went out of bounds")
	if f.putts >= 3:
		gripes.append("three-putted")
	if f.get("long_putt_made", false):
		likes.append("holed a long putt")
	if taste.get("scenery", 0.0) >= CARES and info.get("scenery", 0.0) >= 0.4:
		likes.append("the scenery")
	var challenge: float = info.get("challenge", 0.0)
	if taste.get("challenge", 0.0) >= CARES and challenge >= 0.55:
		likes.append("a real test")
	elif taste.get("challenge", 0.0) >= CARES and challenge <= 0.15:
		gripes.append("too easy")
	elif taste.get("easy", 0.0) >= 0.8 and challenge >= 0.6:
		gripes.append("too hard for me")
	var length: float = info.get("length", 0.0)
	if taste.get("length", 0.0) >= CARES and length >= 0.7:
		likes.append("a long hole")
	elif taste.get("length", 0.0) >= CARES and length <= 0.1:
		gripes.append("too short")
	for id in info.get("traits", []):
		var appeal: Dictionary = HoleTraits.TRAITS[id].appeal
		var s := 0.0
		for k in appeal:
			s += float(taste.get(k, 0.0)) * float(appeal[k])
		var nm: String = HoleTraits.TRAITS[id].name.to_lower()
		if s >= 0.5:
			likes.append("the %s" % nm)
		elif s <= -0.4:
			gripes.append("the %s" % nm)
	var cond: float = info.get("condition", 100.0)
	if cond < 50.0:
		gripes.append("worn-out green")
	elif cond < 75.0:
		gripes.append("bumpy green")
	elif cond >= 90.0 and likes.size() < 2:
		likes.append("smooth green")
	if wait >= 12.0:
		gripes.append("long wait on the tee")
	elif wait >= 6.0:
		gripes.append("a wait on the tee")
	return {"verdict": verdict(points), "likes": likes, "gripes": gripes, "points": points}


static func verdict(points: float) -> String:
	if points >= LOVE_PTS:
		return "Loved it"
	if points >= LIKE_PTS:
		return "Liked it"
	if points > -LIKE_PTS:
		return "It was fine"
	if points > -LOVE_PTS:
		return "Didn't like it"
	return "Hated it"


## One word for a 0-100 mood.
static func mood_word(m: float) -> String:
	if m >= 80.0:
		return "Delighted"
	if m >= 65.0:
		return "Happy"
	if m >= 50.0:
		return "Content"
	if m >= 35.0:
		return "Grumpy"
	return "Fed up"


static func mood_color(m: float) -> Color:
	if m >= 65.0:
		return Color("5fd068")
	if m >= 50.0:
		return Color("d8d060")
	if m >= 35.0:
		return Color("e89a48")
	return Color("e05050")


## A short reaction to one shot, said as the ball comes to rest, or {} when the
## shot isn't worth a word. n: which shot of the hole (1 = tee shot).
## Returns {text, good} where good is 1 (pleased), -1 (annoyed) or 0.
static func shot_reaction(shot: Dictionary, n: int, par: int, strokes_after: int) -> Dictionary:
	var outcome: String = shot.get("outcome", "")
	if shot.get("holed", false):
		var diff := strokes_after - par
		if strokes_after == 1:
			return {"text": "ACE!!", "good": 1}
		if diff <= -2:
			return {"text": "Eagle!", "good": 1}
		if diff == -1:
			return {"text": "Birdie!", "good": 1}
		if shot.kind == "putt" and int(shot.get("feet", 0)) >= 20:
			return {"text": "Get in!", "good": 1}
		if shot.kind != "putt":
			return {"text": "In from there!", "good": 1}
		if diff >= 2:
			return {"text": "Finally.", "good": -1}
		return {}
	if outcome.begins_with("Water"):
		return {"text": "Splash! Argh!", "good": -1}
	if outcome.begins_with("Out of bounds"):
		return {"text": "Out of bounds!", "good": -1}
	if outcome.begins_with("Hit a tree"):
		return {"text": "Ouch! A tree!", "good": -1}
	if shot.kind == "putt":
		if n >= 3 and strokes_after - par >= 0:
			return {"text": "Missed again...", "good": -1}
		return {}
	var rest := outcome
	if rest == "Sand":
		return {"text": "Sand. Great.", "good": -1}
	if rest == "Trees":
		return {"text": "In the trees!", "good": -1}
	if rest == "Green" and n <= maxi(1, par - 2):
		return {"text": "On in %d!" % n, "good": 1}
	if rest == "Fairway" and n == 1 and par >= 4:
		return {"text": "Nice drive!", "good": 1}
	return {}
