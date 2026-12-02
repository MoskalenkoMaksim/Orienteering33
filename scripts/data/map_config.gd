class_name MapConfig
extends RefCounted
## Координаты X/Z в метрах. Высота точек определяется поверхностью карты.

const REQUIRED_CHECKPOINT_COUNT := 8


class Landform:
	enum Kind { STREAM, LAKE, PIT, DITCH }

	var kind: Kind
	var path: PackedVector2Array
	var radius: float
	var depth: float
	var water_depth: float
	var bounds: Rect2

	func _init(type: Kind, points: PackedVector2Array, width: float, cut: float, water: float) -> void:
		kind = type
		path = points
		radius = width
		depth = cut
		water_depth = water
		bounds = Rect2(path[0], Vector2.ZERO)
		for point in path:
			bounds = bounds.expand(point)
		bounds = bounds.grow(radius)

	func closest_point(point: Vector2) -> Vector2:
		var closest := path[0]
		var distance := point.distance_squared_to(closest)
		for index in range(1, path.size()):
			var candidate := Geometry2D.get_closest_point_to_segment(point, path[index - 1], path[index])
			var candidate_distance := point.distance_squared_to(candidate)
			if candidate_distance < distance:
				closest = candidate
				distance = candidate_distance
		return closest


var map_id: StringName
var bounds: Rect2
var start: Vector2
var finish: Vector2
## Порядок элементов совпадает с порядком на дистанции.
var checkpoints: Array[Vector2] = []
## Центр X/Z, радиус и высота холма в метрах.
var hills: Array[Vector4] = []
var trails: Array[PackedVector2Array] = []
var landforms: Array[Landform] = []
## Центр X/Z и масштаб экземпляра примитива.
var trees: Array[Vector3] = []
var rocks: Array[Vector3] = []
