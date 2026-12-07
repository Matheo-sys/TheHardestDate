extends Node3D

@export var sensitivity: float = 0.005

@export_group("Limites réalistes (degrés)")
@export var max_yaw_deg: float = 70.0     # Limite gauche / droite autour du centre
@export var min_pitch_deg: float = -45.0  # Regarder vers le bas (téléphone / table)
@export var max_pitch_deg: float = 40.0   # Regarder vers le haut

var initial_yaw: float = 0.0
var initial_pitch: float = 0.0
var yaw: float = 0.0
var pitch: float = 0.0

func _ready() -> void:
	# Sauvegarde l'orientation de départ comme centre de la tête
	initial_yaw = rotation.y
	initial_pitch = rotation.x
	yaw = initial_yaw
	pitch = initial_pitch
	rotation = Vector3(pitch, yaw, 0.0)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		yaw -= event.relative.x * sensitivity
		pitch -= event.relative.y * sensitivity

		var max_yaw_rad := deg_to_rad(max_yaw_deg)
		yaw = clamp(yaw, initial_yaw - max_yaw_rad, initial_yaw + max_yaw_rad)
		pitch = clamp(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

		# Ordre YXZ : évite les rotations bizarres quand on combine gauche/droite + haut/bas
		rotation_order = EULER_ORDER_YXZ
		rotation = Vector3(pitch, yaw, 0.0)
