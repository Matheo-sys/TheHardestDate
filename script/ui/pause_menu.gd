class_name PauseMenu
extends CanvasLayer
## Menu Pause autonome : bouton Pause (||) en haut à droite + touche Échap.
## Utilise PROCESS_MODE_ALWAYS pour fonctionner pendant que get_tree().paused = true.

signal pause_toggled(is_paused: bool)

@export_file("*.tscn") var main_menu_scene_path: String = "res://scenes/ui/main_menu.tscn"
@export var sound_on_icon: Texture2D
@export var sound_off_icon: Texture2D

@onready var pause_hud_button: Button = %PauseHudButton
@onready var overlay_root: Control = %PauseOverlayRoot
@onready var panel_container: Control = %PausePanel
@onready var resume_button: Button = %ResumeButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var quit_button: Button = %QuitButton
@onready var sound_button: Button = %PauseSoundButton

var is_pause_open: bool = false
var _pause_enabled: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	overlay_root.visible = false
	pause_hud_button.visible = true

	_setup_button_feedback(pause_hud_button)
	_setup_button_feedback(resume_button)
	_setup_button_feedback(main_menu_button)
	_setup_button_feedback(quit_button)
	_setup_button_feedback(sound_button)

	pause_hud_button.pressed.connect(open_pause)
	resume_button.pressed.connect(close_pause)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	sound_button.pressed.connect(_on_sound_pressed)

	_refresh_sound_button()


## Permet de désactiver la pause (ex: quand l'écran de fin est affiché).
func set_pause_enabled(enabled: bool) -> void:
	_pause_enabled = enabled
	pause_hud_button.visible = enabled and not is_pause_open
	if not enabled and is_pause_open:
		close_pause()


func _unhandled_input(event: InputEvent) -> void:
	if not _pause_enabled:
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			toggle_pause()
			get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	if is_pause_open:
		close_pause()
	else:
		open_pause()


func open_pause() -> void:
	if is_pause_open or not _pause_enabled:
		return
	is_pause_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	pause_hud_button.visible = false
	overlay_root.visible = true
	_refresh_sound_button()

	# Animation d'ouverture fluide (continue de tourner même pendant la pause)
	panel_container.pivot_offset = panel_container.size * 0.5
	panel_container.scale = Vector2(0.86, 0.86)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(panel_container, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	pause_toggled.emit(true)


func close_pause() -> void:
	if not is_pause_open:
		return
	is_pause_open = false
	get_tree().paused = false

	overlay_root.visible = false
	pause_hud_button.visible = _pause_enabled
	pause_toggled.emit(false)


func _on_main_menu_pressed() -> void:
	is_pause_open = false
	get_tree().paused = false
	get_tree().change_scene_to_file(main_menu_scene_path)


func _on_quit_pressed() -> void:
	get_tree().paused = false
	get_tree().quit()


func _on_sound_pressed() -> void:
	var master_bus: int = AudioServer.get_bus_index("Master")
	if master_bus < 0:
		master_bus = 0
	var muted: bool = AudioServer.is_bus_mute(master_bus)
	AudioServer.set_bus_mute(master_bus, not muted)
	_refresh_sound_button()


func _refresh_sound_button() -> void:
	if sound_button == null:
		return
	var master_bus: int = AudioServer.get_bus_index("Master")
	if master_bus < 0:
		master_bus = 0
	var muted: bool = AudioServer.is_bus_mute(master_bus)
	sound_button.icon = sound_off_icon if muted else sound_on_icon
	sound_button.tooltip_text = "Activer le son" if muted else "Couper le son"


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
