# Settlement extras source art

Inputs for `tools/assetgen/gen_settlement_extras.py`: the raider jail cell and the three
entrance gates. Generated source files: don't edit by hand.

- Inputs were rendered with `tools/plotrender/render_plot.tscn` (`kind=gate` or `kind=jail captive=1`).
- Gates: `rd_core__default` img2img at strength 0.65, `remove_bg`. Picks: raiders seed 1,
  molefolk seed 1, lizardfolk seed 2. Gates are 32 px wide; lizardfolk are 96 tall, the others 80.
- Jail: strength 0.55, seed 3, no `remove_bg`, then the render's own alpha is applied so the
  cell fills the bay exactly (64x80). It is the back of the cell only; the bars, door and
  padlock are still drawn in code (`SettlementView.jail_bars`) so the rescue door can swing.
