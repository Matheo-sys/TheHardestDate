class_name CharmHUD
extends Control
## HUD autonome : Jauge de Charme (0-100, départ 50) + 4 Cœurs animés pour les Red Flags.

signal charm_changed(current_charm: float, max_charm: float)
signal red_flags_changed(current_red_flags: int, max_red_flags: int)
signal charm_maxed
signal charm_depleted
signal red_flags_maxed

const HEART_FRAME_COUNT: int = 5
const HEART_FRAME_SIZE: Vector2 = Vector2(17, 17)

@export_group("Équilibrage")
@export var start_charm: float = 50.0
@export var max_charm: float = 100.0
@export var max_red_flags: int = 4

@export_group("Visuels")
@export var heart_sheet: Texture2D  # Glisser heart_animated_2.png ici dans l'Inspecteur
@export var bar_tween_duration: float = 0.25
@export var heart_break_frame_time: float = 0.08
@export var stun_sfx_volume_db: float = -10.0
@export var muffled_cutoff_hz: float = 2600.0

@export_group("Debug")
@export var test_on_ready: bool = true  # Permet de tester la scène seule avec Cmd+B

@onready var charm_bar: TextureProgressBar = %CharmBar
@onready var heart_nodes: Array[TextureRect] = [%Heart1, %Heart2, %Heart3, %Heart4]
@onready var heart_break_audio: AudioStreamPlayer = get_node_or_null("HeartBreakAudio") as AudioStreamPlayer

var charm: float = 50.0
var red_flags: int = 0

var _heart_frames: Array[AtlasTexture] = []
var _bar_tween: Tween
var _stun_fade_tween: Tween
var _reset_id: int = 0


func _ready() -> void:
	_setup_muffled_audio_bus()
	_build_heart_frames()
	charm_bar.min_value = 0.0
	charm_bar.max_value = max_charm
	reset()


## Remet la jauge à 50 % et les 4 cœurs pleins.
func reset() -> void:
	_reset_id += 1
	charm = clampf(start_charm, 0.0, max_charm)
	red_flags = 0

	if _bar_tween:
		_bar_tween.kill()
	stop_stun_audio(0.0)
	charm_bar.value = charm

	for heart in heart_nodes:
		_set_heart_frame(heart, 0)

	charm_changed.emit(charm, max_charm)
	red_flags_changed.emit(red_flags, max_red_flags)


## Modifie le charme avec une animation fluide (pour les réponses de dialogue).
func add_charm(delta: float) -> void:
	var previous: float = charm
	charm = clampf(charm + delta, 0.0, max_charm)

	if _bar_tween:
		_bar_tween.kill()
	_bar_tween = create_tween()
	_bar_tween.tween_property(charm_bar, "value", charm, bar_tween_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if delta != 0.0:
		_spawn_charm_delta_popup(delta)

	charm_changed.emit(charm, max_charm)

	if charm >= max_charm and previous < max_charm:
		charm_maxed.emit()
	elif charm <= 0.0 and previous > 0.0:
		charm_depleted.emit()


## Baisse le charme en continu sans tween (prêt pour le futur QTE Téléphone).
func drain_charm(amount: float) -> void:
	var previous: float = charm
	charm = clampf(charm - absf(amount), 0.0, max_charm)
	charm_bar.value = charm
	charm_changed.emit(charm, max_charm)

	if charm <= 0.0 and previous > 0.0:
		charm_depleted.emit()


## Ajoute un Red Flag et lance l'animation de fissure sur le cœur perdu.
func add_red_flag(amount: int = 1) -> void:
	if amount <= 0 or red_flags >= max_red_flags:
		return

	var old_rf: int = red_flags
	red_flags = clampi(red_flags + amount, 0, max_red_flags)
	red_flags_changed.emit(red_flags, max_red_flags)

	if heart_break_audio != null:
		if _stun_fade_tween != null and _stun_fade_tween.is_valid():
			_stun_fade_tween.kill()
		heart_break_audio.stop()
		heart_break_audio.volume_db = stun_sfx_volume_db
		heart_break_audio.play(0.0)

	# Casse les cœurs de droite à gauche (Heart4 -> Heart3 -> Heart2 -> Heart1)
	for step in range(old_rf + 1, red_flags + 1):
		var heart_index: int = max_red_flags - step
		if heart_index >= 0 and heart_index < heart_nodes.size():
			_animate_heart_break(heart_nodes[heart_index], _reset_id)
			_shake_heart(heart_nodes[heart_index])

	if red_flags >= max_red_flags:
		red_flags_maxed.emit()


## Retire un Red Flag (ex: série de bonnes réponses) et répare visuellement le dernier cœur perdu.
func remove_red_flag(amount: int = 1) -> void:
	if amount <= 0 or red_flags <= 0:
		return

	var old_rf: int = red_flags
	red_flags = clampi(red_flags - amount, 0, max_red_flags)
	red_flags_changed.emit(red_flags, max_red_flags)

	# Répare les cœurs dans l'ordre inverse de leur casse
	for step in range(old_rf, red_flags, -1):
		var heart_index: int = max_red_flags - step
		if heart_index >= 0 and heart_index < heart_nodes.size():
			_animate_heart_heal(heart_nodes[heart_index], _reset_id)


func _setup_muffled_audio_bus() -> void:
	if heart_break_audio == null:
		return
	var bus_idx: int = AudioServer.get_bus_index("MuffledSFX")
	if bus_idx == -1:
		bus_idx = AudioServer.bus_count
		AudioServer.add_bus(bus_idx)
		AudioServer.set_bus_name(bus_idx, "MuffledSFX")
		AudioServer.set_bus_send(bus_idx, "Master")
		var lowpass := AudioEffectLowPassFilter.new()
		lowpass.cutoff_hz = muffled_cutoff_hz
		lowpass.resonance = 0.5
		lowpass.db = AudioEffectFilter.FILTER_6DB
		AudioServer.add_bus_effect(bus_idx, lowpass)
	heart_break_audio.bus = "MuffledSFX"
	heart_break_audio.volume_db = stun_sfx_volume_db


## Baisse progressivement puis coupe le son de flashbang (ex: écran de fin / défaite).
func stop_stun_audio(fade_duration: float = 0.25) -> void:
	if _stun_fade_tween != null and _stun_fade_tween.is_valid():
		_stun_fade_tween.kill()
	if heart_break_audio == null:
		return
	if fade_duration <= 0.0 or not heart_break_audio.playing:
		heart_break_audio.stop()
		heart_break_audio.volume_db = stun_sfx_volume_db
		return
	_stun_fade_tween = create_tween()
	_stun_fade_tween.tween_property(heart_break_audio, "volume_db", -55.0, fade_duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_stun_fade_tween.tween_callback(func() -> void:
		if heart_break_audio != null:
			heart_break_audio.stop()
			heart_break_audio.volume_db = stun_sfx_volume_db
	)


func _build_heart_frames() -> void:
	_heart_frames.clear()
	if heart_sheet == null:
		push_warning("CharmHUD: glisse heart_animated_2.png dans la propriété 'Heart Sheet' de l'Inspecteur !")
		return

	for i in range(HEART_FRAME_COUNT):
		var atlas := AtlasTexture.new()
		atlas.atlas = heart_sheet
		atlas.region = Rect2(Vector2(i * HEART_FRAME_SIZE.x, 0.0), HEART_FRAME_SIZE)
		_heart_frames.append(atlas)


func _set_heart_frame(heart: TextureRect, frame_index: int) -> void:
	if frame_index >= 0 and frame_index < _heart_frames.size():
		heart.texture = _heart_frames[frame_index]


func _animate_heart_break(heart: TextureRect, generation: int) -> void:
	for frame in range(1, HEART_FRAME_COUNT):
		if not is_inside_tree():
			return
		var tree: SceneTree = get_tree()
		if tree == null:
			return
		await tree.create_timer(heart_break_frame_time).timeout
		if not is_inside_tree() or generation != _reset_id:
			return
		_set_heart_frame(heart, frame)


func _animate_heart_heal(heart: TextureRect, generation: int) -> void:
	for frame in range(HEART_FRAME_COUNT - 2, -1, -1):
		if not is_inside_tree():
			return
		var tree: SceneTree = get_tree()
		if tree == null:
			return
		await tree.create_timer(heart_break_frame_time).timeout
		if not is_inside_tree() or generation != _reset_id:
			return
		_set_heart_frame(heart, frame)


func _shake_heart(heart: TextureRect) -> void:
	if heart == null:
		return
	heart.pivot_offset = heart.size * 0.5
	var tw: Tween = create_tween()
	tw.tween_property(heart, "rotation_degrees", -14.0, 0.05)
	tw.tween_property(heart, "rotation_degrees", 12.0, 0.06)
	tw.tween_property(heart, "rotation_degrees", -7.0, 0.06)
	tw.tween_property(heart, "rotation_degrees", 0.0, 0.08).set_trans(Tween.TRANS_SINE)


func _spawn_charm_delta_popup(delta: float) -> void:
	if charm_bar == null:
		return
	var lbl := Label.new()
	var rounded: int = int(round(delta))
	lbl.text = ("+%d%%" % rounded) if rounded > 0 else ("%d%%" % rounded)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.62, 1.0) if delta > 0.0 else Color(1.0, 0.36, 0.38, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.04, 0.92))
	lbl.add_theme_constant_override("outline_size", 5)
	add_child(lbl)

	var bar_rect: Rect2 = charm_bar.get_global_rect()
	lbl.global_position = Vector2(bar_rect.end.x + 12.0, bar_rect.position.y + 4.0)
	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 24.0, 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.78).set_delay(0.18).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(lbl.queue_free)


# --- Test autonome (uniquement si on lance CharmHUD seule avec Cmd+B) ---
func _unhandled_input(event: InputEvent) -> void:
	if not test_on_ready or get_tree().current_scene != self:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_UP:
			add_charm(8.0)
			print("Charme +8 -> %.0f%%" % charm)
		elif event.keycode == KEY_DOWN:
			add_charm(-12.0)
			add_red_flag(1)
			print("Red Flag ! (%d/%d) | Charme -> %.0f%%" % [red_flags, max_red_flags, charm])
		elif event.keycode == KEY_R:
			reset()
			print("Reset HUD !")
