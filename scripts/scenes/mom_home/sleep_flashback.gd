extends Node2D

@export var dialogue: DialogueResource

## Куда перейти после катсцены. Задаётся в инспекторе, а не строкой в коде.
@export var target_scene: PackedScene
@export var target_spawn_point: String

@onready var mike: Npc = $MikeNpc
@onready var mom: Npc = $MomNpc


func _enter_tree() -> void:
	DialogueManager.dialogue_ended.connect(_on_dialogue_ended)


func _exit_tree() -> void:
	if DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.disconnect(_on_dialogue_ended)


func _ready() -> void:
	if GameManager.is_restoring_dialogue:
		return

	DialogueManager.show_dialogue_balloon(dialogue, "start", [self])


func mom_move() -> void:
	_move_along_route(mom)


func mike_move() -> void:
	_move_along_route(mike)


# Отправляет NPC по его маршруту (WaypointRoute). При пропуске катсцены
# анимация ходьбы не нужна — сразу ставим персонажа в конец маршрута.
func _move_along_route(npc: Npc) -> void:
	if npc == null or npc.route == null:
		return

	if GameManager.is_skipping_cutscene:
		npc.snap_to_route_end()
		return

	npc.follow_route(false)


# Катсцена закончилась — переходим в следующую сцену
func _on_dialogue_ended(resource: DialogueResource) -> void:
	if resource != dialogue:
		return

	GameManager.start_scene_transition(target_scene, target_spawn_point)
