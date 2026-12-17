# Golf course builder (working title)

An original golf course building and management sim made with Godot 4.
You design the holes; simulated golfers play them and tell you what they think.
2D isometric pixel art (made with PixelLab), with a view you can turn a quarter at a time.

![Screenshot](screenshot.png)

New to Godot or git? Start with [docs/GETTING_STARTED.md](docs/GETTING_STARTED.md).

## Run it
1. Install Godot **4.3** or newer (the standard build, not .NET).
2. In the Godot Project Manager choose **Import**, pick this folder's `project.godot`, then press **Run** (F5).

## Menus and saving
The game opens on a title screen: **New course** (a blank map, with first-time building tips), **Play the 9-hole
sample**, **Load course**, **Settings** (music, sound and ambience volume; windowed, maximized or fullscreen,
remembered in `user://settings.cfg`) and **Controls**. In the game, **Esc** opens the menu (resume, save, load,
settings) and **F1** or the **?** button shows every control. There are three save slots
(`user://slot_1.json` to `slot_3.json`); **Ctrl+S** saves to the slot in use. An old single save
(`user://course.json`) shows up as slot 1 until slot 1 is saved over.

## Controls
| Input | Does |
| --- | --- |
| Keys 1 to 9 or the toolbar | Rough, Fairway, Green, Sand, Water, Trees, Path, Tee, Cup |
| Key 0, or pick from the building list | Build: click to place, right-click to remove (half refund), R turns it |
| Left drag | Fill a rectangle of the current ground type from where you pressed to where you let go (a preview shows its size and cost; Esc or the other button cancels). Paths paint a freehand line instead. Click to paint one brush, or place the tee or cup of the current hole |
| Shift + left drag | Paint freehand with the brush (every tile it passes, even on fast drags). For paths, Shift gives the rectangle |
| - / = or the Brush list | Brush size 1 to 6 |
| Right drag | Erase back to rough, as a rectangle (Shift for freehand) |
| Middle drag, WASD or arrows | Pan |
| Mouse wheel | Zoom |
| Q / E | Rotate the view a quarter turn |
| ] / [ or the toolbar | Raise / lower ground under the brush: click, or drag to raise an area one step per stroke (right-click does the opposite) |
| \\ or the toolbar | Level ground: drag to flatten to the height where you started |
| Ctrl+Z | Undo the last edit |
| Space | Play the current hole |
| P | Play it yourself (see below) |

Side panel: pick the hole with `<` and `>`, add one with `+`, remove the current one with `-`.
**Play hole** and **Play round** animate one golfer. **Sim 50** plays every hole 50 times instantly and fills the
Average row of the scorecard. **Save** and **Load** use one slot for the course and the club, `user://course.json`
(on Windows that is `%APPDATA%\Godot\app_userdata\Golf Course Builder Prototype\`).

## Running the club
The top bar shows your money, reputation (stars) and the day. Painting terrain costs money (see `BUILD_COST` in
`scripts/sim/club.gd`); tick **Sandbox** to build for free. Set the green fee per hole and start the clock (**x1**, **x2** or **x3** in the side panel; **Pause** or Tab stops it):
golfers of five types arrive (more with more stars and more holes), skip the course if it's too pricey for them,
play every playable hole, and pay. Days roll over on their own; **Report** shows the last day's income, upkeep, profit, a rating per hole,
what golfers said and how happy each one was. Happiness moves your reputation a little each day. Ctrl+Z refunds an edit.
You watch every golfer and staff member out on the course as it happens, and you can keep building while time
runs (changes count from the next day). The day's takings land in the bank when it ends. When you play a hole
yourself (P) the day keeps going around you at walking pace.

Buildings (`scripts/sim/buildings.gd`): clubhouse, pro shop, snack stand, restrooms and cart barn. Each costs money
and upkeep, makes golfers a bit happier, and most earn money per golfer. Restrooms and snack stands are wanted about
every 6 holes; a 6+ hole course with no restrooms, or a 9+ hole course with nowhere to eat, gets complaints.
Balls stop against buildings the way they do against trees.
Decor (bench, flower bed, fountain, ball washer) is placed with the same Build tool. It costs little and makes
the holes it stands near prettier, which golfers who like scenery enjoy.

**Goals** (top bar) lists twelve things to aim for, from finishing a first hole to an 18-hole, 4-star club, each
with a cash reward (`scripts/sim/goals.gd`). Loading a sample course or building in Sandbox doesn't earn them.

**Sample** offers a 3-hole starter course and a 9-hole showcase course (island green, dogleg, reachable par 5 and
more). The day report ends with a tip when something needs attention.

Pace of play (`scripts/sim/day_timeline.gd`): golfers tee off a few seconds apart, and a golfer who reaches a tee
before the group ahead has moved on waits beside it. Waiting costs happiness (more for impatient golfers), so a
busy, popular course gets slower and grumpier. The day report rates the pace. The same timeline drives the replay.

Staff and course condition: every hole has a condition from 0 to 100% (shown under the hole name). Each round
played wears it down, and worn holes make putting harder and golfers grumpier. Greenskeepers ($30 a day) restore
the worst holes first; you start with one. Marshals ($25 a day) keep golfers moving, so there is less waiting on
tees. Both walk the course during the day replay. Wages, wear and repair rates are GUESSES in `scripts/sim/club.gd`.

Memberships: set **Member dues** (per week) above 0 to offer them. A very happy visitor may join if the dues are
worth it for the rounds they'd play. Members pay dues every week instead of green fees, play often, and cancel if
the course gets worn or slow. A cart barn lets golfers ride, so everyone gets round a bit faster.

Hole design traits (`scripts/sim/hole_traits.gd`): the game reads each hole's shape and tags it, for example
island green, water to carry, dogleg, bunkered green, tree-lined, risk and reward, or wide open. Traits show under
the hole name. Each golfer type likes some and dislikes others (a touring pro loves an island green, a weekend
duffer dreads it), and the report names a signature hole when one stands out.

## Play it yourself
Press **P** (or **Play it yourself** in the side panel), pick one of three pros, and play the course from the
current hole on. The side panel turns into your swing panel.

| Input | Does |
| --- | --- |
| Left click or drag on the course | Aim. The caddie picks a club to reach that spot |
| W / S | Longer / shorter club (the putter is the shortest) |
| C | Back to the caddie's suggested aim |
| Space, then Space again | Swing: the first tap starts the power bar, the second sets the power. Stop at the white mark for the distance you aimed at. Past full is an overswing (longer, wilder); the bar sweeps back down to empty and up again until you tap |
| Space a third time | Timing: tap as the needle crosses the green band. Early pulls left, late pushes right, the red ends are mishits. The needle swings back and forth until you tap |
| Esc | Stop playing |
| Arrows, middle drag, wheel, Q / E | Camera as usual |

The dotted arc shows where a pure strike comes down (allowing for the climb), the ring how wide misses go,
coloured by what's there, and the dashed line the roll. On the green the putter's dotted line shows how the
putt starts to break. Your full shots use the same flight and roll code as the simulated golfers
(`golfer_sim.gd resolve_flight`); putts roll for real over the slope (`scripts/sim/player_golf.gd`).
Scores go on the scorecard's Score row, and a card at the end shows the round against par. On the green
the caddie lines you up for the break (press C to get the caddie's line back after aiming your own). The power
mark for a putt is set to roll a little past the cup, and the putter's bar moves slower than the other clubs'.

## Sound
Placeholder sounds and music from `assets/audio/` (see its README), played by `scripts/audio.gd`: swings, putts,
splashes, bunkers, the cup, crowd reactions, building and the day's takings, with birdsong and a calm music loop.
**M** turns the music on and off.

## How the golfer plays
- Each tile is 10 yards. Par comes from straight-line hole length (up to 250 yds par 3, up to 470 par 4, else par 5).
- Before each shot the golfer looks at a fan of possible landing spots and picks the one that leaves the
  shortest distance to the cup, plus a cost for the terrain around that spot (water and trees cost most).
- The lie changes the shot: rough, sand, trees and paths cut distance and add spread.
- Water and out of bounds cost a penalty stroke. Water drops the ball back where it crossed in.
- On the green the golfer putts, with the make chance falling off with distance.
- After each hole the golfer shares one thought (`scripts/sim/thoughts.gd`), the first step towards golfer feedback.

## Code layout
| Folder | What lives there |
| --- | --- |
| `scripts/sim/` | Rules and data, no drawing: terrain table, course grid and holes, golfer simulation, thoughts, golfer types, buildings, the day timeline (who walks where, who waits), the club (money, fees, upkeep, reputation, a simulated day) |
| `scripts/view/` | Drawing: the course (tiles, trees, flags, rotation) and the overlay (golfer, ball, trails, thought bubble) |
| `scripts/ui/` | The scorecard and the end-of-day report |
| `scripts/play/` | Playing the course yourself: swing meter, aiming preview, hole flow |
| `scripts/main.gd` | The main scene: toolbar, side panel, input, camera, animation |
| `assets/` | Pixel art used by the game, built from the design folder by `tools/build_assets.py` (see `assets/README.md`) |
| `tests/` | Headless tests (see `tests/README.md`) |

## Design guesses to revisit
All numbers in `scripts/sim/terrain.gd` and `scripts/sim/golfer_sim.gd` are first-pass tuning, and golfers
currently score better than real golfers would (run the tests to see averages per skill).
Balls fly over trees and there is no wind.

## Hills
Every grid corner has a height from 0 to 12 steps (1 step = 3 yards up, 8 px on screen). Neighbouring corners
differ by at most one step, so raising a spot builds a smooth slope around it. Moving earth costs money per step.
Uphill shots play longer and downhill shorter (the status bar shows "plays N"), balls roll downhill, putts
break on sloping greens, walking uphill is slower, water stays flat and buildings need level ground.
Hole traits now include elevated tee, uphill hole and sloping green.
