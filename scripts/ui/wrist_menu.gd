class_name WristMenu
extends Node3D
## Spawn menu that floats above the left hand and faces the head. Opened and closed
## with the left menu button; buttons are pressed by poking them with the right
## index fingertip. Content comes only from SpawnCatalog (data/*.json).
## TODO(M4): replace the placeholder panel and buttons with ui_kit.glb elements.

signal opened
signal closed
signal item_selected(definition: SpawnableDefinition)

const PANEL_SIZE := Vector2(0.36, 0.34)
## Panel centre relative to the left controller, in world space (above the hand).
const OFFSET := Vector3(0.0, 0.2, 0.0)
## Fingertip of the right physics hand in its own space (front of the hand box).
const TIP_OFFSET := Vector3(0.0, 0.0, -0.075)
## The fingertip presses a button between this far behind and in front of the face.
const PRESS_BEHIND := 0.02
const PRESS_FRONT := 0.012
const PRESS_COOLDOWN := 0.25
const CLEAR_CONFIRM_TIME := 2.0
const COLUMNS := 3
const ROWS := 3
const PAGE_SIZE := COLUMNS * ROWS
const CELL_SIZE := Vector2(0.105, 0.062)
const THUMB_SIZE := 0.03
const BUTTON_DEPTH := 0.006

var rig: PlayerRig
var service: SpawnService
var preview: SpawnPreview
var catalog: SpawnCatalog
var category: SpawnableDefinition.Category = SpawnableDefinition.Category.PROPS
var page := 0
var is_open := false
var close_on_select := true
var selected: SpawnableDefinition
## Tests drive the menu button through this when rig.debug_input is set.
var menu_input := false

var _buttons: Array[Dictionary] = []  # {name, center, size, action, arg, mesh, label, enabled}
var _grid_root: Node3D
var _thumbs: Array[Node3D] = []
var _header_count: Label3D
var _page_label: Label3D
var _status: Label3D
var _hover: Dictionary = {}
var _cooldown := 0.0
var _clear_confirm := 0.0
var _menu_was_down := false
var _mat_button: StandardMaterial3D
var _mat_hover: StandardMaterial3D
var _mat_active: StandardMaterial3D
var _mat_disabled: StandardMaterial3D
var _mat_unavailable: StandardMaterial3D


func setup(player: PlayerRig, spawn_service: SpawnService, spawn_preview: SpawnPreview,
		spawn_catalog: SpawnCatalog = null) -> void:
	rig = player
	service = spawn_service
	preview = spawn_preview
	catalog = spawn_catalog if spawn_catalog != null else SpawnCatalog.get_default()


func _ready() -> void:
	if catalog == null:
		catalog = SpawnCatalog.get_default()
	_mat_button = Palette.material(Palette.GUNMETAL, 0.5, 0.3)
	_mat_hover = Palette.material(Palette.GUNMETAL.lightened(0.3), 0.5, 0.3)
	_mat_active = Palette.material(Palette.TEAL.darkened(0.35), 0.5)
	_mat_disabled = Palette.material(Palette.GRAPHITE.lightened(0.08), 0.9)
	_mat_unavailable = Palette.material(Color(0.42, 0.44, 0.47), 0.9)
	_build_static()
	_grid_root = Node3D.new()
	_grid_root.name = "Grid"
	add_child(_grid_root)
	if service != null:
		service.changed.connect(_refresh_labels)
	visible = false
	_refresh()


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	_hover = {}
	_cooldown = PRESS_COOLDOWN  # ignore a finger that is already inside the panel
	follow()
	_refresh()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_hover = {}
	_clear_confirm = 0.0
	closed.emit()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


## Places the panel above the left hand, turned toward the head (tilted up to face
## the eyes, never rolled).
func follow() -> void:
	if rig == null:
		return
	var anchor := rig.left_controller.global_position + OFFSET
	var to_head := rig.camera.global_position - anchor
	var flat := Vector3(to_head.x, 0.0, to_head.z)
	if flat.length_squared() < 1e-4:
		to_head = rig.camera.global_basis.z
	global_transform = Transform3D(Basis.looking_at(to_head, Vector3.UP, true), anchor)


## Items of the current category, in catalog order.
func items() -> Array[SpawnableDefinition]:
	return catalog.in_category(category)


func page_count() -> int:
	return maxi(1, ceili(items().size() / float(PAGE_SIZE)))


func page_items() -> Array[SpawnableDefinition]:
	var all := items()
	return all.slice(page * PAGE_SIZE, mini(all.size(), (page + 1) * PAGE_SIZE))


## Executes a button action. Also used by tests.
func press_action(action: String, arg: Variant = null) -> void:
	match action:
		"tab":
			category = arg
			page = 0
		"prev":
			page = wrapi(page - 1, 0, page_count())
		"next":
			page = wrapi(page + 1, 0, page_count())
		"item":
			var list := page_items()
			var index := int(arg)
			if index >= 0 and index < list.size() and list[index].is_available():
				selected = list[index]
				if preview != null:
					preview.begin(selected)
				item_selected.emit(selected)
				if close_on_select:
					close()
					return
		"undo":
			if service != null:
				service.undo()
		"clear":
			if _clear_confirm > 0.0:
				_clear_confirm = 0.0
				if service != null:
					service.clear_all()
			else:
				_clear_confirm = CLEAR_CONFIRM_TIME
		"close":
			close()
			return
	_refresh()


## Button under a point in panel space, or an empty dictionary.
func button_at(local: Vector3) -> Dictionary:
	if local.z < -PRESS_BEHIND or local.z > PRESS_FRONT + BUTTON_DEPTH:
		return {}
	var p := Vector2(local.x, local.y)
	for button in _buttons:
		if not button.enabled:
			continue
		var half: Vector2 = button.size * 0.5
		var c: Vector2 = button.center
		if absf(p.x - c.x) <= half.x and absf(p.y - c.y) <= half.y:
			return button
	return {}


## Panel-space centre of the first button with this action (and argument).
func button_center(action: String, arg: Variant = null) -> Vector2:
	for button in _buttons:
		if button.action == action and (arg == null or button.arg == arg):
			return button.center
	return Vector2(INF, INF)


func fingertip() -> Vector3:
	return rig.right_hand.global_transform * TIP_OFFSET


func _process(delta: float) -> void:
	if not is_open:
		return
	follow()
	for thumb in _thumbs:
		thumb.rotate_y(delta * 0.6)
	if _clear_confirm > 0.0:
		_clear_confirm -= delta
		if _clear_confirm <= 0.0:
			_refresh_labels()


func _physics_process(delta: float) -> void:
	if rig == null:
		return
	if not rig.debug_input:
		menu_input = rig.left_controller.get_has_tracking_data() \
			and rig.left_controller.is_button_pressed(&"menu_button")
	if menu_input and not _menu_was_down:
		toggle()
	_menu_was_down = menu_input
	if not is_open:
		return
	follow()
	_cooldown = maxf(0.0, _cooldown - delta)
	var local := global_transform.affine_inverse() * fingertip()
	var target := button_at(local)
	if target != _hover:
		_set_hover(target)
		if not target.is_empty() and _cooldown <= 0.0:
			_cooldown = PRESS_COOLDOWN
			rig.right_hand.haptic(0.4, 0.03)
			press_action(target.action, target.arg)


func _set_hover(button: Dictionary) -> void:
	_hover = button
	_refresh_materials()


# --- Building --------------------------------------------------------------------

func _build_static() -> void:
	var back := MeshInstance3D.new()
	back.name = "TODO_placeholder_panel"
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(PANEL_SIZE.x, PANEL_SIZE.y, 0.004)
	back.mesh = back_mesh
	back.position = Vector3(0.0, 0.0, -0.004)
	back.material_override = Palette.material(Palette.GRAPHITE, 0.9)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)

	var title := _label("STVARANJE PREDMETA", 26, Vector3(-0.165, 0.147, 0.002), Palette.TEAL)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header_count = _label("", 24, Vector3(0.165, 0.147, 0.002), Palette.OFFWHITE)
	_header_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var categories := SpawnableDefinition.CATEGORY_NAMES.keys()
	for i in categories.size():
		var c: SpawnableDefinition.Category = categories[i]
		_add_button("Tab_%d" % i, Vector2(-0.15 + 0.06 * i, 0.112), Vector2(0.056, 0.026), "tab", c,
			SpawnableDefinition.CATEGORY_NAMES[c], 19)

	var y := -0.127
	_add_button("Prev", Vector2(-0.158, y), Vector2(0.03, 0.026), "prev", null, "<", 26)
	_page_label = _label("", 20, Vector3(-0.122, y, 0.002), Palette.OFFWHITE)
	_add_button("Next", Vector2(-0.086, y), Vector2(0.03, 0.026), "next", null, ">", 26)
	_add_button("Undo", Vector2(-0.018, y), Vector2(0.078, 0.026), "undo", null, "Poništi", 22)
	_add_button("Clear", Vector2(0.071, y), Vector2(0.088, 0.026), "clear", null, "Očisti sve", 22)
	_add_button("Close", Vector2(0.148, y), Vector2(0.054, 0.026), "close", null, "Zatvori", 21)
	_status = _label("", 21, Vector3(0.0, -0.157, 0.002), Palette.OFFWHITE.darkened(0.2))


func _add_button(node_name: String, center: Vector2, size: Vector2, action: String, arg: Variant,
		text: String, font_size: int) -> Dictionary:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, BUTTON_DEPTH)
	mesh.mesh = box
	mesh.position = Vector3(center.x, center.y, BUTTON_DEPTH * 0.5)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	var label: Label3D = null
	if text != "":
		label = _label(text, font_size, Vector3(center.x, center.y, BUTTON_DEPTH + 0.001), Palette.OFFWHITE)
		label.width = size.x / label.pixel_size
	var button := {"name": node_name, "center": center, "size": size, "action": action, "arg": arg,
		"mesh": mesh, "label": label, "enabled": true}
	_buttons.append(button)
	return button


func _label(text: String, font_size: int, at: Vector3, color: Color, parent: Node = null) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0004
	label.outline_size = 0
	label.modulate = color
	label.position = at
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	(parent if parent != null else self).add_child(label)
	return label


# --- Refreshing -------------------------------------------------------------------

func _refresh() -> void:
	page = clampi(page, 0, page_count() - 1)
	_rebuild_grid()
	_refresh_labels()


func _rebuild_grid() -> void:
	# Remove the old grid buttons and thumbnails.
	for i in range(_buttons.size() - 1, -1, -1):
		if _buttons[i].action == "item":
			_buttons.remove_at(i)
	for child in _grid_root.get_children():
		child.queue_free()
	_thumbs.clear()
	var list := page_items()
	for i in list.size():
		var d := list[i]
		var column := i % COLUMNS
		var row := i / COLUMNS
		var center := Vector2((column - 1) * (CELL_SIZE.x + 0.006), 0.06 - row * (CELL_SIZE.y + 0.005))
		var button := _add_button("Item_%d" % i, center, CELL_SIZE, "item", i, "", 0)
		button.enabled = d.is_available()
		(button.mesh as Node).reparent(_grid_root)
		var thumb_root := Node3D.new()
		thumb_root.name = "Thumb_%d" % i
		thumb_root.position = Vector3(center.x, center.y + 0.009, BUTTON_DEPTH + THUMB_SIZE * 0.6)
		_grid_root.add_child(thumb_root)
		var visual := SpawnFactory.build_visual(d, null if d.is_available() else _mat_unavailable)
		var extent := maxf(d.size.x, maxf(d.size.y, d.size.z))
		var scale := THUMB_SIZE / maxf(extent, 0.001)
		visual.scale = Vector3.ONE * scale
		visual.position = Vector3(0.0, -d.size.y * scale * 0.5, 0.0)
		_disable_shadows(visual)
		thumb_root.add_child(visual)
		thumb_root.rotation = Vector3(deg_to_rad(15.0), deg_to_rad(-30.0), 0.0)
		_thumbs.append(thumb_root)
		var text := _short(d.display_name, 17 if d.is_available() else 11)
		if not d.is_available():
			text += " (%s)" % d.requires_milestone
		var label := _label(text, 22, Vector3(center.x, center.y - 0.021, BUTTON_DEPTH + 0.001),
			Palette.OFFWHITE if d.is_available() else Palette.OFFWHITE.darkened(0.45), _grid_root)
		label.width = CELL_SIZE.x / label.pixel_size
	_refresh_materials()


func _refresh_labels() -> void:
	if _header_count == null:
		return
	var total := service.count() if service != null else 0
	_header_count.text = "%d/%d" % [total, SpawnService.MAX_OBJECTS]
	_page_label.text = "%d/%d" % [page + 1, page_count()]
	for button in _buttons:
		if button.action == "clear" and button.label != null:
			(button.label as Label3D).text = "Potvrdi?" if _clear_confirm > 0.0 else "Očisti sve"
		if button.action == "undo":
			button.enabled = service != null and service.history_size() > 0
	var status := ""
	if preview != null and preview.is_active():
		status = "Odabrano: %s  ·  okidač stvara, klik palicom odustaje" % preview.definition.display_name
	elif service != null and service.last_action_label() != "":
		status = service.last_action_label()
	_status.text = status
	_refresh_materials()


func _refresh_materials() -> void:
	for button in _buttons:
		var mesh := button.mesh as MeshInstance3D
		if mesh == null or not is_instance_valid(mesh):
			continue
		var material: Material = _mat_button
		if not button.enabled:
			material = _mat_disabled
		elif button.action == "tab" and button.arg == category:
			material = _mat_active
		elif button.action == "item" and selected != null and page_items().size() > int(button.arg) \
				and page_items()[int(button.arg)] == selected:
			material = _mat_active
		if not _hover.is_empty() and _hover.name == button.name and button.enabled:
			material = _mat_hover
		mesh.material_override = material


static func _short(text: String, limit: int) -> String:
	return text if text.length() <= limit else text.left(limit - 1) + "…"


static func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)
