class_name SpawnPreview
extends Node3D
## Hologram of the object selected in the spawn menu. It floats in front of the
## right hand, stays upright and turns with the hand's heading. It is teal when the
## space is free and red when the object would overlap the world, another object or
## the player. Right trigger spawns (repeatedly), right thumbstick click cancels.

signal spawned(body: Grabbable)
signal cancelled

## Layers the placement must not overlap.
const BLOCK_MASK := Layers.ENVIRONMENT | Layers.PROPS | Layers.HELD | Layers.PLAYER_BODY
## Small lift so an object placed on a surface does not count as overlapping it.
const LIFT := 0.01
const TRIGGER_PRESS := 0.7
const TRIGGER_RELEASE := 0.3

var definition: SpawnableDefinition
var service: SpawnService
var controller: XRController3D
var hand: PhysicsHand
var valid := false
## Tests set this and drive trigger_input / cancel_input themselves.
var debug_input := false
var trigger_input := 0.0
var cancel_input := false

var _visual: Node3D
var _trigger_armed := false
var _cancel_was_down := false
var _ok_material: StandardMaterial3D
var _blocked_material: StandardMaterial3D


func _ready() -> void:
	_ok_material = _hologram_material(Palette.TEAL)
	_blocked_material = _hologram_material(Color("#FF3B30"))
	visible = false


func setup(spawn_service: SpawnService, right_controller: XRController3D, right_hand: PhysicsHand) -> void:
	service = spawn_service
	controller = right_controller
	hand = right_hand


func is_active() -> bool:
	return definition != null


func begin(new_definition: SpawnableDefinition) -> void:
	cancel(false)
	if new_definition == null or not new_definition.is_available():
		return
	definition = new_definition
	_visual = SpawnFactory.build_visual(definition, _ok_material)
	_visual.name = "Hologram"
	add_child(_visual)
	# Wait for the trigger to be released before the first spawn.
	_trigger_armed = false
	visible = true
	update_placement()


func cancel(emit := true) -> void:
	if _visual != null:
		_visual.queue_free()
		_visual = null
	var was_active := definition != null
	definition = null
	visible = false
	if emit and was_active:
		cancelled.emit()


## Where the object would be created: bottom centre, upright, facing the hand's
## heading, far enough in front of the palm that it does not touch the hand.
func placement() -> Transform3D:
	var source := hand.global_transform if hand != null else controller.global_transform
	var forward := -source.basis.z
	forward.y = 0.0
	if forward.length_squared() < 1e-4:
		forward = source.basis.y
		forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var size := definition.size
	var reach := 0.12 + Vector2(size.x, size.z).length() * 0.5
	var center := source.origin + forward * reach
	var basis := Basis.looking_at(-forward, Vector3.UP, true)
	return Transform3D(basis, Vector3(center.x, center.y - size.y * 0.5 + LIFT, center.z))


func update_placement() -> void:
	if definition == null:
		return
	global_transform = placement()
	var now_valid := _is_free(global_transform) and service.can_spawn(definition)
	if now_valid != valid or _visual.get_meta("state", -1) == -1:
		valid = now_valid
		_set_material(_visual, _ok_material if valid else _blocked_material)
		_visual.set_meta("state", 1 if valid else 0)


## Creates the object if the placement is free. Returns the new body or null.
func try_spawn() -> Grabbable:
	if definition == null:
		return null
	update_placement()
	if not valid:
		if hand != null:
			hand.haptic(0.2, 0.08)
		return null
	var body := service.spawn(definition, global_transform)
	if body != null:
		if hand != null:
			hand.haptic(0.6, 0.05)
		spawned.emit(body)
	return body


func _physics_process(_delta: float) -> void:
	if definition == null:
		return
	if not debug_input:
		_read_controller()
	if hand != null and _hand_busy():
		visible = false
		return
	visible = true
	update_placement()
	if cancel_input and not _cancel_was_down:
		_cancel_was_down = true
		cancel()
		return
	_cancel_was_down = cancel_input
	if _trigger_armed and trigger_input > TRIGGER_PRESS:
		_trigger_armed = false
		try_spawn()
	elif trigger_input < TRIGGER_RELEASE:
		_trigger_armed = true


func _read_controller() -> void:
	trigger_input = 0.0
	cancel_input = false
	if controller != null and controller.get_has_tracking_data():
		trigger_input = controller.get_float(&"trigger")
		cancel_input = controller.is_button_pressed(&"primary_click")


func _hand_busy() -> bool:
	var grabber := hand.get_node_or_null("Palm") as HandGrabber
	return grabber != null and (grabber.held != null or grabber.climbing)


func _is_free(at: Transform3D) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = BLOCK_MASK
	query.margin = 0.0
	for part in SpawnFactory.collision_parts(definition):
		query.shape = part.shape
		query.transform = at * (part.transform as Transform3D)
		if not space.intersect_shape(query, 1).is_empty():
			return false
	return true


static func _hologram_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color, 0.38)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


static func _set_material(node: Node, material: Material) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_override = material
	for child in node.get_children():
		_set_material(child, material)
