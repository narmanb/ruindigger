class_name Rescues
extends Node2D
## Jail rescues in raider camps (chunk G). Built once with the mine scene.
## A seeded subset of raider camps (Balance.RESCUE_CHANCE, decided from the
## seed and camp index, never from a generation stream) holds a molefolk
## captive behind a padlocked door in the jail bay. Drilling the padlock
## releases it; once the camp stops hunting you it walks out (or burrows out
## when the way is blocked or flooded), which completes the rescue and pays
## Balance.RESCUE_REWARD once. Blasts do not break the iron padlock.
##
## Stages per camp live in Game.run["captives"] (camp index as a string ->
## "released" or "rescued"), so they are local to the run, survive the scene
## being rebuilt, and can never pay twice. Rewards are provisional.

const View := preload("res://src/world/settlement_view.gd")

var mine: Node
var exits := {}          # camp index -> how its captive got out (Captive.exit_kind)
var jails := {}          # camp index -> {site, captive, lock_hp, door (Node2D), x0, jw, h, door_left}


## Does raider camp `v` hold a captive? Pure: the same data always agrees.
static func has_captive(d: Dictionary, v: int, site: Dictionary) -> bool:
	if Settlements.faction(site) != "raiders" or not site.has("jail") or not (site.jail as Rect2i).has_area():
		return false
	var roll := absi(hash([int(d.get("seed", 0)), v, "captive"])) % 1000
	return roll < int(Balance.RESCUE_CHANCE * 1000.0)


static func stage_of(v: int) -> String:
	var rec: Dictionary = Game.run.get("captives", {})
	return String(rec.get(str(v), "captive"))


func build(m: Node) -> void:
	mine = m
	if mine.stage != "mine":
		return
	var sites := Settlements.sites(mine.data)
	for v in sites.size():
		var site: Dictionary = sites[v]
		if not has_captive(mine.data, v, site):
			continue
		var room: Rect2i = site.rect
		var jail: Rect2i = site.jail
		var door_left := Settlements.gate_left(site)
		var j := {
			"site": site, "captive": null, "lock_hp": Balance.RESCUE_LOCK_HP,
			"x0": (jail.position.x - room.position.x) * Balance.CELL, "jw": jail.size.x * Balance.CELL,
			"h": (room.size.y - 2) * Balance.CELL, "door_left": door_left,
		}
		var door := JailDoor.new()
		door.name = "JailDoor%d" % v
		door.jail = j
		door.position = Vector2(room.position + Vector2i.DOWN) * Balance.CELL + Vector2(0, Balance.GROUND_SINK)
		add_child(door)
		j.door = door
		jails[v] = j
		var stage := stage_of(v)
		if stage == "rescued":
			j.lock_hp = 0.0
			continue
		# The captive sits at the far (inner) side of the cell.
		var column := jail.end.x - 2 if door_left else jail.position.x + 1
		var c := Captive.new()
		c.setup(mine, self, v, site, column, hash([int(mine.data.seed), v, "captive_npc"]))
		c.name = "Captive%d" % v
		c.add_to_group("captives")
		add_child(c)
		j.captive = c
		if stage == "released":
			j.lock_hp = 0.0
			c.resume_released()


func camps() -> Array:
	return jails.keys()


func captive(v: int) -> Captive:
	if not jails.has(v):
		return null
	var c: Variant = jails[v].captive
	return c as Captive if c != null and is_instance_valid(c) else null


func stage(v: int) -> String:
	return stage_of(v) if jails.has(v) else ""


func locked(v: int) -> bool:
	return jails.has(v) and float(jails[v].lock_hp) > 0.0


## World rect of camp `v`'s padlock, generous enough for a level drill.
func lock_rect(v: int) -> Rect2:
	var j: Dictionary = jails[v]
	var door: Node2D = j.door
	var x0: int = j.x0
	var jw: int = j.jw
	var h: int = j.h
	var edge := x0 if bool(j.door_left) else x0 + jw
	return Rect2(door.position + Vector2(edge - 10, h - 40), Vector2(20, 36))


## Is camp `v` hunting the player (aggro with someone left to hunt)?
func camp_hunting(v: int) -> bool:
	var gar: Garrisons = mine.garrisons
	return gar != null and gar.aggro(v) and not gar.of_village(v).is_empty()


## Player drill contact (see Mine.drill_enemies).
func drilled(r: Rect2, dmg: float, by: Node2D) -> void:
	for v: int in jails:
		if not locked(v) or not lock_rect(v).intersects(r):
			continue
		var j: Dictionary = jails[v]
		j.lock_hp = maxf(0.0, float(j.lock_hp) - dmg)
		var at := lock_rect(v).get_center()
		mine.fx.dust(at + Vector2(randf_range(-3, 3), randf_range(-3, 3)), Color("f2c84b"), 2, Fx.ESSENTIAL)
		if randf() < 0.5:
			Audio.play_at("hit_hard", at, -4.0, 0.2, 0.05)
		# Grinding on iron is loud: a camp nearby hears it.
		if mine.garrisons:
			mine.garrisons.heard(v, at)
		if float(j.lock_hp) <= 0.0:
			_release(v, by)


func _release(v: int, _by: Node2D) -> void:
	var rec: Dictionary = Game.run.get("captives", {})
	if rec.has(str(v)):
		return
	rec[str(v)] = "released"
	Game.run["captives"] = rec
	var j: Dictionary = jails[v]
	(j.door as Node2D).queue_redraw()
	var at := lock_rect(v).get_center()
	mine.fx.burst(at, Color("f2c84b"), 10, Fx.DECOR)
	Audio.play_at("lift_ding", at, -4.0, 0.0, 0.0)
	var c := captive(v)
	if c:
		c.release()
	if mine.has_method("tell_once"):
		mine.tell_once("rescue_free", "FREED - the captive waits until the raiders stop hunting you, then slips out of the camp.")


## The captive got out. Pays once per camp per run.
func rescued(v: int, c: Captive) -> void:
	var rec: Dictionary = Game.run.get("captives", {})
	if String(rec.get(str(v), "")) == "rescued":
		return
	rec[str(v)] = "rescued"
	Game.run["captives"] = rec
	Game.run["rescues"] = int(Game.run.get("rescues", 0)) + 1
	# they remember you: this one visits the outpost after a later dive
	var freed: Array = Game.run.get("freed", [])
	freed.append(hash([int(mine.data.get("seed", 0)), v, "visitor"]))
	Game.run["freed"] = freed
	exits[v] = c.exit_kind
	for ore: int in Balance.RESCUE_REWARD:
		mine.spawn_pickup(c.position + Vector2(0, -10), ore)
	if mine.has_method("toast"):
		mine.toast("MOLEFOLK RESCUED - they left you a gift")
	c.queue_free()
	jails[v].captive = null


## Draws the jail bars and door of one camp in front of its captive.
class JailDoor:
	extends Node2D
	var jail: Dictionary

	func _ready() -> void:
		z_index = -1
		var unlit := CanvasItemMaterial.new()
		unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = unlit

	func _draw() -> void:
		var open := float(jail.lock_hp) <= 0.0
		View.jail_bars(self, int(jail.x0), int(jail.jw), int(jail.h), bool(jail.door_left), open)
