extends GutTest

# Проверки условий пропуска катсцены (без реального прохода по диалогу)

const BALLOON_PATH := "res://scenes/ui/balloon.tscn"
const SKIP_LINE_ID := "10"

var balloon: DialogueBalloon
var controller: DialogueController


func before_each() -> void:
	balloon = load(BALLOON_PATH).instantiate()
	add_child_autofree(balloon)
	await wait_process_frames(1)
	controller = balloon.controller


func after_all() -> void:
	GameManager.disable_movement = false


func after_each() -> void:
	Input.action_release(InputActions.SKIP_CUTSCENE)
	GameManager.is_skipping_cutscene = false


func test_cannot_skip_without_dialogue() -> void:
	assert_false(controller.can_skip_cutscene())


func test_cannot_skip_without_skip_title() -> void:
	controller.dialogue_resource = _make_resource({})
	controller.dialogue_line = _make_line()

	assert_false(controller.can_skip_cutscene())


func test_can_skip_when_skip_title_exists() -> void:
	controller.dialogue_resource = _make_resource({ "skip": SKIP_LINE_ID })
	controller.dialogue_line = _make_line()

	assert_true(controller.can_skip_cutscene())


func test_cannot_skip_on_responses_line() -> void:
	controller.dialogue_resource = _make_resource({ "skip": SKIP_LINE_ID })
	var line := _make_line()
	line.responses = [DialogueResponse.new()]
	controller.dialogue_line = line

	assert_false(controller.can_skip_cutscene())


func test_cannot_skip_in_simple_mode() -> void:
	controller.dialogue_resource = _make_resource({ "skip": SKIP_LINE_ID })
	controller.dialogue_line = _make_line()
	balloon.switch_to_simple_mode()

	assert_false(controller.can_skip_cutscene())


func test_skip_prompt_is_hidden_by_default() -> void:
	assert_false(balloon.skip_prompt.visible)


func test_hold_progress_shows_the_prompt() -> void:
	balloon.hide_skip_prompt()

	balloon.set_skip_hold_progress(0.5)

	assert_true(balloon.skip_prompt.visible)
	assert_almost_eq(balloon.hold_progress.value, 0.5, 0.01)


func test_pause_is_allowed_only_on_visible_line() -> void:
	_prepare_skippable_line()
	await wait_process_frames(1)

	assert_true(controller.can_pause_dialogue())

	controller.set("_is_advancing", true)
	assert_false(controller.can_pause_dialogue())
	controller.set("_is_advancing", false)

	GameManager.is_skipping_cutscene = true
	assert_false(controller.can_pause_dialogue())


func test_base_id_strips_uid_and_trail() -> void:
	assert_eq(controller.call("_base_id", "abc@12"), "12")
	assert_eq(controller.call("_base_id", "12|34"), "12")
	assert_eq(controller.call("_base_id", "abc@12|34"), "12")
	assert_eq(controller.call("_base_id", "12"), "12")


func test_end_ids_are_detected() -> void:
	assert_true(controller.call("_is_end_id", DMConstants.ID_END))
	assert_true(controller.call("_is_end_id", DMConstants.ID_END_CONVERSATION))
	assert_true(controller.call("_is_end_id", DMConstants.ID_NULL))
	assert_false(controller.call("_is_end_id", "42"))


func test_short_tap_does_not_accumulate() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)

	assert_false(controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY * 0.5))
	assert_eq(controller.get("_skip_hold_time"), 0.0)
	assert_false(balloon.get("_hold_progress_enlarged"))

	Input.action_release(InputActions.SKIP_CUTSCENE)
	assert_false(controller.call("_update_cutscene_skip_hold", 0.1))
	assert_eq(controller.get("_skip_hold_time"), 0.0)


func test_skip_hold_accumulates_after_delay() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)
	var half := DialogueController.SKIP_HOLD_TIME / 2.0

	assert_false(controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY))
	assert_eq(controller.get("_skip_hold_time"), 0.0)

	assert_false(controller.call("_update_cutscene_skip_hold", half))
	assert_almost_eq(controller.get("_skip_hold_time"), half, 0.01)

	assert_false(controller.call("_update_cutscene_skip_hold", half - 0.01))
	assert_almost_eq(controller.get("_skip_hold_time"), half * 2.0 - 0.01, 0.01)


func test_skip_hold_triggers_after_hold_time() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY)

	assert_true(controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_TIME))
	assert_eq(controller.get("_skip_hold_time"), 0.0)


func test_skip_hold_drains_after_release() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_TIME * 0.5)

	Input.action_release(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", 0.1)

	var drained: float = controller.get("_skip_hold_time")
	assert_gt(drained, 0.0, "прогресс должен сбрасываться постепенно")
	assert_lt(drained, DialogueController.SKIP_HOLD_TIME * 0.5)

	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_RESET_TIME)
	assert_eq(controller.get("_skip_hold_time"), 0.0)


func test_skip_hold_resumes_from_partial_progress() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_TIME * 0.5)

	Input.action_release(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", 0.1)
	var partial: float = controller.get("_skip_hold_time")

	Input.action_press(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY)
	assert_almost_eq(controller.get("_skip_hold_time"), partial, 0.01, "во время задержки прогресс не растёт")

	controller.call("_update_cutscene_skip_hold", 0.1)
	assert_gt(controller.get("_skip_hold_time"), partial)


func test_skip_hold_ignores_dialogues_without_skip_title() -> void:
	controller.dialogue_resource = _make_resource({})
	controller.dialogue_line = _make_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)

	var hold_time: float = DialogueController.SKIP_HOLD_DELAY + DialogueController.SKIP_HOLD_TIME + 0.5
	assert_false(controller.call("_update_cutscene_skip_hold", hold_time))
	assert_eq(controller.get("_skip_hold_time"), 0.0)


func test_hold_progress_enlarges_only_after_delay() -> void:
	_prepare_skippable_line()
	Input.action_press(InputActions.SKIP_CUTSCENE)

	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY * 0.5)
	assert_false(balloon.get("_hold_progress_enlarged"))

	controller.call("_update_cutscene_skip_hold", DialogueController.SKIP_HOLD_DELAY * 0.5)
	assert_true(balloon.get("_hold_progress_enlarged"))

	Input.action_release(InputActions.SKIP_CUTSCENE)
	controller.call("_update_cutscene_skip_hold", 0.1)
	assert_false(balloon.get("_hold_progress_enlarged"))


func test_hold_progress_scale_animation() -> void:
	balloon.set_skip_hold_enlarged(true)
	await wait_seconds(0.3)
	assert_gt(balloon.hold_progress.scale.x, 1.0)

	balloon.set_skip_hold_enlarged(false)
	await wait_seconds(0.3)
	assert_almost_eq(balloon.hold_progress.scale.x, 1.0, 0.01)


func _prepare_skippable_line() -> void:
	controller.dialogue_resource = _make_resource({ "skip": SKIP_LINE_ID })
	controller.dialogue_line = _make_line()


func _make_resource(titles: Dictionary) -> DialogueResource:
	var resource := DialogueResource.new()
	resource.titles = titles
	resource.first_title = SKIP_LINE_ID
	resource.lines = {
		SKIP_LINE_ID: { "id": SKIP_LINE_ID, "next_id": DMConstants.ID_END, "type": "" },
	}
	return resource


func _make_line() -> DialogueLine:
	var line := DialogueLine.new()
	line.id = "1"
	line.text = ""
	line.next_id = SKIP_LINE_ID
	return line
