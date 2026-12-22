class_name VerdantBackdrop
extends Node2D

## The country behind Verdant, one node per parallax layer. FAR: two mountain ranges in the evening haze,
## the watchtowers on the nearer one. HILLS: wooded hills with a river of mist between them. FOREST: the
## dark pine edge close to the arena. Every layer is one mesh drawn with ridge.gdshader, built once.

enum Kind { FAR, HILLS, FOREST }

const RIDGE_SHADER: Shader = preload("res://scenes/maps/environment/ridge.gdshader")
const NOISE_TEXTURE: Texture2D = preload("res://assets/fx/noise_fbm.png")

@export var kind: Kind = Kind.HILLS
@export var span: float = 5600.0
## The sun in this layer's own coordinates.
@export var sun: Vector2 = Vector2(-6.0, -95.0)
@export var sun_color: Color = Color(1.0, 0.8, 0.5)
@export var mist_color: Color = Color(0.56, 0.68, 0.56)
## Where the watchtowers stand (FAR): their lamps are separate Searchlight nodes at the same spots.
@export var towers: PackedVector2Array = PackedVector2Array()
@export var seed_value: int = 5

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _noise: FastNoiseLite = FastNoiseLite.new()


func _ready() -> void:
	_rng.seed = seed_value
	_noise.seed = seed_value
	match kind:
		Kind.FAR:
			_build_far()
		Kind.HILLS:
			_build_hills()
		Kind.FOREST:
			_build_forest()


# --- Layers -------------------------------------------------------------------------------------------------

func _build_far() -> void:
	var back: BackdropMesh = BackdropMesh.new()
	var peaks: PackedVector2Array = _ridge_line(-62.0, 170.0, 0.0011, 0.55, 9.0)
	back.lit_skirt(peaks, 420.0, Color(0.33, 0.43, 0.4), Color(0.4, 0.49, 0.42), -190.0, sun)
	_commit(back, "Peaks", {&"mist_top": -120.0, &"mist_bottom": 10.0, &"mist_strength": 0.86, &"relief": 0.3,
		&"relief_scale": Vector2(0.0021, 0.0012), &"rim_strength": 0.75, &"rim_width": 5.0, &"bleed": 0.3})
	var front: BackdropMesh = BackdropMesh.new()
	_noise.seed = seed_value + 31
	var range_line: PackedVector2Array = _ridge_line(-6.0, 120.0, 0.0015, 0.5, 9.0)
	for tower in towers:
		_raise(range_line, tower.x, tower.y + 34.0, 210.0)
	front.lit_skirt(range_line, 460.0, Color(0.19, 0.3, 0.27), Color(0.24, 0.35, 0.29), -110.0, sun)
	_tree_line(front, range_line, 9.0, Vector2(6.0, 13.0), Color(0.16, 0.26, 0.23), 0.5)
	for tower in towers:
		_watchtower(front, tower, Color(0.13, 0.2, 0.18))
	_commit(front, "Range", {&"mist_top": -50.0, &"mist_bottom": 110.0, &"mist_strength": 0.9, &"relief": 0.42,
		&"relief_scale": Vector2(0.0026, 0.0017), &"rim_strength": 0.6, &"rim_width": 4.5, &"bleed": 0.24})


func _build_hills() -> void:
	var back: BackdropMesh = BackdropMesh.new()
	var line: PackedVector2Array = _ridge_line(70.0, 120.0, 0.0012, 0.2, 10.0)
	back.lit_skirt(line, 700.0, Color(0.105, 0.2, 0.17), Color(0.13, 0.235, 0.185), -30.0, sun)
	_tree_line(back, line, 8.0, Vector2(12.0, 26.0), Color(0.085, 0.165, 0.14), 0.75)
	_commit(back, "FarHills", {&"mist_top": 40.0, &"mist_bottom": 230.0, &"mist_strength": 0.8, &"relief": 0.62,
		&"relief_scale": Vector2(0.0052, 0.0061), &"rim_strength": 0.5, &"rim_width": 5.0, &"bleed": 0.16, &"bleed_radius": 480.0})
	var front: BackdropMesh = BackdropMesh.new()
	_noise.seed = seed_value + 77
	line = _ridge_line(172.0, 110.0, 0.0014, 0.15, 10.0)
	front.lit_skirt(line, 900.0, Color(0.06, 0.135, 0.115), Color(0.075, 0.155, 0.125), 80.0, sun)
	_tree_line(front, line, 11.0, Vector2(20.0, 42.0), Color(0.048, 0.108, 0.093), 0.7)
	_commit(front, "NearHills", {&"mist_top": 150.0, &"mist_bottom": 380.0, &"mist_strength": 0.62, &"relief": 0.7,
		&"relief_scale": Vector2(0.0064, 0.0078), &"rim_strength": 0.42, &"rim_width": 5.0, &"bleed": 0.09, &"bleed_radius": 480.0})


func _build_forest() -> void:
	var mesh: BackdropMesh = BackdropMesh.new()
	var line: PackedVector2Array = _ridge_line(268.0, 90.0, 0.0017, 0.1, 12.0)
	_tree_line(mesh, line, 24.0, Vector2(60.0, 118.0), Color(0.04, 0.088, 0.08), 0.66)
	mesh.lit_skirt(line, 1100.0, Color(0.032, 0.076, 0.07), Color(0.02, 0.05, 0.048), 200.0, sun)
	_tree_line(mesh, line, 30.0, Vector2(74.0, 150.0), Color(0.026, 0.062, 0.058), 0.42)
	_commit(mesh, "Forest", {&"mist_top": 260.0, &"mist_bottom": 560.0, &"mist_strength": 0.4, &"relief": 0.6,
		&"relief_scale": Vector2(0.0085, 0.0095), &"rim_strength": 0.34, &"rim_width": 6.0, &"bleed": 0.045, &"bleed_radius": 520.0,
		&"mist_color": mist_color.darkened(0.45)})


func _commit(mesh: BackdropMesh, mesh_name: String, settings: Dictionary) -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = RIDGE_SHADER
	material.set_shader_parameter(&"noise_tex", NOISE_TEXTURE)
	material.set_shader_parameter(&"sun_px", sun)
	material.set_shader_parameter(&"sun_color", sun_color)
	material.set_shader_parameter(&"mist_color", mist_color)
	for key in settings.keys():
		material.set_shader_parameter(key, settings[key])
	mesh.commit(self, mesh_name, material)


# --- Shapes -------------------------------------------------------------------------------------------------

## A skyline around `base` reaching `height` above it: broad swells, with `sharpness` of ridged noise for
## peaks and crags over them.
func _ridge_line(base: float, height: float, frequency: float, sharpness: float, step: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var x: float = -span * 0.5
	while x <= span * 0.5:
		var swell: float = _noise.get_noise_2d(x * frequency, 0.0) * 0.5 + 0.5
		swell = swell * 0.75 + (_noise.get_noise_2d(x * frequency * 2.7, 40.0) * 0.5 + 0.5) * 0.25
		var crag: float = 0.0
		var weight: float = 0.55
		var f: float = frequency * 2.1
		for octave in range(5):
			crag += (1.0 - absf(_noise.get_noise_2d(x * f, 90.0 + octave * 17.0)) * 1.9) * weight
			weight *= 0.5
			f *= 2.15
		points.append(Vector2(x, base - height * lerpf(swell, swell * 0.45 + maxf(crag, 0.0) * 0.55, sharpness)))
		x += step
	return points


## Lifts the skyline into a hill whose top reaches (x, y).
func _raise(line: PackedVector2Array, x: float, y: float, width: float) -> void:
	var current: float = _height_at(line, x)
	for index in range(line.size()):
		var fall: float = exp(-pow((line[index].x - x) / width, 2.0) * 2.4)
		line[index].y = lerpf(line[index].y, line[index].y + (y - current), fall)
		# A small level shelf for the tower to stand on.
		if absf(line[index].x - x) < 26.0:
			line[index].y = y


func _height_at(line: PackedVector2Array, x: float) -> float:
	var step: float = line[1].x - line[0].x
	var index: int = clampi(int((x - line[0].x) / step), 0, line.size() - 2)
	return lerpf(line[index].y, line[index + 1].y, clampf((x - line[index].x) / step, 0.0, 1.0))


## Pines along a skyline in stands: `cover` is how much of the line is wooded.
func _tree_line(mesh: BackdropMesh, line: PackedVector2Array, spacing: float, heights: Vector2, color: Color, cover: float) -> void:
	var phase: float = _rng.randf() * 1000.0
	var x: float = -span * 0.5
	while x < span * 0.5:
		var stand: float = _noise.get_noise_2d(x * 0.0042 + phase, 300.0) * 0.5 + 0.5
		var near_tower: bool = false
		for tower in towers:
			near_tower = near_tower or absf(x - tower.x) < 34.0
		if stand > 1.0 - cover and not near_tower:
			# Taller in the middle of a stand, scrub at its edges.
			var grown: float = clampf((stand - (1.0 - cover)) * 5.0, 0.35, 1.0)
			_pine(mesh, Vector2(x, _height_at(line, x) + 2.0), _rng.randf_range(heights.x, heights.y) * grown, color.lightened(_rng.randf_range(0.0, 0.05)))
		x += spacing * _rng.randf_range(0.5, 1.5)


## A pine as ragged tiers of drooping boughs. The side towards the sun carries the lit edge.
func _pine(mesh: BackdropMesh, foot: Vector2, height: float, color: Color) -> void:
	var half: float = height * _rng.randf_range(0.17, 0.24)
	var tiers: int = clampi(int(height / 9.0), 3, 11)
	var lean: float = _rng.randf_range(-0.03, 0.03) * height
	var sun_side: float = signf(sun.x - foot.x)
	var edge: Vector2 = Vector2(0.0, 0.85)
	var inner: Vector2 = Vector2(maxf(half * 0.9, 9.0), 0.85)
	mesh.box(Rect2(foot.x - height * 0.014, foot.y - height * 0.2, height * 0.028, height * 0.2 + 4.0), color, color)
	for tier in range(tiers):
		var t: float = float(tier) / float(tiers)
		var low: float = foot.y - height * (0.08 + t * 0.84)
		var high: float = low - height * (0.84 / float(tiers)) * 1.9
		var reach: float = half * pow(1.0 - t, 0.86) + height * 0.008
		var axis: float = foot.x + lean * t
		var apex: Vector2 = Vector2(axis, maxf(high, foot.y - height))
		for side in [-1.0, 1.0]:
			var out: float = reach * _rng.randf_range(0.72, 1.15)
			var tip: Vector2 = Vector2(axis + side * out, low + out * _rng.randf_range(0.08, 0.3))
			var root: Vector2 = Vector2(axis, low - height * 0.01)
			var notch: Vector2 = Vector2(axis + side * out * 0.45, low - height * 0.012)
			var lit: bool = side == sun_side
			mesh.tri_edges(apex, tip, notch, color, color, color, edge if lit else BackdropMesh.DEEP, edge if lit else BackdropMesh.DEEP, inner if lit else BackdropMesh.DEEP)
			mesh.tri_edges(apex, notch, root, color, color, color, inner if lit else BackdropMesh.DEEP, inner if lit else BackdropMesh.DEEP, BackdropMesh.DEEP)


## An old watchtower: battered legs, a cabin under a wide roof, a low annexe. `lamp` is the cabin's middle.
func _watchtower(mesh: BackdropMesh, lamp: Vector2, color: Color) -> void:
	var foot: float = lamp.y + 38.0
	var lit: float = signf(sun.x - lamp.x)
	for side in [-1.0, 1.0]:
		mesh.quad(Vector2(lamp.x + side * 9.0, lamp.y + 7.0), Vector2(lamp.x + side * 6.5, lamp.y + 7.0), Vector2(lamp.x + side * 10.5, foot), Vector2(lamp.x + side * 13.5, foot), color)
	for step in range(3):
		var y: float = lamp.y + 10.0 + step * 9.0
		var w: float = 8.0 + step * 1.6
		mesh.quad(Vector2(lamp.x - w, y), Vector2(lamp.x - w + 1.6, y), Vector2(lamp.x + w + 1.6, y + 8.0), Vector2(lamp.x + w, y + 8.0), color)
		mesh.quad(Vector2(lamp.x + w, y), Vector2(lamp.x + w - 1.6, y), Vector2(lamp.x - w - 1.6, y + 8.0), Vector2(lamp.x - w, y + 8.0), color)
	mesh.box(Rect2(lamp.x - 13.0, lamp.y + 4.5, 26.0, 3.2), color, color)
	for x in [-10.5, -3.0, 4.0, 9.5]:
		mesh.box(Rect2(lamp.x + x, lamp.y - 6.0, 1.6, 11.0), color, color)
	mesh.box(Rect2(lamp.x - 10.0, lamp.y + 0.5, 20.0, 4.5), color, color)
	mesh.quad(Vector2(lamp.x - 15.0, lamp.y - 5.0), Vector2(lamp.x - 8.0, lamp.y - 10.5), Vector2(lamp.x + 8.0, lamp.y - 10.5), Vector2(lamp.x + 15.0, lamp.y - 5.0), color)
	mesh.box(Rect2(lamp.x - 0.6, lamp.y - 22.0, 1.2, 12.0), color, color)
	var edge_x: float = lamp.x + lit * 8.0
	mesh.tri_edges(Vector2(edge_x, lamp.y - 10.5), Vector2(lamp.x + lit * 15.0, lamp.y - 5.0), Vector2(edge_x - lit * 6.0, lamp.y - 5.0), color, color, color,
		Vector2(0.0, 1.0), Vector2(0.0, 1.0), Vector2(8.0, 1.0))
	mesh.box(Rect2(lamp.x + 15.0, foot - 13.0, 24.0, 15.0), color, color)
	mesh.box(Rect2(lamp.x + 34.0, foot - 21.0, 3.2, 10.0), color, color)
