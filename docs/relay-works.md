# Relay Works

## Playing a seeded mission

At the outpost choose **Missions → Relay Works**. Switch between machines, enter
a seed from 1 to 999999 or press **New Seed**, then **Start**. To replay a layout,
use the same machine, seed and game version. The number appears above the tanks
and on Pause. The west lift works from the start. Leaving early pays nothing.

Walk under a control and press **E** or **F** on keyboard, **Y** on a controller,
or the highlighted action on touch. Turn wheels as often as you like. Press
either **RUN** button to release the load once. A failed pour turns each
control into **Retry**. **Pause → Retry Same Seed** also works during a pour.
A reset discards the attempt, including unbanked pay and any bonus.

| Machine | How to read it | First clear | Repeat |
|---|---|---:|---:|
| Twin Sluices | Each number is a tank load. Aim each outlet left or right. Both basins must reach the yellow marks. The outer chutes spill into separate sumps. | 160 CR | 80 CR |
| Sand Scales | Pick bins whose loads total the exact weight on the scale. There are two winning pairs. An overload fails even if the scale passes through the target. | 180 CR | 90 CR |
| Basalt Foundry | Each wheel toggles every numbered gate on its label. Open all three gates before release. Coolant must turn every tile in the three lava trays into basalt. | 200 CR | 100 CR |

Powering the machine opens the east lift. Walk **past** it to try the optional
pressure lock. The numbered pads marked **OK** are the two to hit. Choose one
cable whose numbers match both. The supports withdraw and loose rocks fall onto
the plates. A correct pair adds **65 CR** once per attempt. A miss leaves the
regular reward and both lifts available. Extract to bank credits, record the
clear and save the fastest time. Packed supplies stay at the outpost.

## Generation and validation

Relay Works shares mission loading, the lift, order settlement and records with
the fixed lake and dock missions. Its separate catalogue keeps the old mission
order, prerequisites and published seeds intact. It uses the same fluid and
terrain systems as the thermal plant. The optional chamber is part of each
Works mission. No contract, deep route or fixed map gains a puzzle dependency.

The worker in `StageJob` snapshots the chosen seed. `WorksPlan` draws capacities,
targets, valve connections, supports and cable pairings from a local stream.
The service walk stays level so a new player needs no upgrades or tools.
A protected divider isolates the hazards from this walk. The generator checks
the dry path from spawn through all controls to both exits, shutter and support
geometry, loads, bed capacity and receiver material. It predicts impact at
both plates with the live rubble integrator, including time for the longest
warning. Live credit requires actual landing events in the marked shafts.

The solver enumerates up to 15 nonempty wheel subsets. It rejects impossible
volumes and gate settings before simulating a disposable grid. Water uses a
private seeded drop stream with dynamic collision enabled. Sand uses a fixed
step budget independent of device speed or player settings. The foundry runs
lava and steam before sand and water, as in the live mine. The proof reconciles
water including droplets and boiled volume, all sand, and molten plus frozen
lava. It records the turns, release column, pressure-lock cable, tick count,
measured bed contents and mass totals. The playable grid remains untouched.

The machine must hold the target for 18 consecutive physics ticks within 420
ticks at 60 Hz. A second distinct solution is required for Sand Scales.
The pressure lock has 150 ticks after the cable is pulled. Up to four candidate
layouts are tried. If all fail, the stage loader refuses the map before counting
a run or spending supplies. A witness demonstrates a solution for this engine
version. It does not prove that every sequence of player inputs will succeed.

## Reproduction

Run from the repository root with Godot 4.6.3 on PATH. The report takes a
count per machine and emits one JSON record per layout after the WORKS prefix.
It starts with seeds 4317, 6721 and 8371 respectively and steps by 7919.

```bash
godot --headless --import
godot --headless res://tests/test_runner.tscn -- suite=works
godot --headless res://tests/works_report.tscn -- seeds=64
TEST_TIMEOUT=900 ./tools/run_tests.sh
```

The live tests walk from spawn without teleporting. They enter a seed via the
terminal, exercise synthetic touch, operate both release stations across
attempts, trigger an overload, interrupt a pour, retry, test good and bad
plate pairs, extract and reload the profile. They compare the measured tick
and exact contents to the worker proof. Screenshot fixtures in `tests/shot.gd`
can stage a pour or move the camera to the lock for visual review.

On a phone or handheld, check the seed keyboard, safe area, physical controls,
return from background, repeated retries, audio, frame pacing and update over
the preceding debug build with a backup of the save. Headless checks cannot
measure touch feel or sustained performance on a particular device.
