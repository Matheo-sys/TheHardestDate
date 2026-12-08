class_name GameManager
extends Node3D
## Chef d'orchestre : relie DialogueManager, DialogBox et CharmUHD.

signal date_mood_changed(mood: String)
signal game_ended(won: bool)

@export var reaction_delay: float = 0.9
@export var timeout_charm_penalty: float = -12.0
@export var timeout_reaction_text: String = "Tu comptes me répondre un jour ?..."

@export_group("Récupération Palier 1")
@export var great_answer_charm_min: float = 8.0
@export var great_streak_to_calm: int = 3
@export var basic_streak_to_calm: int = 5

@onready var dialogue_manager: DialogueManager = %DialogueManager
@onready var charm_hud: CharmHUD = %CharmUHD
@onready var dialog_box: DialogueBox = %DialogBox
@onready var stress_overlay: StressOverlay = get_node_or_null("%StressOverlay") as StressOverlay
@onready var phone_event_source: Node = _find_phone_event_source()

var is_game_active: bool = false
var _session_id: int = 0
var _is_waiting_reaction: bool = false
var _great_streak: int = 0
var _safe_streak: int = 0
var _tier1_calmed: bool = false


func _ready() -> void:
	dialog_box.choice_selected.connect(_on_choice_selected)
	charm_hud.red_flags_changed.connect(_on_red_flags_changed)
	if stress_overlay != null:
		stress_overlay.head_node = get_node_or_null("Head")
		stress_overlay.question_timed_out.connect(_on_question_timed_out)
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
	_great_streak = 0
	_safe_streak = 0
	_tier1_calmed = false
	if stress_overlay != null:
		stress_overlay.reset()
	charm_hud.reset()
	dialogue_manager.reset_deck()
	date_mood_changed.emit("neutral")
	_show_next_question()


func _show_next_question() -> void:
	_is_waiting_reaction = false
	var question: Dictionary = dialogue_manager.get_next_question()
	if question.is_empty():
		dialog_box.display_reaction("Aucune question trouvée dans res://data/questions.json !")
		return

	var choices: Array = question.get("choices", []).duplicate(true)
	choices.shuffle()
	dialog_box.display_question(str(question.get("text", "")), choices)
	if stress_overlay != null:
		stress_overlay.start_question_timer()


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
	_great_streak = 0
	_safe_streak = 0
	_tier1_calmed = false


func _update_tier1_recovery_streak(charm_delta: float) -> void:
	if charm_hud.red_flags != 1 or _tier1_calmed:
		return

	_safe_streak += 1
	if charm_delta >= great_answer_charm_min:
		_great_streak += 1
	else:
		_great_streak = 0

	if _great_streak >= great_streak_to_calm or _safe_streak >= basic_streak_to_calm:
		_tier1_calmed = true
		_great_streak = 0
		_safe_streak = 0
		if stress_overlay != null:
			stress_overlay.set_tier1_calmed(true, true)


func _on_question_timed_out() -> void:
	if not is_game_active or _is_waiting_reaction:
		return

	_is_waiting_reaction = true
	_reset_calm_streaks()
	var current_session: int = _session_id

	if timeout_charm_penalty != 0.0:
		charm_hud.add_charm(timeout_charm_penalty)
	charm_hud.add_red_flag(1)

	date_mood_changed.emit("annoyed")
	dialog_box.display_reaction(timeout_reaction_text)

	await _finish_turn_after_reaction(current_session)


func _finish_turn_after_reaction(expected_session: int) -> void:
	# Laisse le temps de lire la réaction + voir la barre et le cœur s'animer
	await get_tree().create_timer(reaction_delay).timeout
	if expected_session != _session_id or not is_game_active:
		return

	if _check_end_conditions():
		return

	_show_next_question()


func _check_end_conditions() -> bool:
	if charm_hud.charm >= charm_hud.max_charm:
		_end_game(true, "GREEN FLAG ULTIME ! Tu as son numéro ! (Appuie sur R pour rejouer)")
		return true
	if charm_hud.red_flags >= charm_hud.max_red_flags:
		_end_game(false, "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes... (R pour rejouer)")
		return true
	if charm_hud.charm <= 0.0:
		_end_game(false, "GAME OVER — 0% de Charme ! Date catastrophique... (R pour rejouer)")
		return true
	return false


func _on_red_flags_changed(current_red_flags: int, _max_red_flags: int) -> void:
	if stress_overlay != null:
		stress_overlay.set_red_flags(current_red_flags)


func _end_game(won: bool, message: String) -> void:
	is_game_active = false
	_is_waiting_reaction = false
	if stress_overlay != null:
		stress_overlay.stop_question_timer()
	dialog_box.display_reaction(message)
	game_ended.emit(won)


func _on_phone_event_toggled(is_active: bool) -> void:
	if dialog_box != null:
		dialog_box.visible = not is_active
	if stress_overlay != null:
		stress_overlay.set_paused(is_active)
		if not is_active and is_game_active and not _is_waiting_reaction and stress_overlay.is_tier1_active():
			if not stress_overlay.is_timer_running():
				stress_overlay.start_question_timer()


func _on_phone_qte_completed(success: bool) -> void:
	if not is_game_active or success:
		return
	_reset_calm_streaks()
	charm_hud.add_red_flag(1)
	if _check_end_conditions():
		return
	if stress_overlay != null and not _is_waiting_reaction and stress_overlay.is_tier1_active() and not stress_overlay.is_timer_running():
		stress_overlay.start_question_timer()


func _unhandled_input(event: InputEvent) -> void:
	# Touche R pour relancer rapidement une partie pendant les tests
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		start_game()
