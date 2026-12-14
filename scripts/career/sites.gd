## The 14 career sites, easiest first. Each site is a new piece of land with its
## own terrain, a hole count to build up to, a deadline, three goals (the last is
## always its big moment) and a starting bank. Pure data. Numbers are GUESSES.
##
## Goal kinds: holes (n playable), rep (stars), money (bank), members (n),
## event (the site's big moment, see EVENT below).
## Terrain keys (site_gen.gd): hills (max steps), hill_scale (noise period in
## tiles), trees, sand (share of the map, 0-1), ponds [count, radius], river,
## coast ("" or an edge: "south", "east"), pit (a sunken quarry floor).
## Event kinds:
##   tournament: {name, day, field (AI skill 0-1), purse (prize pool), crowd (ticket income)}
##   celebrity: {name, who, blurb, day, needs (average satisfaction that day)}
##   rival: {name, start (their stars), growth (stars per day), cap, streak (days ahead needed)}
extends RefCounted

const SITES: Array = [
	{"id": "thistle_hollow", "name": "Thistle Hollow", "terrain_name": "Meadow",
		"blurb": "A sheep meadow the farmer is tired of. Three holes will do.",
		"holes": 3, "days": 28, "money": 25000, "rep": 1.0, "seed": 101,
		"terrain": {"hills": 2, "hill_scale": 22.0, "trees": 0.06, "sand": 0.0, "ponds": [1, 3.0]},
		"goals": [{"kind": "holes", "n": 3}, {"kind": "rep", "n": 1.5}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Hollow Cup", "day": 14, "field": 0.35, "purse": 3000, "crowd": 2500}},
	{"id": "copperbrook", "name": "Copperbrook Farm", "terrain_name": "Farmland and creek",
		"blurb": "Flat fields with a creek that wanders right through the middle.",
		"holes": 4, "days": 35, "money": 30000, "rep": 1.0, "seed": 202,
		"terrain": {"hills": 2, "hill_scale": 26.0, "trees": 0.08, "sand": 0.0, "ponds": [0, 0.0], "river": true},
		"goals": [{"kind": "holes", "n": 4}, {"kind": "money", "n": 40000}, {"kind": "event"}],
		"event": {"kind": "celebrity", "name": "Weatherman's day out", "who": "Dale Fenwick",
			"blurb": "the cheerful TV weatherman", "day": 18, "needs": 60.0}},
	{"id": "pinecrest", "name": "Pinecrest Glen", "terrain_name": "Pine forest",
		"blurb": "Thick pines. Clearing fairways costs money, but the holes will be lovely.",
		"holes": 5, "days": 40, "money": 35000, "rep": 1.0, "seed": 303,
		"terrain": {"hills": 4, "hill_scale": 18.0, "trees": 0.38, "sand": 0.0, "ponds": [1, 2.5]},
		"goals": [{"kind": "holes", "n": 5}, {"kind": "rep", "n": 2.0}, {"kind": "event"}],
		"event": {"kind": "rival", "name": "Fernwood Golf Club", "start": 1.6, "growth": 0.02, "cap": 2.6, "streak": 7}},
	{"id": "saltmarsh", "name": "Saltmarsh Flats", "terrain_name": "Marsh",
		"blurb": "Flat as a table and full of little pools. Watch the water.",
		"holes": 6, "days": 45, "money": 40000, "rep": 1.2, "seed": 404,
		"terrain": {"hills": 1, "hill_scale": 20.0, "trees": 0.05, "sand": 0.04, "ponds": [9, 2.2]},
		"goals": [{"kind": "holes", "n": 6}, {"kind": "members", "n": 10}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Marsh Classic", "day": 28, "field": 0.45, "purse": 6000, "crowd": 5000}},
	{"id": "redrock", "name": "Redrock Mesa", "terrain_name": "Desert",
		"blurb": "Sand, rock and sky. Grass is precious out here.",
		"holes": 7, "days": 50, "money": 45000, "rep": 1.2, "seed": 505,
		"terrain": {"hills": 6, "hill_scale": 16.0, "trees": 0.02, "sand": 0.35, "ponds": [1, 2.0]},
		"goals": [{"kind": "holes", "n": 7}, {"kind": "rep", "n": 2.5}, {"kind": "event"}],
		"event": {"kind": "celebrity", "name": "A pop star drops in", "who": "Vera Lux",
			"blurb": "the pop singer, with cameras in tow", "day": 30, "needs": 64.0}},
	{"id": "lantern_lakes", "name": "Lantern Lakes", "terrain_name": "Lakes",
		"blurb": "Three big lakes and a lot of shoreline. Carry shots everywhere.",
		"holes": 8, "days": 55, "money": 50000, "rep": 1.4, "seed": 606,
		"terrain": {"hills": 3, "hill_scale": 20.0, "trees": 0.12, "sand": 0.02, "ponds": [3, 5.5]},
		"goals": [{"kind": "holes", "n": 8}, {"kind": "money", "n": 80000}, {"kind": "event"}],
		"event": {"kind": "rival", "name": "Bluewater Links", "start": 2.2, "growth": 0.02, "cap": 3.2, "streak": 7}},
	{"id": "harrow_downs", "name": "Harrow Downs", "terrain_name": "Rolling downs",
		"blurb": "Big, open, rolling hills. Uphill holes play long.",
		"holes": 9, "days": 60, "money": 55000, "rep": 1.5, "seed": 707,
		"terrain": {"hills": 8, "hill_scale": 14.0, "trees": 0.07, "sand": 0.0, "ponds": [1, 3.0]},
		"goals": [{"kind": "holes", "n": 9}, {"kind": "rep", "n": 3.0}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Downs Open", "day": 40, "field": 0.55, "purse": 10000, "crowd": 9000}},
	{"id": "gullwing", "name": "Gullwing Point", "terrain_name": "Seaside cliffs",
		"blurb": "The sea on one side and high ground climbing away from it.",
		"holes": 10, "days": 65, "money": 60000, "rep": 1.6, "seed": 808,
		"terrain": {"hills": 10, "hill_scale": 15.0, "trees": 0.04, "sand": 0.08, "ponds": [0, 0.0], "coast": "south"},
		"goals": [{"kind": "holes", "n": 10}, {"kind": "members", "n": 25}, {"kind": "event"}],
		"event": {"kind": "celebrity", "name": "Film star on the links", "who": "Marco Tellini",
			"blurb": "the film star, between shoots", "day": 40, "needs": 68.0}},
	{"id": "old_quarry", "name": "Old Quarry", "terrain_name": "Quarry",
		"blurb": "A worked-out stone quarry: a deep floor ringed by high ground.",
		"holes": 11, "days": 70, "money": 65000, "rep": 1.8, "seed": 909,
		"terrain": {"hills": 4, "hill_scale": 12.0, "trees": 0.06, "sand": 0.12, "ponds": [1, 3.5], "pit": true},
		"goals": [{"kind": "holes", "n": 11}, {"kind": "rep", "n": 3.25}, {"kind": "event"}],
		"event": {"kind": "rival", "name": "Stonegate Country Club", "start": 2.8, "growth": 0.02, "cap": 3.7, "streak": 7}},
	{"id": "frostpeak", "name": "Frostpeak Pass", "terrain_name": "Mountains",
		"blurb": "Steep slopes, pine stands and cold streams. Level ground is rare.",
		"holes": 12, "days": 75, "money": 70000, "rep": 2.0, "seed": 1010,
		"terrain": {"hills": 12, "hill_scale": 12.0, "trees": 0.22, "sand": 0.0, "ponds": [2, 2.5], "river": true},
		"goals": [{"kind": "holes", "n": 12}, {"kind": "money", "n": 150000}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Alpine Invitational", "day": 50, "field": 0.65, "purse": 15000, "crowd": 14000}},
	{"id": "cypress_bayou", "name": "Cypress Bayou", "terrain_name": "Bayou",
		"blurb": "Slow water, cypress woods and not much dry land between them.",
		"holes": 13, "days": 80, "money": 80000, "rep": 2.2, "seed": 1111,
		"terrain": {"hills": 1, "hill_scale": 18.0, "trees": 0.25, "sand": 0.0, "ponds": [6, 3.0], "river": true},
		"goals": [{"kind": "holes", "n": 13}, {"kind": "rep", "n": 3.5}, {"kind": "event"}],
		"event": {"kind": "celebrity", "name": "The Senator's round", "who": "Senator Ruth Calloway",
			"blurb": "who decides where the big events go next", "day": 50, "needs": 70.0}},
	{"id": "sunreach", "name": "Sunreach Dunes", "terrain_name": "Coastal dunes",
		"blurb": "Dunes running down to the ocean. Wind-swept, sandy and wide.",
		"holes": 14, "days": 85, "money": 90000, "rep": 2.4, "seed": 1212,
		"terrain": {"hills": 6, "hill_scale": 10.0, "trees": 0.03, "sand": 0.3, "ponds": [0, 0.0], "coast": "east"},
		"goals": [{"kind": "holes", "n": 14}, {"kind": "members", "n": 40}, {"kind": "event"}],
		"event": {"kind": "rival", "name": "The Palms Resort", "start": 3.3, "growth": 0.02, "cap": 4.2, "streak": 7}},
	{"id": "ironwood", "name": "Ironwood Highlands", "terrain_name": "Highlands",
		"blurb": "High moor, old forest and dark lochs. A test for any golfer.",
		"holes": 16, "days": 90, "money": 100000, "rep": 2.6, "seed": 1313,
		"terrain": {"hills": 10, "hill_scale": 14.0, "trees": 0.2, "sand": 0.03, "ponds": [3, 3.5]},
		"goals": [{"kind": "holes", "n": 16}, {"kind": "rep", "n": 4.0}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Highland Masters", "day": 60, "field": 0.75, "purse": 25000, "crowd": 22000}},
	{"id": "crown_ridge", "name": "Crown Ridge", "terrain_name": "Championship land",
		"blurb": "The finest land in the country, with a bit of everything. Build a full 18 worthy of a major.",
		"holes": 18, "days": 100, "money": 120000, "rep": 3.0, "seed": 1414,
		"terrain": {"hills": 9, "hill_scale": 15.0, "trees": 0.14, "sand": 0.06, "ponds": [3, 3.0], "river": true},
		"goals": [{"kind": "holes", "n": 18}, {"kind": "rep", "n": 4.5}, {"kind": "event"}],
		"event": {"kind": "tournament", "name": "Crown Ridge Championship", "day": 70, "field": 0.85, "purse": 50000, "crowd": 40000}},
]


static func count() -> int:
	return SITES.size()


static func get_site(i: int) -> Dictionary:
	return SITES[clampi(i, 0, SITES.size() - 1)]


static func index_of(id: String) -> int:
	for i in SITES.size():
		if SITES[i].id == id:
			return i
	return -1


## Plain words for a goal at this site, e.g. "Have 5 playable holes".
static func goal_text(site: Dictionary, g: Dictionary) -> String:
	match g.kind:
		"holes":
			return "Have %d playable holes" % int(g.n)
		"rep":
			return "Reach %s stars" % _num(g.n)
		"money":
			return "Have $%s in the bank" % _thousands(int(g.n))
		"members":
			return "Have %d club members" % int(g.n)
		"event":
			return event_goal_text(site.event)
	return "?"


static func event_goal_text(ev: Dictionary) -> String:
	match ev.kind:
		"tournament":
			return "Host the %s (day %d)" % [ev.name, int(ev.day)]
		"celebrity":
			return "Impress %s on day %d" % [ev.who, int(ev.day)]
		"rival":
			return "Out-rate %s for %d days in a row" % [ev.name, int(ev.streak)]
	return "?"


static func event_kind_name(kind: String) -> String:
	return {"tournament": "Tournament", "celebrity": "Celebrity visit", "rival": "Rival club"}.get(kind, kind)


static func _num(v: float) -> String:
	var s := "%.2f" % v
	return s.trim_suffix("0").trim_suffix("0").trim_suffix(".")


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
