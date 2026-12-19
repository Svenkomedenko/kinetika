class_name PhysicsHand
extends RigidBody3D
## Physical hand: a rigid body driven toward the controller pose by a force-limited
## PD controller. It collides with the world (cannot pass through walls) and, because
## force and torque are capped, heavy held objects lag behind and need a second hand.

## Emitted just before the hand is teleported back to the controller.
signal teleporting(hand: PhysicsHand)

enum HandSide { LEFT, RIGHT }

@export var side: HandSide = HandSide.LEFT
## Pose target, normally the XRController3D of this hand.
@export var target: Node3D:
	set(value):
		target = value
		_has_previous_target = false
## Source of grip input and haptics. May be null (tests, desktop).
@export var controller: XRController3D

@export_group("Tracking")
@export var position_frequency := 15.0
@export var position_damping := 1.0
@export var rotation_frequency := 20.0
@export var rotation_damping := 1.0
## Maximum force in newtons. One hand holds roughly max_force / 9.81 kg against gravity.
@export var max_force := 450.0
@export var max_torque := 30.0

@export_group("Recovery")
## A hand that stays further than this from the controller for reset_delay seconds
## is teleported back.
@export var reset_distance := 0.6
@export var reset_delay := 0.5

@export_group("Haptics")
@export var haptic_min_speed := 0.3
@export var haptic_max_speed := 3.0

## Grip value used instead of the controller when >= 0 (tests, desktop debugging).
var grip_override := -1.0

var _held_mass := 0.0
var _held_inertia := 0.0
var _previous_target := Transform3D.IDENTITY
var _has_previous_target := false
var _far_timer := 0.0
var _teleport_pending := true
var _wants_teleport := false
var _previous_contacts := 0
var _previous_speed := 0.0
var _gravity := Vector3.DOWN * 9.8


func _ready() -> void:
	gravity_scale = 0.0
	can_sleep = false
	continuous_cd = true
	collision_layer = Layers.PLAYER_HAND
	collision_mask = Layers.HAND_MASK
	contact_monitor = true
	max_contacts_reported = 4
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) \
		* (ProjectSettings.get_setting("physics/3d/default_gravity_vector", Vector3.DOWN) as Vector3)


## Share of a held object's mass (kg) and inertia (kg m^2) this hand carries.
## Set by the grab system.
func set_held_load(held_mass: float, held_inertia: float) -> void:
	_held_mass = maxf(0.0, held_mass)
	_held_inertia = maxf(0.0, held_inertia)


func get_held_mass() -> float:
	return _held_mass


func get_grip() -> float:
	if grip_override >= 0.0:
		return grip_override
	if controller != null and controller.get_has_tracking_data():
		return controller.get_float(&"grip")
	return 0.0


func haptic(amplitude: float, duration: float) -> void:
	if controller != null:
		controller.trigger_haptic_pulse(&"haptic", 0.0, clampf(amplitude, 0.0, 1.0), duration, 0.0)


## Releases anything held and teleports the hand to the target.
func request_teleport() -> void:
	_wants_teleport = true


func _physics_process(_delta: float) -> void:
	# Joint changes are not made from inside _integrate_forces: release here first.
	if _wants_teleport:
		_wants_teleport = false
		teleporting.emit(self)
		_teleport_pending = true


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if target == null or not target.is_inside_tree():
		return
	var dt := state.step
	var goal := target.global_transform.orthonormalized()

	if _teleport_pending:
		_teleport_pending = false
		_far_timer = 0.0
		state.transform = goal
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_previous_target = goal
		_has_previous_target = true
		return

	var target_velocity := Vector3.ZERO
	var target_angular_velocity := Vector3.ZERO
	if _has_previous_target:
		target_velocity = (goal.origin - _previous_target.origin) / dt
		target_angular_velocity = StablePD.angular_velocity_from_delta(_previous_target.basis, goal.basis, dt)
	_previous_target = goal
	_has_previous_target = true

	var current := state.transform
	_far_timer = _far_timer + dt if current.origin.distance_to(goal.origin) > reset_distance else 0.0
	if _far_timer > reset_delay:
		_far_timer = 0.0
		_wants_teleport = true

	# Linear: PD acceleration scaled by the carried mass plus gravity compensation
	# for the held share. The hand itself has no gravity.
	var acceleration := StablePD.acceleration(goal.origin - current.origin,
		target_velocity - state.linear_velocity, position_frequency, position_damping, dt)
	var force := acceleration * (mass + _held_mass) - _gravity * _held_mass
	state.apply_central_force(force.limit_length(max_force))

	# Angular: PD angular acceleration through the hand inertia plus the held share.
	var angular_acceleration := StablePD.acceleration(StablePD.rotation_error(current.basis, goal.basis),
		target_angular_velocity - state.angular_velocity, rotation_frequency, rotation_damping, dt)
	var torque := StablePD.torque_for(state, angular_acceleration) + angular_acceleration * _held_inertia
	state.apply_torque(torque.limit_length(max_torque))

	_update_impact_haptics(state)


func _update_impact_haptics(state: PhysicsDirectBodyState3D) -> void:
	var contacts := state.get_contact_count()
	if contacts > _previous_contacts and _previous_speed >= haptic_min_speed:
		var t := inverse_lerp(haptic_min_speed, haptic_max_speed, _previous_speed)
		haptic(lerpf(0.1, 1.0, clampf(t, 0.0, 1.0)), 0.04)
	_previous_contacts = contacts
	_previous_speed = state.linear_velocity.length()


## True when any collision shape of this hand overlaps the given body.
func overlaps_body(body: CollisionObject3D) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = body.collision_layer
	query.margin = 0.005
	for child in get_children():
		var shape_node := child as CollisionShape3D
		if shape_node == null or shape_node.shape == null or shape_node.disabled:
			continue
		query.shape = shape_node.shape
		query.transform = shape_node.global_transform
		for hit in space.intersect_shape(query, 8):
			if hit.get("collider") == body:
				return true
	return false
