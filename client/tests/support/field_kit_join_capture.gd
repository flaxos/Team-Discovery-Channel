extends "res://tests/test_four_player_join_multiplayer.gd"
## Opt-in graphical capture entry point for the consolidated four-player join suite
## (run manually with `-- --capture-field-kit`, plus `--pawnless-fixture` for dedicated mode).


func run() -> void:
	if OS.get_cmdline_user_args().has("--capture-field-kit"):
		OS.set_environment("TDC_FIELD_KIT_CAPTURE", "1")
	if DisplayServer.get_name() != "headless":
		root.set_flag(Window.FLAG_NO_FOCUS, true)
	await super.run()


func port() -> int:
	# Graphical verification can run alongside headless suites without port overlap.
	return 19964 if is_dedicated else 19963


func client_script() -> String:
	return "res://tests/support/field_kit_join_capture.gd"


func child_display_args(index: int) -> PackedStringArray:
	if index == replacement_slot() and OS.get_cmdline_user_args().has("--capture-field-kit"):
		return PackedStringArray(["--resolution", "1280x800", "--position", "40,45", "--audio-driver", "Dummy", "--verbose"])
	return super.child_display_args(index)


func _on_consolidated_client_verified(label: String) -> void:
	if slot == replacement_slot() and DisplayServer.get_name() != "headless":
		await _capture_field_kit(label)


func _capture_field_kit(label: String) -> void:
	var home := main.current_gate_room as GateRoom
	if home.hud != null:
		home.hud.hide()
	var camera := Camera3D.new()
	camera.fov = 46.0
	home.add_child(camera)
	camera.global_position = Vector3(0.34, 1.90, 7.55)
	camera.look_at(Vector3(-0.12, 0.34, 3.65))
	camera.make_current()
	var overlay := CanvasLayer.new()
	overlay.layer = 20
	home.add_child(overlay)
	var caption := Label.new()
	caption.position = Vector2(30, 22)
	caption.add_theme_font_size_override("font_size", 23)
	caption.add_theme_constant_override("outline_size", 8)
	var result := "Late join during gate travel  ·  4 replicated deployments" if label == "rejoined" else "After retry  ·  0 deployments in either world"
	caption.text = "%s server  /  4 operatives\n%s" % ["Dedicated" if is_dedicated else "Listen", result]
	overlay.add_child(caption)
	await frames(5)
	while main.session._settling:
		await frames(1)
	await RenderingServer.frame_post_draw
	require(root.get_texture().get_image().save_png(output_dir.path_join(label + ".png")) == OK)
