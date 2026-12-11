class_name DialogueBox
extends Control
## Boîte de dialogue modulaire :
## - Mode Question : affiche la question + les 3 cartes de réponses dessous.
## - Mode Dialogue (intro, réaction, transition, fin) : masque les cartes et n'affiche que le texte.
## - Supporte le mode panique (Palier 3) : clic désactivé sur les cartes + touches clavier aléatoires.

signal choice_selected(choice_index: int, choice_data: Dictionary)
signal advance_requested

# Pool de touches faciles d'accès (zéro conflit avec ESPACE=tel/pensées, SHIFT=sueur, T=test tel, R=reset)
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
@onready var cards_container: Control = %CardsContainer
@onready var cards: Array[Button] = [%Card1, %Card2, %Card3]

var _current_choices: Array[Dictionary] = []
var _mouse_click_enabled: bool = true
var _random_keys_enabled: bool = false
var _active_key_bindings: Array[Dictionary] = []
var _is_locked: bool = false
var _dialogue_only_mode: bool = false
var _can_skip_dialogue: bool = false
var _text_tween: Tween = null
var _card_tweens: Array[Tween] = []


func _ready() -> void:
	_card_tweens.resize(cards.size())
	for i in range(cards.size()):
		var card: Button = cards[i]
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(_on_card_pressed.bind(i))
		card.resized.connect(func() -> void:
			card.pivot_offset = card.size * 0.5
		)
		card.mouse_entered.connect(_on_card_hover.bind(i, true))
		card.mouse_exited.connect(_on_card_hover.bind(i, false))

	# Test rapide quand on lance la scène DialogueBox seule (F6 / Cmd+B)
	if test_on_ready and get_tree().current_scene == self:
		_run_standalone_test()


## Affiche une question et réaffiche les 3 cartes de réponses dessous.
func display_question(question_text: String, choices: Array) -> void:
	_dialogue_only_mode = false
	_can_skip_dialogue = false
	question_label.text = question_text
	_animate_question_text(question_text)
	_current_choices.clear()
	_is_locked = false
	cards_container.visible = true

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
			_animate_card_enter(i)
		else:
			cards[i].visible = false


## Affiche un dialogue sans carte de réponse (intro, réaction de P1, transition, fin de partie).
func display_dialogue_line(text: String, allow_skip: bool = true) -> void:
	_dialogue_only_mode = true
	_can_skip_dialogue = allow_skip
	question_label.text = text
	_animate_question_text(text)
	cards_container.visible = false
	set_locked(true)


## Alias rétrocompatible pour afficher une réaction / fin de partie sans cartes.
func display_reaction(reaction_text: String) -> void:
	display_dialogue_line(reaction_text, true)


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
	if not cards_container.visible:
		return rects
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
	if _is_locked or _dialogue_only_mode or not _mouse_click_enabled:
		return
	_select_choice(index)


func _animate_question_text(text: String) -> void:
	if _text_tween != null and _text_tween.is_valid():
		_text_tween.kill()
	if text.is_empty():
		question_label.visible_ratio = 1.0
		return
	question_label.visible_ratio = 0.0
	var dur: float = clampf(float(text.length()) * 0.006, 0.14, 0.34)
	_text_tween = create_tween()
	_text_tween.tween_property(question_label, "visible_ratio", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _animate_card_enter(index: int) -> void:
	if index < 0 or index >= cards.size():
		return
	var card: Button = cards[index]
	if _card_tweens[index] != null and _card_tweens[index].is_valid():
		_card_tweens[index].kill()
	card.pivot_offset = card.size * 0.5
	card.modulate.a = 0.0
	card.scale = Vector2(0.95, 0.95)
	var tw: Tween = create_tween()
	_card_tweens[index] = tw
	if index > 0:
		tw.tween_interval(float(index) * 0.04)
	tw.tween_property(card, "modulate:a", 1.0, 0.15).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_card_hover(index: int, hovered: bool) -> void:
	if index < 0 or index >= cards.size():
		return
	var card: Button = cards[index]
	if hovered and (_is_locked or not _mouse_click_enabled or _dialogue_only_mode):
		return
	if _card_tweens[index] != null and _card_tweens[index].is_valid():
		_card_tweens[index].kill()
	card.pivot_offset = card.size * 0.5
	card.modulate.a = 1.0
	var target_scale: Vector2 = Vector2(1.03, 1.03) if hovered else Vector2.ONE
	var tw: Tween = create_tween()
	_card_tweens[index] = tw
	tw.tween_property(card, "scale", target_scale, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	# En mode dialogue sans cartes : clic gauche ou Entrée permet de passer à la ligne suivante
	if _dialogue_only_mode:
		if not _can_skip_dialogue:
			return
		if event is InputEventMouseButton:
			var mouse_btn := event as InputEventMouseButton
			if mouse_btn.pressed and mouse_btn.button_index == MOUSE_BUTTON_LEFT:
				advance_requested.emit()
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventKey:
			var key_ev := event as InputEventKey
			if key_ev.pressed and not key_ev.echo and (key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER):
				advance_requested.emit()
				get_viewport().set_input_as_handled()
				return
		return

	if _is_locked or _current_choices.is_empty():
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
