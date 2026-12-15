# Raider source art

Inputs for `tools/assetgen/gen_raiders.py`. Generated source files: don't edit by hand.
Rows: scrapper (drill gun) and bruiser (sledgehammer). 48x32 frames facing right.

| File | What |
|---|---|
| `<row>_still.png` | 48x32 design |
| `<row>_idle.png`, `<row>_walk.png` | 4x2 grids of 48x48 frames (8 each); feet on row 47, cropped to the bottom 32 rows |
| `<row>_windup.png`, `<row>_swing.png`, `<row>_hurt.png` | 48x32 keyframes |

## How they were made (Retro Diffusion API, December 2026)

1. **Still.** `rd_core__default`, img2img at strength 0.45 (scrapper) / 0.5 (bruiser) from the
   old recoloured-molefolk placeholder frame (idle 0), with that frame as reference. Seed 5.
   Prompt: "pixel art mole raider bandit, scruffy dark brown fur, spiked rusty iron helmet,
   torn rust-red patched overalls, scarred snout, ..., side view facing right, chunky pixel
   shading, bold dark outline, game sprite" (bruiser: bucket helmet, scrap-metal chest plate,
   rusty sledgehammer).
2. **Idle and walk.** `rd_advanced_animation__idle` and `__walking`, 48x48 input (the still
   padded, at y=16), `return_spritesheet: true`. About $0.14 each.
3. **Windup and swing.** `rd_core__default`, img2img of the still at strength 0.7 with a pose
   prompt: scrapper windup seed 11 ("raising his drill gun high above his head like a club"),
   scrapper swing seed 1 (drill gun thrust; the windup prompt of 0.7, "drawing the drill back"),
   bruiser windup seed 2 ("raising a big rusty sledgehammer high above his head"), bruiser swing
   seed 12 ("smashing the sledgehammer down in front of him").
4. **Hurt.** img2img of the old placeholder flinch frame at strength 0.5, seed 1, with the
   still as reference.
5. **Stun.** Not from RD: the still with stars drawn over it (`stun()` in the script).
