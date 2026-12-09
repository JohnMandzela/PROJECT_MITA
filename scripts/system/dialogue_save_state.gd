class_name DialogueSaveState
extends RefCounted

## Снимок активного диалога для сохранения и восстановления.
##
## Пока поддерживаются только балун-диалоги (DialogueBalloon). Сохранение
## при активном HUD-диалоге запрещено — его состояние живёт в
## GameInterfaceOverlay, который будет переделываться.
##
## TODO: добавить снимок и восстановление HUD-диалога
## (GameInterfaceOverlay.active_dialogue_resource / active_dialogue_line /
## locals) после переделки оверлея.

const KIND_BALLOON := "balloon"

const KEY_KIND := "kind"
const KEY_RESOURCE := "resource_path"
const KEY_LINE := "line_id"
const KEY_LOCALS := "locals"
const KEY_SIMPLE := "simple_mode"
const KEY_STATES := "state_paths"


## Можно ли сейчас делать снимок диалога (и вообще сохраняться).
## В простом режиме балуна сохранение отключено: эпилог катсцены
## восстанавливается криво, поэтому и пауза, и F5 там недоступны.
static func can_capture() -> bool:
	if GameManager.is_scene_transitioning or GameManager.is_skipping_cutscene:
		return false
	if GameManager.is_restoring_dialogue:
		return false

	# TODO: HUD-диалоги начнут сохраняться вместе с оверлеем
	if is_hud_dialogue_active():
		return false

	var balloon := find_active_balloon()
	if balloon == null:
		return true

	if balloon.is_simple_mode():
		return false

	return balloon.controller.can_pause_dialogue()


## Активен ли HUD-диалог (оверлей, а не балун).
static func is_hud_dialogue_active() -> bool:
	var scene := _current_scene()
	if scene == null:
		return false

	for node in scene.find_children("*", "", true, false):
		# TODO: заменить на явный API оверлея, когда его переделают
		if node is GameInterfaceOverlay and node.get("active_dialogue_resource") != null:
			return true

	return false


## Ищет активный балун с валидной текущей репликой.
static func find_active_balloon() -> DialogueBalloon:
	for node in _main_loop().get_nodes_in_group(DialogueBalloon.GROUP):
		if node is DialogueBalloon \
		and is_instance_valid(node.controller) \
		and is_instance_valid(node.controller.dialogue_line):
			return node

	return null


## Снимок текущего балуна или пустой словарь, если диалога нет.
static func capture() -> Dictionary:
	var balloon := find_active_balloon()
	if balloon == null:
		return {}

	return capture_from_balloon(balloon)


## Снимок конкретного балуна. Вынесено отдельно для тестов.
static func capture_from_balloon(balloon: DialogueBalloon) -> Dictionary:
	if not is_instance_valid(balloon) or not is_instance_valid(balloon.controller):
		return {}

	var controller := balloon.controller
	var resource := controller.dialogue_resource
	var line: DialogueLine = controller.dialogue_line
	if not is_instance_valid(resource) or not is_instance_valid(line):
		return {}
	if resource.resource_path.is_empty() or str(line.id).is_empty():
		return {}

	return {
		KEY_KIND: KIND_BALLOON,
		KEY_RESOURCE: resource.resource_path,
		KEY_LINE: str(line.id),
		KEY_LOCALS: _copy_locals(controller.context.locals),
		KEY_SIMPLE: balloon.is_simple_mode(),
		KEY_STATES: _capture_state_paths(controller.temporary_game_states, balloon, controller.context),
	}


## Восстанавливает диалог после загрузки сцены.
static func restore(state: Dictionary) -> void:
	if state.is_empty():
		return

	var kind := str(state.get(KEY_KIND, KIND_BALLOON))
	if kind != KIND_BALLOON:
		# TODO: восстановление HUD-диалога
		push_warning("Восстановление диалога вида '%s' пока не поддерживается" % kind)
		return

	var resource_path := str(state.get(KEY_RESOURCE, ""))
	if resource_path.is_empty() or not ResourceLoader.exists(resource_path, "DialogueResource"):
		push_warning("Не удалось восстановить диалог: нет ресурса %s" % resource_path)
		return

	var resource: DialogueResource = load(resource_path)
	if resource == null:
		push_warning("Не удалось загрузить ресурс диалога %s" % resource_path)
		return

	var line_id := str(state.get(KEY_LINE, ""))
	if not _line_exists(resource, line_id):
		push_warning("Не удалось восстановить диалог: в %s нет реплики %s" % [resource_path, line_id])
		return

	var scene := _current_scene()
	var extra_states := _resolve_state_paths(scene, state.get(KEY_STATES, []))

	GameManager.disable_movement = false
	GameManager.is_skipping_cutscene = false

	var balloon = DialogueManager.show_dialogue_balloon(resource, line_id, extra_states)
	if balloon is DialogueBalloon:
		balloon.initial_locals = _copy_locals(state.get(KEY_LOCALS, {}))
		balloon.start_in_simple_mode = bool(state.get(KEY_SIMPLE, false))
	else:
		push_warning("Не удалось создать балун для восстановления диалога")


static func _capture_state_paths(states: Array, balloon: DialogueBalloon, context: DialogueContext) -> PackedStringArray:
	var paths := PackedStringArray()
	var scene := _current_scene()
	if scene == null:
		return paths

	for state in states:
		if state == balloon or state == context:
			continue
		if not (state is Node) or not is_instance_valid(state):
			continue

		if state == scene:
			paths.append(".")
		elif scene.is_ancestor_of(state):
			paths.append(str(scene.get_path_to(state)))

	return paths


static func _resolve_state_paths(scene: Node, paths: Variant) -> Array:
	var states: Array = []
	if scene == null or not (paths is Array or paths is PackedStringArray):
		return states

	for path in paths:
		var node := scene.get_node_or_null(NodePath(str(path)))
		if node == null:
			push_warning("Не найден узел состояния диалога: %s" % path)
			continue
		states.append(node)

	return states


static func _line_exists(resource: DialogueResource, line_id: String) -> bool:
	var base := line_id.split("|")[0]
	if base.is_empty():
		return false

	if "@" in base:
		var bits := base.split("@")
		var saved_uid := bits[0]
		base = bits[1]
		var current_uid := ResourceUID.id_to_text(
			ResourceLoader.get_resource_uid(resource.resource_path)
		).replace("uid://", "")

		if saved_uid != current_uid:
			var other = ResourceLoader.load("uid://" + saved_uid)
			return other is DialogueResource and other.lines.has(base)

	return resource.lines.has(base)


static func _copy_locals(value: Variant) -> Dictionary:
	return value.duplicate(true) if value is Dictionary else { }


static func _current_scene() -> Node:
	return _main_loop().current_scene


static func _main_loop() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
