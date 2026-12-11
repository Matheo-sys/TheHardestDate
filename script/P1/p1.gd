#extends Sprite3D
#
#const CHEMIN_SPRITES: String = "res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/"
#
## Correspondance exacte entre les "mood" de questions.json et vos fichiers PNG
#const CORRESPONDANCE_MOOD: Dictionary = {
	#"happy": "Pleased",
	#"neutral": "Neutral",
	#"disgusted": "Shock",
	#"annoyed": "Angry"
#}
#
#var textures_chargees: Dictionary = {}
#
#func _ready() -> void:
	#charger_tous_les_sprites()
	#changer_etat("neutral")
#
#func charger_tous_les_sprites() -> void:
	#var dir = DirAccess.open(CHEMIN_SPRITES)
	#if dir == null:
		#push_error("Dossier introuvable : " + CHEMIN_SPRITES)
		#return
	#
	#dir.list_dir_begin()
	#var nom_fichier = dir.get_next()
	#while nom_fichier != "":
		#if not dir.current_is_dir() and nom_fichier.ends_with(".png"):
			#var nom_sans_ext = nom_fichier.get_basename()
			#textures_chargees[nom_sans_ext] = load(CHEMIN_SPRITES + nom_fichier)
		#nom_fichier = dir.get_next()
	#dir.list_dir_end()
#
#func changer_etat(etat: String) -> void:
	#var nom_cible: String = CORRESPONDANCE_MOOD.get(etat, etat)
	#
	#if textures_chargees.has(nom_cible):
		## Modifie directement la propriété texture de ce Sprite3D
		#texture = textures_chargees[nom_cible]
	#else:
		#push_warning("Texture introuvable pour : '" + etat + "' (cible : '" + nom_cible + "')")

extends Sprite3D

# Préchargement direct (fonctionne aussi dans les builds exportés .app / .dmg / .pck,
# contrairement à DirAccess qui ne voit que les fichiers .png.import après export)
const TEXTURES_PAR_NOM: Dictionary = {
	"Pleased": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Pleased.png"),
	"Doki": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Doki.png"),
	"EmbarassedHappy": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/EmbarassedHappy.png"),
	"Neutral": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Neutral.png"),
	"NeutralEyesClosed": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/NeutralEyesClosed.png"),
	"Sheepish": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Sheepish.png"),
	"Sad": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Sad.png"),
	"Shock": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Shock.png"),
	"Angry": preload("res://assets/P1/duokhay_Green_Girl_Sprite/Sprites/Angry.png"),
}

# Correspondance complète entre les "mood" de questions.json et tes 9 fichiers PNG
const CORRESPONDANCE_MOOD: Dictionary = {
	"happy": "Pleased",
	"love": "Doki",
	"blush": "EmbarassedHappy",
	"neutral": "Neutral",
	"calm": "NeutralEyesClosed",
	"shy": "Sheepish",
	"sad": "Sad",
	"disgusted": "Shock",
	"annoyed": "Angry",
}


const POSITIVE_MOODS: Array[String] = ["Pleased", "Doki", "EmbarassedHappy"]
const NEGATIVE_MOODS: Array[String] = ["Angry", "Shock", "Sad"]

var _base_pos: Vector3 = Vector3.ZERO
var _base_scale: Vector3 = Vector3.ONE
var _current_mood_name: String = ""
var _react_tween: Tween = null


func _ready() -> void:
	_base_pos = position
	_base_scale = scale
	changer_etat("neutral")


func changer_etat(etat: String) -> void:
	var nom_cible: String = CORRESPONDANCE_MOOD.get(etat, etat)

	if TEXTURES_PAR_NOM.has(nom_cible):
		var changed: bool = nom_cible != _current_mood_name
		_current_mood_name = nom_cible
		texture = TEXTURES_PAR_NOM[nom_cible]
		if changed:
			_play_reaction_motion(nom_cible)
	else:
		push_warning("Texture introuvable pour : '" + etat + "' (cible : '" + nom_cible + "')")


func _play_reaction_motion(mood_name: String) -> void:
	if _react_tween != null and _react_tween.is_valid():
		_react_tween.kill()
	position = _base_pos
	scale = _base_scale

	if mood_name in NEGATIVE_MOODS:
		# Petit sursaut sec latéral sur une mauvaise réponse / Red Flag
		_react_tween = create_tween()
		_react_tween.tween_property(self, "position:x", _base_pos.x - 0.025, 0.045)
		_react_tween.tween_property(self, "position:x", _base_pos.x + 0.025, 0.055)
		_react_tween.tween_property(self, "position:x", _base_pos.x - 0.012, 0.05)
		_react_tween.tween_property(self, "position:x", _base_pos.x, 0.07).set_trans(Tween.TRANS_SINE)
	elif mood_name in POSITIVE_MOODS:
		# Rebond doux et enthousiaste sur une bonne réponse
		_react_tween = create_tween()
		_react_tween.tween_property(self, "position:y", _base_pos.y + 0.026, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_react_tween.parallel().tween_property(self, "scale", Vector3(_base_scale.x * 0.985, _base_scale.y * 1.03, _base_scale.z), 0.10)
		_react_tween.tween_property(self, "position:y", _base_pos.y, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_react_tween.parallel().tween_property(self, "scale", _base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# Micro-respiration discrète au changement d'expression neutre
		_react_tween = create_tween()
		_react_tween.tween_property(self, "scale", Vector3(_base_scale.x * 1.012, _base_scale.y * 1.012, _base_scale.z), 0.08).set_trans(Tween.TRANS_SINE)
		_react_tween.tween_property(self, "scale", _base_scale, 0.12).set_trans(Tween.TRANS_SINE)
