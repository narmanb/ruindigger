extends CanvasLayer
## Pause: resume, full map, settings, abandon. Shows the seed for bug reports.

var mine: Node
var root: Control
var panel: PanelContainer
var map_view: Minimap
var resume_btn: Button
var is_open := false
var jump_btn: Button
var perf_btn: Button
var perf_save: Button
var jump_panel: PanelContainer
var jump_back: Button
var jump_note: Label


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.theme()
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.03, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_CENTER)
	hb.add_theme_constant_override("separation", 10)
	hb.anchor_left = 0.5
	hb.anchor_top = 0.5
	hb.anchor_right = 0.5
	hb.anchor_bottom = 0.5
	hb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hb.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(hb)
	panel = PanelContainer.new()
	hb.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(UIKit.header("PAUSED " + str(ProjectSettings.get_setting("application/config/version"))))
	v.add_child(UIKit.Scanline.new())
	resume_btn = UIKit.button("RESUME", close)
	v.add_child(resume_btn)
	if mine.get("works"):
		v.add_child(UIKit.button("RETRY SAME SEED", func() -> void:
			close()
			Game.retry_works()))
	else:
		v.add_child(UIKit.button("CARGO MANIFEST", func() -> void: mine.hud.cargo_screen.open()))
	if not mine.AreaJump.destinations(mine).is_empty():
		jump_btn = UIKit.button("JUMP TO AREA", _show_jump)
		v.add_child(jump_btn)
		_build_jump_panel(hb)
	v.add_theme_constant_override("separation", 4)
	perf_btn = UIKit.button("COPY PERFORMANCE REPORT", func() -> void: pass)
	perf_btn.pressed.connect(func() -> void:
		perf_btn.text = "COPIED - PASTE IT ANYWHERE" if Perf.copy_report() else "TOO SOON - PLAY A LITTLE FIRST"
		Audio.play("ui_confirm"))
	v.add_child(perf_btn)
	perf_save = Perf.save_button(self, 150.0)
	v.add_child(perf_save)
	_perf_visible()
	v.add_child(UIKit.button("CODEX", _codex))
	v.add_child(UIKit.button("SETTINGS", _settings))
	v.add_child(UIKit.button("EXIT PRACTICE" if mine.stage == "practice" else "ABANDON RUN", _abandon))
	var c: Dictionary = Game.run.get("contract", {})
	v.add_child(UIKit.label("Contract: %s" % c.get("name", "?"), 9, UIKit.MUTED))
	v.add_child(UIKit.label("Seed: %d" % int(Game.run.get("seed", 0)), 9, UIKit.MUTED))
	v.add_child(UIKit.label("Unbanked cargo is lost if\nyou abandon or die.", 9, UIKit.MUTED))
	var mp := PanelContainer.new()
	hb.add_child(mp)
	var mv := VBoxContainer.new()
	mp.add_child(mv)
	mv.add_child(UIKit.header("SURVEY MAP"))
	map_view = Minimap.new()
	map_view.full = true
	map_view.custom_minimum_size = Vector2(110, 250)
	mv.add_child(map_view)


func _build_jump_panel(layout: HBoxContainer) -> void:
	jump_panel = PanelContainer.new()
	jump_panel.hide()
	layout.add_child(jump_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	jump_panel.add_child(v)
	v.add_child(UIKit.header("JUMP TO AREA"))
	v.add_child(UIKit.Scanline.new())
	var choices: Dictionary = mine.AreaJump.destinations(mine)
	if choices.has(mine.AreaJump.WORKSHOP):
		v.add_theme_constant_override("separation", 2)
	for z in choices:
		var button := UIKit.button(choices[z], _jump.bind(z), 206)
		button.add_theme_color_override("font_color", UIKit.AMBER if z >= mine.AreaJump.WORKSHOP else Balance.ZONE_COLORS[z])
		v.add_child(button)
	jump_note = UIKit.label("", 9, UIKit.MUTED)
	v.add_child(jump_note)
	jump_back = UIKit.button("BACK", _hide_jump)
	v.add_child(jump_back)


func _show_jump() -> void:
	panel.hide()
	jump_panel.show()
	jump_note.text = "PLAYTEST   /   CURRENT RUN" if not mine.descent else "PLAYTEST   /   CURRENT RUN\nAncient Descent leads to the\nFirst Civilization. One way."
	jump_back.grab_focus()


func _hide_jump() -> void:
	jump_panel.hide()
	panel.show()
	jump_btn.grab_focus()


func _jump(zone: int) -> void:
	if not mine.jump_to_area(zone):
		jump_note.text = "No safe landing here.\nTry another area."
		return
	close()
	if zone == Balance.Z_FIRST and mine.stage == "mine":
		mine.toast("Use DESCEND to enter the First Civilization")


func _unhandled_input(event: InputEvent) -> void:
	if is_open and jump_panel and jump_panel.visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_hide_jump()
			get_viewport().set_input_as_handled()
		return
	if mine.descent_prompt and mine.descent_prompt.is_open:
		return   # the one-way warning owns input while it is up
	if mine.hud.cargo_screen.is_open:
		if event.is_action_pressed("pause") or event.is_action_pressed("inventory") or event.is_action_pressed("ui_cancel"):
			mine.hud.cargo_screen.close()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory") and not mine.ending:
		if not is_open or panel.get_parent().visible:
			mine.hud.cargo_screen.open()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause") and mine.hud.map_screen.is_open:
		mine.hud.map_screen.close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if is_open:
			close()
		elif not mine.ending:
			open()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map") and not is_open and not mine.ending:
		if mine.hud.map_screen.is_open:
			mine.hud.map_screen.close()
		else:
			mine.hud.open_map()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if mine and not mine.ending and not is_open and is_inside_tree() and not mine.hud.map_screen.is_open and not mine.hud.cargo_screen.is_open:
			open()


func open() -> void:
	if is_open:
		return
	is_open = true
	_perf_visible()
	if map_view.mine == null:
		# share the HUD minimap texture instead of building a second one
		map_view.mine = mine
		map_view.grid = mine.grid
		map_view.img = mine.hud.minimap.img
		map_view.tex = mine.hud.minimap.tex
		map_view.sense_img = mine.hud.minimap.sense_img
		map_view.sense_tex = mine.hud.minimap.sense_tex
		map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_view.set_process(false)
	map_view.queue_redraw()
	root.visible = true
	get_tree().paused = true
	if mine.player:
		mine.player.stop_sounds()
	Audio.play("ui_click")
	resume_btn.grab_focus()


## Shown while a dive is being recorded or a finished report is waiting.
func _perf_visible() -> void:
	if perf_btn:
		perf_btn.visible = Perf.active or Perf.has_report()
		perf_btn.text = "COPY PERFORMANCE REPORT"
	if perf_save:
		perf_save.visible = perf_btn.visible if perf_btn else false
		perf_save.text = "SAVE REPORT AS FILE"


func close() -> void:
	if jump_panel and jump_panel.visible:
		_hide_jump()
	is_open = false
	root.visible = false
	get_tree().paused = false
	for a in ["drill", "jump", "charge", "charge2", "drill_diag", "interact"]:
		Input.action_release(a)


func _settings() -> void:
	var layout := panel.get_parent() as Control   # pause panel + survey map
	layout.visible = false
	var sp := SettingsPanel.new()
	root.add_child(sp)
	sp.closed.connect(func() -> void:
		layout.visible = true
		resume_btn.grab_focus())


func _codex() -> void:
	var layout := panel.get_parent() as Control
	layout.visible = false
	var cp := CodexPanel.new()
	root.add_child(cp)
	cp.closed.connect(func() -> void:
		layout.visible = true
		resume_btn.grab_focus())


func _abandon() -> void:
	close()
	mine.abandon()
