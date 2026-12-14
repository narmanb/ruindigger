# Building source art

Inputs for `tools/assetgen/gen_buildings.py`, one Retro Diffusion image per
building kind. These are generated source files: don't edit them by hand.

## How they were made (Retro Diffusion API, December 2026)

- **Model:** `rd_core__default`, img2img at strength 0.75.
- **Size:** each image is the plot's size: width = plot cells x 16; height = 80 px
  (molefolk, raiders) or 96 px (lizardfolk).
- **Input:** the procedural drawing of the kind (variant 0), rendered with
  `tools/plotrender/render_plot.tscn`. The same image was the style reference.
- **Picks:** two seeds per kind; the owner chose this approach from three
  styles (option "B").

| File | Plot | Seed |
|---|---|---|
| house.png | molefolk, 4 cells | 2 |
| workshop.png | molefolk, 6 cells | 2 |
| store.png | molefolk, 4 cells | 1 |
| farm.png | molefolk, 5 cells | 1 |
| tavern.png | molefolk, 6 cells | 1 |
| pump.png | molefolk, 2 cells | 1 |
| lift.png | molefolk, 2 cells | 1 |
| terrace.png | lizardfolk, 5 cells, rising to the right | 2 |
| shrine.png | lizardfolk, 4 cells | 1 |
| hatchery.png | lizardfolk, 5 cells | 1 |
| sunstone.png | lizardfolk, 4 cells | 1 |
| totem.png | lizardfolk, 2 cells | 1 |
| shack.png | raiders, 4 cells | 2 |
| tower.png | raiders, 3 cells | 2 |
| loot.png | raiders, 3 cells | 2 |
| forge.png | raiders, 4 cells | 1 |

## Prompts

Each prompt is "<what it is> in an underground mole village / lizardfolk
village (ancient sandstone and jade) / rough raider camp (scrap and rust)",
then a few details taken from the procedural drawing, then: "front view
side-scroller building, detailed pixel art, bold dark outline, cel shaded,
game asset". Examples:

- **house:** a cozy timber-frame cottage with plaster walls between dark
  beams, a rounded shingle roof, a brick chimney, a round amber window, a
  plank door and a flower box.
- **shack:** a rough raider shack of corrugated scrap sheets, with a rusty
  slanted tin roof, riveted patches, a red rag curtain doorway, a rusty sign
  and a hanging oil lamp.

## Variants

The script makes the four plot variants itself. The rule for each kind is in
the script's `KINDS` table:
- roof recolours (house, tavern);
- accent colours (store awning, sunstone crystal);
- mirror images;
- mirror images plus weathering (raider buildings).

The jail bay and the entrance gates are still drawn by
`src/world/settlement_view.gd`: the jail is layered around its captive.
