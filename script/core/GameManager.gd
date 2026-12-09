#class_name GameManager
#extends Node3D
### Chef d'orchestre : relie DialogueManager, DialogBox et CharmUHD.
#
#signal date_mood_changed(mood: String)
#signal game_ended(won: bool)
#
#@export var reaction_delay: float = 0.9
#
#@onready var dialogue_manager: DialogueManager = %DialogueManager
#@onready var charm_hud: CharmHUD = %CharmUHD
#@onready var dialog_box: DialogueBox = %DialogBox
#@onready var phone_event_source: Node = _find_phone_event_source()
#
#var is_game_active: bool = false
#var _session_id: int = 0
#
#
#func _ready() -> void:
	#dialog_box.choice_selected.connect(_on_choice_selected)
	#if phone_event_source != null:
		#if phone_event_source.has_signal("phone_event_toggled"):
			#phone_event_source.connect("phone_event_toggled", _on_phone_event_toggled)
		#if phone_event_source.has_signal("phone_qte_completed"):
			#phone_event_source.connect("phone_qte_completed", _on_phone_qte_completed)
	#start_game()
#
#
#func _find_phone_event_source() -> Node:
	#var pc: Node = get_node_or_null("PlayerCamera")
	#if pc != null:
		#return pc
	#return get_node_or_null("PhoneEvent")
#
#
#func start_game() -> void:
	#_session_id += 1
	#is_game_active = true
	#charm_hud.reset()
	#dialogue_manager.reset_deck()
	#date_mood_changed.emit("neutral")
	#_show_next_question()
#
#
#func _show_next_question() -> void:
	#var question: Dictionary = dialogue_manager.get_next_question()
	#if question.is_empty():
		#dialog_box.display_reaction("Aucune question trouvée dans res://data/questions.json !")
		#return
#
	#var choices: Array = question.get("choices", []).duplicate(true)
	#choices.shuffle()
	#dialog_box.display_question(str(question.get("text", "")), choices)
#
#
#func _on_choice_selected(_choice_index: int, choice_data: Dictionary) -> void:
	#if not is_game_active:
		#return
#
	#var current_session: int = _session_id
	#var charm_delta: float = float(choice_data.get("charm_delta", 0))
	#var red_flag_delta: int = int(choice_data.get("red_flag_delta", 0))
	#var mood: String = str(choice_data.get("mood", "neutral"))
	#var reaction: String = str(choice_data.get("reaction", ""))
#
	## Applique les effets sur la jauge de charme et les cœurs Red Flags
	#if charm_delta != 0.0:
		#charm_hud.add_charm(charm_delta)
	#if red_flag_delta > 0:
		#charm_hud.add_red_flag(red_flag_delta)
#
	#date_mood_changed.emit(mood)
	#if not reaction.is_empty():
		#dialog_box.display_reaction(reaction)
#
	## Laisse le temps de lire la réaction + voir la barre et le cœur s'animer
	#await get_tree().create_timer(reaction_delay).timeout
	#if current_session != _session_id or not is_game_active:
		#return
#
	## Vérifie Victoire / Défaite
	#if charm_hud.charm >= charm_hud.max_charm:
		#_end_game(true, "GREEN FLAG ULTIME ! Tu as son numéro ! (Appuie sur R pour rejouer)")
		#return
	#if charm_hud.red_flags >= charm_hud.max_red_flags:
		#_end_game(false, "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes... (R pour rejouer)")
		#return
	#if charm_hud.charm <= 0.0:
		#_end_game(false, "GAME OVER — 0% de Charme ! Date catastrophique... (R pour rejouer)")
		#return
#
	#_show_next_question()
#
#
#func _end_game(won: bool, message: String) -> void:
	#is_game_active = false
	#dialog_box.display_reaction(message)
	#game_ended.emit(won)
#
#
#func _on_phone_event_toggled(is_active: bool) -> void:
	#if dialog_box != null:
		#dialog_box.visible = not is_active
#
#
#func _on_phone_qte_completed(success: bool) -> void:
	#if not is_game_active or success:
		#return
	#charm_hud.add_red_flag(1)
	#if charm_hud.red_flags >= charm_hud.max_red_flags:
		#_end_game(false, "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes... (R pour rejouer)")
#
#
#func _unhandled_input(event: InputEvent) -> void:
	## Touche R pour relancer rapidement une partie pendant les tests
	#if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		#start_game()

class_name GameManager
extends Node3D
## Chef d'orchestre : relie DialogueManager, DialogBox, CharmUHD et Sprite3D (P1).

signal date_mood_changed(mood: String)
signal game_ended(won: bool)

@export var reaction_delay: float = 0.9

@onready var dialogue_manager: DialogueManager = %DialogueManager
@onready var charm_hud: CharmHUD = %CharmUHD
@onready var dialog_box: DialogueBox = %DialogBox
@onready var p1_sprite: Sprite3D = $Sprite3D # <-- 1. Référence vers votre Sprite3D
@onready var phone_event_source: Node = _find_phone_event_source()

var is_game_active: bool = false
var _session_id: int = 0


func _ready() -> void:
	dialog_box.choice_selected.connect(_on_choice_selected)
	date_mood_changed.connect(p1_sprite.changer_etat) # <-- 2. Relie le signal au changement de PNG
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
	charm_hud.reset()
	dialogue_manager.reset_deck()
	date_mood_changed.emit("neutral")
	_show_next_question()


func _show_next_question() -> void:
	var question: Dictionary = dialogue_manager.get_next_question()
	if question.is_empty():
		dialog_box.display_reaction("Aucune question trouvée dans res://data/questions.json !")
		return

	# Remet P1 sur Neutral (ou Angry dès 1 Red Flag) avant d'afficher la nouvelle question
	if charm_hud.red_flags >= 1:
		date_mood_changed.emit("annoyed")
	else:
		date_mood_changed.emit("neutral")

	var choices: Array = question.get("choices", []).duplicate(true)
	choices.shuffle()
	dialog_box.display_question(str(question.get("text", "")), choices)


func _on_choice_selected(_choice_index: int, choice_data: Dictionary) -> void:
	if not is_game_active:
		return

	var current_session: int = _session_id
	var charm_delta: float = float(choice_data.get("charm_delta", 0))
	var red_flag_delta: int = int(choice_data.get("red_flag_delta", 0))
	var mood: String = str(choice_data.get("mood", "neutral"))
	var reaction: String = str(choice_data.get("reaction", ""))

	# Applique les effets sur la jauge de charme et les cœurs Red Flags
	if charm_delta != 0.0:
		charm_hud.add_charm(charm_delta)
	if red_flag_delta > 0:
		charm_hud.add_red_flag(red_flag_delta)

	date_mood_changed.emit(mood)
	if not reaction.is_empty():
		dialog_box.display_reaction(reaction)

	# Laisse le temps de lire la réaction + voir la barre et le cœur s'animer
	await get_tree().create_timer(reaction_delay).timeout
	if current_session != _session_id or not is_game_active:
		return

	# Vérifie Victoire / Défaite avec le visage correspondant
	if charm_hud.charm >= charm_hud.max_charm:
		date_mood_changed.emit("Doki")
		_end_game(true, "GREEN FLAG ULTIME ! Tu as son numéro ! (Appuie sur R pour rejouer)")
		return
	if charm_hud.red_flags >= charm_hud.max_red_flags:
		date_mood_changed.emit("disgusted")
		_end_game(false, "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes... (R pour rejouer)")
		return
	if charm_hud.charm <= 0.0:
		date_mood_changed.emit("Sad")
		_end_game(false, "GAME OVER — 0% de Charme ! Date catastrophique... (R pour rejouer)")
		return

	_show_next_question()


func _end_game(won: bool, message: String) -> void:
	is_game_active = false
	dialog_box.display_reaction(message)
	game_ended.emit(won)


func _on_phone_event_toggled(is_active: bool) -> void:
	if dialog_box != null:
		dialog_box.visible = not is_active


func _on_phone_qte_completed(success: bool) -> void:
	if not is_game_active or success:
		return
	charm_hud.add_red_flag(1)
	date_mood_changed.emit("annoyed")
	if charm_hud.red_flags >= charm_hud.max_red_flags:
		date_mood_changed.emit("disgusted")
		_end_game(false, "GAME OVER — 4 Red Flags ! Elle a fui par les toilettes... (R pour rejouer)")


func _unhandled_input(event: InputEvent) -> void:
	# Touche R pour relancer rapidement une partie pendant les tests
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		start_game()
