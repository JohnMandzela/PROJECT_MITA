extends GutTest

# Проверки экрана слотов сохранения в телефоне

var menu: Control


func before_each() -> void:
	var scene: Node = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child_autofree(scene)
	await wait_process_frames(1)
	menu = scene.get_node("PauseMenuRoot")


func after_each() -> void:
	GameManager.is_skipping_cutscene = false
	GameManager.is_scene_transitioning = false


func test_pause_is_blocked_in_simple_mode() -> void:
	var balloon: DialogueBalloon = load("res://scenes/ui/balloon.tscn").instantiate()
	add_child_autofree(balloon)
	await wait_process_frames(1)

	balloon.add_to_group(DialogueBalloon.GROUP)
	balloon.switch_to_simple_mode()

	assert_false(menu.call("_can_open_pause"))


func test_save_mode_lists_only_manual_slots() -> void:
	menu.call("_open_save_slots", "save")
	await wait_process_frames(1)

	var overlay := menu.get("save_slots_overlay") as Panel
	var list := menu.get("save_slots_list") as VBoxContainer

	assert_true(overlay.visible)
	assert_eq(list.get_child_count(), SaveSystem.SLOT_COUNT)


func test_load_mode_lists_all_slots() -> void:
	menu.call("_open_save_slots", "load")
	await wait_process_frames(1)

	var list := menu.get("save_slots_list") as VBoxContainer

	assert_eq(list.get_child_count(), 2 + SaveSystem.SLOT_COUNT)
