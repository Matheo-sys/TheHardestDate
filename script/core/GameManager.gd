class_name GameManager
extends Node3D
## Chef d'orchestre : relie DialogueManager, DialogBox, CharmUHD, StressOverlay et Sprite3D (P1).
## Gère l'introduction, les dialogues sans cartes (intro/réaction/outro/transition),
## les choix "Quitte ou Double" (random_outcomes), le timing adaptatif et les expressions de P1.

signal date_mood_changed(mood: String)
signal game_ended(won: bool)

@export_group("Boucle & Pénalités")
@export var max_questions: int = 20
@export var timeout_charm_penalty: float = -12.0
@export var timeout_reaction_text: String = "Tu comptes me répondre un jour ?..."
@export var tier0_timeout_reaction_text: String = "Euh... tu comptes me fixer en silence longtemps ? C'est un peu gênant là..."
@export var sweat_fail_charm_penalty: float = -12.0
@export_file("*.json") var endings_file_path: String = "res://data/endings.json"

@export_group("Rythme des dialogues")
@export var dialogue_base_duration: float = 1.15
@export var dialogue_seconds_per_char: float = 0.032
@export var dialogue_min_duration: float = 1.45
@export var dialogue_max_duration: float = 3.5
@export var dialogue_skip_lockout: float = 0.35
@export var transition_every_n_questions: int = 2

@export_group("Récupération Calme")
@export var great_answer_charm_min: float = 6.0
@export var calm_points_goal: int = 15
@export var great_answer_calm_points: int = 5
@export var basic_answer_calm_points: int = 3

@export_group("QTE Téléphone")
@export var phone_ring_charm_penalty: float = -4.0
@export var phone_fail_charm_penalty: float = -8.0
@export var phone_ring_drain_per_sec: float = 0.0
@export var phone_qte_chance: float = 0.35
@export var phone_qte_min_questions_between: int = 2
@export var phone_qte_min_delay: float = 0.8
@export var phone_qte_max_delay: float = 2.0

@export_group("Serveur")
@export var waiter_every_n_questions: int = 5

@export_group("Audio Stun & Désaccordage (Red Flag)")
@export var stun_music_duck_db: float = -22.0
@export var stun_music_pitch: float = 0.72
@export var stun_hold_duration: float = 2.2
@export var stun_recover_duration: float = 3.2
@export var music_detune_enabled: bool = true

@export_group("SFX & Voix")
@export var good_answer_sfx: AudioStream
@export var neutral_answer_sfx: AudioStream
@export var smirk_sfx: AudioStream
@export var win_sfx: AudioStream
@export var lose_sfx: AudioStream
@export var voice_streams: Array[AudioStream] = []
@export var good_sfx_volume_db: float = -10.0
@export var neutral_sfx_volume_db: float = -12.0
@export var smirk_sfx_volume_db: float = -10.0
@export var win_sfx_volume_db: float = -8.0
@export var lose_sfx_volume_db: float = -14.0
@export var voice_volume_db: float = -14.0
@export var voice_min_duration: float = 0.65
@export var voice_max_duration: float = 2.1
@export var end_music_duck_db: float = -12.0

const DEFAULT_GOOD_ANSWER_SFX: String = "res://assets/audio/goodanswer.mp3"
const DEFAULT_NEUTRAL_ANSWER_SFX: String = "res://assets/audio/neutralanswer.mp3"
const DEFAULT_SMIRK_SFX: String = "res://assets/audio/smirking-emote-animal-crossing.mp3"
const DEFAULT_WIN_SFX: String = "res://assets/audio/winsound.mp3"
const DEFAULT_LOSE_SFX: String = "res://assets/audio/loosesound.mp3"
const DEFAULT_VOICE_STREAMS: Array[String] = [
	"res://assets/audio/voice1.mp3",
	"res://assets/audio/voice2.mp3",
]

const DETUNE_AMPLITUDE_BY_RF: Array[float] = [0.0, 0.018, 0.05, 0.095]
const DETUNE_DRIFT_BY_RF: Array[float] = [0.0, -0.005, -0.02, -0.04]
const DETUNE_SPEED_BY_RF: Array[float] = [0.0, 1.4, 2.3, 3.6]

@onready var dialogue_manager: DialogueManager = %DialogueManager
@onready var charm_hud: CharmHUD = %CharmUHD
@onready var dialog_box: DialogueBox = %DialogBox
@onready var stress_overlay: StressOverlay = get_node_or_null("%StressOverlay") as StressOverlay
@onready var pause_menu: PauseMenu = get_node_or_null("%PauseMenu") as PauseMenu
@onready var end_screen: EndScreen = get_node_or_null("%EndScreen") as EndScreen
@onready var p1_sprite: Sprite3D = get_node_or_null("Sprite_P1") as Sprite3D
@onready var phone_event_source: Node = _find_phone_event_source()
@onready var waiter_event_source: Node = get_node_or_null("WaiterEvent")
@onready var background_music: AudioStreamPlayer = get_node_or_null("BackgroundMusic") as AudioStreamPlayer

var is_game_active: bool = false
var _session_id: int = 0
var _dialogue_token: int = 0
var _is_in_dialogue_sequence: bool = false
var _is_phone_ringing: bool = false
var _is_waiter_active: bool = false
var _active_waiter_stage: String = ""
var _was_test_waiter_trigger: bool = false
var _test_waiter_stage_index: int = 0
var _skip_requested: bool = false
var _calm_points: int = 0
var _questions_answered: int = 0
var _questions_since_last_phone: int = 0
var _phone_trigger_token: int = 0
var _last_red_flags: int = 0
var _current_question: Dictionary = {}
var _endings_data: Dictionary = {}
var _base_music_volume_db: float = -30.0
var _base_music_pitch: float = 1.0
var _stun_pitch_mult: float = 1.0
var _detune_time: float = 0.0
var _current_detune_amp: float = 0.0
var _current_detune_drift: float = 0.0
var _stun_audio_tween: Tween = null
var _sfx_player: AudioStreamPlayer = null
var _voice_player: AudioStreamPlayer = null
var _end_audio_player: AudioStreamPlayer = null
var _voice_play_id: int = 0
var _voice_fade_tween: Tween = null


func _ready() -> void:
	_load_endings()
	_setup_audio_players()
	if background_music != null:
		_base_music_volume_db = background_music.volume_db
		_base_music_pitch = background_music.pitch_scale
	dialog_box.choice_selected.connect(_on_choice_selected)
	dialog_box.advance_requested.connect(_on_dialogue_advance_requested)
	charm_hud.red_flags_changed.connect(_on_red_flags_changed)
	if p1_sprite != null and p1_sprite.has_method("changer_etat"):
		date_mood_changed.connect(p1_sprite.changer_etat)
	if stress_overlay != null:
		stress_overlay.head_node = get_node_or_null("Head")
		stress_overlay.question_timed_out.connect(_on_question_timed_out)
		stress_overlay.tier0_timed_out.connect(_on_tier0_timed_out)
		stress_overlay.sweat_failed.connect(_on_sweat_failed)
		stress_overlay.all_thoughts_cleared.connect(_on_all_thoughts_cleared)
	if end_screen != null:
		end_screen.replay_requested.connect(start_game)
	if pause_menu != null:
		pause_menu.pause_toggled.connect(_on_pause_toggled)
	if background_music != null:
		background_music.finished.connect(background_music.play)
	if phone_event_source != null:
		if phone_event_source.has_signal("phone_event_toggled"):
			phone_event_source.connect("phone_event_toggled", _on_phone_event_toggled)
		if phone_event_source.has_signal("phone_qte_completed"):
			phone_event_source.connect("phone_qte_completed", _on_phone_qte_completed)
	if waiter_event_source != null:
		if waiter_event_source.has_signal("test_waiter_requested"):
			waiter_event_source.connect("test_waiter_requested", _on_test_waiter_requested)
	start_game()


func _find_phone_event_source() -> Node:
	var pc: Node = get_node_or_null("PlayerCamera")
	if pc != null:
		return pc
	return get_node_or_null("PhoneEvent")


func start_game() -> void:
	_session_id += 1
	_dialogue_token += 1
	var my_session: int = _session_id
	is_game_active = true
	_is_in_dialogue_sequence = true
	_is_phone_ringing = false
	_is_waiter_active = false
	_active_waiter_stage = ""
	_was_test_waiter_trigger = false
	_test_waiter_stage_index = 0
	_skip_requested = false
	_calm_points = 0
	_questions_answered = 0
	_questions_since_last_phone = 0
	_phone_trigger_token += 1
	_last_red_flags = 0
	_current_question = {}
	_stop_all_sfx_and_voice()
	_reset_music_stun_filter()
	if phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
		phone_event_source.call("_stop_phone_event")
	if waiter_event_source != null:
		if waiter_event_source.has_method("exit_waiter"):
			waiter_event_source.call("exit_waiter", true)
		if waiter_event_source.has_method("clear_table_items"):
			waiter_event_source.call("clear_table_items")

	dialog_box.visible = true
	dialog_box.set_mouse_click_enabled(true)
	dialog_box.set_random_keys_enabled(false)
	if end_screen != null:
		end_screen.hide_screen()
	if pause_menu != null:
		pause_menu.set_pause_enabled(true)
	if stress_overlay != null:
		stress_overlay.reset()
	charm_hud.reset()
	dialogue_manager.reset_deck()
	date_mood_changed.emit("neutral")

	_run_intro_and_first_question(my_session)


func _run_intro_and_first_question(expected_session: int) -> void:
	var intro_lines: Array[Dictionary] = dialogue_manager.get_intro_lines()
	for line in intro_lines:
		var text: String = str(line.get("text", "")).strip_edges()
		var mood: String = str(line.get("mood", "neutral"))
		var ok: bool = await _play_dialogue_line(text, mood, expected_session)
		if not ok:
			return

	if expected_session != _session_id or not is_game_active:
		return
	_show_next_question()


func _process(delta: float) -> void:
	_update_music_detune(delta)

	if not is_game_active or not _is_phone_ringing or phone_ring_drain_per_sec <= 0.0:
		return
	charm_hud.drain_charm(phone_ring_drain_per_sec * delta)
	if charm_hud.charm <= 0.0:
		if phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
			phone_event_source.call("_stop_phone_event")
		_check_end_conditions()


func _update_music_detune(delta: float) -> void:
	if background_music == null:
		return

	var rf_idx: int = clampi(charm_hud.red_flags if (is_game_active and music_detune_enabled) else 0, 0, DETUNE_AMPLITUDE_BY_RF.size() - 1)
	var target_amp: float = DETUNE_AMPLITUDE_BY_RF[rf_idx]
	var target_drift: float = DETUNE_DRIFT_BY_RF[rf_idx]
	var speed: float = DETUNE_SPEED_BY_RF[rf_idx]

	var smooth: float = clampf(delta * 2.5, 0.0, 1.0)
	_current_detune_amp = lerpf(_current_detune_amp, target_amp, smooth)
	_current_detune_drift = lerpf(_current_detune_drift, target_drift, smooth)

	var detune_mult: float = 1.0
	if _current_detune_amp > 0.0005 or absf(_current_detune_drift) > 0.0005:
		_detune_time += delta * maxf(speed, 1.0)
		# Deux sinusoïdes non-harmoniques -> effet cassette/vinyle désaccordé qui "joue faux"
		var wobble: float = 0.65 * sin(_detune_time) + 0.35 * sin(_detune_time * 2.13 + 1.1)
		detune_mult = 1.0 + _current_detune_drift + wobble * _current_detune_amp

	background_music.pitch_scale = clampf(_base_music_pitch * _stun_pitch_mult * detune_mult, 0.35, 1.5)


func _get_idle_date_mood() -> String:
	if stress_overlay != null and stress_overlay.get_stress_level() >= 1:
		return "annoyed"
	return "neutral"


func _show_next_question() -> void:
	var current_session: int = _session_id

	# Le serveur arrive exactement aux questions 5 (boisson), 10 (plat), 15 (dessert) et 20 (addition)
	var next_question_number: int = _questions_answered + 1
	var waiter_stage: String = dialogue_manager.get_waiter_stage_for_question_number(next_question_number, waiter_every_n_questions)
	if not waiter_stage.is_empty() and dialogue_manager.has_pending_waiter_stage(waiter_stage):
		_start_waiter_question(waiter_stage, current_session, false)
		return

	var question: Dictionary = dialogue_manager.get_next_question()
	if question.is_empty():
		dialog_box.display_dialogue_line("Aucune question trouvée dans res://data/questions.json !", false)
		return

	_current_question = question
	_is_waiter_active = false
	_was_test_waiter_trigger = false

	# Joue la phrase d'introduction spécifique à cette question (sans cartes) si présente
	var intro_phrase: String = str(question.get("intro_phrase", "")).strip_edges()
	if not intro_phrase.is_empty():
		_is_in_dialogue_sequence = true
		var intro_mood: String = str(question.get("intro_mood", _get_idle_date_mood()))
		var ok: bool = await _play_dialogue_line(intro_phrase, intro_mood, current_session)
		if not ok:
			return

	_display_question_cards(question, false)
	_maybe_schedule_phone_qte(current_session)


func _display_question_cards(question: Dictionary, is_waiter: bool) -> void:
	_is_in_dialogue_sequence = false
	dialog_box.visible = true

	# Remet P1 sur son expression de base (Neutral ou Angry si stress actif)
	if not is_waiter:
		date_mood_changed.emit(_get_idle_date_mood())

	var panic_mode: bool = stress_overlay != null and stress_overlay.is_tier3_active()
	dialog_box.set_mouse_click_enabled(not panic_mode)
	dialog_box.set_random_keys_enabled(panic_mode)

	var choices: Array = question.get("choices", []).duplicate(true)
	choices.shuffle()
	var question_text: String = str(question.get("text", ""))
	dialog_box.display_question(question_text, choices)
	_play_p1_voice(question_text, is_waiter)
	if is_waiter and waiter_event_source != null and waiter_event_source.has_method("start_talking"):
		var talk_dur: float = clampf(0.45 + float(question_text.length()) * 0.024, voice_min_duration, voice_max_duration)
		waiter_event_source.call("start_talking", talk_dur)

	if stress_overlay != null:
		stress_overlay.set_paused(false)
		stress_overlay.start_question_timer()
		if panic_mode:
			if stress_overlay.should_spawn_thoughts_for_next_question():
				dialog_box.set_locked(true)
				call_deferred("_spawn_thoughts_for_current_question", _session_id)
			else:
				stress_overlay.show_tier3_keyboard_hint()


func _on_test_waiter_requested() -> void:
	if not is_game_active:
		return
	if _is_waiter_active:
		# Si le serveur est déjà là, recliquer sur le bouton le renvoie proprement
		_dialogue_token += 1
		_is_waiter_active = false
		_was_test_waiter_trigger = false
		if waiter_event_source != null and waiter_event_source.has_method("exit_waiter"):
			waiter_event_source.call("exit_waiter", false)
		_show_next_question()
		return

	var stage: String = dialogue_manager.get_waiter_stage_by_index(_test_waiter_stage_index)
	_test_waiter_stage_index += 1
	if stage.is_empty():
		return
	_dialogue_token += 1
	_start_waiter_question(stage, _session_id, true)


func _start_waiter_question(stage: String, expected_session: int, is_test_trigger: bool) -> void:
	# En mode normal, l'étape est marquée comme utilisée ; en mode test, on la marque aussi si encore en attente pour éviter tout doublon
	var waiter_q: Dictionary = dialogue_manager.get_waiter_question_for_stage(stage, not is_test_trigger)
	if is_test_trigger and dialogue_manager.has_pending_waiter_stage(stage):
		dialogue_manager.get_waiter_question_for_stage(stage, true)
	if waiter_q.is_empty():
		if not is_test_trigger:
			if not _check_end_conditions(true):
				_show_next_question()
		return

	# Empêche le téléphone d'interrompre le serveur
	_phone_trigger_token += 1
	if _is_phone_ringing and phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
		phone_event_source.call("_stop_phone_event")

	_is_waiter_active = true
	_active_waiter_stage = stage
	_was_test_waiter_trigger = is_test_trigger
	_is_in_dialogue_sequence = true
	if stress_overlay != null:
		stress_overlay.stop_question_timer()

	if waiter_event_source != null and waiter_event_source.has_method("enter_waiter"):
		waiter_event_source.call("enter_waiter")

	var intro_phrase: String = str(waiter_q.get("intro_phrase", "")).strip_edges()
	if not intro_phrase.is_empty():
		var ok: bool = await _play_dialogue_line(intro_phrase, "", expected_session, false)
		if not ok or not _is_waiter_active:
			return

	if expected_session != _session_id or not is_game_active or not _is_waiter_active:
		return
	_display_question_cards(waiter_q, true)


func _spawn_thoughts_for_current_question(expected_session: int) -> void:
	if expected_session != _session_id or not is_game_active or _is_in_dialogue_sequence:
		return
	if stress_overlay == null or not stress_overlay.is_tier3_active():
		dialog_box.set_locked(false)
		return
	var spawned: bool = stress_overlay.spawn_intrusive_thoughts(dialog_box.get_cards_global_rects())
	if not spawned:
		dialog_box.set_locked(false)


func _on_all_thoughts_cleared() -> void:
	if not is_game_active or _is_in_dialogue_sequence:
		return
	dialog_box.set_locked(false)


func _on_dialogue_advance_requested() -> void:
	_skip_requested = true


func _resolve_choice_outcome(choice_data: Dictionary) -> Dictionary:
	var outcomes: Variant = choice_data.get("random_outcomes", null)
	if outcomes is Array and not (outcomes as Array).is_empty():
		var valid: Array[Dictionary] = []
		for item in outcomes:
			if item is Dictionary:
				valid.append(item)
		if not valid.is_empty():
			return valid[randi() % valid.size()]
	return choice_data


func _on_choice_selected(_choice_index: int, choice_data: Dictionary) -> void:
	if not is_game_active or _is_in_dialogue_sequence:
		return

	_phone_trigger_token += 1
	_is_in_dialogue_sequence = true
	_stop_p1_voice()
	var was_waiter: bool = _is_waiter_active
	var waiter_stage: String = _active_waiter_stage
	var was_test_waiter: bool = _was_test_waiter_trigger
	if was_waiter:
		_is_waiter_active = false
		_active_waiter_stage = ""
		_was_test_waiter_trigger = false
		if waiter_event_source != null and waiter_event_source.has_method("exit_waiter"):
			waiter_event_source.call("exit_waiter", false)
		# Compte comme une question de la soirée (Q5, Q10, Q15, Q20), sauf en clic de test manuel
		if not was_test_waiter:
			_questions_answered += 1
	else:
		_questions_answered += 1
	if stress_overlay != null:
		stress_overlay.stop_question_timer()

	var current_session: int = _session_id
	var is_random_choice: bool = choice_data.has("random_outcomes")
	var outcome: Dictionary = _resolve_choice_outcome(choice_data)

	if was_waiter and waiter_event_source != null and waiter_event_source.has_method("spawn_table_item"):
		var table_item: String = str(outcome.get("table_item", "")).strip_edges()
		waiter_event_source.call("spawn_table_item", table_item, waiter_stage)

	var charm_delta: float = float(outcome.get("charm_delta", 0))
	var red_flag_delta: int = int(outcome.get("red_flag_delta", 0))
	var mood: String = str(outcome.get("mood", "neutral"))
	var reaction: String = str(outcome.get("reaction", "")).strip_edges()
	var after_line: String = str(outcome.get("after_line", "")).strip_edges()
	var question_outro: String = str(_current_question.get("outro_phrase", "")).strip_edges()

	# Applique les effets sur la jauge de charme et les cœurs Red Flags
	if charm_delta != 0.0:
		charm_hud.add_charm(charm_delta)
	if red_flag_delta > 0:
		_reset_calm_streaks()
		charm_hud.add_red_flag(red_flag_delta)
	else:
		var calm_triggered: bool = _update_tier1_recovery_streak(charm_delta)
		if calm_triggered or (is_random_choice and charm_delta >= great_answer_charm_min):
			_play_sfx(smirk_sfx, smirk_sfx_volume_db)
		elif charm_delta >= great_answer_charm_min:
			_play_sfx(good_answer_sfx, good_sfx_volume_db)
		else:
			_play_sfx(neutral_answer_sfx, neutral_sfx_volume_db)

	# 1. Dialogue d'après-question (réaction de P1 qui te juge, sans cartes)
	# (On coupe la voix pendant le stun flashbang d'un Red Flag pour garder l'effet sonore propre)
	if not reaction.is_empty():
		var ok: bool = await _play_dialogue_line(reaction, mood, current_session, red_flag_delta <= 0)
		if not ok:
			return
	else:
		date_mood_changed.emit(mood)

	# 2. Vérifie Victoire / Défaite / Fin de soirée (20 questions)
	if _check_end_conditions(true):
		return

	# 3. Si c'était une question du serveur : on passe directement aux questions suivantes
	if was_waiter:
		_show_next_question()
		return

	# 4. Outro de débriefing (du choix ou de la question), sinon transition générique toutes les N questions
	if not after_line.is_empty():
		var ok_after: bool = await _play_dialogue_line(after_line, mood, current_session)
		if not ok_after:
			return
	elif not question_outro.is_empty():
		var outro_mood: String = str(_current_question.get("outro_mood", _get_idle_date_mood()))
		var ok_outro: bool = await _play_dialogue_line(question_outro, outro_mood, current_session)
		if not ok_outro:
			return
	elif transition_every_n_questions > 0 and (_questions_answered % transition_every_n_questions) == 0:
		var transition: Dictionary = dialogue_manager.get_next_transition()
		var tr_text: String = str(transition.get("text", "")).strip_edges()
		if not tr_text.is_empty():
			var tr_mood: String = str(transition.get("mood", _get_idle_date_mood()))
			var ok_tr: bool = await _play_dialogue_line(tr_text, tr_mood, current_session)
			if not ok_tr:
				return

	_show_next_question()


## Affiche une ligne de dialogue sans cartes pendant une durée adaptée à sa longueur.
## Skippable au clic gauche ou Entrée après dialogue_skip_lockout secondes ; se met en pause pendant le QTE Téléphone.
func _play_dialogue_line(text: String, mood: String, expected_session: int, play_voice: bool = true) -> bool:
	if text.is_empty():
		return is_inside_tree() and expected_session == _session_id and is_game_active

	var my_dialogue_token: int = _dialogue_token
	if not mood.is_empty():
		date_mood_changed.emit(mood)

	dialog_box.visible = true
	dialog_box.display_dialogue_line(text, true)
	if play_voice:
		_play_p1_voice(text)
	else:
		_stop_p1_voice()
	_skip_requested = false

	var duration: float = clampf(
		dialogue_base_duration + float(text.length()) * dialogue_seconds_per_char,
		dialogue_min_duration,
		dialogue_max_duration
	)
	var elapsed: float = 0.0

	while elapsed < duration:
		if not is_inside_tree():
			_stop_p1_voice()
			return false
		var tree: SceneTree = get_tree()
		if tree == null:
			_stop_p1_voice()
			return false
		await tree.process_frame
		if not is_inside_tree() or expected_session != _session_id or my_dialogue_token != _dialogue_token or not is_game_active:
			_stop_p1_voice()
			return false
		if _is_phone_ringing:
			_skip_requested = false
			continue
		elapsed += get_process_delta_time()
		if _skip_requested and elapsed >= dialogue_skip_lockout:
			break

	_skip_requested = false
	_stop_p1_voice()
	return is_inside_tree() and expected_session == _session_id and my_dialogue_token == _dialogue_token and is_game_active


func _reset_calm_streaks() -> void:
	_calm_points = 0
	if stress_overlay != null:
		stress_overlay.set_calm_progress(0, calm_points_goal)


func _update_tier1_recovery_streak(charm_delta: float) -> bool:
	if stress_overlay == null or not stress_overlay.can_earn_calm():
		return false

	var gained: int = great_answer_calm_points if charm_delta >= great_answer_charm_min else basic_answer_calm_points
	_calm_points = mini(_calm_points + gained, calm_points_goal)

	if _calm_points >= calm_points_goal:
		_calm_points = 0
		stress_overlay.apply_calm_reward(true)
		_sync_dialog_panic_mode()
		return true
	stress_overlay.set_calm_progress(_calm_points, calm_points_goal)
	return false


func _sync_dialog_panic_mode() -> void:
	var panic_mode: bool = stress_overlay != null and stress_overlay.is_tier3_active()
	dialog_box.set_mouse_click_enabled(not panic_mode)
	dialog_box.set_random_keys_enabled(panic_mode)


func _on_question_timed_out() -> void:
	await _handle_question_timeout(timeout_reaction_text)


func _on_tier0_timed_out() -> void:
	await _handle_question_timeout(tier0_timeout_reaction_text)


func _handle_question_timeout(reaction_text: String) -> void:
	if not is_game_active or _is_in_dialogue_sequence:
		return

	_phone_trigger_token += 1
	_is_in_dialogue_sequence = true
	var was_waiter: bool = _is_waiter_active
	var was_test_waiter: bool = _was_test_waiter_trigger
	if was_waiter:
		_is_waiter_active = false
		_was_test_waiter_trigger = false
		if waiter_event_source != null and waiter_event_source.has_method("exit_waiter"):
			waiter_event_source.call("exit_waiter", false)
		# Compte comme une question de la soirée (Q5, Q10, Q15, Q20), sauf en clic de test manuel
		if not was_test_waiter:
			_questions_answered += 1
	else:
		_questions_answered += 1

	_reset_calm_streaks()
	var current_session: int = _session_id

	if timeout_charm_penalty != 0.0:
		charm_hud.add_charm(timeout_charm_penalty)
	charm_hud.add_red_flag(1)

	var ok: bool = await _play_dialogue_line(reaction_text, "annoyed", current_session, false)
	if not ok:
		return

	if _check_end_conditions(true):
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
		return str(by_hearts[str(hearts_left)])
	return "GREEN FLAG ULTIME (%d/%d cœurs) ! Tu as son numéro !" % [hearts_left, charm_hud.max_red_flags]


func _get_gameover_message(key: String, fallback: String) -> String:
	return str(_endings_data.get(key, fallback))


func _check_end_conditions(include_max_questions: bool = true) -> bool:
	if charm_hud.charm >= charm_hud.max_charm:
		date_mood_changed.emit("Doki")
		_end_game(true, _get_victory_message(), "victory")
		return true
	if charm_hud.red_flags >= charm_hud.max_red_flags:
		date_mood_changed.emit("disgusted")
		_end_game(false, _get_gameover_message("gameover_red_flags", "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes..."), "gameover_red_flags")
		return true
	if charm_hud.charm <= 0.0:
		date_mood_changed.emit("Sad")
		_end_game(false, _get_gameover_message("gameover_charm_zero", "GAME OVER — 0% de Charme ! Date catastrophique..."), "gameover_charm_zero")
		return true
	if include_max_questions and max_questions > 0 and _questions_answered >= max_questions:
		date_mood_changed.emit("Sheepish")
		_end_game(false, _get_gameover_message("gameover_friendzone", "FIN DE LA SOIRÉE — Le serveur apporte l'addition... « C'était sympa ! On reste amis, hein ? »"), "gameover_friendzone")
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
	if prev_rf < 3 and charm_hud.red_flags >= 3 and not _is_in_dialogue_sequence:
		dialog_box.set_locked(true)
		call_deferred("_spawn_thoughts_for_current_question", _session_id)


func _on_red_flags_changed(current_red_flags: int, _max_red_flags: int) -> void:
	if current_red_flags > _last_red_flags:
		_trigger_red_flag_audio_stun()
	_last_red_flags = current_red_flags
	if stress_overlay != null:
		stress_overlay.set_red_flags(current_red_flags)
	_sync_dialog_panic_mode()


func _exit_tree() -> void:
	_stop_all_sfx_and_voice()
	_reset_music_stun_filter()


func _setup_audio_players() -> void:
	if good_answer_sfx == null:
		good_answer_sfx = load(DEFAULT_GOOD_ANSWER_SFX) as AudioStream
	if neutral_answer_sfx == null:
		neutral_answer_sfx = load(DEFAULT_NEUTRAL_ANSWER_SFX) as AudioStream
	if smirk_sfx == null:
		smirk_sfx = load(DEFAULT_SMIRK_SFX) as AudioStream
	if win_sfx == null:
		win_sfx = load(DEFAULT_WIN_SFX) as AudioStream
	if lose_sfx == null:
		lose_sfx = load(DEFAULT_LOSE_SFX) as AudioStream
	if voice_streams.is_empty():
		for path in DEFAULT_VOICE_STREAMS:
			var stream := load(path) as AudioStream
			if stream != null:
				voice_streams.append(stream)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "AnswerSFXPlayer"
	_sfx_player.bus = &"Master"
	_sfx_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_sfx_player)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "P1VoicePlayer"
	_voice_player.bus = &"Master"
	_voice_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_voice_player)

	_end_audio_player = AudioStreamPlayer.new()
	_end_audio_player.name = "EndGameSFXPlayer"
	_end_audio_player.bus = &"Master"
	_end_audio_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_end_audio_player)


func _play_sfx(stream: AudioStream, volume_db: float) -> void:
	if _sfx_player == null or stream == null:
		return
	_sfx_player.stop()
	_sfx_player.stream = stream
	_sfx_player.volume_db = volume_db
	_sfx_player.pitch_scale = 1.0
	_sfx_player.play(0.0)


func _is_narrator_line(text: String) -> bool:
	var t: String = text.strip_edges()
	if t.is_empty():
		return true
	if t.begins_with("Elle ") or t.contains(" Elle "):
		return true
	for prefix in ["Un serveur", "Le serveur", "Petit silence", "La musique"]:
		if t.begins_with(prefix):
			return true
	return false


func _play_p1_voice(text: String, is_waiter: bool = false) -> void:
	if _voice_player == null or not is_game_active or _is_phone_ringing or get_tree().paused:
		return
	if voice_streams.is_empty() or _is_narrator_line(text):
		_stop_p1_voice()
		return

	var stream: AudioStream = voice_streams[randi() % voice_streams.size()]
	if stream == null:
		return

	_voice_play_id += 1
	var my_id: int = _voice_play_id
	if _voice_fade_tween != null and _voice_fade_tween.is_valid():
		_voice_fade_tween.kill()

	var speak_duration: float = clampf(
		0.45 + float(text.length()) * 0.024,
		voice_min_duration,
		voice_max_duration
	)
	var stream_len: float = stream.get_length()
	var max_offset: float = maxf(0.0, stream_len - speak_duration - 0.5)
	var start_pos: float = randf_range(0.0, max_offset) if max_offset > 0.1 else 0.0

	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.volume_db = voice_volume_db
	_voice_player.pitch_scale = randf_range(0.80, 0.88) if is_waiter else randf_range(0.96, 1.05)
	_voice_player.play(start_pos)

	_schedule_voice_stop(my_id, speak_duration)


func _schedule_voice_stop(expected_id: int, duration: float) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(duration, false).timeout
	if not is_inside_tree() or expected_id != _voice_play_id or _voice_player == null or not _voice_player.playing:
		return
	_voice_fade_tween = create_tween()
	_voice_fade_tween.tween_property(_voice_player, "volume_db", -45.0, 0.14) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_voice_fade_tween.tween_callback(func() -> void:
		if expected_id == _voice_play_id and _voice_player != null:
			_voice_player.stop()
	)


func _stop_p1_voice() -> void:
	_voice_play_id += 1
	if _voice_fade_tween != null and _voice_fade_tween.is_valid():
		_voice_fade_tween.kill()
	if _voice_player != null:
		_voice_player.stream_paused = false
		if _voice_player.playing:
			_voice_player.stop()


func _on_pause_toggled(is_paused: bool) -> void:
	if is_paused:
		_stop_p1_voice()
	if _sfx_player != null:
		_sfx_player.stream_paused = is_paused


func _stop_all_sfx_and_voice() -> void:
	_stop_p1_voice()
	if _sfx_player != null and _sfx_player.playing:
		_sfx_player.stop()
	if _end_audio_player != null and _end_audio_player.playing:
		_end_audio_player.stop()


func _play_end_game_sound(won: bool) -> void:
	_stop_p1_voice()
	if _sfx_player != null and _sfx_player.playing:
		_sfx_player.stop()
	if charm_hud != null and charm_hud.has_method("stop_stun_audio"):
		charm_hud.stop_stun_audio(0.28)

	# Baisse doucement la musique de fond pour laisser respirer le jingle de fin
	if background_music != null:
		if _stun_audio_tween != null and _stun_audio_tween.is_valid():
			_stun_audio_tween.kill()
		_stun_pitch_mult = 1.0
		_stun_audio_tween = create_tween()
		_stun_audio_tween.tween_property(background_music, "volume_db", _base_music_volume_db + end_music_duck_db, 0.25) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	var stream: AudioStream = win_sfx if won else lose_sfx
	if _end_audio_player != null and stream != null:
		_end_audio_player.stop()
		_end_audio_player.stream = stream
		_end_audio_player.volume_db = win_sfx_volume_db if won else lose_sfx_volume_db
		_end_audio_player.pitch_scale = 1.0
		_end_audio_player.play(0.0)


func _reset_music_stun_filter() -> void:
	if _stun_audio_tween != null and _stun_audio_tween.is_valid():
		_stun_audio_tween.kill()
	_stun_pitch_mult = 1.0
	_detune_time = 0.0
	_current_detune_amp = 0.0
	_current_detune_drift = 0.0
	if background_music != null:
		background_music.volume_db = _base_music_volume_db
		background_music.pitch_scale = _base_music_pitch


func _trigger_red_flag_audio_stun() -> void:
	if background_music == null:
		return
	if _stun_audio_tween != null and _stun_audio_tween.is_valid():
		_stun_audio_tween.kill()

	var ducked_db: float = _base_music_volume_db + stun_music_duck_db
	var stunned_pitch: float = clampf(stun_music_pitch, 0.35, 1.0)

	_stun_audio_tween = create_tween()
	# Attaque instantanée : la musique chute en volume et ralentit (effet sonné/étourdi)
	_stun_audio_tween.tween_property(background_music, "volume_db", ducked_db, 0.08) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_stun_audio_tween.parallel().tween_property(self, "_stun_pitch_mult", stunned_pitch, 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Maintien pendant que le son de flashbang résonne clairement
	_stun_audio_tween.tween_interval(stun_hold_duration)
	# Retour lent et progressif à la musique (avec le désaccordage du nouveau palier Red Flag)
	_stun_audio_tween.tween_property(background_music, "volume_db", _base_music_volume_db, stun_recover_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_stun_audio_tween.parallel().tween_property(self, "_stun_pitch_mult", 1.0, stun_recover_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _end_game(won: bool, message: String, end_type: String = "") -> void:
	_phone_trigger_token += 1
	_dialogue_token += 1
	is_game_active = false
	_is_in_dialogue_sequence = false
	_is_waiter_active = false
	_was_test_waiter_trigger = false
	_play_end_game_sound(won)
	if phone_event_source != null and phone_event_source.has_method("_stop_phone_event"):
		phone_event_source.call("_stop_phone_event")
	if waiter_event_source != null and waiter_event_source.has_method("exit_waiter"):
		waiter_event_source.call("exit_waiter", true)
	if stress_overlay != null:
		stress_overlay.stop_question_timer()
		stress_overlay.set_paused(true)
	if pause_menu != null:
		pause_menu.set_pause_enabled(false)
	if end_screen != null:
		dialog_box.visible = false
		var hearts_left: int = clampi(charm_hud.max_red_flags - charm_hud.red_flags, 0, charm_hud.max_red_flags)
		end_screen.show_result(
			won,
			message,
			hearts_left,
			charm_hud.max_red_flags,
			int(round(charm_hud.charm)),
			_questions_answered,
			max_questions,
			end_type
		)
	else:
		dialog_box.display_dialogue_line(message, false)
	game_ended.emit(won)


func _maybe_schedule_phone_qte(expected_session: int) -> void:
	if phone_event_source == null or not phone_event_source.has_method("start_phone_qte"):
		return
	if _is_phone_ringing or _is_waiter_active:
		return

	_questions_since_last_phone += 1
	if _questions_since_last_phone < phone_qte_min_questions_between:
		return

	if randf() >= phone_qte_chance:
		return

	_phone_trigger_token += 1
	var my_token: int = _phone_trigger_token
	var delay: float = randf_range(phone_qte_min_delay, maxf(phone_qte_min_delay, phone_qte_max_delay))
	_trigger_phone_after_delay(expected_session, my_token, delay)


func _trigger_phone_after_delay(expected_session: int, expected_token: int, delay: float) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(delay).timeout
	if not is_inside_tree():
		return
	if expected_session != _session_id or expected_token != _phone_trigger_token:
		return
	if not is_game_active or _is_in_dialogue_sequence or _is_phone_ringing or _is_waiter_active:
		return
	_questions_since_last_phone = 0
	if phone_event_source != null and phone_event_source.has_method("start_phone_qte"):
		phone_event_source.call("start_phone_qte")


func _on_phone_event_toggled(is_active: bool) -> void:
	_is_phone_ringing = is_active
	if is_active:
		_stop_p1_voice()
	if dialog_box != null:
		dialog_box.visible = not is_active
	if stress_overlay != null:
		stress_overlay.set_paused(is_active)
		if not is_active and is_game_active and not _is_in_dialogue_sequence and stress_overlay.is_tier1_active():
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
	date_mood_changed.emit("annoyed")
	if _check_end_conditions():
		return
	if stress_overlay != null and not _is_in_dialogue_sequence and stress_overlay.is_tier1_active() and not stress_overlay.is_timer_running():
		stress_overlay.start_question_timer()
	if prev_rf < 3 and charm_hud.red_flags >= 3 and not _is_in_dialogue_sequence:
		dialog_box.set_locked(true)
		call_deferred("_spawn_thoughts_for_current_question", _session_id)
