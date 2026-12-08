class_name SweatDropsLayer
extends Control
## Dessine des gouttes de sueur translucides qui glissent sur l'écran et s'essuient avec un flash de balayage.

@export var drop_count: int = 22

var sweat_intensity: float = 0.0:
	set(value):
		sweat_intensity = clampf(value, 0.0, 1.0)
		visible = sweat_intensity > 0.01 or _wipe_flash > 0.01
		queue_redraw()

var _drops: Array[Dictionary] = []
var _wipe_flash: float = 0.0
var _wipe_dir: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_generate_drops()
	visible = false


func _generate_drops() -> void:
	_drops.clear()
	for i in range(drop_count):
		_drops.append({
			"nx": randf_range(0.05, 0.95),
			"ny": randf_range(0.02, 0.92),
			"radius": randf_range(7.0, 18.0),
			"speed": randf_range(0.035, 0.11),
			"threshold": float(i) / float(maxi(drop_count, 1)),
		})


## Déclenche un effet visuel de balayage horizontal quand le joueur appuie sur SHIFT.
func trigger_wipe() -> void:
	_wipe_flash = 1.0
	_wipe_dir = -_wipe_dir
	# Décale légèrement les gouttes restantes comme si on les balayait
	for drop in _drops:
		drop["nx"] = wrapf(float(drop["nx"]) + _wipe_dir * 0.08, 0.03, 0.97)
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return

	var needs_redraw: bool = false
	if sweat_intensity > 0.01:
		for drop in _drops:
			var speed: float = float(drop["speed"]) * (0.6 + sweat_intensity * 0.8)
			drop["ny"] = float(drop["ny"]) + speed * delta
			if float(drop["ny"]) > 1.06:
				drop["ny"] = -0.05
				drop["nx"] = randf_range(0.05, 0.95)
		needs_redraw = true

	if _wipe_flash > 0.0:
		_wipe_flash = maxf(_wipe_flash - delta * 4.5, 0.0)
		needs_redraw = true
		if _wipe_flash <= 0.0 and sweat_intensity <= 0.01:
			visible = false

	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	var view_size: Vector2 = size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		return

	# Légère buée humide globale par-dessus l'interface pour gêner la lecture
	if sweat_intensity > 0.01:
		var mist_alpha: float = sweat_intensity * 0.22
		draw_rect(Rect2(Vector2.ZERO, view_size), Color(0.84, 0.92, 0.98, mist_alpha))

		for drop in _drops:
			var thresh: float = float(drop["threshold"]) * 0.75
			if sweat_intensity <= thresh:
				continue
			var local_alpha: float = clampf((sweat_intensity - thresh) / 0.25, 0.0, 1.0)
			var pos := Vector2(float(drop["nx"]) * view_size.x, float(drop["ny"]) * view_size.y)
			var r: float = float(drop["radius"]) * (0.75 + 0.25 * local_alpha)

			# Traînée humide au-dessus de la goutte
			draw_line(
				pos + Vector2(0.0, -r * 2.6),
				pos + Vector2(0.0, -r * 0.5),
				Color(0.86, 0.94, 1.0, 0.16 * local_alpha),
				r * 0.45
			)
			# Contour doux + corps de la goutte
			draw_circle(pos + Vector2(1.5, 2.0), r * 1.02, Color(0.15, 0.24, 0.34, 0.18 * local_alpha))
			draw_circle(pos, r, Color(0.78, 0.91, 1.0, 0.42 * local_alpha))
			# Pointe supérieure de goutte (forme larme)
			var tip_pts := PackedVector2Array([
				pos + Vector2(-r * 0.72, -r * 0.2),
				pos + Vector2(0.0, -r * 1.55),
				pos + Vector2(r * 0.72, -r * 0.2),
			])
			draw_colored_polygon(tip_pts, Color(0.78, 0.91, 1.0, 0.40 * local_alpha))
			# Reflet spéculaire blanc brillant
			draw_circle(pos + Vector2(-r * 0.3, -r * 0.22), r * 0.26, Color(1.0, 1.0, 1.0, 0.75 * local_alpha))

	# Bande de balayage rapide lors de l'appui sur SHIFT
	if _wipe_flash > 0.01:
		var progress: float = 1.0 - _wipe_flash
		var band_w: float = view_size.x * 0.28
		var band_x: float = lerpf(-band_w, view_size.x, progress) if _wipe_dir > 0.0 else lerpf(view_size.x, -band_w, progress)
		draw_rect(
			Rect2(Vector2(band_x, 0.0), Vector2(band_w, view_size.y)),
			Color(1.0, 1.0, 1.0, 0.24 * _wipe_flash)
		)
