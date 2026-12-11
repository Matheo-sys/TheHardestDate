extends Node3D
## Gère l'apparition subtile du serveur (Sprite_P3) sur la gauche, le décalage caméra,
## le bouton de test et l'apparition des boissons/plats/desserts 3D sur la table.

## Émis quand on clique sur le bouton de test pour déclencher manuellement l'étape serveur suivante.
signal test_waiter_requested

const HeadScript = preload("res://script/camera/head.gd")

const TABLE_ITEM_SPECS: Dictionary = {
	"water": {
		"path": "res://assets/food_drinks/glass_of_water.glb",
		"slot": "drink",
		"axis": "height",
		"target_size": 0.15,
	},
	"cola": {
		"path": "res://assets/food_drinks/simple_cola_can.glb",
		"slot": "drink",
		"axis": "height",
		"target_size": 0.14,
		"extra": {
			"path": "res://assets/food_drinks/Whiskey-Glass.glb",
			"axis": "height",
			"target_size": 0.11,
			"offset": Vector3(0.11, 0.0, 0.02),
		},
	},
	"wine": {
		"path": "res://assets/food_drinks/wine_bottle_and_glass.glb",
		"slot": "drink",
		"axis": "height",
		"target_size": 0.28,
	},
	"pizza": {
		"path": "res://assets/food_drinks/pizza.glb",
		"slot": "dish",
		"axis": "width",
		"target_size": 0.28,
	},
	"caramel": {
		"path": "res://assets/food_drinks/caramel.glb",
		"slot": "dessert",
		"axis": "height",
		"target_size": 0.15,
	},
	"fruit_sunday": {
		"path": "res://assets/food_drinks/fresh_fruit_sunday.glb",
		"slot": "dessert",
		"axis": "height",
		"target_size": 0.18,
	},
}

@export var head_path: NodePath = ^"../Head"
@export var waiter_sprite_path: NodePath = ^"../Sprite_P3"
@export var test_button_path: NodePath = ^"../CanvasLayer/TestWaiterButton"
@export var player_drink_spot_path: NodePath = ^"../TableItems/PlayerDrinkSpot"
@export var date_drink_spot_path: NodePath = ^"../TableItems/DateDrinkSpot"
@export var player_dish_spot_path: NodePath = ^"../TableItems/PlayerDishSpot"
@export var date_dish_spot_path: NodePath = ^"../TableItems/DateDishSpot"
@export var player_dessert_spot_path: NodePath = ^"../TableItems/PlayerDessertSpot"
@export var date_dessert_spot_path: NodePath = ^"../TableItems/DateDessertSpot"

@export_group("Apparition serveur")
@export var slide_offset: Vector3 = Vector3(-0.75, 0.0, 0.25)
@export var focus_offset: Vector3 = Vector3(0.0, 0.15, 0.0)
@export var slide_in_duration: float = 0.45
@export var slide_out_duration: float = 0.35

@export_group("Bouche serveur")
@export var mouth_closed_texture: Texture2D = preload("res://assets/P3/D_Mouth_J1.png")
@export var mouth_open_texture: Texture2D = preload("res://assets/P3/D_Mouth_J2.png")
@export var mouth_flap_interval: float = 0.13

var head: HeadScript = null
var waiter_sprite: Sprite3D = null
var mouth_sprite: Sprite3D = null
var test_button: Button = null
var player_drink_spot: Node3D = null
var date_drink_spot: Node3D = null
var player_dish_spot: Node3D = null
var date_dish_spot: Node3D = null
var player_dessert_spot: Node3D = null
var date_dessert_spot: Node3D = null

var is_waiter_visible: bool = false
var _rest_pos: Vector3 = Vector3.ZERO
var _waiter_layers: Array[Sprite3D] = []
var _move_tween: Tween = null
var _spawned_by_slot: Dictionary = {}
var _is_talking: bool = false
var _talk_time_left: float = 0.0
var _mouth_flap_timer: float = 0.0
var _mouth_is_open: bool = false

## Initialise les références, cache le serveur hors-champ à gauche et connecte le bouton de test.
func _ready() -> void:
	head = get_node_or_null(head_path) as HeadScript
	waiter_sprite = get_node_or_null(waiter_sprite_path) as Sprite3D
	if waiter_sprite != null:
		mouth_sprite = waiter_sprite.get_node_or_null("Mouth") as Sprite3D
		if mouth_sprite != null and mouth_closed_texture != null:
			mouth_sprite.texture = mouth_closed_texture
	test_button = get_node_or_null(test_button_path) as Button
	player_drink_spot = get_node_or_null(player_drink_spot_path) as Node3D
	date_drink_spot = get_node_or_null(date_drink_spot_path) as Node3D
	player_dish_spot = get_node_or_null(player_dish_spot_path) as Node3D
	date_dish_spot = get_node_or_null(date_dish_spot_path) as Node3D
	player_dessert_spot = get_node_or_null(player_dessert_spot_path) as Node3D
	date_dessert_spot = get_node_or_null(date_dessert_spot_path) as Node3D

	if waiter_sprite != null:
		_rest_pos = waiter_sprite.position
		_collect_waiter_layers()
		waiter_sprite.position = _rest_pos + slide_offset
		_set_waiter_alpha(0.0)
		waiter_sprite.visible = false

	if test_button != null:
		test_button.focus_mode = Control.FOCUS_NONE
		test_button.pressed.connect(_on_test_button_pressed)

## Relais du clic sur le bouton de test serveur.
func _on_test_button_pressed() -> void:
	test_waiter_requested.emit()

## Met à jour l'animation de la bouche du serveur (alternance J1/J2) pendant qu'il parle.
func _process(delta: float) -> void:
	if not _is_talking or mouth_sprite == null:
		return
	_talk_time_left -= delta
	if _talk_time_left <= 0.0:
		stop_talking()
		return
	_mouth_flap_timer += delta
	if _mouth_flap_timer >= mouth_flap_interval:
		_mouth_flap_timer = 0.0
		_mouth_is_open = not _mouth_is_open
		mouth_sprite.texture = mouth_open_texture if _mouth_is_open else mouth_closed_texture

## Anime la bouche du serveur (alternance D_Mouth_J2 / D_Mouth_J1) pendant qu'il parle.
func start_talking(duration: float = 1.2) -> void:
	if mouth_sprite == null:
		return
	_is_talking = true
	_talk_time_left = maxf(duration, 0.2)
	_mouth_flap_timer = 0.0
	_mouth_is_open = true
	if mouth_open_texture != null:
		mouth_sprite.texture = mouth_open_texture

## Ferme la bouche du serveur.
func stop_talking() -> void:
	_is_talking = false
	_talk_time_left = 0.0
	_mouth_is_open = false
	if mouth_sprite != null and mouth_closed_texture != null:
		mouth_sprite.texture = mouth_closed_texture

## Décale la caméra vers la gauche et fait glisser subtilement le serveur en place.
func enter_waiter() -> void:
	if waiter_sprite == null:
		return
	is_waiter_visible = true
	if head != null:
		var waiter_parent: Node3D = waiter_sprite.get_parent() as Node3D
		var target_world_pos: Vector3 = waiter_parent.to_global(_rest_pos) if waiter_parent != null else _rest_pos
		head.set_qte_center_pos(target_world_pos + focus_offset, false, true)
	_animate_waiter_in()

## Fait repartir le serveur sur la gauche et ramène la caméra vers P1.
func exit_waiter(instant: bool = false) -> void:
	stop_talking()
	var was_visible: bool = is_waiter_visible
	is_waiter_visible = false
	if head != null and (was_visible or not instant):
		head.clear_qte_mode(true)
	if waiter_sprite == null:
		return
	if instant:
		if _move_tween != null and _move_tween.is_valid():
			_move_tween.kill()
		waiter_sprite.position = _rest_pos + slide_offset
		_set_waiter_alpha(0.0)
		waiter_sprite.visible = false
	else:
		_animate_waiter_out()

## Fait apparaître l'objet 3D choisi en double sur la table : un devant la fille et un devant le joueur.
func spawn_table_item(item_id: String, stage: String = "") -> void:
	# Au moment du dessert, on débarrasse les deux pizzas précédentes (même si "pas de dessert")
	if stage == "dessert":
		_clear_slot("dish")
		_clear_slot("dessert")

	if item_id.is_empty() or not TABLE_ITEM_SPECS.has(item_id):
		return

	var spec: Dictionary = TABLE_ITEM_SPECS[item_id] as Dictionary
	var slot: String = str(spec.get("slot", "dish"))
	var spots: Array[Node3D] = _get_spots_for_slot(slot)
	if spots.is_empty():
		return

	_clear_slot(slot)

	var model_path: String = str(spec.get("path", ""))
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		push_warning("WaiterEvent: asset introuvable -> %s" % model_path)
		return

	var packed: PackedScene = load(model_path) as PackedScene
	if packed == null:
		return

	var spawned_nodes: Array[Node3D] = []
	for i in range(spots.size()):
		var spot: Node3D = spots[i]
		if spot == null:
			continue
		var holder: Node3D = _instantiate_normalized_item(packed, item_id, spec, i)
		if holder == null:
			continue
		spot.add_child(holder)
		spawned_nodes.append(holder)

		# Petite apparition fluide décalée (la fille puis le joueur)
		holder.scale = Vector3(0.01, 0.01, 0.01)
		var pop: Tween = create_tween()
		if i > 0:
			pop.tween_interval(0.08 * float(i))
		pop.tween_property(holder, "scale", Vector3.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_spawned_by_slot[slot] = spawned_nodes

## Instancie un modèle 3D, normalise sa taille via son AABB et ajoute son éventuel objet compagnon.
func _instantiate_normalized_item(packed: PackedScene, item_id: String, spec: Dictionary, index: int) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Item_%s_%d" % [item_id, index]
	var model_inst: Node = packed.instantiate()
	var model_3d: Node3D = model_inst as Node3D
	if model_3d == null:
		model_inst.queue_free()
		holder.queue_free()
		return null

	holder.add_child(model_3d)

	# Normalise la taille et pose la base du modèle exactement à y = 0 du Marker3D
	var aabb: AABB = _compute_aabb(model_3d, Transform3D.IDENTITY)
	if aabb.size.length_squared() > 0.000001:
		var axis: String = str(spec.get("axis", "height"))
		var target_size: float = float(spec.get("target_size", 0.2))
		var ref_dim: float = aabb.size.y if axis == "height" else maxf(aabb.size.x, aabb.size.z)
		if ref_dim > 0.0001:
			var scale_factor: float = target_size / ref_dim
			model_3d.scale = Vector3.ONE * scale_factor
			var center_x: float = aabb.position.x + aabb.size.x * 0.5
			var center_z: float = aabb.position.z + aabb.size.z * 0.5
			var bottom_y: float = aabb.position.y
			model_3d.position = Vector3(-center_x * scale_factor, -bottom_y * scale_factor, -center_z * scale_factor)

	# Ajoute un éventuel objet compagnon (ex: verre vide à côté de la canette de coca)
	var extra_spec: Variant = spec.get("extra", null)
	if extra_spec is Dictionary:
		var extra_dict: Dictionary = extra_spec as Dictionary
		var extra_path: String = str(extra_dict.get("path", ""))
		if not extra_path.is_empty() and ResourceLoader.exists(extra_path):
			var extra_packed: PackedScene = load(extra_path) as PackedScene
			if extra_packed != null:
				var extra_inst: Node = extra_packed.instantiate()
				var extra_3d: Node3D = extra_inst as Node3D
				if extra_3d != null:
					var extra_holder := Node3D.new()
					extra_holder.name = "Extra_%s_%d" % [item_id, index]
					extra_holder.position = extra_dict.get("offset", Vector3(0.11, 0.0, 0.02))
					extra_holder.add_child(extra_3d)
					var extra_aabb: AABB = _compute_aabb(extra_3d, Transform3D.IDENTITY)
					if extra_aabb.size.length_squared() > 0.000001:
						var e_axis: String = str(extra_dict.get("axis", "height"))
						var e_target: float = float(extra_dict.get("target_size", 0.11))
						var e_ref: float = extra_aabb.size.y if e_axis == "height" else maxf(extra_aabb.size.x, extra_aabb.size.z)
						if e_ref > 0.0001:
							var e_scale: float = e_target / e_ref
							extra_3d.scale = Vector3.ONE * e_scale
							var ecx: float = extra_aabb.position.x + extra_aabb.size.x * 0.5
							var ecz: float = extra_aabb.position.z + extra_aabb.size.z * 0.5
							extra_3d.position = Vector3(-ecx * e_scale, -extra_aabb.position.y * e_scale, -ecz * e_scale)
					holder.add_child(extra_holder)
				else:
					extra_inst.queue_free()

	return holder

## Supprime tous les objets posés sur la table (au relancement d'une partie).
func clear_table_items() -> void:
	for slot in ["drink", "dish", "dessert"]:
		_clear_slot(slot)

## Supprime les objets 3D actuellement posés dans un emplacement donné (drink, dish ou dessert).
func _clear_slot(slot: String) -> void:
	if _spawned_by_slot.has(slot):
		var existing: Variant = _spawned_by_slot[slot]
		if existing is Array:
			for node in existing:
				if node is Node and is_instance_valid(node):
					(node as Node).queue_free()
		elif existing is Node and is_instance_valid(existing):
			(existing as Node).queue_free()
		_spawned_by_slot.erase(slot)

## Retourne les repères 3D (côté fille et côté joueur) correspondant à un emplacement de table.
func _get_spots_for_slot(slot: String) -> Array[Node3D]:
	var spots: Array[Node3D] = []
	match slot:
		"drink":
			if date_drink_spot != null:
				spots.append(date_drink_spot)
			if player_drink_spot != null:
				spots.append(player_drink_spot)
		"dessert":
			var d_spot: Node3D = date_dessert_spot if date_dessert_spot != null else date_dish_spot
			var p_spot: Node3D = player_dessert_spot if player_dessert_spot != null else player_dish_spot
			if d_spot != null:
				spots.append(d_spot)
			if p_spot != null:
				spots.append(p_spot)
		_:
			if date_dish_spot != null:
				spots.append(date_dish_spot)
			if player_dish_spot != null:
				spots.append(player_dish_spot)
	return spots

## Calcule récursivement la boîte englobante (AABB) d'un modèle 3D pour le mettre à la bonne échelle.
func _compute_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var xform: Transform3D = parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	var result := AABB()
	var has_aabb: bool = false
	if node is VisualInstance3D:
		result = xform * (node as VisualInstance3D).get_aabb()
		has_aabb = true
	for child in node.get_children():
		var child_aabb: AABB = _compute_aabb(child, xform)
		if child_aabb.size != Vector3.ZERO:
			if not has_aabb:
				result = child_aabb
				has_aabb = true
			else:
				result = result.merge(child_aabb)
	return result

## Récupère Sprite_P3 et tous ses calques enfants (Cloth, Eyes, Mouth) pour animer leur transparence.
func _collect_waiter_layers() -> void:
	_waiter_layers.clear()
	if waiter_sprite == null:
		return
	_waiter_layers.append(waiter_sprite)
	for child in waiter_sprite.get_children():
		if child is Sprite3D:
			_waiter_layers.append(child as Sprite3D)

## Applique une opacité (alpha) uniforme à tous les calques du serveur.
func _set_waiter_alpha(alpha: float) -> void:
	for layer in _waiter_layers:
		if is_instance_valid(layer):
			var col: Color = layer.modulate
			col.a = alpha
			layer.modulate = col

## Fait glisser le serveur depuis la gauche jusqu'à sa position finale avec un fondu d'apparition.
func _animate_waiter_in() -> void:
	if waiter_sprite == null:
		return
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	waiter_sprite.position = _rest_pos + slide_offset
	_set_waiter_alpha(0.0)
	waiter_sprite.visible = true

	_move_tween = create_tween().set_parallel(true)
	_move_tween.tween_property(waiter_sprite, "position", _rest_pos, slide_in_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_method(_set_waiter_alpha, 0.0, 1.0, slide_in_duration * 0.85)

## Fait repartir le serveur vers la gauche en fondu puis le masque à la fin de l'animation.
func _animate_waiter_out() -> void:
	if waiter_sprite == null:
		return
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()

	_move_tween = create_tween().set_parallel(true)
	_move_tween.tween_property(waiter_sprite, "position", _rest_pos + slide_offset, slide_out_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_move_tween.tween_method(_set_waiter_alpha, 1.0, 0.0, slide_out_duration)
	_move_tween.chain().tween_callback(func() -> void:
		if is_instance_valid(waiter_sprite) and not is_waiter_visible:
			waiter_sprite.visible = false
	)
