class_name Grabbable
extends RigidBody3D
## A physical object the player can grab with one or both hands. It keeps its real
## mass (heavy objects lag), records its velocity while held and applies the averaged
## velocity on release, which gives consistent throws.

signal grabbed(grabber: HandGrabber)
signal released(grabber: HandGrabber)

## Hint for UI and AI: too heavy to handle comfortably with one hand.
@export var two_handed := false
@export var grab_enabled := true
@export var throw_velocity_scale := 1.0
@export var max_throw_speed := 25.0
@export_range(2, 20) var velocity_samples := 6

var holders: Array[HandGrabber] = []

var _linear_history := PackedVector3Array()
var _angular_history := PackedVector3Array()
var _history_count := 0
var _history_index := 0
var _loose_layer := Layers.PROPS
var _loose_mask := Layers.PROP_MASK
var _loose_continuous_cd := false


func _ready() -> void:
	# Bodies left on the engine default layer become props.
	if collision_layer == 1:
		collision_layer = Layers.PROPS
		collision_mask = Layers.PROP_MASK
	contact_monitor = true
	max_contacts_reported = maxi(max_contacts_reported, 4)
	body_entered.connect(_on_body_entered)
	_linear_history.resize(velocity_samples)
	_angular_history.resize(velocity_samples)


func is_held() -> bool:
	return not holders.is_empty()


## Nearest enabled grab point within max_distance of position, or null.
## Primary points win over secondary points at similar distances (2 cm bias).
func find_grab_point(position: Vector3, max_distance: float) -> GrabPoint:
	var best: GrabPoint = null
	var best_score := INF
	for point in _grab_points(self):
		var d := position.distance_to(point.global_position)
		if d > max_distance:
			continue
		var score := d - (0.02 if point.primary else 0.0)
		if score < best_score:
			best_score = score
			best = point
	return best


func _grab_points(node: Node) -> Array[GrabPoint]:
	var result: Array[GrabPoint] = []
	for child in node.get_children():
		if child is GrabPoint:
			result.append(child)
		if not (child is CollisionObject3D):
			result.append_array(_grab_points(child))
	return result


func notify_grabbed(grabber: HandGrabber) -> void:
	if holders.has(grabber):
		return
	var first := holders.is_empty()
	holders.append(grabber)
	if first:
		_history_count = 0
		_history_index = 0
		_loose_layer = collision_layer
		_loose_mask = collision_mask
		_loose_continuous_cd = continuous_cd
		collision_layer = Layers.HELD
		collision_mask = Layers.HELD_MASK
		continuous_cd = true
		can_sleep = false
		sleeping = false
	_recalculate_loads()
	grabbed.emit(grabber)


func notify_released(grabber: HandGrabber, apply_throw: bool) -> void:
	if not holders.has(grabber):
		return
	holders.erase(grabber)
	_recalculate_loads()
	if holders.is_empty():
		collision_layer = _loose_layer
		collision_mask = _loose_mask
		continuous_cd = _loose_continuous_cd
		can_sleep = true
		if apply_throw and _history_count > 0:
			linear_velocity = (_average(_linear_history) * throw_velocity_scale).limit_length(max_throw_speed)
			angular_velocity = _average(_angular_history)
	released.emit(grabber)


func _recalculate_loads() -> void:
	var count := holders.size()
	if count == 0:
		return
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	var own_inertia := 0.0
	var center := global_position
	if state != null:
		var inverse := state.inverse_inertia
		for i in 3:
			if inverse[i] > 1e-9:
				own_inertia = maxf(own_inertia, 1.0 / inverse[i])
		center = global_position + state.center_of_mass
	for holder in holders:
		var d := holder.global_position.distance_to(center)
		var inertia := own_inertia + mass * d * d
		holder.hand.set_held_load(mass / count, inertia / count)


func _physics_process(_delta: float) -> void:
	if holders.is_empty():
		return
	_linear_history[_history_index] = linear_velocity
	_angular_history[_history_index] = angular_velocity
	_history_index = (_history_index + 1) % velocity_samples
	_history_count = mini(_history_count + 1, velocity_samples)


func _average(samples: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for i in _history_count:
		sum += samples[i]
	return sum / float(_history_count)


func _on_body_entered(_body: Node) -> void:
	if holders.is_empty():
		return
	var speed := linear_velocity.length()
	if speed < 0.2:
		return
	var t := clampf(speed * mass / (mass * 2.0 + 0.5), 0.0, 1.0)
	for holder in holders:
		holder.hand.haptic(lerpf(0.1, 1.0, t), 0.03)
