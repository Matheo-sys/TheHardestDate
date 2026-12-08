class_name DialogueManager
extends Node
## Charge les questions depuis questions.json et pioche aléatoirement sans répétition immédiate.

@export_file("*.json") var questions_file_path: String = "res://data/questions.json"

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

	# Évite de retomber tout de suite sur la même question lors d'un remélange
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
