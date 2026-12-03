class_name MinimapWidget
extends Control

const COURSE := Color("#982579")
const CAPTURED := Color("#723864")
const RADIUS := 8.0

var _bounds: Rect2
var _texture: Texture2D
var _terrain := TextureRect.new()
var _start: Vector2
var _finish: Vector2
var _checkpoints: Array[Vector2] = []
var _captured_checkpoints: Dictionary[int, bool] = {}
var _next_checkpoint := 0


func _ready() -> void:
	_terrain.name = "TerrainLayer"
	_terrain.show_behind_parent = true
	_terrain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_terrain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_terrain.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_terrain)
	_terrain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_map(bounds: Rect2, texture: Texture2D, checkpoints: Array[Vector2],
		start := Vector2.ZERO, finish := Vector2.ZERO) -> void:
	_bounds = bounds
	_texture = texture
	_terrain.texture = texture
	_start = start
	_finish = finish
	_checkpoints = checkpoints
	_captured_checkpoints.clear()
	_next_checkpoint = 0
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
	if _texture == null or _checkpoints.is_empty():
		return
	var previous := map_to_local(_start)
	var first := map_to_local(_checkpoints[0])
	var tip := previous.direction_to(first) * (RADIUS + 2.0)
	draw_polyline(PackedVector2Array([previous + tip, previous + tip.rotated(TAU / 3),
		previous + tip.rotated(-TAU / 3), previous + tip]), COURSE, 2.1, true)
	for point in _checkpoints:
		var center := map_to_local(point)
		_draw_leg(previous, center)
		previous = center
	var finish := map_to_local(_finish)
	_draw_leg(previous, finish)
	draw_circle(finish, RADIUS + 2, COURSE, false, 1.8, true)
	draw_circle(finish, RADIUS - 1, COURSE, false, 1.8, true)
	for index in _checkpoints.size():
		_draw_checkpoint(index + 1, map_to_local(_checkpoints[index]))


func _draw_leg(from: Vector2, to: Vector2) -> void:
	var gap := RADIUS + 2.5
	if from.distance_to(to) > gap * 2:
		var offset := from.direction_to(to) * gap
		draw_line(from + offset, to - offset, COURSE, 1.4, true)


func _draw_checkpoint(id: int, center: Vector2) -> void:
	var color := CAPTURED if _captured_checkpoints.has(id) else COURSE
	draw_circle(center, RADIUS, color, false, 3.2 if id == _next_checkpoint else 1.8, true)
	var font := get_theme_default_font()
	var label := str(id)
	var pos := center + Vector2(RADIUS + 2, -4)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if pos.x + width > _texture_rect().end.x:
		pos.x = center.x - RADIUS - 2 - width
	pos.y = maxf(pos.y, _texture_rect().position.y + font.get_ascent(16))
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color.WHITE)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	if _captured_checkpoints.has(id):
		draw_line(center + Vector2(-5, 6), center + Vector2(5, -6), color, 2.0, true)
