# Chunk C · Neutral workshop · Build 47

Start a normal contract dive in the Android debug build. Choose **Pause → Jump to Area → Workshop** if available. An unsafe landing keeps the chooser open. The control uses the existing debug travel rules. It moves the player within the current run and can reveal the area. The workshop is also accessible by digging normally. Walk through the side passage. The buildings are scenery. There are no interior transitions, residents, merchants, prisons, rewards or new persistent state.

## Replay and placement

- V6 is the default for new main mines. V5 remains the build 46 layout. V2 and V4 keep their existing paths. A versioned request goes through StageJob. An unversioned seed uses the current default. Use `version=5` with gen_dump for expanded pre-workshop replay. No new player-facing seed picker is included.
- V6 places at most one neutral room. StageJob runs the main generator on its worker. Practice, authored missions and the separate First Civilization generator never call this pass. The four-zone allowlist excludes Forgotten Engine. The previous [selection study](settlement-selection.md) still targets a V5 reference mine for comparisons.
- The live pass runs after hazards, enemies and Ancient Descent, before final validation, finds and water props. It uses an integral image of excluded cells to reject invalid rectangles in constant time per origin. Each biome uses actual per-cell strata within the nominal rectangle. Candidate draw order is deterministic. The planner's private stream selects a zone and then an origin. Only the first draw is used and the faction is discarded. The live result can differ from B since the passes and permitted sizes differ.
- Try up to four compact 12×7 sites. Reject reservations, occupied cells, route supports, sealed cells, unsafe materials, fluids and ore. Require solid footing. The entire connector, including the outside mouth, is within the checked and claimed box. An unsuccessful trial restores materials and HP. Rejected cuts consume no generation stream and place no claims. If the attempts fail, leave the mine without a workshop.
- The chamber has five clear rows and a level two-cell-high side approach up to six cells long. Check exposed basalt and dry routes from spawn and back to the lift with the vault closed, starter drill and rubble ladders. No new indestructible walls. The retained floor and room use the existing stress, rubble and erosion precautions. Deliberate digging can still destroy support or flood the room.
- After acceptance, reserve the buffered box in GenSpace. Keep later props and collectible sites outside it. The normal final audit still checks the complete mine. The sweep independently checks the final room, claim, clearance, occupancy, dry access and escape, and wakes water for a simulation step. Visuals are a cached Godot background drawing. Collision, drilling and water use TerrainGrid as usual.

## Reproduce with Godot 4.6.3

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 300 godot --headless --fixed-fps 60 res://tests/test_runner.tscn -- suite=settlement
timeout 1000 godot --headless res://tests/settlement_selection.tscn -- out=/tmp/replay.csv
TEST_TIMEOUT=1800 bash tools/run_tests.sh
timeout 5400 godot --headless res://tests/gen_report.tscn -- seeds=125 out=/tmp/workshops.csv
xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 --resolution 780x360 --fixed-fps 60 res://tests/shot.tscn -- seed=7 screen=mine frames=40 area=100 camera_zoom=2 hide_hud=1 out=/tmp/workshop.png
```

The checkpoint sweep uses 25 batches of five seed indices, four contracts per index, with start = 1000 + batch × 5 × 7919. The evidence checker validates the complete ordered matrix. Zone -1 denotes no placement. The headless gameplay test positions the player at the generated entrance, then uses ordinary horizontal controls in both directions. Long-range access from spawn and escape to the lift use DigCheck. This is separate from manually playing a full dive.

| Standard Survey seed | Layout | Workshop | Entrance x, y | Centre x, y |
|---|---|---|---|---|
| 7 | Fault descent | Dustworks | 36, 97 | 46, 97 |
| 9 | Twin crossings | Drowned Aqueducts | 16, 216 | 10, 216 |
| 21 | Split galleries | Spore Veins | 51, 191 | 58, 191 |

The seed 7 test removes a sediment cell below the retained floor through Mine.damage_cell and repeats the walk after 90 physics ticks. This tests one disturbance. It cannot guarantee safety after arbitrary player edits.

## Later work

Before D, decide whether to preserve V6 as a separate replay version for the single workshop. Extend the live placement pass to honor different factions and non-overlapping approaches together. Revalidate all routes after the combined edits. Do not assume an independent second placement is always possible. The current drawing assumes a compact room. Larger architecture needs its own footprint and clearance checks.
