class_name Ecosystem
extends RefCounted
## Per-mine senses and navigation. Immutable results are copied before an actor
## consumes or extends a route. No actors or Callables are held by the caches.

const DIRECTIONS := [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]

var mine: Node
var grid: TerrainGrid
var ambient: bool
var tick := 0
var slots := 0
var searches := 0
var peak := 0
var used := 0
var hits := 0
var deferred := 0
var rays := {}
var routes := {}
var openings := {}
var _edits: Array[Vector2i] = []


func _init(world: Node) -> void:
	mine = world
	grid = mine.grid
	ambient = mine.stage in ["mine", "deep"]
	grid.cell_changed.connect(_changed)


func advance() -> void:
	tick += 1
	used = 0
	if not openings.is_empty() and tick % Balance.ECO_IDLE_TICKS == 0:
		for c: Vector2i in openings.keys():
			if tick - openings[c] >= Balance.ECO_OPEN_TICKS:
				openings.erase(c)


func _changed(x: int, y: int, old: int, current: int) -> void:
	var c := Vector2i(x, y)
	if not rays.is_empty():
		rays.clear()
	if _edits.size() == Balance.ECO_HISTORY:
		_edits.pop_front()
	_edits.append(c)
	openings.erase(c)
	if ambient and current == Cell.AIR and old in [Cell.SOFT, Cell.CRACKED, Cell.HARD] \
			and grid.has_flag(x, y, Cell.F_DUG) and not grid.has_flag(x, y, Cell.F_PROTECTED | Cell.F_NO_RUBBLE):
		if openings.size() == Balance.ECO_OPENINGS:
			openings.erase(openings.keys()[0])
		openings[c] = tick


## Grid rays depend only on their endpoint cells and intervening materials.
## Species still check range, cloak and other special senses themselves.
func visible(a: Vector2, b: Vector2) -> bool:
	var start := grid.world_to_cell(a)
	var end := grid.world_to_cell(b)
	var key := Vector4i(start.x, start.y, end.x, end.y)
	if not rays.has(key):
		if rays.size() == Balance.ECO_RAYS:
			rays.clear()
		rays[key] = grid.line_clear(a, b)
	return rays[key]


func _valid(start: Vector2i, entry: Dictionary) -> bool:
	var count: int = grid.edits - entry.revision
	if tick >= entry.expires or count > _edits.size():
		return false
	# A failed search also depends on the walls of the search box and
	# adjacent support cells. A distant edit needn't wake this group.
	for i in count:
		var offset := (_edits[-1 - i] - start).abs()
		if maxi(offset.x, offset.y) <= Balance.CRAWLER_PATH_RADIUS + 1:
			return false
	entry.revision = grid.edits
	return true


func _admit() -> bool:
	if used >= Balance.ECO_SEARCHES:
		deferred += 1
		return false
	used += 1
	searches += 1
	peak = maxi(peak, used)
	return true


## False means wait for the next tick. Only a completed search may report
## "unreachable" and allow a chew. Exact destinations are for wildlife only.
func plan(actor: Crawler, goal: Vector2i, exact := false) -> bool:
	var start := actor.cell
	var key := [actor.species, start, goal, exact]
	var entry: Dictionary = routes.get(key, {})
	if not entry.is_empty() and _valid(start, entry):
		hits += 1
		actor.path = entry.path.duplicate()
		return true
	if not _admit():
		return false
	var path := GridPath.find(grid, start, goal, Balance.CRAWLER_PATH_RADIUS, actor.walkable, exact)
	var dynamic := actor.species in ["burrower", "eel", "slag"]
	var ttl := Balance.ECO_DYNAMIC_TICKS if dynamic else Balance.ECO_ROUTE_TICKS
	if routes.size() == Balance.ECO_ROUTES and not routes.has(key):
		routes.erase(routes.keys()[0])
	routes[key] = {"expires": tick + ttl, "revision": grid.edits, "path": path}
	actor.path = path.duplicate()
	return true


func unsafe(c: Vector2i) -> bool:
	if grid.get_water(c.x, c.y) >= Balance.WATER_MAX / 4 or grid.get_lava(c.x, c.y) > 0:
		return true
	var collapse: Hazards.Collapse = mine.collapse
	if collapse == null or (collapse.pending.is_empty() and collapse.boulder_pending.is_empty() and collapse.stress.warnings.is_empty()):
		return false
	for i in range(1, Balance.ECO_ESCAPE_ROOF + 1):
		var roof := c + Vector2i.UP * i
		if grid.is_solid(roof.x, roof.y):
			return collapse.warns(roof)
	return false


## Nearest dry refuge. Prefer up, never enter lava, and allow a short swim
## through an already flooded pocket. No immunity if every way out is sealed.
func escape(actor: Crawler, threat: Vector2i) -> bool:
	if not _admit():
		return false
	var queue: Array[Vector2i] = [actor.cell]
	var came := {actor.cell: actor.cell}
	var best := actor.cell
	var head := 0
	while head < queue.size() and head < Balance.ECO_ESCAPE_NODES:
		var c := queue[head]
		head += 1
		if c != actor.cell and not unsafe(c):
			if threat.x < 0 or c.distance_squared_to(threat) > actor.cell.distance_squared_to(threat):
				best = c
				break
		for d: Vector2i in DIRECTIONS:
			var n := c + d
			if not came.has(n) and actor.walkable(n) and grid.get_lava(n.x, n.y) == 0:
				came[n] = c
				queue.append(n)
	actor.path.clear()
	while best != actor.cell:
		actor.path.push_front(best)
		best = came[best]
	return true


## Predation stays local and nonlethal. A moth takes one meal, and cannot
## farm a wounded crawler, order credit, scrap or extra spawns.
func prey_for(hunter: Crawler) -> Crawler:
	var best: Crawler
	var distance := float(Balance.ECO_HUNT_RANGE ** 2)
	for other in mine.enemies:
		if not is_instance_valid(other) or not other is Crawler or other.species != "crawler":
			continue
		if other.state != Crawler.S.PATROL or other.hp < other.max_hp or other.asleep:
			continue
		var d := hunter.cell.distance_squared_to(other.cell)
		if d <= distance and visible(hunter.global_position, other.global_position):
			best = other
			distance = d
	return best


func opening_for(actor: Crawler) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance := float(Balance.ECO_MIGRATE_RANGE ** 2)
	for c: Vector2i in openings:
		var d := actor.cell.distance_squared_to(c)
		if d > 0 and d <= distance and actor.walkable(c) and not unsafe(c):
			best = c
			distance = d
	return best
