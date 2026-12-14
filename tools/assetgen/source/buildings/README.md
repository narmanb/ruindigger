# Building source art

Inputs for `tools/assetgen/gen_buildings.py`, one Retro Diffusion image per
building kind. These are generated source files: don't edit them by hand.

| File | Plot | How it was made |
|---|---|---|
| `house.png` | molefolk house, 4 cells x 80 px | `rd_core__default` 64x80, img2img at strength 0.75, seed 2, from the procedural house (variant 0), with that same image as the reference |
| `shack.png` | raider shack, 4 cells x 80 px | `rd_core__default` 64x80, img2img at strength 0.75, seed 2, from the procedural shack (variant 0), with that same image as the reference |

Prompts (December 2026):
- house: cozy timber-frame cottage in an underground mole village, plaster
  walls between dark wooden beams, rounded shingle roof, brick chimney, round
  glowing amber window, plank door with brass knob, flower box, front view
  side-scroller building, detailed pixel art, bold dark outline, cel shaded.
- shack: rough raider shack of corrugated scrap metal sheets, rusty slanted tin
  roof, riveted patches and bolts, red rag curtain doorway, rusty sign, hanging
  oil lamp, crude and dirty, front view side-scroller building, detailed pixel
  art, bold dark outline, cel shaded.

The script makes the four plot variants itself: roof recolours for the house,
flips and weathering for the shack. Every other kind is still drawn by
`src/world/settlement_view.gd`.
