class_name DialogueBox
extends Control
## Boîte de dialogue modulaire : affiche une question et 3 cartes de réponses cliquables.

signal choice_selected(choice_index: int, choice_data: Dictionary)

@export var key_labels: Array[String] = ["A", "Z", "E"]
@export var test_on_ready: bool = true 

@onready var question_label: Label = %QuestionLabel
@onready var cards: Array[Button] = [%Card1, %Card2, %Card3]

var _current_choices: Array[Dictionary] = []
var _mouse_click_enabled: bool = true
var _is_locked: bool = false


func _ready() -> void:
	for i in range(cards.size()):
		cards[i].pressed.connect(_on_card_pressed.bind(i))

	# Test rapide quand on lance la scène DialogueBox seule (F6)
	if test_on_ready and get_tree().current_scene == self:
		_run_standalone_test()


## Affiche une question et remplit les cartes de réponses dessous.
func display_question(question_text: String, choices: Array) -> void:
	question_label.text = question_text
	_current_choices.clear()
	_is_locked = false

	for i in range(cards.size()):
		if i < choices.size() and choices[i] is Dictionary:
			var choice_data: Dictionary = choices[i]
			_current_choices.append(choice_data)

			var prefix: String = "[%s] " % key_labels[i] if i < key_labels.size() else ""
			cards[i].text = prefix + str(choice_data.get("text", "..."))
			cards[i].visible = true
			cards[i].disabled = false
		else:
			cards[i].visible = false


## Affiche un texte simple (ex: réaction de P1) et masque/verrouille les cartes.
func display_reaction(reaction_text: String) -> void:
	question_label.text = reaction_text
	set_locked(true)


## Verrouille/déverrouille toutes les interactions (pendant une réaction ou un QTE).
func set_locked(locked: bool) -> void:
	_is_locked = locked
	for card in cards:
		card.disabled = locked


## Active/désactive le clic souris sur les cartes (prêt pour le palier 3 Red Flags).
func set_mouse_click_enabled(enabled: bool) -> void:
	_mouse_click_enabled = enabled


func _on_card_pressed(index: int) -> void:
	if _is_locked or not _mouse_click_enabled:
		return
	_select_choice(index)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _is_locked or _current_choices.is_empty():
		return

	var actions: Array[String] = ["choice_1", "choice_2", "choice_3"]
	for i in range(actions.size()):
		if InputMap.has_action(actions[i]) and event.is_action_pressed(actions[i]):
			_select_choice(i)
			get_viewport().set_input_as_handled()
			return


func _select_choice(index: int) -> void:
	if index < 0 or index >= _current_choices.size():
		return

	set_locked(true)
	choice_selected.emit(index, _current_choices[index])


# --- Test autonome (uniquement si on lance cette scène seule avec F6) ---
func _run_standalone_test() -> void:
	choice_selected.connect(func(idx: int, data: Dictionary) -> void:
		print("Carte choisie #%d : %s" % [idx + 1, data.get("text", "")])
		display_reaction("Tu as cliqué sur la carte %d !" % (idx + 1))
	)

	display_question(
		"Alors, tu fais quoi de tes week-ends en général ?",
		[
			{ "text": "Je cuisine des plats maison et je fais de la rando." },
			{ "text": "Séries sous un plaid, tranquille." },
			{ "text": "Je classe mes ex dans un Excel par niveau de toxicité." },
		]
	)
