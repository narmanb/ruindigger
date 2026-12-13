class_name RockPractice
extends RefCounted
## A short, repeatable exercise with the normal player, drill, bolts and hazards.
## The two thin spans are identical so one can be pinned as a control.
const FIRST := Vector2i(29, 24)
const SECOND := Vector2i(40, 24)
const TUNNEL := Vector2i(51, 24)


static func generate() -> Dictionary:
	var g := TerrainGrid.new(80, 48)
	for y in g.h:
		for x in g.w:
			g.put(x, y, Cell.BEDROCK)
	for y in range(FIRST.y - 5, FIRST.y + 3):
		for x in range(FIRST.x - 7, TUNNEL.x + 8):
			g.put(x, y, Cell.AIR)
			g.set_flag(x, y, Cell.F_DUG)
	for c: Vector2i in [FIRST, SECOND, TUNNEL]:
		for dx in range(-4, 5):
			var edge := absi(dx) == 4
			g.put(c.x + dx, c.y, Cell.ALLOY if edge else Cell.SOFT, Cell.ORE_COPPER if dx == 0 else 0)
			g.set_flag(c.x + dx, c.y, Cell.F_PROTECTED, edge)
			if c == TUNNEL:
				for dy in range(1, 6):
					g.put(c.x + dx, c.y - dy, Cell.SOFT)
		# The fixed right end is hung from the gallery ceiling.
		for dy in range(1, 6):
			g.put(c.x + 4, c.y - dy, Cell.ALLOY)
			g.set_flag(c.x + 4, c.y - dy, Cell.F_PROTECTED)
		for dy in [1, 2]:
			g.put(c.x, c.y + dy, Cell.SOFT)
		# A side ladder gives access to the upper surface without digging.
		for dy in range(-1, 3):
			g.put(c.x - 5, c.y + dy, Cell.LADDER)
	return {"valid": true, "grid": g, "spawn": FIRST + Vector2i(-1, 2), "entities": [], "landmarks": []}
