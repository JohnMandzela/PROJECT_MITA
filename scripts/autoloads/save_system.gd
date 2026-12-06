extends Node

enum Mode {
	AUTO,
	QUICK,
	MANUAL,
}

const SLOT_COUNT := 3

# Версия формата сохранения. Поднимай при несовместимом изменении структуры.
const SAVE_VERSION := 3


const QUESTS_PROPERTIES_TO_SAVE: PackedStringArray = [
	"quest_data",
]

const GAME_PROPERTIES_TO_SAVE: PackedStringArray = [
	"game_flags",
]

const PLAYER_PROPERTIES_TO_SAVE: PackedStringArray = [
	"global_position",
	"last_direction",
	"is_flashlight_on",
]

var is_loading := false
var _save_data = null


# Получение пути к файлу сохранения в зависимости от режима сохранения
func get_save_file_path(mode: Mode, slot := 0) -> String:
	match mode:
		Mode.AUTO:
			return "user://autosave.bin"
		Mode.QUICK:
			return "user://quicksave.bin"
		Mode.MANUAL:
			return "user://save_%d.bin" % clampi(slot, 0, SLOT_COUNT - 1)

	assert(false, "Недопустимый режим сохранения")
	return ""


# Получение всех существующих сохранений
func get_all_save_files() -> Array[String]:
	var save_files: Array[String] = []

	for mode in [Mode.AUTO, Mode.QUICK]:
		var path := get_save_file_path(mode)
		if FileAccess.file_exists(path):
			save_files.append(path)

	for slot in range(SLOT_COUNT):
		var path := get_save_file_path(Mode.MANUAL, slot)
		if FileAccess.file_exists(path):
			save_files.append(path)

	return save_files


# Получение пути к последнему сохранённому файлу (по времени модификации)
func get_latest_save_path() -> String:
	var latest_time := 0
	var latest_file := ""

	for path in get_all_save_files():
		var modified_time := FileAccess.get_modified_time(path)
		if modified_time >= latest_time:
			latest_time = modified_time
			latest_file = path

	return latest_file


# Сохранение игры. Возвращает false, если запись не удалась.
func save_game(mode: Mode = Mode.QUICK, slot := 0) -> bool:
	if is_loading:
		push_warning("Нельзя сохраниться во время загрузки")
		return false

	if not DialogueSaveState.can_capture():
		push_warning("Нельзя сохраниться во время перехода, пропуска катсцены или HUD-диалога")
		return false

	var player := GameManager.player
	var has_player := is_instance_valid(player)

	var path := get_save_file_path(mode, slot)
	if path.is_empty():
		return false

	var current_scene := get_tree().current_scene
	if current_scene == null or current_scene.scene_file_path.is_empty():
		push_error("Не удалось сохранить: путь текущей сцены пуст")
		return false

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Не удалось открыть файл сохранения %s: %s" % [path, FileAccess.get_open_error()])
		return false

	var save_data := {
		"save_version": SAVE_VERSION,
		"scene_file_path": current_scene.scene_file_path,
	}

	for property in QUESTS_PROPERTIES_TO_SAVE:
		save_data[property] = Quests.get(property)

	for property in GAME_PROPERTIES_TO_SAVE:
		save_data[property] = GameManager.get(property)

	if has_player:
		for property in PLAYER_PROPERTIES_TO_SAVE:
			save_data[property] = player.get(property)

	# Инвентарь пишется в виде простых данных, а не объектов ItemStack
	save_data["inventory"] = Inventory.to_dict()

	# Активный диалог: после загрузки он откроется на той же реплике
	var dialogue_state := DialogueSaveState.capture()
	if not dialogue_state.is_empty():
		save_data["dialogue"] = dialogue_state

	file.store_var(save_data)
	file.close()

	print("Игра сохранена в файл %s" % path)
	return true


func save_game_to_next_manual_slot() -> void:
	save_game(Mode.MANUAL, get_next_manual_slot_index())


func get_next_manual_slot_index() -> int:
	var oldest_slot := 0
	var oldest_time := INF

	for slot in range(SLOT_COUNT):
		var path := get_save_file_path(Mode.MANUAL, slot)
		if not FileAccess.file_exists(path):
			return slot

		var modified_time := FileAccess.get_modified_time(path)
		if modified_time < oldest_time:
			oldest_time = modified_time
			oldest_slot = slot

	return oldest_slot


# Загрузка сохранённой игры по режиму сохранения и слоту
func load_game(mode = null, slot := 0) -> void:
	var path := ""
	if mode == null:
		path = get_latest_save_path()
	else:
		path = get_save_file_path(mode, slot)

	load_game_from_file(path)


func load_latest_save() -> void:
	load_game()


# Загрузка сохранённой игры по пути к файлу
func load_game_from_file(path: String) -> void:
	print("Начинаем загрузку файла %s..." % path)

	if path.is_empty():
		push_warning("Путь к файлу сохранения пуст")
		return

	if not FileAccess.file_exists(path):
		push_warning("Файл %s не найден" % path)
		return

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Не удалось открыть файл сохранения %s: %s" % [path, FileAccess.get_open_error()])
		return

	var loaded_data = file.get_var()
	file.close()

	if not (loaded_data is Dictionary):
		push_error("Файл сохранения %s содержит неверные данные" % path)
		return

	if not loaded_data.has("scene_file_path") or str(loaded_data["scene_file_path"]).is_empty():
		push_error("Файл сохранения %s не содержит пути к сцене" % path)
		return

	var version := int(loaded_data.get("save_version", 0))
	if version < SAVE_VERSION:
		push_warning(
			"Сохранение %s имеет версию %d, ожидается %d — загружаем как есть"
			% [path, version, SAVE_VERSION]
		)

	_save_data = loaded_data
	is_loading = true
	GameManager.screen_fader.fade_out()


# Завершение загрузки GameManager. Вызывать после анимации затухания
func load_game_state() -> void:
	if not is_loading:
		push_warning("Функция load_game_state вызвана вне процесса загрузки")
		return

	assert(_save_data != null, "Нет данных для загрузки")

	# Диалог/переход старого мира не должны блокировать игрока после загрузки
	GameManager.disable_movement = false
	GameManager.is_skipping_cutscene = false

	var saved_dialogue = _save_data.get("dialogue", {})
	GameManager.is_restoring_dialogue = \
		saved_dialogue is Dictionary and not saved_dialogue.is_empty()

	for property in QUESTS_PROPERTIES_TO_SAVE:
		if _save_data.has(property):
			Quests.set(property, _save_data[property])

	for property in GAME_PROPERTIES_TO_SAVE:
		# is Dictionary — защита от старых сейвов, куда вместо флагов
		# записывался null.
		if _save_data.get(property) is Dictionary:
			GameManager.set(property, _save_data[property])

	var inventory_data = _save_data.get("inventory")
	if inventory_data is Dictionary:
		Inventory.from_dict(inventory_data)
	else:
		Inventory.from_dict({ })
		push_warning("В сохранении нет данных инвентаря — инвентарь пуст")

	var scene_path := str(_save_data["scene_file_path"])
	if not GameManager.schedule_scene_change(scene_path):
		# Сцены из сохранения больше нет — иначе is_loading остался бы true
		# и игра застряла бы в режиме загрузки без возможности сохраниться.
		GameManager.is_restoring_dialogue = false
		cancel_loading()
		GameManager.screen_fader.fade_in()

	print("Загружены данные GameManager")


# Завершение загрузки игрока. Вызывать после загрузки сцены
func load_player_data() -> void:
	if not is_loading:
		push_warning("Функция load_player_data вызвана вне процесса загрузки")
		return

	assert(_save_data != null, "Нет данных для загрузки")

	var player := GameManager.player
	for property in PLAYER_PROPERTIES_TO_SAVE:
		if _save_data.has(property):
			GameManager.player.set(property, _save_data[property])

	var dialogue_state = _save_data.get("dialogue", {})

	print("Загружены данные игрока")
	cancel_loading()

	GameManager.screen_fader.fade_in()

	# Сцена и её узлы уже готовы — можно вернуть диалог на сохранённую реплику
	if dialogue_state is Dictionary and not dialogue_state.is_empty():
		DialogueSaveState.restore(dialogue_state)

	GameManager.is_restoring_dialogue = false


## Завершает загрузку для сцен без PlayerSpawnScene (например, начальная
## катсцена в mom_home): там load_player_data() никто не вызывает.
func finish_load_if_needed() -> void:
	if not is_loading:
		return

	var dialogue_state = _save_data.get("dialogue", {}) if _save_data != null else { }

	if not (get_tree().current_scene is PlayerSpawnScene):
		GameManager.player = null

	GameManager.disable_movement = false
	GameManager.is_skipping_cutscene = false
	cancel_loading()
	GameManager.screen_fader.fade_in()

	if dialogue_state is Dictionary and not dialogue_state.is_empty():
		DialogueSaveState.restore(dialogue_state)

	GameManager.is_restoring_dialogue = false


func cancel_loading() -> void:
	is_loading = false
	_save_data = null


func save_exists(mode = null, slot := 0) -> bool:
	if mode == null:
		return not get_all_save_files().is_empty()

	return FileAccess.file_exists(get_save_file_path(mode, slot))


func get_save_summary(path: String) -> Dictionary:
	var info := {
		"scene_file_path": "",
		"scene_name": "Неизвестная сцена",
		"is_valid": false,
	}

	if path.is_empty() or not FileAccess.file_exists(path):
		return info

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return info

	var data = file.get_var()
	file.close()
	if not (data is Dictionary):
		return info

	var scene_path := str(data.get("scene_file_path", ""))
	info["scene_file_path"] = scene_path
	info["scene_name"] = _humanize_scene_name(scene_path)
	info["is_valid"] = not scene_path.is_empty()
	return info


func get_save_slot_infos() -> Array[Dictionary]:
	var infos: Array[Dictionary] = [
		_build_slot_info("auto", "Автосохранение", Mode.AUTO, 0),
		_build_slot_info("quick", "Быстрое сохранение", Mode.QUICK, 0),
	]

	for slot in range(SLOT_COUNT):
		infos.append(_build_slot_info(
			"manual_%d" % slot,
			"Слот %d" % (slot + 1),
			Mode.MANUAL,
			slot,
		))

	return infos


func _build_slot_info(id: String, title: String, mode: Mode, slot: int) -> Dictionary:
	return _build_path_info(id, title, get_save_file_path(mode, slot), mode, slot)


func _build_path_info(id: String, title: String, path: String, mode = null, slot := -1) -> Dictionary:
	var exists := FileAccess.file_exists(path)
	var summary := get_save_summary(path) if exists else { }
	return {
		"id": id,
		"title": title,
		"mode": mode,
		"slot": slot,
		"path": path,
		"exists": exists,
		"modified_time": FileAccess.get_modified_time(path) if exists else 0,
		"scene_file_path": str(summary.get("scene_file_path", "")),
		"scene_name": str(summary.get("scene_name", "Пусто")),
		"is_valid": bool(summary.get("is_valid", false)),
	}


func _humanize_scene_name(scene_path: String) -> String:
	if scene_path.is_empty():
		return "Неизвестная сцена"

	var file_name := scene_path.get_file().get_basename()
	if file_name.is_empty():
		return scene_path

	# capitalize() в Godot приводит остаток строки к нижнему регистру,
	# поэтому поднимаем первую букву у каждого слова вручную: mike_room -> Mike Room
	var words: PackedStringArray = []
	for word in file_name.replace("_", " ").split(" ", false):
		words.append(word.substr(0, 1).to_upper() + word.substr(1))

	return " ".join(words)
