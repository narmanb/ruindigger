# Molefolk source art

Inputs for `tools/assetgen/gen_molefolk.py`. These files are generated
source art: don't edit them by hand. Regenerate them, or change what the
script does with them.

Each outfit (`miner`, `trader`, `builder`, and `prisoner` for the raider-camp
captive) has five files:

| File | Size | What |
|---|---|---|
| `<outfit>_still.png` | 34x28 | Base design, facing right |
| `<outfit>_idle.png` | 4x2 grid of 48x48 | Idle loop, 8 frames |
| `<outfit>_walk.png` | 4x2 grid of 48x48 | Walk loop, 8 frames |
| `<outfit>_wave.png` | 34x28 | Greeting keyframe |
| `<outfit>_flinch.png` | 34x28 | Flinch keyframe |

## How they were made (Retro Diffusion API, December 2026)

1. **Miner design.** `rd_core__default` at 32x32, img2img at strength 0.6
   from the old hand-drawn miner, with the lizardfolk still as the style
   reference. The owner picked try "a2" (seed 2).
2. **Miner at 28 px with the drill.** a2 was shrunk to 28 px and the old
   drill was pasted into its paw. It then went through `rd_core__default`
   at 34x28, strength 0.5, seed 1, with a2 as the reference.
3. **Trader and builder.** `rd_core__default` at 34x28, img2img at strength
   0.65 from the old hand-drawn outfits, with the miner as the reference so
   all three are the same species. The owner picked trader seed 2 and
   builder seed 1.
4. **Idle and walk.** `rd_advanced_animation__idle` and `__walking`,
   8 frames each, `return_spritesheet: true`. The input was each still on
   a 48x48 canvas, feet on row 47 and centred on x=18.
5. **Wave and flinch.** `rd_core__default` at 34x28, img2img at strength
   0.55 from the still, with the still as the reference, seed 3. The
   prompts describe the pose: one paw waving above the head, or flinching
   with the paws up. The flinch drops the tool for the miner and builder;
   it only shows for a moment.

The script snaps the keyframes to each outfit's own colours and draws the
burrow frame itself.
6. **Prisoner (chunk G captive).** The miner still with its hat turned to
   fur, the drill removed and the overalls turned to sackcloth (by script),
   then `rd_core__default` at 34x28, img2img at strength 0.65, seed 2, with
   the miner still as the reference. Prompt: a ragged mole prisoner with a
   bare scruffy head, torn sackcloth tunic, rope belt and an iron shackle with
   a short broken chain on one ankle. Idle, walk, wave and flinch were made
   the same way as the other outfits. The wave is both paws up, calling for
   help; the flinch is cowering.
