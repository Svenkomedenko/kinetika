extends Node
## Global bootstrap (autoload "Kinetika").
##
## Starts the OpenXR session, chooses the display refresh rate and keeps the physics
## tick rate equal to it, so every rendered frame gets exactly one physics step.
## Without a headset (editor, headless tests) the game keeps running in desktop mode.

signal xr_started
signal xr_focus_changed(focused: bool)

## Quest 3S supports 72, 90 and 120 Hz. The performance budget targets 72 Hz.
const PREFERRED_REFRESH_RATE := 72.0

var xr_interface: OpenXRInterface
var xr_active := false
var refresh_rate := 72.0
var settings := ComfortSettings.get_active()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	xr_interface = XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr_interface != null and xr_interface.is_initialized():
		_start_xr()
	else:
		print("Kinetika: OpenXR nije pokrenut, desktop način rada.")
		_apply_refresh_rate(float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 72)))


func _start_xr() -> void:
	get_viewport().use_xr = true
	# OpenXR paces frames itself; vsync on the desktop window would only add latency.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	xr_interface.session_begun.connect(_on_session_begun)
	xr_interface.session_visible.connect(_on_session_visible)
	xr_interface.session_focussed.connect(_on_session_focussed)
	xr_interface.session_stopping.connect(_on_session_stopping)
	if xr_interface.has_signal("refresh_rate_changed"):
		xr_interface.connect("refresh_rate_changed", _apply_refresh_rate)
	xr_active = true
	print("Kinetika: OpenXR pokrenut.")


func _on_session_begun() -> void:
	var current := xr_interface.display_refresh_rate
	var best := current
	for rate in xr_interface.get_available_display_refresh_rates():
		if is_equal_approx(float(rate), PREFERRED_REFRESH_RATE):
			best = float(rate)
	if best > 0.0 and not is_equal_approx(best, current):
		xr_interface.display_refresh_rate = best
	_apply_refresh_rate(best if best > 0.0 else PREFERRED_REFRESH_RATE)
	xr_started.emit()


func _apply_refresh_rate(rate: float) -> void:
	refresh_rate = rate
	Engine.physics_ticks_per_second = roundi(rate)
	print("Kinetika: osvježavanje %.0f Hz, fizika %d Hz." % [rate, Engine.physics_ticks_per_second])


func _on_session_visible() -> void:
	# Visible but not focused: the system menu is open. Freeze the simulation.
	get_tree().paused = true
	xr_focus_changed.emit(false)


func _on_session_focussed() -> void:
	get_tree().paused = false
	xr_focus_changed.emit(true)


func _on_session_stopping() -> void:
	get_tree().paused = true

