# Chunk F2 · Mole raiders · Build 53 (0.32.0)

Raider camps (chunk D) are now crewed. This is the second half of chunk F,
after the lizardfolk guards (docs/lizardfolk.md); jail rescues are chunk G (docs/rescues.md).

Raiders share the guard brain with the lizardfolk (`Raider extends
Lizardfolk`, managed by `Garrisons`). Every number comes from
`Balance.GUARD_TUNING[faction]`, so the two factions differ only in tuning and
in the few hooks listed below.

## What the player sees

- **Who:** 3 or 4 club-carrying mole raiders per camp (`RAIDER_CREW_MIN`/`MAX`).
  They are rough cousins of the molefolk: rust-red clothes, iron helmets and
  darker fur. There are two looks, a scrapper and a bruiser.
- **No warning:** if any raider sees you within `RAIDER_WATCH` (7) cells of the
  camp, it shouts and the whole camp comes at once. Sight is
  `RAIDER_SIGHT` (14) cells with a clear line (`Ecosystem.visible`). Stepping
  into the street, drilling a raider or blasting near them also provokes them,
  as with the lizardfolk.
- **Fighting:**
  - Before every swing a raider raises its club for `RAIDER_WINDUP` (0.38 s),
    then swings for `RAIDER_DAMAGE` (10).
  - They chase at `RAIDER_CHASE_SPEED` (74), faster than lizardfolk (64).
  - They have 55 HP, a little less than a lizardfolk.
- **Digging:** during a chase, when the way is blocked:
  - A raider digs through the cells in front of its body, one at a time, in
    `RAIDER_DIG` seconds per cell: 0.7 s for sediment, 0.45 s for rubble.
  - It never digs basalt or anything harder, ore cells, cells next to water
    or lava, or protected or anchored cells (`Mine.enemy_can_dig`).
  - It never digs outside its leash, near a safe spot, or into another
    village (`Garrisons.cell_ok`).
  - Cells break through `Mine.damage_cell` with source `"raider"`, so cave-ins
    and debris behave as usual.
  - It never digs the floor it stands on, and never digs upward.
- **Leash and calm:** raiders roam up to `RAIDER_LEASH` (18) cells past the
  camp and `RAIDER_LEASH_Y` (10) rows above or below it. Once you have been
  outside that area, or at a safe spot, for `RAIDER_CALM` (4 s), they give up
  and walk home. A raider that loses sight of you goes to where it last saw
  you, and holds its ground after `RAIDER_FORGET` (4 s).
- **Safe spots:** the same as the lizardfolk. Raiders never come within
  `LIZARD_SAFE_R` (8) cells of the arrival deck, the main lift, the relay or
  either wing-gate lift. Posts are never placed there.
- **Jail bay:** no raider is posted in the jail bay at the inner end of the
  camp (it is for chunk G).
- **Loot:** a killed raider drops three scrap (`RAIDER_DROPS`), counts as a
  kill, stays dead and unlocks the "Mole Raider" codex page.
- **Blame:** as with the lizardfolk, only the drill and your own charge count
  as your doing. Falling rock, gas, lava, water and creatures do not rouse the
  camp.
- **Debug travel:** Jump to Area lands at a camp's entrance. Unlike the
  lizardfolk, raiders that can see the entrance attack straight away.

## Factions

`Balance.FACTION_HOSTILE`, read through `Factions.hostile(a, b)`:

| Faction    | Hostile to |
|------------|------------|
| lizardfolk | player     |
| raiders    | player     |
| molefolk   | nobody (they hide from fights) |

Garrisons are built for every settlement faction that has an entry in
`GUARD_TUNING` and is hostile to the player.

## Code

- `src/enemies/raider.gd`: `Raider`. It overrides the sprite sheet, weapon
  name, shouts and visuals, and adds digging through the `_blocked()` hook
  that `Lizardfolk._move` calls when it can neither walk nor step up.
- `src/enemies/lizardfolk.gd`: reads its tuning from `T`
  (`Balance.GUARD_TUNING[faction]`). The hooks are `_sheet`, `_weapon`,
  `_burst_color` and `_blocked`.
- `src/world/garrisons.gd`: works per faction. With `alarm_on_sight` there is
  no hiss: the spotter calls `provoke`. `cell_ok` keeps raiders inside the
  leash, out of safe spots and out of other villages.
- `tools/assetgen/gen_raiders.py`: lays out the Retro Diffusion source art in
  `tools/assetgen/source/raiders/` (scrapper and bruiser; see its README). There are 20 columns:
  - idle (8 frames);
  - walk (8 frames);
  - windup;
  - swing;
  - hurt;
  - stun.

  The output is `assets/gen/raider.png`, with 48x32 frames and two rows.

## Tests

`./tools/run_tests.sh` runs the `raiders` suite (tests/raiders.gd):

- **Faction table and tuning differences.**
- **Audit over 40 seeds:**
  - crew sizes;
  - no posts in the jail bay;
  - no posts near safe spots;
  - posts are deterministic.
- **Live camp:**
  - a sighting rouses the whole crew with no warning;
  - the windup comes before the swing, and one swing does one swing's damage;
  - raiders stay inside the leash;
  - a drill kill gives scrap, a kill and the codex page;
  - they calm down at the arrival deck and never enter its safe zone;
  - they go home;
  - they sleep far off-screen;
  - leaving and coming back keeps the same crew;
  - harm you didn't cause is not blamed on you.
- **Live dig:**
  - a basalt plug stops them;
  - a sediment plug gets dug through, and the raider comes after you;
  - nothing is diggable outside the leash, near safe spots or in other
    villages;
  - molefolk are never enemies.
- **Dives without a camp have no raiders.**

## Not done (yet)

- Final raider art (RD pass, like the lizardfolk and molefolk).
- Thrown scrap, a ranged attack.
- Climbing and digging upward. A raider below you can't reach you.
- Wildlife still wanders into villages.
