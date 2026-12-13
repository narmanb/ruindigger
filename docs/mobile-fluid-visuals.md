# Water and lava on mobile · 8B.3

Version 0.26.3 (Android build 44) is based on 8B.2 build 43, commit
`9a05db8bf7a2457a2c36669ea945207bf1248d14`. All gameplay code, including
both fluid solvers, terrain state, physics rates, puzzle proofs, damage and
save formats, is unchanged.

## Reproducing the water fault

The four owner screenshots at Dustworks 117 m and 126 m show beads over
sand, tall points at spill edges and an apparently reversing fall. The
original in-flight state was unavailable. The shelf fixture recreates the
conditions using a real sloping pile, uneven levels, an opening gate, a
ledge and a receiving pool. Its camera is fixed at 1.4×. Seed 299084
controls the live pour. This is a small test chamber, separate from the
procedurally generated mine for the same seed.

WaterSim treats a half-full sand cell as support. The renderer used to
draw an airborne ellipse there, extending nearly a tile even for a tiny
amount of water. A pressure release that hits sand can also relocate to
the cell above before depositing. Drawing that relocation and an eased
remnant at its previous height amplified the effect.

WaterRenderer now draws resting water on sand, follows the pile down to
a wet neighbour, softens one-column pressure peaks between wet shoulders,
and suppresses upward relocation with zero horizontal momentum. The
simulator still deposits that volume. A spill starts at its feeder's
displayed level. A ribbon joins nearby releases from the same cell and
direction, with a path check for obstructions. A wet landing can anchor
the visible end through the gap between batches. The anchor expires with
the stream, obstruction, dry receiver or loss of visibility. Isolated
real drops and splashes can still separate.

## Lava and rendering cost

LavaRenderer eases the leading edge of a fall between slow solver ticks,
follows the feeding ledge and connects the column to the pool. The
composite shader moves bright seams under dark crust, carries currents
down the fall and draws intermittent bubbles inside the molten silhouette.
Hot cells get a minimum visible level at the burn threshold. Quenched
rock leaves the molten pass immediately. The steam layer is independent.

FluidField collects occupied bounds while easing display levels. It disables
dry offscreen passes, crops both water layers and the lava body, and issues
one native nine-patch per level run. A single texture holds both ribbon and
cap primitives. Green stores the pool contribution, allowing waves to
stay off airborne water. Low effects keeps the liquid silhouette, moving
lava, incandescent edge, light and steam. It skips secondary lava noise,
bubbles, pool waves and water shimmer and uses fewer depth samples.

## Matched motion

Godot 4.6.3, Compatibility renderer, Linux Xvfb, Mesa llvmpipe, 640×360,
fixed 30 Hz display steps and 60 Hz physics. Each four-second recording
contains 120 frames and 239 physics ticks including startup. Two chambers,
two quality settings and two builds give 960 frames. The side-by-side
movie plays full water, full lava, reduced water and reduced lava in order.

| Image check | Build 43 | Build 44 |
|---|---:|---:|
| Frames with a blank column over sand | 120 / 120 | 0 / 120 |
| Frames with a narrow peak at least 8 px high | 22 / 120 | 0 / 120 |
| Established waterfall missing any sampled row | 35 / 96 | 0 / 96 |
| Established lava fall missing any sampled row | 75 / 75 | 0 / 75 |
| Established lava lip missing any sampled column | 17 / 75 | 0 / 75 |

Results were identical for these checks at both effects settings.
These are colour and continuity checks within fixed screen regions.
They measure this replay only. The water test looks for a blue surface
above the pile and a peak above both shoulders eight pixels away. It
checks the middle of the fall from frame 24. The lava test checks the
mouth and 100 rows of the shaft from frame 45. A missing row in build
43 can reflect a dark or thin render as well as an actual visible gap.
The archive includes exact thresholds, CSVs, lossless captures and a
replay check.

All runs matched the build 43 per-tick state digest for each scene.
The hash covers materials, volume arrays, droplet positions, velocities,
volumes and emitters, water motion cells, water losses and rock formation.
The shelf retained 2,400 units with 76 simultaneous drops at peak. None
of 2,592 observations of droplets below the shelf had upward velocity.
The forge retained 5,272 units and reached row 10 in both builds.
All 192 Relay Works layouts and 256 solution traces matched after removing
generation timing. Every trace conserved its inputs.

## Desktop frame intervals

Two separate launches per build, scene and setting in A/B/B/A order.
Each launch excludes ten startup frames and contributes 110 wall intervals
between post-draw callbacks. Results pool 220 samples per row, nearest-rank
percentiles in ms. The fixed step controls game time. Wall intervals include
the harness, solver, hashing and software rendering. No frame readback,
PNG writing or movie encoding ran in timing launches.

| Scene | Effects | Build | p50 | p95 | p99 | Worst | Over 16.67 ms | Median draws |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Water | Full | 43 | 22.30 | 37.98 | 59.89 | 94.02 | 220 | 14 |
| Water | Full | 44 | 17.56 | 22.80 | 27.58 | 31.62 | 147 | 13 |
| Water | Low | 43 | 26.55 | 35.15 | 43.76 | 45.88 | 220 | 14 |
| Water | Low | 44 | 13.61 | 21.96 | 26.59 | 35.32 | 41 | 13 |
| Lava | Full | 43 | 20.28 | 30.17 | 33.98 | 35.34 | 220 | 19 |
| Lava | Full | 44 | 13.28 | 18.32 | 21.10 | 27.40 | 30 | 9 |
| Lava | Low | 43 | 25.56 | 59.31 | 68.78 | 86.14 | 220 | 19 |
| Lava | Low | 44 | 11.89 | 16.88 | 19.01 | 29.26 | 15 | 9 |
| Dry | Full | 43 | 18.18 | 25.69 | 28.03 | 31.25 | 180 | 5 |
| Dry | Full | 44 | 4.94 | 10.96 | 12.91 | 14.29 | 0 | 2 |
| Dry | Low | 43 | 21.94 | 29.21 | 37.43 | 91.15 | 197 | 5 |
| Dry | Low | 44 | 5.44 | 9.26 | 14.30 | 15.61 | 0 | 2 |

Host scheduling affects the tails. The two baseline modes use the same
fluid shader and their timing spread illustrates the noise. Occupied
bounds add CPU work to the display scan. Widely separated pools still
span a large rectangle and water still composites twice. The dry control
benefits most from skipping empty passes. Neither wet scene consistently
meets the 60 Hz budget here. Headless performance_report and simulation_bench
runs check hashes and counters only. They ran alongside other validation.

No Android device was connected through ADB. For a comparable device run,
start with 60 Hz, zoom 1.40, Normal sand, Full rock stress, 30 FPS cap off
and Record performance on. Replay the same route twice with only Low
effects changed. Try Low effects first if water causes stutter. Retain
the physics settings. Measure p95, p99, worst spikes, sustained heat and
memory on the Retroid Pocket 5 and Galaxy S25 Plus before claiming a
device gain or choosing a default.
