class_name Habitat
extends RefCounted
## Only ordinary crawlers and moths have ambient goals. Combat and special
## species keep their own state machines. One instance per participating animal.

enum Intent { ROAM, RETURN, MOVE, HUNT, FEED, ESCAPE }

var eco: Ecosystem
var actor: Crawler
var guard: bool
var intent := Intent.ROAM
var destination := Vector2i(-1, -1)
var prey: Crawler
var idle_due := 0
var retry_at := 0
var rest_until := 0
var meal_at := 0
var alarm_until := 0
var danger_due := 0
var threat := Vector2i(-1, -1)


func _init(c: Crawler) -> void:
	actor = c
	eco = c.eco
	guard = c.species == "crawler" and c.rng.randi_range(0, 1) == 0
	idle_due = eco.tick + c.slot % Balance.ECO_IDLE_TICKS
	danger_due = eco.tick + c.slot % Balance.ECO_SENSOR_TICKS


func _show(next: Intent) -> void:
	if intent != next:
		intent = next
		actor.queue_redraw()


func interrupt() -> void:
	if intent != Intent.ROAM:
		_show(Intent.ROAM)
		prey = null
		actor.path.clear()


func _alarm(source: Vector2i) -> void:
	interrupt()
	actor.state = Crawler.S.FLEE
	actor.windup = 0.0
	actor.path.clear()
	_show(Intent.ESCAPE)
	threat = source
	alarm_until = eco.tick + Balance.ECO_FLEE_TICKS
	danger_due = eco.tick


func sense() -> void:
	if eco.tick < danger_due:
		return
	danger_due = eco.tick + Balance.ECO_SENSOR_TICKS
	var danger := eco.unsafe(actor.cell)
	if actor.state != Crawler.S.FLEE:
		if not danger:
			return
		_alarm(Vector2i(-1, -1))
	if not actor._arrived():
		return
	if not danger and (threat.x < 0 or eco.tick >= alarm_until):
		interrupt()
		actor.state = Crawler.S.PATROL
		return
	if actor.path.is_empty():
		# A predator never takes priority over getting out of a flood.
		var away := Vector2i(-1, -1) if danger else threat
		if eco.escape(actor, away):
			danger_due = eco.tick + Balance.ECO_ESCAPE_RETRY
		else:
			danger_due = eco.tick + 1


## Called at cell boundaries on patrol. Every ambient action can be preempted
## by sight, a drill, a lure, a stun, displacement, or an environmental alarm.
func patrol() -> void:
	if eco.tick < retry_at:
		return
	if intent == Intent.FEED:
		_feed()
		return
	if intent == Intent.MOVE and actor.cell == destination:
		if eco.openings.has(destination) and not eco.unsafe(destination):
			actor.home = destination
			eco.openings.erase(destination)
			rest_until = eco.tick + Balance.ECO_MIGRATE_REST
		interrupt()
	if intent == Intent.HUNT and (not is_instance_valid(prey) or prey.state != Crawler.S.PATROL):
		interrupt()
	if not actor.path.is_empty() and eco.unsafe(actor.path[0]):
		interrupt()
		actor.path.clear()
	if eco.tick >= idle_due:
		idle_due = eco.tick + Balance.ECO_IDLE_TICKS
		if actor.species == "flier" and eco.tick >= rest_until:
			prey = eco.prey_for(actor)
			if prey != null:
				if _in_reach():
					actor.path.clear()
					_show(Intent.FEED)
					meal_at = eco.tick + Balance.ECO_FEED_TICKS
					return
				if _seek(prey.cell, Intent.HUNT):
					return
			elif intent == Intent.HUNT:
				interrupt()
		if guard and actor.cell.distance_to(actor.home) >= Balance.ECO_NEST_RADIUS:
			if _seek(actor.home, Intent.RETURN):
				return
		elif not guard and intent == Intent.ROAM and eco.tick >= rest_until:
			var opening := eco.opening_for(actor)
			if opening.x >= 0 and _seek(opening, Intent.MOVE):
				return
	if actor.path.is_empty():
		interrupt()
		actor._wander()
		if actor.path.is_empty() or eco.unsafe(actor.path[0]):
			actor.path.clear()
			retry_at = eco.tick + Balance.ECO_SENSOR_TICKS


func _seek(goal: Vector2i, action: Intent) -> bool:
	if action == intent and goal == destination and not actor.path.is_empty():
		return true
	if not eco.plan(actor, goal, true):
		idle_due = eco.tick + 1
		return true
	if actor.path.is_empty() or eco.unsafe(actor.path[0]):
		interrupt()
		actor.path.clear()
		return false
	_show(action)
	destination = goal
	return true


func _in_reach() -> bool:
	return is_instance_valid(prey) and prey.state == Crawler.S.PATROL and prey.hp == prey.max_hp \
		and actor.global_position.distance_to(prey.global_position) <= Balance.CELL * 1.5 \
		and eco.visible(actor.global_position, prey.global_position)


func _feed() -> void:
	if not _in_reach():
		interrupt()
		return
	if eco.tick < meal_at:
		return
	prey.hp -= Balance.ECO_FEED_DAMAGE
	prey.flash = 1.0
	prey.habitat._alarm(actor.cell)
	rest_until = eco.tick + Balance.ECO_FED_TICKS
	interrupt()


func draw() -> void:
	# Distinct silhouettes as well as colours. Red wind-up stays exclusive
	# to attacks against the digger.
	var offset := Vector2(0, -23 if actor.hp < actor.max_hp else -15)
	var aqua := Color("67fff4")
	var gold := Color("ffdb77")
	match intent:
		Intent.ESCAPE:
			for i in [0, 4]:
				var p := offset + Vector2(0, i)
				actor.draw_polyline([p + Vector2(-4, 1), p + Vector2(0, -2), p + Vector2(4, 1)], aqua, 2)
		Intent.MOVE:
			var d := Vector2(actor.next_cell - actor.cell) * 4.0
			var wing := d.orthogonal() * 0.75
			actor.draw_polyline([offset - d, offset, offset - wing, offset + d, offset + wing, offset], aqua, 2)
		Intent.RETURN:
			actor.draw_polyline([offset + Vector2(-5, -2), offset + Vector2(0, 2), offset + Vector2(5, -2)], gold, 2)
		Intent.HUNT, Intent.FEED:
			actor.draw_arc(offset, 4, 0, TAU, 12, gold, 2)
			if intent == Intent.FEED:
				actor.draw_circle(offset, 2, gold)
