class_name Factions
## Who is hostile to whom (chunk F). The table lives in Balance.FACTION_HOSTILE.
## Wildlife is not a faction: creatures hunt the player by their own rules.


static func hostile(a: String, b: String) -> bool:
	var foes: Array = Balance.FACTION_HOSTILE.get(a, [])
	return b in foes
