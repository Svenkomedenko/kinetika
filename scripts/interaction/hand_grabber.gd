class_name HandGrabber
extends Node3D
## Palm of a PhysicsHand (must be its child). When the grip is squeezed it grabs the
## nearest Grabbable around the palm and attaches it with a locked Generic6DOFJoint3D,
## so the object keeps its mass. It releases (and throws) when the grip opens.
##
## Palm frame: -Z along the fingers, +Y out of the back of the hand.
##
## When no Grabbable is in reach but static geometry is, the hand grabs the world
## instead: it freezes in place and reports a climb (the player body pulls itself
## toward the frozen hand when the arm moves).

signal climb_started(grabber: HandGrabber)
signal climb_ended(grabber: HandGrabber)

@export var grab_radius := 0.07
@export_range(0.0, 1.0) var grip_press := 0.6
@export_range(0.0, 1.0) var grip_release := 0.4
## A grab point closer than this snaps the object into the palm.
@export var snap_distance := 0.1
## Hand-object collisions stay disabled after release until they separate,
## at most this long (seconds).
@export var collision_restore_timeout := 0.5
## Layers that can be climbed by grabbing them.
@export_flags_3d_physics var climb_mask := Layers.ENVIRONMENT
## A climb ends when the controller gets this far from the frozen hand (metres).
@export var climb_break_distance := 0.9

var hand: PhysicsHand
var held: Grabbable
var joint: Generic6DOFJoint3D
var climbing := false

var _grip_down := false
var _restoring := {}  # Grabbable -> seconds left
var _climb_anchor := Vector3.ZERO


func _ready() -> void:
	hand = get_parent() as PhysicsHand
	assert(hand != null, "HandGrabber must be a child of a PhysicsHand")
	hand.teleporting.connect(_on_hand_teleporting)


func _exit_tree() -> void:
	release(false)


func _physics_process(delta: float) -> void:
	var grip := hand.get_grip()
	if not _grip_down and grip >= grip_press:
		_grip_down = true
		try_grab()
	elif _grip_down and grip <= grip_release:
		_grip_down = false
		release(true)
	if climbing and hand.target != null \
			and hand.global_position.distance_to(hand.target.global_position) > climb_break_distance:
		release(false)
	_update_restoring(delta)


func try_grab() -> bool:
	if held != null or climbing:
		return false
	var best := _find_candidate()
	if best != null:
		_attach(best)
		return true
	if climb_mask != 0 and _touches_climbable():
		_start_climb()
		return true
	return false


## Offset that would bring the controller back to where the climb started.
func climb_offset() -> Vector3:
	if not climbing or hand.target == null:
		return Vector3.ZERO
	return _climb_anchor - hand.target.global_position


func _touches_climbable() -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = grab_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = climb_mask
	query.exclude = [hand.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _start_climb() -> void:
	climbing = true
	_climb_anchor = hand.target.global_position if hand.target != null else hand.global_position
	hand.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	hand.freeze = true
	hand.linear_velocity = Vector3.ZERO
	hand.angular_velocity = Vector3.ZERO
	hand.haptic(0.4, 0.05)
	climb_started.emit(self)


func _stop_climb() -> void:
	climbing = false
	hand.freeze = false
	hand.linear_velocity = Vector3.ZERO
	hand.angular_velocity = Vector3.ZERO
	climb_ended.emit(self)


func _find_candidate() -> Grabbable:
	var sphere := SphereShape3D.new()
	sphere.radius = grab_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = Layers.GRAB_QUERY
	query.exclude = [hand.get_rid()]
	var best: Grabbable = null
	var best_distance := INF
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		var candidate := hit.get("collider") as Grabbable
		if candidate == null or not candidate.grab_enabled or candidate.holders.has(self):
			continue
		var d := global_position.distance_to(candidate.global_position)
		if d < best_distance:
			best_distance = d
			best = candidate
	return best


func release(apply_throw: bool) -> void:
	if climbing:
		_stop_climb()
	if held == null:
		return
	var released := held
	held = null
	if joint != null:
		# queue_free() is deferred: detach the bodies first so the joint stops acting now.
		joint.node_a = NodePath()
		joint.node_b = NodePath()
		joint.queue_free()
		joint = null
	hand.set_held_load(0.0, 0.0)
	released.notify_released(self, apply_throw)
	_restoring[released] = collision_restore_timeout


func _attach(target: Grabbable) -> void:
	var point := target.find_grab_point(global_position, snap_distance)
	if point != null and not target.is_held():
		_align_to_palm(target, point)

	hand.add_collision_exception_with(target)
	_restoring.erase(target)

	joint = Generic6DOFJoint3D.new()
	joint.name = "GrabJoint"
	joint.exclude_nodes_from_collision = true
	hand.add_child(joint)
	joint.global_transform = global_transform
	# Every linear and angular axis keeps its default zero-width limit: fully locked.
	joint.node_a = joint.get_path_to(hand)
	joint.node_b = joint.get_path_to(target)

	held = target
	target.notify_grabbed(self)
	hand.haptic(0.3, 0.05)


func _align_to_palm(target: Grabbable, point: GrabPoint) -> void:
	var point_local := target.global_transform.affine_inverse() * point.global_transform
	target.global_transform = global_transform * point_local.affine_inverse()
	target.linear_velocity = hand.linear_velocity
	target.angular_velocity = hand.angular_velocity


func _update_restoring(delta: float) -> void:
	if _restoring.is_empty():
		return
	for body in _restoring.keys():
		if not is_instance_valid(body):
			_restoring.erase(body)
			continue
		var target := body as Grabbable
		if target == held:
			_restoring.erase(body)
			continue
		var left: float = _restoring[body] - delta
		if left <= 0.0 or not hand.overlaps_body(target):
			hand.remove_collision_exception_with(target)
			_restoring.erase(body)
		else:
			_restoring[body] = left


func _on_hand_teleporting(_hand: PhysicsHand) -> void:
	release(false)
