class_name CircularProgress
extends Control

## Круговой индикатор прогресса 0..1 без текстур: рисует дорожку и дугу.
## Используется в подсказке пропуска катсцены для удержания пробела.

@export var radius := 11.0:
	set(value):
		radius = value
		_update_size()
		queue_redraw()

@export var thickness := 3.0:
	set(value):
		thickness = value
		_update_size()
		queue_redraw()

@export var track_color := Color(0.08, 0.08, 0.08, 0.2)
@export var fill_color := Color(0.08, 0.08, 0.08, 1.0)

var value := 0.0:
	set(new_value):
		value = clampf(new_value, 0.0, 1.0)
		queue_redraw()


func _ready() -> void:
	_update_size()


func _update_size() -> void:
	custom_minimum_size = Vector2.ONE * (radius * 2.0 + thickness)


func _draw() -> void:
	var center := size / 2.0
	draw_arc(center, radius, 0.0, TAU, 48, track_color, thickness, true)

	if value <= 0.0:
		return

	draw_arc(center, radius, -PI / 2.0, -PI / 2.0 + TAU * value, 48, fill_color, thickness, true)
