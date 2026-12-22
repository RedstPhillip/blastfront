class_name MenuBackdrop
extends Control

## The title screen's scene: a world's own landscape, a ledge of its ground in front and the two fighters
## standing on it in that world's light. show_world() fades over to another world.

const FOG_SHADER: Shader = preload("res://scenes/maps/environment/fog.gdshader")
const NOISE_TEXTURE: Texture2D = preload("res://assets/fx/noise_fbm.png")
const PARALLAX: Vector2 = Vector2(18.0, 10.0)
## How far the pictures reach past the screen, so the parallax never shows their edge.
const BLEED: Vector2 = Vector2(36.0, 20.0)
## The ledge picture's place, measured from the bottom right corner, and where its ground lies in it.
const LEDGE_SIZE: Vector2 = Vector2(640.0, 288.0)
const LEDGE_SCALE: float = 1.06
const LEDGE_GROUND: float = 113.0
const HERO_SCALE: float = 0.73
const HERO_FEET: float = 116.0
const HERO_X: Array[float] = [-492.0, -166.0]
const FADE_SECONDS: float = 0.5

## light: the sun or moon on the 1280 x 720 picture; key / ambient as in WorldLight, which is not named here
## because it would pull the whole fighter into the title screen's start-up.
const LOOKS: Dictionary = {
	&"verdant": {"light": Vector2(896.0, 223.0), "key": Color(1.0, 0.8, 0.5), "ambient": Color(0.3, 0.47, 0.44), "haze": Color(0.8, 0.78, 0.6), "motes": Color(0.85, 1.0, 0.55)},
	&"mars": {"light": Vector2(837.0, 220.0), "key": Color(1.0, 0.86, 0.72), "ambient": Color(0.5, 0.27, 0.22), "haze": Color(0.9, 0.58, 0.4), "motes": Color(1.0, 0.7, 0.45)},
	&"tidewater": {"light": Vector2(897.0, 153.0), "key": Color(0.74, 0.94, 1.0), "ambient": Color(0.13, 0.31, 0.38), "haze": Color(0.45, 0.68, 0.7), "motes": Color(0.6, 0.85, 0.85)},
	&"rimefall": {"light": Vector2(1043.0, 133.0), "key": Color(0.8, 0.9, 1.0), "ambient": Color(0.24, 0.3, 0.52), "haze": Color(0.7, 0.78, 0.98), "motes": Color(0.85, 0.92, 1.0)},
}

var heroes: Array[MenuHero] = []

var _world_id: StringName = &""
var _back: TextureRect = null
var _ledge: Sprite2D = null
var _back_layer: Control = null
var _stage: Node2D = null
var _ledge_layer: Node2D = null
var _haze: ShaderMaterial = null
var _motes: Fireflies = null
var _snow: CPUParticles2D = null
var _offset: Vector2 = Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view: Vector2 = get_viewport_rect().size
	_back_layer = Control.new()
	_back_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back_layer)

	var fog: ColorRect = ColorRect.new()
	fog.position = Vector2(0.0, view.y * 0.35)
	fog.size = Vector2(view.x, view.y * 0.65)
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_haze = ShaderMaterial.new()
	_haze.shader = FOG_SHADER
	_haze.set_shader_parameter(&"noise_tex", NOISE_TEXTURE)
	_haze.set_shader_parameter(&"density", 0.3)
	_haze.set_shader_parameter(&"speed", 0.02)
	_haze.set_shader_parameter(&"top_softness", 0.6)
	_haze.set_shader_parameter(&"bottom_softness", 0.05)
	fog.material = _haze
	add_child(fog)

	_motes = Fireflies.new()
	_motes.area = Rect2(Vector2(0.0, view.y * 0.3), Vector2(view.x, view.y * 0.65))
	_motes.count = 22
	_motes.size_range = Vector2(7.0, 17.0)
	add_child(_motes)

	_stage = Node2D.new()
	add_child(_stage)
	_ledge_layer = Node2D.new()
	add_child(_ledge_layer)
	_build_heroes(view)
	_build_snow(view)
	_build_shade()


func _process(delta: float) -> void:
	var view: Vector2 = get_viewport_rect().size
	var target: Vector2 = ((get_viewport().get_mouse_position() / view) - Vector2(0.5, 0.5)).clampf(-0.5, 0.5) * -PARALLAX
	_offset = _offset.lerp(target, 1.0 - exp(-3.0 * delta))
	_back_layer.position = _offset * 0.45
	_stage.position = _offset
	_ledge_layer.position = _offset


func world() -> StringName:
	return _world_id


## The ground's height on screen, for dust and landings.
func ground_y() -> float:
	return get_viewport_rect().size.y - LEDGE_SIZE.y + LEDGE_GROUND * LEDGE_SCALE


func show_world(world_id: StringName) -> void:
	if not LOOKS.has(world_id):
		world_id = WorldCatalog.DEFAULT_WORLD
	if world_id == _world_id:
		return
	var first: bool = _world_id == &""
	_world_id = world_id
	var look: Dictionary = LOOKS[world_id]
	var view: Vector2 = get_viewport_rect().size
	var back: TextureRect = TextureRect.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.texture = WorldPlates.back(world_id)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.position = -BLEED * 0.5
	back.size = view + BLEED
	_back_layer.add_child(back)
	var ledge: Sprite2D = Sprite2D.new()
	ledge.texture = WorldPlates.ledge(world_id)
	ledge.centered = false
	ledge.position = view - LEDGE_SIZE
	ledge.scale = LEDGE_SIZE / ledge.texture.get_size() * LEDGE_SCALE
	_ledge_layer.add_child(ledge)
	var old_back: TextureRect = _back
	var old_ledge: Sprite2D = _ledge
	_back = back
	_ledge = ledge
	_motes.visible = world_id != &"rimefall"
	_motes.tint = look["motes"]
	_snow.visible = world_id == &"rimefall" and GameJuice.particles_multiplier > 0.0
	_snow.emitting = _snow.visible
	_haze.set_shader_parameter(&"fog_color", look["haze"])
	for hero in heroes:
		hero.set_light(look["key"], look["ambient"], ((look["light"] as Vector2) - hero.position).normalized())
	if first:
		return
	back.modulate.a = 0.0
	ledge.modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(back, "modulate:a", 1.0, FADE_SECONDS)
	tween.tween_property(ledge, "modulate:a", 1.0, FADE_SECONDS * 0.6)
	tween.tween_property(old_ledge, "modulate:a", 0.0, FADE_SECONDS * 0.6).set_delay(FADE_SECONDS * 0.4)
	tween.chain().tween_callback(old_back.queue_free)
	tween.tween_callback(old_ledge.queue_free)


func _build_heroes(view: Vector2) -> void:
	for index in range(2):
		var hero: MenuHero = MenuHero.new()
		hero.color_id = &"blue" if index == 0 else &"red"
		hero.facing = 1.0 if index == 0 else -1.0
		hero.phase = 1.7 * index
		hero.position = Vector2(view.x + HERO_X[index], ground_y() - (HERO_FEET + 6.0) * HERO_SCALE)
		hero.scale = Vector2.ONE * HERO_SCALE
		_stage.add_child(hero)
		heroes.append(hero)


func _build_snow(view: Vector2) -> void:
	_snow = CPUParticles2D.new()
	_snow.emitting = false
	_snow.amount = maxi(1, int(110.0 * clampf(GameJuice.particles_multiplier, 0.0, 1.0)))
	_snow.lifetime = 9.0
	_snow.preprocess = 9.0
	_snow.texture = FxLib.TEX_DOT
	_snow.position = Vector2(view.x * 0.55, -20.0)
	_snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_snow.emission_rect_extents = Vector2(view.x * 0.62, 8.0)
	_snow.direction = Vector2(-0.25, 1.0)
	_snow.spread = 12.0
	_snow.gravity = Vector2.ZERO
	_snow.initial_velocity_min = 60.0
	_snow.initial_velocity_max = 120.0
	_snow.scale_amount_min = 0.05
	_snow.scale_amount_max = 0.16
	_snow.color = Color(0.92, 0.96, 1.0, 0.8)
	_snow.visible = false
	add_child(_snow)


## The menu column stands on the dark side of the picture.
func _build_shade() -> void:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.28, 0.62])
	gradient.colors = PackedColorArray([Color(0.012, 0.012, 0.011, 0.82), Color(0.012, 0.012, 0.011, 0.56), Color(0.012, 0.012, 0.011, 0.0)])
	var shade_texture: GradientTexture2D = GradientTexture2D.new()
	shade_texture.gradient = gradient
	shade_texture.width = 256
	shade_texture.height = 4
	_add_overlay(shade_texture)
	# The footer's line stays readable on bright ground.
	var foot: Gradient = Gradient.new()
	foot.offsets = PackedFloat32Array([0.86, 1.0])
	foot.colors = PackedColorArray([Color(0.012, 0.012, 0.011, 0.0), Color(0.012, 0.012, 0.011, 0.72)])
	var foot_texture: GradientTexture2D = GradientTexture2D.new()
	foot_texture.gradient = foot
	foot_texture.width = 4
	foot_texture.height = 256
	foot_texture.fill_to = Vector2(0.0, 1.0)
	_add_overlay(foot_texture)
	var vignette: Gradient = Gradient.new()
	vignette.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	vignette.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.08), Color(0, 0, 0, 0.5)])
	var vignette_texture: GradientTexture2D = GradientTexture2D.new()
	vignette_texture.gradient = vignette
	vignette_texture.fill = GradientTexture2D.FILL_RADIAL
	vignette_texture.fill_from = Vector2(0.5, 0.45)
	vignette_texture.fill_to = Vector2(1.1, 1.1)
	_add_overlay(vignette_texture)


func _add_overlay(texture: Texture2D) -> void:
	var overlay: TextureRect = TextureRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.texture = texture
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(overlay)
