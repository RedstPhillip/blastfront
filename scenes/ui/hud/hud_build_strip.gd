class_name HudBuildStrip
extends Control

## The parts on a fighter's gun, above their card: what you are holding and what is coming at you. A new part
## is named for a moment, then only its picture stays.

const TILE: float = 30.0
const GAP: float = 4.0
const NAME_SECONDS: float = 3.2

var mirrored: bool = false

var _slot: int = 0
var _parts: Array[WeaponExtensionItem] = []
var _new_part: WeaponExtensionItem = null
var _name_time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(300.0, TILE)


func _ready() -> void:
	ExtensionInventory.loadout_changed.connect(_on_loadout_changed)
	set_process(false)


func bind(slot: int) -> void:
	_slot = slot
	_parts = _read()
	_new_part = null
	queue_redraw()


func _on_loadout_changed(slot: int) -> void:
	if slot != _slot or NetworkSession.is_training():
		return
	var next: Array[WeaponExtensionItem] = _read()
	for part in next:
		if not _parts.has(part):
			_new_part = part
			_name_time = NAME_SECONDS
			set_process(true)
	_parts = next
	queue_redraw()


func _read() -> Array[WeaponExtensionItem]:
	var parts: Array[WeaponExtensionItem] = []
	if NetworkSession.is_training() or _slot == 0:
		return parts
	for place in [&"front", &"middle", &"ammo"]:
		var part: WeaponExtensionItem = ExtensionInventory.get_equipped_item_for_player(_slot, place)
		if part != null:
			parts.append(part)
	return parts


func _process(delta: float) -> void:
	var before: float = _name_time
	_name_time = maxf(_name_time - delta, 0.0)
	# Only the arrival and the fade are drawn anew.
	if before > NAME_SECONDS - 0.4 or before < 0.4:
		queue_redraw()
	if _name_time <= 0.0:
		_new_part = null
		set_process(false)
		queue_redraw()


func _draw() -> void:
	for index in range(_parts.size()):
		var part: WeaponExtensionItem = _parts[index]
		var x: float = index * (TILE + GAP)
		var tile: Rect2 = Rect2(size.x - x - TILE if mirrored else x, 0.0, TILE, TILE)
		draw_rect(tile, Color(0.05, 0.05, 0.047, 0.72))
		var arrival: float = clampf((_name_time - NAME_SECONDS + 0.4) / 0.4, 0.0, 1.0) if part == _new_part else 0.0
		WeaponArt.draw_part_icon(self, tile.grow(-4.0 + arrival * 3.0), part.get_definition_id(), {"accent": UiStyle.player_color(_slot), "flash": arrival})
		if part.mark > 1:
			LoadoutStyle.draw_pips(self, tile.position + Vector2(3.0, 3.0), part.mark, 3, 1.4, 1.4)
		if part == _new_part and _name_time > 0.0:
			draw_rect(Rect2(tile.position.x, tile.end.y - 2.0, TILE, 2.0), Color(UiStyle.ACCENT, clampf(_name_time / 0.4, 0.0, 1.0)))
	if _new_part == null or _name_time <= 0.0:
		return
	var label: String = LoadoutStyle.base_name(_new_part.get_display_name()).to_upper()
	if _new_part.mark > 1:
		label += " MK " + LoadoutStyle.roman(_new_part.mark)
	var alpha: float = clampf(_name_time / 0.4, 0.0, 1.0)
	var width: float = UiStyle.FONT_BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var edge: float = _parts.size() * (TILE + GAP) + 6.0
	var at: Vector2 = Vector2(size.x - edge - width if mirrored else edge, 20.0)
	draw_string_outline(UiStyle.FONT_BOLD, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.0, 0.0, 0.0, 0.8 * alpha))
	draw_string(UiStyle.FONT_BOLD, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UiStyle.TEXT, alpha))
