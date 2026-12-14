class_name CompassWidget
extends Control

const NORTH := Vector2.UP
const NEEDLE_COLOR := Color("#ffc26b")

var _heading := NORTH


func set_heading(heading: Vector2) -> void:
	if not _heading.is_equal_approx(heading):
		_heading = heading
		queue_redraw()


## В координатах карты +X смотрит вправо, +Z — вниз, север — вверх (-Z).
static func north_in_view(heading: Vector2) -> Vector2:
	return NORTH.rotated(heading.angle_to(NORTH))


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(center.x, center.y) - 2.0
	draw_circle(center, radius, Color("#14251f"), true, -1.0, true)
	draw_arc(center, radius - 1.0, 0.0, TAU, 48, Color("#76897a"), 1.5, true)
	for direction in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		draw_line(
			center + direction * (radius - 7),
			center + direction * (radius - 3),
			Color("#bbc9bf"),
			1.5,
			true
		)

	var north := north_in_view(_heading)
	var side := north.orthogonal() * radius * 0.16
	draw_colored_polygon(
		PackedVector2Array([center - north * radius * 0.48, center - side, center + side]),
		Color("#a5b3aa")
	)
	draw_colored_polygon(
		PackedVector2Array([center + north * radius * 0.67, center + side, center - side]),
		NEEDLE_COLOR
	)
	draw_circle(center, 2.0, Color("#14251f"))
	var font := get_theme_default_font()
	var north_label := center + north * radius * 0.81
	north_label += Vector2(
		-font.get_string_size("С", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5,
		(font.get_ascent(12) - font.get_descent(12)) * 0.5
	)
	draw_string(font, north_label, "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, NEEDLE_COLOR)
