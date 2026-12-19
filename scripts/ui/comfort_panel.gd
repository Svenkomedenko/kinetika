class_name ComfortPanel
extends Node3D
## Wall panel with physical buttons for the comfort settings, pressed by touching
## them with a hand. Temporary until the wrist menu (M5) and the Spline UI kit.
## TODO(M5): replace the placeholder boxes with ui_kit.glb elements.

const BUTTON_SIZE := Vector3(0.32, 0.12, 0.04)
const COOLDOWN := 0.5

var _buttons := []  # [{area, label, action}]
var _cooldowns := {}


func _ready() -> void:
	var title := Label3D.new()
	title.text = "UDOBNOST"
	title.font_size = 40
	title.pixel_size = 0.0012
	title.modulate = Palette.TEAL
	title.position = Vector3(0.0, 0.33, 0.0)
	add_child(title)
	_add_button("turn_mode", Vector3(0.0, 0.18, 0.0))
	_add_button("snap_angle", Vector3(0.0, 0.03, 0.0))
	_add_button("vignette", Vector3(0.0, -0.12, 0.0))
	_add_button("direction", Vector3(0.0, -0.27, 0.0))
	ComfortSettings.get_active().settings_changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	for key in _cooldowns.keys():
		_cooldowns[key] = maxf(0.0, _cooldowns[key] - delta)


func _add_button(action: String, at: Vector3) -> void:
	var area := Area3D.new()
	area.name = "Button_" + action
	area.collision_layer = Layers.TRIGGER
	area.collision_mask = Layers.PLAYER_HAND
	area.monitorable = false
	area.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = BUTTON_SIZE + Vector3(0.0, 0.0, 0.06)
	shape.shape = box
	area.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = BUTTON_SIZE
	mesh.mesh = box_mesh
	mesh.material_override = Palette.material(Palette.GUNMETAL, 0.5, 0.4)
	area.add_child(mesh)
	var label := Label3D.new()
	label.font_size = 28
	label.pixel_size = 0.001
	label.modulate = Palette.OFFWHITE
	label.position = Vector3(0.0, 0.0, BUTTON_SIZE.z * 0.5 + 0.002)
	area.add_child(label)
	add_child(area)
	area.body_entered.connect(_on_body_entered.bind(action))
	_buttons.append({"label": label, "action": action})
	_cooldowns[action] = 0.0


func _on_body_entered(body: Node3D, action: String) -> void:
	if _cooldowns.get(action, 0.0) > 0.0:
		return
	_cooldowns[action] = COOLDOWN
	press(action)
	if body is PhysicsHand:
		(body as PhysicsHand).haptic(0.5, 0.05)


## Applies a button action (also used by tests).
func press(action: String) -> void:
	var s := ComfortSettings.get_active()
	match action:
		"turn_mode":
			s.turn_mode = ComfortSettings.TurnMode.SMOOTH if s.turn_mode == ComfortSettings.TurnMode.SNAP \
				else ComfortSettings.TurnMode.SNAP
		"snap_angle":
			s.snap_angle = ComfortSettings.next_in(ComfortSettings.SNAP_ANGLES, s.snap_angle)
		"vignette":
			s.vignette = ComfortSettings.next_in(ComfortSettings.VIGNETTE_LEVELS, s.vignette)
		"direction":
			s.move_relative_to_head = not s.move_relative_to_head
	s.apply()


func _refresh() -> void:
	var s := ComfortSettings.get_active()
	for button in _buttons:
		var text := ""
		match button.action:
			"turn_mode":
				text = "Okret: " + ("skokovito" if s.turn_mode == ComfortSettings.TurnMode.SNAP else "glatko")
			"snap_angle":
				text = "Kut okreta: %d°" % roundi(s.snap_angle)
			"vignette":
				text = "Vinjeta: %d %%" % roundi(s.vignette * 100.0)
			"direction":
				text = "Smjer: " + ("pogled" if s.move_relative_to_head else "kontroler")
		(button.label as Label3D).text = text
