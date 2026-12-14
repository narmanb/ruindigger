# Chunk E · Molefolk residents · Build 49 (0.30.0)

Molefolk villages from chunk D now have people living in them. Lizardfolk
terraces and raider camps are still empty; hostile factions are chunk F and
jail rescues are chunk G.

## What the player sees

- Each molefolk village has one resident per cottage, up to
  `MOLEFOLK_RESIDENTS_MAX` (3). There are three looks: a miner with a hard hat
  and lamp, a trader with a satchel, and a builder with a tool belt. The
  sprites come from `tools/assetgen/gen_molefolk.py` → `assets/gen/molefolk.png`
  (19 frames × 3 looks, 48×32: idle ×8, walk ×8, wave, flinch, burrow). The
  source art is Retro Diffusion output in `tools/assetgen/source/molefolk/`
  (see its README), drawn from the concept sheet in
  `docs/concepts/molefolk.png`. Only the miner carries a drill; the trader has
  a lantern and the builder a hammer.
- Residents stroll between the doors of their village, sometimes step inside
  for a few seconds, and greet the digger when it comes close ("Hello,
  digger!", "Nice helmet!"). They wait when the digger blocks their way and
  turn back if it keeps standing there.
- Residents are not wildlife. They are not in `mine.enemies`, do no damage,
  never count as kills and cannot die in E.

## Grievances

Only the player's own deliberate actions count against them:

| Event | Result |
|---|---|
| Drill contact (`Mine.drill_enemies`) | Grievance +1, the resident flinches, says "Ow!" and runs home to hide for `MOLEFOLK_HIDE_TIME` (12 s) |
| Player's own charge (`Mine.explode`, cause `"charge"`) | Same as a drill hit |
| Any other blast (creatures, gas, terrain) | No blame. Residents within range take cover |
| Creature inside the village (bounds grown by `MOLEFOLK_THREAT_MARGIN`) | No blame. Everyone hides and stays in until it leaves |
| Flood, lava, gas, steam, lost floor | No blame. The resident burrows home and resurfaces at its door once the door is dry and safe |

- The first hit shows a one-time hint that the molefolk are peaceful.
- At `MOLEFOLK_ALARM_AT` (3) grievances the whole village shuts itself in
  ("The molefolk shut themselves in. Give them time.").
- Grievances fade by 1 per `MOLEFOLK_FORGIVE_S` (45 s). At 0 the alarm lifts
  and residents come back out. While a village has any grievance, its
  residents do not greet the player.
- All relationship state is **run-local** (in `Residents`, not saved). It
  should stay that way until the owner decides on persistence.

## Code

- `src/world/residents.gd` (`Residents`): built once per mine scene from
  `Settlements.sites(data)`, so leaving and coming back never duplicates
  anyone. Owns grievances, alarms and creature threats per village.
- `src/world/molefolk.gd` (`Molefolk`): one resident's state machine (IDLE,
  WALK, INSIDE, GREET, FLINCH, FLEE, HIDE, FALL, BURROW). Residents more than
  `MOLEFOLK_AWAKE` (30) cells from the player keep still unless displaced.
  Each resident's RNG is seeded from (seed, village, resident). None of the
  generator streams are touched, so seeds replay exactly as in build 48.
- Hooks in `src/world/mine.gd`: `drill_enemies` → `residents.drilled`, and
  `explode` → `residents.blasted` after debris.
- Tuning lives under `MOLEFOLK_*` in `src/autoload/balance.gd`.

## Tests

`tests/residents.gd` (suite `residents`, in `run_tests.sh`) covers Standard
Survey seed 8 (second village) and seed 22 (first village, entered from the
right):

- One resident per house, capped, separate from enemies.
- Debug travel to the village; residents walk on their own, stay on the street
  and greet the player.
- A drill hit gives a grievance and a flinch but no kill; the victim hides.
- Three grievances raise the alarm and everyone goes in; the alarm lifts
  after forgiveness and residents return.
- A displaced resident burrows home.
- A creature parked in the street is noticed without blame. Everyone hides
  and stays hidden while it is there, then comes back out after it leaves.
- Leaving the village and travelling back keeps the same residents.
- Lizardfolk/raider-only dives (seed 1) and V6 workshops (seed 7) have no
  residents.

## Results (this checkpoint)

- `run_tests.sh`: 23 suites, 8,536 passing checks, no script errors. In the
  full run, one fun-suite check failed once: "missions: playing the dry dock,
  walking it takes at most a hop or two" counted 3 hops. It is a sand-pile
  timing check in a mission, where no villages or residents exist. A rerun of
  the fun suite passed 433/433.
- `residents` suite: 52/52.
- Generation is unchanged from build 48: residents use their own RNG and never
  touch terrain.

## Not done / open

- Wildlife can still walk into villages. Residents now hide from it, but
  nothing keeps creatures out or makes them avoid villages.
- Residents have no trade, quests or rewards yet.
- Nothing was tested on an Android device and no APK was exported.
