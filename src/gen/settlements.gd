class_name Settlements
extends RefCounted
## Read access to generated settlement sites for every consumer (art, travel,
## collectibles, discovery, audits). V6 stores one neutral site under
## `settlement`; V7 stores a list under `settlements`. Never mutates the data,
## so V6 replay fingerprints stay byte-identical.


static func sites(d: Dictionary) -> Array:
	if d.has("settlements"):
		return d.settlements
	if d.has("settlement"):
		return [d.settlement]
	return []


static func bounds(d: Dictionary) -> Array:
	var boxes := []
	for site: Dictionary in sites(d):
		boxes.append(site.bounds)
	return boxes


static func faction(site: Dictionary) -> String:
	return String(site.get("faction", ""))


static func label(site: Dictionary) -> String:
	return String(Balance.SETTLEMENT_NAMES.get(faction(site), "SETTLEMENT"))


## Inner end of a room, away from the mouth. Raiders reserve it as a jail bay.
static func jail_rect(room: Rect2i, mouth: Vector2i) -> Rect2i:
	var w := Balance.SETTLEMENT_JAIL_W
	# The carve clears every column of the room, so the bay touches the wall.
	var x := room.end.x - w if mouth.x < room.position.x else room.position.x
	return Rect2i(x, room.position.y + 1, w, room.size.y - 2)
