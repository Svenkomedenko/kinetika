extends SceneTree
## Headless M2 tests: physical body, locomotion, turning, stairs, ramp, push-back,
## jump, crouch, climbing a 1.5 m ledge, vignette and comfort settings.
## Run with tools/run_tests.sh. Exit code = number of failures.

const DT := 1.0 / 72.0

var failures := 0
var passed := 0
var room: Node3D
var rig: PlayerRig
var body: PlayerBody
var settings: ComfortSettings
var _saved_settings := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 72
	settings = ComfortSettings.get_active()
	_saved_settings = settings.to_dict()
	settings.from_dict(ComfortSettings.new().to_dict())  # defaults
	room = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(room)
	rig = room.rig
	body = rig.body
	rig.debug_input = true
	await _steps(72)
	await _test_standing()
	await _test_walk()
	await _test_head_relative()
	await _test_turning()
	await _test_stairs()
	await _test_ramp()
	await _test_real_walking_and_push_back()
	await _test_jump()
	await _test_crouch()
	await _test_climb_ledge()
	_test_comfort_panel()
	settings.from_dict(_saved_settings)
	settings.save_file()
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


func _place(feet: Vector3, yaw: float) -> void:
	rig.move_input = Vector2.ZERO
	rig.turn_input = 0.0
	rig.camera.position = Vector3(0.0, 1.6, 0.0)
	rig.camera.rotation = Vector3.ZERO
	rig.teleport(feet, yaw)
	await _seconds(0.8)


func _feet() -> Vector3:
	return body.get_feet()


func _yaw(node: Node3D) -> float:
	var f := -node.global_basis.z
	return atan2(-f.x, -f.z)


func _test_standing() -> void:
	print("Standing")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	await _seconds(1.0)
	var feet := _feet()
	_check(absf(feet.y) < 0.03, "feet rest on the floor", "y = %.3f" % feet.y)
	var torso_top := body.torso.global_position.y + PlayerBody.TORSO_HEIGHT * 0.5
	var head := rig.camera.global_position.y
	_check(absf(torso_top - (head + PlayerBody.HEAD_TOP)) < 0.06, "torso top follows the head height",
		"torso top %.3f, head %.3f" % [torso_top, head])
	_check(body.grounded, "body is grounded")
	var drift := Vector2(body.torso.global_position.x - 1.8, body.torso.global_position.z - 1.5).length()
	_check(drift < 0.03, "body stands still", "%.3f m" % drift)


func _test_walk() -> void:
	print("Walking")
	await _place(Vector3(1.8, 0.0, 2.0), 0.0)
	var start := _feet()
	rig.move_input = Vector2(0.0, 1.0)
	await _seconds(1.5)
	var v := body.get_velocity()
	var speed := Vector2(v.x, v.z).length()
	_check(absf(speed - settings.move_speed) < 0.35, "reaches walking speed", "%.2f m/s" % speed)
	_check(v.z < 0.0 and absf(v.x) < 0.2, "moves forward (-Z)", "v = (%.2f, %.2f)" % [v.x, v.z])
	rig.move_input = Vector2.ZERO
	await _seconds(0.6)
	v = body.get_velocity()
	_check(Vector2(v.x, v.z).length() < 0.25, "stops when the stick is released", "%.2f m/s" % Vector2(v.x, v.z).length())
	var travelled := start.distance_to(_feet())
	_check(travelled > 3.0, "covers distance", "%.2f m" % travelled)
	var head := rig.camera.global_position
	var torso := body.torso.global_position
	_check(Vector2(head.x - torso.x, head.z - torso.z).length() < 0.16, "view stays on the body",
		"%.3f m" % Vector2(head.x - torso.x, head.z - torso.z).length())
	_check(absf(_feet().y) < 0.05, "feet stay on the floor while walking", "y = %.3f" % _feet().y)


func _test_head_relative() -> void:
	print("Movement direction")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	rig.camera.rotation = Vector3(0.0, deg_to_rad(90.0), 0.0)  # look left (-X)
	rig.move_input = Vector2(0.0, 1.0)
	await _seconds(0.8)
	var v := body.get_velocity()
	_check(v.x < -1.5 and absf(v.z) < 0.4, "forward follows the head (looking -X)", "v = (%.2f, %.2f)" % [v.x, v.z])
	rig.move_input = Vector2.ZERO
	rig.camera.rotation = Vector3.ZERO
	await _seconds(0.6)


func _test_turning() -> void:
	print("Turning")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	settings.turn_mode = ComfortSettings.TurnMode.SNAP
	var yaw0 := _yaw(rig.camera)
	var head0 := rig.camera.global_position
	rig.turn_input = 1.0
	await _seconds(0.3)
	rig.turn_input = 0.0
	await _steps(2)
	var turned := rad_to_deg(wrapf(_yaw(rig.camera) - yaw0, -PI, PI))
	_check(absf(turned + settings.snap_angle) < 0.5, "snap turn right by one step", "%.1f deg" % turned)
	var moved := Vector2(rig.camera.global_position.x - head0.x, rig.camera.global_position.z - head0.z).length()
	_check(moved < 0.02, "snap turn pivots around the head", "%.3f m" % moved)
	settings.turn_mode = ComfortSettings.TurnMode.SMOOTH
	yaw0 = _yaw(rig.camera)
	rig.turn_input = -1.0
	await _seconds(0.5)
	rig.turn_input = 0.0
	turned = rad_to_deg(wrapf(_yaw(rig.camera) - yaw0, -PI, PI))
	_check(absf(turned - settings.smooth_turn_speed * 0.5) < 5.0, "smooth turn left", "%.1f deg" % turned)
	var strength := rig.vignette.get_strength()
	_check(strength > 0.05, "vignette shows while turning", "%.2f" % strength)
	await _seconds(1.5)
	_check(rig.vignette.get_strength() < 0.01, "vignette fades when still", "%.2f" % rig.vignette.get_strength())
	settings.turn_mode = ComfortSettings.TurnMode.SNAP


func _test_stairs() -> void:
	print("Stairs (0.15 m steps)")
	await _place(Vector3(-3.0, 0.0, 0.3), 0.0)
	rig.move_input = Vector2(0.0, 0.8)
	for i in 216:
		await physics_frame
		if _feet().z < -3.0:
			break
	rig.move_input = Vector2.ZERO
	await _seconds(0.5)
	var feet := _feet()
	_check(feet.y > 0.85 and feet.z < -2.7, "climbs the stairs to the 0.9 m landing", "feet (%.2f, %.2f, %.2f)" % [feet.x, feet.y, feet.z])


func _test_ramp() -> void:
	print("Ramp (30 deg)")
	await _place(Vector3(3.0, 0.0, 0.3), 0.0)
	rig.move_input = Vector2(0.0, 0.8)
	for i in 216:
		await physics_frame
		if _feet().z < -3.2:
			break
	rig.move_input = Vector2.ZERO
	await _seconds(0.5)
	var feet := _feet()
	_check(feet.y > 0.95, "walks up the ramp to the 1.0 m platform", "feet y = %.2f, z = %.2f" % [feet.y, feet.z])
	# Stand still halfway up the ramp.
	await _place(Vector3(3.0, 0.5, -1.0 - cos(deg_to_rad(30.0))), 0.0)
	var before := _feet()
	await _seconds(2.0)
	var slide := before.distance_to(_feet())
	_check(slide < 0.15, "does not slide down when standing on the ramp", "%.3f m" % slide)


func _test_real_walking_and_push_back() -> void:
	print("Real walking and push-back")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	var start := body.torso.global_position
	for i in 72:
		rig.camera.position.z -= 1.0 / 72.0
		await physics_frame
	await _seconds(0.5)
	var moved := start.z - body.torso.global_position.z
	_check(absf(moved - 1.0) < 0.1, "body follows a real 1 m step", "%.3f m" % moved)
	# North wall inner face is at z = -4.9. Walk into it in real life.
	await _place(Vector3(1.8, 0.0, -4.2), 0.0)
	for i in 108:
		rig.camera.position.z -= 1.5 / 108.0
		await physics_frame
	await _seconds(0.3)
	var head_z := rig.camera.global_position.z
	_check(head_z > -4.9, "head cannot pass through the wall", "head z = %.3f" % head_z)


func _test_jump() -> void:
	print("Jump")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	body.request_jump()
	var peak := 0.0
	for i in 72:
		await physics_frame
		peak = maxf(peak, _feet().y)
	_check(peak > 0.4, "jumps", "peak %.2f m" % peak)
	await _seconds(0.5)
	_check(body.grounded and absf(_feet().y) < 0.05, "lands again", "y = %.3f" % _feet().y)


func _test_crouch() -> void:
	print("Crouch")
	await _place(Vector3(1.8, 0.0, 1.5), 0.0)
	var torso0 := body.torso.global_position.y
	var head0 := rig.camera.global_position.y
	body.crouching = true
	await _seconds(1.0)
	var drop := torso0 - body.torso.global_position.y
	var head_drop := head0 - rig.camera.global_position.y
	_check(absf(drop - body.crouch_drop) < 0.06, "crouch button lowers the body", "%.3f m" % drop)
	_check(absf(head_drop - body.crouch_drop) < 0.03, "crouch button lowers the view", "%.3f m" % head_drop)
	body.crouching = false
	await _seconds(1.0)
	rig.camera.position.y = 1.1  # real crouch
	await _seconds(1.0)
	var top := body.torso.global_position.y + PlayerBody.TORSO_HEIGHT * 0.5
	_check(absf(top - (rig.camera.global_position.y + PlayerBody.HEAD_TOP)) < 0.06, "real crouch lowers the torso",
		"torso top %.3f, head %.3f" % [top, rig.camera.global_position.y])
	rig.camera.position.y = 1.6
	await _seconds(1.0)


## Moves a controller to a world position via its local position in the origin.
func _controller_to(controller: XRController3D, world: Vector3, seconds: float) -> void:
	var from := controller.global_position
	var n := maxi(1, roundi(seconds / DT))
	for i in n:
		# Recomputed every step because the origin moves with the body.
		controller.position = rig.origin.to_local(from.lerp(world, float(i + 1) / n))
		await physics_frame


## Moves a controller by a world-space delta relative to the (moving) origin.
func _controller_by(controller: XRController3D, world_delta: Vector3, seconds: float) -> void:
	var local_delta := rig.origin.global_basis.inverse() * world_delta
	var from := controller.position
	var n := maxi(1, roundi(seconds / DT))
	for i in n:
		controller.position = from + local_delta * float(i + 1) / n
		await physics_frame


func _grab(hand: PhysicsHand, down: bool) -> void:
	hand.grip_override = 1.0 if down else 0.0
	await _steps(2)


func _test_climb_ledge() -> void:
	print("Climbing (1.5 m ledge)")
	# Ledge front face at z = 2.3, top at y = 1.5. Stand in front of it facing +Z.
	await _place(Vector3(0.0, 0.0, 1.85), PI)
	var hands := [rig.left_hand, rig.right_hand]
	var controllers := [rig.left_controller, rig.right_controller]
	# Hand over hand up the face: grab at head height, pull down 0.6 m.
	var stroke := 0
	while _feet().y < 1.05 and stroke < 6:
		var i := stroke % 2
		var x := -0.2 if i == 0 else 0.2
		var head := rig.camera.global_position
		await _controller_to(controllers[i], Vector3(x, head.y - 0.15, 2.45), 0.25)
		await _grab(hands[i], true)
		await _grab(hands[1 - i], false)
		await _controller_by(controllers[i], Vector3(0.0, -0.6, 0.0), 0.4)
		stroke += 1
	_check((hands[0].get_node("Palm") as HandGrabber).climbing or (hands[1].get_node("Palm") as HandGrabber).climbing,
		"hand holds the wall")
	_check(_feet().y > 1.0, "pulls the body up the face", "feet %.2f m after %d strokes" % [_feet().y, stroke])
	# Mantle: both hands on top of the ledge, then push down and back.
	# Move the free hand first so the body always hangs on at least one hand.
	var order := [0, 1] if not (hands[0].get_node("Palm") as HandGrabber).climbing else [1, 0]
	for i in order:
		await _grab(hands[i], false)
		var x := -0.2 if i == 0 else 0.2
		await _controller_to(controllers[i], Vector3(x, 1.54, 2.55), 0.25)
		await _grab(hands[i], true)
	await _steps(1)
	_check(body.climbing, "body is climbing with both hands")
	var delta := rig.origin.global_basis.inverse() * Vector3(0.0, -0.8, -0.6)
	var from := [controllers[0].position, controllers[1].position]
	var n := 43
	for step in n:
		for i in 2:
			controllers[i].position = from[i] + delta * float(step + 1) / n
		await physics_frame
	await _seconds(0.4)
	print("        after mantle: feet (%.2f, %.2f, %.2f)" % [_feet().x, _feet().y, _feet().z])
	await _grab(hands[0], false)
	await _grab(hands[1], false)
	rig.move_input = Vector2(0.0, 0.6)
	await _seconds(0.6)
	rig.move_input = Vector2.ZERO
	await _seconds(0.8)
	var feet := _feet()
	_check(feet.y > 1.45 and feet.z > 2.35, "stands on top of the 1.5 m ledge", "feet (%.2f, %.2f, %.2f)" % [feet.x, feet.y, feet.z])


func _test_comfort_panel() -> void:
	print("Comfort settings")
	var panel: ComfortPanel = room.comfort_panel
	var before := settings.to_dict()
	panel.press("turn_mode")
	_check(settings.turn_mode == ComfortSettings.TurnMode.SMOOTH, "panel toggles the turn mode")
	panel.press("snap_angle")
	_check(is_equal_approx(settings.snap_angle, 45.0), "panel cycles the snap angle", "%.0f" % settings.snap_angle)
	panel.press("vignette")
	_check(is_equal_approx(settings.vignette, 0.75), "panel cycles the vignette", "%.2f" % settings.vignette)
	var reloaded := ComfortSettings.new()
	reloaded.load_file()
	_check(reloaded.to_dict() == settings.to_dict(), "settings are saved to disk")
	settings.from_dict(before)
