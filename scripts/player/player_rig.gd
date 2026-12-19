class_name PlayerRig
extends Node3D
## Player rig: XROrigin3D with the headset camera and both controllers, plus the two
## physics hands. The hands are children of the rig, not of the origin, so they are
## moved only by physics (the origin will move with locomotion in M2).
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

var _poses_resolved := false


func _ready() -> void:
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

	left_hand = _make_hand("LeftHand", PhysicsHand.HandSide.LEFT, left_controller)
	right_hand = _make_hand("RightHand", PhysicsHand.HandSide.RIGHT, right_controller)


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
