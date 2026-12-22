class_name FighterWreck
extends Node2D

## What is left of a knocked-out fighter: the body flies off the way the last hit threw it, bounces, rolls
## out and lies there in its vest and boots, limbs and headband trailing, while the gun and the shield spin
## away on their own. Drawn only: it takes part in nothing, and every peer runs its own.

const BODY_RADIUS: float = 15.0
const GUN_RADIUS: float = 4.0
const GRAVITY: float = 1150.0
const BOUNCE: float = 0.46
const ROLL_FRICTION: float = 1.5
const WORLD_MASK: int = 1
const LAUNCH_SPEED: Vector2 = Vector2(420.0, 820.0)
const LAUNCH_LIFT: float = 230.0
const REST_SPEED: float = 14.0
## Longest path simulated in one go, so a fast body cannot pass through a thin platform.
const MAX_STEP: float = 8.0
const LIE_SECONDS: float = 4.5
const FADE_SECONDS: float = 0.5
const GROUP: StringName = &"fighter_wreck"

## Shoulder and hip anchors on the body, and the length of each limb's two halves.
const ANCHORS: Array[Vector2] = [Vector2(-6.0, 11.0), Vector2(6.0, 11.0), Vector2(-9.0, 0.0), Vector2(9.0, 0.0)]
const HALF_LENGTHS: Array[float] = [8.0, 8.0, 9.5, 9.5]

var velocity: Vector2 = Vector2.ZERO

var _team: Color = Color.WHITE
var _facing: float = 1.0
var _spin: float = 0.0
var _age: float = 0.0
var _resting: bool = false
var _leaves_paint: bool = true
var _thuds: int = 0
var _light: Vector2 = Vector2.UP
var _shape: CircleShape2D = null
var _query: PhysicsShapeQueryParameters2D = null
var _ground: Vector2 = Vector2.INF
var _ground_normal: Vector2 = Vector2.UP

var _pivot: Node2D = null
var _body: Sprite2D = null
var _material: ShaderMaterial = null
var _headband: FighterHeadband = null
var _behind: Node2D = null
var _front: Node2D = null
var _joints: Array[PackedVector2Array] = []
var _joints_before: Array[PackedVector2Array] = []

## What flew out of the hands: {"node", "velocity", "spin", "resting", "flat" (the angle it lies at)}.
var _loose: Array[Dictionary] = []
var _boots: Array[Node2D] = []


## `body` is the living fighter's body sprite, copied with its colours and pattern. `gun` may be null.
func setup(body: Sprite2D, gun: WeaponExtensionVisuals, team: Color, facing: float, light: Vector2) -> void:
	_team = team
	_facing = facing
	_light = light
	z_index = 2
	add_to_group(GROUP)
	add_to_group(GameJuice.TRANSIENT_FX_GROUP)
	_shape = CircleShape2D.new()
	_query = PhysicsShapeQueryParameters2D.new()
	_query.shape = _shape
	_query.collision_mask = WORLD_MASK

	_behind = _make_canvas()
	_pivot = Node2D.new()
	add_child(_pivot)
	_body = Sprite2D.new()
	_body.texture = body.texture
	_body.modulate = body.modulate
	_body.flip_h = body.flip_h
	_body.light_mask = body.light_mask
	_body.scale = Vector2.ONE * absf(body.scale.y)
	if body.material is ShaderMaterial:
		_material = body.material.duplicate() as ShaderMaterial
		_material.set_shader_parameter(&"flash", 0.0)
		_material.set_shader_parameter(&"status_amount", 0.0)
		_body.material = _material
	_pivot.add_child(_body)
	_headband = FighterHeadband.new()
	_headband.body_sprite = _body
	_headband.rest_scale = _body.scale.x
	_headband.facing = facing
	_pivot.add_child(_headband)
	_headband.set_team_color(team)
	var face: PlayerFace = PlayerFace.new()
	face.body_sprite = _body
	face.skin_color = team
	face.look_target = Vector2(facing * 0.5, 0.0)
	_pivot.add_child(face)
	face.set_expression(PlayerFace.Mood.KNOCKED_OUT, INF)
	_front = _make_canvas()
	_behind.draw.connect(_draw_limbs.bind(_behind, [0, 1, 2]))
	_front.draw.connect(_draw_limbs.bind(_front, [3]))
	if gun != null:
		var held: Transform2D = gun.global_transform
		var holder: Node2D = _add_loose(held * WeaponExtensionVisuals.ART_OFFSET, held.x.angle())
		var art: Node2D = Node2D.new()
		art.scale = Vector2(held.x.length(), held.y.length() * signf(held.determinant()))
		art.add_child(gun.loose_copy())
		holder.add_child(art)


## The armor the fighter fell in: the vest stays on the body and the boots on the feet, the shield is knocked
## out of the hand at `hand`. Comes after setup.
func wear(loadout: ArmorLoadout, hand: Vector2) -> void:
	if loadout == null:
		return
	var vest: ArmorItemData = loadout.get_equipped_item(ArmorItemData.CATEGORY_VEST)
	if vest != null:
		_pivot.add_child(ArmorArtView.create(vest, _team, ArmorVisualRoot.IN_GAME_OUTLINE))
	var boots: ArmorItemData = loadout.get_equipped_item(ArmorItemData.CATEGORY_BOOTS)
	if boots != null:
		for _foot in range(2):
			var boot: Node2D = Node2D.new()
			boot.scale = Vector2(_facing, 1.0)
			boot.add_child(ArmorArtView.create(boots, _team, ArmorVisualRoot.IN_GAME_OUTLINE))
			add_child(boot)
			_boots.append(boot)
	var shield: ArmorItemData = loadout.get_equipped_item(ArmorItemData.CATEGORY_SHIELD)
	if shield != null:
		_add_loose(hand, 0.0, PI * 0.5).add_child(ArmorArtView.create(shield, _team, ArmorVisualRoot.IN_GAME_OUTLINE))


func _add_loose(at: Vector2, angle: float, flat: float = 0.0) -> Node2D:
	var node: Node2D = Node2D.new()
	node.top_level = true
	node.z_index = 1
	add_child(node)
	node.position = at
	node.rotation = angle
	_loose.append({"node": node, "velocity": Vector2.ZERO, "spin": 0.0, "resting": false, "flat": flat})
	return node


## `direction` is where the hit pushed, `force` 0..1 how hard it was, `carried` the fighter's own motion.
func launch(direction: Vector2, force: float, carried: Vector2, leaves_paint: bool) -> void:
	_leaves_paint = leaves_paint
	var push: Vector2 = direction.normalized() if direction.length_squared() > 0.0001 else Vector2(-_facing, -0.3).normalized()
	# Shot from above, the body skips off along the ground instead of being pressed into it.
	push = Vector2(push.x if absf(push.x) > 0.35 else 0.35 * (signf(push.x) if push.x != 0.0 else -_facing), minf(push.y, 0.0)).normalized()
	var strength: float = lerpf(LAUNCH_SPEED.x, LAUNCH_SPEED.y, clampf(force, 0.0, 1.0))
	velocity = push * strength + carried * 0.35 + Vector2(0.0, -LAUNCH_LIFT)
	velocity = velocity.limit_length(LAUNCH_SPEED.y * 1.15)
	_spin = signf(push.x if push.x != 0.0 else -_facing) * lerpf(7.0, 15.0, force)
	_headband.push(-velocity)
	for index in range(_loose.size()):
		# The first goes up and over, a second one flatter and the other way round.
		var side: float = 1.0 if index == 0 else -0.6
		_loose[index]["velocity"] = push.rotated(-0.5 * side * signf(push.x)) * strength * 0.55 + Vector2(-_facing * 60.0 * side, -260.0 + 90.0 * index)
		_loose[index]["spin"] = -_spin * 1.5 * side


func _ready() -> void:
	for index in range(ANCHORS.size()):
		var anchor: Vector2 = global_position + ANCHORS[index]
		var out: Vector2 = Vector2(signf(ANCHORS[index].x) * 0.4, 1.0).normalized() * HALF_LENGTHS[index]
		var chain: PackedVector2Array = PackedVector2Array([anchor, anchor + out, anchor + out * 2.0])
		_joints.append(chain)
		_joints_before.append(chain.duplicate())


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > LIE_SECONDS:
		modulate.a = 1.0 - (_age - LIE_SECONDS) / FADE_SECONDS
		for piece in _loose:
			(piece["node"] as Node2D).modulate.a = modulate.a
		if modulate.a <= 0.0:
			queue_free()
			return
	if not _resting:
		_move_body(delta)
	for piece in _loose:
		if not piece["resting"]:
			_move_loose(piece, delta)
	_move_limbs(delta)
	for index in range(_boots.size()):
		var leg: PackedVector2Array = _joints[index]
		_boots[index].global_position = leg[2]
		_boots[index].rotation = (leg[2] - leg[1]).angle() - PI * 0.5
	if _material != null:
		var local: Vector2 = _light.rotated(-_pivot.rotation)
		if _body.flip_h:
			local.x = -local.x
		_material.set_shader_parameter(&"light_dir", local)
	_behind.queue_redraw()
	_front.queue_redraw()


func _move_body(delta: float) -> void:
	var in_water: bool = global_position.y > WorldConditions.water_level
	velocity.y += GRAVITY * WorldConditions.gravity_scale * delta * (-0.25 if in_water else 1.0)
	if in_water:
		velocity *= exp(-3.0 * delta)
		_spin *= exp(-2.0 * delta)
	var touching: bool = false
	var path: Vector2 = velocity * delta
	var steps: int = maxi(1, ceili(path.length() / MAX_STEP))
	for _step in range(steps):
		global_position += velocity * delta / float(steps)
		var contact: Dictionary = _contact(global_position, BODY_RADIUS)
		if contact.is_empty():
			continue
		touching = true
		var normal: Vector2 = contact["normal"]
		_ground = contact["point"]
		_ground_normal = normal
		global_position = _ground + normal * BODY_RADIUS
		var into: float = -velocity.dot(normal)
		if into <= 0.0:
			continue
		var along: Vector2 = velocity + normal * into
		velocity = along * 0.86 + normal * (into * BOUNCE if into > 90.0 else 0.0)
		if into > 90.0:
			_thud(into)
		# A bounce hands the slide over to the roll.
		_spin = lerpf(_spin, along.dot(normal.orthogonal()) / BODY_RADIUS * -1.0, 0.6)
	if touching:
		var tangent: Vector2 = -_ground_normal.orthogonal()
		var roll: float = velocity.dot(tangent)
		roll *= exp(-ROLL_FRICTION * delta)
		velocity = tangent * roll + _ground_normal * velocity.dot(_ground_normal)
		_spin = lerpf(_spin, roll / BODY_RADIUS, 1.0 - exp(-18.0 * delta))
		if velocity.length() < REST_SPEED and _ground_normal.y < -0.9:
			_resting = true
			velocity = Vector2.ZERO
	else:
		_ground = Vector2.INF
	_pivot.rotation += _spin * delta


func _thud(speed: float) -> void:
	_thuds += 1
	if _thuds > 4:
		return
	var weight: float = clampf(speed / 480.0, 0.4, 1.5)
	GameJuice.spawn_burst(&"land", _ground, _ground_normal, Color.WHITE, weight)
	AudioDirector.play_at(&"body_fall", _ground, 4.0 - 4.0 * _thuds, 0.94 + 0.06 * _thuds)
	GameJuice.add_trauma(0.12 * weight)
	if _leaves_paint and _thuds <= 2:
		ImpactDecals.splatter_around(_ground, _team, 2, 40.0)


func _move_loose(piece: Dictionary, delta: float) -> void:
	var node: Node2D = piece["node"]
	var speed: Vector2 = piece["velocity"]
	speed.y += GRAVITY * WorldConditions.gravity_scale * delta
	node.global_position += speed * delta
	node.rotation += float(piece["spin"]) * delta
	var contact: Dictionary = _contact(node.global_position, GUN_RADIUS)
	if contact.is_empty():
		piece["velocity"] = speed
		return
	var normal: Vector2 = contact["normal"]
	node.global_position = contact["point"] + normal * GUN_RADIUS
	var into: float = -speed.dot(normal)
	if into > 120.0:
		AudioDirector.play_at(&"casing", node.global_position, 4.0, 0.6)
	if into > 0.0:
		speed = speed.bounce(normal) * 0.38
	piece["velocity"] = speed
	piece["spin"] = float(piece["spin"]) * -0.45
	if speed.length() < 60.0 and normal.y < -0.6:
		piece["resting"] = true
		# It settles flat on whatever it landed on.
		var flat: float = normal.angle() + PI * 0.5 + float(piece["flat"])
		var nearest: float = flat + roundf((node.rotation - flat) / PI) * PI
		create_tween().tween_property(node, "rotation", nearest, 0.12)


## The closest solid ground within `radius`, as point and normal; empty in free air.
func _contact(at: Vector2, radius: float) -> Dictionary:
	_shape.radius = radius
	_query.transform = Transform2D(0.0, at)
	return get_world_2d().direct_space_state.get_rest_info(_query)


func _move_limbs(delta: float) -> void:
	var keep: float = exp(-3.0 * delta)
	for limb in range(_joints.size()):
		var points: PackedVector2Array = _joints[limb]
		var before: PackedVector2Array = _joints_before[limb]
		var length: float = HALF_LENGTHS[limb]
		for index in range(1, 3):
			var moved: Vector2 = (points[index] - before[index]) * keep
			before[index] = points[index]
			points[index] += moved + Vector2(0.0, GRAVITY * 0.8) * delta * delta
		var anchor: Vector2 = global_position + ANCHORS[limb].rotated(_pivot.rotation)
		for _pass in range(4):
			points[0] = anchor
			for index in range(1, 3):
				var link: Vector2 = points[index] - points[index - 1]
				var stretch: float = maxf(link.length(), 0.001)
				if stretch > length:
					points[index] -= link * ((stretch - length) / stretch)
				# On the ground the limbs lie on it instead of hanging through.
				if _ground != Vector2.INF:
					var depth: float = 4.0 - (points[index] - _ground).dot(_ground_normal)
					if depth > 0.0 and depth < 40.0:
						points[index] += _ground_normal * depth
		_joints[limb] = points
		_joints_before[limb] = before


func _make_canvas() -> Node2D:
	var canvas: Node2D = Node2D.new()
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	canvas.material = unshaded
	add_child(canvas)
	return canvas


func _draw_limbs(canvas: Node2D, limbs: Array) -> void:
	if _joints.is_empty():
		return
	var line: Color = FighterArt.outline_color(_team)
	var fill: Color = FighterArt.limb_color(_team)
	for limb in limbs:
		var chain: PackedVector2Array = canvas.get_global_transform().affine_inverse() * _joints[limb]
		var points: PackedVector2Array = FighterArt.curve(chain[0], chain[1], chain[2])
		var widths: Vector2 = FighterArt.LEG_WIDTH if limb < 2 else FighterArt.ARM_WIDTH
		FighterArt.draw_limb(canvas, points, widths, line, FighterArt.OUTLINE)
		FighterArt.draw_limb(canvas, points, widths, fill if limb == 3 else fill.darkened(0.18))
		var end: Vector2 = points[points.size() - 1]
		if limb < 2:
			if not _boots.is_empty():
				continue
			var along: float = (end - points[points.size() - 3]).angle() - PI * 0.5
			FighterArt.draw_boot(canvas, end, _facing, along * _facing, _team)
		else:
			FighterArt.draw_glove(canvas, end, points[points.size() - 3], _team)
