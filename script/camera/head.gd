extends Node3D

@export var center_transition_speed: float = 5.0
@export var yaw_sign: float = 1.0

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

var initial_yaw: float = 0.0
var initial_pitch: float = 0.0
var center_yaw: float = 0.0
var center_pitch: float = 0.0
var target_center_yaw: float = 0.0
var target_center_pitch: float = 0.0

var offset_yaw: float = 0.0
var offset_pitch: float = 0.0
var is_qte_active: bool = false
var _fov_tween: Tween = null

func _ready() -> void:
	rotation_order = EULER_ORDER_YXZ
	if camera != null:
		camera.fov = default_fov
	initial_yaw = rotation.y
	initial_pitch = rotation.x
	center_yaw = initial_yaw
	center_pitch = initial_pitch
	target_center_yaw = initial_yaw
	target_center_pitch = initial_pitch

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mouse_event: InputEventMouseMotion = event as InputEventMouseMotion
		if mouse_event != null:
			var current_sens: float = qte_sensitivity if is_qte_active else normal_sensitivity
			offset_yaw -= mouse_event.relative.x * current_sens
			offset_pitch -= mouse_event.relative.y * current_sens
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

func _tween_fov(target_fov: float) -> void:
	if camera == null:
		return
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	_fov_tween = create_tween()
	_fov_tween.tween_property(camera, "fov", target_fov, 0.35).set_trans(Tween.TRANS_SINE)

# Appelle cette fonction au début de chaque QTE pour changer le point central
func set_qte_center(target: Node3D, zoom_in: bool = false, reset_user_offset: bool = true) -> void:
	if target == null:
		return
	set_qte_center_pos(target.global_position, zoom_in, reset_user_offset)

func set_qte_center_pos(world_pos: Vector3, zoom_in: bool = false, reset_user_offset: bool = true) -> void:
	var parent_node: Node3D = get_parent() as Node3D
	var local_target: Vector3 = parent_node.to_local(world_pos) if parent_node != null else world_pos
	var local_origin: Vector3 = position if parent_node != null else global_position
	var to_target: Vector3 = local_target - local_origin
	if to_target.length_squared() < 0.0001:
		return

	# Calcule yaw (Y) et pitch (X) dans le repère local du parent (ordre YXZ, avant = -Z)
	var dir: Vector3 = to_target.normalized()
	target_center_yaw = atan2(-dir.x, -dir.z) * yaw_sign
	target_center_pitch = asin(clampf(dir.y, -1.0, 1.0))
	is_qte_active = true

	if reset_user_offset:
		offset_yaw = 0.0
		offset_pitch = 0.0

	_tween_fov(qte_fov if zoom_in else default_fov)

# Appelle cette fonction quand le QTE est terminé pour revenir à l'orientation et aux limites normales
func clear_qte_mode(zoom_out: bool = true) -> void:
	is_qte_active = false
	target_center_yaw = initial_yaw
	target_center_pitch = initial_pitch
	_clamp_offsets()
	if zoom_out:
		_tween_fov(default_fov)
