class_name IntermissionFighter
extends Control

## One fighter on the set summary: the character on a stand with everything it wears and carries, and under it
## the six slots by name, weapon on the left and armor on the right. The rival's build is as open as your own.

signal item_hovered(item: Variant)

const WEAPON_SLOTS: Array[StringName] = [&"front", &"middle", &"ammo"]
const ARMOR_SLOTS: Array[StringName] = [&"shield", &"vest", &"boots"]
const STAGE_HEIGHT: float = 246.0
const PUPPET_SCALE: float = 0.84
const CHIP_HEIGHT: float = 38.0
const CHIP_GAP: float = 5.0
const EMPTY_TEXT: String = "Empty"

var player_slot: int = GameSettings.PLAYER_ONE_SLOT
var mirrored: bool = false

var _puppet: LoadoutOperatorPuppet = null
var _items: Array = [null, null, null, null, null, null]
var _chips: Array[Control] = []
var _hover: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_puppet = LoadoutOperatorPuppet.new()
	_puppet.player_slot = player_slot
	_puppet.facing = -1.0 if mirrored else 1.0
	_puppet.follows_cursor = not mirrored
	_puppet.scale = Vector2.ONE * PUPPET_SCALE
	add_child(_puppet)
	for index in range(_items.size()):
		var chip: Control = Control.new()
		chip.mouse_entered.connect(_set_hover.bind(index))
		chip.mouse_exited.connect(_leave_chip.bind(index))
		chip.draw.connect(_draw_chip.bind(index))
		add_child(chip)
		_chips.append(chip)
	ExtensionInventory.loadout_changed.connect(_on_loadout_changed)
	ArmorInventory.loadout_changed.connect(_refresh)
	OnlineMatch.state_changed.connect(_refresh)
	resized.connect(_layout)
	_layout()
	_refresh()
	_redraw_chips()


func cheer() -> void:
	_puppet.cheer()


func _on_loadout_changed(_slot: int) -> void:
	_refresh()


func _refresh() -> void:
	var next: Array = []
	for slot in WEAPON_SLOTS:
		next.append(ExtensionInventory.get_equipped_item_for_player(player_slot, slot))
	for slot in ARMOR_SLOTS:
		next.append(ArmorInventory.get_equipped_item_for_player(player_slot, slot))
	if next == _items:
		return
	_items = next
	_puppet.set_weapon(WeaponArt.config_from_equipped(ExtensionInventory.get_equipped_for_player(player_slot)), false)
	for index in range(ARMOR_SLOTS.size()):
		_puppet.set_armor(ARMOR_SLOTS[index], _items[3 + index] as ArmorItemData, false)
	_redraw_chips()


func _layout() -> void:
	if _puppet != null:
		_puppet.position = _stand() - Vector2(0.0, 122.0 * PUPPET_SCALE)
	for index in range(_chips.size()):
		var rect: Rect2 = _chip_rect(index)
		_chips[index].position = rect.position
		_chips[index].size = rect.size
	queue_redraw()


## The fighter stands on the outer side, so the score has the middle.
func _stand() -> Vector2:
	return Vector2(size.x - 112.0 if mirrored else 112.0, STAGE_HEIGHT - 26.0)


func _chip_rect(index: int) -> Rect2:
	var width: float = (size.x - 6.0) * 0.5
	var column: int = index / 3
	return Rect2(float(column) * (width + 6.0), STAGE_HEIGHT + float(index % 3) * (CHIP_HEIGHT + CHIP_GAP), width, CHIP_HEIGHT)


func _set_hover(index: int) -> void:
	if _items[index] == null:
		return
	_hover = index
	AudioDirector.play(&"loadout_hover")
	item_hovered.emit(_items[index])
	_redraw_chips()


func _leave_chip(index: int) -> void:
	if index != _hover:
		return
	_hover = -1
	item_hovered.emit(null)
	_redraw_chips()


func _redraw_chips() -> void:
	for chip in _chips:
		chip.queue_redraw()


func _draw() -> void:
	var stand: Vector2 = _stand()
	LoadoutStyle.draw_glow(self, stand + Vector2(0.0, -96.0), Vector2(150.0, 128.0), Color(1.0, 0.97, 0.9, 0.09))
	LoadoutStyle.draw_pedestal(self, stand, 1.15)


func _draw_chip(index: int) -> void:
	var chip: Control = _chips[index]
	var rect: Rect2 = Rect2(Vector2.ZERO, chip.size)
	var item: Variant = _items[index]
	var slot: StringName = WEAPON_SLOTS[index] if index < 3 else ARMOR_SLOTS[index - 3]
	var hovered: bool = index == _hover
	chip.draw_rect(rect, LoadoutStyle.with_alpha(LoadoutStyle.CARD_HOVER if hovered else LoadoutStyle.CARD, 0.9 if item != null else 0.45))
	var box: Rect2 = Rect2(rect.position, Vector2(CHIP_HEIGHT + 8.0, CHIP_HEIGHT))
	chip.draw_rect(box, Color(0.0, 0.0, 0.0, 0.28))
	var text_x: float = box.end.x + 9.0
	var text_width: float = rect.end.x - text_x - 6.0
	chip.draw_string(UiStyle.FONT_BOLD, Vector2(text_x, rect.position.y + 14.0), LoadoutStyle.slot_label(slot), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LoadoutStyle.TEXT_MUTED)
	if item == null:
		chip.draw_string(UiStyle.FONT_BOLD, Vector2(text_x, rect.position.y + 30.0), EMPTY_TEXT, HORIZONTAL_ALIGNMENT_LEFT, text_width, 13, LoadoutStyle.TEXT_MUTED)
		return
	var info: Dictionary = LoadoutStyle.item_info(item)
	if item is WeaponExtensionItem:
		WeaponArt.draw_part_icon(chip, box.grow(-5.0), (item as WeaponExtensionItem).get_definition_id(), {"accent": UiStyle.player_color(player_slot)})
	else:
		var armor: ArmorItemData = item as ArmorItemData
		ArmorArt.draw_icon(chip, box.grow(-4.0), armor.get_art_id(), armor.get_mark(), {"team": UiStyle.player_color(player_slot)})
	LoadoutStyle.draw_pips(chip, Vector2(rect.end.x - 22.0, rect.position.y + 8.0), int(info["mark"]), 3, 1.8, 1.8)
	chip.draw_string(UiStyle.FONT_BOLD, Vector2(text_x, rect.position.y + 30.0), LoadoutStyle.fit_text(str(info["name"]), UiStyle.FONT_BOLD, 13, text_width), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, LoadoutStyle.TEXT)
