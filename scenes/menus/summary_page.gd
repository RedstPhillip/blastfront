extends Control
class_name SummaryPage

## The set summary between sets, in the frame the loadout and research pages share (see LoadoutStyle): both
## fighters face each other with everything they wear and carry, the score and the set's numbers stand between
## them, and what the set paid runs along the bottom, counted up with coin ticks when the page opens. The dock
## on the right has the countdown, who is ready, the orders and the Ready Up button where the research page has
## Hold to Research. Once the balance buys something, a button points to the shop.

signal spend_requested

const URGENT_SECONDS: int = 5
const LEFT: float = 48.0
const SCORE_TOP: float = 22.0
const FIGHTERS_TOP: float = 36.0
const FIGHTER_SIZE: Vector2 = Vector2(386.0, 376.0)
const MIDDLE_WIDTH: float = 268.0
const COMPARE_TOP: float = 158.0
const COMPARE_ROW: float = 25.0
const LEDGER_TOP: float = 444.0
const LEDGER_HEIGHT: float = 62.0
const BALANCE_TOP: float = 536.0
const DOCK_WIDTH: float = LoadoutStyle.DOCK_WIDTH
const DOCK_PAD: float = LoadoutStyle.DOCK_PAD

var _top_inset: float = 0.0
var _local_slot: int = GameSettings.PLAYER_ONE_SLOT
var _remote_slot: int = GameSettings.PLAYER_TWO_SLOT
var _content: Control = null
var _dock: Control = null
var _ready_button: Button = null
var _spend_button: Button = null
var _tracker: HudQuestTracker = null
var _prompt_bar: UiPromptBar = null
var _fighters: Array[IntermissionFighter] = []
## The part under the cursor on either side, described between the fighters in place of the numbers.
var _hovered_item: Variant = null
var _detail: Label = null
## The numbers of the set, yours left and the rival's right: {"label", "mine", "theirs"}.
var _compare: Array[Dictionary] = []
## Ledger lines: {"label", "detail", "coins", "shown", "pop"}; "shown" counts up during the reveal.
var _rows: Array[Dictionary] = []
var _earned: int = 0
var _shown_earned: float = 0.0
var _earned_pop: float = 0.0
var _shown_balance: float = 0.0
var _revealing: bool = false
var _last_countdown: int = -1
var _countdown_pop: float = 0.0
## The point just won lands a moment after the page opens.
var _point_pop: float = 0.0
var _point_shown: bool = true


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_local_slot = NetworkSession.local_player_slot
	_remote_slot = NetworkSession.get_remote_slot()
	_build()
	resized.connect(_layout)
	OnlineMatch.state_changed.connect(_refresh)
	OnlineMatch.countdown_changed.connect(_on_countdown_changed)
	InputDevice.device_changed.connect(_on_device_changed)
	_layout()
	_load_ledger()
	_refresh()
	_play_reveal()


func _exit_tree() -> void:
	if OnlineMatch.state_changed.is_connected(_refresh):
		OnlineMatch.state_changed.disconnect(_refresh)
	if OnlineMatch.countdown_changed.is_connected(_on_countdown_changed):
		OnlineMatch.countdown_changed.disconnect(_on_countdown_changed)


## Leaves room above the page for the intermission tab bar.
func set_top_inset(pixels: float) -> void:
	_top_inset = pixels
	_layout()


func focus_default() -> void:
	if _ready_button != null and not _ready_button.disabled:
		_ready_button.grab_focus()


func _build() -> void:
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.draw.connect(_draw_content)
	add_child(_content)
	for slot in [_local_slot, _remote_slot]:
		var fighter: IntermissionFighter = IntermissionFighter.new()
		fighter.player_slot = slot
		fighter.mirrored = slot == _remote_slot
		fighter.size = FIGHTER_SIZE
		fighter.item_hovered.connect(_on_item_hovered)
		_content.add_child(fighter)
		_fighters.append(fighter)
	_detail = LoadoutStyle.label("", UiStyle.FONT_BODY, 14, LoadoutStyle.TEXT_SECONDARY)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail.max_lines_visible = 5
	_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_detail.visible = false
	_content.add_child(_detail)

	_spend_button = Button.new()
	_spend_button.text = _spend_label()
	_spend_button.custom_minimum_size = Vector2(0.0, 40.0)
	UiStyle.style_button(_spend_button, false, 15)
	_spend_button.pressed.connect(func() -> void: spend_requested.emit())
	_spend_button.visible = false
	_content.add_child(_spend_button)

	_dock = Control.new()
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.draw.connect(_draw_dock)
	add_child(_dock)
	# Same orders widget as in the match HUD, so orders read identically everywhere.
	_tracker = HudQuestTracker.new()
	_tracker.always_open = true
	_dock.add_child(_tracker)
	_ready_button = Button.new()
	_ready_button.text = "READY UP"
	UiStyle.style_button(_ready_button, true, 18)
	# Focus is how a pad reaches the button, not a state: it keeps the same amber as Hold to Research.
	_ready_button.add_theme_stylebox_override("focus", _ready_button.get_theme_stylebox("normal"))
	_ready_button.pressed.connect(_on_ready_pressed)
	_dock.add_child(_ready_button)

	_prompt_bar = UiPromptBar.new()
	add_child(_prompt_bar)
	_prompt_bar.set_prompts(_prompts())


func _layout() -> void:
	if _content == null:
		return
	var top: float = _top_inset
	_content.position = Vector2(0.0, top)
	_content.size = Vector2(size.x - DOCK_WIDTH, size.y - top)
	_dock.position = Vector2(size.x - DOCK_WIDTH, top)
	_dock.size = Vector2(DOCK_WIDTH, size.y - top)
	# The tracker insets its own rows by 10 px (HUD layout); pull it back onto the dock's text edge.
	_tracker.position = Vector2(DOCK_PAD - 10.0, 222.0)
	_ready_button.position = Vector2(DOCK_PAD, _dock.size.y - 96.0)
	_ready_button.size = Vector2(DOCK_WIDTH - DOCK_PAD * 2.0, 48.0)
	_fighters[0].position = Vector2(LEFT, FIGHTERS_TOP)
	_fighters[1].position = Vector2(_content.size.x - LEFT - FIGHTER_SIZE.x, FIGHTERS_TOP)
	_detail.position = Vector2(_content.size.x * 0.5 - MIDDLE_WIDTH * 0.5 + 12.0, COMPARE_TOP + 40.0)
	_detail.size = Vector2(MIDDLE_WIDTH - 24.0, 84.0)
	_spend_button.size = Vector2(196.0, 40.0)
	_spend_button.position = Vector2(_content.size.x - LEFT - _spend_button.size.x, BALANCE_TOP + 6.0)
	_prompt_bar.position = Vector2(LEFT, size.y - 42.0)
	_prompt_bar.size = Vector2(size.x - DOCK_WIDTH - 72.0, 22.0)
	_content.queue_redraw()
	_dock.queue_redraw()


func _on_device_changed(_using_gamepad: bool) -> void:
	_prompt_bar.set_prompts(_prompts())
	_spend_button.text = _spend_label()


## The shop is the loadout page, one page to the left: Q on the keyboard, LB on a pad.
func _spend_label() -> String:
	return "OPEN SHOP  ·  %s" % ("LB" if InputDevice.using_gamepad else "Q")


func _prompts() -> Array:
	if InputDevice.using_gamepad:
		return [["A", "Ready"], ["LB RB", "Pages"]]
	return [["ENTER", "Ready"], ["Q E", "Pages"]]


# --- State -----------------------------------------------------------------------------------------------

func _load_ledger() -> void:
	var earnings: Dictionary = OnlineMatch.get_last_set_earnings(_local_slot)
	var theirs: Dictionary = OnlineMatch.get_last_set_earnings(_remote_slot)
	var first_hit: bool = earnings.get("first_hit", false) == true
	_rows = [
		_row("Damage dealt", str(int(earnings.get("damage", 0))), int(earnings.get("damage_coins", 0))),
		_row("Time alive", "%ds" % int(earnings.get("survival_seconds", 0)), int(earnings.get("survival_coins", 0))),
		_row("Blocked", str(int(earnings.get("blocked_damage", 0))), int(earnings.get("block_coins", 0))),
		_row("First hit", "Yes" if first_hit else "—", int(earnings.get("first_hit_coins", 0))),
	]
	var interest: int = int(earnings.get("interest_bonus", 0))
	if interest > 0:
		_rows.append(_row("Interest", "Research", interest))
	_earned = int(earnings.get("earned", 0))
	_compare = []
	for entry in [["Damage dealt", "damage"], ["Hits landed", "hits"], ["Best hit", "best_hit"], ["Blocked", "blocked_damage"]]:
		_compare.append({"label": entry[0], "mine": int(earnings.get(entry[1], 0)), "theirs": int(theirs.get(entry[1], 0))})


func _row(label: String, detail: String, coins: int) -> Dictionary:
	return {"label": label, "detail": detail, "coins": coins, "shown": float(coins), "pop": 0.0}


func _on_item_hovered(item: Variant) -> void:
	_hovered_item = item
	_detail.visible = item != null
	if item is WeaponExtensionItem:
		_detail.text = (item as WeaponExtensionItem).definition.description
	elif item is ArmorItemData:
		_detail.text = (item as ArmorItemData).description
	_content.queue_redraw()


func _refresh() -> void:
	var local_ready: bool = OnlineMatch.intermission_ready.get(_local_slot, false) == true
	var remote_ready: bool = OnlineMatch.intermission_ready.get(_remote_slot, false) == true
	_ready_button.disabled = local_ready
	if local_ready and remote_ready:
		_ready_button.text = "STARTING"
	elif local_ready:
		_ready_button.text = "WAITING FOR %s" % _name(_remote_slot)
	else:
		_ready_button.text = "READY UP"
	if not NetworkSession.is_bot_shop_duel():
		_update_countdown_urgency(int(ceil(OnlineMatch.intermission_remaining)))
	if not _revealing:
		_shown_balance = float(OnlineMatch.get_local_coin_balance())
		_update_spend_button(false)
	_content.queue_redraw()
	_dock.queue_redraw()


func _on_countdown_changed(_seconds_left: int) -> void:
	_refresh()


func _on_ready_pressed() -> void:
	OnlineMatch.set_local_intermission_ready(true)
	AudioDirector.play(&"ui_confirm")
	_refresh()


func _name(slot: int) -> String:
	if NetworkSession.is_bot_shop_duel():
		return UiStyle.player_name(slot)
	var color_name: String = OnlineMatch.get_player_color_name(slot)
	return color_name.to_upper() if color_name != "" else ("YOU" if slot == _local_slot else "OPPONENT")


## The last seconds tick audibly and pulse red so nobody is surprised by the next set starting.
func _update_countdown_urgency(seconds: int) -> void:
	if seconds == _last_countdown:
		return
	_last_countdown = seconds
	if seconds > URGENT_SECONDS or seconds <= 0:
		return
	AudioDirector.play(&"count_tick", -8.0)
	_countdown_pop = 1.0
	set_process(true)


func _update_spend_button(animate: bool) -> void:
	var affordable: bool = OnlineMatch.get_local_coin_balance() >= GameSettings.SHOP_MIN_PRICE
	var was_visible: bool = _spend_button.visible
	_spend_button.visible = affordable
	if affordable and animate and not was_visible:
		_spend_button.modulate.a = 0.0
		_spend_button.create_tween().tween_property(_spend_button, "modulate:a", 1.0, 0.3)


# --- Reveal ----------------------------------------------------------------------------------------------

## Counts each ledger line up in turn with coin ticks, then the total and the balance.
func _play_reveal() -> void:
	var balance: int = OnlineMatch.get_local_coin_balance()
	_shown_balance = float(maxi(balance - _earned, 0))
	_shown_earned = 0.0
	for row in _rows:
		row["shown"] = 0.0
	_revealing = true
	_spend_button.visible = false
	var winner: int = OnlineMatch.last_winner_slot
	_point_shown = int(OnlineMatch.match_points.get(winner, 0)) <= 0
	var tween: Tween = create_tween()
	tween.tween_interval(0.35)
	if not _point_shown:
		tween.tween_callback(func() -> void:
			_point_shown = true
			_point_pop = 1.0
			_fighters[0 if winner == _local_slot else 1].cheer()
			AudioDirector.play(&"ui_confirm", -4.0)
			set_process(true))
		tween.tween_interval(0.35)
	for index in range(_rows.size()):
		var coins: int = int(_rows[index]["coins"])
		tween.tween_method(func(value: float) -> void:
			_rows[index]["shown"] = value
			_content.queue_redraw(), 0.0, float(coins), 0.28 if coins > 0 else 0.08)
		tween.tween_callback(func() -> void:
			if coins > 0:
				_rows[index]["pop"] = 1.0
				AudioDirector.play(&"coins", -10.0)
				set_process(true))
	tween.tween_interval(0.15)
	tween.tween_method(func(value: float) -> void:
		_shown_earned = value
		_content.queue_redraw(), 0.0, float(_earned), 0.45)
	tween.tween_callback(func() -> void:
		if _earned > 0:
			_earned_pop = 1.0
			AudioDirector.play(&"reward", -6.0)
			set_process(true))
	tween.tween_method(func(value: float) -> void:
		_shown_balance = value
		_content.queue_redraw(), _shown_balance, float(balance), 0.45)
	tween.tween_callback(func() -> void:
		_revealing = false
		_update_spend_button(true)
		_refresh())


func _process(delta: float) -> void:
	var busy: bool = false
	for row in _rows:
		row["pop"] = move_toward(float(row["pop"]), 0.0, delta * 4.0)
		busy = busy or float(row["pop"]) > 0.0
	_earned_pop = move_toward(_earned_pop, 0.0, delta * 4.0)
	_countdown_pop = move_toward(_countdown_pop, 0.0, delta * 2.5)
	_point_pop = move_toward(_point_pop, 0.0, delta * 2.6)
	_content.queue_redraw()
	_dock.queue_redraw()
	if not busy and _earned_pop <= 0.0 and _countdown_pop <= 0.0 and _point_pop <= 0.0:
		set_process(false)


# --- Drawing ---------------------------------------------------------------------------------------------

func _draw_content() -> void:
	var width: float = _content.size.x - LEFT * 2.0
	_draw_score()
	if _hovered_item != null:
		_draw_item_title()
	else:
		_draw_compare()
	_draw_ledger(width)

	var balance_text: String = str(int(roundf(_shown_balance)))
	_content.draw_string(UiStyle.FONT_BOLD, Vector2(LEFT, BALANCE_TOP + 8.0), "BALANCE", HORIZONTAL_ALIGNMENT_LEFT, -1, LoadoutStyle.EYEBROW_SIZE, LoadoutStyle.TEXT_SECONDARY)
	LoadoutStyle.draw_coin(_content, Vector2(LEFT + 12.0, BALANCE_TOP + 32.0), 11.0)
	_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(LEFT + 32.0, BALANCE_TOP + 45.0), balance_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, LoadoutStyle.COIN)
	_content.draw_string(UiStyle.FONT_BOLD, Vector2(LEFT + 170.0, BALANCE_TOP + 8.0), "EARNED THIS SET", HORIZONTAL_ALIGNMENT_LEFT, -1, LoadoutStyle.EYEBROW_SIZE, LoadoutStyle.TEXT_SECONDARY)
	var earned_size: int = int(roundf(28.0 * (1.0 + 0.22 * sin(_earned_pop * PI))))
	_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(LEFT + 168.0, BALANCE_TOP + 43.0), "+%d" % int(roundf(_shown_earned)), HORIZONTAL_ALIGNMENT_LEFT, -1, earned_size,
		LoadoutStyle.TEXT if _earned > 0 and _shown_earned > 0.5 else LoadoutStyle.TEXT_MUTED)


## What each line of the ledger paid, side by side: the deed, how much of it, and the coins.
func _draw_ledger(width: float) -> void:
	LoadoutStyle.draw_eyebrow(_content, LEFT, LEDGER_TOP, width, "SET EARNINGS")
	var gap: float = 6.0
	var cell_width: float = (width - gap * float(_rows.size() - 1)) / float(_rows.size())
	for index in range(_rows.size()):
		var row: Dictionary = _rows[index]
		var coins: int = int(row["coins"])
		var paid: bool = coins > 0 and float(row["shown"]) > 0.5
		var pop: float = sin(float(row["pop"]) * PI)
		var cell: Rect2 = Rect2(LEFT + float(index) * (cell_width + gap), LEDGER_TOP + 16.0, cell_width, LEDGER_HEIGHT)
		_content.draw_rect(cell, LoadoutStyle.with_alpha(LoadoutStyle.CARD.lerp(LoadoutStyle.CARD_HOVER, pop), 0.9 if paid else 0.5))
		_content.draw_string(UiStyle.FONT_UI, cell.position + Vector2(12.0, 21.0), str(row["label"]), HORIZONTAL_ALIGNMENT_LEFT, cell_width - 20.0, 13, LoadoutStyle.TEXT_SECONDARY if paid else LoadoutStyle.TEXT_MUTED)
		_content.draw_string(UiStyle.FONT_BOLD, cell.position + Vector2(12.0, 47.0), str(row["detail"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, LoadoutStyle.TEXT if paid else LoadoutStyle.TEXT_MUTED)
		_draw_coins(Vector2(cell.end.x - 12.0, cell.position.y + 40.0), "+%d" % int(roundf(float(row["shown"]))), 19, 1.0 + 0.18 * pop, paid)


## Sets won, between the two fighters, with one pip per set up to the match target under each number.
func _draw_score() -> void:
	var target: int = GameSettings.ONLINE_MATCH_SET_WINS_TO_WIN
	var center: float = _content.size.x * 0.5
	_content.draw_string(UiStyle.FONT_BOLD, Vector2(center - 80.0, SCORE_TOP + 8.0), "FIRST TO %d" % target, HORIZONTAL_ALIGNMENT_CENTER, 160.0, LoadoutStyle.EYEBROW_SIZE, LoadoutStyle.TEXT_MUTED)
	for side in [[_local_slot, -1.0], [_remote_slot, 1.0]]:
		var slot: int = side[0]
		var x: float = center + float(side[1]) * 62.0
		var points: int = int(OnlineMatch.match_points.get(slot, 0))
		var just_won: bool = slot == OnlineMatch.last_winner_slot
		if just_won and not _point_shown:
			points -= 1
		var color: Color = UiStyle.player_color(slot)
		var pop: float = _point_pop if just_won else 0.0
		var number_size: int = int(roundf(64.0 * (1.0 + 0.3 * sin(pop * PI))))
		_content.draw_string(UiStyle.FONT_BOLD, Vector2(x - 60.0, SCORE_TOP + 34.0), LoadoutStyle.fit_text(_name(slot), UiStyle.FONT_BOLD, 14, 116.0), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, color)
		_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(x - 60.0, SCORE_TOP + 92.0 + float(number_size - 64) * 0.36), str(points), HORIZONTAL_ALIGNMENT_CENTER, 120.0, number_size, LoadoutStyle.TEXT.lerp(color, pop))
		for pip in range(target):
			var rect: Rect2 = Rect2(Vector2(x - float(target) * 9.0 + 2.5 + float(pip) * 18.0, SCORE_TOP + 104.0), Vector2(13.0, 4.0))
			_content.draw_rect(rect, color if pip < points else Color(1, 1, 1, 0.14))
	_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(center - 26.0, SCORE_TOP + 84.0), "–", HORIZONTAL_ALIGNMENT_CENTER, 52.0, 34, LoadoutStyle.TEXT_MUTED)


## Your number, what it counts, the rival's number. The higher one is bright; it is a fact, not advice.
func _draw_compare() -> void:
	var left: float = _content.size.x * 0.5 - 88.0
	var right: float = _content.size.x * 0.5 + 88.0
	for index in range(_compare.size()):
		var entry: Dictionary = _compare[index]
		var y: float = COMPARE_TOP + float(index) * COMPARE_ROW
		var mine: int = int(entry["mine"])
		var theirs: int = int(entry["theirs"])
		_content.draw_string(UiStyle.FONT_UI, Vector2(left, y + 17.0), str(entry["label"]), HORIZONTAL_ALIGNMENT_CENTER, right - left, 13, LoadoutStyle.TEXT_SECONDARY)
		_content.draw_string(UiStyle.FONT_BOLD, Vector2(left, y + 18.0), str(mine), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, LoadoutStyle.TEXT if mine >= theirs and mine > 0 else LoadoutStyle.TEXT_MUTED)
		_content.draw_string(UiStyle.FONT_BOLD, Vector2(left, y + 18.0), str(theirs), HORIZONTAL_ALIGNMENT_RIGHT, right - left, 17, LoadoutStyle.TEXT if theirs >= mine and theirs > 0 else LoadoutStyle.TEXT_MUTED)
		if index > 0:
			_content.draw_line(Vector2(left, y), Vector2(right, y), LoadoutStyle.EDGE_SOFT, 1.0)


func _draw_item_title() -> void:
	var info: Dictionary = LoadoutStyle.item_info(_hovered_item)
	var left: float = _content.size.x * 0.5 - MIDDLE_WIDTH * 0.5
	_content.draw_string(UiStyle.FONT_BOLD, Vector2(left, COMPARE_TOP + 8.0), "%s  ·  MK %s" % [LoadoutStyle.slot_label(info["slot"]), LoadoutStyle.roman(int(info["mark"]))], HORIZONTAL_ALIGNMENT_CENTER, MIDDLE_WIDTH, 11, LoadoutStyle.TEXT_MUTED)
	_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(left, COMPARE_TOP + 30.0), str(info["name"]), HORIZONTAL_ALIGNMENT_CENTER, MIDDLE_WIDTH, 18, LoadoutStyle.TEXT)


## A coin amount right-aligned at `anchor`, the coin glyph before it; muted when nothing was earned.
func _draw_coins(anchor: Vector2, text: String, font_size: int, scale_factor: float, earned: bool) -> void:
	var size_px: int = int(roundf(float(font_size) * scale_factor))
	var color: Color = LoadoutStyle.COIN if earned else LoadoutStyle.TEXT_MUTED
	var text_width: float = UiStyle.FONT_DISPLAY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	_content.draw_string(UiStyle.FONT_DISPLAY, Vector2(anchor.x - text_width, anchor.y + float(size_px) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
	LoadoutStyle.draw_coin(_content, Vector2(anchor.x - text_width - 12.0, anchor.y), float(size_px) * 0.3, color)


func _draw_dock() -> void:
	var w: float = _dock.size.x
	var x: float = DOCK_PAD
	var inner: float = w - DOCK_PAD * 2.0
	_dock.draw_rect(Rect2(Vector2.ZERO, _dock.size), LoadoutStyle.DOCK)
	_dock.draw_line(Vector2(0.5, 0.0), Vector2(0.5, _dock.size.y), LoadoutStyle.HAIRLINE, 1.0)

	var untimed: bool = NetworkSession.is_bot_shop_duel()
	LoadoutStyle.draw_eyebrow(_dock, x, 30.0, inner, "NEXT SET", "NO TIME LIMIT" if untimed else "")
	if untimed:
		_dock.draw_string(UiStyle.FONT_DISPLAY, Vector2(x, 82.0), "WHEN READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, LoadoutStyle.TEXT)
	else:
		var seconds: int = int(ceil(OnlineMatch.intermission_remaining))
		var urgent: bool = seconds <= URGENT_SECONDS and seconds > 0
		var size_px: int = int(roundf(52.0 * (1.0 + 0.2 * _countdown_pop)))
		var color: Color = UiStyle.DANGER.lightened(0.2) if urgent else LoadoutStyle.TEXT
		_dock.draw_string(UiStyle.FONT_DISPLAY, Vector2(x - 2.0, 94.0), str(seconds), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
		var number_width: float = UiStyle.FONT_DISPLAY.get_string_size(str(seconds), HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		_dock.draw_string(UiStyle.FONT_BOLD, Vector2(x + number_width + 6.0, 92.0), "SEC", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, LoadoutStyle.TEXT_SECONDARY)

	LoadoutStyle.draw_eyebrow(_dock, x, 128.0, inner, "READY CHECK")
	var y: float = 158.0
	for slot in [_local_slot, _remote_slot]:
		var ready: bool = OnlineMatch.intermission_ready.get(slot, false) == true
		_dock.draw_circle(Vector2(x + 4.0, y - 4.0), 4.0, UiStyle.player_color(slot), true, -1.0, true)
		_dock.draw_string(UiStyle.FONT_BOLD, Vector2(x + 18.0, y), _name(slot), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, LoadoutStyle.TEXT)
		_dock.draw_string(UiStyle.FONT_BOLD, Vector2(x, y), "READY" if ready else "NOT READY", HORIZONTAL_ALIGNMENT_RIGHT, inner, 12, UiStyle.SUCCESS if ready else LoadoutStyle.TEXT_MUTED)
		y += 26.0
	LoadoutStyle.draw_eyebrow(_dock, x, 212.0, inner, "ORDERS")
