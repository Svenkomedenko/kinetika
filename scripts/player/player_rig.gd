class_name PlayerRig
extends Node3D
## Player rig: XROrigin3D with the headset camera and both controllers, the physical
## body (PlayerBody) and the two physics hands. The hands are children of the rig, not
## of the origin, so they are moved only by physics; the body moves the origin.
##
## Controls: left stick moves (click = sprint), right stick turns, A jumps,
## B toggles crouch, grip grabs objects or climbs static geometry.
##
## TODO(M3): replace the placeholder box hands with the Mint "player_hand" model.

const HAND_SIZE := Vector3(0.085, 0.045, 0.13)
const HAND_MASS := 1.0

var origin: XROrigin3D
var camera: XRCamera3D
var left_controller: XRController3D
var right_controller: XRController3D
var left_hand: PhysicsHand
var right_hand: PhysicsHand
var body: PlayerBody
var vignette: ComfortVignette

## When true, controller input is ignored and the fields below are used (tests, desktop).
var debug_input := false
var move_input := Vector2.ZERO
var turn_input := 0.0
var sprint_input := false

var _poses_resolved := false
var _snap_armed := true
var _jump_was_down := false
var _crouch_was_down := false
var _turn_rate := 0.0


func _ready() -> void:
	process_physics_priority = -20  # read input before the body moves
	origin = XROrigin3D.new()
	origin.name = "XROrigin"
	add_child(origin)

	camera = XRCamera3D.new()
	camera.name = "Head"
	camera.near = 0.05
	camera.far = 200.0
	camera.position = Vector3(0.0, 1.6, 0.0)  # desktop fallback; tracking overrides it
	origin.add_child(camera)
	camera.current = true

	left_controller = _make_controller("LeftController", &"left_hand", Vector3(-0.25, 1.1, -0.35))
	right_controller = _make_controller("RightController", &"right_hand", Vector3(0.25, 1.1, -0.35))

	vignette = ComfortVignette.new()
	vignette.name = "ComfortVignette"
	camera.add_child(vignette)

	body = PlayerBody.new()
	body.name = "Body"
	add_child(body)
	body.setup(origin, camera, global_position)

	left_hand = _make_hand("LeftHand", PhysicsHand.HandSide.LEFT, left_controller)
	right_hand = _make_hand("RightHand", PhysicsHand.HandSide.RIGHT, right_controller)
	for hand in [left_hand, right_hand]:
		var grabber := hand.get_node("Palm") as HandGrabber
		grabber.climb_started.connect(body.add_climber)
		grabber.climb_ended.connect(body.remove_climber)


func _physics_process(delta: float) -> void:
	if body == null:
		return
	if not debug_input:
		_read_controllers()
	var settings := ComfortSettings.get_active()
	# Movement direction: head or left-controller yaw, flattened to the floor.
	var reference := camera.global_basis if settings.move_relative_to_head else left_controller.global_basis
	var forward := Vector3(-reference.z.x, 0.0, -reference.z.z)
	var right := Vector3(reference.x.x, 0.0, reference.x.z)
	if forward.length_squared() < 1e-4:
		forward = Vector3(-origin.global_basis.z.x, 0.0, -origin.global_basis.z.z)
		right = Vector3(origin.global_basis.x.x, 0.0, origin.global_basis.x.z)
	var stick := move_input.limit_length(1.0)
	var speed := settings.move_speed * (settings.sprint_multiplier if sprint_input else 1.0)
	body.move_velocity = (right.normalized() * stick.x + forward.normalized() * stick.y) * speed
	_apply_turn(delta)
	var motion := maxf(stick.length(), absf(_turn_rate) / maxf(settings.smooth_turn_speed, 1.0))
	vignette.update_motion(motion, delta)


func _read_controllers() -> void:
	move_input = Vector2.ZERO
	turn_input = 0.0
	sprint_input = false
	if left_controller.get_has_tracking_data():
		move_input = _deadzone(left_controller.get_vector2(&"primary"))
		sprint_input = left_controller.is_button_pressed(&"primary_click")
	if right_controller.get_has_tracking_data():
		turn_input = _deadzone(right_controller.get_vector2(&"primary")).x
		var jump := right_controller.is_button_pressed(&"ax_button")
		if jump and not _jump_was_down:
			body.request_jump()
		_jump_was_down = jump
		var crouch := right_controller.is_button_pressed(&"by_button")
		if crouch and not _crouch_was_down:
			body.crouching = not body.crouching
		_crouch_was_down = crouch


func _deadzone(v: Vector2, dead := 0.15) -> Vector2:
	var length := v.length()
	if length < dead:
		return Vector2.ZERO
	return v / length * minf(1.0, (length - dead) / (1.0 - dead))


func _apply_turn(delta: float) -> void:
	var settings := ComfortSettings.get_active()
	_turn_rate = 0.0
	if settings.turn_mode == ComfortSettings.TurnMode.SNAP:
		if _snap_armed and absf(turn_input) > 0.7:
			_snap_armed = false
			turn(-signf(turn_input) * deg_to_rad(settings.snap_angle))
		elif absf(turn_input) < 0.3:
			_snap_armed = true
	elif absf(turn_input) > 0.0:
		_turn_rate = -turn_input * settings.smooth_turn_speed
		turn(deg_to_rad(_turn_rate) * delta)


## Places the player with the feet at `feet`, looking along `yaw` (radians, 0 = -Z).
func teleport(feet: Vector3, yaw: float) -> void:
	body.teleport(feet)
	var camera_yaw := camera.basis.get_euler().y
	var t := Transform3D(Basis(Vector3.UP, yaw - camera_yaw), feet)
	origin.global_transform = t
	var head := camera.global_position
	origin.global_position += Vector3(feet.x - head.x, 0.0, feet.z - head.z)
	left_hand.request_teleport()
	right_hand.request_teleport()


## Rotates the player about the vertical axis through the head.
func turn(angle: float) -> void:
	var pivot := camera.global_position
	var t := origin.global_transform
	t.origin -= pivot
	t = Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) * t
	t.origin += pivot
	origin.global_transform = t


func _process(_delta: float) -> void:
	if not _poses_resolved:
		_poses_resolved = _resolve_pose(left_controller) and _resolve_pose(right_controller)


## OpenXR exposes the action map's pose actions on the hand trackers. Depending on the
## runtime the grip pose is called "grip" or "grip_pose": use whichever exists.
func _resolve_pose(controller: XRController3D) -> bool:
	var tracker := XRServer.get_tracker(controller.tracker) as XRPositionalTracker
	if tracker == null:
		return false
	for pose_name in [&"grip", &"grip_pose"]:
		if tracker.has_pose(pose_name):
			controller.pose = pose_name
			return true
	return false


func _make_controller(node_name: String, tracker: StringName, fallback: Vector3) -> XRController3D:
	var c := XRController3D.new()
	c.name = node_name
	c.tracker = tracker
	c.pose = &"grip"
	c.position = fallback
	origin.add_child(c)
	return c


func _make_hand(node_name: String, hand_side: PhysicsHand.HandSide, controller: XRController3D) -> PhysicsHand:
	var hand := PhysicsHand.new()
	hand.name = node_name
	hand.side = hand_side
	hand.mass = HAND_MASS
	var material := PhysicsMaterial.new()
	material.friction = 1.0
	material.bounce = 0.0
	hand.physics_material_override = material

	var shape := CollisionShape3D.new()
	shape.name = "Collider"
	var box := BoxShape3D.new()
	box.size = HAND_SIZE
	shape.shape = box
	hand.add_child(shape)

	var mesh := MeshInstance3D.new()
	mesh.name = "TODO_placeholder_hand"
	var box_mesh := BoxMesh.new()
	box_mesh.size = HAND_SIZE
	mesh.mesh = box_mesh
	mesh.material_override = Palette.material(Palette.GUNMETAL, 0.5, 0.6)
	hand.add_child(mesh)

	# Palm faces the inside of the hand: +X for the left grip pose, -X for the right.
	var palm := HandGrabber.new()
	palm.name = "Palm"
	var inward := 1.0 if hand_side == PhysicsHand.HandSide.LEFT else -1.0
	palm.position = Vector3(0.025 * inward, 0.0, 0.0)
	palm.basis = Basis(Vector3.BACK, deg_to_rad(90.0) * inward)
	hand.add_child(palm)

	var marker := MeshInstance3D.new()
	marker.name = "PalmMarker"
	var dot := SphereMesh.new()
	dot.radius = 0.012
	dot.height = 0.024
	marker.mesh = dot
	marker.material_override = Palette.material(Palette.TEAL, 0.4, 0.0, true)
	palm.add_child(marker)

	add_child(hand)
	hand.global_transform = controller.global_transform
	hand.controller = controller
	hand.target = controller
	return hand
