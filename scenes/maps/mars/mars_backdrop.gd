class_name MarsBackdrop
extends Node2D

## Procedural landscape silhouettes behind the Martian arena, one node per parallax layer: the broad
## shield volcano and distant ridges far away, flat-topped mesas with sediment beds in the middle, and a
## dark jagged ridge with boulders up close. One mesh per layer, drawn with ridge.gdshader, built once.

enum Kind { FAR, MID, NEAR }

const RIDGE_SHADER: Shader = preload("res://scenes/maps/environment/ridge.gdshader")
const NOISE_TEXTURE: Texture2D = preload("res://assets/fx/noise_fbm.png")
## The sun of mars_sky.gdshader in the layers' coordinates.
const SUN: Vector2 = Vector2(272.0, -148.0)
## ridge.gdshader per layer; the mist runs relative to the baseline.
const LOOKS: Dictionary = {
	Kind.FAR: {&"relief": 0.34, &"relief_scale": Vector2(0.0018, 0.0012), &"rim_strength": 0.6, &"rim_width": 4.0, &"bleed": 0.16, &"bleed_radius": 420.0,
		&"mist_color": Color(0.84, 0.56, 0.4), &"mist_top": -90.0, &"mist_bottom": 40.0, &"mist_strength": 0.75, &"beds": 0.1},
	Kind.MID: {&"relief": 0.66, &"relief_scale": Vector2(0.0046, 0.0012), &"rim_strength": 0.7, &"rim_width": 5.0, &"bleed": 0.1, &"bleed_radius": 460.0,
		&"mist_color": Color(0.76, 0.47, 0.32), &"mist_top": -70.0, &"mist_bottom": 70.0, &"mist_strength": 0.85, &"beds": 0.36, &"bed_height": 15.0},
	Kind.NEAR: {&"relief": 0.8, &"relief_scale": Vector2(0.0052, 0.0036), &"rim_strength": 0.55, &"rim_width": 5.0, &"bleed": 0.05, &"bleed_radius": 460.0,
		&"mist_color": Color(0.5, 0.27, 0.19), &"mist_top": 40.0, &"mist_bottom": 330.0, &"mist_strength": 0.6, &"beds": 0.2, &"bed_height": 24.0},
}

@export var kind: Kind = Kind.MID
@export var span: float = 5200.0
@export var baseline: float = 0.0
@export var top_color: Color = Color(0.62, 0.34, 0.22)
@export var base_color: Color = Color(0.36, 0.17, 0.11)
@export var rim_color: Color = Color(1.0, 0.78, 0.55, 0.35)
@export var seed_value: int = 7

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _profile_points: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_rng.seed = seed_value
	_profile_points = _profile()
	var top_y: float = INF
	for point in _profile_points:
		top_y = minf(top_y, point.y)
	var mesh: BackdropMesh = BackdropMesh.new()
	mesh.lit_skirt(_profile_points, baseline + 900.0, top_color, base_color, top_y, SUN)
	if kind == Kind.NEAR:
		_add_boulders(mesh, _profile_points)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = RIDGE_SHADER
	material.set_shader_parameter(&"noise_tex", NOISE_TEXTURE)
	material.set_shader_parameter(&"sun_px", SUN)
	material.set_shader_parameter(&"sun_color", rim_color.lerp(Color(1.0, 0.86, 0.72), 0.5))
	var settings: Dictionary = LOOKS[kind]
	for key in settings.keys():
		material.set_shader_parameter(key, settings[key])
	material.set_shader_parameter(&"mist_top", baseline + float(settings[&"mist_top"]))
	material.set_shader_parameter(&"mist_bottom", baseline + float(settings[&"mist_bottom"]))
	mesh.commit(self, "Silhouette", material)


## Height of the silhouette's top edge at a local x (for placing props on the ground).
func surface_y(x: float) -> float:
	if _profile_points.is_empty():
		return baseline
	var step: float = _profile_points[1].x - _profile_points[0].x
	var index: int = clampi(int((x - _profile_points[0].x) / step), 0, _profile_points.size() - 2)
	var a: Vector2 = _profile_points[index]
	var b: Vector2 = _profile_points[index + 1]
	return lerpf(a.y, b.y, clampf((x - a.x) / maxf(b.x - a.x, 0.001), 0.0, 1.0))


func _profile() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var step: float = 6.0
	var x: float = -span * 0.5
	var mesas: Array = _mesas()
	var phase_a: float = _rng.randf() * TAU
	var phase_b: float = _rng.randf() * TAU
	while x <= span * 0.5:
		var h: float = 0.0
		match kind:
			Kind.FAR:
				# Shield volcano: a very wide gentle cone with a caldera notch, plus low ridges.
				var v: float = x - 380.0
				h = 120.0 * exp(-pow(v / 760.0, 2.0)) - 14.0 * exp(-pow(v / 90.0, 2.0))
				h += 30.0 + sin(x * 0.0021 + phase_a) * 16.0 + sin(x * 0.0057 + phase_b) * 7.0
			Kind.MID:
				h = 34.0 + sin(x * 0.003 + phase_a) * 14.0 + sin(x * 0.011 + phase_b) * 5.0
				for mesa in mesas:
					var edge: float = (absf(x - float(mesa["x"])) - float(mesa["w"]) * 0.5) / float(mesa["soft"])
					var plateau: float = 1.0 - smoothstep(0.0, 1.0, edge)
					var tier_edge: float = (absf(x - float(mesa["x"]) - float(mesa["tier_shift"])) - float(mesa["w"]) * float(mesa["tier"]) * 0.5) / (float(mesa["soft"]) * 0.6)
					var tier: float = (1.0 - smoothstep(0.0, 1.0, tier_edge)) * float(mesa["tier_h"])
					h = maxf(h, float(mesa["h"]) * plateau + tier + sin(x * 0.05 + float(mesa["x"])) * 1.6 - absf(sin(x * 0.13 + float(mesa["w"]))) * 3.4 * plateau)
			Kind.NEAR:
				h = 40.0 + sin(x * 0.006 + phase_a) * 26.0 + sin(x * 0.019 + phase_b) * 11.0
				h += absf(sin(x * 0.043 + phase_a * 2.0)) * 14.0 + _rng.randf_range(-2.0, 2.0)
		points.append(Vector2(x, baseline - h))
		x += step
	return points


func _mesas() -> Array:
	var mesas: Array = []
	if kind != Kind.MID:
		return mesas
	var x: float = -span * 0.5 + _rng.randf_range(80.0, 260.0)
	while x < span * 0.5:
		var width: float = _rng.randf_range(140.0, 420.0)
		mesas.append({
			"x": x + width * 0.5, "w": width, "h": _rng.randf_range(70.0, 150.0), "soft": _rng.randf_range(10.0, 26.0),
			"tier": _rng.randf_range(0.3, 0.6), "tier_h": _rng.randf_range(0.0, 46.0) if _rng.randf() < 0.65 else 0.0,
			"tier_shift": _rng.randf_range(-0.2, 0.2) * width,
		})
		x += width + _rng.randf_range(160.0, 460.0)
	return mesas


func _add_boulders(mesh: BackdropMesh, profile: PackedVector2Array) -> void:
	for index in range(26):
		var point: Vector2 = profile[_rng.randi() % profile.size()]
		var radius: float = _rng.randf_range(5.0, 17.0)
		var shape: PackedVector2Array = PackedVector2Array()
		for corner in range(9):
			var angle: float = TAU * float(corner) / 9.0
			shape.append(point + Vector2(cos(angle) * radius * _rng.randf_range(0.8, 1.15), sin(angle) * radius * 0.62 * _rng.randf_range(0.8, 1.1) + 2.0))
		var center: Vector2 = point + Vector2(0.0, 2.0)
		var color: Color = top_color.lerp(base_color, _rng.randf_range(0.1, 0.5))
		for corner in range(9):
			var a: Vector2 = shape[corner]
			var b: Vector2 = shape[(corner + 1) % 9]
			var facing: float = clampf(((a + b) * 0.5 - center).normalized().dot((SUN - center).normalized()), 0.0, 1.0)
			mesh.tri_edges(center, a, b, color, color, color, Vector2(radius, facing), Vector2(0.0, facing), Vector2(0.0, facing))
