# World Generation V4

## Replaying a dive

New main dives use generator 4. A complete reproduction needs generator version, seed,
contract, modifiers and Godot version. The results screen includes the version.
The earlier generator identified itself as 2 in code, even after the 0.5 changes
described in the historical generation-v3 document. Use version 2 for those seeds.
`MineGenerator.new().generate(seed_value, contract, 2)` and
`Game.contract.generation_version = 2` before `Game.start_run()` select that path.
There is no new in-game seed entry screen. Unknown generator numbers fail closed.

StageJob snapshots the generator version along with the seed and contract. The
same job rejection rules apply to a version change while loading. Generation
uses local objects on the worker. Only the grid and value data pass to the
scene. TerrainGrid remains authoritative. The formation fields and temporary
traversal arrays are released after generation.

Progress schema 2 stores progression, mission history and settings-related
unlocks. It contains no active terrain to convert. Deep stages and fixed missions
still use their own generators. The deep seed still derives from the run seed.

## Choosing a route

The map remains 128 by 236. Region IDs are independent of the order in which
rooms are visited. The Dustworks, Spore Veins and Forgotten Engine keep their
original envelopes. The tutorial shaft, relay, two shelf gates, four lift stations,
relic door and optional descent to the First Civilization keep their roles.

| Layout | Choice | Two-way route edges |
| --- | --- | ---: |
| Split galleries | Follow the common Spore route and choose a gate at the fork. | 9 |
| Fault descent | A direct route from the relay reaches one gate along the outer wall. Drop through each landing with Down + Jump and jump back up. The common fork is still open. | 11 |
| Twin crossings | Change wings at either of two depths or take the full loop between crossings. | 15 |

The four-column divider moves by up to six cells. Each wing is 54–66 cells
wide and 56 high. Gates can move up to nine cells inward, with room for the
14-cell station floor. The shelf remains bedrock except for the two ladder
shafts. The crossing family reserves two three-row cuts, 20–28 cells long,
with at least 15 rows of wall between them. The fault is two cells wide and
58 high. Landings are spaced one three-cell jump apart. Each station has a
short ladder at its inside edge so a cavern under the floor cannot strand
someone below the station. Ladders at the ends of the two crossings extend
through the gallery to its roof, up to three extra cells. This gives a foothold
when a wide opening would otherwise require drilling overhead in mid-jump.
The top of the fault has a short ladder to relay height for the same reason.
Where a cracked vertical seam ends flush with a cavern roof above at least
three dry route cells, the final scaffold pass hangs three rungs below it.
The player still drills the full plug. This rule is applied before validation
on every map, without looking up seeds or reacting to a failed check.

`WorldPlan` builds the route graph, regions, gate positions, voids and special
passages before terrain fill. `GenSpace` reserves these sites first. Chambers
keep their archetype bounds in LayoutPlanner with three cells of clearance.
A* uses a two-wide, three-high clearance window. The in-wing chamber chains
include the crossing mouths. The shaft and shared approach are carved after
rooms. Late tunnels check `tunnel_ok` and preserve route supports and water
walls. The survey map reads the generated bounds and traces explored parts
of a crossing. Discovery, biome effects and finds use the per-cell stratum,
including the undulating transitions.

## Reading the rock

A private seed stream drives two noise fields, fold phase, fault dip and offset.
The uplifted bedding, fracture distance and local rock variations determine
hardness, erosion, mineralization and aquifer propensity. These are spatial
scores evaluated once. Rock types still reflect biome-specific thresholds,
sediment beds, level watercourses and crystalline ribs. Cave carving blends
erosion with the original directional noise and removes small pockets.
Three-cell row sums preserve the original nine-cell smoothing vote.

Loose ceilings favor weak strata. Veins, geodes and hidden rooms sample
mineral-rich sites. Fossils follow a folded bed and long fault veins follow
the local fault trend. The contract still sets ore budgets, special landmark
odds and encounter counts. Surface hints and chamber-wall seams point toward
deeper rewards.

A spring site in the Spore Veins is chosen using aquifer scores before the
chambers claim space. Its cracked dam releases a 20-cell body into a lower
channel with at least 25 cells of empty capacity below the outlet. The
mineral grade at the dam determines whether the seam yields cobalt or rare
aetherite. A cobalt tile marks the channel mouth. The channel is a catch basin
for a breach in an intact structure. Further digging can redirect water.
Optional groundwater pockets use the same aquifer field. A flood fill at
the waterline rejects any extra open cells under a candidate chamber basin,
lowering the fill level until contained. The generator checks retained volume
and the normal simulation's settled state. Runtime water physics are unchanged.

## Fairness and diagnostics

The starting drill and renewable Rubble Ladders keep the existing 150-second
descent and 200-second ascent budgets. The generator builds a forward movement
table during reverse escape analysis, reuses it for the two cost floods and
discards it before checking individual links. It rebuilds the table after any
trap sealing. Costs are model estimates, excluding enemies and player decisions.

Each navigation edge has exact feet endpoints. Directed searches check both
ways with gas and water excluded. The relic door is blocked except on the
vault edge. A wing check excludes the other wing down to the Engine, a gate
check stays at its own shaft, a fault check stays at that drop and each crossing
has to work on its own floor row. The common fork is checked without relying
on the fault. Discovery records point to accessible cells in landmark footprints
with a route from spawn and a way back. Some optional discoveries are submerged.
The global trap audit includes ladder-reachable states. Trap cells sealed during
construction, sliver prevention, chamber fixes and fallback route repairs are
reported separately.

```bash
godot --headless --import
TEST_TIMEOUT=900 ./tools/run_tests.sh
timeout 300 godot --headless res://tests/test_runner.tscn -- suite=world
timeout 3000 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/v4.csv
timeout 600 godot --headless res://tests/gen_report.tscn -- start=137000079 seeds=8 out=/tmp/held-out.csv
timeout 90 godot --headless res://tests/gen_dump.tscn -- seed=9 version=4 out=/tmp/v4.png lab
timeout 90 godot --headless res://tests/gen_dump.tscn -- seed=9 version=2 out=/tmp/v2.png lab
python3 tools/compare_worlds.py --seeds 7 9 21 41 515735 --out build/atlas.html
```

Reports use `start + 7919 * i + 104729 * contract_index`. A count of 125
means 500 distinct seed and contract pairs. The optional `offset=N` begins
at index N and wraps around to zero. It preserves the set and output order.
The atlas compares the same seed and contract under both versions.
Its field view shows mineral grade, fractures,
ore and water. Green shading on the terrain is open traversal from spawn without
drilling. Yellow outlines show the special right of way.

Branch depth measures the farthest optional room centre's Manhattan offset
from the recorded backbone. Find cost is the highest minimum time to a keepsake.
Ore enrichment divides mean mineral grade at ore by mean grade across eligible
host rock. Fault opening is the difference in open percentage between cells
with fracture score above 0.6 and the remaining eligible terrain. On V2, the
laboratory samples equivalent fields after generation as a control. The metrics
describe finite samples. Controller probes cover the new structures and do
not simulate an entire dive with hazards.

To inspect a spring before and after a breach, run these from a machine
with OpenGL and Xvfb. The shot harness positions the player in an existing
basin and hides the HUD. The second capture breaks the dam with
`Mine.damage_cell` on frame 39. The water advances at the live simulation rate.

```bash
timeout 150 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 res://tests/shot.tscn -- screen=mine seed=7 at=spring frames=44 camera_zoom=1 hide_hud=1 out=/tmp/spring.png
timeout 150 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 res://tests/shot.tscn -- screen=mine seed=7 at=spring frames=44 camera_zoom=1 hide_hud=1 breach=39 out=/tmp/breach.png
```

## 0.22.0 validation on Linux, 12 December 2026

The Godot 4.6.3 runner passed 7,265 checks across 12 suites. The 60-seed
main generation check and the separate 60-seed deep check both used zero
fallback repairs. The deep generator sealed 12 potential trap cells. The
V4 suite also ran separately, passing 89 checks including four complete
V2 fingerprints from the accepted 8A build, progress round-trip, repeated
V4 generation, real player movement and live dam breaches. Breaking the
bottom tile moved 1,275–1,276 of 1,280 units into the basin across the
two runs. The remainder stayed in the pool or outlet. All water was accounted for.

| Final sample | Standard | Held out |
| --- | ---: | ---: |
| Worlds | 500 | 32 |
| Split galleries | 158 | 8 |
| Fault descent | 175 | 11 |
| Twin crossings | 167 | 13 |
| Directed route checks | 11,704 | 776 |
| Keepsakes | 2,500 | 160 |
| Springs with aetherite | 65 | 5 |
| Trap cells sealed during construction | 39 | 0 |
| Narrow gaps sealed before validation | 338 | 19 |

All sampled worlds passed. There were zero fallback repairs, chamber fixes,
failed links, remaining audited traps, footprint overlaps, capacity errors
or leaks. Three standard maps needed trap sealing before they passed.
Every map had its spring, a descent to the deep stage and both gates reachable
without spending ladder energy. Each spring held its full volume at rest.
Six seeds that exposed return-route problems during development also passed
with fallback repairs disabled.

### Pacing, geology and outliers

The paired baseline is generator 2 at the accepted 8A commit `e3c3853`.
The two samples have the same 500 seed/contract pairs. Values below are means
except the leak count and worst climb. Water is expressed in simulation units,
64 per full cell. The descent metric excludes renewable ladders and the ascent
metric includes them.

| Metric | 8A | V4 |
| --- | ---: | ---: |
| Cells to first exposed ore or cache | 25.26 | 25.80 |
| Ore value, credits | 17,912 | 17,142 |
| Descent to door, seconds | 37.55 | 36.35 |
| Return to lift, seconds | 78.22 | 66.91 |
| Longest return, seconds | 115.26 | 102.46 |
| Solid fraction of lower route | 13.66% | 11.36% |
| Ladder cells below Dustworks including gate band | 85.33 | 120.92 |
| Water | 20,296 | 18,142 |
| Aqueducts water | 8,269 | 6,731 |
| Crystal Hollows water | 1,848 | 1,879 |
| Leaking features | 4 | 0 |

Return trips got easier. The mean climb through a fault layout was 58.54 s,
compared with 72.51 s for the split layout and 70.38 s for twin crossings.
Additional return ladders and shorter fault paths account for some of the change.
The original ladder density check still passes with the authored gate band
excluded. The longest climb was on survey seed 428626. The lowest ore value
was 11,254 credits on quiet seed 964545 and the highest was 24,294 on rich
seed 652140. Both are within the original 10,000–28,000 band. The most distant
first reward was 55 cells away against a limit of 90.

The stricter containment rule and added route reservations leave less room
for water. The Aqueducts were wetter than the Hollows on 476 of 500 maps,
and the Hollows had a higher hard-rock fraction on 496. One rich seed,
1079766, had no water inside the Aqueducts rectangle. That wing remained
accessible with both crossings intact. The game guarantees a substantial
water encounter in Spore Veins. Individual lower-wing features depend on
available space.

On 32 paired controls the mean mineral enrichment factor rose from 0.990
to 1.272. The difference in open terrain near faults rose from 0.24 to
10.11 percentage points. Mean side-room offset changed from 51.81 to 52.09
cells and mean cost to the farthest keepsake from 40.51 to 38.74 seconds.
The control matched all shared non-timing columns in the 8A report.
These field statistics describe the generator's spatial relationships.
They cannot measure how easily a player notices a clue.

### Sequential desktop load measurements

Two imported projects ran the same headless load harness, 8A first and V4
second. Each ran twelve main mines, twelve derived deep stages and twelve
mission loads across the three fixed maps. Times are milliseconds. With
twelve samples the nearest-rank 95th percentile is also the maximum.
The harness measures instant transitions without an outgoing fade.

| Task | 8A median | V4 median | 8A p95 | V4 p95 |
| --- | ---: | ---: | ---: | ---: |
| Main generation | 1,419 | 1,135 | 3,068 | 1,474 |
| Main construction | 218 | 192 | 628 | 653 |
| Main playable | 1,660 | 1,331 | 3,482 | 2,141 |
| Deep playable | 956 | 960 | 1,415 | 1,426 |
| Mission playable | 1,816 | 1,698 | 2,039 | 1,803 |

All 24 deep and mission fingerprints matched. All twelve main worlds changed
as expected. The main generation median fell by 20.0% and the main time to
playable by 19.8%. Maximum resident memory over all 36 loads rose from
221.49 to 227.37 MiB. The process measurement includes the engine and scenes.
The temporary movement arrays and geological fields add peak working space.

The three-row smoothing calculation reduced median cave time from 204.9 to
44.6 ms. With the movement table shared between cost searches, median validation
fell from 531.3 to 352.7 ms including the new checks. Peak settling time fell
from 1,626.9 to 39.3 ms. Both 515735/survey and 572950/rich avoided the
previously leaking basins. The new geology setup took about 16 ms. Route carving
rose from 138.0 to 152.1 ms, loose ceilings from 4.8 to 14.3 ms and groundwater
pockets from 12.3 to 20.3 ms. The first scene still has a large construction
cost. Hardware-specific performance needs separate device measurements.

### Rendering and exit diagnostics

Two pairs of Linux GL Compatibility runs used Xvfb and Mesa llvmpipe.
The player stood at spawn on seed 7. Each pair used 150 rendered frames
per version with the first 30 excluded from timing. The second pair ran
in reverse order. Times are milliseconds.

| Pass and version | Median frame | p95 frame | Median physics | p95 physics |
| --- | ---: | ---: | ---: | ---: |
| First, 8A | 157.56 | 258.09 | 2.04 | 2.87 |
| First, V4 | 156.70 | 209.06 | 2.08 | 7.74 |
| Second, V4 | 156.18 | 187.04 | 1.92 | 4.09 |
| Second, 8A | 156.13 | 251.33 | 2.01 | 6.83 |

Frame medians were similar. The higher V4 p95 physics time in the first pair
did not repeat in reverse order. These short software-rendered trials cannot
establish phone performance or sustained frame rates under load.

The deep, fun and loading suites and several scene probes reported resources
in use at exit. The verbose loading suite passed again without the resource
error. A separate verbose repeat of the 36 loads matched every V4 fingerprint
and listed three WAV resources at shutdown, covering the lift chime and two
ambience tracks. That log listed no leaked worker threads or terrain grids.
The automated runner and both extended seed reports exited successfully with
no script or parse errors.
