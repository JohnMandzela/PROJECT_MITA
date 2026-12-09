extends GutTest

# Проверки снимка активного балун-диалога для сохранения

const BALLOON_PATH := "res://scenes/ui/balloon.tscn"
const DIALOGUE_PATH := "res://content/dialogues/mike_room.dialogue"

var balloon: DialogueBalloon


func before_each() -> void:
	balloon = load(BALLOON_PATH).instantiate()
	add_child_autofree(balloon)
	await wait_process_frames(1)


func after_each() -> void:
	GameManager.is_skipping_cutscene = false
	GameManager.is_scene_transitioning = false


func test_capture_keeps_resource_line_locals_and_simple_mode() -> void:
	var resource: DialogueResource = load(DIALOGUE_PATH)
	balloon.controller.dialogue_resource = resource
	balloon.controller.dialogue_line = _make_line()
	balloon.context.locals = { "seen": true, "count": 2 }
	balloon.switch_to_simple_mode()

	var state := DialogueSaveState.capture_from_balloon(balloon)

	assert_eq(state["kind"], DialogueSaveState.KIND_BALLOON)
	assert_eq(state["resource_path"], resource.resource_path)
	assert_eq(state["line_id"], "12")
	assert_eq(state["locals"], { "seen": true, "count": 2 })
	assert_true(state["simple_mode"])
	assert_true((state["state_paths"] as PackedStringArray).is_empty())


func test_capture_copies_locals() -> void:
	balloon.controller.dialogue_resource = load(DIALOGUE_PATH)
	balloon.controller.dialogue_line = _make_line()
	balloon.context.locals = { "seen": true }

	var state := DialogueSaveState.capture_from_balloon(balloon)
	balloon.context.locals["seen"] = false

	assert_true(state["locals"]["seen"])


func test_capture_requires_a_current_line() -> void:
	balloon.controller.dialogue_resource = load(DIALOGUE_PATH)

	var state := DialogueSaveState.capture_from_balloon(balloon)

	assert_true(state.is_empty())


func test_capture_requires_a_resource_path() -> void:
	balloon.controller.dialogue_resource = DialogueResource.new()
	balloon.controller.dialogue_line = _make_line()

	var state := DialogueSaveState.capture_from_balloon(balloon)

	assert_true(state.is_empty())


func test_line_exists_checks_base_ids() -> void:
	var resource: DialogueResource = load(DIALOGUE_PATH)
	var line_id := str(resource.lines.keys()[0])

	assert_true(DialogueSaveState._line_exists(resource, line_id))
	assert_false(DialogueSaveState._line_exists(resource, "missing_line"))


func test_hud_dialogue_is_not_capturable() -> void:
	assert_false(DialogueSaveState.is_hud_dialogue_active())


func test_simple_mode_is_not_capturable() -> void:
	balloon.controller.dialogue_resource = load(DIALOGUE_PATH)
	balloon.controller.dialogue_line = _make_line()
	balloon.add_to_group(DialogueBalloon.GROUP)
	balloon.switch_to_simple_mode()

	assert_false(DialogueSaveState.can_capture())


func _make_line() -> DialogueLine:
	var line := DialogueLine.new()
	line.id = "12"
	line.text = ""
	line.next_id = "END"
	return line
