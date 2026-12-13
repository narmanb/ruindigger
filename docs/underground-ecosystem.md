# Underground wildlife

The main mine and First Civilization have resident crawlers and fliers.
Fixed missions and the practice gallery keep their own populations and
skip ambient wildlife behavior. Existing profiles and seeds still work.
There is no network dependency or additional save data.

## Read the encounter

| Sign | Meaning | What you can do |
| --- | --- | --- |
| Two cyan chevrons | A creature is fleeing water, lava, falling rock or a feeding flier. | Look for a crack or a rising waterline before following it. Stunned or trapped creatures can still drown or be crushed. |
| Gold V | A territorial crawler has wandered away from its nest. | Listen for its return after a diversion. A lure can draw it away again. |
| Cyan arrow | A roaming crawler or flier is moving into newly opened rock. | Leave a side passage open to draw it in. Seal the entrance before it arrives to deny the new home. |
| Small gold ring above a flier | The flier is hunting a healthy crawler. The ring fills during its feeding wind-up. | Move while they are distracted, or drill to interrupt the meal. |
| Red ring around the creature | A bite against the digger is winding up. | Back away or interrupt it with the drill. |

A meal costs the crawler 6 of its 38 HP. The flier cannot feed on a wounded
crawler and waits 20 seconds after feeding. Neither animal produces extra
offspring, items, order progress or codex entries. Killing a creature by
flooding a chamber or dropping a roof still earns terrain credit. Creature
pages open on a kill.

## How it runs

- Each mine owns one Ecosystem. All crawler relatives use independent
  patrol random streams seeded by the dive, species, first cell and spawn
  order. Animation and audio randomness never select patrol steps.
- Species keep their own movement and sensory rules. Sight uses the same
  cell ray after range and cloak checks. An edit invalidates sight. Noise
  changes intent immediately. Creatures request routes at cell boundaries
  and combine repeated sounds. Distant actors stop searching.
- Navigation uses the existing four-way BFS with a 22-cell radius and a
  1,600-node expansion limit. Attack paths aim near a target. Wildlife
  requires the actual destination. A request denied this tick can retry
  without declaring the target unreachable or tunneling.
- At most three searches start per physics tick, including local refuge
  searches capped at 40 expanded cells. The route table holds 96 positive
  or negative results keyed by species, start, goal and approach mode.
  Cached paths are copied before use. The last 32 material edits invalidate
  nearby searches, including their support border. Older results expire
  conservatively. Ordinary routes last up to 48 ticks and fluid-dependent
  routes up to six. Actors check each step and reject solid destinations
  that appear during movement.
- Perception stores up to 128 clear or blocked rays. Environmental checks
  are phased over six ticks. Patrols reconsider goals at cell boundaries
  on a 30-tick schedule. There are at most 16 fresh openings and each
  expires after about 12 seconds. A migrant adopts a home on arrival
  and rests for 15 seconds before migrating again.
- Creature digging, gnawing and sentry chips respect protected cells,
  marked route supports, ore, bolts and adjacent water or lava. The ordinary
  crawler rests after chewing. An alerted burrower can still tunnel through
  several eligible cells in succession. Blasts from explosives placed by
  the player, including those carried by bomb-eaters, retain their usual
  damage and loot rules.

Timing assumes the standard 60 Hz physics clock. A warning is a chance to
escape. There is no guarantee of a safe destination or a path through
basalt. Combat and noise can interrupt migration and feeding.

## Verification with Godot 4.6.3

```sh
godot --headless --import
godot --headless res://tests/test_runner.tscn -- suite=eco
godot --headless res://tests/encounter_bench.tscn
TEST_TIMEOUT=900 ./tools/run_tests.sh
```

The focused suite creates controlled encounters inside a live mine. The
benchmark times 48 active crawlers and fliers in a synthetic gallery using
real movement, physics callbacks and visual state updates. It includes 60
warm-up ticks and 600 timed ticks for each of patrol, repeated drilling and
a moving player. Movement, attacks and search counters include warm-up.
Run the same benchmark script and scene in both imported revisions. Use
the same CPU and alternate run order. Times are headless wall times in
microseconds for the encounter alone. Rendering, fluid simulation, player
physics and world generation are outside the timed loop.

For two staged views with real AI decisions, use an OpenGL desktop or Xvfb.

```sh
for scene in move feed; do
  xvfb-run -a godot --audio-driver Dummy --rendering-driver opengl3 \
    res://tests/shot.tscn --resolution 960x540 --fixed-fps 30 -- \
    screen=mine seed=7 frames=31 camera_zoom=1.8 wildlife="$scene" \
    hide_hud=1 out="/tmp/$scene.png"
done
```
