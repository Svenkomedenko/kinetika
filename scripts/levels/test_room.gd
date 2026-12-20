extends Node3D
## Test room: floor, walls, a table, a 1 kg cube and a 25 kg block (M1); stairs,
## a 30 degree ramp, a 1.5 m climbing ledge and the comfort panel (M2); the spawn
## service, hologram preview and wrist spawn menu (M5); plus a performance readout.
## All geometry is placeholder (TODO) until the Spline hub scene and the Mint props
## arrive (M3, M4).

const ROOM_HALF := 5.0
const ROOM_HEIGHT := 3.0
const RESPAWN_BELOW := -5.0

var rig: PlayerRig
var cube: Grabbable
var block: Grabbable
var comfort_panel: ComfortPanel
var spawn_service: SpawnService
var spawn_preview: SpawnPreview
var wrist_menu: WristMenu
var _stats: Label3D
var _stats_timer := 0.0
var _spawns := {}  # Grabbable -> Transform3D


func _ready() -> void:
	_build_lighting()
	_build_room()
	cube = _spawn_box("TODO_placeholder_cube_1kg", Vector3(0.1, 0.1, 0.1), 1.0,
		Palette.ORANGE, Vector3(0.0, 0.81, -0.65), 0.6, 0.1)
	block = _spawn_box("TODO_placeholder_block_25kg", Vector3(0.4, 0.4, 0.4), 25.0,
		Palette.OFFWHITE, Vector3(0.9, 0.201, -1.1), 0.8, 0.0)
	block.two_handed = true
	rig = PlayerRig.new()
	rig.name = "PlayerRig"
	add_child(rig)
	_build_spawning()


func _physics_process(_delta: float) -> void:
	for body in _spawns.keys():
		var prop := body as Grabbable
		if prop.global_position.y < RESPAWN_BELOW and not prop.is_held():
			prop.global_transform = _spawns[body]
			prop.linear_velocity = Vector3.ZERO
			prop.angular_velocity = Vector3.ZERO


func _process(delta: float) -> void:
	_stats_timer -= delta
	if _stats_timer > 0.0 or _stats == null:
		return
	_stats_timer = 0.5
	_stats.text = "KINETIKA M5\n%d FPS  |  fizika %d Hz\nstvoreno %d/%d" % [
		Engine.get_frames_per_second(), Engine.physics_ticks_per_second,
		spawn_service.count(), SpawnService.MAX_OBJECTS]


## Spawn menu on the left wrist, hologram in front of the right hand.
func _build_spawning() -> void:
	spawn_service = SpawnService.new()
	spawn_service.name = "Spawned"
	add_child(spawn_service)
	spawn_preview = SpawnPreview.new()
	spawn_preview.name = "SpawnPreview"
	spawn_preview.setup(spawn_service, rig.right_controller, rig.right_hand)
	add_child(spawn_preview)
	wrist_menu = WristMenu.new()
	wrist_menu.name = "WristMenu"
	wrist_menu.setup(rig, spawn_service, spawn_preview)
	add_child(wrist_menu)
	spawn_preview.spawned.connect(func(_body: Grabbable) -> void: wrist_menu._refresh_labels())
	spawn_preview.cancelled.connect(wrist_menu._refresh_labels)


func _build_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Palette.GRAPHITE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 12.0
	add_child(sun)


func _build_room() -> void:
	var floor_material := Palette.material(Palette.GUNMETAL, 0.9)
	var wall_material := Palette.material(Palette.GRAPHITE.lightened(0.15), 0.9)
	var h := ROOM_HALF
	_static_box("TODO_placeholder_floor", Vector3(h * 2.0, 0.2, h * 2.0), Vector3(0.0, -0.1, 0.0), floor_material)
	_static_box("TODO_placeholder_wall_n", Vector3(h * 2.0, ROOM_HEIGHT, 0.2), Vector3(0.0, ROOM_HEIGHT / 2.0, -h), wall_material)
	_static_box("TODO_placeholder_wall_s", Vector3(h * 2.0, ROOM_HEIGHT, 0.2), Vector3(0.0, ROOM_HEIGHT / 2.0, h), wall_material)
	_static_box("TODO_placeholder_wall_e", Vector3(0.2, ROOM_HEIGHT, h * 2.0), Vector3(h, ROOM_HEIGHT / 2.0, 0.0), wall_material)
	_static_box("TODO_placeholder_wall_w", Vector3(0.2, ROOM_HEIGHT, h * 2.0), Vector3(-h, ROOM_HEIGHT / 2.0, 0.0), wall_material)
	# A wall within arm's reach on the left, for testing that hands cannot pass through.
	_static_box("TODO_placeholder_test_wall", Vector3(0.1, 2.2, 1.6), Vector3(-0.75, 1.1, -0.4), wall_material)
	# Table in front of the player.
	var table_material := Palette.material(Palette.OFFWHITE.darkened(0.2), 0.7)
	_static_box("TODO_placeholder_table", Vector3(1.2, 0.05, 0.6), Vector3(0.0, 0.735, -0.7), table_material)
	_static_box("TODO_placeholder_table_base", Vector3(0.9, 0.71, 0.4), Vector3(0.0, 0.355, -0.7), table_material)

	_build_movement_course(wall_material)

	comfort_panel = ComfortPanel.new()
	comfort_panel.name = "ComfortPanel"
	comfort_panel.position = Vector3(1.05, 1.25, 0.1)
	comfort_panel.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	add_child(comfort_panel)
	_static_box("TODO_placeholder_panel_back", Vector3(0.06, 0.8, 0.45), Vector3(1.1, 1.25, 0.1),
		Palette.material(Palette.GRAPHITE, 0.8))

	_stats = Label3D.new()
	_stats.name = "Stats"
	_stats.font_size = 48
	_stats.pixel_size = 0.0015
	_stats.modulate = Palette.TEAL
	_stats.outline_size = 0
	_stats.position = Vector3(0.0, 1.8, -h + 0.11)
	add_child(_stats)


## Stairs on the left, a 30 degree ramp on the right and a climbing ledge behind
## the start position.
func _build_movement_course(material: Material) -> void:
	var accent := Palette.material(Palette.ORANGE, 0.7)
	# Stairs: 6 steps of 0.15 m x 0.3 m going toward -Z, then a landing at 0.9 m.
	for i in 6:
		var height := 0.15 * (i + 1)
		_static_box("TODO_placeholder_step_%d" % (i + 1), Vector3(1.2, height, 0.3),
			Vector3(-3.0, height * 0.5, -1.0 - 0.3 * i), material)
	_static_box("TODO_placeholder_stairs_landing", Vector3(1.2, 0.9, 1.2), Vector3(-3.0, 0.45, -3.25), material)
	# Ramp: 30 degrees, rising toward -Z to a 1.0 m platform.
	var ramp_length := 2.0
	var angle := deg_to_rad(30.0)
	var rise := sin(angle) * ramp_length
	var run := cos(angle) * ramp_length
	var ramp := _static_box("TODO_placeholder_ramp_30", Vector3(1.4, 0.1, ramp_length),
		Vector3(3.0, rise * 0.5 - 0.05 * cos(angle), -1.0 - run * 0.5), material)
	ramp.rotation = Vector3(angle, 0.0, 0.0)
	_static_box("TODO_placeholder_ramp_platform", Vector3(1.4, rise, 1.2),
		Vector3(3.0, rise * 0.5, -1.0 - run - 0.6), material)
	# Climbing ledge: 1.5 m high, behind the player, with an orange lip to grab.
	_static_box("TODO_placeholder_ledge_1_5m", Vector3(2.0, 1.5, 1.0), Vector3(0.0, 0.75, 2.8), material)
	_static_box("TODO_placeholder_ledge_lip", Vector3(2.0, 0.04, 0.06), Vector3(0.0, 1.52, 2.33), accent)


func _static_box(node_name: String, size: Vector3, center: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Layers.ENVIRONMENT
	body.collision_mask = 0
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = material
	body.add_child(mesh)
	add_child(body)
	return body


func _spawn_box(node_name: String, size: Vector3, body_mass: float, color: Color, at: Vector3,
		friction: float, bounce: float) -> Grabbable:
	var prop := Grabbable.new()
	prop.name = node_name
	prop.mass = body_mass
	prop.collision_layer = Layers.PROPS
	prop.collision_mask = Layers.PROP_MASK
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = friction
	physics_material.bounce = bounce
	prop.physics_material_override = physics_material
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	prop.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	mesh.material_override = Palette.material(color, 0.6)
	prop.add_child(mesh)
	prop.position = at
	add_child(prop)
	_spawns[prop] = prop.global_transform
	return prop
