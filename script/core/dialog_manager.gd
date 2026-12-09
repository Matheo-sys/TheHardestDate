class_name DialogueManager
extends Node
## Charge les dialogues d'introduction, les transitions, les questions de P1 et les 4 étapes du serveur.
## Regroupe les questions par phase (1 = début, 2 = milieu, 3 = fin de date) et mélange dans chaque phase.

const WAITER_STAGES: Array[String] = ["boisson", "plat", "dessert", "addition"]

@export_file("*.json") var questions_file_path: String = "res://data/questions.json"

var _intro_lines: Array[Dictionary] = []
var _all_transitions: Array[Dictionary] = []
var _transition_deck: Array[Dictionary] = []
var _all_questions: Array[Dictionary] = []
var _deck: Array[Dictionary] = []
var _last_question_id: String = ""

var _waiter_pools: Dictionary = {}
var _waiter_run_selection: Dictionary = {}
var _waiter_used_stages: Dictionary = {}
var _last_waiter_ids: Dictionary = {}


func _ready() -> void:
	load_questions()


func load_questions() -> void:
	_intro_lines.clear()
	_all_transitions.clear()
	_all_questions.clear()
	_waiter_pools.clear()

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

	var raw_waiter: Variant = parsed.get("waiter_events", {})
	if raw_waiter is Dictionary:
		for stage in WAITER_STAGES:
			var list: Variant = (raw_waiter as Dictionary).get(stage, [])
			var valid_stage_items: Array[Dictionary] = []
			if list is Array:
				for entry in list:
					if entry is Dictionary:
						valid_stage_items.append(entry)
			if not valid_stage_items.is_empty():
				_waiter_pools[stage] = valid_stage_items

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

	_prepare_waiter_run_selection()


func _prepare_waiter_run_selection() -> void:
	_waiter_run_selection.clear()
	_waiter_used_stages.clear()

	for stage in WAITER_STAGES:
		if not _waiter_pools.has(stage):
			continue
		var pool: Array = (_waiter_pools[stage] as Array).duplicate(true)
		if pool.is_empty():
			continue
		pool.shuffle()
		var last_id: String = str(_last_waiter_ids.get(stage, ""))
		if pool.size() > 1 and str((pool[0] as Dictionary).get("id", "")) == last_id:
			var first_item: Variant = pool.pop_front()
			pool.append(first_item)
		var chosen: Dictionary = pool[0] as Dictionary
		_waiter_run_selection[stage] = chosen
		_last_waiter_ids[stage] = str(chosen.get("id", ""))


func get_waiter_stage_for_question_number(question_number: int, interval: int = 5) -> String:
	if interval <= 0 or question_number <= 0 or (question_number % interval) != 0:
		return ""
	var stage_index: int = int(question_number / interval) - 1
	if stage_index >= 0 and stage_index < WAITER_STAGES.size():
		return WAITER_STAGES[stage_index]
	return ""


func get_waiter_stage_by_index(index: int) -> String:
	if WAITER_STAGES.is_empty():
		return ""
	return WAITER_STAGES[posmod(index, WAITER_STAGES.size())]


func has_pending_waiter_stage(stage: String) -> bool:
	if stage.is_empty() or not _waiter_run_selection.has(stage):
		return false
	return not bool(_waiter_used_stages.get(stage, false))


func get_waiter_question_for_stage(stage: String, mark_used: bool = true) -> Dictionary:
	if stage.is_empty():
		return {}
	if mark_used and bool(_waiter_used_stages.get(stage, false)):
		return {}

	var chosen: Dictionary = {}
	if _waiter_run_selection.has(stage):
		chosen = (_waiter_run_selection[stage] as Dictionary).duplicate(true)
	elif _waiter_pools.has(stage):
		var pool: Array = _waiter_pools[stage] as Array
		if not pool.is_empty():
			chosen = (pool[randi() % pool.size()] as Dictionary).duplicate(true)

	if not chosen.is_empty() and mark_used:
		_waiter_used_stages[stage] = true
	return chosen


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
