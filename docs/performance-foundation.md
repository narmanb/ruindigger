# Ruin Digger 8A · Performance foundation

This milestone covers loading and generation-time settling on Godot 4.6.3. The game stays on version 0.21.0 and the existing save schema. Main-map topology, fixed missions, fairness budgets, renderer, controls and simulation caps are unchanged.

## Loading and ownership

- `Game.goto` finishes the outgoing transition before starting a single `StageJob`. It owns the thread and polls once per process frame. A themed scanline animates independently of generation. Repeat buttons, descent and completion events cannot replace the pending request. Fresh runs consume stock and increment the run count only when the result is accepted.
- Only values cross into the worker. Stage, seed, a deep copy of the contract and the fixed mission definition are captured before start. The generator owns its TerrainGrid, noise resources, dig checks, private random streams and simulation objects. Balance data is constant and zone lookup is static. There are no scene listeners on this grid during generation. Mine construction, physics bodies, textures, scene signals and UI all stay on the main thread.
- A thread-start error falls back to synchronous generation. Invalid or stale results return to the title with an error dialog. Exiting joins the worker and discards its result. This may delay shutdown until generation completes. There is no second background task or forced thread termination.
- Mine scripts are preloaded to resolve their dependencies ahead of the handoff. After generation the chamber carver is released to break its reference cycle with the generator.
- The existing performance report includes generation time, main-thread scene construction, time to playable and the number of loading frames. The playable clock starts at the screen request and stops once the new scene is ready for input. It includes any outgoing fade and handoff, excluding cosmetic fade-in. This is distinct from the first frame presented on a real device.

## Compatibility

The baseline drew droplet positions and velocities from Godot's global RNG. The fixed lake maps seeded it, while the main mine and deep stage depended on unrelated prior random draws. Two unmodified runs with the same contract could therefore differ when water fell. Generation now uses a private stream seeded by the generated stage seed. The two lake settles share that stream. Its unit and range draws preserve Godot 4.6's global PCG draw order, tested against 4,096 pairs. For main and deep worlds this selects a repeatable outcome where the previous global RNG state was unspecified. Runtime fluids keep their original RNG.

Only the generation simulator caches fixed rock, sand and lava passability and omits writing transient current history that would be discarded on handoff. Droplet sweeps, settling caps, movement order, quench, accounting and pressure calculations stay intact. Runtime terrain is mutable and always uses live checks.

## Reproduction

Use the project engine version. Run these commands from the repository root with Godot 4.6.3 on PATH.

```bash
timeout 180 godot --headless --import
TEST_TIMEOUT=900 ./tools/run_tests.sh
timeout 3000 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/sweep.csv
RD_PROFILE=1 timeout 360 godot --headless res://tests/load_report.tscn > /tmp/after.log 2>&1
python3 tools/compare_loads.py /tmp/before.log /tmp/after.log
timeout 100 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 res://tests/shot.tscn -- screen=mine seed=515735 frames=12 loading=/tmp/loading.png out=/tmp/play.png
mkdir -p build/android
timeout 240 godot --headless --export-debug Android build/android/ruin_digger.apk
apksigner verify --verbose build/android/ruin_digger.apk
```

The accompanying evidence includes the baseline instrumentation patch. In a separate clean copy of commit `8216549855dc182ef460e65778952c6673b1919d`, copy in `tests/load_report.gd` and `tests/load_report.tscn`, apply `baseline.patch`, import and run the same load report into `/tmp/before.log`. The patch adds clocks and sets the global RNG seed immediately before synchronous generation to make the original input repeatable. The timing logs also include pass-level RD_PROFILE rows for the main mine.

The report cycles 12 main inputs, 12 derived deep stages and four repetitions of all three fixed maps. It uses instant screen changes without outgoing fade, hashes before the first physics step, and times from request through handoff. Each LOAD row records stage, seed, contract or mission, generation µs, construction µs, elapsed µs, process frames, settle steps, drained feature count and SHA-256. The hash covers grid dimensions, material, HP, ore, flags, strata, water, lava, sand and every other generated field including entities and mission metadata. The diagnostic `water_leaks` counts features retaining less than 85% inside their original rectangle. It is not a measure of fluid mass destroyed.

## Paired desktop measurements

Milliseconds, shown as median / p95 / worst for 12 loads per stage. The nearest-rank p95 equals the maximum with this sample size. These are single-machine headless runs with RD_PROFILE enabled. The two processes ran consecutively after other Godot tests had finished.

| Stage | Metric | Original | 8A |
|---|---|---:|---:|
| mine | Generation | 1468 / 4152 / 4152 | 1549 / 3053 / 3053 |
| mine | Construction | 200 / 686 / 686 | 197 / 536 / 536 |
| mine | Time to playable | 1668 / 6304 / 6304 | 1753 / 3563 / 3563 |
| mine | Process frames (count) | 1 / 1 / 1 | 226 / 445 / 445 |
| deep | Generation | 749 / 1160 / 1160 | 802 / 1237 / 1237 |
| deep | Construction | 181 / 257 / 257 | 181 / 296 / 296 |
| deep | Time to playable | 939 / 1345 / 1345 | 991 / 1446 / 1446 |
| deep | Process frames (count) | 1 / 1 / 1 | 118.5 / 182 / 182 |
| mission | Generation | 2381 / 2420 / 2420 | 1734 / 2846 / 2846 |
| mission | Construction | 111 / 131 / 131 | 115 / 245 / 245 |
| mission | Time to playable | 2481 / 2529 / 2529 | 1845 / 2950 / 2950 |
| mission | Process frames (count) | 1 / 1 / 1 | 253.5 / 414 / 414 |

The main loop now advances while the map generates. These are headless process counts, not displayed FPS. The synchronous baseline can count a frame of screen teardown. Scene construction still occupies the main thread and can cause a visible pause at the end of loading.

- Main-mine median time to playable rose by 85 ms, deep by 52 ms. The worker does extra scheduling and the UI now keeps processing. The tests do not isolate the cost of either change. The ten main inputs outside the two historical cases took a median 1,655 ms before and 1,733 ms after.
- On 515735/survey, the profiled pass containing basin filling and settling fell from 2,592 to 1,563 ms. On 572950/rich it fell from 2,762 to 1,621 ms. The first mine also benefits from preloading. Time from engine start to the benchmark scene's ready callback increased from 710 to 1,338 ms in these two launches. This is a single observation, not a phone startup benchmark.
- Mission median time to playable dropped by 636 ms. Median lake, high-water lake and dock times changed from 2,512, 2,481 and 201 ms to 1,854, 1,929 and 212 ms respectively. A high-water lake outlier increased the worst mission time by 421 ms. The four repetitions per map are too few to establish stable tail latency.
- All 36 hashes matched, along with settling steps and drainage counts. Four main worlds in the larger sweep triggered a drainage flag. A targeted replay against the pinned reference reproduced all four with matching water units, retained feature count, settling steps and flag count. The inputs were 515735/survey, 572950/rich, 897629/rich and 1241710/quiet. No containment changes were made to these worlds.

## Verification record

The base was `8216549855dc182ef460e65778952c6673b1919d`. The Android build and runtime tests use the code in `f640942b4e36bca3cfc32a836cc9f7a130f14255`. Later changes cover test fixture cleanup and this record only. Godot was `4.6.3.stable.official.7d41c59c4` on x86-64 Linux. The full sweep and suite ran concurrently, so their timing maxima should not be compared to the paired benchmark.

- The existing nine suites passed 7,212 assertions. This includes 4,344 generation assertions, 121 game assertions, 2,081 deep-stage assertions and 430 in the fun suite. Both 60-seed generation checks reported zero repairs. The deep generator sealed 12 trap cells during generation. Those preventive edits are counted separately from fallback repairs.
- The two added suites ran separately after the original batch started. Loading passed 46 assertions and quitting mid-generation passed one. The final shutdown probe reported no leaked thread or terrain grid. The runner now includes both suites by default.
- The generation report covered 125 seed indices and four contracts. All 500 combinations were valid with five keepsakes each, no fallback repairs and zero audited traps. These finite tests cannot guarantee every possible seed.
- The main and deep loading tests, lake, high-water lake and dry dock each compared synchronous and worker data. The paired load report also checks every grid layer and all generated entities against the original code with the droplet input pinned. This distinction matters for the two historical outliers. For example, 572950/rich originally took 325 steps on an unpinned execution and 330 on the pinned reference.
- The Android debug APK for `com.ruindigger.game` is arm64-v8a, v0.21.0, version code 36. Both APK v2 and v3 signatures verified. The archive passed integrity checks. A local debug key was used. It may not update an existing CI-signed installation. Preserve saves before changing installations. Neither Android device was available for timing or playtesting.
- The Linux GL Compatibility screenshot harness used Mesa llvmpipe under Xvfb. The loading image and playable frame are desktop smoke checks. No device frame-rate claim follows from them.

The remaining performance work for 8B includes measuring the main-thread world build and cold launch on phones, plus checking active fluid-heavy gameplay. World generation V4 is outside this change.

## Diagnostics

The original benchmark logged four resources still in use on exit. The final 36-load benchmark, worker shutdown probe and GL trial exited without this error. The original fun-suite run also reported two CanvasItems on exit. Two unattached creature fixtures in its codex test are now freed explicitly. Re-running that section passed 28 checks with no leaked CanvasItems. Its verbose exit log still lists four WAV audio resources with playback active. The full suite was not repeated after the test-only cleanup. The initial contract toast overlapped the HUD in the desktop screenshot, outside the loading overlay. No HUD layout changes are included.
