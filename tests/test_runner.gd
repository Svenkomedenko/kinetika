extends SceneTree
## Headless M1 tests. Run with tools/run_tests.sh, or:
##   godot --headless --xr-mode off --fixed-fps 72 --path . --script res://tests/test_runner.gd
## Loads the real test room and drives the controller nodes directly (no headset),
## checking hand tracking, wall blocking, grabbing, throwing, heavy-object lag,
## two-handed load sharing and the hand reset. Exit code = number of failures.

const DT := 1.0 / 72.0

var failures := 0
var passed := 0
var room: Node3D
var rig: PlayerRig


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 72
	_test_pd_math()
	room = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(room)
	rig = room.rig
	await _steps(36)
	await _test_hand_follows()
	await _test_wall_blocks_hand()
	var cube_rise := await _test_grab_and_lift_cube()
	await _test_throw()
	await _test_heavy_block(cube_rise)
	await _test_hand_reset()
	print("\nRESULT: %d passed, %d failed" % [passed, failures])
	quit(failures)


func _check(condition: bool, label: String, detail := "") -> void:
	if condition:
		passed += 1
		print("  PASS  ", label, ("  (" + detail + ")") if detail != "" else "")
	else:
		failures += 1
		print("  FAIL  ", label, ("  (" + detail + ")") if detail != "" else "")


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


## Moves a controller linearly to a position over the given time, one physics step at a time.
func _move(controller: Node3D, to: Vector3, seconds: float) -> void:
	var from := controller.position
	var n := maxi(1, roundi(seconds / DT))
	for i in n:
		controller.position = from.lerp(to, float(i + 1) / n)
		await physics_frame


func _test_pd_math() -> void:
	print("PD math")
	var k := StablePD.gains(15.0, 1.0, DT)
	_check(k.x > 0.0 and k.y > 0.0, "gains are positive", str(k))
	var e := StablePD.rotation_error(Basis.IDENTITY, Basis(Vector3.UP, PI / 2.0))
	_check(e.distance_to(Vector3(0, PI / 2.0, 0)) < 1e-4, "90 deg about Y", str(e))
	var e2 := StablePD.rotation_error(Basis.IDENTITY, Basis(Vector3.UP, deg_to_rad(270.0)))
	_check(e2.distance_to(Vector3(0, -PI / 2.0, 0)) < 1e-4, "270 deg takes the short way", str(e2))


func _test_hand_follows() -> void:
	print("Hand tracking")
	var c := rig.left_controller
	await _move(c, Vector3(-0.3, 1.25, -0.3), 0.3)
	c.basis = Basis(Vector3.RIGHT, deg_to_rad(60.0))
	await _steps(72)
	var hand := rig.left_hand
	var d := hand.global_position.distance_to(c.global_position)
	_check(d < 0.01, "hand reaches the controller position", "%.4f m" % d)
	var angle := rad_to_deg(StablePD.rotation_error(hand.global_basis, c.global_basis).length())
	_check(angle < 2.0, "hand matches the controller rotation", "%.2f deg" % angle)
	c.basis = Basis.IDENTITY
	await _steps(36)


func _test_wall_blocks_hand() -> void:
	print("Wall blocking")
	var c := rig.left_controller
	# The test wall spans x in [-0.80, -0.70]; the hand approaches from +X.
	await _move(c, Vector3(-0.5, 1.2, -0.4), 0.3)
	await _move(c, Vector3(-0.95, 1.2, -0.4), 0.2)
	await _steps(18)
	var x := rig.left_hand.global_position.x
	var limit := -0.70 + PlayerRig.HAND_SIZE.x * 0.5 - 0.01
	_check(x > limit, "hand stays in front of the wall", "x = %.3f, limit %.3f" % [x, limit])
	await _move(c, Vector3(-0.3, 1.2, -0.4), 0.3)
	await _steps(36)


func _test_grab_and_lift_cube() -> float:
	print("Grab and lift (1 kg cube)")
	var c := rig.left_controller
	var hand := rig.left_hand
	var cube: Grabbable = room.cube
	var start := cube.global_position
	await _move(c, start + Vector3(-0.1, 0.15, 0.0), 0.4)
	await _move(c, start + Vector3(-0.1, 0.0, 0.0), 0.25)
	await _steps(30)
	hand.grip_override = 1.0
	await _steps(2)
	var grabber := hand.get_node("Palm") as HandGrabber
	_check(grabber.held == cube, "cube is grabbed")
	_check(cube.collision_layer == Layers.HELD, "held cube moves to the held layer")
	var offset := cube.global_position - hand.global_position
	var y0 := cube.global_position.y
	var lift := Vector3(0.0, 0.4, 0.0)
	c.position += lift
	await _steps(18)
	var rise := cube.global_position.y - y0
	await _steps(54)
	var drift := (cube.global_position - hand.global_position).distance_to(offset)
	_check(cube.global_position.y - y0 > 0.37, "cube follows the hand up", "%.3f m" % (cube.global_position.y - y0))
	_check(drift < 0.02, "cube stays fixed in the hand", "%.4f m" % drift)
	print("        cube rise after 0.25 s: %.3f m" % rise)
	return rise


func _test_throw() -> void:
	print("Throw")
	var c := rig.left_controller
	var hand := rig.left_hand
	var cube: Grabbable = room.cube
	var grabber := hand.get_node("Palm") as HandGrabber
	var speed := 4.0
	for i in 12:
		c.position += Vector3(0.0, 0.0, -speed * DT)
		await physics_frame
	hand.grip_override = 0.0
	await _steps(1)
	_check(grabber.held == null, "cube is released")
	var v := cube.linear_velocity
	_check(v.z < -2.0, "cube flies forward", "v = (%.2f, %.2f, %.2f)" % [v.x, v.y, v.z])
	_check(cube.collision_layer == Layers.PROPS, "released cube returns to the props layer")
	await _steps(72)
	_check(not hand.get_collision_exceptions().has(cube), "hand-cube collision restored after separating")
	hand.grip_override = -1.0


func _test_heavy_block(cube_rise: float) -> void:
	print("Heavy block (25 kg)")
	var right := rig.right_controller
	var left := rig.left_controller
	var block: Grabbable = room.block
	# Right palm faces -X, so the right hand approaches from the block's +X side.
	await _approach(right, block, Vector3(0.25, 0.0, 0.0))
	rig.right_hand.grip_override = 1.0
	await _steps(2)
	var right_grabber := rig.right_hand.get_node("Palm") as HandGrabber
	_check(right_grabber.held == block, "block is grabbed with the right hand")
	_check(is_equal_approx(rig.right_hand.get_held_mass(), 25.0), "one hand carries the full 25 kg")
	var y0 := block.global_position.y
	right.position += Vector3(0.0, 0.4, 0.0)
	await _steps(18)
	var rise := block.global_position.y - y0
	print("        block rise after 0.25 s: %.3f m (cube %.3f m)" % [rise, cube_rise])
	_check(rise < cube_rise * 0.8, "heavy block lags behind a light cube")
	right.position -= Vector3(0.0, 0.4, 0.0)
	await _steps(72)
	rig.right_hand.grip_override = 0.0
	await _steps(72)
	_check(not block.is_held(), "block is released")

	# Two hands: left palm faces +X, so the left hand takes the -X side.
	await _approach(right, block, Vector3(0.25, 0.0, 0.0))
	await _approach(left, block, Vector3(-0.25, 0.0, 0.0))
	rig.right_hand.grip_override = 1.0
	rig.left_hand.grip_override = 1.0
	await _steps(2)
	_check(is_equal_approx(rig.left_hand.get_held_mass(), 12.5) and is_equal_approx(rig.right_hand.get_held_mass(), 12.5),
		"two hands share the load", "%.1f + %.1f kg" % [rig.left_hand.get_held_mass(), rig.right_hand.get_held_mass()])
	var y1 := block.global_position.y
	right.position += Vector3(0.0, 0.3, 0.0)
	left.position += Vector3(0.0, 0.3, 0.0)
	await _steps(108)
	_check(block.global_position.y - y1 > 0.25, "two hands lift the block", "%.3f m" % (block.global_position.y - y1))
	rig.left_hand.grip_override = 0.0
	rig.right_hand.grip_override = 0.0
	await _steps(72)
	_check(not block.is_held(), "block is released by both hands")
	rig.left_hand.grip_override = -1.0
	rig.right_hand.grip_override = -1.0


## Moves a controller next to a face of the body (offset in the body's frame), from above.
func _approach(controller: XRController3D, body: Node3D, local_offset: Vector3) -> void:
	var t := body.global_transform.orthonormalized()
	var spot := t * local_offset
	controller.basis = t.basis
	await _move(controller, spot + Vector3(0.0, 0.25, 0.0), 0.4)
	await _move(controller, spot, 0.3)
	await _steps(30)


func _test_hand_reset() -> void:
	print("Hand reset")
	var c := rig.left_controller
	await _move(c, Vector3(-0.4, 1.2, -0.4), 0.3)
	await _steps(36)
	# Behind the test wall and more than 0.6 m away from where the hand gets stuck.
	c.position = Vector3(-1.5, 1.2, -0.4)
	await _steps(18)
	var stuck := rig.left_hand.global_position.distance_to(c.global_position)
	_check(stuck > 0.6, "hand is stuck at the wall first", "%.3f m" % stuck)
	await _steps(54)
	var d := rig.left_hand.global_position.distance_to(c.global_position)
	_check(d < 0.05, "hand teleports back after 0.5 s", "%.3f m" % d)
