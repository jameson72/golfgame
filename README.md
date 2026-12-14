# Golf Course Builder Prototype (Godot 4)

A first playable prototype of an original golf course building and management sim.
2D isometric view, placeholder art drawn in code, no external assets.

## Run it
1. Install Godot 4.3 or newer (standard build, not .NET).
2. In the Godot Project Manager choose **Import**, pick this folder's `project.godot`, then press **Run** (F5).

## Controls
- Toolbar or keys 1 to 8: Rough, Fairway, Green, Sand, Water, Trees, Tee, Cup
- Left drag: paint terrain, or click to place the tee or cup
- Right drag: erase back to rough
- Middle drag or WASD / arrows: pan. Mouse wheel: zoom
- **Play hole** (or Space): one golfer plays the hole with animated shots
- **Sim 50 golfers**: plays the hole 50 times instantly and reports the scoring average
- Skill slider: beginner to expert

## How the golfer plays
- Each tile is 10 yards. Par comes from hole length (up to 250 yds par 3, up to 470 par 4, else par 5).
- Before each shot the golfer looks at a fan of possible landing spots and picks the one that leaves the
  shortest distance to the cup, plus a cost for the terrain around that spot (water and trees cost most).
- The lie changes the shot: rough, sand and trees cut distance and add spread.
- Water and out of bounds cost a penalty stroke. Water drops the ball back where it crossed in.
- On the green the golfer putts, with make chance falling off with distance.

## Design guesses to revisit
All numbers in `scripts/terrain.gd` and `scripts/golfer_sim.gd` are first-pass tuning.
Balls currently fly over trees (no blocked shots), there is no wind or slope, and there is one hole only.

## Files
- `scripts/course.gd`: tile map, isometric drawing, sample hole
- `scripts/golfer_sim.gd`: shot selection and simulation (no drawing)
- `scripts/overlay.gd`: ball, golfer and shot trails
- `scripts/main.gd`: UI, camera, input, animation
