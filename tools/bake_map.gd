extends Node
## Пересборка основы: godot --headless res://tools/bake_map.tscn

const MAP_ID := "map_01"
const PAPER_SCALE := 1.5  # пикселей на метр
const CONTOUR_INTERVAL := 5.0
const EARTH := "#995831"


func _ready() -> void:
	var loader := WorldManager.new()
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/maps/%s.json" % MAP_ID)
	)
	var config := loader._read_config(data, MAP_ID)
	loader.free()
	if config == null:
		get_tree().quit(1)
		return
	var world := ForestMap.new()
	world.build(config)
	var paper := _vegetation(config)
	var ink := PackedStringArray()
	var bounds := config.bounds
	ink.append(
		(
			'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s %s %s %s">'
			% [
				paper.get_width(),
				paper.get_height(),
				bounds.position.x,
				bounds.position.y,
				bounds.size.x,
				bounds.size.y
			]
		)
	)
	_contours(ink, world.get_node("Terrain").mesh.get_faces())
	var water := world.get_node_or_null("Water") as MeshInstance3D
	if water:
		var faces := water.mesh.get_faces()
		var triangles := PackedStringArray()
		for i in range(0, faces.size(), 3):
			triangles.append(
				(
					"M%.2f %.2f L%.2f %.2f %.2f %.2fZ"
					% [
						faces[i].x,
						faces[i].z,
						faces[i + 1].x,
						faces[i + 1].z,
						faces[i + 2].x,
						faces[i + 2].z
					]
				)
			)
		ink.append('<path fill="#66bde6" d="%s"/>' % " ".join(triangles))
	for feature in config.landforms:
		if feature.kind == MapConfig.Landform.Kind.PIT:
			var pit_symbol := (
				'<path transform="translate(%s %s)" d="M-5 -3 L0 4 5 -3" '
				+ 'fill="none" stroke="%s" stroke-width="2.7"/>'
			)
			ink.append(pit_symbol % [feature.path[0].x, feature.path[0].y, EARTH])
		elif feature.kind == MapConfig.Landform.Kind.DITCH:
			var ditch_symbol := (
				'<polyline points="%s" fill="none" stroke="%s" stroke-width="2.8" '
				+ 'stroke-linecap="round" stroke-dasharray="0.5 4"/>'
			)
			ink.append(ditch_symbol % [_points(feature.path), EARTH])
	for trail in config.trails:
		var trail_symbol := (
			'<polyline points="%s" fill="none" stroke="#262523" '
			+ 'stroke-width="2.5" stroke-dasharray="9 3"/>'
		)
		ink.append(trail_symbol % _points(trail))
	for rock in config.rocks:
		ink.append(
			'<circle cx="%s" cy="%s" r="%s" fill="#222222"/>' % [rock.x, rock.y, maxf(2.4, rock.z)]
		)
	ink.append("</svg>")
	var overlay := Image.new()
	var err := overlay.load_svg_from_string("".join(ink))
	if err == OK:
		overlay.convert(Image.FORMAT_RGBA8)
		paper.blend_rect(overlay, Rect2i(Vector2i.ZERO, overlay.get_size()), Vector2i.ZERO)
		err = paper.save_png("res://assets/maps/%s.png" % MAP_ID)
	world.free()
	get_tree().quit(err)


func _points(path: PackedVector2Array) -> String:
	var pairs := PackedStringArray()
	for point in path:
		pairs.append("%s,%s" % [point.x, point.y])
	return " ".join(pairs)


func _contours(ink: PackedStringArray, faces: PackedVector3Array) -> void:
	var normal := PackedStringArray()
	var index_lines := PackedStringArray()
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var low := minf(a.y, minf(b.y, c.y))
		var high := maxf(a.y, maxf(b.y, c.y))
		for level in range(floori(low / CONTOUR_INTERVAL) + 1, floori(high / CONTOUR_INTERVAL) + 1):
			var height := level * CONTOUR_INTERVAL
			var cuts := PackedVector2Array()
			for j in 3:
				var p := faces[i + j]
				var q := faces[i + (j + 1) % 3]
				if (p.y < height) != (q.y < height):
					var hit := p.lerp(q, (height - p.y) / (q.y - p.y))
					cuts.append(Vector2(hit.x, hit.z))
			if cuts.size() == 2:
				var segment := (
					"M%.2f %.2f L%.2f %.2f" % [cuts[0].x, cuts[0].y, cuts[1].x, cuts[1].y]
				)
				if level % 5 == 0:
					index_lines.append(segment)
				else:
					normal.append(segment)
	for lines in [normal, index_lines]:
		(
			ink
			. append(
				(
					'<path fill="none" stroke="#af7345" stroke-linecap="round" stroke-width="%s" d="%s"/>'
					% [1.8 if lines == index_lines else 1.0, " ".join(lines)]
				)
			)
		)


func _vegetation(config: MapConfig) -> Image:
	# Обобщаем плотность крон в окрестности 30 м, сохраняя открытые участки.
	const STEP := 5.0
	var grid := Vector2i((config.bounds.size / STEP).ceil()) + Vector2i.ONE
	var density := Image.create_empty(grid.x, grid.y, false, Image.FORMAT_RF)
	for tree in config.trees:
		var pos := (Vector2(tree.x, tree.y) - config.bounds.position) / STEP
		var center := Vector2i(pos.round())
		for y in range(maxi(0, center.y - 6), mini(grid.y, center.y + 7)):
			for x in range(maxi(0, center.x - 6), mini(grid.x, center.x + 7)):
				var weight := maxf(0, 1.0 - pos.distance_squared_to(Vector2(x, y)) / 36.0)
				var value := density.get_pixel(x, y).r + weight * weight * tree.z
				density.set_pixel(x, y, Color(value, 0, 0))
	var size_px := Vector2i((config.bounds.size * PAPER_SCALE).round())
	var paper := Image.create_empty(size_px.x, size_px.y, false, Image.FORMAT_RGBA8)
	for y in size_px.y:
		for x in size_px.x:
			var pos := (Vector2(x, y) + Vector2.ONE * 0.5) / (PAPER_SCALE * STEP)
			var cell := Vector2i(pos)
			var uv := pos - Vector2(cell)
			var upper := lerpf(
				density.get_pixelv(cell).r, density.get_pixelv(cell + Vector2i.RIGHT).r, uv.x
			)
			var lower := lerpf(
				density.get_pixelv(cell + Vector2i.DOWN).r,
				density.get_pixelv(cell + Vector2i.ONE).r,
				uv.x
			)
			var value := lerpf(upper, lower, uv.y)
			var color := Color.WHITE
			if value < 0.12:
				color = Color("#ffda73")
			elif value > 4.0:
				color = Color("#84c982")
			elif value > 2.2:
				color = Color("#c1e4b7")
			paper.set_pixel(x, y, color)
	return paper
