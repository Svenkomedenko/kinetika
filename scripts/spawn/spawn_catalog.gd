class_name SpawnCatalog
extends RefCounted
## The list of everything the spawn menu offers, read from data/manifest.json and
## data/blocks.json.

const MANIFEST_PATH := "res://data/manifest.json"
const BLOCKS_PATH := "res://data/blocks.json"
const MODEL_ROOT := "res://models"
const BLOCK_MODEL_ROOT := "res://spline/blocks"

## Objects heavier than this are flagged as two-handed.
const TWO_HANDED_MASS := 30.0

const MENU_CATEGORIES := {
	"props": SpawnableDefinition.Category.PROPS,
	"weapons": SpawnableDefinition.Category.WEAPONS,
	"enemies": SpawnableDefinition.Category.ENEMIES,
	"vehicles": SpawnableDefinition.Category.VEHICLES,
	"tools": SpawnableDefinition.Category.TOOLS,
}

## Weapons are assemblies of several Mint parts; they arrive in M7 and M8.
const WEAPON_ASSEMBLIES := {
	"weapon_pistol": ["Pištolj", "M7"],
	"weapon_smg": ["SMG", "M8"],
	"weapon_shotgun": ["Sačmarica", "M8"],
	"weapon_rifle": ["Puška", "M8"],
}

var definitions: Array[SpawnableDefinition] = []

static var _default: SpawnCatalog


## The shared catalog, loaded on first use.
static func get_default() -> SpawnCatalog:
	if _default == null:
		_default = SpawnCatalog.new()
		_default.load_files(MANIFEST_PATH, BLOCKS_PATH)
	return _default


func load_files(manifest_path: String, blocks_path: String) -> void:
	definitions.clear()
	var manifest: Variant = _read_json(manifest_path)
	if manifest is Dictionary:
		_add_manifest(manifest)
	var blocks: Variant = _read_json(blocks_path)
	if blocks is Dictionary:
		_add_blocks(blocks)


func get_by_id(id: String) -> SpawnableDefinition:
	for definition in definitions:
		if definition.id == id:
			return definition
	return null


func in_category(category: SpawnableDefinition.Category) -> Array[SpawnableDefinition]:
	var result: Array[SpawnableDefinition] = []
	for definition in definitions:
		if definition.category == category:
			result.append(definition)
	return result


func available() -> Array[SpawnableDefinition]:
	var result: Array[SpawnableDefinition] = []
	for definition in definitions:
		if definition.is_available():
			result.append(definition)
	return result


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("SpawnCatalog: missing " + path)
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _add_manifest(manifest: Dictionary) -> void:
	var materials: Dictionary = manifest.get("physics_materials", {})
	for asset in manifest.get("assets", []):
		var menu: Variant = asset.get("spawn_menu")
		if menu == null or not MENU_CATEGORIES.has(menu):
			continue
		var physics: Dictionary = asset.get("physics", {})
		var d := SpawnableDefinition.new()
		d.id = asset.get("id", "")
		d.display_name = asset.get("name_hr", asset.get("name", d.id))
		d.category = MENU_CATEGORIES[menu]
		d.size = _vec3(asset.get("dimensions_m", [1, 1, 1]))
		d.mass = float(physics.get("mass_kg", 1.0))
		d.material = physics.get("material", "metal")
		d.shape = _placeholder_shape(d.id, str(physics.get("collider", "box")), d.size)
		_apply_material(d, materials)
		d.two_handed = d.mass >= TWO_HANDED_MASS
		d.model_path = "%s/%s/%s.glb" % [MODEL_ROOT, str(asset.get("category", "props")).to_lower(), d.id]
		if asset.get("category", "") != "Props":
			d.requires_milestone = asset.get("milestone", "M?")
		definitions.append(d)
	for id in WEAPON_ASSEMBLIES:
		var d := SpawnableDefinition.new()
		d.id = id
		d.display_name = WEAPON_ASSEMBLIES[id][0]
		d.category = SpawnableDefinition.Category.WEAPONS
		d.requires_milestone = WEAPON_ASSEMBLIES[id][1]
		d.size = Vector3(0.05, 0.15, 0.25)
		definitions.append(d)


func _add_blocks(data: Dictionary) -> void:
	for block in data.get("blocks", []):
		var d := SpawnableDefinition.new()
		d.id = block.get("id", "")
		d.display_name = block.get("name_hr", d.id)
		d.category = SpawnableDefinition.Category.BLOCKS
		d.size = _vec3(block.get("size_m", [1, 1, 1]))
		d.mass = float(block.get("mass_kg", 10.0))
		d.material = "concrete"
		d.friction = 0.7
		d.bounce = 0.05
		d.shape = block.get("shape", "box")
		d.two_handed = d.mass >= TWO_HANDED_MASS
		d.model_path = "%s/%s.glb" % [BLOCK_MODEL_ROOT, d.id]
		for key in block:
			if not key in ["id", "name_hr", "size_m", "mass_kg", "shape"]:
				d.extra[key] = block[key]
		definitions.append(d)


func _apply_material(d: SpawnableDefinition, materials: Dictionary) -> void:
	var m: Dictionary = materials.get(d.material, {})
	d.friction = float(m.get("static_friction", 0.5))
	d.bounce = float(m.get("bounciness", 0.0))


## Chooses a placeholder shape that matches the manifest collider type.
static func _placeholder_shape(id: String, collider: String, size: Vector3) -> String:
	match collider:
		"sphere":
			return "sphere"
		"capsule":
			return "capsule"
		"convex":
			return "cone" if id.contains("cone") else "cylinder"
		_:
			return "box"


static func _vec3(values: Array) -> Vector3:
	if values.size() < 3:
		return Vector3.ONE
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
