## What a golfer thinks after a hole: one short line picked from what happened.
## This is the first piece of golfer feedback; later the same facts can feed
## course ratings and golfer happiness. All wording is placeholder.
extends RefCounted

const GolferSim = preload("res://scripts/sim/golfer_sim.gd")


## Facts about a played hole that thoughts (and later ratings) can use.
static func summarize(result: Dictionary) -> Dictionary:
	var f := {"water": 0, "oob": 0, "sand": 0, "trees": 0, "tree_hits": 0, "putts": 0, "long_putt_made": false}
	for s in result.shots:
		if s.kind == "putt":
			f.putts += 1
			if s.holed and s.feet >= 20:
				f.long_putt_made = true
		if s.outcome.begins_with("Water"):
			f.water += 1
		elif s.outcome.begins_with("Out of bounds"):
			f.oob += 1
		if s.get("tree_hit", false):
			f.tree_hits += 1
		if s.lie == "Sand":
			f.sand += 1
		elif s.lie == "Trees":
			f.trees += 1
	f.diff = result.strokes - result.par
	f.holed = result.holed
	return f


static func hole_thought(result: Dictionary, rng: RandomNumberGenerator) -> String:
	var f := summarize(result)
	var options: Array = []
	if not f.holed:
		options = ["I give up on this one.", "Pick it up. Next hole, please."]
	elif result.strokes == 1:
		options = ["A hole in one! Drinks are on me!"]
	elif f.diff <= -2:
		options = ["What a hole! I'll remember that one.", "Eagle! This course suits me."]
	elif f.diff == -1:
		options = ["Birdie! Lovely hole.", "That hole rewards a good shot."]
	elif f.long_putt_made:
		options = ["Did you see that putt?", "Holed it from way out there!"]
	elif f.water > 0:
		options = ["Who put that pond there?", "That water ate my ball.", "Note to self: aim away from the water."]
	elif f.oob > 0:
		options = ["Out of bounds? The edge came up fast.", "I need a few more balls."]
	elif f.tree_hits > 0:
		options = ["That tree came out of nowhere.", "Clipped a branch. Typical."]
	elif f.trees > 0:
		options = ["Stuck in the trees again.", "Those trees are a bit tight."]
	elif f.sand > 1:
		options = ["So much sand!", "I spent more time in bunkers than on the grass."]
	elif f.putts >= 3:
		options = ["Three putts. That green is tricky.", "I can't read these greens."]
	elif f.diff == 0:
		options = ["A solid par.", "Fair hole.", "Par. I'll take it."]
	elif f.diff == 1:
		options = ["Bogey. Should have done better.", "Not bad, not great."]
	else:
		options = ["That hole was too hard for me.", "I'd rather forget that one."]
	return options[rng.randi() % options.size()]


static func scorecard_word(result: Dictionary) -> String:
	if not result.holed:
		return "Picked up"
	return GolferSim.score_name(result.strokes, result.par)


## What a batch of golfers made of one hole: the share who hit each kind of
## trouble, and their most common comments. results: Array of play() results.
static func hole_report(results: Array, rng: RandomNumberGenerator) -> Dictionary:
	var n := results.size()
	var counts := {"water": 0, "oob": 0, "sand": 0, "trees": 0, "three_putt": 0}
	var comments := {}
	for r in results:
		var f := summarize(r)
		if f.water > 0:
			counts.water += 1
		if f.oob > 0:
			counts.oob += 1
		if f.sand > 0:
			counts.sand += 1
		if f.trees > 0:
			counts.trees += 1
		if f.putts >= 3:
			counts.three_putt += 1
		var line := hole_thought(r, rng)
		comments[line] = comments.get(line, 0) + 1
	var share := {}
	for k in counts:
		share[k] = float(counts[k]) / maxf(1.0, n)
	var top: Array = comments.keys()
	top.sort_custom(func(a, b): return comments[a] > comments[b])
	return {"share": share, "top_comments": top.slice(0, 2), "comment_counts": comments}


## One readable line from hole_report's shares, listing the trouble that at
## least 10% of golfers ran into.
static func trouble_line(share: Dictionary) -> String:
	var names := {"water": "found water", "oob": "went out of bounds", "sand": "found sand",
		"trees": "hit into trees", "three_putt": "three-putted"}
	var parts: Array = []
	for k in ["water", "oob", "trees", "sand", "three_putt"]:
		if share[k] >= 0.1:
			parts.append("%d%% %s" % [roundi(share[k] * 100.0), names[k]])
	if parts.is_empty():
		return "Little trouble."
	return ", ".join(parts).capitalize().left(1) + ", ".join(parts).substr(1) + "."
