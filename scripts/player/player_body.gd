class_name PlayerBody
extends Node3D
## Physical player body: a locomotion ball and a torso capsule joined by a "knee".
##
## The ball (rolling, driven by a torque-limited motor) carries the body over steps
## and ramps. The torso (rotation locked) collides with the world at chest and head
## height. The "knee" is a pair of stable PD springs applied as equal and opposite
## forces: a stiff horizontal one keeps the torso above the ball, and a vertical one
## whose rest length follows the real head height, so crouching in real life lowers
## the body. (A Generic6DOFJoint3D with a free axis proved unreliable under Jolt.)
##
## The body is authoritative: every physics step the XROrigin3D is moved so that the
## headset stays on top of the torso. Walking into a wall in real life therefore
## pushes the view back instead of letting the head pass through.

signal jumped
signal landed

const BALL_RADIUS := 0.2
const TORSO_RADIUS := 0.17
const TORSO_HEIGHT := 0.8
const BALL_MASS := 15.0
const TORSO_MASS := 55.0
## Distance from the eyes to the top of the head.
const HEAD_TOP := 0.1

@export_group("Legs")
## Stiffness of the horizontal coupling between torso and ball.
@export var hip_frequency := 12.0
@export var leg_frequency := 5.0
@export var leg_damping := 1.0
@export var min_leg := 0.35
@export var max_leg := 1.3
## How far the crouch button lowers the body (metres).
@export var crouch_drop := 0.5

@export_group("Movement")
@export var max_ball_torque := 160.0
@export var jump_speed := 3.6
@export var air_control := 0.25
## Gain of the torso following the real head position (1/s).
@export var head_follow_gain := 10.0
@export var head_follow_max_speed := 3.0
## The head may lean this far from the torso before the view is pushed back.
@export var lean_tolerance := 0.15
## Steps up to this height are climbed with a lift assist (the ball alone could not).
@export var max_step := 0.32
@export var step_lift_speed := 1.8

@export_group("Climbing")
@export var climb_frequency := 4.0
@export var max_climb_force := 1800.0

var origin: XROrigin3D
var camera: XRCamera3D
var ball: RigidBody3D
var torso: RigidBody3D

## Desired horizontal velocity from the stick, in world space (set by PlayerRig).
var move_velocity := Vector3.ZERO
var crouching := false
var grounded := false
var climbing := false

var _climbers: Array[HandGrabber] = []
var _jump_requested := false
var _crouch_amount := 0.0
var _gravity := Vector3.DOWN * 9.8
var _was_grounded := true
var _previous_torso := Vector3.ZERO
var _brake_timer := 0.0


## Builds the bodies under this node with the feet at `feet` (world position).
func setup(xr_origin: XROrigin3D, xr_camera: XRCamera3D, feet: Vector3) -> void:
	origin = xr_origin
	camera = xr_camera
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) \
		* (ProjectSettings.get_setting("physics/3d/default_gravity_vector", Vector3.DOWN) as Vector3)
	process_physics_priority = -10

	var body_mask := Layers.ENVIRONMENT | Layers.PROPS | Layers.ENEMY | Layers.ENEMY_RAGDOLL | Layers.PROJECTILE

	ball = RigidBody3D.new()
	ball.name = "LocoBall"
	ball.mass = BALL_MASS
	ball.collision_layer = Layers.PLAYER_BODY
	ball.collision_mask = body_mask
	ball.can_sleep = false
	ball.continuous_cd = true
	var ball_material := PhysicsMaterial.new()
	ball_material.friction = 1.0
	ball_material.rough = true
	ball_material.bounce = 0.0
	ball.physics_material_override = ball_material
	var ball_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = BALL_RADIUS
	ball_shape.shape = sphere
	ball.add_child(ball_shape)
	add_child(ball)
	ball.global_position = feet + Vector3.UP * BALL_RADIUS

	torso = RigidBody3D.new()
	torso.name = "Torso"
	torso.mass = TORSO_MASS
	torso.collision_layer = Layers.PLAYER_BODY
	torso.collision_mask = body_mask
	torso.can_sleep = false
	torso.axis_lock_angular_x = true
	torso.axis_lock_angular_y = true
	torso.axis_lock_angular_z = true
	var torso_material := PhysicsMaterial.new()
	torso_material.friction = 0.0
	torso_material.bounce = 0.0
	torso.physics_material_override = torso_material
	var torso_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = TORSO_RADIUS
	capsule.height = TORSO_HEIGHT
	torso_shape.shape = capsule
	torso.add_child(torso_shape)
	add_child(torso)
	torso.global_position = ball.global_position + Vector3.UP * _leg_target(1.7)
	_previous_torso = torso.global_position

	ball.add_collision_exception_with(torso)


## Moves the whole body so the feet are at `feet`, with no velocity.
func teleport(feet: Vector3) -> void:
	var leg := torso.global_position.y - ball.global_position.y
	for body in [ball, torso]:
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
	ball.global_position = feet + Vector3.UP * BALL_RADIUS
	torso.global_position = ball.global_position + Vector3.UP * leg
	_previous_torso = torso.global_position


func request_jump() -> void:
	_jump_requested = true


## Hand grabbers that hold static geometry pull the body (see HandGrabber climbing).
func add_climber(grabber: HandGrabber) -> void:
	if not _climbers.has(grabber):
		_climbers.append(grabber)


func remove_climber(grabber: HandGrabber) -> void:
	_climbers.erase(grabber)


func get_velocity() -> Vector3:
	return torso.linear_velocity


## World position of the feet (bottom of the ball).
func get_feet() -> Vector3:
	return ball.global_position - Vector3.UP * BALL_RADIUS


func _physics_process(delta: float) -> void:
	if ball == null:
		return
	_update_grounded()
	_crouch_amount = move_toward(_crouch_amount, crouch_drop if crouching else 0.0, delta * 2.5)
	climbing = not _climbers.is_empty()
	if climbing:
		_apply_climbing(delta)
	else:
		_apply_locomotion(delta)
	_apply_leg_spring(delta)
	if _jump_requested:
		_jump_requested = false
		if grounded and not climbing:
			torso.linear_velocity.y = jump_speed
			ball.linear_velocity.y = jump_speed
			grounded = false
			jumped.emit()


func _process(delta: float) -> void:
	# Runs after the frame's physics steps, right before rendering.
	if ball != null:
		_follow_with_origin(delta)


## Head height above the floor (origin), as tracked by the headset.
func _head_height() -> float:
	return camera.position.y


func _leg_target(head_height: float) -> float:
	var torso_center := head_height + HEAD_TOP - TORSO_HEIGHT * 0.5 - _crouch_amount
	return clampf(torso_center - BALL_RADIUS, min_leg, max_leg)


func _update_grounded() -> void:
	var from := ball.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (BALL_RADIUS + 0.08),
		Layers.ENVIRONMENT | Layers.PROPS | Layers.ENEMY | Layers.ENEMY_RAGDOLL, [ball.get_rid(), torso.get_rid()])
	grounded = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if grounded and not _was_grounded:
		landed.emit()
	_was_grounded = grounded


func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _apply_locomotion(delta: float) -> void:
	# Real walking: the torso follows the headset horizontally.
	var head_offset := _horizontal(camera.global_position - torso.global_position)
	var follow := (head_offset * head_follow_gain).limit_length(head_follow_max_speed)
	var target := move_velocity + follow
	if grounded and target.length() > 0.2:
		_step_assist(target)
	if grounded:
		# Rolling without slipping: v = w x (r * up)  =>  w = (up x v) / r.
		var target_spin := Vector3.UP.cross(target) / BALL_RADIUS
		var spin := ball.angular_velocity
		spin.y = 0.0
		# Effective inertia about the contact point: the whole body moves with the ball.
		var inertia := 0.4 * BALL_MASS * BALL_RADIUS * BALL_RADIUS \
			+ (BALL_MASS + TORSO_MASS) * BALL_RADIUS * BALL_RADIUS
		var torque := (target_spin - spin) * inertia / delta * 0.5
		ball.apply_torque(torque.limit_length(max_ball_torque))
	else:
		var velocity := _horizontal(torso.linear_velocity)
		var force := (target - velocity) * (BALL_MASS + TORSO_MASS) * air_control / maxf(delta, 1e-4) * 0.1
		torso.apply_central_force(force.limit_length(300.0))


## A low ray (ankle) hits an obstacle ahead but a high ray (max_step) does not:
## it is a step, so lift the ball onto it.
func _step_assist(target: Vector3) -> void:
	var direction := target.normalized()
	var feet := get_feet()
	var space := get_world_3d().direct_space_state
	var exclude := [ball.get_rid(), torso.get_rid()]
	var reach := BALL_RADIUS + 0.12
	var low := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.04, feet + Vector3.UP * 0.04 + direction * reach,
		Layers.ENVIRONMENT, exclude)
	var low_hit := space.intersect_ray(low)
	if low_hit.is_empty() or (low_hit.normal as Vector3).y > 0.5:
		return  # nothing ahead, or a walkable slope
	var high := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * max_step, feet + Vector3.UP * max_step + direction * reach,
		Layers.ENVIRONMENT, exclude)
	if not space.intersect_ray(high).is_empty():
		return  # a wall, not a step
	if ball.linear_velocity.y < step_lift_speed:
		ball.linear_velocity.y = step_lift_speed


func _apply_climbing(delta: float) -> void:
	# Move the body so each climbing controller returns to where it grabbed:
	# pulling the arm down lifts the body.
	var offset := Vector3.ZERO
	for grabber in _climbers:
		offset += grabber.climb_offset()
	offset /= float(_climbers.size())
	var total_mass := BALL_MASS + TORSO_MASS
	var acceleration := StablePD.acceleration(offset, -torso.linear_velocity, climb_frequency, 1.0, delta)
	var force := (acceleration - _gravity) * total_mass
	torso.apply_central_force(force.limit_length(max_climb_force))
	ball.angular_velocity = ball.angular_velocity.lerp(Vector3.ZERO, 0.2)


func _apply_leg_spring(delta: float) -> void:
	var length := torso.global_position.y - ball.global_position.y
	var relative_velocity := torso.linear_velocity.y - ball.linear_velocity.y
	var reduced_mass := TORSO_MASS * BALL_MASS / (TORSO_MASS + BALL_MASS)
	var acceleration := StablePD.acceleration(Vector3(0.0, _leg_target(_head_height()) - length, 0.0),
		Vector3(0.0, -relative_velocity, 0.0), leg_frequency, leg_damping, delta).y
	# On the ground the legs carry the torso's weight and can push but barely pull.
	# Hanging (climbing) or in the air they are a pure spring that also lifts the ball.
	var force := acceleration * reduced_mass
	if grounded and not climbing:
		force = clampf(force + TORSO_MASS * -_gravity.y, -200.0, 3000.0)
	else:
		force = clampf(force, -2000.0, 2000.0)
	torso.apply_central_force(Vector3.UP * force)
	ball.apply_central_force(Vector3.DOWN * force)
	# Horizontal: keep the torso above the ball.
	var offset := _horizontal(ball.global_position - torso.global_position)
	var velocity := _horizontal(ball.linear_velocity - torso.linear_velocity)
	var hip := StablePD.acceleration(offset, velocity, hip_frequency, 1.0, delta) * reduced_mass
	hip = hip.limit_length(6000.0)
	torso.apply_central_force(hip)
	ball.apply_central_force(-hip)


func _follow_with_origin(delta: float) -> void:
	# Carry the view along: on the ground by the commanded (stick) motion only, so that
	# unintended drift (sliding, pushes) makes the body walk back under the head; while
	# climbing or in the air by the body's actual motion.
	var actual := _horizontal(torso.global_position - _previous_torso)
	_previous_torso = torso.global_position
	if not grounded or climbing:
		origin.global_position += actual
	elif move_velocity.length() > 0.05:
		origin.global_position += move_velocity * delta
		_brake_timer = 0.5
	elif _brake_timer > 0.0:
		# Stick just released: follow the body while it brakes.
		_brake_timer -= delta
		origin.global_position += actual
	# ... and keep the head within lean_tolerance of the torso (wall push-back).
	var head := _horizontal(camera.global_position - torso.global_position)
	if head.length() > lean_tolerance:
		var push := head - head.normalized() * lean_tolerance
		origin.global_position -= push
	# Vertical: the tracking floor follows the feet, lowered while crouching.
	var p := origin.global_position
	p.y = get_feet().y - _crouch_amount
	origin.global_position = p
