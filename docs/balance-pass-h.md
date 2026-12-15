# Chunk H: balance and performance pass (0.33.2, build 56)

Desktop measurements only. Nothing here was measured on a phone.

## Generation: 125 seeds x 4 contracts (500 mines)

`godot --headless res://tests/gen_report.tscn -- seeds=125`

- invalid or repaired: **0**; traps: **0**; failed edges: 0. Mean generation 1.03 s (max 1.29 s).
- Settlements per mine: mean **1.30**, max 2. **19 of 500 (3.8%) have none.**
  Mean shortfall against the plan: 0.22 sites per mine.
- Factions are even: raiders 227, molefolk 216, lizardfolk 205 sites.
- Zones are lopsided: Dustworks 408 (63%), Spore Veins 168 (26%),
  Drowned Aqueducts 36 (5.5%), Crystal Hollows 36 (5.5%).
- Mixes: raiders 117, molefolk 108, lizardfolk 89, lizardfolk+raiders 59,
  lizardfolk+molefolk 57, molefolk+raiders 51, none 19.

## Combat and rewards (from `Balance`)

The drill hits enemies for 75 damage/s. A hit makes the player invulnerable for 1.0 s,
so the player takes at most one hit per second however many enemies swing.

| Enemy | HP | Drill time | Hit | Swing cycle | Drops | Value |
|---|---:|---:|---:|---:|---|---:|
| Raider | 55 | 0.73 s | 10 | 1.58 s | 3 scrap | 12 |
| Lizardfolk guard | 70 | 0.93 s | 14 | 1.90 s | 2 scrap + copper | 14 |
| Crawler | 38 | 0.51 s | 12 | 1.5 s | - | - |
| Brute | 180 (15% through plate) | ~16 s head-on | 24 / 30 charge | 1.85 s | - | - |

- A raider camp (3-4 crew) takes about 3 s of drilling in total and pays
  36-48 credits. A lizardfolk village (2-3 guards) pays 28-42.
- A rescue pays 2 copper + 1 cobalt = **27 credits**.
- For scale, one copper cell is worth 12 and a mine holds 15k-27k credits of ore
  (mean 20.8k). Fighting and rescuing are worth a few ore cells, so they are
  barely worth it for the money.
- Base hull is 100. Standing in a full camp costs at most 10 hull/s against raiders
  and 14 hull/s against guards.

## Frame time

`performance_report.tscn` now has `camp` (seed 2, at a raider camp mouth with
the crew chasing) and `village` (seed 22, inside a molefolk village). `only=a,b`
runs a subset.

Headless (game logic only), `--fixed-fps 60`, ms:

| Scene | Effects | p50 | p95 | p99 | Worst | End MiB |
|---|---|---:|---:|---:|---:|---:|
| mine | full | 1.05 | 7.09 | 7.41 | 8.33 | 93.7 |
| mine | low | 1.07 | 7.06 | 7.28 | 7.52 | 93.7 |
| deep | full | 0.89 | 1.06 | 1.21 | 1.70 | 90.0 |
| camp | full | 1.10 | 1.35 | 1.50 | 2.03 | 93.9 |
| camp | low | 1.09 | 1.33 | 1.40 | 1.61 | 93.9 |
| village | full | 1.15 | 1.32 | 1.40 | 1.43 | 93.8 |
| village | low | 1.14 | 1.30 | 1.39 | 1.48 | 93.8 |

The build 45 baseline ended at 86 MiB, so static memory is up about 8 MiB.
Game logic is well inside budget, including in settlements.

Rendered, Xvfb + llvmpipe (software), 640x360, alternated A/B against 0.33.1
(before the ground lip), ms:

| Scene | Build | p50 (run 1 / 2) | p95 | p99 |
|---|---|---|---|---|
| mine | 0.33.1 | 15.36 / 15.71 | 22.80 / 22.93 | 41.98 / 40.54 |
| mine | 0.33.2 | 15.31 / 15.61 | 23.04 / 22.57 | 40.99 / 40.62 |
| camp | 0.33.1 | 12.59 / 12.37 | 14.93 / 14.62 | 30.09 / 29.65 |
| camp | 0.33.2 | 12.79 / 12.47 | 15.71 / 14.72 | 30.44 / 29.58 |
| village | 0.33.1 | 12.11 / 12.89 | 14.78 / 15.72 | 30.40 / 32.06 |
| village | 0.33.2 | 13.40 / 13.08 | 15.90 / 15.74 | 31.59 / 31.76 |

The ground lip layer costs nothing measurable; at most ~0.5 ms p50 in the
village, within run-to-run noise. Settlements render faster than the busy mine
scene. Software rendering is CPU-bound and is not a phone GPU: it shows relative
cost, not phone frame rates.

## Touch and controller

Chunks D-G added no new input. Villages, guards, raiders and rescues use only
moving and drilling (the padlock is drilled), so touch and gamepad reach them
through the existing controls.

## APK

CI builds a debug APK on every push. 0.33.2 (fe2c9d7) built successfully.
Device checks are still to do: install over the previous build, frame pacing in
a raider fight and a village, memory after several runs, and the ground lip
on a real screen.

## Suggested tweaks (not applied)

1. **Rescue reward**: 27 credits is less than three copper cells. Suggest
   `RESCUE_REWARD := [2, 2, 3]` (68 credits) or a keepsake-style unique reward.
2. **Camp loot**: raiders and guards drop about one ore cell's worth each.
   Fine if fights are meant to be optional; if not, add a cobalt to `RAIDER_DROPS`.
3. **Deep settlements**: only 11% are in the Drowned Aqueducts and Crystal
   Hollows. If villages should appear later in a run, raise their weight there.
4. **No-settlement runs** (3.8%) look acceptable; keep unless playtests miss them.

## Applied (0.34.9)

1. Rescue reward is now `[2, 2, 3]` (two cobalt, one aetherite).
2. `RAIDER_DROPS` gained a cobalt: `[5, 5, 5, 2]`.
3. Deep settlements: not changed. Weighting the zone pick by 2x for the Aqueducts and
   Hollows made no difference in a 125-seed sweep (same 36 + 36 villages out of 648): few
   deep sites pass the scan (water, lava and crystal conflicts), so the pick rarely has a deep
   zone to choose. More deep villages would need changes to the site scan, not the weights.
   Done in 0.35.2 as generator V8: a deep site is held before geodes, pockets and ore fill
   the wings (see `docs/settlements.md`).
4. No-settlement runs left as they are (19 of 500).
