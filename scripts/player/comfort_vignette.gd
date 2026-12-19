class_name ComfortVignette
extends MeshInstance3D
## Darkens the edges of the view while moving or turning artificially, which reduces
## motion sickness. A full-screen quad drawn per eye (child of the XR camera).

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float inner_radius = 0.45;
uniform float outer_radius = 0.95;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = smoothstep(inner_radius, outer_radius, d) * strength;
}
"""

## Strength rises at this rate (per second) and falls at half of it.
@export var fade_speed := 4.0

var _material: ShaderMaterial
var _strength := 0.0


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	material_override = _material
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## Sets the target amount of motion (0..1); scaled by the comfort setting.
func update_motion(amount: float, delta: float) -> void:
	var target := clampf(amount, 0.0, 1.0) * ComfortSettings.get_active().vignette
	var speed := fade_speed if target > _strength else fade_speed * 0.5
	_strength = move_toward(_strength, target, speed * delta)
	visible = _strength > 0.01
	_material.set_shader_parameter("strength", _strength)


func get_strength() -> float:
	return _strength
