class_name MinimapWidget
extends Control

const PLAYER_COLOR := Color("#1c496d")
const CHECKPOINT_COLOR := Color("#6a2358")
const CAPTURED_COLOR := Color("#3d604a")
const NEXT_COLOR := Color("#ffcd75")

var _bounds: Rect2
var _texture: Texture2D
var _checkpoints: Array[Vector2] = []
var _captured_checkpoints: Dictionary[int, bool] = {}
var _next_checkpoint := 0
var _player_position := Vector2.ZERO
var _view_heading := Vector2.UP
var _has_player_pose := false


func set_map(bounds: Rect2, texture: Texture2D, checkpoints: Array[Vector2]) -> void:
	_bounds = bounds
	_texture = texture
	_checkpoints = checkpoints
	_captured_checkpoints.clear()
	_has_player_pose = false
	queue_redraw()


func set_player_pose(map_position: Vector2, view_heading: Vector2) -> void:
	if _has_player_pose and _player_position == map_position and _view_heading == view_heading:
		return
	_player_position = map_position
	_view_heading = view_heading
	_has_player_pose = true
	queue_redraw()


func set_next_checkpoint(checkpoint_id: int) -> void:
	_next_checkpoint = checkpoint_id
	queue_redraw()


func mark_checkpoint_captured(checkpoint_id: int) -> void:
	_captured_checkpoints[checkpoint_id] = true
	queue_redraw()


func map_to_local(map_position: Vector2) -> Vector2:
	var rect := _texture_rect()
	var uv := (map_position - _bounds.position) / _bounds.size
	return rect.position + uv * rect.size


func _texture_rect() -> Rect2:
	var texture_size := _texture.get_size()
	var fitted_size := texture_size * minf(size.x / texture_size.x, size.y / texture_size.y)
	return Rect2((size - fitted_size) * 0.5, fitted_size)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	draw_texture_rect(_texture, _texture_rect(), false)
	for index in _checkpoints.size():
		_draw_checkpoint(index + 1, map_to_local(_checkpoints[index]))
	if _has_player_pose:
		_draw_player(map_to_local(_player_position))


func _draw_checkpoint(id: int, center: Vector2) -> void:
	var color := CAPTURED_COLOR if _captured_checkpoints.has(id) else CHECKPOINT_COLOR
	draw_circle(center, 9.0, Color("#f6f0dc"), true, -1.0, true)
	draw_circle(center, 9.0, color, false, 1.8, true)
	if id == _next_checkpoint:
		draw_circle(center, 11.5, NEXT_COLOR, false, 2.2, true)
	var font := get_theme_default_font()
	var label := str(id)
	var font_size := 12
	var baseline := (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, center + Vector2(-font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT,
		-1, font_size).x * 0.5, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	if _captured_checkpoints.has(id):
		draw_circle(center + Vector2(6, -6), 3.2, CAPTURED_COLOR, true, -1.0, true)


func _draw_player(center: Vector2) -> void:
	var forward := _view_heading * _texture_rect().size / _bounds.size
	forward = forward.normalized()
	var side := forward.orthogonal()
	var arrow := PackedVector2Array([
		center + forward * 9.0,
		center - forward * 6.0 + side * 5.0,
		center - forward * 3.0,
		center - forward * 6.0 - side * 5.0
	])
	draw_colored_polygon(arrow, PLAYER_COLOR)
	arrow.append(arrow[0])
	draw_polyline(arrow, Color.WHITE, 2.0, true)
