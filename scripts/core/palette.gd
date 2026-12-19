class_name Palette
extends RefCounted
## Shared colours (same values as the mat_* materials in SPLINE_TODO.md) and a
## material cache so placeholder geometry shares materials (fewer draw calls).

const GRAPHITE := Color("#2B2F36")
const GUNMETAL := Color("#5A6270")
const OFFWHITE := Color("#E6E4DD")
const ORANGE := Color("#FF7A1A")
const TEAL := Color("#19E3D0")
const RUBBER := Color("#1C1C1E")

static var _cache := {}


static func material(color: Color, roughness := 0.8, metallic := 0.0, emissive := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s" % [color.to_html(), roughness, metallic, emissive]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.5
	_cache[key] = m
	return m
