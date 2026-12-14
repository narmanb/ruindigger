# Chunk G · Jail rescues · Build 54 (0.33.0)

Some raider camps hold a molefolk captive in the jail bay at the inner end of
the camp. Everything here happens at runtime. The generator is unchanged, so
there is no new carving, no new generation stream and no change to fairness
sweeps.

## What the player sees

- **Which camps:** each raider camp has a `RESCUE_CHANCE` (60%) chance of a
  captive. The choice comes from `hash(seed, camp index)`
  (`Rescues.has_captive`) and never from a generation stream, so it is the
  same every time for a seed. Camps without a captive keep the jail with its
  door hanging open.
- **Captive:** a molefolk behind bars, with a gold padlock on the camp side
  of the door. It calls for help ("Get me out!") when you come within
  `RESCUE_CALL_R` (9) cells. Like the residents, it is peaceful, can't be
  killed, is never an enemy and never counts as a kill.
- **Freeing it:**
  - Drill the padlock from the street. It needs `RESCUE_LOCK_HP` (120) drill
    damage, about 1.6 s with the starting drill. No upgrade is needed: the
    jail is on the camp's flat street floor.
  - Blasts don't break the lock.
  - Drilling iron is loud. If raiders are still in the camp, they hear it
    and come for you (`Garrisons.heard`).
- **Stages** (`Game.run["captives"]`, camp index → stage):
  1. **captive:** locked in its cell.
  2. **released:** the lock is broken and the door swings open. The captive
     thanks you, then waits in its cell while the camp is hunting you (aggro
     with someone left). Once the camp is quiet, it walks to just outside the
     camp entrance.
  3. **rescued:** it is out. It burrows away and leaves `RESCUE_REWARD` as
     pickups (two copper and a cobalt), `Game.run["rescues"]` goes up by one,
     and the results screen shows "Rescued N".
- **Burrowing out:** if the freed captive makes no progress for
  `RESCUE_STUCK` (2.5 s), or is standing in water, it burrows out where it
  is. That covers a blocked street, a blasted jail floor (it drops into the
  pit and digs out from there) and flooding. Molefolk dig, so it never gets
  stuck for good.
- **Off-screen:** a freed captive more than `RAIDER_AWAKE` (40) cells from
  you completes its escape at once.
- **Paid once:** the reward is paid only when the stage moves from released
  to rescued, and only once per camp per run.
  - Drilling the broken lock again does nothing.
  - Leaving and coming back does not reset anything.
  - A rebuilt scene reads the stages from `Game.run`.
- **Ending the run:** if the run ends while the captive is released but not
  yet out, nothing is paid. The next run starts with the captive locked up
  again. Rescues are local to the run.
- **Rewards are provisional** and need the owner's approval.

## Code

- `src/world/rescues.gd`: `Rescues`. It is built after `Garrisons` in
  `Mine._ready`. It picks the camps, holds the padlock HP, takes drill
  contact (`Mine.drill_enemies` → `Rescues.drilled`), runs the stages and
  pays the reward. Its `JailDoor` inner class draws the bars and door in
  front of the captive.
- `src/world/captive.gd`: `Captive`. It uses the molefolk sprite sheet, with
  three outfits picked by seed. States: HELD, THANKS, WAIT, ESCAPE, BURROW
  and GONE. Movement is grid-based: gravity, one-cell steps, no climbing.
  `exit_kind` is "walked", "dug" or "away".
- `src/world/settlement_view.gd`: with `captive` set, `_raider_jail` draws
  only the cage, and `jail_bars()` (shared with `JailDoor`) draws the bars
  and the shut or open door.
- Results: `Game.end_run` puts `rescues` in `last_result`, and
  `results_screen.gd` shows it when it is above zero.
- `tests/shot.gd`: `rescue=N` clears the crews and frees every captive at
  frame N, for screenshots.

## Tests

`./tools/run_tests.sh` runs the `rescues` suite (tests/rescues.gd):

- **Audit over 40 seeds:**
  - only raider camps hold captives;
  - only some of them do;
  - the choice is the same every time.
- **Live rescue:**
  - the captive is in the jail and is not an enemy;
  - it calls for help;
  - a blast doesn't break the lock;
  - drilling breaks it in about the expected time and rouses the camp;
  - nothing is paid on release;
  - the captive waits while it is hunted;
  - drilling the broken lock again changes nothing;
  - it walks out and the reward is paid once;
  - leaving and coming back, or rebuilding the scene, doesn't reset or repay.
- **Blocked street, blasted jail floor (the captive drops into the pit) and
  flooded cell:** the lock can still be drilled, and the captive burrows out
  ("dug") and pays once.
- **Off-screen:** the captive completes its escape ("away").
- **Ending the run mid-rescue:** nothing is paid, and a new run starts locked.
- **A camp without a captive:** no lock, and the jail door is drawn open.

## Not done (yet)

- The final reward (currently ore pickups) and any lasting reputation.
- Raiders ignore captives. They don't chase or recapture a freed one.
- The captive has its own prisoner sprites (row 4 of molefolk.png): ragged, hatless, shackled.
