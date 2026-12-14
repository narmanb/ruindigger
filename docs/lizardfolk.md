# Chunk F1 · Lizardfolk guards · Build 50 (0.31.0)

Lizardfolk terrace villages (chunk D) are now guarded. This is the first half
of chunk F; mole raiders are F2, and jail rescues are chunk G.

## What the player sees

- **Who:** 2 or 3 spear-carrying lizardfolk per terrace village. Bigger
  villages get more (`LIZARD_GUARDS_MIN`/`MAX`). There are two looks: jade
  scales with a red crest, and ochre scales with a teal crest.
- **Warning:** within `LIZARD_WARN` (5) cells of the village, or standing in
  its gateway, guards turn to face you. The nearest one hisses ("Keep out!")
  every `LIZARD_HISS_CD` seconds. Nothing happens unless you go further.
- **Provoked:** the whole village fights if you do any of these:
  - step into the street (past the two gateway columns);
  - drill a guard;
  - hit one with your own charge;
  - drill or blast inside the village while you're nearby.
- **Fighting:**
  - Guards walk up to you. Before every jab a guard draws its spear back
    for `LIZARD_WINDUP` (0.45 s), then jabs for `LIZARD_DAMAGE` (14).
  - Guards queue behind each other rather than overlap.
  - They step up one-cell ledges, but can't climb or dig.
  - They have 70 HP: about a second of drilling.
- **Target loss:** a guard goes to where it last saw you. If it hasn't seen
  you for `LIZARD_FORGET` (3 s), it stops and holds its ground.
- **Leash and calm:**
  - Guards never go more than `LIZARD_LEASH` (10) cells past the village.
  - Once you have been outside the leash area for `LIZARD_CALM` (3 s), the
    village calms down and the guards walk home.
  - Sheltering at a safe spot also counts as leaving (see Safe spots below).
- **Safe spots:** guards never step within `LIZARD_SAFE_R` (8) cells of:
  - the arrival deck;
  - the main lift;
  - the relay;
  - either wing-gate lift.

  Posts are never placed there either. This matters: on some seeds (e.g.
  Standard Survey 1, 10, 40) a Dustworks village sits only 14–20 cells from
  the arrival deck.
- **What counts as your fault:**
  - Only the drill and your own charge, the same rule as the molefolk.
  - Falling rock, floating debris, gas, lava, steam, water and creatures
    never provoke the village, even when you are standing nearby.
- **Killing a guard:**
  - Drops two scrap and a copper (`LIZARD_DROPS`).
  - Counts as a kill (terrain kills too).
  - Opens a Lizardfolk codex page.
  - The guard stays dead for the rest of the run.
- **Off-screen:**
  - Guards more than `LIZARD_AWAKE` (34) cells from you keep still.
  - A calm guard that strayed is put back at its post while you're away.
    If its post has been dug out, it stays where it is.
- **Debug travel:** Jump to Area takes you to a hostile village's gateway
  (or just outside it), so you arrive to a warning, not a fight.

## Code

- `src/enemies/lizardfolk.gd` (`Lizardfolk`): one guard. It is in
  `mine.enemies`, so drills, blasts, rubble, gas, lava, steam, props, cryo and
  valves already affect it. It implements `hit_rect`, `hit`, `stun`,
  `crushed` and `hear`. States are POST, PACE, CHASE, WARN, WINDUP, JAB,
  RETURN, STUNNED and DEAD; CHASE shares its value with the crawler's, so
  hints wait during a fight.
- `src/world/garrisons.gd` (`Garrisons`): village state. It holds:
  - the territory, warn zone, leash and safe spots;
  - whether the village is provoked or warning;
  - hiss cooldowns and the deliberate-harm rule;
  - guard spacing.

  `Garrisons.posts_for(data, v, site)` is pure. It picks the post columns
  from the village's plots, using a private seeded rng, so audits can
  recompute posts without a live mine.
- `src/world/factions.gd` (`Factions.hostile(a, b)`) reads
  `Balance.FACTION_HOSTILE`. For now that is lizardfolk → player; F2 adds the
  raiders.
- `Settlements.gate_left`, `gate_cols` and `territory` describe a village's
  entrance and street.
- `AreaJump.site_floor` tries the gateway and approach first for hostile
  villages.
- Art: `tools/assetgen/gen_lizardfolk.py` → `assets/gen/lizardfolk.png`
  (24 frames × 2 looks, 64×48: idle ×8, walk ×8, hiss, windup ×2, jab ×2,
  recover, hurt, stun). The source art is Retro Diffusion output kept in
  `tools/assetgen/source/lizardfolk/` (see its README): the base still, the
  idle and walk loops, and two attack keyframes (two-handed windup and
  lunging thrust). The script:
  - trims the tail and restores the yellow eye;
  - snaps the keyframes to the guard's colours;
  - lays out the attack as windup ×2, jab ×2 and recover, with the lunge done
    by offsets;
  - draws the hiss, hurt and stun frames from the still;
  - recolours everything for the ochre look.
  `Lizardfolk.SPR_*` and `F_*` constants describe the layout. The guards use `src/fx/flash_unlit.gdshader`:
  the hit flash, drawn unlit like the village art.
- Tuning is in `LIZARD_*` in `src/autoload/balance.gd`.
- Generation is untouched: guards are created at runtime from the village
  data, with their own rng. V7 seeds produce exactly the same mines as in
  build 49.

## Tests

The new `tests/lizardfolk.gd` suite (`lizardfolk`, in `run_tests.sh`) has 55
checks:

- **Post audit, 24 seeds:** every lizardfolk village gets 2–3 posts, and
  each post is:
  - on the floor, inside the village, at least 3 cells from the entrance;
  - spaced from the other posts;
  - outside every safe spot;
  - the same every time for a seed.
- **Live, Standard Survey 1 (Dustworks, entrance on the right, near the
  arrival deck) and 8 (Spore Veins, entrance on the left):**
  - guards start at their posts, as enemies;
  - travel lands at the entrance, and the gateway gives a hiss with no harm;
  - stepping inside provokes the village;
  - a spear wind-up comes before the jab, and one jab does one jab's damage;
  - guards never leave the leash band;
  - drilling a guard to death gives a kill, the loot and the codex page;
  - sheltering at the arrival deck calms the village within 3.5 s, even
    where the deck lies inside the leash area;
  - guards never enter the deck's safe zone, and walk back to their posts;
  - harm from gas while you're away is not blamed on you;
  - guards stay within the cap;
  - leaving and coming back keeps the same guards, and the dead stay dead;
  - a guard whose floor is blasted away drops into the pit and stays there;
  - drilling a calm guard provokes the village.
- **No guards:** none in a molefolk-only dive (seed 22), and none in a V6
  workshop dive (seed 7).

`tests/settlement_live.gd` now floods the gateway and approach too when it
checks that travel refuses a flooded hostile village.

Across 125 Standard Survey seeds, 52 lizardfolk villages got 33 × 2 and
19 × 3 guards. None lost a post to a safe spot.

## Results (this checkpoint)

- `run_tests.sh`: all 24 suites pass with 8,591 checks, 0 failures and no
  script errors.
- Generation is unchanged, so the 125-seed generation sweep from build 48
  still applies.

## Not done / open

- Wildlife still wanders into villages: a spore pod drifted into the seed 8
  terraces during a screenshot. Guards ignore creatures, and creatures
  ignore guards. Keeping wildlife out, or letting guards spear it, could
  come with F2.
- Guards cannot climb, so a digger standing on a ledge above them is safe.
  That is deliberate (a fair escape) but may need tuning after play.
- No Android device test and no APK yet.
