extends "res://tools/testing/capture.gd"

## Records a bot-versus-bot duel as the game's own camera shows it: a motion JPEG of every second frame, plus
## the mixed game sound (Godot's movie writer). run_reel.sh wraps this and joins both into an mp4.
##
## Options (environment): BF_WORLD, REEL_SECONDS (length), REEL_FROM (first second kept), REEL_P1 / REEL_P2
## (parts, e.g. "shotgun_mk1:2,fire_rounds_mk1:1"), REEL_SKILL (0..2), REEL_SCENE (duel | menu),
## REEL_STEP (keep every n-th frame, 1 = 60 fps), REEL_CLOSE (zoom: the camera sticks to the fighter in slot 1),
## REEL_HP (both fighters start the recording with this much health, so a knockout comes early),
## REEL_SOUND_ONLY=1 (draws nothing and keeps only the sound: many times faster, and the GPU stays free).

var _reel: FileAccess = null
var _reel_from: float = 3.0
var _reel_to: float = 23.0
var _reel_step: int = 2


func _build_script() -> void:
	_reel_from = _env("REEL_FROM", "3").to_float()
	_reel_to = _reel_from + _env("REEL_SECONDS", "20").to_float()
	_reel_step = maxi(_env("REEL_STEP", "2").to_int(), 1)
	_viewport.audio_listener_enable_2d = true
	if OS.has_environment("REEL_SOUND_ONLY"):
		_viewport.canvas_cull_mask = 0
		_viewport.set("render_target_update_mode", SubViewport.UPDATE_DISABLED)
	_reel = FileAccess.open(_out_dir.path_join("frames.mjpeg"), FileAccess.WRITE)
	_hooks.append(_reel_frame)
	if _env("REEL_SCENE", "duel") == "duel":
		if OS.has_environment("REEL_HP"):
			_at(_reel_from, "call", func():
				for slot in [1, 2]:
					if _stress_game() != null:
						_stress_game().get_player_by_slot(slot).health_component.health = _env("REEL_HP", "100").to_int())
		_at(0.1, "call", func():
			var settings = root.get_node("UserSettings")
			settings.set_value(&"progress_bot_world", _env("BF_WORLD", "verdant"))
			settings.set_value(&"gameplay_kill_cam", 2)
			settings.set_value(&"gameplay_bot_phase_shop", false))
		_at(0.3, "call", func(): _main._on_bot_requested(_env("REEL_SKILL", "2").to_int()))
		_at(1.0, "call", func():
			_give_parts(1, _env("REEL_P1", ""))
			_give_parts(2, _env("REEL_P2", ""))
			_stress_game().get_player_by_slot(1).configure_ai_control(1, _env("REEL_SKILL", "2").to_int()))
	if OS.has_environment("REEL_CLOSE"):
		_hooks.append(_stick_camera)
	_at(_reel_to, "call", func(): _reel.close())
	_at(_reel_to + 0.02, "quit")


func _env(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback


func _reel_frame() -> void:
	if _reel == null or not _reel.is_open() or _time < _reel_from or _frame % _reel_step != 0:
		return
	var game: Node = _stress_game()
	if game != null and _frame % 30 == 0:
		var one: Node2D = game.get_player_by_slot(1)
		var two: Node2D = game.get_player_by_slot(2)
		print("REEL t=%.1f p1=%s hp=%d p2=%s hp=%d zoom=%.2f heat=%.2f" % [_time, one.global_position.round(), one.health_component.health, two.global_position.round(), two.health_component.health, game._camera.zoom.x, root.get_node("AudioDirector").get_fight_heat()])
	if OS.has_environment("REEL_SOUND_ONLY"):
		return
	_reel.store_buffer(_viewport.get_texture().get_image().save_jpg_to_buffer(0.9))


func _stick_camera() -> void:
	var game: Node = _stress_game()
	if game == null or _time < 1.5:
		return
	var camera: Camera2D = game._camera
	camera.set_process(false)
	camera.offset = Vector2.ZERO
	camera.rotation = 0.0
	camera.zoom = Vector2.ONE * _env("REEL_CLOSE", "4").to_float()
	camera.global_position = game.get_player_by_slot(1).global_position
