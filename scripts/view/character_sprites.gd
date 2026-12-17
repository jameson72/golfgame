## Loads a character's PixelLab sprites (8-direction idles and 4-diagonal
## animation strips) and picks the right frame for a facing and animation.
## Missing strips fall back to golfer_a's, so new characters work before all
## their animations exist.
extends RefCounted

const ROOT := "res://assets/characters/"
const IDLE_DIRS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Strip directions in screen quadrant order: SE, SW, NW, NE.
const DIAGONALS := ["south-east", "south-west", "north-west", "north-east"]
const ANIMS := ["walk", "swing", "putt", "celebrate", "frustrated"]
## Where the feet sit inside one frame, by frame size.
const IDLE_FEET := Vector2(24, 46) # 48x48 idles
const FEET_BY_CELL := {80: Vector2(40, 64), 68: Vector2(34, 56)}
## Characters are drawn at this size, so a golfer stands about half a tile tall
## next to the course (full size read too big next to 10-yard tiles). GUESS
const SCALE := 0.6
## Height of a standing character on screen, for placing bubbles and name tags.
const HEAD := 44.0 * SCALE
## How far a golfer stands to the side of the ball.
const BESIDE_BALL := Vector2(-5, 0)

static var _cache := {}


## {idle: [8 textures, east then clockwise], anims: {name: [4 textures SE, SW, NW, NE]}}
static func load_set(character: String) -> Dictionary:
	if _cache.has(character):
		return _cache[character]
	var idle: Array = []
	for d in IDLE_DIRS:
		idle.append(_load_or_fallback(character, "idle_%s.png" % d))
	var anims := {}
	for a in ANIMS:
		var dirs: Array = []
		for d in DIAGONALS:
			var tex := _load_or_fallback(character, "%s_%s_strip.png" % [a, d])
			# Some reactions only exist facing the viewer; reuse those for the back views.
			if tex == null and d.begins_with("north"):
				tex = _load_or_fallback(character, "%s_%s_strip.png" % [a, "south-" + d.get_slice("-", 1)])
			dirs.append(tex)
		anims[a] = dirs
	var cs := {"idle": idle, "anims": anims}
	_cache[character] = cs
	return cs


static func _load_or_fallback(character: String, file: String) -> Texture2D:
	for c in [character, "golfer_a"]:
		var path: String = ROOT + c + "/" + file
		if ResourceLoader.exists(path):
			return load(path)
	return null


static func strip_length(cs: Dictionary, anim: String) -> int:
	var tex: Texture2D = cs.anims[anim][0]
	return tex.get_width() / tex.get_height()


## {texture, rect, src} to draw the character with its feet at screen point feet.
## face: screen-space direction the character looks. toward_viewer turns
## animation strips to the south-east or south-west view.
static func frame(cs: Dictionary, feet: Vector2, face: Vector2, anim: String, index: int,
		toward_viewer: bool = false) -> Dictionary:
	if anim == "idle" or not cs.anims.has(anim) or cs.anims[anim][0] == null:
		var idx := posmod(roundi(face.angle() / (PI / 4.0)), 8)
		var tex: Texture2D = cs.idle[idx]
		return {"texture": tex, "rect": Rect2(feet - IDLE_FEET * SCALE, tex.get_size() * SCALE),
			"src": Rect2(Vector2.ZERO, tex.get_size())}
	var q := 0
	if face.x < 0.0 and face.y >= 0.0:
		q = 1
	elif face.x < 0.0:
		q = 2
	elif face.y < 0.0:
		q = 3
	if toward_viewer:
		q = 1 if face.x < 0.0 else 0
	var stex: Texture2D = cs.anims[anim][q]
	var cell := float(stex.get_height())
	var n := int(stex.get_width() / cell)
	var foot: Vector2 = FEET_BY_CELL.get(int(cell), Vector2(cell * 0.5, cell * 0.82))
	return {"texture": stex, "rect": Rect2(feet - foot * SCALE, Vector2(cell, cell) * SCALE),
		"src": Rect2(clampi(index, 0, n - 1) * cell, 0, cell, cell)}
