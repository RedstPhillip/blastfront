class_name LoadoutShopCard
extends LoadoutRewardTile

## An offer on the shop shelf: the part, its slot, name and price, and the changes it would make to the build
## you have on now. A small tag says when you own its twin or when its slot is still empty. Clicking buys,
## dragging onto the gun or the operator buys and installs, like every reward tile.

const CARD_HEIGHT: float = 134.0
const ICON_BOX: Rect2 = Rect2(10.0, 9.0, 86.0, 58.0)
const DEAL_SECONDS: float = 0.26
const SOLD_TEXT: String = "SOLD"

## Stat rows as the inspector shows them ({"name", "value", "color"}); the first two fit.
var effects: Array = []
var tag: String = ""

var _deal: float = 1.0
var _deal_delay: float = 0.0


func _init() -> void:
	super._init()
	custom_minimum_size = Vector2(120.0, CARD_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style.set_corner_radius_all(2)


func _ready() -> void:
	super._ready()
	resized.connect(_sync_icon)


func set_effects(rows: Array, next_tag: String) -> void:
	effects = rows
	tag = next_tag
	queue_redraw()


## Lands on the shelf after `delay` seconds.
func deal(delay: float) -> void:
	_deal = 0.0
	_deal_delay = delay
	modulate.a = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if _deal < 1.0:
		_deal_delay -= delta
		if _deal_delay <= 0.0:
			if _deal == 0.0 and item != null:
				AudioDirector.play(&"item_move", -10.0)
			_deal = minf(_deal + delta / DEAL_SECONDS, 1.0)
		modulate.a = _deal
	super._process(delta)
	if _deal < 1.0:
		set_process(true)


func _draw() -> void:
	var drop: float = pow(1.0 - _deal, 3.0) * 26.0
	var rect: Rect2 = Rect2(0.0, drop, size.x, size.y)
	if item == null:
		_style.bg_color = Color(0.0, 0.0, 0.0, 0.3)
		_style.set_border_width_all(0)
		draw_style_box(_style, rect)
		if drop_highlight:
			LoadoutStyle.draw_dashed_rect(self, rect.grow(-3.0), LoadoutStyle.drop_color(_drop_armed(), _pulse_time), 4.0)
		if RoundRewardInventory.is_sold(source_index):
			draw_string(UiStyle.FONT_BOLD, Vector2(0.0, rect.get_center().y + 5.0), SOLD_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, LoadoutStyle.with_alpha(LoadoutStyle.TEXT, 0.2))
		return
	var hover: float = _hover * _hover * (3.0 - 2.0 * _hover)
	var info: Dictionary = LoadoutStyle.item_info(item)
	_style.bg_color = LoadoutStyle.CARD.lerp(LoadoutStyle.CARD_HOVER, hover).lightened(_press * 0.05)
	_style.set_border_width_all(0)
	if drop_highlight:
		_style.border_color = LoadoutStyle.drop_color(_drop_armed(), _pulse_time)
		_style.set_border_width_all(2)
	elif has_focus() and InputDevice.using_gamepad:
		_style.border_color = UiStyle.ACCENT
		_style.set_border_width_all(2)
	elif hover > 0.0:
		_style.border_color = Color(1, 1, 1, 0.4 * hover)
		_style.set_border_width_all(1)
	draw_style_box(_style, rect)
	var at: Vector2 = rect.position
	var icon: Rect2 = Rect2(ICON_BOX.position + at, ICON_BOX.size)
	draw_rect(icon, Color(0.0, 0.0, 0.0, 0.24))
	if item is WeaponExtensionItem:
		WeaponArt.draw_part_icon(self, icon.grow(-6.0 + hover * 2.0), (item as WeaponExtensionItem).get_definition_id(), {
			"accent": LoadoutStyle.local_accent(), "max_scale": 3.0,
			"alpha": 0.22 if _drag_source else 1.0,
		})
	else:
		var armor: ArmorItemData = item as ArmorItemData
		ArmorArt.draw_icon(self, icon.grow(-5.0 + hover * 2.0), armor.get_art_id(), armor.get_mark(), {"team": LoadoutStyle.local_accent()})

	var x: float = at.x + ICON_BOX.end.x + 10.0
	var right: float = size.x - 11.0
	draw_string(UiStyle.FONT_BOLD, Vector2(x, at.y + 20.0), LoadoutStyle.slot_label(info["slot"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, LoadoutStyle.TEXT_MUTED)
	LoadoutStyle.draw_pips(self, Vector2(x, at.y + 27.0), int(info["mark"]), 3, 2.0, 2.0)
	if tag != "":
		draw_string(UiStyle.FONT_BOLD, Vector2(x, at.y + 44.0), tag, HORIZONTAL_ALIGNMENT_LEFT, right - x, 10, LoadoutStyle.ACCENT)
	var price_text: String = str(price)
	var price_color: Color = LoadoutStyle.COIN if affordable else LoadoutStyle.NEGATIVE
	draw_string(UiStyle.FONT_DISPLAY, Vector2(x + 17.0, at.y + 66.0), price_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, price_color)
	LoadoutStyle.draw_coin(self, Vector2(x + 6.0, at.y + 60.0), 5.5, price_color)

	draw_string(UiStyle.FONT_BOLD, Vector2(at.x + 11.0, at.y + 86.0), LoadoutStyle.fit_text(str(info["name"]), UiStyle.FONT_BOLD, 15, size.x - 22.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, LoadoutStyle.TEXT)
	for index in range(mini(effects.size(), 2)):
		var row: Dictionary = effects[index]
		var y: float = at.y + 104.0 + float(index) * 16.0
		var value: String = str(row.get("value", ""))
		var value_width: float = UiStyle.FONT_BOLD.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(UiStyle.FONT_BODY, Vector2(at.x + 11.0, y), LoadoutStyle.fit_text(str(row.get("name", "")), UiStyle.FONT_BODY, 12, size.x - 30.0 - value_width), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, LoadoutStyle.TEXT_SECONDARY)
		draw_string(UiStyle.FONT_BOLD, Vector2(right - value_width, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, row.get("color", LoadoutStyle.TEXT))

	var condition: float = clampf(float(info.get("condition", 100.0)) / 100.0, 0.0, 1.0)
	draw_rect(Rect2(at.x, rect.end.y - 2.0, size.x, 2.0), Color(0.0, 0.0, 0.0, 0.35))
	draw_rect(Rect2(at.x, rect.end.y - 2.0, size.x * condition, 2.0), LoadoutStyle.wear_color(condition))
	if _drag_source:
		LoadoutStyle.draw_dashed_rect(self, rect.grow(-1.0), Color(1, 1, 1, 0.35), 4.0)


## The card draws its armor itself, so it moves with the card.
func _sync_icon() -> void:
	queue_redraw()


func _layout_armor_icon() -> void:
	pass


func _sync_armor_tint() -> void:
	pass
