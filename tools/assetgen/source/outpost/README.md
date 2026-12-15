# Outpost source art

Inputs for `tools/assetgen/gen_outpost.py`: one Retro Diffusion image per station.
Generated source files: don't edit by hand.

- **Model:** `rd_core__default`, img2img at strength 0.65, `remove_bg`.
- **Input:** a plain code-drawn blueprint of each station's silhouette (different
  shape and size per station), with the first approved terminal as style reference.
- Seeds: missions 1, upgrades 2, contracts 1, supply 2. Demolitions was redesigned (dynamite, timer, plunger) at strength 0.7, seed 1. The screens and lamps are animated in code (src/world/outpost.gd).

## Building front and lift (0.34.4)

Blueprints come from `tools/assetgen/blueprints/outpost_blueprints.py`. Small pieces
(window, sign, louvre, door, vent) were redrawn at strength 0.3 with the prompt "exactly
the same layout and shapes, add detailed pixel shading...", the wall tile, roof edge and
foundation strip at 0.3 without `remove_bg`. Whole-wall "bays" at 0.5-0.7 did not work
(RD shrinks the building and tiles don't match), hence the pieces. Headframe seed 1 and
cage seed 2 were used as drawn at 0.7; `gen_outpost.py` clears the purple RD put between
the headframe's braces. The sign text is drawn in code.

## Interior (0.34.5)

`wall_tile.png` (96x160) and `floor_tile.png` (96x48): blueprints `int_wall` and `int_floor`
in the blueprints script, redrawn at strength 0.18, seed 2, no `remove_bg`, prompt "seamless
repeating tile, edge to edge with no border or frame". Strength 0.3 added borders that
showed as seams. The ceiling, girders, pipes and cables are still drawn in code.

## Ceiling and machinery (0.34.6)

`ceiling_tile.png` (96x16, strength 0.18, seed 2, no `remove_bg`) and `ceil_girder.png` (0.35).
Machines `gen_generator`, `gen_tank`, `gen_breaker` (seed 1) and `gen_manifold` (seed 2): blueprints
`m_*` redrawn at 0.65 with a terminal as style reference. RD shrinks them a little inside the frame.
Smoke, steam and lamp blinks are drawn in code (`_animate` in outpost.gd). The ceiling pipe run and
cables are still code-drawn (an RD pipe strip came out incomplete).

## Yard props (0.34.8)

`yard_*` (crate, barrel, pipes, sign, cache, lamp, cart): blueprints `y_*`, strength 0.6 with a
terminal as style reference. Picks: crate 1, barrel 1, pipes 1, sign 1, cache 2, lamp 1, cart 2.
The lamp's lantern is part of the art; the game adds only the light and glow at its position.
