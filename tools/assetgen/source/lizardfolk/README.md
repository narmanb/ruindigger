# Lizardfolk source art

Inputs for `tools/assetgen/gen_lizardfolk.py`. These files are generated
source art: don't edit them by hand. Regenerate them, or change what the
script does with them.

| File | Size | What |
|---|---|---|
| `rd_still.png` | 48x32 | Base pose, facing right |
| `rd_idle.png` | 4x2 grid of 48x48 | Idle loop, 8 frames |
| `rd_walk.png` | 4x2 grid of 48x48 | Walk loop, 8 frames |

In the 48x48 frames the still sits at y=16.

## How they were made (Retro Diffusion API, December 2026)

1. **Design.** `rd_core__default` at 32x32, with an earlier lizardfolk
   draft as a reference image. That design has no tail.
2. **Tail.** A tail was added by script, in the sprite's own colours.
3. **`rd_still.png`.** `rd_core__default` at 48x32, img2img at strength 0.3
   from the tailed design, with the tailless design as the reference. Prompt:
   "menacing hostile lizardfolk spear guard, scowling, angry narrowed red
   eyes, heavy brow, bared teeth, thick tail, bold dark outline, cel shaded,
   green scales, cream belly, leather loincloth, red crest, side view facing
   right, game sprite".
4. **`rd_idle.png` and `rd_walk.png`.** `rd_advanced_animation__idle` and
   `__walking`, 8 frames each, `return_spritesheet: true`. The input was the
   still after the fixes below, padded to 48x48.

The owner asked for two fixes: a slightly shorter tail and the original
yellow eye. `fix_still()` in the script applies both. The RD attack
animations didn't read as a real stab, so the script builds the attack
frames itself.
