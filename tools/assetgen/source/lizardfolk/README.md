# Lizardfolk source art

Inputs for `tools/assetgen/gen_lizardfolk.py`. These files are generated
source art: don't edit them by hand. Regenerate them, or change what the
script does with them.

| File | Size | What |
|---|---|---|
| `rd_still.png` | 48x32 | Base pose, facing right |
| `rd_idle.png` | 4x2 grid of 48x48 | Idle loop, 8 frames |
| `rd_walk.png` | 4x2 grid of 48x48 | Walk loop, 8 frames |
| `rd_windup.png` | 50x28 | Attack keyframe: spear drawn back, two hands |
| `rd_thrust.png` | 58x28 | Attack keyframe: lunging two-handed thrust |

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

5. **`rd_windup.png` and `rd_thrust.png`.** RD's attack animations didn't
   read as a real stab: one was a poke, and the custom action swung the spear
   around. So the attack is built from two still keyframes instead. Each was
   made with `rd_core__default`, with the fixed still as the reference.
   - First a rough pose sketch, made from the sprite, went through img2img at
     strength 0.6, 32 px tall.
   - The chosen thrust then went through again at 28 px tall, strength 0.45,
     seed 12, so the crouch matches the standing guard's scale.
   - The windup came from a new sketch (spear pulled back at chest height),
     strength 0.6, seed 12.
   - Prompts: "lunging forward and thrusting a long spear with both hands,
     both arms extended forward on the shaft, body leaning hard into the
     stab" and "coiled to stab, both hands gripping a long spear pulled back
     at chest height ...". Both end with the same character and style
     description.

The owner asked for two fixes: a slightly shorter tail and the original
yellow eye. `fix_still()` in the script applies both. The keyframes came back
a brighter green, so `snap()` maps them onto the colours the guard already
uses. Each colour family (red, green, warm, neutral) snaps only to its own
colours. `WINDUP_X` and `THRUST_X` place the keyframes so that the attack
lunges forward.
