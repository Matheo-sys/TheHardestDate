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


func _ready() -> void:
	changer_etat("neutral")


func changer_etat(etat: String) -> void:
	var nom_cible: String = CORRESPONDANCE_MOOD.get(etat, etat)

	if TEXTURES_PAR_NOM.has(nom_cible):
		texture = TEXTURES_PAR_NOM[nom_cible]
	else:
		push_warning("Texture introuvable pour : '" + etat + "' (cible : '" + nom_cible + "')")
