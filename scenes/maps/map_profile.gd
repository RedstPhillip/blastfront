class_name MapProfile
extends Node

## Describes a playable world: its name, ambience loop and physical conditions. Lives in the map scene;
## applies its conditions while the map is loaded and restores the defaults when it leaves.

const GROUP: StringName = &"map_profile"

@export var world_id: StringName = &"verdant"
@export var display_name: String = "Verdant Ridge"
@export var ambience: StringName = &"ambience_wind"
## Audio event for a footstep on this world's ground (grass, stone, dust, snow).
@export var footstep: StringName = &"step"
## What the ground throws up under feet and rounds: the puff, and the solid bits.
@export var dust_color: Color = Color(0.78, 0.76, 0.64, 0.5)
@export var debris_color: Color = Color(0.3, 0.36, 0.26, 1.0)
@export_range(0.3, 1.5, 0.01) var gravity_scale: float = 1.0
@export_range(0.3, 1.5, 0.01) var projectile_gravity_scale: float = 1.0
## Thin air lets rounds carry further before they fade out.
@export_range(0.5, 2.0, 0.01) var projectile_range_scale: float = 1.0
## The energy barrier around the arena, tinted to sit in this world's light (hits flash towards
## GameSettings.MAP_BORDER_HIT_COLOR).
@export var border_color: Color = GameSettings.MAP_BORDER_COLOR
## Where the fighter on the left starts a duel round, one spot per round in turn; the rival gets the mirror
## image. Each spot stands on dry ground a jump and a shot away from its mirror, on a different level of the map.
@export var duel_starts: PackedVector2Array = PackedVector2Array()


func _enter_tree() -> void:
	add_to_group(GROUP)
	WorldConditions.gravity_scale = gravity_scale
	WorldConditions.projectile_gravity_scale = projectile_gravity_scale
	WorldConditions.projectile_range_scale = projectile_range_scale
	WorldConditions.wind = Vector2.ZERO
	WorldConditions.storm = 0.0
	WorldConditions.visibility = 1.0
	WorldConditions.water_level = INF
	WorldConditions.water_forecast = INF
	WorldConditions.footstep = footstep
	WorldConditions.dust_color = dust_color
	WorldConditions.debris_color = debris_color


func _exit_tree() -> void:
	WorldConditions.reset()


static func current(tree: SceneTree) -> MapProfile:
	return tree.get_first_node_in_group(GROUP) as MapProfile
