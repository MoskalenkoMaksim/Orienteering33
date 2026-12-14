class_name ForestMap
extends Node3D
## Собирает геометрию из фиксированной раскладки карты.

enum CourseCell { BLOCKED = 1, VISITED = 2, REACHABLE = 4 }

const GRID_STEP := 4.0
const TRUNK_RADIUS := 0.28
const TRUNK_HEIGHT := 4.0
const TRAIL_WIDTH := 5.5
const MEADOW_COLOR := Color("#647548")
const MOSS_COLOR := Color("#344d32")
const VERGE_COLOR := Color("#73674c")
const TRAIL_COLOR := Color("#927456")
const WET_BANK_COLOR := Color("#807056")
const CUT_EARTH_COLOR := Color("#69513c")
const STREAM_BED_COLOR := Color("#534b37")
const MIN_STREAM_GRADE := 0.02
const STREAM_BANK_TOE := 0.36
const WATER_SHADER := preload("res://assets/shaders/forest_water.gdshader")
const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _bounds: Rect2
var _cells: Vector2i
var _step: Vector2
var _heights := PackedFloat32Array()
var _water_depths := PackedFloat32Array()
# Центр X/Z и радиус проекции коллизии на карту.
var _obstacle_footprints: Array[Vector3] = []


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


func _build_terrain(config: MapConfig) -> void:
	_heights.resize((_cells.x + 1) * (_cells.y + 1))
	_water_depths.resize(_heights.size())
	var colors := PackedColorArray()
	colors.resize(_heights.size())
	var stream_beds: Dictionary[MapConfig.Landform, PackedFloat32Array] = {}
	for landform in config.landforms:
		if landform.kind == MapConfig.Landform.Kind.STREAM:
			stream_beds[landform] = _stream_bed_profile(landform, config.hills)
	for z in range(_cells.y + 1):
		for x in range(_cells.x + 1):
			var point := _bounds.position + Vector2(x, z) * _step
			var index := _grid_index(x, z)
			var elevation := _hill_height(point, config.hills)
			var color := _ground_color(point, config.trails)
			var water_level := -INF
			var depth_floor := -1.0
			for landform in config.landforms:
				if not landform.bounds.has_point(point):
					continue
				var closest := landform.path[0]
				var segment := 0
				var along := 0.0
				if landform.path.size() > 1:
					segment = landform.closest_segment(point)
					var from := landform.path[segment]
					var direction := landform.path[segment + 1] - from
					along = clampf(
						(point - from).dot(direction) / direction.length_squared(), 0.0, 1.0
					)
					closest = from + direction * along
				var distance := point.distance_to(closest) / landform.radius
				if distance >= 1.0:
					continue
				var blend := 1.0 - smoothstep(0.10, 1.0, distance)
				if landform.kind == MapConfig.Landform.Kind.STREAM:
					var bed_profile := stream_beds[landform]
					var bed := lerpf(bed_profile[segment], bed_profile[segment + 1], along)
					var level := bed + landform.water_depth
					var bank_grade := (landform.water_depth + 0.25) / (STREAM_BANK_TOE - 0.10)
					var channel := bed + maxf(0.0, distance - 0.10) * bank_grade
					elevation = lerpf(
						channel, elevation, smoothstep(STREAM_BANK_TOE, 1.0, distance)
					)
					# Склон снаружи берега может опуститься ниже воды в русле.
					if distance >= STREAM_BANK_TOE:
						level = minf(level, elevation - (channel - level))
					water_level = maxf(water_level, level)
					# Сохраняем полную разницу высот для точного пересечения воды с берегом.
					depth_floor = -INF
					var soil := STREAM_BED_COLOR.lerp(
						WET_BANK_COLOR, smoothstep(0.18, 0.54, distance)
					)
					color = color.lerp(soil, 1.0 - smoothstep(0.35, 0.82, distance))
				elif landform.water_depth > 0.0:
					var bed := _hill_height(closest, config.hills) - landform.depth
					elevation = lerpf(elevation, bed, blend)
					water_level = maxf(water_level, bed + landform.water_depth)
					color = color.lerp(WET_BANK_COLOR, blend)
				else:
					elevation -= landform.depth * blend
					color = color.lerp(CUT_EARTH_COLOR, blend * 0.88)
			_heights[index] = elevation
			_water_depths[index] = maxf(water_level - elevation, depth_floor)
			colors[index] = color

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_material := ShaderMaterial.new()
	water_material.shader = WATER_SHADER
	water.set_material(water_material)
	var has_water := false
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
			var facet := sin(float(x * 91 + z * 37)) * 0.024
			_add_face(
				surface, a, b, c, ca.lightened(facet), cb.lightened(facet), cc.lightened(facet)
			)
			_add_face(
				surface, b, d, c, cb.lightened(-facet), cd.lightened(-facet), cc.lightened(-facet)
			)
			var da := _water_depths[_grid_index(x, z)]
			var db := _water_depths[_grid_index(x + 1, z)]
			var dc := _water_depths[_grid_index(x, z + 1)]
			var dd := _water_depths[_grid_index(x + 1, z + 1)]
			if maxf(da, maxf(db, dc)) > 0.0:
				_add_water_face(water, [a, b, c], Vector3(da, db, dc))
				has_water = true
			if maxf(db, maxf(dd, dc)) > 0.0:
				_add_water_face(water, [b, d, c], Vector3(db, dd, dc))
				has_water = true
	var mesh := surface.commit()
	var terrain := _add_mesh(self, "Terrain", mesh, Vector3.ZERO)
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ground := _static_body("Ground")
	_add_collision(ground, mesh.create_trimesh_shape(), Vector3.ZERO)
	if has_water:
		var water_mesh := _add_mesh(self, "Water", water.commit(), Vector3.ZERO)
		water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _stream_bed_profile(stream: MapConfig.Landform, hills: Array[Vector4]) -> PackedFloat32Array:
	var elevations := PackedFloat32Array()
	var previous := INF
	# Точки ручья идут от истока вниз по течению.
	for index in stream.path.size():
		var point := stream.path[index]
		var bed := _hill_height(point, hills) - stream.depth
		if index > 0:
			var segment_length := stream.path[index - 1].distance_to(point)
			bed = minf(bed, previous - segment_length * MIN_STREAM_GRADE)
		elevations.append(bed)
		previous = bed
	return elevations


func _add_water_face(surface: SurfaceTool, corners: Array[Vector3], depths: Vector3) -> void:
	# Обрезаем треугольник по нулевой глубине на тех же рёбрах, что у рельефа.
	var outline := PackedVector3Array()
	var water_depths := PackedFloat32Array()
	for index in 3:
		var next := (index + 1) % 3
		var depth := depths[index]
		if depth > 0.0:
			outline.append(corners[index] + Vector3.UP * depth)
			water_depths.append(depth)
		if (depth > 0.0) != (depths[next] > 0.0):
			outline.append(corners[index].lerp(corners[next], depth / (depth - depths[next])))
			water_depths.append(0.0)
	for index in range(1, outline.size() - 1):
		var a := outline[0]
		var b := outline[index]
		var c := outline[index + 1]
		if (c - a).cross(b - a).length_squared() > 0.000001:
			_add_face(
				surface,
				a,
				b,
				c,
				Color(water_depths[0], 0, 0),
				Color(water_depths[index], 0, 0),
				Color(water_depths[index + 1], 0, 0)
			)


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
			var closest := Geometry2D.get_closest_point_to_segment(
				point, trail[index - 1], trail[index]
			)
			distance_squared = minf(distance_squared, point.distance_squared_to(closest))
	var distance := sqrt(distance_squared)
	var patches := 0.5 + 0.25 * sin(point.x * 0.026 + cos(point.y * 0.035))
	patches += 0.20 * cos(point.y * 0.062 + point.x * 0.043)
	var forest_floor := MOSS_COLOR.lerp(MEADOW_COLOR, patches)
	var verge := forest_floor.lerp(VERGE_COLOR, 1.0 - smoothstep(3.0, 9.0, distance))
	return verge.lerp(TRAIL_COLOR, 1.0 - smoothstep(2.0, TRAIL_WIDTH, distance))


func _grid_index(x: int, z: int) -> int:
	return z * (_cells.x + 1) + x


func _grid_vertex(x: int, z: int) -> Vector3:
	var point := _bounds.position + Vector2(x, z) * _step
	return Vector3(point.x, _heights[_grid_index(x, z)], point.y)


func ground_position(point: Vector2) -> Vector3:
	return Vector3(point.x, _sample_grid(point, _heights), point.y)


func reachable_checkpoint_sites(
	start: Vector2,
	sites: Array[MapConfig.CheckpointSite],
	max_grade: float,
	player_clearance: float,
	checkpoint_clearance: float
) -> Array[MapConfig.CheckpointSite]:
	var flags := PackedByteArray()
	flags.resize(_cells.x * _cells.y)
	for footprint in _obstacle_footprints:
		var center := Vector2(footprint.x, footprint.y)
		var player_radius := footprint.z + player_clearance
		var reach := Vector2.ONE * player_radius
		var first := _terrain_cell(center - reach)
		var last := _terrain_cell(center + reach)
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var index := z * _cells.x + x
				var origin := _bounds.position + Vector2(x, z) * _step
				var closest := center.clamp(origin, origin + _step)
				if center.distance_squared_to(closest) <= player_radius * player_radius:
					flags[index] |= CourseCell.BLOCKED
	var start_cell := _terrain_cell(start)
	var queue: Array[Vector2i] = [start_cell]
	flags[start_cell.y * _cells.x + start_cell.x] |= CourseCell.VISITED
	var next := 0
	var grade_squared := max_grade * max_grade
	while next < queue.size():
		var cell := queue[next]
		next += 1
		var cell_index := cell.y * _cells.x + cell.x
		if (
			flags[cell_index] & CourseCell.BLOCKED
			or not _cell_has_walkable_slope(cell, grade_squared)
		):
			continue
		flags[cell_index] |= CourseCell.REACHABLE
		for offset: Vector2i in NEIGHBORS:
			var neighbor := cell + offset
			if neighbor.x < 0 or neighbor.y < 0 or neighbor.x >= _cells.x or neighbor.y >= _cells.y:
				continue
			var index := neighbor.y * _cells.x + neighbor.x
			if not (flags[index] & CourseCell.VISITED):
				flags[index] |= CourseCell.VISITED
				queue.append(neighbor)

	var reachable: Array[MapConfig.CheckpointSite] = []
	var inner_bounds := _bounds.grow(-checkpoint_clearance)
	for site in sites:
		var point := site.position
		var cell := _terrain_cell(point)
		if (
			inner_bounds.has_point(point)
			and (flags[cell.y * _cells.x + cell.x] & CourseCell.REACHABLE)
			and water_depth_at(ground_position(point)) == 0.0
			and _has_obstacle_clearance(point, checkpoint_clearance)
		):
			reachable.append(site)
	return reachable


func _has_obstacle_clearance(point: Vector2, clearance: float) -> bool:
	for footprint in _obstacle_footprints:
		if (
			point.distance_squared_to(Vector2(footprint.x, footprint.y))
			<= (footprint.z + clearance) ** 2
		):
			return false
	return true


func _terrain_cell(point: Vector2) -> Vector2i:
	return Vector2i((point - _bounds.position) / _step).clamp(Vector2i.ZERO, _cells - Vector2i.ONE)


func _cell_has_walkable_slope(cell: Vector2i, grade_squared: float) -> bool:
	# Проверяем обе грани сетки, по которым действительно движется капсула игрока.
	var a := _heights[_grid_index(cell.x, cell.y)]
	var b := _heights[_grid_index(cell.x + 1, cell.y)]
	var c := _heights[_grid_index(cell.x, cell.y + 1)]
	var d := _heights[_grid_index(cell.x + 1, cell.y + 1)]
	return (
		Vector2((b - a) / _step.x, (c - a) / _step.y).length_squared() <= grade_squared
		and Vector2((d - c) / _step.x, (d - b) / _step.y).length_squared() <= grade_squared
	)


func water_depth_at(feet: Vector3) -> float:
	var point := Vector2(feet.x, feet.z)
	if not _bounds.has_point(point):
		return 0.0
	var depth := _sample_grid(point, _water_depths)
	if depth <= 0.0:
		return 0.0
	return clampf(_sample_grid(point, _heights) + depth - feet.y, 0.0, depth)


func _sample_grid(point: Vector2, values: PackedFloat32Array) -> float:
	var grid := (point - _bounds.position) / _step
	var cell := _terrain_cell(point)
	var uv := grid - Vector2(cell)
	var b := values[_grid_index(cell.x + 1, cell.y)]
	var c := values[_grid_index(cell.x, cell.y + 1)]
	# Используем ту же диагональ и интерполяцию, что и у треугольников рельефа.
	if uv.x + uv.y <= 1.0:
		var a := values[_grid_index(cell.x, cell.y)]
		return a * (1.0 - uv.x - uv.y) + b * uv.x + c * uv.y
	var d := values[_grid_index(cell.x + 1, cell.y + 1)]
	return b * (1.0 - uv.y) + c * (1.0 - uv.x) + d * (uv.x + uv.y - 1.0)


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
	var trunk := _cone(TRUNK_RADIUS, 0.15, TRUNK_HEIGHT, Color("#67503a"))
	var lower := _faceted_crown(2.55, 4.8)
	var upper := _faceted_crown(1.65, 4.0)
	var trunks := _tree_batch("Trunks", trunk, trees.size())
	var lower_crowns := _tree_batch("LowerCrowns", lower, trees.size())
	var upper_crowns := _tree_batch("UpperCrowns", upper, trees.size())
	var understory := _tree_batch(
		"Understory", _faceted_crown(0.65, 0.85), ceili(trees.size() / 7.0)
	)
	var obstacles := _static_body("TreeCollisions")
	var shapes_by_scale: Dictionary[float, CylinderShape3D] = {}
	var shrub_index := 0
	for index in trees.size():
		var tree := trees[index]
		var scale_factor := tree.z
		var base := ground_position(Vector2(tree.x, tree.y))
		var basis := Basis(Vector3.UP, index * 2.39996).scaled(Vector3.ONE * scale_factor)
		var trunk_center := base + Vector3.UP * (TRUNK_HEIGHT * 0.5 - 0.08) * scale_factor
		trunks.set_instance_transform(index, Transform3D(basis, trunk_center))
		var variation := (sin(index * 13.72) + 1.0) * 0.5
		var crown_basis := basis.scaled(
			Vector3(0.82 + variation * 0.30, 1.14 - variation * 0.25, 0.82 + variation * 0.30)
		)
		lower_crowns.set_instance_transform(
			index, Transform3D(crown_basis, base + Vector3.UP * 4.2 * scale_factor)
		)
		var upper_basis := crown_basis.rotated(Vector3.UP, 0.47)
		upper_crowns.set_instance_transform(
			index, Transform3D(upper_basis, base + Vector3.UP * 6.04 * scale_factor)
		)
		lower_crowns.set_instance_color(index, Color("#325542").lerp(Color("#556442"), variation))
		upper_crowns.set_instance_color(index, Color("#446e50").lerp(Color("#74844d"), variation))
		if index % 7 == 0:
			var shrub_point := Vector2(tree.x, tree.y) + Vector2(basis.x.x, basis.x.z) * 1.45
			shrub_point = shrub_point.clamp(_bounds.position, _bounds.end)
			var shrub_center := ground_position(shrub_point) + Vector3.UP * 0.33 * scale_factor
			understory.set_instance_transform(shrub_index, Transform3D(basis, shrub_center))
			understory.set_instance_color(
				shrub_index, Color("#637643").lerp(Color("#929455"), variation)
			)
			shrub_index += 1
		if not shapes_by_scale.has(scale_factor):
			var shape := CylinderShape3D.new()
			shape.radius = TRUNK_RADIUS * scale_factor
			shape.height = TRUNK_HEIGHT * scale_factor
			shapes_by_scale[scale_factor] = shape
		_add_collision(obstacles, shapes_by_scale[scale_factor], trunk_center)
		_obstacle_footprints.append(Vector3(tree.x, tree.y, TRUNK_RADIUS * scale_factor))


func _faceted_crown(radius: float, height: float) -> ArrayMesh:
	const SIDES := 7
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	var ring := PackedVector3Array()
	for index in SIDES:
		var angle := TAU * index / SIDES
		var spread := radius * (1.0 - 0.12 * (index % 3))
		ring.append(
			Vector3(cos(angle) * spread, height * (-0.28 + 0.05 * (index % 2)), sin(angle) * spread)
		)
	var top := Vector3(radius * 0.10, height * 0.63, -radius * 0.08)
	var bottom := Vector3.DOWN * height * 0.50
	for index in SIDES:
		var next := (index + 1) % SIDES
		var shade := Color.WHITE.darkened(0.045 * (index % 4))
		var underside := shade.darkened(0.22)
		_add_face(surface, top, ring[index], ring[next], shade, shade, shade)
		_add_face(surface, bottom, ring[next], ring[index], underside, underside, underside)
	return surface.commit()


func _tree_batch(node_name: String, mesh: Mesh, count: int) -> MultiMesh:
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	node.multimesh = batch
	if node_name == "Understory":
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
		var base := ground_position(Vector2(rock.x, rock.y))
		var center := base + Vector3.UP * rock.z * 0.23
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var material := _material(Color.WHITE)
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		surface.set_material(material)
		var scale_factor := Vector3(1.55, 0.9, 1.2) * rock.z
		for face in range(0, source_faces.size(), 3):
			var a := source_faces[face] * scale_factor
			var b := source_faces[face + 1] * scale_factor
			var c := source_faces[face + 2] * scale_factor
			if (c - a).cross(b - a).length_squared() > 0.000001:
				var stone := Color("#908f81") if (a + b + c).y > 0 else Color("#646e50")
				stone = stone.darkened(float((index + face) % 4) * 0.055)
				_add_face(surface, a, b, c, stone, stone, stone)
		var mesh := surface.commit()
		var instance := _add_mesh(self, "Boulder%d" % index, mesh, center)
		instance.rotation.y = index * 2.39996
		var collision := _add_collision(body, mesh.create_convex_shape(), center)
		collision.rotation.y = instance.rotation.y
		_obstacle_footprints.append(Vector3(rock.x, rock.y, source.radius * scale_factor.x))


func _add_marker(
	parent: Node3D, node_name: String, point: Vector2, caption: String, color: Color
) -> void:
	var marker := Node3D.new()
	marker.name = node_name
	marker.position = ground_position(point)
	parent.add_child(marker)
	var sign := Node3D.new()
	sign.name = "Sign"
	sign.position = ground_position(point + Vector2(1.48, 0)) - marker.position
	marker.add_child(sign)
	var post := _cone(0.065, 0.05, 2.15, Color("#72523a"))
	_add_mesh(sign, "LeftPost", post, Vector3(-0.56, 1.075, 0))
	_add_mesh(sign, "RightPost", post, Vector3(0.56, 1.075, 0))
	var backing := BoxMesh.new()
	backing.size = Vector3(1.48, 0.56, 0.12)
	backing.material = _material(Color("#e1cba4"))
	_add_mesh(sign, "Frame", backing, Vector3.UP * 1.91)
	var panel := BoxMesh.new()
	panel.size = Vector3(1.36, 0.44, 0.14)
	panel.material = _material(color)
	_add_mesh(sign, "Panel", panel, Vector3.UP * 1.91)
	var label := Label3D.new()
	label.text = caption
	label.font_size = 36
	label.outline_size = 8
	label.pixel_size = 0.009
	label.modulate = Color("#fff3d8")
	label.outline_modulate = Color("#23312a")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.4
	sign.add_child(label)


func _add_face(
	surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color
) -> void:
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
