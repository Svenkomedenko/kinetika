extends SceneTree
## Renders still images of the test room (no headset needed).
##   xvfb-run -s "-screen 0 1920x1080x24" godot --xr-mode off --rendering-driver vulkan \
##     --resolution 1600x900 --path . --script res://tools/capture_screenshots.gd -- docs/images m2
## Arguments after "--": output folder (default docs/images) and file prefix (default shot).
## A prefix starting with "m5" also opens the wrist menu, shows a hologram and spawns
## a selection of catalog objects.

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
	var views: Array = VIEWS
	if prefix.begins_with("m5"):
		views = await _stage_m5(room)
	for view in views:
		if view.size() > 3 and view[3] is Callable:
			(view[3] as Callable).call()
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


## Spawns objects, opens the menu and starts a hologram; returns the camera views.
func _stage_m5(room: Node3D) -> Array:
	var rig: PlayerRig = room.rig
	var service: SpawnService = room.spawn_service
	var menu: WristMenu = room.wrist_menu
	var preview: SpawnPreview = room.spawn_preview
	var catalog := SpawnCatalog.get_default()
	rig.debug_input = true
	preview.debug_input = true
	rig.teleport(Vector3(2.5, 0.0, 0.8), PI)
	var layout := [
		["grab_block_arch_01", Vector3(-3.0, 0.0, 4.2), 0.0],
		["grab_block_wall_window_01", Vector3(-3.6, 0.0, 1.0), PI * 0.5],
		["grab_block_ramp_2x1_01", Vector3(-1.8, 0.0, 1.0), 0.0],
		["grab_block_stairs_01", Vector3(-2.2, 0.0, 2.6), PI],
		["grab_block_quarter_pipe_01", Vector3(3.6, 0.0, 4.3), 0.0],
		["grab_block_cylinder_01", Vector3(-4.3, 0.0, 3.0), 0.0],
		["grab_block_sphere_01", Vector3(1.8, 0.0, 4.4), 0.0],
		["grab_block_wedge_small_01", Vector3(-1.6, 0.0, 4.4), 0.0],
		["prop_barrel_steel", Vector3(4.3, 0.0, 3.2), 0.0],
		["prop_tyre", Vector3(2.4, 0.0, 3.6), 0.4],
		["prop_cone", Vector3(1.6, 0.0, 3.3), 0.0],
		["prop_crate_wood_supply", Vector3(3.2, 0.0, 3.0), 0.3],
		["prop_pipe", Vector3(-3.0, 0.0, 3.4), 1.2],
		["prop_ball", Vector3(-2.4, 1.2, 1.0), 0.0],
		["grab_block_cube_0_5m_01", Vector3(-2.4, 0.0, 1.6), 0.2],
	]
	for item in layout:
		var d := catalog.get_by_id(item[0])
		if d != null:
			service.spawn(d, Transform3D(Basis(Vector3.UP, item[2]), item[1]))
	for i in 144:
		await physics_frame
	rig.right_controller.transform = Transform3D(Basis.IDENTITY, Vector3(0.3, 1.25, -0.35))
	preview.begin(catalog.get_by_id("grab_block_arch_01"))
	menu.open()
	for i in 20:
		await physics_frame
	var head := rig.camera.global_position
	var panel := menu.global_position
	var to_panel := (panel - head).normalized()
	var menu_eye := panel - to_panel * 0.38
	var behind := head - (-rig.origin.global_basis.z) * 1.6 + Vector3(0.6, 0.5, 0.0)
	return [
		["menu", menu_eye, panel],
		["menu_blocks", menu_eye, panel, func() -> void: menu.press_action("tab", SpawnableDefinition.Category.BLOCKS)],
		["hologram", behind, preview.global_position + Vector3(0.0, 0.5, 0.0)],
		["spawned", Vector3(4.6, 5.4, -2.6), Vector3(-0.5, 0.0, 2.6)],
	]
