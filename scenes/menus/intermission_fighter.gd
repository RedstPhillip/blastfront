class_name IntermissionFighter
extends Control

## One fighter on the set summary: the character on a stand, wearing and carrying what it fought the set with.

const PUPPET_SCALE: float = 0.94
const STAND_X: float = 106.0

var player_slot: int = GameSettings.PLAYER_ONE_SLOT
var mirrored: bool = false

var _puppet: LoadoutOperatorPuppet = null
var _worn: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_puppet = LoadoutOperatorPuppet.new()
	_puppet.player_slot = player_slot
	_puppet.facing = -1.0 if mirrored else 1.0
	_puppet.follows_cursor = not mirrored
	_puppet.scale = Vector2.ONE * PUPPET_SCALE
	add_child(_puppet)
	ExtensionInventory.loadout_changed.connect(_on_loadout_changed)
	ArmorInventory.loadout_changed.connect(_refresh)
	OnlineMatch.state_changed.connect(_refresh)
	resized.connect(_layout)
	_layout()
	_refresh()


func cheer() -> void:
	_puppet.cheer()


func _on_loadout_changed(_slot: int) -> void:
	_refresh()


func _refresh() -> void:
	var worn: Array = ExtensionInventory.get_equipped_for_player(player_slot).values()
	for category in ArmorItemData.category_ids():
		worn.append(ArmorInventory.get_equipped_item_for_player(player_slot, category))
	if worn == _worn:
		return
	_worn = worn
	_puppet.set_weapon(WeaponArt.config_from_equipped(ExtensionInventory.get_equipped_for_player(player_slot)), false)
	for category in ArmorItemData.category_ids():
		_puppet.set_armor(category, ArmorInventory.get_equipped_item_for_player(player_slot, category), false)


func _layout() -> void:
	_puppet.position = _stand() - Vector2(0.0, 122.0 * PUPPET_SCALE)
	queue_redraw()


## The fighter stands on the outer side, so the score has the middle.
func _stand() -> Vector2:
	return Vector2(size.x - STAND_X if mirrored else STAND_X, size.y - 30.0)


func _draw() -> void:
	var stand: Vector2 = _stand()
	LoadoutStyle.draw_glow(self, stand + Vector2(0.0, -120.0), Vector2(180.0, 150.0), Color(1.0, 0.97, 0.9, 0.09))
	LoadoutStyle.draw_pedestal(self, stand, 1.2)
