extends Node3D

@export var center_transition_speed: float = 5.0

@export_group("Sensibilité")
@export var normal_sensitivity: float = 0.002
@export var qte_sensitivity: float = 0.001

@export_group("Limites normales (degrés)")
@export var normal_yaw_deg: float = 35.0
@export var normal_pitch_deg: float = 20.0

@export_group("Limites pendant QTE (degrés)")
@export var qte_yaw_deg: float = 18.0
@export var qte_pitch_deg: float = 12.0

@export_group("Zoom optionnel")
@export var default_fov: float = 75.0
@export var qte_fov: float = 62.0

@onready var camera: Camera3D = $Camera3D

var center_yaw: float = 0.0
var center_pitch: float = 0.0
var target_center_yaw: float = 0.0
var target_center_pitch: float = 0.0

var offset_yaw: float = 0.0
var offset_pitch: float = 0.0
var is_qte_active: bool = false

func _ready() -> void:
	rotation_order = EULER_ORDER_YXZ
	camera.fov = default_fov
	center_yaw = rotation.y
	center_pitch = rotation.x
	target_center_yaw = center_yaw
	target_center_pitch = center_pitch

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var current_sens: float = qte_sensitivity if is_qte_active else normal_sensitivity
		offset_yaw -= event.relative.x * current_sens
		offset_pitch -= event.relative.y * current_sens
		_clamp_offsets()

func _process(delta: float) -> void:
	var t: float = clampf(center_transition_speed * delta, 0.0, 1.0)
	center_yaw = lerp_angle(center_yaw, target_center_yaw, t)
	center_pitch = lerp_angle(center_pitch, target_center_pitch, t)
	_clamp_offsets()

	rotation = Vector3(center_pitch + offset_pitch, center_yaw + offset_yaw, 0.0)

func _clamp_offsets() -> void:
	var max_y: float = deg_to_rad(qte_yaw_deg if is_qte_active else normal_yaw_deg)
	var max_p: float = deg_to_rad(qte_pitch_deg if is_qte_active else normal_pitch_deg)
	offset_yaw = clampf(offset_yaw, -max_y, max_y)
	offset_pitch = clampf(offset_pitch, -max_p, max_p)

# Appelle cette fonction au début de chaque QTE pour changer le point central
func set_qte_center(target: Node3D, zoom_in: bool = false, reset_user_offset: bool = true) -> void:
	if target == null:
		return
	set_qte_center_pos(target.global_position, zoom_in, reset_user_offset)

func set_qte_center_pos(world_pos: Vector3, zoom_in: bool = false, reset_user_offset: bool = true) -> void:
	var to_target: Vector3 = world_pos - global_position
	if to_target.length_squared() < 0.0001:
		return

	# Calcule yaw (Y) et pitch (X) pour viser world_pos en ordre YXZ (avant = -Z)
	var dir: Vector3 = to_target.normalized()
	target_center_yaw = atan2(-dir.x, -dir.z)
	target_center_pitch = asin(clampf(dir.y, -1.0, 1.0))
	is_qte_active = true

	if reset_user_offset:
		offset_yaw = 0.0
		offset_pitch = 0.0

	var tween: Tween = create_tween()
	tween.tween_property(camera, "fov", qte_fov if zoom_in else default_fov, 0.35).set_trans(Tween.TRANS_SINE)

# Appelle cette fonction quand le QTE est terminé pour revenir aux limites normales
func clear_qte_mode(zoom_out: bool = true) -> void:
	is_qte_active = false
	_clamp_offsets()
	if zoom_out:
		var tween: Tween = create_tween()
		tween.tween_property(camera, "fov", default_fov, 0.35).set_trans(Tween.TRANS_SINE)
