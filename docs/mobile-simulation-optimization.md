# Simulation optimization · 8B.2

Godot 4.6.3. Compare 0.26.1 (`c62d2a9`) with 0.26.2 using the same physics step, settings, workloads and instrumentation. The target is steadier play at 60 Hz, where the entire frame has 16.67 ms. Headless CPU timings exclude display, GPU, thermal and Android scheduling costs.

## What changed

- Water sorts active cells with packed integer keys. The order is still bottom first, alternating left and right. An empty wake immediately under the last row still consumes its original turn. The new sweep keeps the same processing limit and carry order.
- Water checks a drop's origin each frame, then checks passability when its swept path enters another cell. Every substep still records momentum and checks for a landing. Most deposits fit in one cell. Only overflow needs a search. Pressure still uses the same connected wet region, neighbour order and work cap.
- Lava collects contacts before reactions. This preserves insertion order, including wakes from water, and releases references to the packed array before lava changes. World data and material edits remain in TerrainGrid.
- Sand replaces only the trailing collision chains on a chunk's body. Rectangles and one-way platforms remain attached. A material edit takes precedence and rebuilds the whole chunk. Foot checks include neighbours over chunk boundaries. Thick sand already has zero sink weight, so its height calculation stops before sampling the floor beneath it.
- Enemies skip contact queries when the current field is empty. They continue updating residual drag. A route search checks a wall once and discards its visited set before the next search. Open boundary cells still have bedrock support. The existing staggered schedule, search admissions, sensor cadence, escape priority and actor order stay intact.

No balance constants, hazard warnings, input, art, save schema, puzzle criteria or simulation caps changed. No hardware quality defaults were adjusted. Water surface and lava appearance remain scheduled for 8B.3.

## Reproduction

Use clean checkouts and copy the same tests/simulation_bench.gd, tests/simulation_bench.tscn and tests/encounter_bench.gd to the parent before importing. The original encounter benchmark still runs without the currents option. Use a fresh process and a private user directory for each run. Keep other tests idle during timing.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 360 godot --headless --fixed-fps 60 res://tests/simulation_bench.tscn
timeout 360 godot --headless res://tests/encounter_bench.tscn -- currents
timeout 360 godot --headless res://tests/encounter_bench.tscn
timeout 360 godot --headless --fixed-fps 60 res://tests/performance_report.tscn
```

The breach is a synthetic 64 × 40 reservoir seeded with 299084, separate from the owner's mine. It exercises pressure, a closing and reopening wall, falling water, sand and lava. Timings span WaterSim.update only. The 360 snapshots include active order, velocities, sources, splashes, currents, head cache, accounting and every water cell. A second workload forces six over-budget sweeps. Collision measurements span 96 dirty batches including platform edits, stacked sand, two chunk seams and a partial chunk. After each batch the harness reads shape type, geometry and transform from PhysicsServer2D. Hashing and checks are outside the measured spans.

In the currents variant each of three scenarios runs 48 enemies through 60 warm-up and 600 measured ticks. An initial still phase is followed by a brief current and its decay. The digest includes each actor's route, movement, state, windup, HP, current displacement and RNG state every tick. The original mine, deep and puzzle workloads use seed 572950, 30 warm-up frames and 240 measured wall intervals. Use the same device protocol as [8B.1](mobile-performance-baseline.md) to measure Android results.

## Repeated desktop measurements


The isolated comparison runs alternated parent then candidate, candidate then parent, parent then candidate. Three pairs cover water, terrain and AI with currents. The original actor and live scene workloads use the first two pairs. The columns give the median across runs for each percentile and the single worst observation in ms, **0.26.1 → 0.26.2**. Lower is faster. Figures are rounded after comparison.

| Operation | Median | p95 | p99 | Worst |
|---|---:|---:|---:|---:|
| Water breach update | 2.52 → 0.94 | 12.61 → 5.96 | 14.68 → 7.18 | 22.57 → 36.41 |
| Over-budget water sweep | 51.94 → 18.29 | 58.32 → 24.12 | 58.32 → 24.12 | 61.22 → 27.63 |
| Dirty collision batch | 4.47 → 2.01 | 9.56 → 4.02 | 11.78 → 5.37 | 15.07 → 8.39 |
| Patrol with current sampler | 1.19 → 0.68 | 1.98 → 1.33 | 3.51 → 1.95 | 11.84 → 5.03 |
| Drill with current sampler | 1.24 → 0.72 | 2.55 → 1.59 | 4.71 → 2.48 | 6.64 → 5.26 |
| Chase with current sampler | 1.34 → 0.81 | 1.96 → 1.67 | 3.09 → 3.11 | 15.08 → 10.65 |
| Patrol without water | 0.62 → 0.61 | 1.06 → 1.05 | 1.67 → 1.71 | 4.05 → 5.62 |
| Drill without water | 0.67 → 0.63 | 1.65 → 1.34 | 2.13 → 2.44 | 5.17 → 6.64 |
| Chase without water | 0.78 → 0.73 | 1.52 → 1.23 | 2.38 → 2.47 | 4.04 → 4.00 |
| Mine drilling | 2.63 → 2.61 | 11.97 → 11.94 | 13.58 → 14.63 | 27.49 → 23.37 |
| Deep idle | 3.82 → 3.82 | 6.25 → 5.14 | 8.67 → 7.49 | 32.01 → 15.75 |
| Twin Sluices | 3.10 → 2.82 | 6.31 → 4.84 | 10.35 → 5.57 | 40.32 → 21.54 |
| Sand Scales | 1.87 → 1.96 | 15.65 → 13.97 | 22.07 → 16.82 | 43.15 → 31.31 |
| Basalt Foundry | 4.34 → 4.19 | 8.39 → 6.62 | 31.79 → 26.38 | 55.99 → 52.80 |

The predefined breach p95 target was 9 ms. Water conserved 14,080 units throughout, with 368 simultaneous droplets at peak, 517 jets, 5,872 deposit attempts and zero loss. Both water hashes, collision geometry after all 233 chunk updates and three actor traces matched the parent. The three live puzzle solutions matched their proof ticks and amounts. Both display buffer hashes matched 8B.1.

## Interpretation and limits

- In Twin Sluices, the mean total time recorded for water and erosion over 240 intervals fell from 175.86 ms to 79.99 ms. Sand Scales needed the same 18 chunk rebuilds, with mean collision work falling from 71.43 ms to 21.23 ms. Its median frame interval rose 5.1% even as p95 and p99 improved. In Basalt Foundry, water fell from 88.28 ms to 40.10 ms and lava plus steam fell from 34.46 ms to 29.88 ms.
- The current-aware encounter improvements include many frames with no current field. With no water object, median savings were smaller and p99 increased in all three scenarios. The 3-search peak and identical path digests matter more than minor timing shifts. Neither test represents every enemy mix.
- Mine time to playable was 1.81–1.83 s versus 2.06–2.08 s before. Deep load varied from 0.78 to 1.13 s. End-of-window static usage in the mine rose from 86.00 to 86.12 MiB. These are short runs, with no claim about long-session memory or device FPS.
- The largest water outlier was sample 148 (36.41 ms, versus 3.80 and 3.30 ms at that sample in the other two new runs). The cause remains uncertain. The six saturated steps per run still exceed a 60 Hz frame budget at the median. Basalt Foundry p99 remains high and mine p99 rose. Confirm with device traces before changing any quality defaults. No extra work was deferred to meet the timing target.

## Regression checks

Run the terrain, physics, lava, water_live, structures, stress, eco, game, works, save and ui suites via tests/test_runner.tscn. In addition to the tests above, compare the following reports on matched inputs. Check the full world CSV excluding gen_ms, the final SHA-256 of each LOAD row, and every puzzle result excluding elapsed time.

```sh
timeout 3600 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/8b2.csv
RD_PROFILE=1 timeout 900 godot --headless res://tests/load_report.tscn
timeout 820 godot --headless res://tests/works_report.tscn -- seeds=64
```

For 8B.3, capture Twin Sluices seed 4317 and Basalt Foundry seed 16290 with the shot scene, pour=1, fixed 60 Hz, frame 42. Both show narrow vertical spikes. Compare against the Dustworks references and check the entire motion sequence with normal and reduced effects.
