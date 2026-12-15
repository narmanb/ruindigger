# Outpost source art

Inputs for `tools/assetgen/gen_outpost.py`: one Retro Diffusion image per station.
Generated source files: don't edit by hand.

- **Model:** `rd_core__default`, img2img at strength 0.65, `remove_bg`.
- **Input:** a plain code-drawn blueprint of each station's silhouette (different
  shape and size per station), with the first approved terminal as style reference.
- Seeds: missions 1, upgrades 2, contracts 1, supply 2. Demolitions was redesigned (dynamite, timer, plunger) at strength 0.7, seed 1. The screens and lamps are animated in code (src/world/outpost.gd).
