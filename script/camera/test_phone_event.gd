extends Node3D

signal phone_event_toggled(is_active: bool)

const HeadScript = preload("res://script/camera/head.gd")

@onready var head: HeadScript = $Head as HeadScript
@onready var phone_target: Node3D = $PhoneTarget
@onready var test_button: Button = $CanvasLayer/TestPhoneButton

var is_phone_ringing: bool = false

func _ready() -> void:
	if test_button != null:
		test_button.pressed.connect(_on_test_button_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_T:
			_toggle_phone_event()

func _on_test_button_pressed() -> void:
	_toggle_phone_event()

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

	phone_event_toggled.emit(is_phone_ringing)
