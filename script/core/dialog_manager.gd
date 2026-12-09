#class_name DialogueManager
#extends Node
### Charge les questions depuis questions.json et pioche aléatoirement sans répétition immédiate.
#
#@export_file("*.json") var questions_file_path: String = "res://data/questions.json"
#
#var _all_questions: Array[Dictionary] = []
#var _deck: Array[Dictionary] = []
#var _last_question_id: String = ""
#
#
#func _ready() -> void:
	#load_questions()
#
#
#func load_questions() -> void:
	#_all_questions.clear()
#
	#if not FileAccess.file_exists(questions_file_path):
		#push_error("DialogueManager: fichier introuvable -> %s" % questions_file_path)
		#return
#
	#var file := FileAccess.open(questions_file_path, FileAccess.READ)
	#var parsed: Variant = JSON.parse_string(file.get_as_text())
#
	#if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("questions"):
		#push_error("DialogueManager: JSON invalide dans %s" % questions_file_path)
		#return
#
	#for item in parsed["questions"]:
		#if item is Dictionary:
			#_all_questions.append(item)
#
	#reset_deck()
#
#
#func reset_deck() -> void:
	#_deck = _all_questions.duplicate(true)
	#_deck.shuffle()
#
	## Évite de retomber tout de suite sur la même question lors d'un remélange
	#if _deck.size() > 1 and str(_deck[0].get("id", "")) == _last_question_id:
		#var first: Dictionary = _deck.pop_front()
		#_deck.append(first)
#
#
#func get_next_question() -> Dictionary:
	#if _all_questions.is_empty():
		#return {}
#
	#if _deck.is_empty():
		#reset_deck()
#
	#var question: Dictionary = _deck.pop_front()
	#_last_question_id = str(question.get("id", ""))
	#return question

class_name DialogueManager
extends Node
## Charge les questions depuis questions.json et pioche aléatoirement sans répétition immédiate.

@export_file("*.json") var questions_file_path: String = "res://data/questions.json"

# Récupère automatiquement votre nœud Sprite3D dans la scène principale
@onready var personnage_p1 = get_tree().current_scene.get_node("Sprite3D")

var _all_questions: Array[Dictionary] = []
var _deck: Array[Dictionary] = []
var _last_question_id: String = ""


func _ready() -> void:
	load_questions()


func load_questions() -> void:
	_all_questions.clear()

	if not FileAccess.file_exists(questions_file_path):
		push_error("DialogueManager: fichier introuvable -> %s" % questions_file_path)
		return

	var file := FileAccess.open(questions_file_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())

	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("questions"):
		push_error("DialogueManager: JSON invalide dans %s" % questions_file_path)
		return

	for item in parsed["questions"]:
		if item is Dictionary:
			_all_questions.append(item)

	reset_deck()


func reset_deck() -> void:
	_deck = _all_questions.duplicate(true)
	_deck.shuffle()

	if _deck.size() > 1 and str(_deck[0].get("id", "")) == _last_question_id:
		var first: Dictionary = _deck.pop_front()
		_deck.append(first)


func get_next_question() -> Dictionary:
	if _all_questions.is_empty():
		return {}

	if _deck.is_empty():
		reset_deck()

	var question: Dictionary = _deck.pop_front()
	_last_question_id = str(question.get("id", ""))
	return question


# À appeler quand le joueur clique sur un choix (A, Z ou E)
func appliquer_choix(choix: Dictionary, red_flags_actuels: int = 0) -> void:
	if personnage_p1 == null:
		return

	# 1. Change immédiatement le visage selon le "mood" du choix sélectionné
	var mood: String = str(choix.get("mood", "neutral"))
	personnage_p1.changer_etat(mood)

	# 2. Attend 2 secondes pendant la réaction, puis remet un état par défaut
	await get_tree().create_timer(2.0).timeout

	if red_flags_actuels >= 1:
		personnage_p1.changer_etat("annoyed") # Reste sur Angry dès 1 Red Flag
	else:
		personnage_p1.changer_etat("neutral") # Revient sur Neutral
