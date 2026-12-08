class_name StressOverlay
extends Control
## Gère les effets de stress cumulatifs par palier de Red Flags.
## Palier 1 (1+ RF) : Timer de question + Distorsion focale (FOV + shader lentille).

signal question_timed_out

const NORMAL_TEXT_COLOR := Color(0.24, 0.15, 0.09, 1.0)
const URGENT_TEXT_COLOR := Color(0.75, 0.12, 0.12, 1.0)
const CALM_TEXT_COLOR := Color(0.16, 0.52, 0.24, 1.0)
const NORMAL_BAR_COLOR := Color(0.85, 0.48, 0.18, 1.0)
const URGENT_BAR_COLOR := Color(0.86, 0.16, 0.16, 1.0)

@export_group("Palier 1 — Timer & Distorsion focale")
@export var question_time_limit: float = 9.0
@export var urgent_threshold: float = 3.0
@export var max_focal_fov_delta: float = -6.0
@export var focal_breathing_amplitude: float = 0.9
@export var focal_breathing_speed: float = 3.4

@onready var focal_distortion_rect: ColorRect = %FocalDistortionRect
@onready var timer_panel: PanelContainer = %TimerPanel
@onready var timer_label: Label = %TimerLabel
@onready var timer_bar: ProgressBar = %TimerBar

var head_node: Node = null

var _red_flags: int = 0
var _tier1_calmed: bool = false
var _showing_calm_banner: bool = false
var _calm_banner_id: int = 0
var _time_left: float = 0.0
var _timer_running: bool = false
var _is_paused: bool = false
var _pulse_time: float = 0.0
var _current_distortion: float = 0.0
var _current_fov_offset: float = 0.0
var _bar_fill_style: StyleBoxFlat = null


func _ready() -> void:
	var fill_style := timer_bar.get_theme_stylebox("fill")
	if fill_style is StyleBoxFlat:
		_bar_fill_style = (fill_style as StyleBoxFlat).duplicate()
		timer_bar.add_theme_stylebox_override("fill", _bar_fill_style)
	reset()


func reset() -> void:
	_red_flags = 0
	_tier1_calmed = false
	_showing_calm_banner = false
	_calm_banner_id += 1
	_time_left = question_time_limit
	_timer_running = false
	_is_paused = false
	_pulse_time = 0.0
	_current_distortion = 0.0
	_current_fov_offset = 0.0

	timer_panel.visible = false
	timer_panel.scale = Vector2.ONE
	timer_bar.visible = true
	focal_distortion_rect.visible = false
	_apply_focal_shader(0.0, 0.0)
	_apply_head_fov(0.0)


func set_red_flags(count: int) -> void:
	var new_rf: int = maxi(count, 0)
	if new_rf > _red_flags:
		_tier1_calmed = false
		_showing_calm_banner = false
	_red_flags = new_rf
	if not is_tier1_active():
		timer_panel.visible = false
		_timer_running = false


## Retourne true si le Palier 1 (timer + distorsion focale) doit être actif.
func is_tier1_active() -> bool:
	if _red_flags < 1:
		return false
	if _red_flags == 1 and _tier1_calmed:
		return false
	return true


## Désactive temporairement le Palier 1 quand le joueur rassure le Date avec une bonne série.
func set_tier1_calmed(calmed: bool, show_banner: bool = true) -> void:
	_tier1_calmed = calmed
	if calmed and _red_flags == 1:
		_timer_running = false
		if show_banner:
			_show_calm_banner()
		else:
			timer_panel.visible = false


func _show_calm_banner() -> void:
	_calm_banner_id += 1
	var my_id: int = _calm_banner_id
	_showing_calm_banner = true
	timer_panel.visible = true
	timer_panel.scale = Vector2.ONE
	timer_bar.visible = false
	timer_label.text = "Ouf ! Elle se détend — stress apaisé !"
	timer_label.add_theme_color_override("font_color", CALM_TEXT_COLOR)

	await get_tree().create_timer(1.8).timeout
	if my_id != _calm_banner_id:
		return
	_showing_calm_banner = false
	timer_bar.visible = true
	if not _timer_running:
		timer_panel.visible = false


func start_question_timer() -> void:
	if not is_tier1_active():
		_timer_running = false
		if not _showing_calm_banner:
			timer_panel.visible = false
		return

	_showing_calm_banner = false
	timer_bar.visible = true
	_time_left = question_time_limit
	_timer_running = true
	timer_bar.max_value = question_time_limit
	timer_bar.value = _time_left
	timer_panel.visible = not _is_paused
	_update_timer_visuals(0.0)


func stop_question_timer() -> void:
	_timer_running = false
	if not _showing_calm_banner:
		timer_panel.visible = false
	timer_panel.scale = Vector2.ONE


func is_timer_running() -> bool:
	return _timer_running


func set_paused(paused: bool) -> void:
	_is_paused = paused
	if _is_paused:
		timer_panel.visible = false
	elif _timer_running and is_tier1_active():
		timer_panel.visible = true


func _process(delta: float) -> void:
	_pulse_time += delta
	var tier1_on: bool = is_tier1_active()

	# 1. Compte à rebours du Palier 1
	if _timer_running and not _is_paused and tier1_on:
		_time_left = maxf(_time_left - delta, 0.0)
		var urgency: float = clampf(1.0 - (_time_left / maxf(question_time_limit, 0.1)), 0.0, 1.0)
		_update_timer_visuals(urgency)

		if _time_left <= 0.0:
			_timer_running = false
			timer_panel.visible = false
			timer_panel.scale = Vector2.ONE
			question_timed_out.emit()

	# 2. Distorsion focale (shader + FOV caméra, plus progressive au Palier 1)
	var target_distortion: float = 0.0
	var target_fov: float = 0.0
	var pulse_value: float = 0.0

	if tier1_on and not _is_paused:
		var urgency: float = 0.15
		if _timer_running:
			urgency = clampf(1.0 - (_time_left / maxf(question_time_limit, 0.1)), 0.0, 1.0)

		var breath_speed: float = focal_breathing_speed + urgency * 3.0
		var breath: float = sin(_pulse_time * breath_speed)
		pulse_value = 0.5 + 0.5 * breath

		target_distortion = clampf(0.12 + urgency * 0.43, 0.0, 0.6)
		target_fov = (max_focal_fov_delta * (0.2 + urgency * 0.8)) + breath * focal_breathing_amplitude

	var smooth: float = clampf(delta * 5.0, 0.0, 1.0)
	_current_distortion = lerpf(_current_distortion, target_distortion, smooth)
	_current_fov_offset = lerpf(_current_fov_offset, target_fov, smooth)

	var fx_active: bool = _current_distortion > 0.01
	focal_distortion_rect.visible = fx_active
	if fx_active:
		_apply_focal_shader(_current_distortion, pulse_value)

	_apply_head_fov(_current_fov_offset)


func _update_timer_visuals(urgency: float) -> void:
	timer_bar.value = _time_left
	timer_label.text = "Elle s'impatiente...  %.1f s" % _time_left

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


func _apply_focal_shader(distortion: float, pulse_val: float) -> void:
	var mat := focal_distortion_rect.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("focal_distortion", distortion)
		mat.set_shader_parameter("pulse", pulse_val)


func _apply_head_fov(fov_offset: float) -> void:
	if head_node != null:
		head_node.set("stress_fov_offset", fov_offset)
