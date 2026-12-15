extends Node
## Renders one procedural settlement plot to a PNG: the img2img input for the
## source art of tools/assetgen/gen_buildings.py. Needs a GL context:
##   xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/plotrender/render_plot.tscn \
##     -- kind=house faction=molefolk w=4 rows=7 v=0 out=/tmp/house.png
func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var w := int(args.get("w", "4"))
	var height := int(args.get("rows", "7"))
	var site := {"rect": Rect2i(0, 0, w, height), "mouth": Vector2i(-1, height - 2), "faction": args.get("faction", "molefolk"), "plots": []}
	var vp := SubViewport.new()
	vp.size = Vector2i(w * 16, (height - 2) * 16)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var view = load("res://tools/plotrender/plot_view.gd").new(site)
	view.kind = args.get("kind", "house")
	view.variant = int(args.get("v", "0"))
	view.pw = w
	view.position = Vector2.ZERO
	view.material = null
	view.set("captive", args.get("captive", "0") == "1")
	vp.add_child(view)
	for i in 5:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(args.get("out", "/tmp/plot.png"))
	get_tree().quit()
