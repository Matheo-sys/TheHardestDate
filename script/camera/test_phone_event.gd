extends Node3D
## Gère l'événement téléphone (bouton UI ou touche T), le QTE spam Espace et prévient la scène principale.

## Émis à chaque activation/arrêt du téléphone pour masquer ou réafficher la boîte de dialogue.
signal phone_event_toggled(is_active: bool)
## Émis à la fin du QTE (true = téléphone éteint à temps, false = temps écoulé).
signal phone_qte_completed(success: bool)

const HeadScript = preload("res://script/camera/head.gd")

@export var head_path: NodePath = ^"Head"
@export var phone_target_path: NodePath = ^"PhoneTarget"
@export var phone_mesh_path: NodePath = ^"PhoneTarget/PhoneMesh"
@export var phone_screen_path: NodePath = ^"PhoneTarget/PhoneMesh/PhoneScreen"
@export var phone_screen_light_path: NodePath = ^"PhoneTarget/PhoneMesh/PhoneScreenLight"
@export var phone_audio_path: NodePath = ^"PhoneTarget/PhoneMesh/PhoneRingAudio"
@export var test_button_path: NodePath = ^"CanvasLayer/TestPhoneButton"
@export var qte_panel_path: NodePath = ^"CanvasLayer/PhoneQTEPanel"

@export_group("QTE Téléphone")
@export var qte_duration: float = 10.0
@export var qte_target_presses: int = 70

@export_group("Vibration téléphone")
@export var vibration_offset: float = 0.008
@export var vibration_rot_deg: float = 3.5

var head: HeadScript = null
var phone_target: Node3D = null
var phone_mesh: Node3D = null
var phone_screen: MeshInstance3D = null
var phone_screen_light: OmniLight3D = null
var phone_audio: AudioStreamPlayer = null
var test_button: Button = null
var qte_panel: Control = null
var qte_progress_bar: ProgressBar = null
var qte_status_label: Label = null

var is_phone_ringing: bool = false
var _qte_time_left: float = 0.0
var _qte_presses: int = 0
var _vibration_timer: float = 0.0
var _phone_base_pos: Vector3 = Vector3.ZERO
var _phone_base_rot: Vector3 = Vector3.ZERO

## Récupère les nœuds configurés et connecte le bouton de test au démarrage.
func _ready() -> void:
	head = get_node_or_null(head_path) as HeadScript
	phone_target = get_node_or_null(phone_target_path) as Node3D
	phone_mesh = get_node_or_null(phone_mesh_path) as Node3D
	if phone_mesh != null:
		_phone_base_pos = phone_mesh.position
		_phone_base_rot = phone_mesh.rotation
	phone_screen = get_node_or_null(phone_screen_path) as MeshInstance3D
	phone_screen_light = get_node_or_null(phone_screen_light_path) as OmniLight3D
	phone_audio = get_node_or_null(phone_audio_path) as AudioStreamPlayer
	if phone_audio != null:
		phone_audio.finished.connect(_on_phone_audio_finished)
	test_button = get_node_or_null(test_button_path) as Button
	qte_panel = get_node_or_null(qte_panel_path) as Control
	if qte_panel != null:
		qte_progress_bar = qte_panel.get_node_or_null("Margin/VBox/QTEProgressBar") as ProgressBar
		qte_status_label = qte_panel.get_node_or_null("Margin/VBox/QTEStatusLabel") as Label
		qte_panel.visible = false

	_set_phone_screen_lit(false)
	if test_button != null:
		test_button.focus_mode = Control.FOCUS_NONE
		test_button.pressed.connect(_on_test_button_pressed)

## Décrémente le chrono du QTE, anime la vibration et déclenche l'échec si le temps arrive à zéro.
func _process(delta: float) -> void:
	if not is_phone_ringing:
		return

	_vibration_timer += delta
	_update_phone_vibration()

	_qte_time_left = maxf(_qte_time_left - delta, 0.0)
	_update_qte_ui()

	if _qte_time_left <= 0.0:
		_finish_qte(false)

## Gère le spam de la touche Espace pendant le QTE avant que l'UI ne l'intercepte.
func _input(event: InputEvent) -> void:
	if not is_phone_ringing:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_SPACE:
			_register_space_press()
			get_viewport().set_input_as_handled()

## Déclenche ou arrête l'événement téléphone avec la touche T.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_T:
			_toggle_phone_event()

## Relais du clic sur le bouton UI.
func _on_test_button_pressed() -> void:
	_toggle_phone_event()

## Bascule entre le focus caméra sur PhoneTarget (QTE actif) et le retour à la vue normale.
func _toggle_phone_event() -> void:
	if head == null:
		return

	if not is_phone_ringing:
		if phone_target == null:
			return
		is_phone_ringing = true
		_qte_time_left = qte_duration
		_qte_presses = 0
		_vibration_timer = 0.0
		head.set_qte_center(phone_target, false, true)
		_set_phone_screen_lit(true)
		if phone_audio != null and not phone_audio.playing:
			phone_audio.play()
		if qte_panel != null:
			qte_panel.visible = true
		_update_qte_ui()
		if test_button != null:
			test_button.text = "Arrêter appel téléphone"
		phone_event_toggled.emit(true)
	else:
		_stop_phone_event()

## Enregistre un appui sur Espace et valide le QTE si l'objectif est atteint.
func _register_space_press() -> void:
	_qte_presses += 1
	_update_qte_ui()
	if _qte_presses >= qte_target_presses:
		_finish_qte(true)

## Termine le QTE (réussite ou échec) et prévient GameManager.
func _finish_qte(success: bool) -> void:
	_stop_phone_event()
	phone_qte_completed.emit(success)

## Arrête l'événement téléphone et remet la caméra, l'écran et le dialogue à l'état normal.
func _stop_phone_event() -> void:
	is_phone_ringing = false
	if head != null:
		head.clear_qte_mode(true)
	_reset_phone_vibration()
	_set_phone_screen_lit(false)
	if phone_audio != null and phone_audio.playing:
		phone_audio.stop()
	if qte_panel != null:
		qte_panel.visible = false
	if test_button != null:
		test_button.text = "Tester appel téléphone"
	phone_event_toggled.emit(false)

## Fait vibrer le téléphone par rafales synchronisées avec la sonnerie.
func _update_phone_vibration() -> void:
	if phone_mesh == null:
		return
	var cycle: float = fmod(_vibration_timer, 1.0)
	var is_buzzing: bool = cycle <= 0.35 or (cycle >= 0.45 and cycle <= 0.75)
	if not is_buzzing:
		_reset_phone_vibration()
		return
	var dx: float = randf_range(-vibration_offset, vibration_offset)
	var dz: float = randf_range(-vibration_offset, vibration_offset)
	var rot_rad: float = deg_to_rad(vibration_rot_deg)
	var rz: float = randf_range(-rot_rad, rot_rad)
	var ry: float = randf_range(-rot_rad, rot_rad)
	phone_mesh.position = _phone_base_pos + Vector3(dx, 0.0, dz)
	phone_mesh.rotation = _phone_base_rot + Vector3(0.0, ry, rz)

## Replace le téléphone exactement à sa position et rotation d'origine.
func _reset_phone_vibration() -> void:
	if phone_mesh == null:
		return
	phone_mesh.position = _phone_base_pos
	phone_mesh.rotation = _phone_base_rot

## Relance le son en boucle tant que le téléphone sonne.
func _on_phone_audio_finished() -> void:
	if is_phone_ringing and phone_audio != null:
		phone_audio.play()

## Met à jour la barre de progression et le texte du QTE.
func _update_qte_ui() -> void:
	if qte_progress_bar != null:
		qte_progress_bar.max_value = float(qte_target_presses)
		qte_progress_bar.value = float(_qte_presses)
	if qte_status_label != null:
		qte_status_label.text = "Appuis : %d / %d   |   Temps : %.1f s" % [_qte_presses, qte_target_presses, _qte_time_left]

## Allume ou éteint l'écran lumineux du téléphone.
func _set_phone_screen_lit(lit: bool) -> void:
	if phone_screen != null:
		var mat: StandardMaterial3D = phone_screen.get_active_material(0) as StandardMaterial3D
		if mat != null:
			mat.emission_enabled = lit
	if phone_screen_light != null:
		phone_screen_light.visible = lit
