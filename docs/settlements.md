# Chunk D · Faction villages · Build 48 (0.29.0)

V7 dives contain one or two villages in separate zones. Each village is a room
of seeded width holding a seeded row of buildings, with faction-specific art.
Building art comes from Retro Diffusion (`tools/assetgen/gen_buildings.py`, sources
and prompts in `tools/assetgen/source/buildings/README.md`); a kind without an
image falls back to its procedural drawing in `settlement_view.gd`, which is also
the img2img input (`tools/plotrender/render_plot.tscn`).
Molefolk residents arrived in chunk E (see `docs/residents.md`) and
lizardfolk guards in F1 (`docs/lizardfolk.md`). Mole raiders (F2) and jail
rescues (G) are later chunks. The molefolk character
concept is in `docs/concepts/molefolk.png` (`tools/concept/molefolk_concept.py`).

## Try it

Start a contract in a debug build. Pause → Jump to Area lists each village by
name. Walking into one for the first time shows a banner. Standard Survey
fixtures:

| Seed | Villages (zone, width, entrance) | Buildings |
|---|---|---|
| 1 | Raider camp (Spore Veins, 22, right) | jail, loot, tower, shack |
|   | Lizardfolk terraces (Dustworks, 22, right) | totem, sunstone, terrace, terrace |
| 8 | Lizardfolk terraces (Spore Veins, 22, left) | terrace, totem, shrine, terrace |
|   | Molefolk village (Dustworks, 26, left) | house, workshop, house, house, lift |
| 20 | Molefolk village (Dustworks, 26, left) | tavern, house, pump, house, house |
| 22 | Molefolk village (Dustworks, 26, right) | pump, house, farm, house, house |
| 10 | Lizardfolk terraces (Dustworks, 22, left) | sunstone, terrace, shrine, sunstone |
| 7 | Lizardfolk terraces (Dustworks, 26, right) | terrace, hatchery, hatchery, shrine |
| 31 | Raider camp (Dustworks, 22, left) | shack, forge, shack, jail |
| 29 | Molefolk village (Spore Veins, 22, right) | farm, house, store, house; second site shortfall |

## V8: deep-zone villages (0.35.2)

The deep wings (Drowned Aqueducts, Crystal Hollows) are 60 cells wide and were
mostly filled before the settlement pass ran, so only 72 of 648 V7 villages
stood there (11%). V8 (`MineGenerator.VERSION` 8) holds one site early:

- `SettlementSites.reserve` runs right after `_branches_and_loops()` (chambers,
  route and their tunnels exist; landmarks too) and before geodes, water
  pockets, ore and gas. Earlier, right after the route, did not work: the
  branch and loop tunnels are dug later, ignore claims, and cut through the
  held floor in 4 of 11 sample holds.
- With `SETTLEMENT_DEEP_CHANCE` (0.4) and its own RNG stream
  (`seed ^ 0x76726573 ^ hash(contract)`), it scans `SETTLEMENT_DEEP_ZONES` in a
  seeded order with `village_pools` at the tallest faction height and claims
  one site (`village_reserve`), plus no-feature marks so ore and gas stay out.
  Rooms of 18 or wider in either zone are preferred; 14 only as a fallback.
  Sites the claim grid refuses (left map edge) are filtered out first.
- `place()` drops the claim and its marks before its scan. The first village
  tries the widest room inside the held bounds (its height fits either
  faction), then falls back to the ordinary draw. Everything else is as in V7.
- V7 replays byte-identically (`BUILD_72` fixtures in `tests/world_v4.gd`, six
  seeds). Contracts saved with `generation_version` 7 still generate V7.
- V8 sweep, 125 seeds x 4 contracts: 0 invalid or repaired, 0 traps, 0 water
  leaks, 0 missing landings. Villages 683 (V7 648): Dustworks 323, Spore Veins
  118, Crystal Hollows 136, Drowned Aqueducts 106 (deep 35%, V7 11%). Dives
  without a village 12 (V7 19); mean 1.37 per dive. Ore value 14,828 to 26,820;
  generation mean 1.23 s.
- Live fixtures (Standard Survey, `tests/settlement_live.gd` `V8_SEEDS`): seed 2
  raider camp in the Aqueducts, seed 4 lizardfolk terraces in the Hollows,
  seed 37 molefolk village in the Hollows.

## Versions and replay

- `MineGenerator.VERSION` is 7. `WORKSHOP` (6) is the build 47 single neutral
  workshop, `EXPANDED` (5) is build 46. Both replay byte-identically: 32 full
  data fingerprints (V5 and V6, seeds 7, 9, 21, 1000, 8919, 119785, 24757,
  16838, survey and gas) match commit `ac06333`, checked again after the
  village changes.
- V7 shares every pass with V6 except the settlement pass. V6 stores its site
  under `data.settlement`; V7 stores `data.settlements` (list),
  `settlement_target` and `settlement_shortfall`. All consumers read through
  `Settlements.sites(data)` (`src/gen/settlements.gd`), so V6 data is never
  reshaped.

## Placement (`src/gen/settlement_sites.gd`)

- Private RNG: `seed ^ 0x73697437 ^ hash(contract id)`. No other generation
  stream is touched. Target 1 or 2 (`SETTLEMENT_TWO_CHANCE`). Factions are
  drawn without replacement from molefolk, lizardfolk and raiders.
- Room height per faction (`SETTLEMENT_HEIGHTS`, rock ceiling and floor rows
  included): molefolk 7, lizardfolk 8, raiders 7. Widths come from
  `SETTLEMENT_WIDTHS` (14 to 34).
- One read-only scan (`SettlementScan.village_pools`) builds the exclusion
  mask and one summed-area table per zone, then tests widths from narrow to
  wide at each origin and stops at the first blocked or unsupported width (a
  wider box contains the narrower one). Same exclusions as C: claims, route
  cells, supports, no-feature, sealed, protected and water-safe cells,
  hazards, fluids, ore, occupied cells and biome seams, plus a solid floor
  row and an ore-free side approach of up to six cells.
- Per site: prefer zones that can hold more than the minimum width; pick one
  uniformly among unused zones. Roll a target width (never the minimum) and
  take the widest candidate no wider than it, else the narrowest. Candidates
  within `SETTLEMENT_GAP` (12) of an earlier site are dropped, so earlier cuts
  never invalidate the scan. Up to `SETTLEMENT_SLOT_TRIES` (6) reversible
  carve trials per site.
- A trial keeps the cut only if the roof is stable and every site placed so
  far still has a dry path from spawn and back to the lift. Failure restores
  materials and HP and claims nothing; a site that fails every trial counts as
  shortfall. Terrain is never forced or repaired to fit a village.
- Accepted sites claim their bounds in `GenSpace` ("settlement",
  `<faction>_<index>`), mark them no-feature, support the floor and set
  water-safe / no-rubble flags as in C. Finds and run relics avoid every
  site's bounds. Raiders store the inner 4 columns as `site.jail`.
- Villages stay out of the Forgotten Engine, the First Civilization, missions,
  practice and authored maps.

## Building plots (`Settlements.layout`)

- Pure function of faction, room, mouth and a per-site seed
  (`SettlementSites.plot_seed`), so the audit recomputes every layout and a
  village redesign never moves where villages are placed.
- The 2 columns at the entrance stay open (`SETTLEMENT_GATE_W`). Raiders put
  the jail plot at the inner end, matching `site.jail`.
- `SETTLEMENT_PLOTS` per faction: required buildings first (molefolk two
  houses, lizardfolk a terrace, raiders a shack), then weighted optional
  buildings while they fit, `once` kinds at most one each, one-cell alleys,
  shuffled order, spare columns spread as wider alleys. Each plot has a
  variant 0-3 for roof colours, door and window sides, heights and trims.
- Molefolk: house, workshop, store, mushroom farm, tavern, water pump, lift
  tower; bunting along the street, lamp posts in wide alleys, a paw signpost.
  Lizardfolk: terrace (rises away from the entrance), shrine, hatchery,
  sunstone, totem; hanging roots and carved gate pillars. Raiders: shack,
  lookout tower, loot pile, forge, jail; a log palisade behind everything and
  a banner gate.

## Runtime

- `src/world/settlement_view.gd` draws V7 villages as unshaded cached draw
  calls, no colliders. V6 sites keep `workshop.gd`.
- `Mine._settlement_location` banners each village once per run.
- `AreaJump`: destination `WORKSHOP + i` for site i, landing via
  `site_floor` (never inside the jail; also used by the static sweep check).

## Validation

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 600 godot --headless --fixed-fps 60 res://tests/test_runner.tscn -- suite=settlement
TEST_TIMEOUT=1800 ./tools/run_tests.sh
timeout 5400 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/v7.csv
timeout 5400 godot --headless res://tests/gen_report.tscn -- seeds=125 version=6 out=/tmp/v6.csv
xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --resolution 780x360 --fixed-fps 60 res://tests/shot.tscn -- seed=8 screen=mine frames=40 area=101 camera_zoom=1.6 hide_hud=1 out=/tmp/village.png
```

- `tests/settlement_audit.gd` (run by `gen_report` for V6 and V7): claims match
  sites, distinct zones and factions, height and width per faction, plots
  reproducible from their seed, inside the room, non-overlapping, clear of the
  entrance, required and once-only rules, jail plot on the jail bay, gap
  between sites, clean buffers, floor, headroom, stable roof, dry access and
  escape for every site, and a water simulation step that moves nothing.
- `tests/settlement_live.gd`: V6 seeds 7/9/21 and V7 seeds 1/8/22. For each
  site: menu travel, flooded-landing refusal, no landing in the jail, walking
  the whole street and back with the normal controller, discovery banner, an
  undercut below the floor and a re-walk after 90 ticks, and one background
  node per site.

## Results (this checkpoint)

- `run_tests.sh`: 22 suites, 8,484 passing checks, 0 failures, no script
  errors. The usual Godot "resources still in use at exit" lines remain, as in
  build 47.
- V7 sweep, 125 seeds x 4 contracts: 500 mines, 0 invalid or repaired,
  0 traps, 0 water leaks, 0 missing landings (zones and every village).
  481 dives have at least one village, 167 have two, 19 have none (V6 had 16
  without its workshop). Villages: raiders 227, molefolk 216, lizardfolk 205;
  Dustworks 408, Spore Veins 168, Drowned Aqueducts 36, Crystal Hollows 36.
  Combinations: raiders 117, molefolk 108, lizardfolk 89, lizardfolk+raiders
  59, lizardfolk+molefolk 57, molefolk+raiders 51, none 19.
- In a 40-seed survey sample, rooms were 14 to 26 cells wide with 2 to 5
  buildings; every molefolk village had at least 3 buildings. Rooms of 30+
  are allowed but rarely fit: wide, ore-free, unclaimed rock is scarce, and
  ore and the route are never moved to make room.
- V7 vs V6 per case: ore value, ore cells, water volume, first-reward
  distance, validity, repairs, traps and keepsakes identical in all 500.
  Generation median 1.21 s vs 1.16 s, p95 1.55 s vs 1.43 s (Linux container;
  not an Android measurement).
- V5 and V6 fingerprints re-checked after the village changes: 32/32 match
  build 47.
- No Android APK was exported and nothing was tested on a device.

## Open for the owner

- Two villages never share a zone, and zones that fit wider villages are
  preferred, so Dustworks hosts the most.
- Wildlife can still wander into villages. Since E, molefolk hide from it;
  keeping it out entirely belongs with F.
