class_name EndScreen
extends CanvasLayer
## Écran de fin autonome (Victoire 1..4 cœurs, Game Over, Friendzone) avec les assets dorés du pack.
## Se branche facilement sur GameManager via show_result(...) et le signal replay_requested.

signal replay_requested

const TITLE_VICTORY_COLOR := Color(0.15, 0.56, 0.22, 1.0)
const TITLE_DEFEAT_COLOR := Color(0.76, 0.14, 0.12, 1.0)
const TITLE_FRIENDZONE_COLOR := Color(0.76, 0.36, 0.04, 1.0)

@export_file("*.tscn") var main_menu_scene_path: String = "res://scenes/ui/main_menu.tscn"
@export_file("*.json") var endings_file_path: String = "res://data/endings.json"
@export var heart_full_texture: Texture2D
@export var heart_empty_texture: Texture2D
@export var test_on_ready: bool = true

@onready var root_control: Control = %EndScreenRoot
@onready var end_panel: Control = %EndPanel
@onready var title_label: Label = %EndTitleLabel
@onready var heart_icons: Array[TextureRect] = [%EndHeart1, %EndHeart2, %EndHeart3, %EndHeart4]
@onready var stats_label: Label = %StatsLabel
@onready var message_label: Label = %EndMessageLabel
@onready var replay_button: Button = %ReplayButton
@onready var main_menu_button: Button = %EndMainMenuButton

var _is_standalone: bool = false
var _preview_index: int = 0
var _endings_data: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_endings()

	_setup_button_feedback(replay_button)
	_setup_button_feedback(main_menu_button)

	replay_button.pressed.connect(_on_replay_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)

	_is_standalone = (get_tree().current_scene == self)
	if _is_standalone and test_on_ready:
		_show_standalone_preview(0)
	else:
		root_control.visible = false


## Affiche l'écran de fin avec les stats réelles de la partie.
## end_type: "victory" | "gameover_red_flags" | "gameover_charm_zero" | "gameover_friendzone"
func show_result(
	won: bool,
	message: String,
	hearts_left: int,
	max_hearts: int = 4,
	charm_pct: int = 100,
	questions_answered: int = 0,
	max_questions: int = 20,
	end_type: String = ""
) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var resolved_type: String = end_type
	if resolved_type.is_empty():
		resolved_type = "victory" if won else "gameover_red_flags"

	match resolved_type:
		"victory":
			if hearts_left >= max_hearts:
				title_label.text = "GREEN FLAG ULTIME !"
			elif hearts_left == 1:
				title_label.text = "VICTOIRE SUR LE FIL !"
			else:
				title_label.text = "DATE RÉUSSI !"
			title_label.add_theme_color_override("font_color", TITLE_VICTORY_COLOR)
		"gameover_friendzone":
			title_label.text = "FRIENDZONE..."
			title_label.add_theme_color_override("font_color", TITLE_FRIENDZONE_COLOR)
		"gameover_charm_zero":
			title_label.text = "DATE CATASTROPHIQUE"
			title_label.add_theme_color_override("font_color", TITLE_DEFEAT_COLOR)
		_:
			title_label.text = "GAME OVER — GHOSTÉ !"
			title_label.add_theme_color_override("font_color", TITLE_DEFEAT_COLOR)

	stats_label.text = "Charme : %d%%   |   Questions : %d / %d" % [
		clampi(charm_pct, 0, 100),
		maxi(questions_answered, 0),
		maxi(max_questions, 1)
	]
	message_label.text = message

	root_control.visible = true

	# Animation d'ouverture du cadre doré
	end_panel.pivot_offset = end_panel.size * 0.5
	end_panel.scale = Vector2(0.84, 0.84)
	var panel_tw: Tween = create_tween()
	panel_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	panel_tw.tween_property(end_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Mise à jour et pop en cascade des 4 cœurs
	var clamped_hearts: int = clampi(hearts_left, 0, heart_icons.size())
	for i in range(heart_icons.size()):
		var icon: TextureRect = heart_icons[i]
		var is_full: bool = i < clamped_hearts
		icon.texture = heart_full_texture if is_full else heart_empty_texture
		icon.pivot_offset = icon.size * 0.5
		if is_full:
			icon.scale = Vector2(0.01, 0.01)
			var tw: Tween = create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_interval(0.14 + i * 0.08)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			icon.scale = Vector2.ONE


func hide_screen() -> void:
	root_control.visible = false


func _on_replay_pressed() -> void:
	if _is_standalone:
		_preview_index = (_preview_index + 1) % 6
		_show_standalone_preview(_preview_index)
		return

	hide_screen()
	replay_requested.emit()


func _on_main_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene_path)


func _load_endings() -> void:
	_endings_data.clear()
	if not FileAccess.file_exists(endings_file_path):
		return
	var file := FileAccess.open(endings_file_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_endings_data = parsed


func _show_standalone_preview(idx: int) -> void:
	var by_hearts: Dictionary = _endings_data.get("victories_by_hearts_left", {})
	match idx:
		0:
			show_result(true, str(by_hearts.get("4", "Victoire parfaite 4/4 !")), 4, 4, 100, 9, 20, "victory")
		1:
			show_result(true, str(by_hearts.get("3", "Victoire 3/4 !")), 3, 4, 100, 11, 20, "victory")
		2:
			show_result(true, str(by_hearts.get("2", "Victoire 2/4 !")), 2, 4, 100, 14, 20, "victory")
		3:
			show_result(true, str(by_hearts.get("1", "Victoire miraculeuse 1/4 !")), 1, 4, 100, 18, 20, "victory")
		4:
			show_result(false, str(_endings_data.get("gameover_red_flags", "GAME OVER — 4 Red Flags !")), 0, 4, 22, 10, 20, "gameover_red_flags")
		_:
			show_result(false, str(_endings_data.get("gameover_friendzone", "FIN DE LA SOIRÉE — Friendzone...")), 2, 4, 74, 20, 20, "gameover_friendzone")


func _setup_button_feedback(btn: Button) -> void:
	if btn == null:
		return
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.resized.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
	)
	btn.pivot_offset = btn.size * 0.5

	btn.mouse_entered.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)
	)
