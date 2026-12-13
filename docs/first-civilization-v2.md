# First Civilization V2

The Ancient Descent in the Forgotten Engine takes the current run to a
separate 200 × 120 city. Confirming the descent is a one-way decision.
Your finds, unbanked cargo and remaining supplies travel with you.

## Navigating the city

At the wreck, look for the **PLANT** sign. The main shafts on the left
and right both run from the wreck to the gate. Transfer between shafts
through central districts. The short freight shaft
on the outside of the city has damaged access passages. Drill through
the cracked walls to reopen them. If a blast brings down a ladder, the
short jumps between metal ledges still work.

| City | Route to explore | Example run seed |
|---|---|---|
| The Hanging Gardens | Take the upper freight connection from Seed Cloister to Tidal Works, then cross through Rail Exchange. | 4 |
| The Brass Kilns | Descend the freight shaft from Cinder Forge to Tidal Works. Record House connects the two lower shafts. | 5 |
| The Drowned Archive | The long freight line links Lens Lab, Tidal Works and Rail Exchange. Three different streets connect the main shafts. | 1 |

The survey map identifies the city and marks the parts of the shafts you
have seen. Tap a discovered district for its name. A new district also
displays its name the first time you enter it.

- At a flooded or molten pit, use the striped lever on either side to
  extend a permanent footbridge. A blocked deck leaves the controls
  available. You can also jump across the broken inspection platforms.
- Check upper galleries for a cracked panel. Drill through for a mineral
  seam and a supply cache. The cache repairs up to 28 hull and restocks
  one main charge, subject to your carrying limit.
- **First Light** is in the Shrine of Dawn below the plant. Collect it
  before leaving if you want the additional reward.
- Follow the plant marker and cross the grate above the coolant basin.
  Open the coolant valve, jump onto the engine housing and open the heat
  valve on the far side. Both basins need enough fluid for two seconds
  to bring the engine online. Losing either input stalls it.
- Return to a main shaft and descend to the bottom. The first use wakes
  the powered **Transit Gate**. The second use extracts your haul and
  awards the 450-credit deep exit bonus.

Use the normal **USE** action for levers, valves, finds and the gate.
Keyboard controls are E or F. Gamepad uses Y. The large bronze reliefs
above the street identify districts and have no interaction.

## Generation and safety

The deep stage uses `FirstCivGenerator.deep_seed(run_seed)` and its own
generator version 2. The same run seed can lead to a different deep stage
than in 0.23. Main mine versioning, fixed missions and saved progression
are unchanged.

1. The base generator layers basalt and sediment around vertical geothermal
   cracks and horizontal galleries. The planner in `src/gen/first_city.gd`
   uses a dedicated random stream to choose a family, plant wing, shaft
   spacing, floor heights and arrival and gate positions.
2. The arrival, plant and gate claim their footprints first. Seven or eight
   districts reserve envelopes in `GenSpace` before carving. Each selects
   a roof profile, paired galleries and a nave. Depending on its purpose a
   district adds a concourse, reading lofts, mineral specimen, tiered
   balconies, a cooling pool or a molten pit.
3. Named room ports connect to shaft stops by rail, pedestrian passages,
   service pipes or damaged freight tunnels. Each tunnel checks every cell
   against reserved anchors, district claims and unbreakable terrain.
   Stops divide the shafts into spans. The planner distributes landings
   within each span to limit the jump to three cells.
4. The lower wings reserve a quench cistern and a sluice before the
   monoliths and other deposits claim space. Additional reservoirs use
   dry rock clear of buildings and links. Landmark footprints and route cells feed the existing structural
   stress exclusions. The main mine's geology fields stay local to that map.
   The deep stage uses existing material support rules in unclaimed rock.
5. A cached, directed `DigCheck` graph prices the direct route and a second
   route via the near valve, far valve and gate. The latter includes the
   two-second engine spin-up. The 260-second bound applies to both.
   Travel costs estimate movement and drilling. They exclude waiting for
   liquid to fall, fighting and exploration. The escape audit checks all
   reachable cells. The generator rejects unsafe plans without cutting
   through a building to repair a route.
6. The shrine gets a dry, reachable First Light site with a way out. Other
   finds avoid occupied positions. Background furnishing uses its own
   random stream. The wall atlas in `assets/gen/first_city.png` is generated
   by `tools/assetgen/gen_first_city.py` in the order used by `DeepDecor`.

Only `TerrainGrid` stores the mutable bridge state. A lever checks the full
span before setting one-way platforms. Both ends read those cells. The
bridge leaves the fluid underneath and any existing obstructions intact.

## Reproducing the checks

Use Godot 4.6.3 and run from the project root. Regenerate the atlas only
when changing its source.

```sh
python tools/assetgen/gen_first_city.py
timeout 180 godot --headless --import
timeout 450 godot --headless --fixed-fps 60 res://tests/test_runner.tscn -- suite=city
timeout 900 godot --headless res://tests/city_report.tscn -- seeds=240 start=1
timeout 90 godot --headless res://tests/deep_dump.tscn -- seed=4 norepair out=/tmp/city.png plan=/tmp/city.json
TEST_TIMEOUT=900 ./tools/run_tests.sh
timeout 200 xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 res://tests/shot.tscn --resolution 960x540 --fixed-fps 24 -- screen=mine deep=1 seed=7 frames=62 district=forge hide_hud=1 deploy=1 out=/tmp/forge.png
```

The city suite compares complete terrain and entity fingerprints for all
six family and plant-wing combinations. It removes all shaft ladders on
copies to check recovery. In three separate live runs, it starts at the
wreck and drives player controls to the plant and gate. The controller
receives damage immunity and pressure is disabled to isolate navigation.
Optional encounters use local starting positions. The deep suite covers
the original descent, carried supplies, death, fluid spills and payouts.
The report also checks that the gate, First Light and both consoles can
be reached without digging on the initial terrain.
