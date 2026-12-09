class_name DialogueManager
extends Node
## Charge les dialogues d'introduction, les transitions et les questions depuis questions.json.
## Regroupe les questions par phase (1 = début, 2 = milieu, 3 = fin de date) et mélange dans chaque phase.

@export_file("*.json") var questions_file_path: String = "res://data/questions.json"

var _intro_lines: Array[Dictionary] = []
var _all_transitions: Array[Dictionary] = []
var _transition_deck: Array[Dictionary] = []
var _all_questions: Array[Dictionary] = []
var _deck: Array[Dictionary] = []
var _last_question_id: String = ""


func _ready() -> void:
	load_questions()


func load_questions() -> void:
	_intro_lines.clear()
	_all_transitions.clear()
	_all_questions.clear()

	if not FileAccess.file_exists(questions_file_path):
		push_error("DialogueManager: fichier introuvable -> %s" % questions_file_path)
		return

	var file := FileAccess.open(questions_file_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())

	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("questions"):
		push_error("DialogueManager: JSON invalide dans %s" % questions_file_path)
		return

	for line in parsed.get("intro_lines", []):
		if line is Dictionary:
			_intro_lines.append(line)
		elif line is String:
			_intro_lines.append({ "text": line, "mood": "neutral" })

	for tr in parsed.get("transitions", []):
		if tr is Dictionary:
			_all_transitions.append(tr)
		elif tr is String:
			_all_transitions.append({ "text": tr, "mood": "neutral" })

	for item in parsed["questions"]:
		if item is Dictionary:
			_all_questions.append(item)

	reset_deck()


func reset_deck() -> void:
	_deck.clear()

	# Regroupe les questions par phase (1 = début, 2 = milieu, 3 = fin de date)
	# puis mélange aléatoirement à l'intérieur de chaque phase
	var by_phase: Dictionary = {}
	for q in _all_questions:
		var phase: int = int(q.get("phase", 2))
		if not by_phase.has(phase):
			by_phase[phase] = []
		(by_phase[phase] as Array).append(q.duplicate(true))

	var phases: Array = by_phase.keys()
	phases.sort()

	for phase in phases:
		var bucket: Array = by_phase[phase]
		bucket.shuffle()
		for item in bucket:
			_deck.append(item)

	# Évite de retomber tout de suite sur la même question lors d'un remélange
	if _deck.size() > 1 and str(_deck[0].get("id", "")) == _last_question_id:
		var first: Dictionary = _deck.pop_front()
		_deck.append(first)

	_transition_deck = _all_transitions.duplicate(true)
	_transition_deck.shuffle()


func get_intro_lines() -> Array[Dictionary]:
	return _intro_lines.duplicate(true)


func get_next_transition() -> Dictionary:
	if _all_transitions.is_empty():
		return {}
	if _transition_deck.is_empty():
		_transition_deck = _all_transitions.duplicate(true)
		_transition_deck.shuffle()
	return _transition_deck.pop_front()


func get_next_question() -> Dictionary:
	if _all_questions.is_empty():
		return {}

	if _deck.is_empty():
		reset_deck()

	var question: Dictionary = _deck.pop_front()
	_last_question_id = str(question.get("id", ""))
	return question
