class_name GameManager
extends Node3D
## Chef d'orchestre : relie DialogueManager, DialogBox et CharmUHD.

signal date_mood_changed(mood: String)
signal game_ended(won: bool)

@export var reaction_delay: float = 0.9
@export var timeout_charm_penalty: float = -20.0
@export var timeout_reaction_text: String = "Tu comptes me répondre un jour ?..."
@export var tier0_timeout_reaction_text: String = "Euh... tu comptes me fixer en silence longtemps ? C'est un peu gênant là..."
@export var sweat_fail_charm_penalty: float = -20.0
@export_file("*.json") var endings_file_path: String = "res://data/endings.json"

@export_group("Récupération Palier 1")
@export var great_answer_charm_min: float = 8.0
@export var calm_points_goal: int = 15
@export var great_answer_calm_points: int = 5
@export var basic_answer_calm_points: int = 3

@export_group("QTE Téléphone")
@export var phone_ring_charm_penalty: float = -6.0
@export var phone_fail_charm_penalty: float = -14.0
@export var phone_ring_drain_per_sec: float = 0.0

@onready var dialogue_manager: DialogueManager = %DialogueManager
@onready var charm_hud: CharmHUD = %CharmUHD
@onready var dialog_box: DialogueBox = %DialogBox
@onready var stress_overlay: StressOverlay = get_node_or_null("%StressOverlay") as StressOverlay
@onready var phone_event_source: Node = _find_phone_event_source()

var is_game_active: bool = false
var _session_id: int = 0
var _is_waiting_reaction: bool = false
var _is_phone_ringing: bool = false
var _calm_points: int = 0
var _endings_data: Dictionary = {}


func _ready() -> void:
	_load_endings()
	dialog_box.choice_selected.connect(_on_choice_selected)
	charm_hud.red_flags_changed.connect(_on_red_flags_changed)
	if stress_overlay != null:
		stress_overlay.head_node = get_node_or_null("Head")
		stress_overlay.question_timed_out.connect(_on_question_timed_out)
		stress_overlay.tier0_timed_out.connect(_on_tier0_timed_out)
		stress_overlay.sweat_failed.connect(_on_sweat_failed)
		stress_overlay.all_thoughts_cleared.connect(_on_all_thoughts_cleared)
	if phone_event_source != null:
		if phone_event_source.has_signal("phone_event_toggled"):
			phone_event_source.connect("phone_event_toggled", _on_phone_event_toggled)
		if phone_event_source.has_signal("phone_qte_completed"):
			phone_event_source.connect("phone_qte_completed", _on_phone_qte_completed)
	start_game()


func _find_phone_event_source() -> Node:
	var pc: Node = get_node_or_null("PlayerCamera")
	if pc != null:
		return pc
	return get_node_or_null("PhoneEvent")


func start_game() -> void:
	_session_id += 1
	is_game_active = true
	_is_waiting_reaction = false
	_is_phone_ringing = false
	_calm_points = 0
	dialog_box.set_mouse_click_enabled(true)
	dialog_box.set_random_keys_enabled(false)
	if stress_overlay != null:
		stress_overlay.reset()
	charm_hud.reset()
	dialogue_manager.reset_deck()
	date_mood_changed.emit("neutral")
	_show_next_question()


func _process(delta: float) -> void:
	if not is_game_active or not _is_phone_ringing or phone_ring_drain_per_sec <= 0.0:
		return
	charm_hud.drain_charm(phone_ring_drain_per_sec * delta)
	if charm_hud.charm <= 0.0:
		if phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
			phone_event_source.call("_stop_phone_event")
		_check_end_conditions()


func _show_next_question() -> void:
	_is_waiting_reaction = false
	var question: Dictionary = dialogue_manager.get_next_question()
	if question.is_empty():
		dialog_box.display_reaction("Aucune question trouvée dans res://data/questions.json !")
		return

	var panic_mode: bool = stress_overlay != null and stress_overlay.is_tier3_active()
	dialog_box.set_mouse_click_enabled(not panic_mode)
	dialog_box.set_random_keys_enabled(panic_mode)

	var choices: Array = question.get("choices", []).duplicate(true)
	choices.shuffle()
	dialog_box.display_question(str(question.get("text", "")), choices)

	if stress_overlay != null:
		stress_overlay.start_question_timer()
		if panic_mode:
			if stress_overlay.should_spawn_thoughts_for_next_question():
				dialog_box.set_locked(true)
				call_deferred("_spawn_thoughts_for_current_question", _session_id)
			else:
				stress_overlay.show_tier3_keyboard_hint()


func _spawn_thoughts_for_current_question(expected_session: int) -> void:
	if expected_session != _session_id or not is_game_active or _is_waiting_reaction:
		return
	if stress_overlay == null or not stress_overlay.is_tier3_active():
		dialog_box.set_locked(false)
		return
	var spawned: bool = stress_overlay.spawn_intrusive_thoughts(dialog_box.get_cards_global_rects())
	if not spawned:
		dialog_box.set_locked(false)


func _on_all_thoughts_cleared() -> void:
	if not is_game_active or _is_waiting_reaction:
		return
	dialog_box.set_locked(false)


func _on_choice_selected(_choice_index: int, choice_data: Dictionary) -> void:
	if not is_game_active or _is_waiting_reaction:
		return

	_is_waiting_reaction = true
	if stress_overlay != null:
		stress_overlay.stop_question_timer()

	var current_session: int = _session_id
	var charm_delta: float = float(choice_data.get("charm_delta", 0))
	var red_flag_delta: int = int(choice_data.get("red_flag_delta", 0))
	var mood: String = str(choice_data.get("mood", "neutral"))
	var reaction: String = str(choice_data.get("reaction", ""))

	# Applique les effets sur la jauge de charme et les cœurs Red Flags
	if charm_delta != 0.0:
		charm_hud.add_charm(charm_delta)
	if red_flag_delta > 0:
		_reset_calm_streaks()
		charm_hud.add_red_flag(red_flag_delta)
	else:
		_update_tier1_recovery_streak(charm_delta)

	date_mood_changed.emit(mood)
	if not reaction.is_empty():
		dialog_box.display_reaction(reaction)

	await _finish_turn_after_reaction(current_session)


func _reset_calm_streaks() -> void:
	_calm_points = 0
	if stress_overlay != null:
		stress_overlay.set_calm_progress(0, calm_points_goal)


func _update_tier1_recovery_streak(charm_delta: float) -> void:
	if stress_overlay == null or not stress_overlay.can_earn_calm():
		return

	var gained: int = great_answer_calm_points if charm_delta >= great_answer_charm_min else basic_answer_calm_points
	_calm_points = mini(_calm_points + gained, calm_points_goal)

	if _calm_points >= calm_points_goal:
		_calm_points = 0
		stress_overlay.apply_calm_reward(true)
		_sync_dialog_panic_mode()
	else:
		stress_overlay.set_calm_progress(_calm_points, calm_points_goal)


func _sync_dialog_panic_mode() -> void:
	var panic_mode: bool = stress_overlay != null and stress_overlay.is_tier3_active()
	dialog_box.set_mouse_click_enabled(not panic_mode)
	dialog_box.set_random_keys_enabled(panic_mode)


func _on_question_timed_out() -> void:
	await _handle_question_timeout(timeout_reaction_text)


func _on_tier0_timed_out() -> void:
	await _handle_question_timeout(tier0_timeout_reaction_text)


func _handle_question_timeout(reaction_text: String) -> void:
	if not is_game_active or _is_waiting_reaction:
		return

	_is_waiting_reaction = true
	_reset_calm_streaks()
	var current_session: int = _session_id

	if timeout_charm_penalty != 0.0:
		charm_hud.add_charm(timeout_charm_penalty)
	charm_hud.add_red_flag(1)

	date_mood_changed.emit("annoyed")
	dialog_box.display_reaction(reaction_text)

	await _finish_turn_after_reaction(current_session)


func _finish_turn_after_reaction(expected_session: int) -> void:
	# Laisse le temps de lire la réaction + voir la barre et le cœur s'animer
	await get_tree().create_timer(reaction_delay).timeout
	if expected_session != _session_id or not is_game_active:
		return

	if _check_end_conditions():
		return

	_show_next_question()


func _load_endings() -> void:
	_endings_data.clear()
	if not FileAccess.file_exists(endings_file_path):
		return
	var file := FileAccess.open(endings_file_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_endings_data = parsed


func _get_victory_message() -> String:
	var hearts_left: int = clampi(charm_hud.max_red_flags - charm_hud.red_flags, 1, charm_hud.max_red_flags)
	var by_hearts: Variant = _endings_data.get("victories_by_hearts_left", {})
	if by_hearts is Dictionary and by_hearts.has(str(hearts_left)):
		return "%s (Appuie sur R pour rejouer)" % str(by_hearts[str(hearts_left)])
	return "GREEN FLAG ULTIME (%d/%d cœurs) ! Tu as son numéro ! (Appuie sur R pour rejouer)" % [hearts_left, charm_hud.max_red_flags]


func _get_gameover_message(key: String, fallback: String) -> String:
	var msg: String = str(_endings_data.get(key, fallback))
	return "%s (R pour rejouer)" % msg


func _check_end_conditions() -> bool:
	if charm_hud.charm >= charm_hud.max_charm:
		_end_game(true, _get_victory_message())
		return true
	if charm_hud.red_flags >= charm_hud.max_red_flags:
		_end_game(false, _get_gameover_message("gameover_red_flags", "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes..."))
		return true
	if charm_hud.charm <= 0.0:
		_end_game(false, _get_gameover_message("gameover_charm_zero", "GAME OVER — 0% de Charme ! Date catastrophique..."))
		return true
	return false


func _on_sweat_failed() -> void:
	if not is_game_active:
		return
	var prev_rf: int = charm_hud.red_flags
	_reset_calm_streaks()
	if sweat_fail_charm_penalty != 0.0:
		charm_hud.add_charm(sweat_fail_charm_penalty)
	charm_hud.add_red_flag(1)
	date_mood_changed.emit("disgusted")
	if _check_end_conditions():
		return
	if prev_rf < 3 and charm_hud.red_flags >= 3 and not _is_waiting_reaction:
		dialog_box.set_locked(true)
		call_deferred("_spawn_thoughts_for_current_question", _session_id)


func _on_red_flags_changed(current_red_flags: int, _max_red_flags: int) -> void:
	if stress_overlay != null:
		stress_overlay.set_red_flags(current_red_flags)
	_sync_dialog_panic_mode()


func _end_game(won: bool, message: String) -> void:
	is_game_active = false
	_is_waiting_reaction = false
	if stress_overlay != null:
		stress_overlay.stop_question_timer()
		stress_overlay.set_paused(true)
	dialog_box.display_reaction(message)
	game_ended.emit(won)


func _on_phone_event_toggled(is_active: bool) -> void:
	_is_phone_ringing = is_active
	if dialog_box != null:
		dialog_box.visible = not is_active
	if stress_overlay != null:
		stress_overlay.set_paused(is_active)
		if not is_active and is_game_active and not _is_waiting_reaction and stress_overlay.is_tier1_active():
			if not stress_overlay.is_timer_running():
				stress_overlay.start_question_timer()

	# Dès que le téléphone sonne, perte immédiate de charme
	if is_active and is_game_active and phone_ring_charm_penalty != 0.0:
		charm_hud.add_charm(phone_ring_charm_penalty)
		if charm_hud.charm <= 0.0:
			if phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
				phone_event_source.call("_stop_phone_event")
			_check_end_conditions()


func _on_phone_qte_completed(success: bool) -> void:
	if not is_game_active or success:
		return
	var prev_rf: int = charm_hud.red_flags
	_reset_calm_streaks()
	if phone_fail_charm_penalty != 0.0:
		charm_hud.add_charm(phone_fail_charm_penalty)
	charm_hud.add_red_flag(1)
	if _check_end_conditions():
		return
	if stress_overlay != null and not _is_waiting_reaction and stress_overlay.is_tier1_active() and not stress_overlay.is_timer_running():
		stress_overlay.start_question_timer()
	if prev_rf < 3 and charm_hud.red_flags >= 3 and not _is_waiting_reaction:
		dialog_box.set_locked(true)
		call_deferred("_spawn_thoughts_for_current_question", _session_id)


func _unhandled_input(event: InputEvent) -> void:
	# Touche R pour relancer rapidement une partie pendant les tests
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		start_game()
