## The kinds of golfer who visit the club, what they can afford, how patient
## they are and what they like in a hole. Pure data plus two helpers.
## Every tuning number here is a first-pass GUESS.
extends RefCounted

## Reputation levels the arrival shares are given at: 0, 1, 2, 3, 4 and 5 stars.
## Shares at a fractional star rating are blended between neighbours.
const TYPES: Array = [
	{
		"id": "weekend_duffer", "name": "Weekend duffer",
		"skill": [0.0, 0.35], # GUESS
		"budget": 110, # GUESS: most they'll pay for 18 holes, in dollars
		"patience": 0.45, # GUESS
		"share": [0.60, 0.45, 0.35, 0.28, 0.22, 0.18], # GUESS
		"taste": {"challenge": 0.0, "scenery": 0.5, "length": 0.0, "easy": 1.0}, # GUESS
	},
	{
		"id": "retired_regular", "name": "Retired regular",
		"skill": [0.3, 0.6], # GUESS
		"budget": 95, # GUESS
		"patience": 0.8, # GUESS
		"share": [0.30, 0.32, 0.30, 0.25, 0.20, 0.17], # GUESS
		"taste": {"challenge": 0.2, "scenery": 1.0, "length": 0.0, "easy": 0.5}, # GUESS
	},
	{
		"id": "business_foursome", "name": "Business foursome",
		"skill": [0.3, 0.65], # GUESS
		"budget": 220, # GUESS
		"patience": 0.5, # GUESS
		"share": [0.03, 0.10, 0.18, 0.25, 0.28, 0.28], # GUESS
		"taste": {"challenge": 0.3, "scenery": 0.8, "length": 0.3, "easy": 0.5}, # GUESS
	},
	{
		"id": "junior_prospect", "name": "Junior prospect",
		"skill": [0.45, 0.8], # GUESS
		"budget": 85, # GUESS
		"patience": 0.3, # GUESS
		"share": [0.07, 0.13, 0.17, 0.20, 0.22, 0.22], # GUESS
		"taste": {"challenge": 0.8, "scenery": 0.1, "length": 0.8, "easy": 0.3}, # GUESS
	},
	{
		"id": "touring_pro", "name": "Touring pro",
		"skill": [0.85, 1.0], # GUESS
		"budget": 300, # GUESS
		"patience": 0.6, # GUESS
		"share": [0.0, 0.0, 0.0, 0.02, 0.08, 0.15], # GUESS: pros only come to well rated clubs
		"taste": {"challenge": 1.0, "scenery": 0.2, "length": 1.0, "easy": 0.0}, # GUESS
	},
]

## Each golfer's budget is the type's budget times a random factor in this range. GUESS
const BUDGET_SPREAD := [0.75, 1.3]
## Each golfer's temperament is the type's patience plus or minus this. GUESS
const TEMPERAMENT_SPREAD := 0.15

const FIRST_NAMES: Array = [
	"Ada", "Bram", "Celia", "Dov", "Edwina", "Fenn", "Greta", "Hollis", "Ines", "Jory",
	"Kit", "Lorna", "Milo", "Nadia", "Osric", "Pippa", "Quill", "Rosalind", "Silas", "Tamsin",
	"Ulric", "Vida", "Wendell", "Xenia", "Yusuf", "Zelda", "Alder", "Bettina", "Cosmo", "Delphine",
	"Emrys", "Florence", "Gideon", "Hattie", "Ivo", "Juniper", "Kasimir", "Leontyne", "Marlow", "Noor",
	"Odette", "Percival", "Rhoda", "Sunny", "Thaddeus", "Una", "Viggo", "Winifred", "Arlo", "Beatrix",
]

const LAST_NAMES: Array = [
	"Applewhite", "Brackenbury", "Cobblestone", "Dunmore", "Eddington", "Fairweather", "Gorsefield",
	"Hazelwick", "Ingleby", "Juniperhill", "Kettleworth", "Larkspur", "Mossgrove", "Nettlebed",
	"Oakhurst", "Pennyfeather", "Quarrington", "Rookwood", "Saltmarsh", "Thistlewaite",
	"Underhay", "Vellacott", "Wimbleton", "Yarrowby", "Ashdown", "Birchall", "Crumpley",
	"Draycott", "Elderkin", "Featherstone", "Gladwin", "Hopgood", "Inchbald", "Jessup",
	"Kindersley", "Loveridge", "Merriweather", "Nightingale", "Ormerod", "Puddlecombe",
	"Rushbrook", "Sedgwick", "Tumbleson", "Whitlock", "Bramblecote", "Chiddingfold",
]


static func ids() -> Array:
	var out: Array = []
	for t in TYPES:
		out.append(t.id)
	return out


## The type table entry for an id, or an empty Dictionary if unknown.
static func get_type(type_id: String) -> Dictionary:
	for t in TYPES:
		if t.id == type_id:
			return t
	return {}


## Arrival share of each type at a (possibly fractional) star rating, summing to 1.
static func shares_at(reputation_stars: float) -> Dictionary:
	var r := clampf(reputation_stars, 0.0, 5.0)
	var lo := mini(floori(r), 4)
	var f := r - lo
	var out := {}
	var total := 0.0
	for t in TYPES:
		var s: float = lerpf(t.share[lo], t.share[lo + 1], f)
		out[t.id] = s
		total += s
	for k in out:
		out[k] = out[k] / total
	return out


static func pick_type(reputation_stars: float, rng: RandomNumberGenerator) -> String:
	var shares := shares_at(reputation_stars)
	var roll := rng.randf()
	var acc := 0.0
	var last := ""
	for t in TYPES:
		var s: float = shares[t.id]
		if s <= 0.0:
			continue
		acc += s
		last = t.id
		if roll < acc:
			return t.id
	return last


## {name, type, skill, budget (dollars for 18 holes), temperament 0..1}.
static func make_golfer(type_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var t := get_type(type_id)
	if t.is_empty():
		t = TYPES[0]
	var first: String = FIRST_NAMES[rng.randi() % FIRST_NAMES.size()]
	var last: String = LAST_NAMES[rng.randi() % LAST_NAMES.size()]
	return {
		"name": "%s %s" % [first, last],
		"type": t.id,
		"skill": rng.randf_range(t.skill[0], t.skill[1]),
		"budget": roundi(t.budget * rng.randf_range(BUDGET_SPREAD[0], BUDGET_SPREAD[1])),
		"temperament": clampf(t.patience + rng.randf_range(-TEMPERAMENT_SPREAD, TEMPERAMENT_SPREAD), 0.0, 1.0),
	}
