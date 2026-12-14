# Chunk A · Settlement site feasibility

Read-only study of build 46 (0.27.0), commit `9651db6872261f6febc5d85dde788762cc802952`. Godot 4.6.3. No changes to runtime generation, saved progress, actors or APK. The report is under tests, excluded from Android exports.

## Repeat the investigation

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 120 godot --headless --import
timeout 300 godot --headless res://tests/settlement_report.tscn -- out=/tmp/sites.csv
```

The final log must contain 36 unchanged audits, no script errors and SETTLEMENT_REPORT_OK true. The checkpoint includes both CSVs, both logs and a Python checker under evidence. Run `python3 check.py` from that directory. The report uses fixed inputs to make later comparisons reproducible.

## Where to look

- MineGenerator constructs WorldPlan before the initial fill. The divider, crossings and optional fault affect which space is usable. Anchor footprints and the spring reservation precede chamber planning. Route carving, support marking, landmarks, tunnels, hazards, water, the descent and validation all constrain the final result.
- GenSpace.fits handles rectangular claims and edge margins. It cannot by itself identify all route cells, supports, entities or fluid risks. The report builds a separate mask from these sources. It checks every surviving origin with fits as a second check. It never calls claim, put, set_mat or any random draw on the generator.
- The scan operates on final MineGenerator output before live actors spawn. It uses a separate DigCheck instance, with the vault door closed, starter equipment and rubble ladders enabled. Water, lava and gas cells are blocked for the access check. The mouth must be reachable from spawn with a return path to the surface lift. A route may require digging.
- The before and after SHA-256 covers the load-report fingerprint of terrain and generated data, claims, reserved cells, no-feature cells, supports, sealed cells and seven generator RNG states. The second run uses a separate data directory.

## Counting rules

Test every integer origin whose rectangle plus a one-cell border fits within a nominal zone. Inspect actual strata throughout that border too. Only the four unambiguous main zones are included. The Engine remains undecided. No deep, practice or mission map is generated here.

Each origin has one outcome. Rejections are counted in priority order. Claimed means an intersecting reservation, including chambers and landmarks. Route includes protected and erosion-safe cells, supports, sealed cells, reservations and no-feature cells. Hazard excludes all material except soft rock, hard rock and air, plus any water, lava or sand. Occupied covers generated entities, modules, collectibles and props. Seam means a different actual biome. Floor means a gap in the retained bottom rock row. Access means no qualifying side entrance.

The bottom row is the proposed floor. A doorway at either edge opens on the row above it. A straight two-cell-high passage can extend up to six cells to existing air. Every column needs solid footing and the same exclusion checks on head, feet and floor. The one-cell room margin does not extend along the entire passage. A later carving pass must protect its surroundings as well.

Candidates count possible placements, many overlapping. Ore-free counts the subset with no ore in the buffered rectangle and at least one ore-free approach. Example coordinates are zero-based grid cells, ordered x then y. The example uses the first ore-free match when available, otherwise the first general match. All four coordinates are -1 if no site qualifies. The examples are diagnostic witnesses, never stored in the mine.

## Results

Nine seeds crossed with survey, rich, gas and quiet produced 36 dives. Each run produced 432 rows across four zones and three sizes. Both CSVs and both logs matched byte for byte. All 36 before/after fingerprints matched in each run.

| Plot | Origins tested | Candidates | Ore-free origins | Dives with a candidate | Dives with an ore-free site | Dives with ore-free sites in two or more zones |
|---|---:|---:|---:|---:|---:|---:|
| 12×7 | 634,464 | 3,502 | 1,422 | 36 | 36 | 32 |
| 18×10 | 543,312 | 855 | 223 | 35 | 26 | 4 |
| 24×12 | 463,248 | 155 | 28 | 20 | 7 | 0 |

| Ore-free dives by zone | Dustworks | Spore Veins | Drowned Aqueducts | Crystal Hollows |
|---|---:|---:|---:|---:|
| 12×7 | 36 | 27 | 10 | 13 |
| 18×10 | 20 | 7 | 1 | 2 |
| 24×12 | 7 | 0 | 0 | 0 |

| Plot | Claimed | Route | Hazard | Occupied | Seam | Floor | Access |
|---|---:|---:|---:|---:|---:|---:|---:|
| 12×7 | 510217 | 64412 | 3708 | 2186 | 2031 | 15380 | 33028 |
| 18×10 | 495975 | 28864 | 1628 | 1241 | 778 | 5224 | 8747 |
| 24×12 | 446908 | 11577 | 651 | 483 | 249 | 1532 | 1693 |

Survey examples for the 12×7 ore-free probe, with top-left origin and outside mouth

- Split galleries, seed 21, Spore Veins (53,126) → (52,131)
- Fault descent, seed 7, Crystal Hollows (103,213) → (116,218)
- Twin crossings, seed 9, Drowned Aqueducts (3,211) → (15,216)

## Recommendation for Chunk B

Use 12×7 as a compact core. Try 18×10 when room allows. A mandatory 24×12 city would bias placement heavily toward Dustworks. Choose among eligible zones before sampling origins so that many overlapping positions in one zone do not dominate. Preserve ore. Reserve the entire buffer and approach of each selected site before considering another. Allow fewer settlements if safe sites run out. These are proposals pending approval.

Keep peaceful settlements out of First Civilization. Clarify whether “Forgotten City” also excludes Forgotten Engine and whether hostile lizards may appear in First Civilization. Until decided, use only the four tested zones.

These related contract variants of nine seeds cannot establish population frequencies. A compact core does not demonstrate room for a whole city, independent sites, NPC paths, or safe conditions after excavation. Check route continuity, stability and fluid behavior after carving in a later chunk. This study did not run the full game regression suite.
