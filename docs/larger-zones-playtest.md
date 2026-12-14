# Larger zones and Jump to Area

Ruin Digger 0.27.0 · Android build 46 · Godot 4.6.3

## Playing the build

Start a contract dive, pause, and select **Jump to Area**. Tap a destination or use focus controls and confirm. Back cancels into Pause. The chooser starts with Back focused to prevent an accidental jump.

| Destination | Landing |
| --- | --- |
| Dustworks | Original spawn beside the surface lift |
| Spore Veins | Relay station |
| Drowned Aqueducts | West lift below the shelf |
| Crystal Hollows | East lift below the shelf |
| Forgotten Engine | Shallowest safe floor on either generated approach outside the relic room |
| Ancient Descent | Beside the one-way lift. Use **Descend** and confirm to enter the First Civilization. |
| First Civilization | Once below, return to the entrance of the current deep map. The main mine is gone. |

The control is available in debug builds during contract play, including the deep stage. Practice, fixed missions and release builds exclude it. It works on the live grid. If a landing is obstructed or flooded, the chooser checks nearby deck cells. It leaves the game paused and the miner in place when it cannot find a safe floor. It never carves or restores terrain. The checks cover current support, clearance, fluids, sand, steam, gas clouds, collapse warnings, falling rock, enemies and debris props. Conditions can change when play resumes.

The jump preserves the player, cargo, equipment, ammunition, health, heat, terrain edits, seed and run clock. It clears movement and drilling transients, resets camera smoothing and updates the biome. Normal discovery, zone bonuses, depth orders and saved progress still apply. This is a playtest shortcut on the current save. Use the ordinary route when timing a dive.

## Mine geometry

The V4 generator still selects split galleries, a fault descent or twin crossings. New dives use generation version 5 to identify the larger geometry. The width stays at 128 columns, keeping familiar room widths and movement distances across each wing. Height increases from 236 to 336 rows. The nominal five-zone area increases from 19,776 to 28,960 cells (+46.4%). These rectangles include solid rock and exclude the outer wall, shelf and divider. Actual biome seams undulate and the wing widths vary with the seeded divider.

| Zone | Build 45 | Build 46 | New first row |
| --- | --- | --- | ---: |
| Dustworks | 72 × 70 | 72 × 100 | 2 |
| Spore Veins | 72 × 70 | 72 × 100 | 102 |
| Drowned Aqueducts | 60 × 56 | 60 × 80 | 210 |
| Crystal Hollows | 60 × 56 | 60 × 80 | 210 |
| Forgotten Engine | 124 × 24 | 124 × 40 | 290 |

The shelf still spans eight rows. The First Civilization keeps its separate 200 × 120 grid and adds the actual height of the previous map to recorded depth. The large maps have more chambers and optional branches. Creature caps, starting drill limits, mission sizes and save format stay the same. This build adds no settlements or factions.

## Implementation and compatibility

- `Balance` and `WorldPlan` select dimensions, crossing offsets and chamber targets per generation job. `MineGenerator`, `LayoutPlanner`, `Geology` and `GenMetrics` use the selected plan. V2 and V4 contracts keep the compact map. Include the generation version when sharing a seed. Replay tools accept `version=2`, `version=4` and `version=5`.
- The generator stops checking a boulder footprint at its first obstruction. Basalt and narrow wall scans read the bounded cell arrays directly. Existing terrain chunks, simulation controls and threaded loading remain in place. The larger grid still costs construction time and memory.
- Wing station steps use normal jump spacing. `StructureLayout` checks the entire span of a long maintenance platform at a wavy border. On seed 460302 the end had extended into the Aqueducts.
- Seed 80190 exposed a cracked seam with a staggered ceiling. Seed 1099168 exposed a seam protruding over open space. The generator can hang a short ladder on a dry flank or offset the final rung to the lip. Both cases have tests with repair disabled.
- `ZoneFinds` checks the second selected relic site if the first floor cannot fit a choice. This keeps at most one pair and the same number of encounters. It reads the completed terrain and uses a separate random stream.
- `pause_menu.gd`, `area_jump.gd`, `mine.gd` and `player.gd` handle the chooser, safe floor selection and relocation. Only the existing descent prompt changes stages.

## Matched generation results

The generation report covers the same 125 seed indices across four contracts in builds 45 and 46. All 500 expanded mines passed with zero invalid layouts, fallback repairs, traps, failed links, chamber fixes, overlaps, capacity errors, leaks or missing arrival floors. All 3,000 static arrival checks passed. Live tests separately exercise changes made after generation. The families were 158 split galleries, 175 fault descents and 167 twin crossings.

| Mean over 500 mines | Build 45 | Build 46 |
| --- | ---: | ---: |
| Chambers | 15.43 | 19.97 |
| Branches | 14.99 | 20.55 |
| First reward distance in cells | 25.80 | 30.36 |
| Starting drill descent cost in seconds | 36.35 | 52.06 |
| Return cost with rubble ladders in seconds | 66.91 | 96.07 |
| Ore value in credits | 17,142 | 20,757 |

DigCheck models traversal costs. Human play times include exploration and combat. Maximum modeled descent was 66.17 seconds against 150 allowed. Maximum return was 143.87 against 200. Both wing entrances remained reachable without spending ladder energy. The most distant first reward was 75 cells against 90 allowed. Ore totals ranged from 15,016 to 26,820 credits, within the original 10,000–28,000 band.

## Regression and performance results

All 21 suites passed across the main run and targeted reruns, totaling 8,387 successful assertions. These include 188 live travel checks, 131 world and replay checks, 118 structural checks, and 4,588 checks on the standard 60-seed sample. The deep sample also passed 60 seeds without repairs. The travel suite tests focus, pointer selection, cancellation, blocked and flooded landings, run state, impact-free arrival and one-way descent. The debug UI and an Engine arrival were rendered at 780 × 360 on desktop OpenGL using Mesa software rendering.

The Linux host ran builds 45 and 46 sequentially without the regression jobs competing for CPU. Each version loaded 12 main mines, 12 deep maps and 12 fixed missions. All 24 deep and fixed mission fingerprints matched between builds.

| Headless host sample | Build 45 | Build 46 |
| --- | ---: | ---: |
| Median main generation | 1,386 ms | 1,704 ms |
| Median main scene construction | 118 ms | 146 ms |
| Median main time to playable | 1,508 ms | 1,870 ms |
| Median mine frame interval, normal effects | 1.81 ms | 1.71 ms |
| 95th percentile mine interval, normal effects | 11.92 ms | 11.43 ms |
| 95th percentile mine interval, low effects | 11.66 ms | 11.61 ms |
| Godot static memory at end of normal mine sample | 86.19 MiB | 89.29 MiB |

The larger mine added about 363 ms to median time to playable and 3.10 MiB to the sampled end memory. The gameplay sample used 240 intervals on seed 572950 with a fixed 60 Hz simulation step. Redraws and collision rebuilds stayed at 24 and 2 respectively, with 47 enemies in the expanded sample and 40 previously. All eight scenarios agreed on final state between normal and low effects within each build. The small interval differences are single-run observations. They do not establish an FPS improvement or predict Android frame pacing.

## Reproducing the checks

Run from the project root with Godot 4.6.3. Use a disposable data directory. Headless timings vary by machine.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
TEST_TIMEOUT=1800 ./tools/run_tests.sh
for suite in fun stress world; do
  timeout 900 godot --headless res://tests/test_runner.tscn -- suite="$suite" seeds=60
done
timeout 3600 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/mine-report.csv
timeout 540 godot --headless res://tests/load_report.tscn
for low in 0 1; do
  timeout 700 godot --headless --fixed-fps 60 res://tests/performance_report.tscn -- low_effects="$low"
done
timeout 180 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --resolution 780x360 --fixed-fps 60 res://tests/shot.tscn -- screen=mine seed=7 frames=40 pause=1 jump=1 out=/tmp/jump.png
mkdir -p build/android
timeout 270 godot --headless --export-debug Android build/android/ruin_digger.apk
apksigner verify --verbose --print-certs build/android/ruin_digger.apk
zipalign -c -P 16 4 build/android/ruin_digger.apk
aapt dump badging build/android/ruin_digger.apk
```

The archived generation report splits this command into 25 groups of five seeds using `start=1000+i*5*7919` for groups 0 through 24. The script adds the same contract offsets as the single command. The sweep measured final terrain, navigation and landing geometry. Part of it ran before the independent run-relic choice adjustment, which reads the finished terrain and does not change these metrics. Relic selection was verified separately with the gameplay suite.

The archive retains the initial failing suite logs in `evidence/initial` and the latest result per suite in `evidence/suites`. The original full run flagged relic pairing and two tests that still referenced compact geometry. After the fixes, reruns covered the gameplay feature suite, structural stress, V2 and V4 replay, and expanded world movement. The results reflect the combined passes. Several Godot runs report live objects or resources at process shutdown, as in previous builds. The verifier rejects script errors, unexpected errors, failed assertions and missing results. Run `python3 evidence/check.py` inside the extracted archive to verify the totals, matched seeds, load fingerprints and effects comparisons.

## Android checks still needed

The debug APK targets arm64-v8a and uses the build 45 signing certificate. The export passed ZIP integrity, v2 and v3 signature checks, 16 KiB ZIP alignment and native load segment alignment. No phone or handheld was attached. On hardware, check install over build 45, a fresh contract load, touchscreen and gamepad focus, travel with a full cargo rack, and a flooded station. Check memory pressure after repeated visits, frame pacing during collapse and large floods, and normal contract pacing without the travel shortcut.
