extends Node3D
## Gère le déclenchement de l'événement téléphone (bouton UI ou touche T) et prévient la scène principale.

## Émis à chaque activation/arrêt du téléphone pour masquer ou réafficher la boîte de dialogue.
signal phone_event_toggled(is_active: bool)

const HeadScript = preload("res://script/camera/head.gd")

@export var head_path: NodePath = ^"Head"
@export var phone_target_path: NodePath = ^"PhoneTarget"
@export var phone_screen_path: NodePath = ^"PhoneTarget/PhoneMesh/PhoneScreen"
@export var phone_screen_light_path: NodePath = ^"PhoneTarget/PhoneMesh/PhoneScreenLight"
@export var test_button_path: NodePath = ^"CanvasLayer/TestPhoneButton"

var head: HeadScript = null
var phone_target: Node3D = null
var phone_screen: MeshInstance3D = null
var phone_screen_light: OmniLight3D = null
var test_button: Button = null

var is_phone_ringing: bool = false

## Récupère les nœuds configurés et connecte le bouton de test au démarrage.
func _ready() -> void:
	head = get_node_or_null(head_path) as HeadScript
	phone_target = get_node_or_null(phone_target_path) as Node3D
	phone_screen = get_node_or_null(phone_screen_path) as MeshInstance3D
	phone_screen_light = get_node_or_null(phone_screen_light_path) as OmniLight3D
	test_button = get_node_or_null(test_button_path) as Button

	_set_phone_screen_lit(false)
	if test_button != null:
		test_button.pressed.connect(_on_test_button_pressed)

## Déclenche ou arrête l'événement téléphone avec la touche T.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_T:
			_toggle_phone_event()

## Relais du clic sur le bouton UI.
func _on_test_button_pressed() -> void:
	_toggle_phone_event()

## Bascule entre le focus caméra sur PhoneTarget et le retour à la vue normale.
func _toggle_phone_event() -> void:
	if head == null:
		return

	is_phone_ringing = not is_phone_ringing

	if is_phone_ringing:
		if phone_target != null:
			head.set_qte_center(phone_target, false, true)
		else:
			is_phone_ringing = false
			return
		if test_button != null:
			test_button.text = "Arrêter appel téléphone"
	else:
		head.clear_qte_mode(true)
		if test_button != null:
			test_button.text = "Tester appel téléphone"

	_set_phone_screen_lit(is_phone_ringing)
	phone_event_toggled.emit(is_phone_ringing)

## Allume ou éteint l'écran lumineux du téléphone.
func _set_phone_screen_lit(lit: bool) -> void:
	if phone_screen != null:
		var mat: StandardMaterial3D = phone_screen.get_active_material(0) as StandardMaterial3D
		if mat != null:
			mat.emission_enabled = lit
	if phone_screen_light != null:
		phone_screen_light.visible = lit
