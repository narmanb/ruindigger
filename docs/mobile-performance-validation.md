# Final Android performance validation · 8B.4

Ruin Digger 0.26.4, Android build 45, Godot 4.6.3. The project starts at
8B.3 commit `20616eed4d7b458a8b2e8b47125280f737026316`. This part closes
the regression pass. The game code and assets are unchanged from build
44. The standard runner now includes the fluid renderer, live water,
platform and cargo suites and stops on a failed or timed-out import.
The live benchmark can select Low effects and hashes terrain and airborne
water after timing.

## Android status

The signed debug APK targets arm64-v8a, package com.ruindigger.game.
Its v2 and v3 signatures passed and its signer matches build 44.
The archive, 16 KiB ZIP alignment and native library load-segment
alignment passed. Comparison of 273 packaged entries in assets/src,
assets/assets and lib found no byte differences. The two fluid shaders
match their source. The APK excludes tests, tools and local build files.

ADB listed no devices. Neither installation nor the 60 FPS target has
been verified on a Retroid Pocket 5 or Galaxy S25 Plus. The most recent
device report available was from 0.26.0. In that Pocket 5 run, mine
299084 at zoom 1.40 dropped to 37–39 FPS over the busy water section.
The old recorder used engine delta. There is no defensible before/after
phone percentile or percentage speedup. No hardware default was changed.

Start with the device at 60 Hz, zoom 1.40, Normal sand, Full rock stress
and the 30 FPS cap off. Enable Record performance. Use the same route
and power profile for each run. Repeat three times after warm-up, changing
only Low effects. Use the same procedure in Twin Sluices 4317, Sand Scales
6721 and Basalt Foundry 16290. On the Pocket 5, try Low effects if heavy
water stutters. Keep the physics settings intact. On the S25 Plus, begin
with full effects for comparison. These are test starting points. Record
cold loads, sustained heat, slow-frame context and memory separately.

## Regression audit

All 7,831 checks in 20 suites passed. This includes 60 mine seeds, 60
deep seeds, 60 entrances, interrupted loading, progression and saves,
enemies, structural damage, hazards, touch UI, platforms and live puzzles.
The runner also rejected a deliberately unsuccessful import. Some live
test processes emitted the known resource-at-exit warnings after finishing.
There were no script or shader errors in the final runs.

- All 500 world cases (125 per contract) matched 8B.2 on every field
  except elapsed time. Zero invalid layouts, repairs, traps, leaks,
  failed edges, overlaps or capacity errors. Each CSV shard was read by
  column name because the ore column order can vary.
- All 36 stage fingerprints, 192 puzzle layouts and 256 solutions
  matched. Every proof conserved its inputs. Four live solutions reached
  their expected ticks and held quantities.
- Natural stress tests on seeds 7, 9 and 21 made 183 cuts with no
  recorded loss, traps or queue overflow. The separate overload fixtures
  intentionally saturated their bounded queues.
- Water breach, saturated flow, dirty terrain geometry and enemy
  benchmarks matched the earlier counters and available hashes. All
  five live scenes had identical final terrain and airborne-water hashes
  with Low effects off and on. These hashes cover the tested fields only.

## Wall-time measurements

The following are desktop measurements from a shared Linux host. Timed
runs were separate from the generation and regression jobs. Percentiles
use nearest ranks and all times are milliseconds. Host scheduling and
software rendering can dominate the slowest samples. The 16.67 ms budget
is a diagnostic threshold. The tests do not measure display presentation.

### Headless scenes

Seed 572950, zoom 1.40, 30 warm-up frames, then 240 intervals. Costs
include game logic without a screen. Static memory is sampled at the
end of the window. Playable time includes the load and handoff.

| Scene | Effects | p50 | p95 | p99 | Worst | Over budget | Playable | End MiB |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| mine | full | 1.555 | 10.659 | 13.072 | 16.064 | 0 | 3010.8 | 86.2 |
| mine | low | 1.949 | 12.437 | 26.042 | 34.737 | 8 | 2298.4 | 86.19 |
| deep | full | 1.476 | 2.248 | 4.324 | 4.706 | 0 | 1153.6 | 86.28 |
| deep | low | 1.629 | 3.276 | 5.32 | 7.004 | 0 | 898.4 | 86.28 |
| split | full | 2.052 | 8.533 | 46.199 | 164.09 | 6 | 232.8 | 80.56 |
| split | low | 2.211 | 5.334 | 9.072 | 20.633 | 2 | 225.6 | 80.57 |
| weigh | full | 0.613 | 13.334 | 18.296 | 130.903 | 5 | 181.9 | 80.7 |
| weigh | low | 0.55 | 12.916 | 19.27 | 29.574 | 6 | 127.8 | 80.7 |
| cast | full | 1.321 | 6.673 | 41.536 | 55.772 | 5 | 141.8 | 80.78 |
| cast | low | 1.364 | 8.588 | 71.709 | 175.894 | 5 | 169.2 | 80.77 |

### Rendered fixtures

Godot Compatibility, Mesa llvmpipe, Xvfb, 640 × 360, zoom 1.40,
seed 299084 and 30 fixed display steps per simulated second. Each
launch covers 120 frames, discards the first ten and measures 110
post-draw intervals without image saving. The shelf and forge are
the live water and lava fixtures from 8B.3. Dry is an empty control.
The first set was run on build 45.

| Fixture | Effects | p50 | p95 | p99 | Worst | Over budget | Median draws |
|---|---|---:|---:|---:|---:|---:|---:|
| shelf | full | 17.587 | 44.316 | 171.465 | 181.589 | 68 | 13.0 |
| shelf | low | 16.104 | 81.257 | 136.693 | 165.194 | 52 | 13.0 |
| forge | full | 13.37 | 33.707 | 133.313 | 140.293 | 24 | 9.0 |
| forge | low | 13.623 | 111.653 | 154.631 | 171.074 | 33 | 9.0 |
| dry | full | 4.604 | 8.622 | 13.342 | 91.085 | 1 | 2.0 |
| dry | low | 4.91 | 8.893 | 88.329 | 107.352 | 3 | 2.0 |

The dry control also showed long stalls. To check repeatability we
repeated build 45 alongside the restored build 44 on the same host.
Build 44 ran first at full effects. Build 45 ran first at Low effects.

| Fixture | Effects | Build | p50 | p95 | p99 | Worst | Over budget |
|---|---|---:|---:|---:|---:|---:|---:|
| shelf | full | 44 | 15.036 | 23.553 | 38.48 | 105.39 | 33 |
| shelf | full | 45 | 16.201 | 26.748 | 34.616 | 37.902 | 49 |
| shelf | low | 44 | 14.621 | 37.021 | 121.358 | 126.675 | 35 |
| shelf | low | 45 | 16.29 | 48.981 | 106.856 | 135.853 | 49 |
| forge | full | 44 | 15.482 | 21.742 | 23.061 | 23.413 | 39 |
| forge | full | 45 | 13.368 | 22.062 | 29.992 | 34.166 | 20 |
| forge | low | 44 | 14.314 | 26.149 | 54.322 | 139.039 | 27 |
| forge | low | 45 | 14.713 | 19.456 | 26.165 | 31.502 | 23 |
| dry | full | 44 | 4.677 | 7.284 | 9.766 | 16.412 | 0 |
| dry | full | 45 | 5.62 | 10.53 | 11.924 | 12.008 | 0 |
| dry | low | 44 | 5.37 | 10.275 | 10.962 | 10.986 | 0 |
| dry | low | 45 | 5.577 | 8.795 | 11.107 | 11.157 | 0 |

Both builds show variable tails. For example, in full-effects water,
build 45 p99 varied from 171.465 to 34.616 ms. The dry control's worst
full-effects interval fell from 91.085 to 12.008 ms on repeat. The
evidence does not establish a consistent gain or regression between
44 and 45. Both liquid scenes still miss the 60 Hz budget at p95.
The largest remaining concerns are heavy water, puzzle bursts and
sporadic stalls. The measurements cannot identify a phone bottleneck
without a new device trace. The solver digests, fluid mass and fall
direction checks matched in every replay.

Earlier matched measurements are in [the recorder baseline](mobile-performance-baseline.md),
[the simulation comparison](mobile-simulation-optimization.md) and
[the visual comparison](mobile-fluid-visuals.md). The 8B.3 movie compares
builds 43 and 44. The 8B.4 archive includes raw timing and correctness
logs, commands, a Python verifier and the source bundle.
