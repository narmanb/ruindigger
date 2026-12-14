class_name Residents
extends Node2D
## Molefolk residents of one dive (chunk E). Built once from the generated
## villages when the mine scene is built, so leaving and coming back never
## duplicates anyone. Relationship state is local to the run.
##
## Blame per village: each deliberate harm adds a grievance; reaching
## MOLEFOLK_ALARM_AT sends everyone in that village indoors until the player
## has stayed away (or behaved) long enough for grievances to fade.

var mine: Node
var all: Array[Molefolk] = []
var _grievance := {}     # village index -> float
var _alarm := {}         # village index -> true while everyone hides
var _threat := {}        # village index -> true while a creature is inside
var _boxes := {}         # village index -> Rect2 in pixels, grown by a margin
var _scan_t := 0.0


func build(m: Node) -> void:
	mine = m
	var sites := Settlements.sites(mine.data)
	for v in sites.size():
		var site: Dictionary = sites[v]
		if Settlements.faction(site) != "molefolk" or not site.has("plots"):
			continue
		var houses: Array = site.plots.filter(func(p: Dictionary) -> bool: return p.kind == "house")
		var count := mini(houses.size(), Balance.MOLEFOLK_RESIDENTS_MAX)
		if count > 0:
			var b: Rect2i = site.bounds
			_boxes[v] = Rect2(Vector2(b.position) * Balance.CELL, Vector2(b.size) * Balance.CELL) \
				.grow(Balance.MOLEFOLK_THREAT_MARGIN * Balance.CELL)
		for i in count:
			var r := Molefolk.new()
			r.setup(mine, site, v, i, houses[i], hash([int(mine.data.seed), v, i]))
			r.name = "Molefolk%d_%d" % [v, i]
			r.add_to_group("molefolk")
			add_child(r)
			all.append(r)


func of_village(v: int) -> Array[Molefolk]:
	var out: Array[Molefolk] = []
	for r in all:
		if r.village_index == v:
			out.append(r)
	return out


func grievance(v: int) -> float:
	return float(_grievance.get(v, 0.0))


func alarmed(v: int) -> bool:
	return _alarm.has(v)


## A hostile creature is in or next to the village.
func threatened(v: int) -> bool:
	return _threat.has(v)


## Hidden residents only come back out when this is true.
func safe(v: int) -> bool:
	return not alarmed(v) and not threatened(v)


func blame(v: int, who: Molefolk) -> void:
	_grievance[v] = grievance(v) + 1.0
	if grievance(v) >= Balance.MOLEFOLK_ALARM_AT and not alarmed(v):
		_alarm[v] = true
		for r in of_village(v):
			if r != who:
				r.take_cover()
		if mine.has_method("toast"):
			mine.toast("The molefolk shut themselves in. Give them time.")
	elif grievance(v) == 1.0 and mine.has_method("tell_once"):
		mine.tell_once("molefolk_harm", "MOLEFOLK - they are peaceful. Hitting them makes the village wary.")


func _physics_process(delta: float) -> void:
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = Balance.MOLEFOLK_THREAT_SCAN
		_scan_threats()
	# Grievances fade while nobody is hurt; the alarm lifts when they reach 0.
	for v in _grievance.keys():
		var left := maxf(0.0, float(_grievance[v]) - delta / Balance.MOLEFOLK_FORGIVE_S)
		_grievance[v] = left
		if left <= 0.0:
			_grievance.erase(v)
			_alarm.erase(v)


## Creatures are never the player's fault: residents just go indoors until
## the village is clear again.
func _scan_threats() -> void:
	for v: int in _boxes:
		var box: Rect2 = _boxes[v]
		var inside := false
		for e in mine.enemies:
			if is_instance_valid(e) and e is Node2D and box.has_point((e as Node2D).global_position):
				inside = true
				break
		if inside and not threatened(v):
			_threat[v] = true
			var warned := false
			for r in of_village(v):
				if r.visible and r.state not in [Molefolk.S.BURROW, Molefolk.S.FALL]:
					if not warned:
						r.say(Molefolk.WARN[r.rng.randi_range(0, Molefolk.WARN.size() - 1)])
						warned = true
					r.take_cover()
		elif not inside:
			_threat.erase(v)


## Player drill contact (see Mine.drill_enemies).
func drilled(r: Rect2, by: Node2D) -> void:
	for m in all:
		if m.visible and m.hit_rect().intersects(r):
			m.harmed(m.position - by.global_position)


## Explosions: only the player's own charge counts as their doing.
func blasted(pos: Vector2, radius: float, cause: String) -> void:
	for m in all:
		if not m.visible or m.position.distance_to(pos) > radius + 8.0:
			continue
		if cause == "charge":
			m.harmed(m.position - pos)
		else:
			m.take_cover()
