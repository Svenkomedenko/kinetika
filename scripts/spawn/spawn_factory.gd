class_name SpawnFactory
extends RefCounted
## Builds spawnable objects from their definitions: a Grabbable with collision shapes
## matching the definition and either the GLB model (when it exists) or a procedural
## placeholder of the right shape, size and colour. The origin of every object is
## the centre of its bottom face.

const WOOD := Color("#8A6A48")

## Per-definition cache of collision shape descriptions: [{shape, transform}].
static var _shape_cache := {}


static func build_body(definition: SpawnableDefinition) -> Grabbable:
	var body := Grabbable.new()
	body.name = definition.id
	body.mass = definition.mass
	body.two_handed = definition.two_handed
	body.collision_layer = Layers.PROPS
	body.collision_mask = Layers.PROP_MASK
	var physics_material := PhysicsMaterial.new()
	physics_material.friction = definition.friction
	physics_material.bounce = definition.bounce
	body.physics_material_override = physics_material
	body.set_meta("spawn_id", definition.id)
	for part in collision_parts(definition):
		var node := CollisionShape3D.new()
		node.shape = part.shape
		node.transform = part.transform
		body.add_child(node)
	body.add_child(build_visual(definition))
	return body


## Collision shapes in object space (origin at the bottom centre).
static func collision_parts(definition: SpawnableDefinition) -> Array:
	if _shape_cache.has(definition):
		return _shape_cache[definition]
	var parts := []
	for piece in _pieces(definition):
		parts.append({"shape": piece.shape, "transform": piece.transform})
	_shape_cache[definition] = parts
	return parts


## Visual node: the GLB model scaled to the definition size, or the placeholder.
static func build_visual(definition: SpawnableDefinition, override_material: Material = null) -> Node3D:
	var model := _load_model(definition.model_path)
	if model != null:
		_fit_model(model, definition.size)
		if override_material != null:
			_override_materials(model, override_material)
		return model
	var root := Node3D.new()
	root.name = "TODO_placeholder_" + definition.id
	var material := override_material if override_material != null else _material_for(definition)
	for piece in _pieces(definition):
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = piece.mesh
		mesh_instance.transform = piece.mesh_transform
		mesh_instance.material_override = material
		root.add_child(mesh_instance)
	return root


static func _material_for(definition: SpawnableDefinition) -> Material:
	if definition.category == SpawnableDefinition.Category.BLOCKS:
		return Palette.material(Palette.OFFWHITE, 0.7)
	match definition.material:
		"wood":
			return Palette.material(WOOD, 0.8)
		"plastic":
			return Palette.material(Palette.ORANGE, 0.5)
		"rubber":
			return Palette.material(Palette.RUBBER, 0.9)
		"concrete":
			return Palette.material(Palette.OFFWHITE.darkened(0.25), 0.9)
		_:
			return Palette.material(Palette.GUNMETAL, 0.45, 0.6)


# --- Placeholder geometry ------------------------------------------------------

## Each piece: {shape, transform, mesh, mesh_transform}.
static func _pieces(d: SpawnableDefinition) -> Array:
	var s := d.size
	match d.shape:
		"sphere":
			var r := minf(s.x, minf(s.y, s.z)) * 0.5
			var shape := SphereShape3D.new()
			shape.radius = r
			var mesh := SphereMesh.new()
			mesh.radius = r
			mesh.height = r * 2.0
			var t := Transform3D(Basis.IDENTITY, Vector3(0.0, r, 0.0))
			return [{"shape": shape, "transform": t, "mesh": mesh, "mesh_transform": t}]
		"capsule":
			return [_axial(s, "capsule")]
		"cylinder":
			return [_axial(s, "cylinder")]
		"cone":
			return [_axial(s, "cone")]
		"wedge":
			return [_prism(PackedVector2Array([Vector2(s.z * 0.5, 0.0), Vector2(-s.z * 0.5, 0.0), Vector2(-s.z * 0.5, s.y)]), s.x)]
		"stairs":
			var steps := int(d.extra.get("steps", 4))
			var pieces := []
			var depth := s.z / steps
			for i in steps:
				var h := s.y * (i + 1) / steps
				pieces.append(_box(Vector3(s.x, h, depth), Vector3(0.0, h * 0.5, s.z * 0.5 - depth * (i + 0.5))))
			return pieces
		"arch":
			var pillar := s.x * 0.2
			var beam := s.y * 0.25
			return [
				_box(Vector3(pillar, s.y - beam, s.z), Vector3(-(s.x - pillar) * 0.5, (s.y - beam) * 0.5, 0.0)),
				_box(Vector3(pillar, s.y - beam, s.z), Vector3((s.x - pillar) * 0.5, (s.y - beam) * 0.5, 0.0)),
				_box(Vector3(s.x, beam, s.z), Vector3(0.0, s.y - beam * 0.5, 0.0)),
			]
		"window_wall":
			var opening: Array = d.extra.get("opening_m", [s.x * 0.5, s.y * 0.4])
			var ow := float(opening[0])
			var oh := float(opening[1])
			var bottom := (s.y - oh) * 0.55
			var top := s.y - oh - bottom
			var side := (s.x - ow) * 0.5
			return [
				_box(Vector3(side, s.y, s.z), Vector3(-(ow + side) * 0.5, s.y * 0.5, 0.0)),
				_box(Vector3(side, s.y, s.z), Vector3((ow + side) * 0.5, s.y * 0.5, 0.0)),
				_box(Vector3(ow, bottom, s.z), Vector3(0.0, bottom * 0.5, 0.0)),
				_box(Vector3(ow, top, s.z), Vector3(0.0, s.y - top * 0.5, 0.0)),
			]
		"quarter_pipe":
			# Concave quarter circle rising toward -Z, built from convex slices.
			var pieces := []
			var segments := 6
			var radius := minf(s.y, s.z)
			var previous := Vector2(s.z * 0.5, 0.0)
			for i in segments:
				var a := PI * 0.5 * (i + 1) / segments
				var point := Vector2(s.z * 0.5 - radius * sin(a), radius - radius * cos(a))
				pieces.append(_prism(PackedVector2Array([previous, Vector2(previous.x, 0.0), Vector2(point.x, 0.0), point]), s.x))
				previous = point
			if s.z > radius + 0.001:
				var back := s.z - radius
				pieces.append(_box(Vector3(s.x, s.y, back), Vector3(0.0, s.y * 0.5, -s.z * 0.5 + back * 0.5)))
			return pieces
		_:
			return [_box(s, Vector3(0.0, s.y * 0.5, 0.0))]


static func _box(size: Vector3, center: Vector3) -> Dictionary:
	var shape := BoxShape3D.new()
	shape.size = size
	var mesh := BoxMesh.new()
	mesh.size = size
	var t := Transform3D(Basis.IDENTITY, center)
	return {"shape": shape, "transform": t, "mesh": mesh, "mesh_transform": t}


## Round shape along the axis whose size differs from the other two.
static func _axial(s: Vector3, kind: String) -> Dictionary:
	var axis := Vector3.AXIS_Y
	if is_equal_approx(s.y, s.z) and not is_equal_approx(s.x, s.y):
		axis = Vector3.AXIS_X
	elif is_equal_approx(s.x, s.y) and not is_equal_approx(s.x, s.z):
		axis = Vector3.AXIS_Z
	elif kind == "capsule":
		axis = s.max_axis_index()
	var length := s[axis]
	var others := []
	for i in 3:
		if i != axis:
			others.append(s[i])
	var radius := minf(others[0], others[1]) * 0.5
	var basis := Basis.IDENTITY
	if axis == Vector3.AXIS_X:
		basis = Basis(Vector3.BACK, PI * 0.5)
	elif axis == Vector3.AXIS_Z:
		basis = Basis(Vector3.RIGHT, PI * 0.5)
	var t := Transform3D(basis, Vector3(0.0, s.y * 0.5, 0.0))
	var shape: Shape3D
	var mesh: Mesh
	match kind:
		"capsule":
			var capsule := CapsuleShape3D.new()
			capsule.radius = radius
			capsule.height = maxf(length, radius * 2.0)
			shape = capsule
			var capsule_mesh := CapsuleMesh.new()
			capsule_mesh.radius = radius
			capsule_mesh.height = capsule.height
			mesh = capsule_mesh
		"cone":
			var cone_mesh := CylinderMesh.new()
			cone_mesh.top_radius = radius * 0.12
			cone_mesh.bottom_radius = radius
			cone_mesh.height = length
			cone_mesh.radial_segments = 16
			mesh = cone_mesh
			shape = cone_mesh.create_convex_shape()
		_:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = radius
			cylinder.height = length
			shape = cylinder
			var cylinder_mesh := CylinderMesh.new()
			cylinder_mesh.top_radius = radius
			cylinder_mesh.bottom_radius = radius
			cylinder_mesh.height = length
			cylinder_mesh.radial_segments = 20
			mesh = cylinder_mesh
	return {"shape": shape, "transform": t, "mesh": mesh, "mesh_transform": t}


## Convex prism: a (z, y) profile extruded along X, centred on X = 0.
static func _prism(profile: PackedVector2Array, width: float) -> Dictionary:
	var hx := width * 0.5
	var points := PackedVector3Array()
	for p in profile:
		points.append(Vector3(-hx, p.y, p.x))
		points.append(Vector3(hx, p.y, p.x))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := profile.size()
	var centroid := Vector3.ZERO
	for p in points:
		centroid += p
	centroid /= points.size()
	# Caps (fans) on both ends, then the side quads.
	for i in range(1, n - 1):
		for x in [-hx, hx]:
			_triangle(st, Vector3(x, profile[0].y, profile[0].x), Vector3(x, profile[i].y, profile[i].x),
				Vector3(x, profile[i + 1].y, profile[i + 1].x), centroid)
	for i in n:
		var a := profile[i]
		var b := profile[(i + 1) % n]
		if a.is_equal_approx(b):
			continue
		var a0 := Vector3(-hx, a.y, a.x)
		var a1 := Vector3(hx, a.y, a.x)
		var b0 := Vector3(-hx, b.y, b.x)
		var b1 := Vector3(hx, b.y, b.x)
		_triangle(st, a0, b0, b1, centroid)
		_triangle(st, a0, b1, a1, centroid)
	st.generate_normals()
	var mesh := st.commit()
	return {"shape": shape, "transform": Transform3D.IDENTITY, "mesh": mesh, "mesh_transform": Transform3D.IDENTITY}


## Adds a triangle wound so it faces away from `inside` (Godot front faces are
## clockwise as seen from outside). Valid for convex pieces.
static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var outward := (a + b + c) / 3.0 - inside
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


# --- Models --------------------------------------------------------------------

static func _load_model(path: String) -> Node3D:
	if path == "":
		return null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		return scene.instantiate() as Node3D if scene != null else null
	if FileAccess.file_exists(path):
		# Not imported (e.g. downloaded at runtime): load the GLB directly.
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) == OK:
			return document.generate_scene(state) as Node3D
	return null


## Scales the model uniformly so its largest dimension matches the definition and
## moves it so the bottom centre of its bounds is at the origin.
static func _fit_model(model: Node3D, size: Vector3) -> void:
	var bounds := _bounds(model, Transform3D.IDENTITY)
	if bounds.size.length() < 1e-6:
		return
	var scale := size[size.max_axis_index()] / bounds.size[bounds.size.max_axis_index()]
	var wrapper_offset := -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * scale
	model.scale = Vector3.ONE * scale
	model.position = wrapper_offset


static func _bounds(node: Node, parent: Transform3D) -> AABB:
	var t := parent
	if node is Node3D:
		t = parent * (node as Node3D).transform
	var result := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		result = t * (node as MeshInstance3D).mesh.get_aabb()
		has = true
	for child in node.get_children():
		var child_bounds := _bounds(child, t)
		if child_bounds.size.length() > 0.0:
			result = child_bounds if not has else result.merge(child_bounds)
			has = true
	return result


static func _override_materials(node: Node, material: Material) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_override = material
	for child in node.get_children():
		_override_materials(child, material)
