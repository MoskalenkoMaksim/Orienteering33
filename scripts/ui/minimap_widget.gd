class_name MinimapWidget
extends Control

const COURSE := Color("#982579")
const CAPTURED := Color("#723864")
const RADIUS := 8.0
const END_RADIUS := RADIUS + 2.0

var _bounds: Rect2
var _texture: Texture2D
var _north := Vector2.UP
var _start: Vector2
var _finish: Vector2
var _checkpoints: Array[MapConfig.CheckpointSite] = []
var _captured_checkpoints: Dictionary[int, bool] = {}
var _next_checkpoint := 0


func set_terrain(bounds: Rect2, texture: Texture2D) -> void:
	_bounds = bounds
	_texture = texture
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()


func set_north(north: Vector2) -> bool:
	if _north.is_equal_approx(north):
		return false
	_north = north
	queue_redraw()
	return true


func set_course(start: Vector2, checkpoints: Array[MapConfig.CheckpointSite], finish: Vector2) -> void:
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


func _sheet_transform(rect: Rect2) -> Transform2D:
	var center := rect.get_center()
	var rotation_basis := Transform2D(Vector2.UP.angle_to(_north), Vector2.ZERO)
	var rotated_size := (rotation_basis * Rect2(-rect.size * 0.5, rect.size)).size
	if rotated_size.x <= 0.0 or rotated_size.y <= 0.0:
		return Transform2D.IDENTITY
	# При исходном масштабе весь лист помещается даже при повороте по диагонали.
	var fit := minf(1.0, minf(size.x / rotated_size.x, size.y / rotated_size.y))
	return rotation_basis.scaled(Vector2.ONE * fit).translated(center - rotation_basis * center * fit)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	var rect := _texture_rect()
	var sheet := _sheet_transform(rect)
	draw_set_transform_matrix(sheet)
	draw_texture_rect(_texture, rect, false)
	if _checkpoints.is_empty():
		return
	var start := map_to_local(_start)
	var finish := map_to_local(_finish)
	var centers := PackedVector2Array()
	for site in _checkpoints:
		centers.append(map_to_local(site.position))

	_draw_leg(start, centers[0], END_RADIUS, RADIUS)
	for index in range(1, centers.size()):
		_draw_leg(centers[index - 1], centers[index], RADIUS, RADIUS)
	_draw_leg(centers[-1], finish, RADIUS, END_RADIUS)

	var tip := start.direction_to(centers[0]) * END_RADIUS
	draw_polyline(PackedVector2Array([start + tip, start + tip.rotated(TAU / 3),
		start + tip.rotated(-TAU / 3), start + tip]), COURSE, 2.1, true)
	draw_circle(finish, END_RADIUS, COURSE, false, 1.8, true)
	draw_circle(finish, RADIUS - 1, COURSE, false, 1.8, true)
	for index in centers.size():
		_draw_checkpoint(index + 1, centers[index])

	draw_set_transform_matrix(Transform2D.IDENTITY)
	var sheet_bounds := sheet * rect
	for index in centers.size():
		_draw_checkpoint_label(index + 1, sheet * centers[index], sheet_bounds)


func _draw_leg(from: Vector2, to: Vector2, from_radius: float, to_radius: float) -> void:
	var endpoints := _leg_endpoints(from, to, from_radius, to_radius)
	draw_line(endpoints[0], endpoints[1], COURSE, 1.4, true)


static func _leg_endpoints(from: Vector2, to: Vector2, from_radius: float,
		to_radius: float) -> PackedVector2Array:
	var direction := from.direction_to(to)
	var from_gap := from_radius + 1.5
	var to_gap := to_radius + 1.5
	# Сокращаем отступы на коротком перегоне, чтобы линия оставалась видимой.
	var scale := minf(1.0, from.distance_to(to) * 0.75 / (from_gap + to_gap))
	return PackedVector2Array([from + direction * from_gap * scale, to - direction * to_gap * scale])


func _draw_checkpoint(id: int, center: Vector2) -> void:
	var color := CAPTURED if _captured_checkpoints.has(id) else COURSE
	draw_circle(center, RADIUS, color, false, 3.2 if id == _next_checkpoint else 1.8, true)
	if _captured_checkpoints.has(id):
		draw_line(center + Vector2(-5, 6), center + Vector2(5, -6), color, 2.0, true)


func _draw_checkpoint_label(id: int, center: Vector2, sheet_bounds: Rect2) -> void:
	var color := CAPTURED if _captured_checkpoints.has(id) else COURSE
	var font := get_theme_default_font()
	var label := str(id)
	var pos := center + Vector2(RADIUS + 2, -4)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if pos.x + width > sheet_bounds.end.x:
		pos.x = center.x - RADIUS - 2 - width
	pos.y = maxf(pos.y, sheet_bounds.position.y + font.get_ascent(16))
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color.WHITE)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
