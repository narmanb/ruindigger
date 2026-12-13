# Mobile performance baseline · 8B.1

Godot 4.6.3, 0.26.0 (b27faec) to 0.26.1. The goal for a 60 Hz display is 16.67 ms per frame. Headless measurements below isolate work on a Linux host. They exclude GPU presentation, Android scheduling and phone thermal limits.

## Record a comparison on Android

1. In Settings enable **Record performance** before starting. Use the same device, refresh rate, power profile, seed, route and input. Start with zoom 1.40, sand Normal, rock stress Full, Low effects mode off and the 30 FPS cap off.
2. Keep cold loads separate. After a warm-up, repeat each route three times. Include a dry descent, a large water release, a collapse and all three Relay Works missions. Change only Low effects mode for the second set. Note unusual heat and throttling.
3. Use **Copy performance report** in Pause or Results. Completed dives of 60 or more measured intervals also write to user://perf. Label each report by device, build, seed, route and settings.
4. Compare p50, p95, p99, max, percentage over budget, load stages and slow-frame context. Check warning visibility and puzzle outcomes alongside timing. For a deliberately capped 30 FPS run use a 33.33 ms budget.

The recorder uses monotonic time between process callbacks and discards the interval across a pause. It records up to 200,000 intervals and uses nearest-rank percentiles. Older builds used engine delta and a different percentile convention. The new values measure callback pacing, which can differ from the frames a display presents. Memory is Godot static usage sampled at entry, timeline intervals and report time. Transient allocation peaks, native process RSS and GPU memory require separate profiling. Collision time measures dirty chunk batches. Per-tick cost uses observed physics ticks.

## Reproduce the host tests

Use separate worktrees and empty user data directories. Add the same tests/performance_report.gd and .tscn to the old checkout. Run from each project root.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 180 godot --headless --fixed-fps 60 res://tests/performance_report.tscn -- kernels
timeout 450 godot --headless --fixed-fps 60 res://tests/performance_report.tscn
timeout 220 godot --headless res://tests/encounter_bench.tscn
timeout 180 godot --headless res://tests/test_runner.tscn -- suite=fun only=perf
```

Seed 572950. The fixed step controls game time. PROFILE rows contain actual elapsed microseconds. Each view has 30 warm-up steps and 240 recorded samples. Both fluid display buffers are hashed after every timed step. Setup uses two warm-ups and 12 measurements, checking all mask bytes and subsequent cell edits. Live scenes use 30 warm-up frames, then 240 intervals of drilling, deep idle or a witness solution. Compare matching scene counters, display digests and PROFILE_OK across versions. AI tests use 48 actors over 600 measured frames per scenario.

## Host observations

Each cell shows the median across runs for that percentile, except worst which is the largest individual sample. Values in ms, old → new. Four runs per version for isolated operations and two per version for full scenes, in old/new/new/old order for scenes.

| Workload | Median | p95 | p99 | Worst |
|---|---:|---:|---:|---:|
| Still water and lava display update | 0.408 → 0.118 | 1.201 → 0.388 | 2.167 → 0.901 | 4.20 → 1.67 |
| Moving view display update | 0.484 → 0.197 | 1.221 → 0.469 | 2.339 → 1.146 | 4.64 → 6.05 |
| Water renderer setup | 41.30 → 3.61 | 56.47 → 5.62 | 56.47 → 5.62 | 138.99 → 9.34 |
| Mine | 3.56 → 2.91 | 13.53 → 13.09 | 19.40 → 15.50 | 31.29 → 16.44 |
| Deep | 5.23 → 4.13 | 7.54 → 7.15 | 9.26 → 9.77 | 12.51 → 51.11 |
| Split | 4.22 → 3.10 | 8.26 → 6.63 | 11.19 → 8.53 | 34.43 → 22.16 |
| Weigh | 2.78 → 1.95 | 20.79 → 16.44 | 34.69 → 21.80 | 55.98 → 50.12 |
| Cast | 5.89 → 4.22 | 11.41 → 8.79 | 36.38 → 28.76 | 65.69 → 59.90 |

The renderer builds the solid mask from packed bytes, sets constant colors once and skips equal display levels. Both 240-step display hashes matched across all runs. All puzzle witnesses matched their held amounts and completion ticks. AI decisions and scene edit, enemy, redraw and rebuild counts matched. No simulation rule, quality default, save schema or generation change was made.

The isolated median reductions are repeatable. Host load varied substantially, including in unchanged systems. For example, the old mine took 2.13–3.51 s to become playable, versus 2.04–2.15 s here. New mine generation took 1.54–1.65 s and construction 0.48–0.49 s. Mine static usage ended near 86 MiB on both builds. Avoid attributing whole-scene changes to the renderer. Investigate the deep outlier, which did not repeat, and the higher worst moving-view sample.

For 8B.2, profile active water and dirty terrain. Split used 166–190 ms in water across 240 intervals. Weigh used 62–77 ms for 18 collision rebuilds versus 3–4 ms in sand over the same window. Whole-dive reports include the warm-up and transition, so their totals differ. Cast still has a long frame-time tail. Trace the worst frames before changing scheduling or simulation. Preserve the proof ticks, fluid accounting, movement, warning cues and bounded AI searches.
