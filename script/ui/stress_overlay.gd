class_name StressOverlay
extends Control
## Gère les effets de stress cumulatifs par palier de Red Flags.
## - Palier 1 (1+ RF) : Timer de question + Distorsion focale (FOV + shader lentille), apaisable par bonne série.
## - Palier 2 (2+ RF) : Camera Shake + Vision tunnel + Gouttes de sueur à essuyer avec [SHIFT] (délai caché -> +1 RF).
## - Palier 3 (3 RF)  : Bulles de pensées intrusives cliquables devant les réponses + mode panique clavier.

signal question_timed_out
signal tier0_timed_out
signal sweat_wiped
signal sweat_failed
signal all_thoughts_cleared

const NORMAL_TEXT_COLOR := Color(0.24, 0.15, 0.09, 1.0)
const URGENT_TEXT_COLOR := Color(0.75, 0.12, 0.12, 1.0)
const CALM_TEXT_COLOR := Color(0.16, 0.52, 0.24, 1.0)
const NORMAL_BAR_COLOR := Color(0.85, 0.48, 0.18, 1.0)
const URGENT_BAR_COLOR := Color(0.86, 0.16, 0.16, 1.0)

const FALLBACK_THOUGHTS: Array[String] = [
	"Elle trouve que je transpire ?",
	"Dis surtout pas un truc débile...",
	"J'ai de la salade entre les dents ?",
	"Elle va partir aux toilettes...",
]

@export_group("Palier 0 — Timer caché")
@export var tier0_hidden_time_limit: float = 20.0

@export_group("Palier 1 — Timer & Distorsion focale")
@export var question_time_limit: float = 9.0
@export var urgent_threshold: float = 3.0
@export var max_focal_fov_delta: float = -6.0
@export var focal_breathing_amplitude: float = 0.9
@export var focal_breathing_speed: float = 3.4

@export_group("Palier 2 — Shake, Vision tunnel & Sueur")
@export var shake_tier2: float = 0.0085
@export var shake_tier3: float = 0.015
@export var tunnel_tier2: float = 0.58
@export var tunnel_tier3: float = 0.85
@export var sweat_first_delay: float = 1.5
@export var sweat_interval: float = 6.0
@export var sweat_max_duration: float = 5.5
@export var sweat_fail_message: String = "Euh... tu transpires beaucoup, essuie-toi la prochaine fois..."
@export var sweat_buildup_speed: float = 0.65
@export var sweat_wipe_presses: int = 3

@export_group("Palier 3 — Pensées intrusives & Panique")
@export_file("*.json") var thoughts_file_path: String = "res://data/thoughts.json"
@export var thought_bubble_texture: Texture2D
@export var thoughts_per_question: int = 3
@export var calmed_thoughts_every_n_questions: int = 2
@export var tier3_extra_time: float = 2.5

@onready var focal_distortion_rect: ColorRect = %FocalDistortionRect
@onready var sweat_drops_layer: SweatDropsLayer = %SweatDropsLayer
@onready var thoughts_layer: Control = %ThoughtsLayer
@onready var timer_panel: PanelContainer = %TimerPanel
@onready var timer_label: Label = %TimerLabel
@onready var timer_bar: ProgressBar = %TimerBar
@onready var sweat_prompt_panel: PanelContainer = %SweatPromptPanel
@onready var sweat_prompt_label: Label = %SweatPromptLabel
@onready var panic_hint_panel: PanelContainer = %PanicHintPanel
@onready var panic_hint_label: Label = %PanicHintLabel

var head_node: Node = null

var _red_flags: int = 0
var _stress_level: int = 0
var _showing_calm_banner: bool = false
var _calm_banner_id: int = 0
var _streak_hint: String = ""

var _active_time_limit: float = 9.0
var _time_left: float = 0.0
var _timer_running: bool = false
var _tier0_time_left: float = 20.0
var _tier0_timer_running: bool = false
var _question_active: bool = false
var _is_paused: bool = false
var _pulse_time: float = 0.0

var _current_distortion: float = 0.0
var _current_fov_offset: float = 0.0
var _current_tunnel: float = 0.0
var _current_shake: float = 0.0
var _current_sweat: float = 0.0

# État QTE Sueur (Palier 2+)
var _sweat_active: bool = false
var _sweat_cooldown: float = 0.0
var _sweat_elapsed: float = 0.0
var _sweat_target_level: float = 0.0
var _sweat_wipes_done: int = 0
var _showing_sweat_fail_banner: bool = false
var _sweat_banner_id: int = 0

# État Pensées intrusives (Palier 3)
var _all_thoughts: Array[String] = []
var _thought_deck: Array[String] = []
var _active_thoughts: Array[Dictionary] = []
var _tier3_thoughts_calmed: bool = false
var _tier3_question_counter: int = 0

var _bar_fill_style: StyleBoxFlat = null
var _empty_style := StyleBoxEmpty.new()


func _ready() -> void:
	var fill_style := timer_bar.get_theme_stylebox("fill")
	if fill_style is StyleBoxFlat:
		_bar_fill_style = (fill_style as StyleBoxFlat).duplicate()
		timer_bar.add_theme_stylebox_override("fill", _bar_fill_style)
	_load_thoughts()
	reset()


func _load_thoughts() -> void:
	_all_thoughts.clear()
	if FileAccess.file_exists(thoughts_file_path):
		var file := FileAccess.open(thoughts_file_path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if typeof(parsed) == TYPE_DICTIONARY and parsed.has("thoughts"):
			for item in parsed["thoughts"]:
				var text: String = str(item).strip_edges()
				if not text.is_empty():
					_all_thoughts.append(text)
	if _all_thoughts.is_empty():
		_all_thoughts = FALLBACK_THOUGHTS.duplicate()
	_refill_thought_deck()


func _refill_thought_deck() -> void:
	_thought_deck = _all_thoughts.duplicate()
	_thought_deck.shuffle()


func _pop_thought_text() -> String:
	if _thought_deck.is_empty():
		_refill_thought_deck()
	if _thought_deck.is_empty():
		return "Panique..."
	return _thought_deck.pop_front()


func reset() -> void:
	_red_flags = 0
	_stress_level = 0
	_showing_calm_banner = false
	_calm_banner_id += 1
	_streak_hint = ""
	_active_time_limit = question_time_limit
	_time_left = question_time_limit
	_timer_running = false
	_tier0_time_left = tier0_hidden_time_limit
	_tier0_timer_running = false
	_question_active = false
	_is_paused = false
	_pulse_time = 0.0

	_current_distortion = 0.0
	_current_fov_offset = 0.0
	_current_tunnel = 0.0
	_current_shake = 0.0
	_current_sweat = 0.0

	_sweat_active = false
	_sweat_cooldown = sweat_first_delay
	_sweat_elapsed = 0.0
	_sweat_target_level = 0.0
	_sweat_wipes_done = 0
	_showing_sweat_fail_banner = false
	_sweat_banner_id += 1
	_tier3_thoughts_calmed = false
	_tier3_question_counter = 0

	clear_intrusive_thoughts()

	timer_panel.visible = false
	timer_panel.scale = Vector2.ONE
	timer_bar.visible = true
	sweat_prompt_panel.visible = false
	sweat_prompt_panel.scale = Vector2.ONE
	panic_hint_panel.visible = false
	sweat_drops_layer.sweat_intensity = 0.0
	focal_distortion_rect.visible = false

	_apply_screen_shader(0.0, 0.0, 0.0, 0.0)
	_apply_head_stress(0.0, 0.0)


func set_red_flags(count: int) -> void:
	var old_rf: int = _red_flags
	var new_rf: int = maxi(count, 0)
	_red_flags = new_rf

	if new_rf > old_rf:
		_tier3_thoughts_calmed = false
		_tier3_question_counter = 0
		_set_stress_level(new_rf)
		_showing_calm_banner = false
		_streak_hint = ""
	elif new_rf < _stress_level:
		_set_stress_level(new_rf)


func _set_stress_level(new_level: int) -> void:
	var old_level: int = _stress_level
	_stress_level = maxi(new_level, 0)

	if old_level < 2 and _stress_level >= 2:
		_sweat_active = false
		_sweat_cooldown = sweat_first_delay
		_sweat_elapsed = 0.0
		_sweat_target_level = 0.0
		_sweat_wipes_done = 0

	if not is_tier1_active():
		timer_panel.visible = false
		_timer_running = false
	if not is_tier2_active():
		_clear_sweat_state()
	if not is_tier3_active():
		clear_intrusive_thoughts()


## Indique si le joueur peut encore accumuler des points de calme à son palier actuel.
func can_earn_calm() -> bool:
	if _stress_level < 1:
		return false
	if is_tier3_active() and _tier3_thoughts_calmed:
		return false
	return true


## Applique la récompense quand le taux de calme atteint 100 % :
## - Palier 3 : garde la panique mais espace les pensées intrusives (1 question sur N).
## - Paliers 1-2 : baisse le stress actif d'un cran SANS rendre de cœur.
func apply_calm_reward(show_banner: bool = true) -> void:
	if _stress_level < 1:
		return

	_streak_hint = ""
	if is_tier3_active():
		_tier3_thoughts_calmed = true
		_tier3_question_counter = 0
		if show_banner:
			_show_custom_calm_banner("Tu reprends tes esprits ! Pensées 1 question sur %d" % maxi(calmed_thoughts_every_n_questions, 2))
		return

	_set_stress_level(_stress_level - 1)
	if show_banner:
		show_tier_calmed_banner(_stress_level)


## Décide si la prochaine question au Palier 3 doit afficher des pensées intrusives.
func should_spawn_thoughts_for_next_question() -> bool:
	if not is_tier3_active():
		return false
	if not _tier3_thoughts_calmed:
		return true
	_tier3_question_counter += 1
	return (_tier3_question_counter % maxi(calmed_thoughts_every_n_questions, 2)) == 0


func get_stress_level() -> int:
	return _stress_level


## Retourne true si le Palier 1 (timer + distorsion focale) doit être actif.
func is_tier1_active() -> bool:
	return _stress_level >= 1


## Retourne true si le Palier 2 (shake + vision tunnel + sueur) est actif.
func is_tier2_active() -> bool:
	return _stress_level >= 2


## Retourne true si le Palier 3 (pensées intrusives + touches aléatoires) est actif.
func is_tier3_active() -> bool:
	return _stress_level >= 3


func has_active_thoughts() -> bool:
	return not _active_thoughts.is_empty()


## Met à jour l'indicateur de calme unifié (0..goal) affiché sur le timer.
func set_calm_progress(points: int, goal: int) -> void:
	if points <= 0 or goal <= 0:
		_streak_hint = ""
	else:
		var pct: int = clampi(int(round(float(points) / float(goal) * 100.0)), 0, 100)
		_streak_hint = "  | Calme %d%%" % pct


## Affiche un bandeau vert quand le joueur redescend d'un palier de stress (les cœurs restent cassés).
func show_tier_calmed_banner(new_stress_level: int) -> void:
	var msg: String = "Ouf ! Elle se détend — stress apaisé !" if new_stress_level <= 0 else "Elle se calme un peu... (Stress Palier %d)" % new_stress_level
	_show_custom_calm_banner(msg)


func _show_custom_calm_banner(message: String) -> void:
	_calm_banner_id += 1
	var my_id: int = _calm_banner_id
	_showing_calm_banner = true
	_streak_hint = ""
	timer_panel.visible = not _is_paused
	timer_panel.scale = Vector2.ONE
	timer_bar.visible = false
	timer_label.text = message
	timer_label.add_theme_color_override("font_color", CALM_TEXT_COLOR)

	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(1.8).timeout
	if not is_inside_tree() or my_id != _calm_banner_id:
		return
	_showing_calm_banner = false
	timer_bar.visible = true
	if not _timer_running:
		timer_panel.visible = false


func start_question_timer() -> void:
	_question_active = true
	if not is_tier1_active():
		_timer_running = false
		_tier0_time_left = tier0_hidden_time_limit
		_tier0_timer_running = true
		if not _showing_calm_banner:
			timer_panel.visible = false
		return

	_tier0_timer_running = false
	_showing_calm_banner = false
	timer_bar.visible = true
	_active_time_limit = question_time_limit + (tier3_extra_time if is_tier3_active() else 0.0)
	_time_left = _active_time_limit
	_timer_running = true
	timer_bar.max_value = _active_time_limit
	timer_bar.value = _time_left
	timer_panel.visible = not _is_paused
	_update_timer_visuals(0.0)


func stop_question_timer() -> void:
	_question_active = false
	_timer_running = false
	_tier0_timer_running = false
	if not _showing_calm_banner:
		timer_panel.visible = false
	timer_panel.scale = Vector2.ONE
	clear_intrusive_thoughts()


func is_timer_running() -> bool:
	return _timer_running


func set_paused(paused: bool) -> void:
	_is_paused = paused
	thoughts_layer.visible = not _is_paused
	if _is_paused:
		timer_panel.visible = false
		sweat_prompt_panel.visible = false
		panic_hint_panel.visible = false
	else:
		if _timer_running and is_tier1_active():
			timer_panel.visible = true
		if (_sweat_active or _showing_sweat_fail_banner) and is_tier2_active():
			sweat_prompt_panel.visible = true
		if is_tier3_active() and _question_active:
			panic_hint_panel.visible = true


## Fait apparaître les bulles de pensées intrusives devant les cartes de réponses (Palier 3).
## Retourne true si au moins une bulle a été créée (les réponses doivent être verrouillées jusqu'à nettoyage).
func spawn_intrusive_thoughts(card_rects: Array[Rect2]) -> bool:
	clear_intrusive_thoughts()
	if not is_tier3_active():
		return false

	var count: int = maxi(thoughts_per_question, 1)
	var view_size: Vector2 = get_viewport_rect().size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		view_size = Vector2(1152.0, 648.0)

	# Calcul des zones cibles (pile sur les cartes si disponibles, sinon en bas de l'écran)
	var targets: Array[Rect2] = card_rects.duplicate()
	if targets.is_empty():
		var slot_w: float = (view_size.x - 192.0) / 3.0
		for i in range(3):
			targets.append(Rect2(80.0 + i * (slot_w + 16.0), view_size.y - 145.0, slot_w, 110.0))

	thoughts_layer.visible = not _is_paused

	for i in range(count):
		var target_rect: Rect2 = targets[i % targets.size()]
		var bubble_btn := _create_thought_bubble_button(_pop_thought_text(), target_rect, view_size)
		thoughts_layer.add_child(bubble_btn)

		var entry: Dictionary = {
			"node": bubble_btn,
			"base_pos": bubble_btn.position,
			"phase": randf() * TAU,
		}
		_active_thoughts.append(entry)
		bubble_btn.pressed.connect(_on_thought_bubble_clicked.bind(bubble_btn))

		# Animation pop-in nerveuse décalée
		bubble_btn.scale = Vector2(0.01, 0.01)
		var pop_tween: Tween = create_tween()
		pop_tween.tween_interval(i * 0.06)
		pop_tween.tween_property(bubble_btn, "scale", Vector2.ONE, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_update_panic_hint()
	panic_hint_panel.visible = not _is_paused
	return not _active_thoughts.is_empty()


## Affiche le bandeau d'indice Palier 3 même sur une question sans pensées (clic toujours bloqué).
func show_tier3_keyboard_hint() -> void:
	if not is_tier3_active():
		return
	_update_panic_hint()
	panic_hint_panel.visible = not _is_paused


func clear_intrusive_thoughts() -> void:
	for entry in _active_thoughts:
		var node: Control = entry.get("node") as Control
		if is_instance_valid(node):
			node.queue_free()
	_active_thoughts.clear()
	for child in thoughts_layer.get_children():
		child.queue_free()
	panic_hint_panel.visible = false


func _create_thought_bubble_button(thought_text: String, target_rect: Rect2, view_size: Vector2) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", _empty_style)
	btn.add_theme_stylebox_override("hover", _empty_style)
	btn.add_theme_stylebox_override("pressed", _empty_style)
	btn.add_theme_stylebox_override("disabled", _empty_style)
	btn.add_theme_stylebox_override("focus", _empty_style)

	# Conserve le ratio naturel de thought_bubble.png (365:239 ≈ 1.53) tout en recouvrant bien la carte
	var bubble_w: float = clampf(target_rect.size.x * 0.98, 250.0, 340.0)
	var bubble_h: float = bubble_w * (239.0 / 365.0)
	btn.size = Vector2(bubble_w, bubble_h)
	btn.pivot_offset = btn.size * 0.5
	btn.rotation = deg_to_rad(randf_range(-4.5, 4.5))

	var center: Vector2 = target_rect.get_center() + Vector2(randf_range(-14.0, 14.0), randf_range(-18.0, 6.0))
	var pos: Vector2 = center - btn.size * 0.5
	pos.x = clampf(pos.x, 16.0, maxf(16.0, view_size.x - btn.size.x - 16.0))
	pos.y = clampf(pos.y, 80.0, maxf(80.0, view_size.y - btn.size.y - 8.0))
	btn.position = pos

	var bg := TextureRect.new()
	bg.texture = thought_bubble_texture
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", int(round(bubble_h * 0.27)))
	btn.add_child(margin)

	var lbl := Label.new()
	lbl.text = thought_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", NORMAL_TEXT_COLOR)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(lbl)

	btn.mouse_entered.connect(func() -> void:
		if not btn.disabled:
			btn.modulate = Color(1.08, 1.04, 0.96, 1.0)
	)
	btn.mouse_exited.connect(func() -> void:
		btn.modulate = Color.WHITE
	)

	return btn


func _on_thought_bubble_clicked(btn: Button) -> void:
	if btn.disabled:
		return
	btn.disabled = true
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for i in range(_active_thoughts.size() - 1, -1, -1):
		if _active_thoughts[i].get("node") == btn:
			_active_thoughts.remove_at(i)
			break

	# Animation d'éclatement rapide
	var pop_out: Tween = create_tween()
	pop_out.tween_property(btn, "scale", Vector2(1.18, 1.18), 0.055)
	pop_out.tween_property(btn, "scale", Vector2(0.01, 0.01), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	pop_out.parallel().tween_property(btn, "modulate:a", 0.0, 0.10)
	pop_out.tween_callback(btn.queue_free)

	_update_panic_hint()
	if _active_thoughts.is_empty():
		all_thoughts_cleared.emit()


func _update_panic_hint() -> void:
	if not is_tier3_active():
		panic_hint_panel.visible = false
		return

	if not _active_thoughts.is_empty():
		panic_hint_label.add_theme_color_override("font_color", URGENT_TEXT_COLOR)
		panic_hint_label.text = "PANIQUE ! [ESPACE] ou clic pour chasser les pensées (%d) !" % _active_thoughts.size()
	else:
		panic_hint_label.add_theme_color_override("font_color", NORMAL_TEXT_COLOR)
		panic_hint_label.text = "Clic bloqué ! Utilise les touches CLAVIER des cartes !"


func _pop_next_thought_bubble() -> void:
	for entry in _active_thoughts:
		var btn: Button = entry.get("node") as Button
		if is_instance_valid(btn) and not btn.disabled:
			_on_thought_bubble_clicked(btn)
			return


func _input(event: InputEvent) -> void:
	if _is_paused:
		return

	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_SHIFT and _sweat_active and is_tier2_active():
				_on_sweat_wipe_pressed()
				get_viewport().set_input_as_handled()
			elif key_event.keycode == KEY_SPACE and not _active_thoughts.is_empty():
				_pop_next_thought_bubble()
				get_viewport().set_input_as_handled()


func _on_sweat_wipe_pressed() -> void:
	_sweat_wipes_done += 1
	sweat_drops_layer.trigger_wipe()

	var total_presses: int = maxi(sweat_wipe_presses, 1)
	if _sweat_wipes_done >= total_presses:
		_sweat_active = false
		_sweat_elapsed = 0.0
		_sweat_target_level = 0.0
		_sweat_wipes_done = 0
		_sweat_cooldown = sweat_interval
		sweat_prompt_panel.visible = false
		sweat_prompt_panel.scale = Vector2.ONE
		sweat_wiped.emit()
	else:
		var remaining_ratio: float = 1.0 - (float(_sweat_wipes_done) / float(total_presses))
		_sweat_target_level = maxf(remaining_ratio, 0.25)
		_current_sweat = minf(_current_sweat, _sweat_target_level)
		_update_sweat_prompt()


func _clear_sweat_state() -> void:
	_sweat_active = false
	_sweat_elapsed = 0.0
	_sweat_target_level = 0.0
	_sweat_wipes_done = 0
	_showing_sweat_fail_banner = false
	_sweat_banner_id += 1
	sweat_prompt_panel.visible = false
	sweat_prompt_panel.scale = Vector2.ONE


func _update_sweat_prompt() -> void:
	var total_presses: int = maxi(sweat_wipe_presses, 1)
	sweat_prompt_label.add_theme_color_override("font_color", Color(0.11, 0.34, 0.56, 1.0))
	sweat_prompt_label.text = "Sueur dans les yeux ! Appuie sur [SHIFT] (%d/%d)" % [_sweat_wipes_done, total_presses]


func _trigger_sweat_fail() -> void:
	_sweat_active = false
	_sweat_elapsed = 0.0
	_sweat_target_level = 0.0
	_sweat_wipes_done = 0
	_sweat_cooldown = sweat_interval
	sweat_prompt_panel.scale = Vector2.ONE
	_show_sweat_fail_banner()
	sweat_failed.emit()


func _show_sweat_fail_banner() -> void:
	_sweat_banner_id += 1
	var my_id: int = _sweat_banner_id
	_showing_sweat_fail_banner = true
	sweat_prompt_panel.visible = not _is_paused
	sweat_prompt_panel.scale = Vector2.ONE
	sweat_prompt_label.add_theme_color_override("font_color", URGENT_TEXT_COLOR)
	sweat_prompt_label.text = sweat_fail_message

	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(2.4).timeout
	if not is_inside_tree() or my_id != _sweat_banner_id:
		return
	_showing_sweat_fail_banner = false
	if not _sweat_active:
		sweat_prompt_panel.visible = false


func _process(delta: float) -> void:
	_pulse_time += delta
	var tier1_on: bool = is_tier1_active()
	var tier2_on: bool = is_tier2_active()

	# 0. Timer caché du Palier 0 (20 s sans affichage)
	if _tier0_timer_running and not _is_paused and not tier1_on:
		_tier0_time_left = maxf(_tier0_time_left - delta, 0.0)
		if _tier0_time_left <= 0.0:
			_tier0_timer_running = false
			tier0_timed_out.emit()

	# 1. Compte à rebours du Palier 1
	if _timer_running and not _is_paused and tier1_on:
		_time_left = maxf(_time_left - delta, 0.0)
		var urgency: float = clampf(1.0 - (_time_left / maxf(_active_time_limit, 0.1)), 0.0, 1.0)
		_update_timer_visuals(urgency)

		if _time_left <= 0.0:
			_timer_running = false
			timer_panel.visible = false
			timer_panel.scale = Vector2.ONE
			clear_intrusive_thoughts()
			question_timed_out.emit()

	# 2. Cycle QTE Gouttes de sueur (Palier 2+)
	if tier2_on and not _is_paused:
		if not _sweat_active:
			if not _showing_sweat_fail_banner:
				_sweat_cooldown -= delta
				if _sweat_cooldown <= 0.0:
					_sweat_active = true
					_sweat_elapsed = 0.0
					_sweat_wipes_done = 0
					_sweat_target_level = 1.0
					_update_sweat_prompt()
					sweat_prompt_panel.visible = true
		else:
			_sweat_elapsed += delta
			if _sweat_elapsed >= sweat_max_duration:
				_trigger_sweat_fail()
			else:
				var prompt_scale: float = 1.0 + 0.035 * absf(sin(_pulse_time * 7.0))
				sweat_prompt_panel.pivot_offset = sweat_prompt_panel.size * 0.5
				sweat_prompt_panel.scale = Vector2(prompt_scale, prompt_scale)

	# 3. Tremblement nerveux des bulles de pensées intrusives (Palier 3)
	if not _is_paused and not _active_thoughts.is_empty():
		for entry in _active_thoughts:
			var btn: Control = entry.get("node") as Control
			if is_instance_valid(btn):
				var base_pos: Vector2 = entry["base_pos"]
				var phase: float = float(entry["phase"])
				btn.position = base_pos + Vector2(
					sin(_pulse_time * 9.5 + phase) * 3.0,
					cos(_pulse_time * 12.0 + phase * 1.3) * 2.5
				)

	# 4. Calcul des cibles visuelles (Palier 1 + Palier 2 + Palier 3 cumulés)
	var target_distortion: float = 0.0
	var target_fov: float = 0.0
	var target_tunnel: float = 0.0
	var target_shake: float = 0.0
	var target_sweat: float = 0.0
	var pulse_value: float = 0.5 + 0.5 * sin(_pulse_time * 4.5)

	if tier1_on and not _is_paused:
		var urgency: float = 0.15
		if _timer_running:
			urgency = clampf(1.0 - (_time_left / maxf(_active_time_limit, 0.1)), 0.0, 1.0)

		var breath_speed: float = focal_breathing_speed + urgency * 3.0
		var breath: float = sin(_pulse_time * breath_speed)
		pulse_value = 0.5 + 0.5 * breath

		target_distortion = clampf(0.12 + urgency * 0.43, 0.0, 0.6)
		target_fov = (max_focal_fov_delta * (0.2 + urgency * 0.8)) + breath * focal_breathing_amplitude

	if tier2_on and not _is_paused:
		var is_tier3: bool = is_tier3_active()
		target_tunnel = tunnel_tier3 if is_tier3 else tunnel_tier2
		target_shake = shake_tier3 if is_tier3 else shake_tier2
		if _sweat_active:
			target_sweat = _sweat_target_level
			target_tunnel = minf(target_tunnel + 0.10, 0.95)
			target_shake *= 1.2

	# 5. Interpolation fluide
	var dist_smooth: float = clampf(delta * (5.0 if tier1_on else 8.5), 0.0, 1.0)
	_current_distortion = lerpf(_current_distortion, target_distortion, dist_smooth)
	_current_fov_offset = lerpf(_current_fov_offset, target_fov, dist_smooth)
	if not tier1_on and _current_distortion < 0.015:
		_current_distortion = 0.0
	if not tier1_on and absf(_current_fov_offset) < 0.05:
		_current_fov_offset = 0.0

	var tier2_smooth: float = clampf(delta * 4.5, 0.0, 1.0)
	_current_tunnel = lerpf(_current_tunnel, target_tunnel, tier2_smooth)
	_current_shake = lerpf(_current_shake, target_shake, tier2_smooth)
	if not tier2_on and _current_tunnel < 0.01:
		_current_tunnel = 0.0
	if not tier2_on and _current_shake < 0.0002:
		_current_shake = 0.0

	if target_sweat > _current_sweat:
		_current_sweat = move_toward(_current_sweat, target_sweat, delta * sweat_buildup_speed)
	else:
		_current_sweat = move_toward(_current_sweat, target_sweat, delta * 3.8)

	# 6. Application au shader, aux gouttes UI et à la caméra
	var fx_active: bool = _current_distortion > 0.01 or _current_tunnel > 0.01 or _current_sweat > 0.01
	focal_distortion_rect.visible = fx_active
	if fx_active:
		_apply_screen_shader(_current_distortion, pulse_value, _current_tunnel, _current_sweat)

	sweat_drops_layer.sweat_intensity = _current_sweat if not _is_paused else 0.0
	_apply_head_stress(_current_fov_offset, _current_shake)


func _update_timer_visuals(urgency: float) -> void:
	timer_bar.value = _time_left
	timer_label.text = "Elle s'impatiente...  %.1f s%s" % [_time_left, _streak_hint]

	var is_urgent: bool = _time_left <= urgent_threshold
	timer_label.add_theme_color_override("font_color", URGENT_TEXT_COLOR if is_urgent else NORMAL_TEXT_COLOR)

	if _bar_fill_style != null:
		_bar_fill_style.bg_color = URGENT_BAR_COLOR if is_urgent else NORMAL_BAR_COLOR

	if is_urgent:
		var pulse_scale: float = 1.0 + 0.045 * absf(sin(_pulse_time * (8.0 + urgency * 6.0)))
		timer_panel.pivot_offset = timer_panel.size * 0.5
		timer_panel.scale = Vector2(pulse_scale, pulse_scale)
	else:
		timer_panel.scale = Vector2.ONE


func _apply_screen_shader(distortion: float, pulse_val: float, tunnel: float, sweat: float) -> void:
	var mat := focal_distortion_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("focal_distortion", distortion)
		mat.set_shader_parameter("pulse", pulse_val)
		mat.set_shader_parameter("tunnel_strength", tunnel)
		mat.set_shader_parameter("sweat_amount", sweat)


func _apply_head_stress(fov_offset: float, shake_intensity: float) -> void:
	if head_node != null:
		head_node.set("stress_fov_offset", fov_offset)
		head_node.set("stress_shake_intensity", shake_intensity)
