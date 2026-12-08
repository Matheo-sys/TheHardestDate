class_name DialogueBox
extends Control
## Boîte de dialogue modulaire : affiche une question et 3 cartes de réponses cliquables.
## Supporte aussi le mode panique (Palier 3) : clic désactivé + touches clavier aléatoires à chaque question.

signal choice_selected(choice_index: int, choice_data: Dictionary)

# Pool de touches faciles d'accès (zéro conflit avec ESPACE=tel, SHIFT=sueur, T=test tel, R=reset)
const RANDOM_KEY_POOL: Array[Dictionary] = [
	{ "label": "A", "keycode": KEY_A },
	{ "label": "Z", "keycode": KEY_Z },
	{ "label": "E", "keycode": KEY_E },
	{ "label": "Q", "keycode": KEY_Q },
	{ "label": "S", "keycode": KEY_S },
	{ "label": "D", "keycode": KEY_D },
	{ "label": "F", "keycode": KEY_F },
	{ "label": "G", "keycode": KEY_G },
	{ "label": "W", "keycode": KEY_W },
	{ "label": "X", "keycode": KEY_X },
	{ "label": "C", "keycode": KEY_C },
	{ "label": "V", "keycode": KEY_V },
]

@export var key_labels: Array[String] = ["A", "Z", "E"]
@export var test_on_ready: bool = true

@onready var question_label: Label = %QuestionLabel
@onready var cards: Array[Button] = [%Card1, %Card2, %Card3]

var _current_choices: Array[Dictionary] = []
var _mouse_click_enabled: bool = true
var _random_keys_enabled: bool = false
var _active_key_bindings: Array[Dictionary] = []
var _is_locked: bool = false


func _ready() -> void:
	for i in range(cards.size()):
		cards[i].focus_mode = Control.FOCUS_NONE
		cards[i].pressed.connect(_on_card_pressed.bind(i))

	# Test rapide quand on lance la scène DialogueBox seule (F6 / Cmd+B)
	if test_on_ready and get_tree().current_scene == self:
		_run_standalone_test()


## Affiche une question et remplit les cartes de réponses dessous.
func display_question(question_text: String, choices: Array) -> void:
	question_label.text = question_text
	_current_choices.clear()
	_is_locked = false

	if _random_keys_enabled:
		_roll_random_key_bindings()
	else:
		_active_key_bindings.clear()

	for i in range(cards.size()):
		if i < choices.size() and choices[i] is Dictionary:
			var choice_data: Dictionary = choices[i]
			_current_choices.append(choice_data)

			var key_label: String = _get_key_label_for_card(i)
			var prefix: String = "[%s] " % key_label if not key_label.is_empty() else ""
			cards[i].text = prefix + str(choice_data.get("text", "..."))
			cards[i].visible = true
			cards[i].disabled = false
		else:
			cards[i].visible = false


## Affiche un texte simple (ex: réaction de P1) et verrouille les cartes.
func display_reaction(reaction_text: String) -> void:
	question_label.text = reaction_text
	set_locked(true)


## Verrouille/déverrouille toutes les interactions (pendant une réaction, un QTE ou des pensées intrusives).
func set_locked(locked: bool) -> void:
	_is_locked = locked
	for card in cards:
		card.disabled = locked


## Active/désactive le clic souris sur les cartes (désactivé au Palier 3).
func set_mouse_click_enabled(enabled: bool) -> void:
	_mouse_click_enabled = enabled
	for card in cards:
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_FORBIDDEN


## Active/désactive le changement aléatoire des touches clavier à chaque question (Palier 3).
func set_random_keys_enabled(enabled: bool) -> void:
	_random_keys_enabled = enabled
	if not enabled:
		_active_key_bindings.clear()


## Retourne les rectangles écran des cartes visibles (pour placer les bulles de pensées pile dessus).
func get_cards_global_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for card in cards:
		if card.visible:
			rects.append(card.get_global_rect())
	return rects


func _roll_random_key_bindings() -> void:
	var pool: Array[Dictionary] = RANDOM_KEY_POOL.duplicate(true)
	pool.shuffle()
	_active_key_bindings.clear()
	for i in range(cards.size()):
		if i < pool.size():
			_active_key_bindings.append(pool[i])


func _get_key_label_for_card(index: int) -> String:
	if _random_keys_enabled and index < _active_key_bindings.size():
		return str(_active_key_bindings[index].get("label", ""))
	if index < key_labels.size():
		return key_labels[index]
	return ""


func _on_card_pressed(index: int) -> void:
	if _is_locked or not _mouse_click_enabled:
		return
	_select_choice(index)


func _unhandled_input(event: InputEvent) -> void:
	if _is_locked or not visible or _current_choices.is_empty():
		return

	# Mode Palier 3 : écoute les 3 touches dynamiques tirées pour cette question
	if _random_keys_enabled and not _active_key_bindings.is_empty():
		if event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.pressed and not key_event.echo:
				for i in range(mini(_active_key_bindings.size(), _current_choices.size())):
					var expected_code: int = int(_active_key_bindings[i].get("keycode", KEY_NONE))
					if key_event.key_label == expected_code or key_event.keycode == expected_code:
						_select_choice(i)
						get_viewport().set_input_as_handled()
						return
		return

	# Mode normal : actions Input Map (A, Z, E)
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
