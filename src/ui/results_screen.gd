extends Control
## End-of-run summary (extraction or death).

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	var r: Dictionary = Game.last_result
	var ok: bool = r.get("extracted", false)
	Audio.music("amb_outpost")
	Audio.play("ui_buy" if ok else "ui_deny")
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", UIKit.panel_box(UIKit.AMBER if ok else UIKit.RED))
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	var title := "EXTRACTION COMPLETE" if ok else "SIGNAL LOST"
	if bool(r.get("mission_won", false)):
		title = "MISSION COMPLETE"
	v.add_child(UIKit.label(title, 20, UIKit.AMBER if ok else UIKit.RED, true))
	v.add_child(UIKit.label(str(r.get("contract", "")), 10, UIKit.MUTED, true))
	v.add_child(UIKit.Scanline.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UIKit.touch_scrollbar(scroll)
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for line: String in r.get("summary", []):
		var sl := UIKit.label(line, 11, UIKit.TEXT)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(sl)
	var recs: Array = r.get("records", [])
	if not recs.is_empty():
		list.add_child(UIKit.label("NEW RECORD: %s" % ", ".join(recs).to_upper(), 11, UIKit.AMBER, true))
	var cargo: Dictionary = r.get("cargo", {})
	if cargo.is_empty():
		list.add_child(UIKit.label("No cargo recovered.", 11, UIKit.MUTED))
	var keys: Array = cargo.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return Balance.ore_value(int(a)) > Balance.ore_value(int(b)))
	for k in keys:
		var n := int(cargo[k])
		var line := "%-14s x%-3d  %s" % [Balance.ore_label(int(k)), n, ("%d CR" % (n * Balance.ore_value(int(k)))) if ok else "LOST"]
		list.add_child(UIKit.label(line, 11, Balance.ore_color(int(k)) if ok else UIKit.MUTED))
	if r.get("relic", false):
		list.add_child(UIKit.label("Relic recovered: +%d CR" % r.get("relic_bonus", 0) if ok else "Relic lost in the dark", 11, Color(0.4, 1.0, 1.0)))
	for id in r.get("finds", []):
		var find: Dictionary = Balance.KEEPSAKES[id]
		list.add_child(UIKit.label("%s: %s" % [find["name"], "+%d CR" % find["value"] if ok else "LOST"], 11, Color(find["color"]) if ok else UIKit.MUTED))
		var description := UIKit.label(find["desc"], 10, UIKit.MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(description)
	var mods: Array = r.get("modifiers", [])
	if not mods.is_empty():
		var names: Array = []
		for id in mods:
			names.append(String(Balance.modifier(String(id)).get("name", id)))
		list.add_child(UIKit.label("Modifiers (%s): %s" % [", ".join(names), ("+%d CR" % int(r.get("mod_pay", 0))) if ok else "no pay"], 11, UIKit.TEAL if ok else UIKit.MUTED))
	if r.get("bargain", false):
		list.add_child(UIKit.label("Blood Bargain: +%d CR" % int(r.get("bargain_pay", 0)), 11, Color("e05a5a")))
	if String(r.get("mission", "")) != "" and ok and not bool(r.get("mission_won", false)):
		list.add_child(UIKit.label("You left before the goal was met: the mission is still open.", 11, UIKit.MUTED))
	for o: Dictionary in r.get("orders", []):
		var met: bool = o.get("met", false)
		var txt := "%s %s: %s" % ["MISSION" if String(r.get("mission", "")) != "" else "ORDER", ("COMPLETE" if String(r.get("mission", "")) != "" else "MET") if met else ("NOT DONE" if String(r.get("mission", "")) != "" else "MISSED"), o.get("text", "")]
		if met:
			txt += "  +%d CR" % int(o.get("reward", 0)) if ok else "  (lost)"
		list.add_child(UIKit.label(txt, 11, UIKit.AMBER if met and ok else UIKit.MUTED))
	if r.get("deep", false):
		if ok:
			list.add_child(UIKit.label("Transit Gate restored: +%d CR" % r.get("deep_bonus", 0), 11, Balance.ZONE_COLORS[Balance.Z_FIRST]))
		else:
			list.add_child(UIKit.label("Lost in The First Civilization", 11, UIKit.MUTED))
	var stats := "Depth %dm   Time %s   Kills %d" % [r.get("depth", 0), _time(r.get("time", 0.0)), r.get("kills", 0)]
	if int(r.get("rescues", 0)) > 0:
		stats += "   Rescued %d" % int(r.get("rescues", 0))
	list.add_child(UIKit.label(stats, 10, UIKit.MUTED))
	var seed_text := "Seed %d" % r.get("seed", 0)
	if r.has("generation_version") and r.get("mission", "") == "":
		seed_text += "   V%d" % r.generation_version
	list.add_child(UIKit.label(seed_text, 9, UIKit.MUTED))
	var total: int = int(r.get("credits", 0)) + int(r.get("relic_bonus", 0)) + int(r.get("finds_bonus", 0)) + int(r.get("deep_bonus", 0)) + int(r.get("orders_bonus", 0)) + int(r.get("mod_pay", 0)) + int(r.get("bargain_pay", 0))
	v.add_child(UIKit.label("EARNED: %d CR    BALANCE: %d CR" % [total, Progress.credits], 12, UIKit.TEAL, true))
	if Perf.last_report != "":
		var pb := UIKit.button("COPY PERFORMANCE REPORT", func() -> void: pass, 240)
		pb.pressed.connect(func() -> void:
			Perf.copy_report()
			pb.text = "COPIED - PASTE IT ANYWHERE"
			Audio.play("ui_confirm"))
		v.add_child(pb)
		v.add_child(Perf.save_button(self))
	var b := UIKit.button("RETURN TO OUTPOST", func() -> void: Game.goto("outpost"), 200)
	v.add_child(b)
	await get_tree().process_frame
	b.grab_focus()


func _time(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]
