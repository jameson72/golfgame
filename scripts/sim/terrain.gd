## Terrain types and how each one affects play.
## Values marked GUESS are first-pass tuning numbers, meant to be adjusted.
extends RefCounted

enum { ROUGH, FAIRWAY, GREEN, SAND, WATER, TREES, PATH }

const NAMES: Array = ["Rough", "Fairway", "Green", "Sand", "Water", "Trees", "Path"]

const COLORS: Array = [
	Color("4e8a38"), # rough
	Color("78c254"), # fairway
	Color("c4f292"), # green
	Color("e6d59c"), # sand
	Color("3c7fd0"), # water
	Color("3e7a30"), # trees (ground under the trees)
	Color("b4b8a8"), # cart path
]

## Multiplier on max shot distance when the ball lies on this terrain. GUESS
const LIE_DISTANCE: Array = [0.85, 1.0, 1.0, 0.65, 0.0, 0.45, 0.9]
## Multiplier on shot inaccuracy from this lie. GUESS
const LIE_SPREAD: Array = [1.4, 1.0, 1.0, 1.8, 1.0, 2.2, 1.2]
## How far the ball rolls after landing, as a fraction of carry. GUESS
const ROLL: Array = [0.03, 0.09, 0.05, 0.0, 0.0, 0.01, 0.15]
## How much the golfer dislikes landing here, in tiles of extra distance. GUESS
const AVOID: Array = [2.5, 0.0, -2.0, 5.0, 30.0, 8.0, 1.5]
const OUT_OF_BOUNDS_AVOID := 40.0
