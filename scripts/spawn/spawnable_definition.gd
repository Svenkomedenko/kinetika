class_name SpawnableDefinition
extends Resource
## One entry of the spawn menu. Built from data/manifest.json (Mint assets) and
## data/blocks.json (Spline building blocks) by SpawnCatalog, so a new asset needs
## no code change.

enum Category { PROPS, BLOCKS, WEAPONS, ENEMIES, VEHICLES, TOOLS }

const CATEGORY_NAMES := {
	Category.PROPS: "Rekviziti",
	Category.BLOCKS: "Blokovi",
	Category.WEAPONS: "Oružje",
	Category.ENEMIES: "Neprijatelji",
	Category.VEHICLES: "Vozila",
	Category.TOOLS: "Alati",
}

@export var id := ""
@export var display_name := ""
@export var category: Category = Category.PROPS
## Size in metres (x width, y height, z length). The origin is at the centre of the
## bottom face, so objects can be placed on surfaces.
@export var size := Vector3.ONE
@export var mass := 1.0
## Physics material name from the manifest: metal, wood, plastic, rubber, concrete.
@export var material := "metal"
## Placeholder and collider shape: box, sphere, capsule, cylinder, cone, wedge,
## stairs, arch, window_wall, quarter_pipe.
@export var shape := "box"
@export var friction := 0.5
@export var bounce := 0.0
@export var two_handed := false
## Model file (GLB). When it exists it replaces the placeholder mesh.
@export var model_path := ""
## Empty when spawnable now; otherwise the milestone that implements it (e.g. "M7").
@export var requires_milestone := ""
## Shape-specific parameters (steps, opening_m ...).
@export var extra := {}


func is_available() -> bool:
	return requires_milestone == ""


func category_name() -> String:
	return CATEGORY_NAMES.get(category, "?")
