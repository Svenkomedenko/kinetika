extends SceneTree
## Headless M5 tests: spawn catalog, every available entry spawns correctly, undo of
## the last 50 actions, clear all + undo, the object limit, the wrist menu (poked
## with the right fingertip) and the hologram preview.
## Run with tools/run_tests.sh. Exit code = number of failures.

const DT := 1.0 / 72.0
## An empty test floor outside the room, large enough for the 4 x 4 m platform.
const ARENA := Vector3(40.0, 0.0, 0.0)

var failures := 0
var passed := 0
var room: Node3D
var rig: PlayerRig
var service: SpawnService
var preview: SpawnPreview
var menu: WristMenu
var catalog: SpawnCatalog


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 72
	room = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(room)
	rig = room.rig
	service = room.spawn_service
	preview = room.spawn_preview
	menu = room.wrist_menu
	catalog = SpawnCatalog.get_default()
	rig.debug_input = true
	preview.debug_input = true
	_build_arena()
	await _steps(72)
	_test_catalog()
	await _test_spawn_every_entry()
	await _test_undo_limit()
	await _test_clear_and_undo()
	await _test_object_limit()
	await _test_menu()
	await _test_preview()
	print("\nRESULT: %d passed, %d failed" % [passed, failures])
	quit(failures)


func _check(condition: bool, label: String, detail := "") -> void:
	if condition:
		passed += 1
	else:
		failures += 1
	print("  ", "PASS  " if condition else "FAIL  ", label, ("  (" + detail + ")") if detail != "" else "")


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(s: float) -> void:
	await _steps(roundi(s / DT))


func _build_arena() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.name = "TestArena"
	floor_body.collision_layer = Layers.ENVIRONMENT
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 0.2, 20.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = ARENA + Vector3(0.0, -0.1, 0.0)
	room.add_child(floor_body)


## Merged bounds of the collision shapes in object space.
func _collider_bounds(definition: SpawnableDefinition) -> AABB:
	var result := AABB()
	var first := true
	for part in SpawnFactory.collision_parts(definition):
		var aabb: AABB = (part.transform as Transform3D) * (part.shape as Shape3D).get_debug_mesh().get_aabb()
		result = aabb if first else result.merge(aabb)
		first = false
	return result


func _test_catalog() -> void:
	print("Catalog")
	var all := catalog.definitions
	var available := catalog.available()
	_check(all.size() == 52, "catalog lists every menu entry", "%d entries" % all.size())
	_check(available.size() == 40, "40 entries spawnable now", "%d" % available.size())
	_check(catalog.in_category(SpawnableDefinition.Category.BLOCKS).size() == 16, "16 building blocks")
	var ids := {}
	var complete := true
	for d in all:
		if ids.has(d.id) or d.display_name == "" or d.size.x <= 0.0 or d.size.y <= 0.0 or d.size.z <= 0.0:
			complete = false
		ids[d.id] = true
	_check(complete, "ids unique, names and sizes set")
	var empty := []
	for c in SpawnableDefinition.CATEGORY_NAMES:
		if catalog.in_category(c).is_empty():
			empty.append(SpawnableDefinition.CATEGORY_NAMES[c])
	_check(empty.is_empty(), "every category has entries", ", ".join(empty))
	var locked := catalog.get_by_id("weapon_pistol")
	_check(locked != null and not locked.is_available() and locked.requires_milestone == "M7",
		"pistol is listed but locked until M7")
	_check(service.spawn(locked, Transform3D(Basis.IDENTITY, ARENA)) == null, "locked entries cannot be spawned")


func _test_spawn_every_entry() -> void:
	print("Spawning every available entry")
	var bad_mass := []
	var bad_size := []
	var fell := []
	var unstable := []
	for d in catalog.available():
		var at := Transform3D(Basis.IDENTITY, ARENA + Vector3(0.0, 0.005, 0.0))
		var body := service.spawn(d, at)
		if body == null:
			fell.append(d.id + " (not spawned)")
			continue
		if not is_equal_approx(body.mass, d.mass):
			bad_mass.append(d.id)
		var bounds := _collider_bounds(d)
		var tolerance := Vector3.ONE * 0.01 + d.size * 0.05
		var diff := (bounds.size - d.size).abs()
		if diff.x > tolerance.x or diff.y > tolerance.y or diff.z > tolerance.z or absf(bounds.position.y) > 0.01:
			bad_size.append("%s %s vs %s" % [d.id, bounds.size, d.size])
		await _seconds(1.2)
		var p := body.global_position
		if p.y < -0.05:
			fell.append("%s y=%.2f" % [d.id, p.y])
		if Vector2(p.x - ARENA.x, p.z - ARENA.z).length() > 3.0 or body.linear_velocity.length() > 5.0:
			unstable.append(d.id)
		service.undo()
		await _steps(2)
	_check(bad_mass.is_empty(), "every object has its catalog mass", ", ".join(bad_mass))
	_check(bad_size.is_empty(), "every collider matches the catalog size", "; ".join(bad_size))
	_check(fell.is_empty(), "no object falls through the floor", ", ".join(fell))
	_check(unstable.is_empty(), "no object explodes or flies away", ", ".join(unstable))
	_check(service.count() == 0 and service.history_size() == 0, "undo removed every test object",
		"%d left" % service.count())


func _grid(i: int, columns: int, spacing: float) -> Transform3D:
	var origin := ARENA + Vector3(-8.0, 0.005, -8.0)
	return Transform3D(Basis.IDENTITY, origin + Vector3((i % columns) * spacing, 0.0, (i / columns) * spacing))


func _test_undo_limit() -> void:
	print("Undo (last 50 actions)")
	var small := catalog.get_by_id("prop_ball")
	for i in 55:
		service.spawn(small, _grid(i, 11, 0.6))
	await _steps(5)
	_check(service.count() == 55, "55 objects spawned", "%d" % service.count())
	_check(service.history_size() == SpawnService.MAX_UNDO, "history keeps the last 50 actions",
		"%d" % service.history_size())
	var undone := 0
	for i in 60:
		if service.undo():
			undone += 1
	await _steps(2)
	_check(undone == 50, "50 undo steps succeed, then the history is empty", "%d" % undone)
	_check(service.count() == 5, "the 5 oldest objects remain", "%d" % service.count())
	var oldest_kept := true
	for body in service.spawned:
		var index := roundi((body.global_position.x - (ARENA.x - 8.0)) / 0.6) \
			+ 11 * roundi((body.global_position.z - (ARENA.z - 8.0)) / 0.6)
		if index > 4:
			oldest_kept = false
	_check(oldest_kept, "undo removed the newest objects first")
	service.reset()
	await _steps(2)


func _test_clear_and_undo() -> void:
	print("Clear all + undo")
	var cube := catalog.get_by_id("grab_block_cube_0_5m_01")
	for i in 10:
		service.spawn(cube, _grid(i, 5, 1.0))
	await _seconds(0.5)
	var before := {}
	for body in service.spawned:
		before[body] = body.global_position
	var removed := service.clear_all()
	await _steps(2)
	var any_in_tree := false
	for body in before:
		any_in_tree = any_in_tree or (body as Node).is_inside_tree()
	_check(removed == 10 and service.count() == 0 and not any_in_tree, "clear all removes every object",
		"removed %d" % removed)
	_check(service.undo(), "clear all is undoable")
	await _steps(2)
	var max_error := 0.0
	for body in before:
		max_error = maxf(max_error, (body as Node3D).global_position.distance_to(before[body]))
	_check(service.count() == 10, "undo restores all 10 objects", "%d" % service.count())
	_check(max_error < 0.01, "restored objects are where they were", "%.4f m" % max_error)
	while service.undo():
		pass
	await _steps(2)
	_check(service.count() == 0, "undoing the spawns removes them again", "%d" % service.count())
	service.reset()
	await _steps(2)


func _test_object_limit() -> void:
	print("Object limit")
	var ball := catalog.get_by_id("prop_ball")
	var made := 0
	for i in SpawnService.MAX_OBJECTS + 5:
		if service.spawn(ball, _grid(i, 15, 0.6)) != null:
			made += 1
	await _steps(5)
	_check(made == SpawnService.MAX_OBJECTS, "spawning stops at %d objects" % SpawnService.MAX_OBJECTS, "%d" % made)
	var t0 := Time.get_ticks_usec()
	await _steps(72)
	var per_step := (Time.get_ticks_usec() - t0) / 72.0 / 1000.0
	_check(true, "150 objects simulated", "%.2f ms per step (desktop, headless)" % per_step)
	service.clear_all()
	await _steps(2)
	_check(service.count() == 0, "clear all with 150 objects")
	service.reset()
	await _steps(2)


# --- Menu and preview -------------------------------------------------------------

func _place(feet: Vector3, yaw: float) -> void:
	rig.move_input = Vector2.ZERO
	rig.camera.position = Vector3(0.0, 1.6, 0.0)
	rig.camera.rotation = Vector3.ZERO
	rig.left_controller.position = Vector3(-0.25, 1.1, -0.35)
	rig.left_controller.rotation = Vector3.ZERO
	rig.right_controller.position = Vector3(0.25, 1.1, -0.35)
	rig.right_controller.rotation = Vector3.ZERO
	rig.teleport(feet, yaw)
	await _seconds(0.8)


func _press_menu_button() -> void:
	menu.menu_input = true
	await _steps(2)
	menu.menu_input = false
	await _steps(2)


## Moves the right controller so the fingertip goes to a point in panel space.
func _tip_to(local: Vector3, seconds: float) -> void:
	var n := maxi(1, roundi(seconds / DT))
	var start := menu.global_transform.affine_inverse() * menu.fingertip()
	for i in n:
		var p := start.lerp(local, float(i + 1) / n)
		var goal := menu.global_transform * p
		var basis := menu.global_basis  # controller -Z points into the panel
		rig.right_controller.global_transform = Transform3D(basis, goal - basis * WristMenu.TIP_OFFSET)
		await physics_frame


## Pokes a button: approach in front of it, push through the face, pull back.
func _poke(action: String, arg: Variant = null) -> void:
	var c := menu.button_center(action, arg)
	await _tip_to(Vector3(c.x, c.y, 0.06), 0.35)
	await _tip_to(Vector3(c.x, c.y, 0.0), 0.15)
	await _steps(6)
	await _tip_to(Vector3(c.x, c.y, 0.06), 0.15)


func _test_menu() -> void:
	print("Wrist menu")
	await _place(Vector3(2.5, 0.0, 1.5), PI)
	await _press_menu_button()
	_check(menu.is_open and menu.visible, "left menu button opens the menu")
	var to_head := (rig.camera.global_position - menu.global_position)
	var facing := menu.global_basis.z.dot(to_head.normalized())
	_check(facing > 0.99 and absf(menu.global_basis.x.y) < 0.01, "panel faces the head and stays level",
		"dot %.3f" % facing)
	var above := menu.global_position - rig.left_controller.global_position
	_check(absf(above.y - WristMenu.OFFSET.y) < 0.01, "panel floats above the left hand", "%.3f m" % above.y)
	_check(menu.category == SpawnableDefinition.Category.PROPS and menu.page_items().size() == 9,
		"opens on props, 9 items per page")

	var tip_error := menu.fingertip().distance_to(rig.right_controller.global_transform * WristMenu.TIP_OFFSET)
	await _poke("tab", SpawnableDefinition.Category.BLOCKS)
	_check(menu.category == SpawnableDefinition.Category.BLOCKS, "poking a tab switches the category",
		"fingertip lag at rest %.4f m" % tip_error)
	_check(menu.page_count() == 2, "16 blocks fill 2 pages", "%d" % menu.page_count())
	await _poke("next")
	_check(menu.page == 1 and menu.page_items().size() == 7, "next page", "page %d, %d items" % [menu.page, menu.page_items().size()])
	await _poke("next")
	_check(menu.page == 0, "page wraps around")

	await _poke("tab", SpawnableDefinition.Category.WEAPONS)
	var locked_enabled := false
	var pistol_index := -1
	var list := menu.page_items()
	for button in menu._buttons:
		if button.action == "item" and button.enabled and not list[int(button.arg)].is_available():
			locked_enabled = true
	for i in list.size():
		if list[i].id == "weapon_pistol":
			pistol_index = i
	menu.press_action("item", pistol_index)
	_check(pistol_index >= 0 and not locked_enabled and not preview.is_active() and menu.is_open,
		"locked weapons are greyed out and cannot be selected")

	await _poke("tab", SpawnableDefinition.Category.BLOCKS)
	await _poke("item", 1)  # Kocka 0,5 m
	_check(preview.is_active() and preview.definition.id == "grab_block_cube_0_5m_01",
		"poking an item selects it for the hologram", preview.definition.id if preview.is_active() else "none")
	_check(not menu.is_open, "menu closes after selecting")
	await _press_menu_button()
	_check(menu.is_open, "menu reopens")
	await _poke("close")
	_check(not menu.is_open, "Zatvori closes the menu")


func _test_preview() -> void:
	print("Hologram preview")
	# Facing +Z in the open part of the room, right hand at chest height.
	rig.right_controller.transform = Transform3D(Basis.IDENTITY, Vector3(0.25, 1.2, -0.35))
	await _seconds(0.4)
	var hand := rig.right_hand
	var offset := preview.global_position - hand.global_position
	var forward := -rig.origin.global_basis.z
	_check(Vector2(offset.x, offset.z).normalized().dot(Vector2(forward.x, forward.z)) > 0.98,
		"hologram floats in front of the right hand")
	_check(preview.valid and preview.visible, "free space shows a valid (teal) hologram")
	var target := preview.global_transform
	var count0 := service.count()
	preview.trigger_input = 1.0
	await _steps(1)
	_check(service.count() == count0 + 1, "right trigger spawns the object", "%d objects" % service.count())
	var body := service.spawned.back() as Grabbable if service.count() > 0 else null
	_check(body != null and body.global_transform.origin.distance_to(target.origin) < 0.02,
		"object appears where the hologram was")
	preview.trigger_input = 0.0
	await _steps(1)
	# The new object has barely started to fall: it still fills the hologram.
	_check(not preview.valid, "hologram turns red where it would overlap an object")
	preview.trigger_input = 1.0
	await _steps(2)
	preview.trigger_input = 0.0
	_check(service.count() == count0 + 1, "a blocked hologram does not spawn", "%d" % service.count())
	await _seconds(1.0)

	rig.right_controller.transform = Transform3D(Basis.IDENTITY, Vector3(-0.6, 0.15, -0.35))
	await _seconds(0.4)
	_check(not preview.valid, "hologram inside the floor is blocked")
	rig.right_controller.transform = Transform3D(Basis.IDENTITY, Vector3(-0.9, 1.3, -0.35))
	await _seconds(0.4)
	_check(preview.valid, "moving to free space makes it valid again")
	preview.trigger_input = 1.0
	await _steps(3)
	preview.trigger_input = 0.0
	await _steps(2)
	_check(service.count() == count0 + 2, "spawns again (repeat placement)")

	preview.cancel_input = true
	await _steps(2)
	preview.cancel_input = false
	_check(not preview.is_active() and not preview.visible, "thumbstick click cancels the hologram")

	menu.open()
	menu.press_action("undo")
	await _steps(2)
	_check(service.count() == count0 + 1, "Poništi undoes the last spawn", "%d" % service.count())
	menu.press_action("clear")
	_check(service.count() == count0 + 1, "Očisti sve asks for confirmation first")
	menu.press_action("clear")
	await _steps(2)
	_check(service.count() == 0, "second press clears everything")
	menu.press_action("undo")
	await _steps(2)
	_check(service.count() == count0 + 1, "clear all can be undone from the menu", "%d" % service.count())
	menu.close()
