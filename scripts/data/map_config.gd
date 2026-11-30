class_name MapConfig
extends RefCounted
## Координаты X/Z в метрах. Высота точек определяется поверхностью карты.

const REQUIRED_CHECKPOINT_COUNT := 8

var map_id: StringName
var bounds: Rect2
var start: Vector2
var finish: Vector2
## Порядок элементов совпадает с порядком на дистанции.
var checkpoints: Array[Vector2] = []
## Центр X/Z, радиус и высота холма в метрах.
var hills: Array[Vector4] = []
var trails: Array[PackedVector2Array] = []
## Центр X/Z и масштаб экземпляра примитива.
var trees: Array[Vector3] = []
var rocks: Array[Vector3] = []
