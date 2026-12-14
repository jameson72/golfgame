## Club buildings: what each costs, its footprint, and what it does for golfers.
## Pure data plus a few helpers; the club simulation reads the effects.
## All numbers are GUESSES for tuning.
extends RefCounted

## id -> {name, size (footprint in tiles, x by y when facing 0), cost, upkeep per day,
##        happiness (added to every golfer's day), spend (dollars per golfer, income),
##        per_holes (one is enough for this many holes; 0 = one per course is enough),
##        scenery (decor only: how much it brightens holes it stands near, in "pretty
##        tiles" like trees and water; see club.scenery_of), facings (false = one sprite)}
const TYPES := {
	"clubhouse": {"name": "Clubhouse", "size": Vector2i(3, 3), "cost": 12000, "upkeep": 60,
		"happiness": 6.0, "spend": 6, "per_holes": 0},
	"pro_shop": {"name": "Pro shop", "size": Vector2i(3, 2), "cost": 6000, "upkeep": 30,
		"happiness": 3.0, "spend": 8, "per_holes": 0},
	"snack_stand": {"name": "Snack stand", "size": Vector2i(2, 2), "cost": 2500, "upkeep": 15,
		"happiness": 4.0, "spend": 4, "per_holes": 6},
	"restroom_hut": {"name": "Restrooms", "size": Vector2i(1, 1), "cost": 1500, "upkeep": 8,
		"happiness": 4.0, "spend": 0, "per_holes": 6},
	"cart_barn": {"name": "Cart barn", "size": Vector2i(3, 2), "cost": 5000, "upkeep": 25,
		"happiness": 2.0, "spend": 5, "per_holes": 0},
	# Decor: small, cheap, and they make the holes they stand by prettier.
	"bench": {"name": "Bench", "size": Vector2i(1, 1), "cost": 200, "upkeep": 1,
		"happiness": 0.0, "spend": 0, "per_holes": 0, "scenery": 3.0, "decor": true},
	"flower_bed": {"name": "Flower bed", "size": Vector2i(1, 1), "cost": 300, "upkeep": 3,
		"happiness": 0.0, "spend": 0, "per_holes": 0, "scenery": 5.0, "decor": true, "facings": false},
	"fountain": {"name": "Fountain", "size": Vector2i(1, 1), "cost": 2000, "upkeep": 10,
		"happiness": 0.0, "spend": 0, "per_holes": 0, "scenery": 10.0, "decor": true, "facings": false},
	"ball_washer": {"name": "Ball washer", "size": Vector2i(1, 1), "cost": 250, "upkeep": 1,
		"happiness": 1.0, "spend": 0, "per_holes": 3, "scenery": 0.0, "decor": true},
}
const ORDER := ["clubhouse", "pro_shop", "snack_stand", "restroom_hut", "cart_barn",
	"bench", "flower_bed", "fountain", "ball_washer"]
## Refund when a building is removed. GUESS
const REFUND_SHARE := 0.5


## Footprint size for a facing (0-3). Odd facings swap the sides.
static func size_for(type_id: String, facing: int) -> Vector2i:
	var s: Vector2i = TYPES[type_id].size
	return Vector2i(s.y, s.x) if facing % 2 == 1 else s


## Map cells covered by a building whose top-left cell is origin.
static func cells(type_id: String, origin: Vector2i, facing: int) -> Array:
	var out: Array = []
	var s := size_for(type_id, facing)
	for y in s.y:
		for x in s.x:
			out.append(origin + Vector2i(x, y))
	return out


## Map direction (unit Vector2) the front of a building faces: 0 = +x, 1 = +y, 2 = -x, 3 = -y.
static func facing_dir(facing: int) -> Vector2:
	return [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][posmod(facing, 4)]


## Happiness each golfer gets from the club's buildings, and what they spend there.
## counts: {type_id: number built}. holes: playable holes today.
static func effects(counts: Dictionary, holes: int) -> Dictionary:
	var happiness := 0.0
	var spend := 0
	var notes: Array = []
	for id in ORDER:
		var t: Dictionary = TYPES[id]
		var n: int = counts.get(id, 0)
		if n <= 0:
			continue
		var want := 1
		if t.per_holes > 0:
			want = maxi(1, ceili(float(holes) / t.per_holes))
		# Full effect when there are enough of them, partial otherwise.
		var cover := minf(1.0, float(n) / want)
		happiness += t.happiness * cover
		spend += roundi(t.spend * cover)
	# Long courses without restrooms annoy people. GUESS
	if counts.get("restroom_hut", 0) == 0 and holes >= 6:
		happiness -= 4.0
		notes.append("No restrooms anywhere!")
	if counts.get("snack_stand", 0) == 0 and counts.get("clubhouse", 0) == 0 and holes >= 9:
		happiness -= 3.0
		notes.append("I'm starving. Nowhere to eat.")
	return {"happiness": happiness, "spend": spend, "notes": notes}
