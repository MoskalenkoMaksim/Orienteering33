class_name ForestMap
extends Node3D
## Собирает геометрию из фиксированной раскладки карты.

const GRID_STEP := 4.0
const TRUNK_RADIUS := 0.28
const TRUNK_HEIGHT := 4.0
const TRAIL_WIDTH := 5.5
const GROUND_COLOR := Color("#5e7947")
const TRAIL_COLOR := Color("#ac8861")

var _bounds: Rect2
var _cells: Vector2i
var _step: Vector2
var _heights := PackedFloat32Array()


func build(config: MapConfig) -> void:
	_bounds = config.bounds
	_cells = Vector2i((_bounds.size / GRID_STEP).ceil())
	_step = _bounds.size / Vector2(_cells)
	_build_terrain(config)
	_build_boundary()
	_build_trees(config.trees)
	_build_rocks(config.rocks)

	_add_marker(self, "Start", config.start, "СТАРТ", Color("#427e9d"))
	_add_marker(self, "Finish", config.finish, "ФИНИШ", Color("#b74f4a"))
	var checkpoints := Node3D.new()
	checkpoints.name = "Checkpoints"
	add_child(checkpoints)
	for index in config.checkpoints.size():
		var number := index + 1
		_add_marker(checkpoints, "Checkpoint%d" % number, config.checkpoints[index],
			"КП %d" % number, Color("#dc702e"))


func _build_terrain(config: MapConfig) -> void:
	_heights.resize((_cells.x + 1) * (_cells.y + 1))
	var colors := PackedColorArray()
	colors.resize(_heights.size())
	for z in range(_cells.y + 1):
		for x in range(_cells.x + 1):
			var point := _bounds.position + Vector2(x, z) * _step
			var index := _grid_index(x, z)
			_heights[index] = _hill_height(point, config.hills)
			colors[index] = _ground_color(point, config.trails)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	for z in _cells.y:
		for x in _cells.x:
			var a := _grid_vertex(x, z)
			var b := _grid_vertex(x + 1, z)
			var c := _grid_vertex(x, z + 1)
			var d := _grid_vertex(x + 1, z + 1)
			var ca := colors[_grid_index(x, z)]
			var cb := colors[_grid_index(x + 1, z)]
			var cc := colors[_grid_index(x, z + 1)]
			var cd := colors[_grid_index(x + 1, z + 1)]
			_add_face(surface, a, b, c, ca, cb, cc)
			_add_face(surface, b, d, c, cb, cd, cc)
	var mesh := surface.commit()
	_add_mesh(self, "Terrain", mesh, Vector3.ZERO)
	var ground := _static_body("Ground")
	_add_collision(ground, mesh.create_trimesh_shape(), Vector3.ZERO)


func _hill_height(point: Vector2, hills: Array[Vector4]) -> float:
	var height := 0.0
	for hill in hills:
		var distance := point.distance_to(Vector2(hill.x, hill.y)) / hill.z
		height += hill.w * (1.0 - smoothstep(0.0, 1.0, distance))
	return height


func _ground_color(point: Vector2, trails: Array[PackedVector2Array]) -> Color:
	var distance_squared := INF
	for trail in trails:
		for index in range(1, trail.size()):
			var closest := Geometry2D.get_closest_point_to_segment(point, trail[index - 1], trail[index])
			distance_squared = minf(distance_squared, point.distance_squared_to(closest))
	var trail_weight := 1.0 - smoothstep(2.0, TRAIL_WIDTH, sqrt(distance_squared))
	var variation := 0.91 + 0.07 * sin(point.x * 0.057 + cos(point.y * 0.028))
	var color := GROUND_COLOR.lerp(TRAIL_COLOR, trail_weight)
	return Color(color.r * variation, color.g * variation, color.b * variation)


func _grid_index(x: int, z: int) -> int:
	return z * (_cells.x + 1) + x


func _grid_vertex(x: int, z: int) -> Vector3:
	var point := _bounds.position + Vector2(x, z) * _step
	return Vector3(point.x, _heights[_grid_index(x, z)], point.y)


func _on_ground(point: Vector2) -> Vector3:
	var grid := (point - _bounds.position) / _step
	var cell := Vector2i(grid).clamp(Vector2i.ZERO, _cells - Vector2i.ONE)
	var uv := grid - Vector2(cell)
	var b := _heights[_grid_index(cell.x + 1, cell.y)]
	var c := _heights[_grid_index(cell.x, cell.y + 1)]
	# Используем ту же диагональ и интерполяцию, что и у треугольников рельефа.
	var height := b * uv.x + c * uv.y
	if uv.x + uv.y <= 1.0:
		height += _heights[_grid_index(cell.x, cell.y)] * (1.0 - uv.x - uv.y)
	else:
		var d := _heights[_grid_index(cell.x + 1, cell.y + 1)]
		height = b * (1.0 - uv.y) + c * (1.0 - uv.x) + d * (uv.x + uv.y - 1.0)
	return Vector3(point.x, height, point.y)


func _build_boundary() -> void:
	var body := _static_body("Boundary")
	body.add_to_group("map_boundary")
	var center := _bounds.get_center()
	var height := 0.0
	for elevation in _heights:
		height = maxf(height, elevation)
	var wall_height := height + 24.0
	var wall_y := wall_height / 2.0 - 4.0
	var x_wall := BoxShape3D.new()
	x_wall.size = Vector3(2.0, wall_height, _bounds.size.y + 4.0)
	_add_collision(body, x_wall, Vector3(_bounds.position.x - 1.0, wall_y, center.y))
	_add_collision(body, x_wall, Vector3(_bounds.end.x + 1.0, wall_y, center.y))
	var z_wall := BoxShape3D.new()
	z_wall.size = Vector3(_bounds.size.x + 4.0, wall_height, 2.0)
	_add_collision(body, z_wall, Vector3(center.x, wall_y, _bounds.position.y - 1.0))
	_add_collision(body, z_wall, Vector3(center.x, wall_y, _bounds.end.y + 1.0))


func _build_trees(trees: Array[Vector3]) -> void:
	if trees.is_empty():
		return
	var trunk := _cone(TRUNK_RADIUS, 0.19, TRUNK_HEIGHT, Color("#6b472e"))
	var lower := _cone(2.45, 0.10, 4.8, Color("#315e42"))
	var upper := _cone(1.75, 0.0, 4.4, Color("#48744b"))
	lower.material.vertex_color_use_as_albedo = true
	upper.material.vertex_color_use_as_albedo = true
	var trunks := _tree_batch("Trunks", trunk, trees.size())
	var lower_crowns := _tree_batch("LowerCrowns", lower, trees.size())
	var upper_crowns := _tree_batch("UpperCrowns", upper, trees.size())
	var obstacles := _static_body("TreeCollisions")
	var shapes_by_scale: Dictionary[float, CylinderShape3D] = {}
	for index in trees.size():
		var tree := trees[index]
		var scale_factor := tree.z
		var base := _on_ground(Vector2(tree.x, tree.y))
		var basis := Basis(Vector3.UP, index * 2.39996).scaled(Vector3.ONE * scale_factor)
		var trunk_center := base + Vector3.UP * (TRUNK_HEIGHT * 0.5 - 0.08) * scale_factor
		trunks.set_instance_transform(index, Transform3D(basis, trunk_center))
		lower_crowns.set_instance_transform(index, Transform3D(basis, base + Vector3.UP * 4.2 * scale_factor))
		upper_crowns.set_instance_transform(index, Transform3D(basis, base + Vector3.UP * 6.2 * scale_factor))
		var tint := lerpf(0.71, 1.0, (sin(index * 13.72) + 1.0) * 0.5)
		lower_crowns.set_instance_color(index, Color(tint, tint, tint))
		upper_crowns.set_instance_color(index, Color(tint, tint, tint))
		if not shapes_by_scale.has(scale_factor):
			var shape := CylinderShape3D.new()
			shape.radius = TRUNK_RADIUS * scale_factor
			shape.height = TRUNK_HEIGHT * scale_factor
			shapes_by_scale[scale_factor] = shape
		_add_collision(obstacles, shapes_by_scale[scale_factor], trunk_center)


func _tree_batch(node_name: String, mesh: Mesh, count: int) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	node.multimesh = batch
	add_child(node)
	return batch


func _build_rocks(rocks: Array[Vector3]) -> void:
	if rocks.is_empty():
		return
	var body := _static_body("RockCollisions")
	var source := SphereMesh.new()
	source.radial_segments = 6
	source.rings = 2
	var source_faces := source.get_faces()
	for index in rocks.size():
		var rock := rocks[index]
		var base := _on_ground(Vector2(rock.x, rock.y))
		var center := base + Vector3.UP * rock.z * 0.23
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(_material(Color("#7b807b").darkened(float(index % 4) * 0.055)))
		var scale_factor := Vector3(1.55, 0.9, 1.2) * rock.z
		for face in range(0, source_faces.size(), 3):
			var a := source_faces[face] * scale_factor
			var b := source_faces[face + 1] * scale_factor
			var c := source_faces[face + 2] * scale_factor
			if (c - a).cross(b - a).length_squared() > 0.000001:
				_add_face(surface, a, b, c, Color.WHITE, Color.WHITE, Color.WHITE)
		var mesh := surface.commit()
		var instance := _add_mesh(self, "Boulder%d" % index, mesh, center)
		instance.rotation.y = index * 2.39996
		var collision := _add_collision(body, mesh.create_convex_shape(), center)
		collision.rotation.y = instance.rotation.y


func _add_marker(parent: Node3D, node_name: String, point: Vector2, caption: String, color: Color) -> void:
	var marker := Node3D.new()
	marker.name = node_name
	marker.position = _on_ground(point)
	parent.add_child(marker)
	_add_mesh(marker, "Post", _cone(0.075, 0.065, 2.1, Color("#523a29")), Vector3.UP * 1.05)
	var panel := BoxMesh.new()
	panel.size = Vector3(0.96, 0.53, 0.08)
	panel.material = _material(color)
	_add_mesh(marker, "Panel", panel, Vector3.UP * 1.85)
	var label := Label3D.new()
	label.text = caption
	label.font_size = 36
	label.outline_size = 8
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.4
	marker.add_child(label)


func _add_face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.set_color(ca)
	surface.add_vertex(a)
	surface.set_color(cb)
	surface.add_vertex(b)
	surface.set_color(cc)
	surface.add_vertex(c)


func _cone(bottom: float, top: float, height: float, color: Color) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 7
	mesh.rings = 0
	mesh.material = _material(color)
	return mesh


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material


func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


func _static_body(node_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	add_child(body)
	return body


func _add_collision(body: StaticBody3D, shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = at
	body.add_child(collision)
	return collision
