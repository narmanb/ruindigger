extends Node
## Economy probe: ore value per cargo unit in each zone, and the best a
## dive could carry home at each cargo size (24 maps, current generator).
##   godot --headless res://tests/eco_probe.tscn

func _ready() -> void:
	var bal: Node = Balance
	var zsum := {}
	var zunits := {}
	var tops := {60: 0.0, 90: 0.0, 130: 0.0, 180: 0.0, 240: 0.0}
	var n := 0
	for s in range(1, 25):
		var gen := MineGenerator.new()
		var d: Dictionary = gen.generate(s, bal.CONTRACTS[s % 4], MineGenerator.VERSION)
		var g: TerrainGrid = d["grid"]
		var vals: Array[int] = []
		for y in g.h:
			for x in g.w:
				var o := g.get_ore(x, y)
				if o == 0 or not bal.ORE.has(o):
					continue
				var z := g.get_stratum(x, y)
				var v: int = bal.ore_value(bal.ore_key(o, z))
				var u: int = int(bal.ORE[o]["drops"])
				zsum[z] = float(zsum.get(z, 0.0)) + v * u
				zunits[z] = int(zunits.get(z, 0)) + u
				for k in u:
					vals.append(v)
		vals.sort()
		vals.reverse()
		for cap: int in tops.keys():
			var t := 0
			for i in mini(cap, vals.size()):
				t += vals[i]
			tops[cap] += t
		n += 1
	for z in zsum.keys():
		print("zone %d: %.1f CR/unit, %d units per map" % [z, zsum[z] / zunits[z], zunits[z] / n])
	for cap: int in tops.keys():
		print("best %d units: %.0f CR" % [cap, tops[cap] / n])
	get_tree().quit()
