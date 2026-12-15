extends "res://src/world/settlement_view.gd"
## Settlement view that draws a single plot kind (see render_plot.gd).
var kind := ""
var variant := 0
var pw := 4

func _draw() -> void:
	var w := pw * Balance.CELL
	match kind:
		"terrace": _lizard_terrace(0, w, variant, true)
		"jail": _raider_jail(0, w)
		"gate": _gate(0, false)
		_: call("_%s_%s" % [{"molefolk": "mole", "lizardfolk": "lizard", "raiders": "raider"}[faction], kind], 0, w, variant)
