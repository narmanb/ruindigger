# Chunk B · Seeded settlement selection

This is an opt-in planning tool. Build 46 stays playable. No runtime path calls this code. A plan contains proposed locations, with no change to terrain, residents, saves, minimap or travel.

## Using the planner

On the generation worker with a finished, valid V5 contract mine, call the following before discarding the generator. The two scripts can be preloaded as Scan and Plan. Do not send a generator or scanner across the worker boundary.

```gdscript
var candidates := Scan.new().scan(gen).sites
var plan := Plan.choose(gen.data.seed, gen.contract.id, candidates)
```

The result contains target, shortfall and sites. Each site has a zone ID, a Rect2i footprint including its retained floor, a Vector2i mouth in existing air and a faction string. Plan.bounds encloses the room with a one-cell margin and extends through the entire entrance. Coordinates start at zero. All values round-trip through Godot binary Variant serialization without object support.

## Experimental rules

- The V5 scanner uses the [A feasibility checks](settlement-feasibility.md). Only ore-free 12×7 and 18×10 plots with ore-free access qualify. The A report still measures 24×12. Older mine versions return no candidates. Deep stages, missions, practice and authored maps have no caller.
- Balance.SETTLEMENT_ZONES allows Dustworks, Spore Veins, Drowned Aqueducts and Crystal Hollows. Exclude Forgotten Engine and First Civilization for all three factions.
- Use the mine seed XOR 0x73697465 XOR the contract ID hash in a private Godot RNG. Keep candidate order stable by zone, size, y and x. Changing order, engine RNG or eligibility may change planned sites. This does not define a save format.
- Target one or two with equal probability. For each slot choose uniformly among remaining eligible zones, then uniformly among that zone's eligible origins across both sizes. This favors compact sites because more origins fit. Choose a faction uniformly without replacement from molefolk, lizardfolk and raiders.
- At most two linear passes. Require different zones and a gap of at least 12 cells in either axis between the buffered rectangles including approaches. Keep the first draw even if it rules out a second. Shortfall is the missing count, including when no site fits. Never move ore or repair a mine to force a match.

## Reproduction

Use Godot 4.6.3 and a separate data directory per run.

```bash
export XDG_DATA_HOME="$(mktemp -d)"
timeout 420 godot --headless --import
timeout 600 godot --headless res://tests/settlement_selection.tscn -- out=/tmp/sites.csv > /tmp/selection.log 2>&1
grep -E '^(PLAN|SELECTION|SETTLEMENT_REPORT_OK)' /tmp/selection.log
```

The CSV is the original A diagnostic matrix. SITE lines give seed, contract, faction, zone ID, x, y, width, height, mouth x and mouth y. PLAN lines give seed, contract, target, shortfall and sorted factions. The checkpoint's evidence directory contains a readable plans.csv and an independent Python checker. Run `python3 check.py` there.

The test compares repeated draws, unchanged inputs, serialization, candidate membership, spacing, exclusions, shortages, all four zones and generation fingerprints including seven RNG states. Synthetic pools cover forbidden zones, distant sites in one zone and close entrances in separate zones. The sample spans nine related sets of contract variants. It cannot establish final population frequencies or demonstrate post-carve safety.

## Observed plans

The 36 cases produced 55 planned sites. Seventeen dives had one and 19 had two. Sixteen requested one. Of 20 requesting two, seed 1000 on gas had eligible sites only in Dustworks and returned a single raider camp. This was the only shortfall. All 432 diagnostic rows and 36 fingerprints matched the A baseline.

| Outcome | Dives | Example seed | Contract |
|---|---:|---:|---|
| Molefolk | 4 | 315187 | rich |
| Lizardfolk | 5 | 21 | survey |
| Raiders | 8 | 8919 | gas |
| Molefolk and lizardfolk | 7 | 21 | rich |
| Molefolk and raiders | 6 | 105729 | survey |
| Lizardfolk and raiders | 6 | 7 | survey |

Dustworks received 21 sites, Spore Veins 19, Drowned Aqueducts 7 and Crystal Hollows 8. Only three plots were 18×10. A useful first compact prototype case is 24757 survey. For a medium example use 16838 quiet in Spore Veins. These are planning fixtures. They cannot be visited as towns in the current game.

Before live integration, decide how to preserve V5 replay and when to reserve a site. The final-mine scanner depends on finished claims and routes. Moving it earlier without equivalent validation would change those assumptions. Revalidate the footprint, approach and lift escape after any terrain edits. Measure scanner cost before enabling it during loading.
