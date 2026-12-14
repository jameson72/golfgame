# Assets

All art is pixel art made with PixelLab and touched up by script. The source files live in the project's shared
design folder; `tools/build_assets.py <design folder> <repo root>` rebuilds this folder from them.

## Ground: `tiles/ground_atlas.png`
16 columns by 6 rows of 32 x 16 isometric diamonds.

| Row | Contents |
| --- | --- |
| 0 | Rough, drawn under the whole map (column 0) |
| 1 | Fairway overlay |
| 2 | Green overlay |
| 3 | Sand overlay |
| 4 | Water overlay |
| 5 | Cart path overlay |

Overlay column = corner mask, `top << 3 | right << 2 | left << 1 | bottom`: a set bit means that corner of the
diamond holds the terrain. Rough-coloured pixels are transparent, so overlays stack in row order.

The game draws overlays on a "dual grid": each overlay tile sits on a grid vertex, and its four corners are the
centres of the four map cells around that vertex. The fairway layer counts green cells as fairway too, so every
green has a fairway apron under it. See `scripts/view/course_view.gd`.

## Objects: `objects/`
Cropped to their visible pixels; the ground contact point is the bottom centre.
Trees (`tree_round_a` to `d`, `tree_pine_a`, `b`), `flagstick`, `tee_markers_red`, `ball`, `ball_shadow`.

## Golfer: `characters/golfer_a/`
- `idle_<direction>.png`: 48 x 48, 8 directions, feet at about (24, 46).
- `walk_<diagonal>_strip.png`: 4 frames of 80 x 80, feet at about (40, 64).
- `swing_<diagonal>_strip.png` (9 frames, frame 0 = address, impact about frame 4) and
  `putt_<diagonal>_strip.png` (7 frames): 68 x 68, feet at about (34, 56).

Diagonals are south-east, south-west, north-east and north-west: the four grid directions on screen.
