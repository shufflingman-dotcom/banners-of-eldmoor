extends SceneTree
## Screenshots of the title screen at several screen shapes and moments.
## godot --rendering-driver opengl3 -s res://tests/title_shot.gd -- <outdir>

var out := "/tmp"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	call_deferred("_run")


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.45).timeout
	await _snap("title_0_entrance")
	await create_timer(2.4).timeout
	await _snap("title_1_landscape")
	var ts = main.ui_root.get_child(0)
	var b: Button = ts._buttons[0]["button"]
	b.mouse_entered.emit()
	await create_timer(0.4).timeout
	await _snap("title_2_hover")
	b.mouse_exited.emit()
	for shape in [["phone_landscape", Vector2i(1558, 720), "wide"], ["ipad", Vector2i(1280, 960), ""], ["phone_portrait", Vector2i(1280, 2770), ""]]:
		root.size = shape[1]
		root.content_scale_size = shape[1]
		ts.force_layout = shape[2]
		await create_timer(0.2).timeout
		ts._layout()
		await create_timer(0.5).timeout
		await _snap("title_3_" + shape[0])
	ts.force_layout = ""
	# Every entry must still do its job.
	var names := []
	for d in ts._buttons:
		names.append(d["button"].text)
	print("buttons: ", names)
	ts._buttons[3]["button"].pressed.emit()
	await create_timer(0.3).timeout
	await _snap("title_4_settings")
	ts._buttons[1]["button"].pressed.emit()
	await create_timer(0.3).timeout
	print("after New Game: ", main.ui_root.get_child(main.ui_root.get_child_count() - 1).get_script().resource_path)
	quit()
