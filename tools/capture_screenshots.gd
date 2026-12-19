extends SceneTree
## Renders still images of the test room (no headset needed).
##   xvfb-run -s "-screen 0 1920x1080x24" godot --xr-mode off --rendering-driver vulkan \
##     --resolution 1600x900 --path . --script res://tools/capture_screenshots.gd -- docs/images m2
## Arguments after "--": output folder (default docs/images) and file prefix (default shot).

const VIEWS := [
	["player", Vector3(0.0, 1.6, 0.35), Vector3(0.0, 1.0, -1.2)],
	["overview", Vector3(4.6, 6.2, 5.6), Vector3(-0.4, 0.0, -0.6)],
	["course", Vector3(-4.3, 2.4, 2.2), Vector3(0.5, 0.6, -2.0)],
	["ledge", Vector3(1.6, 1.7, 0.3), Vector3(0.0, 1.0, 2.8)],
	["panel", Vector3(0.2, 1.5, 0.1), Vector3(1.05, 1.2, 0.1)],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "docs/images"
	var prefix: String = args[1] if args.size() > 1 else "shot"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var room: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(room)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	room.add_child(camera)
	for i in 90:
		await physics_frame
	# The software renderer runs at about 1 FPS: hide the readout so it does not mislead.
	var stats := room.get_node_or_null("Stats") as Node3D
	if stats != null:
		stats.visible = false
	for view in VIEWS:
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.current = true
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := "%s/%s_%s.png" % [out_dir, prefix, view[0]]
		image.save_png(path)
		print("saved ", path, " ", image.get_size())
	quit()
