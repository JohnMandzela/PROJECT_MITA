extends GutTest

# Проверки экрана слотов сохранения в телефоне

var menu: Control


func before_each() -> void:
	var scene: Node = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child_autofree(scene)
	await wait_process_frames(1)
	menu = scene.get_node("PauseMenuRoot")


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
