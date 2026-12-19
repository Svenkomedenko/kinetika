class_name ComfortSettings
extends RefCounted
## Comfort and locomotion settings, stored as JSON in user://settings.json.
## Use ComfortSettings.get_active() for the shared instance and apply() after changes.

signal settings_changed

enum TurnMode { SNAP, SMOOTH }

const PATH := "user://settings.json"
const SNAP_ANGLES: Array[float] = [30.0, 45.0, 15.0]
const VIGNETTE_LEVELS: Array[float] = [0.5, 0.75, 1.0, 0.0, 0.25]

var turn_mode: TurnMode = TurnMode.SNAP
var snap_angle := 30.0
var smooth_turn_speed := 120.0  # degrees per second
var move_speed := 2.5  # metres per second
var sprint_multiplier := 1.6
var vignette := 0.5  # 0 = off, 1 = strongest
var move_relative_to_head := true

static var _active: ComfortSettings


## The shared settings instance, loaded from disk on first use.
static func get_active() -> ComfortSettings:
	if _active == null:
		_active = ComfortSettings.new()
		_active.load_file()
	return _active


## Saves the settings and notifies listeners.
func apply() -> void:
	save_file()
	settings_changed.emit()


func to_dict() -> Dictionary:
	return {
		"turn_mode": int(turn_mode),
		"snap_angle": snap_angle,
		"smooth_turn_speed": smooth_turn_speed,
		"move_speed": move_speed,
		"sprint_multiplier": sprint_multiplier,
		"vignette": vignette,
		"move_relative_to_head": move_relative_to_head,
	}


func from_dict(data: Dictionary) -> void:
	turn_mode = clampi(int(data.get("turn_mode", turn_mode)), 0, 1) as TurnMode
	snap_angle = clampf(float(data.get("snap_angle", snap_angle)), 5.0, 90.0)
	smooth_turn_speed = clampf(float(data.get("smooth_turn_speed", smooth_turn_speed)), 30.0, 360.0)
	move_speed = clampf(float(data.get("move_speed", move_speed)), 0.5, 6.0)
	sprint_multiplier = clampf(float(data.get("sprint_multiplier", sprint_multiplier)), 1.0, 3.0)
	vignette = clampf(float(data.get("vignette", vignette)), 0.0, 1.0)
	move_relative_to_head = bool(data.get("move_relative_to_head", move_relative_to_head))


func load_file() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		from_dict(data)


func save_file() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(to_dict(), "  "))


## Cycles to the next value in a list of options (wraps around).
static func next_in(options: Array[float], current: float) -> float:
	for i in options.size():
		if is_equal_approx(options[i], current):
			return options[(i + 1) % options.size()]
	return options[0]
