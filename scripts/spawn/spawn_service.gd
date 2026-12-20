class_name SpawnService
extends Node3D
## Creates objects from catalog definitions, keeps track of them and records every
## change in an undo history (the last MAX_UNDO actions). Spawned objects are children
## of this node. The level adds one instance; others find it in the "spawn_service"
## group.

signal changed

## Performance budget for loose spawned objects on Quest 3S.
const MAX_OBJECTS := 150
const MAX_UNDO := 50
## Objects that fall below this height are removed.
const KILL_Y := -20.0

var spawned: Array[Grabbable] = []
## Each action: {label: String, undo: Callable -> bool, discard: Callable}.
var _history: Array[Dictionary] = []


func _enter_tree() -> void:
	add_to_group(&"spawn_service")


static func find(tree: SceneTree) -> SpawnService:
	return tree.get_first_node_in_group(&"spawn_service") as SpawnService if tree != null else null


func count() -> int:
	return spawned.size()


func history_size() -> int:
	return _history.size()


func can_spawn(definition: SpawnableDefinition) -> bool:
	return definition != null and definition.is_available() and spawned.size() < MAX_OBJECTS


## Creates the object at `at` (bottom centre of the object). Returns null when the
## definition is not available yet or the object limit is reached.
func spawn(definition: SpawnableDefinition, at: Transform3D) -> Grabbable:
	if not can_spawn(definition):
		return null
	var body := SpawnFactory.build_body(definition)
	add_child(body)
	body.global_transform = at
	spawned.append(body)
	_record("Stvoreno: " + definition.display_name,
		func() -> bool: return _remove(body),
		func() -> void: pass)
	changed.emit()
	return body


## Undoes the most recent action that still has an effect. Returns false when the
## history is empty.
func undo() -> bool:
	while not _history.is_empty():
		var action: Dictionary = _history.pop_back()
		var had_effect: bool = action.undo.call()
		if had_effect:
			changed.emit()
			return true
	changed.emit()
	return false


## Removes every spawned object. Undo puts them back where they were.
func clear_all() -> int:
	if spawned.is_empty():
		return 0
	var removed: Array[Grabbable] = []
	var transforms: Array[Transform3D] = []
	for body in spawned:
		_release_holders(body)
		removed.append(body)
		transforms.append(body.global_transform)
		remove_child(body)
	spawned.clear()
	_record("Očišćeno: %d" % removed.size(),
		func() -> bool: return _restore(removed, transforms),
		func() -> void:
			for body in removed:
				if is_instance_valid(body) and not body.is_inside_tree():
					body.free())
	changed.emit()
	return removed.size()


## Removes every object and forgets the history (no undo). Used when a level is
## reset or a save is loaded.
func reset() -> void:
	for body in spawned:
		_release_holders(body)
		body.queue_free()
	spawned.clear()
	for action in _history:
		action.discard.call()
	_history.clear()
	changed.emit()


func last_action_label() -> String:
	return _history.back().label if not _history.is_empty() else ""


func _record(label: String, undo_action: Callable, discard: Callable) -> void:
	_history.append({"label": label, "undo": undo_action, "discard": discard})
	while _history.size() > MAX_UNDO:
		var dropped: Dictionary = _history.pop_front()
		dropped.discard.call()


func _remove(body: Grabbable) -> bool:
	if not is_instance_valid(body) or not spawned.has(body):
		return false
	_release_holders(body)
	spawned.erase(body)
	body.queue_free()
	return true


func _restore(bodies: Array[Grabbable], transforms: Array[Transform3D]) -> bool:
	var restored := 0
	for i in bodies.size():
		var body := bodies[i]
		if not is_instance_valid(body) or body.is_inside_tree():
			continue
		add_child(body)
		body.global_transform = transforms[i]
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		spawned.append(body)
		restored += 1
	return restored > 0


func _release_holders(body: Grabbable) -> void:
	for holder in body.holders.duplicate():
		(holder as HandGrabber).release(false)


func _physics_process(_delta: float) -> void:
	for i in range(spawned.size() - 1, -1, -1):
		var body := spawned[i]
		if body.global_position.y < KILL_Y and not body.is_held():
			spawned.remove_at(i)
			body.queue_free()
			changed.emit()


func _exit_tree() -> void:
	# Free objects that only the undo history still references.
	for action in _history:
		action.discard.call()
	_history.clear()
