class_name MainMenu
extends Node3D
## Menu d'accueil autonome ("The Hardest Date") avec travelling caméra en boucle dans le restaurant.

@export_file("*.tscn") var game_scene_path: String = "res://scenes/ui/main.tscn"
@export_group("Caméra Travelling")
@export var segment_duration: float = 6.5
@export var float_amplitude: float = 0.08
@export var float_speed: float = 0.9

@export_group("Audio")
@export var sound_on_icon: Texture2D
@export var sound_off_icon: Texture2D

@onready var menu_camera: Camera3D = %MenuCamera
@onready var waypoints_root: Node3D = %CameraWaypoints
@onready var look_target: Node3D = %LookTarget
@onready var play_button: Button = %PlayButton
@onready var quit_button: Button = %QuitButton
@onready var sound_button: Button = %SoundButton
@onready var fade_overlay: ColorRect = %FadeOverlay

var _waypoints: Array[Vector3] = []
var _progress: float = 0.0
var _float_time: float = 0.0
var _is_transitioning: bool = false


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_collect_waypoints()
	_setup_button_feedback(play_button)
	_setup_button_feedback(quit_button)
	_setup_button_feedback(sound_button)

	play_button.pressed.connect(_on_play_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	if sound_button != null:
		sound_button.pressed.connect(_on_sound_pressed)
		_refresh_sound_button()

	# Fondu d'entrée doux à l'ouverture du menu
	if fade_overlay != null:
		fade_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
		var fade_in: Tween = create_tween()
		fade_in.tween_property(fade_overlay, "color:a", 0.0, 0.45).set_trans(Tween.TRANS_SINE)

	_update_camera_pose(0.0)


func _collect_waypoints() -> void:
	_waypoints.clear()
	if waypoints_root == null:
		return
	for child in waypoints_root.get_children():
		if child is Node3D:
			_waypoints.append((child as Node3D).global_position)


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
		if _is_transitioning:
			return
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = create_tween()
		tw.tween_property(btn, "scale", Vector2(1.06, 1.06), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func() -> void:
		btn.pivot_offset = btn.size * 0.5
		var tw: Tween = create_tween()
		tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE)
	)


func _process(delta: float) -> void:
	_float_time += delta
	_update_camera_pose(delta)


func _update_camera_pose(delta: float) -> void:
	if menu_camera == null or _waypoints.size() < 2:
		return

	var count: int = _waypoints.size()
	_progress = fposmod(_progress + delta / maxf(segment_duration, 0.5), float(count))

	var idx1: int = int(floor(_progress)) % count
	var idx0: int = (idx1 - 1 + count) % count
	var idx2: int = (idx1 + 1) % count
	var idx3: int = (idx1 + 2) % count
	var t: float = _progress - floor(_progress)

	# Courbe cubique fluide en boucle à travers les différentes zones du restaurant
	var pos: Vector3 = _waypoints[idx1].cubic_interpolate(_waypoints[idx2], _waypoints[idx0], _waypoints[idx3], t)
	pos.y += sin(_float_time * float_speed) * float_amplitude
	menu_camera.global_position = pos

	var target_pos: Vector3 = look_target.global_position if look_target != null else Vector3(-1.2, 0.85, -0.4)
	if menu_camera.global_position.distance_squared_to(target_pos) > 0.01:
		menu_camera.look_at(target_pos, Vector3.UP)


func _on_play_pressed() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	play_button.disabled = true
	quit_button.disabled = true

	if fade_overlay != null:
		var tw: Tween = create_tween()
		tw.tween_property(fade_overlay, "color:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
		await tw.finished

	get_tree().change_scene_to_file(game_scene_path)


func _on_quit_pressed() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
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
