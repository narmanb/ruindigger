# Chunk D · Faction settlements · Build 48 (0.29.0)

V7 dives contain one or two settlements in separate zones. Each faction has its
own footprint and background art. Nobody lives in them yet: residents (E),
hostile factions (F) and jail rescues (G) are later chunks.

## Try it

Start a contract in a debug build. Pause → Jump to Area lists each settlement
by name. Walking into one for the first time shows a banner. Standard Survey
fixtures:

| Seed | Sites (zone) | Notes |
|---|---|---|
| 1 | Raider stockade (Drowned Aqueducts) + lizardfolk terraces (Spore Veins) | two sites, both entered from the left |
| 3 | Raider stockade (Dustworks) + molefolk workshop (Spore Veins) | molefolk room entered from the right, art mirrored |
| 5 | Raider stockade (Dustworks) | entered from the right, jail bay on the left |
| 7 | Lizardfolk terraces (Dustworks) | single site |
| 2 | Raider stockade (Dustworks) | a second site was planned but no safe space: shortfall 1 |

## Versions and replay

- `MineGenerator.VERSION` is 7. `WORKSHOP` (6) is the build 47 single neutral
  workshop, `EXPANDED` (5) is build 46. Both replay byte-identically: 32 full
  data fingerprints (V5 and V6, seeds 7, 9, 21, 1000, 8919, 119785, 24757,
  16838, survey and gas) match commit `ac06333`.
- V7 shares every pass with V6 except the settlement pass. V6 stores its site
  under `data.settlement`; V7 stores `data.settlements` (list),
  `settlement_target` and `settlement_shortfall`. All consumers read through
  `Settlements.sites(data)` (`src/gen/settlements.gd`), so V6 data is never
  reshaped.

## Placement rules (`src/gen/settlement_sites.gd`)

- Private RNG: `seed ^ 0x73697437 ^ hash(contract id)`. No other generation
  stream is touched. Target 1 or 2 (`SETTLEMENT_TWO_CHANCE`). Factions are
  drawn without replacement from molefolk, lizardfolk and raiders.
- Footprints (`Balance.SETTLEMENT_FOOTPRINTS`, rock ceiling and floor rows
  included): molefolk 12×7, lizardfolk 14×8, raiders 16×7. The raider room's
  inner 4 columns (`SETTLEMENT_JAIL_W`) are stored as `site.jail`, reserved for
  chunk G. Nothing in it is active; debug travel never lands inside it.
- One read-only scan (`SettlementScan.compact_pools`) builds the exclusion
  mask and one summed-area table per zone for all footprints, before any cut.
  Same exclusions as C: claims, route cells, supports, no-feature, sealed,
  protected and water-safe cells, hazards, fluids, ore, occupied cells and
  biome seams, plus a solid floor row and an ore-free side approach of up to
  six cells.
- Per site: choose a zone uniformly among zones not used yet, then an origin
  uniformly. Candidates whose buffered bounds come within `SETTLEMENT_GAP` (12)
  of an earlier site are dropped, so earlier cuts never invalidate the scan.
  Up to `SETTLEMENT_SLOT_TRIES` (6) reversible carve trials per site.
- A trial keeps the cut only if the roof is stable and every site placed so
  far (this one included) still has a dry path from spawn and back to the
  lift. Approaches are rechecked together, not one at a time. Failure restores
  materials and HP and claims nothing. A site that fails every trial counts as
  shortfall. Terrain is never forced or repaired to fit a settlement.
- Accepted sites claim their bounds in `GenSpace` ("settlement",
  `<faction>_<index>`), mark them no-feature, support the floor and set
  water-safe / no-rubble flags as in C. Finds and run relics avoid every
  site's bounds.
- Settlements stay out of the Forgotten Engine, the First Civilization,
  missions, practice and authored maps.

## Runtime

- `src/world/settlement_view.gd` draws lizardfolk terraces and the raider
  stockade; `molefolk_view.gd` decorates the C workshop; V6 sites keep the
  unchanged `workshop.gd`. Unshaded cached draw calls, no colliders. Rooms
  entered from the right are mirrored so terraces and the jail sit at the
  inner end.
- `Mine._settlement_location` banners each site once per run.
- `AreaJump`: destination `WORKSHOP + i` for site i, landing via
  `site_floor` (also used by the static sweep check).

## Validation

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 600 godot --headless --fixed-fps 60 res://tests/test_runner.tscn -- suite=settlement
TEST_TIMEOUT=1800 ./tools/run_tests.sh
timeout 5400 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/v7.csv
timeout 5400 godot --headless res://tests/gen_report.tscn -- seeds=125 version=6 out=/tmp/v6.csv
xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --resolution 780x360 --fixed-fps 60 res://tests/shot.tscn -- seed=1 screen=mine frames=40 area=100 camera_zoom=2 hide_hud=1 out=/tmp/raiders.png
```

- `tests/settlement_audit.gd` (run by `gen_report` for V6 and V7): claims match
  sites, distinct zones and factions, footprint per faction, jail bay at the
  inner end, gap between sites, clean buffers, floor, headroom, stable roof,
  dry access and escape for every site, and a water simulation step that moves
  nothing.
- `tests/settlement_live.gd`: V6 seeds 7/9/21 and V7 seeds 1/3/5. For each
  site: menu travel, flooded-landing refusal, no landing in the jail, walking
  in and out with the normal controller, discovery banner, an undercut below
  the floor and a re-walk after 90 ticks, and one background node per site.

## Results (this checkpoint)

- `run_tests.sh`: 22 suites, 8,904 passing checks, 0 failures after one fix
  (the world audit hard-coded version 6). No script errors. The usual Godot
  "resources still in use at exit" lines remain, as in build 47.
- V7 sweep, 125 seeds × 4 contracts: 500 mines, 0 invalid or repaired, 0 traps,
  0 water leaks, 0 missing landings (zones and every settlement). 492 dives
  have at least one site, 172 have two, 8 have none. Sites: molefolk 235,
  raiders 224, lizardfolk 205; Dustworks 369, Spore Veins 187, Drowned
  Aqueducts 56, Crystal Hollows 52. Combinations: molefolk 117, raiders 114,
  lizardfolk 89, lizardfolk+molefolk 62, molefolk+raiders 56,
  lizardfolk+raiders 54, none 8.
- V6 sweep on the same cases reproduces build 47 exactly (484 workshops:
  Dustworks 243, Spore Veins 138, Aqueducts 60, Crystal Hollows 43).
- V7 vs V6 per case: ore value, ore cells, water volume, first-reward distance,
  validity, repairs, traps and keepsakes identical in all 500. Generation
  median 1.21 s vs 1.16 s, p95 1.42 s vs 1.43 s (Linux container, single
  sample each; not an Android measurement).
- No Android APK was exported for this checkpoint and nothing was tested on a
  device.

## Open for the owner

- Two settlements never share a zone. Lizardfolk (14×8) land mostly in
  Dustworks because the larger footprint fits best there.
- About a third of two-site rolls end with one site (shortfall). Raising
  `SETTLEMENT_SLOT_TRIES` or relaxing the separate-zone rule would fill more,
  at some generation cost.
- Next chunk is E (one friendly molefolk resident). Wildlife can currently
  wander into settlements; keeping it out belongs with E/F.
