# Structural destruction in 0.23.0

## Try it in the game

From the title screen open **Settings**, scroll to **Rock stress** and
choose **Try Rock Stress**. The gallery runs the regular player, terrain
and hazards. It starts with a temporary set of supplies. Pause and choose
**Exit Practice** to return to the title. Changes to settings persist.
The practice profile cannot save progress, spend the player's supplies or
bank rewards. Starting again rebuilds the gallery.

1. Face right and hold **DRILL** to remove the first post. Back away as the
   crack grows across the copper seam. The two remaining sections now hang
   from one side. Watch for a second wave at the ends.
2. Walk up to the next post. Release the movement control and use **BOLT**
   (B on keyboard). It aims up by default. Pin the roof before drilling the
   post. A bolt lasts 75 seconds. If the span is still weak when it expires,
   the rock gives a new warning.
3. Drill the post beneath the thick tunnel on the right. Its roof stays up.
   Climb the ladders to try cuts from the top or blast a support from a
   distance. Blasts can still take out ladders. Keep a second way back.

**Classic** keeps loose rock and basalt boulders and disables structural
fractures. **Lite** spreads the same calculations over more ticks.
**Full** is the default. The selector also works from the pause menu.
Switching to Classic cancels pending fractures. Rock already in flight
finishes falling. Old V2 replays and fixed missions stay on Classic.

## What holds a roof up

The V4 stage worker converts the existing geology fields to a single
immutable byte per cell after map validation. The grade is 128 plus the
rounded difference between 45 times hardness and 48 times fracture.
The grade array occupies 30,208 bytes in a standard mine. Maps without
these fields use the neutral grade of 128. Live HP, materials, flags,
ore and fluids remain in TerrainGrid. Generation order, RNG streams,
generation versions and the save format are unchanged.

A break, a hit leaving half health or less, or an expiring bolt queues
local work. The solver checks the exposed underside, including a roof
uncovered from above. It traces up to six neighbours in each direction.
A seated cell, a bolt, an intact two-row backing or a fixed material can
carry the load. Unknown distant ground at the search limit is treated
as supporting rock. An isolated strip has no supporting reaction.

For two supports the solver sums the bending moment of point loads at
each section using running weight and first-moment totals. A single
support carries the whole overhang. Remaining HP and the local grade
scale the material's capacity. A thin cover adds load, as can sand or
water directly above a cell. The solver samples these levels on local
checks. Moving liquid alone does not cause constant rescans. Erosion
uses the normal damage callback. All tuning lives in Balance.

| Material | Dead weight | Capacity at full HP and neutral grade |
| --- | ---: | ---: |
| Sediment | 10 | 42 |
| Cracked wall | 9 | 25 |
| Basalt | 13 | 78 |

The most overloaded section warns first. The solver rechecks that exact
cell at each stage. A new candidate gets its own warning. Three visible
crack stages, essential dust and a nearby rumble give at least 1.55 seconds
before a fall. Additional pending fractures stagger by 0.12 seconds.
Reinforcing or replacing a support can stop the fall. The fracture overlay
draws above dust and only redraws on a change.

## Bounds and protection

| Limit per physics tick or scene | Lite | Full |
| --- | ---: | ---: |
| Section searches including rechecks per tick | 3 | 8 |
| Pending warnings | 6 | 12 |
| Structural releases per tick | 1 | 2 |
| Queued section centres | 96 | 96 |
| Further generations after the initial break | 3 | 3 |

Duplicate centres coalesce. If a queue fills, extra searches are skipped.
This can leave a weak section standing until another local edit. A
saturated falling-rock pool delays release. Reducing the setting retains
the oldest warnings up to the new limit. There is no full-grid tick.
The simplified model approximates local spans. It does not solve the
stability of an entire detached mountain.

Route flags reserve walkable bodies and supports. The first 16 rows of
the main mine, ancient descent, First Civilization rooms and passages,
lava crust and keep-out cells are excluded from structural failure.
Player actions such as drilling a route or blasting a ladder retain their
usual effects. Falling structural debris cannot replace a ladder,
platform, occupied cell or liquid. It can spray sand on open ground.
With piles off it shatters, leaving a clear path.

Loose rubble and basalt retain their own rules. The basalt scheduler
checks up to 24 queued cells per tick, holds up to 192 checks and allows
eight simultaneous shaking or moving masses. A split restarts warnings
on the surviving parts. A moved ore deposit leaves the source exactly
once. It can be mined at the landing or recovered when it shatters.
Falling and mining use the same payout code.

## Reproduce the checks

Use Godot 4.6.3 with GL Compatibility. Run from the repository root.

```bash
timeout 180 godot --headless --import
timeout 360 godot --headless res://tests/test_runner.tscn -- suite=stress
TEST_TIMEOUT=900 ./tools/run_tests.sh
timeout 3000 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/m6-report.csv
timeout 200 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 \
  res://tests/shot.tscn --resolution 960x540 --fixed-fps 60 -- \
  screen=practice cut=40 frames=126 profile=1 out=/tmp/cracks.png
```

The stress suite runs the actual drill and player retreat. It measures
1,800 fixed updates of the collapse subsystem after cutting 42 supports
and sending 2,940 overlapping notifications. The printed timings are in
microseconds. The initial cuts are timed separately. The test continues
until all work drains, verifies unique debris and repeats Full to compare
cells and release ticks. It then cuts real, exposed supports on survey
seeds 7, 9 and 21 and repeats the dig-aware escape audit. These samples
exercise three distinct layouts. They cannot cover every possible sequence
of player edits.

For device measurements enable performance recording before a run.
The summary includes the stress mode, timing, queue peak, rejected
work, warning count and releases. The existing timeline columns are
unchanged. Headless subsystem timings and software GL timings cannot
predict a phone's frame rate.
