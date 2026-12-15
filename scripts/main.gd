extends Node3D

# DejAra stage 1: 44x44 build grid (Clash of Clans standard), a 3-cell border where
# building is not allowed, a stone path, and scenery around so the world is never empty.
const BOARD_SIZE: int = 44
const BORDER_CELLS: int = 3
const SCENERY_MARGIN: float = 14.0
const FIELD_CENTER := Vector3(22.0, 0.0, 22.0)
const CameraRig = preload("res://scripts/world_camera.gd")
const CITADEL_ORIGIN := Vector2i(20, 20)

# Footprints are measured in buildable cells, not visual mesh dimensions.
# Values verified against public Clash references are cited in README.
# Unlisted Clash sizes are DejAra design choices, not claims about Supercell internals.
const BUILDING_FOOTPRINTS = {
	"Citadel": Vector2i(4, 4),
	"ArmyCamp": Vector2i(4, 4),
	"Cannon": Vector2i(3, 3),
	"ArcherTower": Vector2i(3, 3),
	"GoldMine": Vector2i(3, 3),
	"ElixirCollector": Vector2i(3, 3),
	"GoldStorage": Vector2i(3, 3),
	"ElixirStorage": Vector2i(3, 3),
	"Barracks": Vector2i(3, 3),
	"Laboratory": Vector2i(3, 3),
	"BuilderHut": Vector2i(2, 2),
	"Wall": Vector2i(1, 1),
	"Trap": Vector2i(1, 1),
	"Decoration": Vector2i(1, 1)
}

var occupied_cells: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var building_serial: int = 0
var grid_tiles_multimesh: MultiMesh

func _ready() -> void:
	_reserve_building("Citadel", CITADEL_ORIGIN)
	_build_environment()
	_build_landscape()
	_build_grid()
	_build_scenery()
	_build_citadel()
	_build_camera()
	_build_hud()

# Public placement API. A future build menu can call can_place_building()
# before showing a green/red placement ghost, then try_place_building().
# Only cells 0..43 are buildable; the 3-cell border around them is not.
func can_place_building(building_type: String, origin: Vector2i) -> bool:
	if not BUILDING_FOOTPRINTS.has(building_type):
		return false
	var footprint: Vector2i = BUILDING_FOOTPRINTS[building_type]
	for z in range(origin.y, origin.y + footprint.y):
		for x in range(origin.x, origin.x + footprint.x):
			var cell := Vector2i(x, z)
			if x < 0 or z < 0 or x >= BOARD_SIZE or z >= BOARD_SIZE:
				return false
			if occupied_cells.has(cell):
				return false
	return true

func try_place_building(building_type: String, origin: Vector2i) -> bool:
	return _reserve_building(building_type, origin)

func get_building_at_cell(cell: Vector2i) -> String:
	return String(occupied_cells.get(cell, ""))

func get_building_footprint(building_type: String) -> Vector2i:
	return BUILDING_FOOTPRINTS.get(building_type, Vector2i.ZERO)

func remove_building(building_id: String) -> bool:
	for i in range(placed_buildings.size() - 1, -1, -1):
		var data: Dictionary = placed_buildings[i]
		if String(data["id"]) != building_id:
			continue
		var origin: Vector2i = data["origin"]
		var footprint: Vector2i = data["footprint"]
		for z in range(origin.y, origin.y + footprint.y):
			for x in range(origin.x, origin.x + footprint.x):
				occupied_cells.erase(Vector2i(x, z))
		placed_buildings.remove_at(i)
		_refresh_grid_cell_colors()
		return true
	return false

func _reserve_building(building_type: String, origin: Vector2i) -> bool:
	if not can_place_building(building_type, origin):
		return false
	building_serial += 1
	var building_id := "%s_%03d" % [building_type, building_serial]
	var footprint: Vector2i = BUILDING_FOOTPRINTS[building_type]
	for z in range(origin.y, origin.y + footprint.y):
		for x in range(origin.x, origin.x + footprint.x):
			occupied_cells[Vector2i(x, z)] = building_id
	placed_buildings.append({
		"id": building_id,
		"type": building_type,
		"origin": origin,
		"footprint": footprint
	})
	_refresh_grid_cell_colors()
	return true

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.46, 0.27)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.88, 0.82)
	env.ambient_light_energy = 0.80
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)

# Flat colored rectangle on the ground (used for ground, border and path).
func _add_flat(center: Vector3, size: Vector2, color: Color, height: float, node_name: String) -> void:
	var plane := MeshInstance3D.new()
	plane.name = node_name
	var mesh := PlaneMesh.new()
	mesh.size = size
	plane.mesh = mesh
	plane.position = Vector3(center.x, height, center.z)
	plane.material_override = _mat(color, 1.0)
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)

func _build_landscape() -> void:
	# Large scenic ground that fills everything the camera can ever see.
	_add_flat(FIELD_CENTER, Vector2(170.0, 170.0), Color(0.31, 0.47, 0.28), 0.0, "ScenicGround")

	# Stone path around the border (4 cells wide), like the road around a Clash village.
	var path_color := Color(0.62, 0.57, 0.46)
	var half_border: float = float(BOARD_SIZE) * 0.5 + float(BORDER_CELLS)
	var path_width: float = 4.0
	var outer: float = half_border + path_width
	_add_flat(Vector3(22.0, 0.0, 22.0 - half_border - path_width * 0.5), Vector2(outer * 2.0, path_width), path_color, 0.03, "PathNorth")
	_add_flat(Vector3(22.0, 0.0, 22.0 + half_border + path_width * 0.5), Vector2(outer * 2.0, path_width), path_color, 0.03, "PathSouth")
	_add_flat(Vector3(22.0 - half_border - path_width * 0.5, 0.0, 22.0), Vector2(path_width, half_border * 2.0), path_color, 0.03, "PathWest")
	_add_flat(Vector3(22.0 + half_border + path_width * 0.5, 0.0, 22.0), Vector2(path_width, half_border * 2.0), path_color, 0.03, "PathEast")

	# Darker grass border (3 cells): not buildable, obstacles will live here later.
	_add_flat(FIELD_CENTER, Vector2(half_border * 2.0, half_border * 2.0), Color(0.24, 0.40, 0.24), 0.06, "BorderGrass")

func _build_grid() -> void:
	var grid_root := Node3D.new()
	grid_root.name = "BuildGrid_44x44"
	add_child(grid_root)

	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(0.985, 0.985)
	var tile_material := StandardMaterial3D.new()
	tile_material.vertex_color_use_as_albedo = true
	tile_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tile_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tile_material.roughness = 1.0

	var tiles := MultiMesh.new()
	grid_tiles_multimesh = tiles
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_colors = true
	tiles.mesh = tile_mesh
	tiles.instance_count = BOARD_SIZE * BOARD_SIZE

	var index := 0
	for z in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			tiles.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x + 0.5, 0.10, z + 0.5)))
			tiles.set_instance_color(index, _cell_color(x, z))
			index += 1

	var tile_instance := MultiMeshInstance3D.new()
	tile_instance.name = "GridCells"
	tile_instance.multimesh = tiles
	tile_instance.material_override = tile_material
	grid_root.add_child(tile_instance)

	# One MultiMesh holds all grid lines.
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3.ONE
	var line_material := _mat(Color(0.28, 0.43, 0.29, 0.82), 1.0, true)
	var lines := MultiMesh.new()
	lines.transform_format = MultiMesh.TRANSFORM_3D
	lines.mesh = line_mesh
	lines.instance_count = (BOARD_SIZE + 1) * 2
	var line_index := 0
	for i in range(BOARD_SIZE + 1):
		var vertical_basis := Basis.from_scale(Vector3(0.018, 0.008, float(BOARD_SIZE)))
		lines.set_instance_transform(line_index, Transform3D(vertical_basis, Vector3(float(i), 0.12, BOARD_SIZE * 0.5)))
		line_index += 1
	for i in range(BOARD_SIZE + 1):
		var horizontal_basis := Basis.from_scale(Vector3(float(BOARD_SIZE), 0.008, 0.018))
		lines.set_instance_transform(line_index, Transform3D(horizontal_basis, Vector3(BOARD_SIZE * 0.5, 0.12, float(i))))
		line_index += 1
	var line_instance := MultiMeshInstance3D.new()
	line_instance.name = "GridLines"
	line_instance.multimesh = lines
	line_instance.material_override = line_material
	grid_root.add_child(line_instance)

func _cell_color(x: int, z: int) -> Color:
	var cell := Vector2i(x, z)
	if occupied_cells.has(cell):
		return Color(0.76, 0.61, 0.30)
	if (x + z) % 2 == 0:
		return Color(0.50, 0.68, 0.42)
	return Color(0.44, 0.61, 0.37)

func _refresh_grid_cell_colors() -> void:
	if grid_tiles_multimesh == null:
		return
	var index := 0
	for z in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			grid_tiles_multimesh.set_instance_color(index, _cell_color(x, z))
			index += 1

func _new_multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm

func _add_multimesh(mm: MultiMesh, node_name: String, material: Material) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

func _inside_lake(x: float, z: float, lakes: Array[Vector3]) -> bool:
	for lake in lakes:
		var lake_data: Vector3 = lake
		var dx: float = x - lake_data.x
		var dz: float = z - lake_data.z
		var reach: float = lake_data.y + 1.5
		if dx * dx + dz * dz < reach * reach:
			return true
	return false

func _build_scenery() -> void:
	# Everything here sits outside the field, border and path, so the world
	# never looks empty. Lakes: x, radius (stored in y), z.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	var lakes: Array[Vector3] = [
		Vector3(-30.0, 7.0, 8.0),
		Vector3(72.0, 8.0, 40.0),
		Vector3(32.0, 6.0, -36.0),
		Vector3(8.0, 5.5, 78.0)
	]
	var water_material := _mat(Color(0.20, 0.52, 0.66), 0.25)
	for lake in lakes:
		var lake_data: Vector3 = lake
		var pond := MeshInstance3D.new()
		var pond_mesh := CylinderMesh.new()
		pond_mesh.top_radius = lake_data.y
		pond_mesh.bottom_radius = lake_data.y
		pond_mesh.height = 0.08
		pond_mesh.radial_segments = 24
		pond.mesh = pond_mesh
		pond.position = Vector3(lake_data.x, 0.05, lake_data.z)
		pond.material_override = water_material
		pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pond)

	# Trees: pine-like cones on small trunks, drawn in two MultiMeshes (fast on phones).
	var tree_data: Array[Vector4] = []
	for i in range(2800):
		var x: float = rng.randf_range(-52.0, 96.0)
		var z: float = rng.randf_range(-52.0, 96.0)
		var dx: float = absf(x - FIELD_CENTER.x)
		var dz: float = absf(z - FIELD_CENTER.z)
		if dx + dz > 72.0:
			continue
		if dx < 31.0 and dz < 31.0:
			continue
		if _inside_lake(x, z, lakes):
			continue
		tree_data.append(Vector4(x, z, rng.randf_range(0.8, 1.7), rng.randf()))

	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.0
	crown_mesh.bottom_radius = 0.95
	crown_mesh.height = 2.4
	crown_mesh.radial_segments = 7
	crown_mesh.rings = 1
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.16
	trunk_mesh.height = 0.8
	trunk_mesh.radial_segments = 5
	trunk_mesh.rings = 1

	var crowns := _new_multimesh(crown_mesh, tree_data.size())
	var trunks := _new_multimesh(trunk_mesh, tree_data.size())
	for i in range(tree_data.size()):
		var d: Vector4 = tree_data[i]
		var s: float = d.z
		var scale_basis := Basis.from_scale(Vector3(s, s, s))
		crowns.set_instance_transform(i, Transform3D(scale_basis, Vector3(d.x, 1.8 * s, d.y)))
		crowns.set_instance_color(i, Color(0.14 + 0.10 * d.w, 0.33 + 0.15 * d.w, 0.18 + 0.08 * d.w))
		trunks.set_instance_transform(i, Transform3D(scale_basis, Vector3(d.x, 0.4 * s, d.y)))
		trunks.set_instance_color(i, Color(0.36, 0.25, 0.16))
	var vertex_color_material := StandardMaterial3D.new()
	vertex_color_material.vertex_color_use_as_albedo = true
	vertex_color_material.roughness = 1.0
	_add_multimesh(crowns, "ForestCrowns", vertex_color_material)
	_add_multimesh(trunks, "ForestTrunks", vertex_color_material)

	# Hills in the distance: flattened spheres, half buried in the ground.
	var hill_data: Array[Vector4] = []
	var attempts: int = 0
	while hill_data.size() < 26 and attempts < 600:
		attempts += 1
		var hx: float = rng.randf_range(-48.0, 92.0)
		var hz: float = rng.randf_range(-48.0, 92.0)
		var hdx: float = absf(hx - FIELD_CENTER.x)
		var hdz: float = absf(hz - FIELD_CENTER.z)
		if hdx + hdz > 74.0:
			continue
		if hdx < 40.0 and hdz < 40.0:
			continue
		if _inside_lake(hx, hz, lakes):
			continue
		hill_data.append(Vector4(hx, hz, rng.randf_range(5.0, 11.0), rng.randf()))

	var hill_mesh := SphereMesh.new()
	hill_mesh.radius = 1.0
	hill_mesh.height = 2.0
	hill_mesh.radial_segments = 14
	hill_mesh.rings = 7
	var hills := _new_multimesh(hill_mesh, hill_data.size())
	for i in range(hill_data.size()):
		var h: Vector4 = hill_data[i]
		var r: float = h.z
		var hill_basis := Basis.from_scale(Vector3(r, r * 0.42, r))
		hills.set_instance_transform(i, Transform3D(hill_basis, Vector3(h.x, 0.0, h.y)))
		if h.w > 0.78:
			hills.set_instance_color(i, Color(0.50, 0.50, 0.46))
		else:
			hills.set_instance_color(i, Color(0.26 + 0.10 * h.w, 0.42 + 0.12 * h.w, 0.24 + 0.06 * h.w))
	_add_multimesh(hills, "Hills", vertex_color_material)

func _build_citadel() -> void:
	var footprint: Vector2i = BUILDING_FOOTPRINTS["Citadel"]
	var center_x := float(CITADEL_ORIGIN.x) + float(footprint.x) * 0.5
	var center_z := float(CITADEL_ORIGIN.y) + float(footprint.y) * 0.5
	var citadel := Node3D.new()
	citadel.name = "Citadel_4x4"
	citadel.position = Vector3(center_x, 0.1, center_z)
	add_child(citadel)

	var stone := _mat(Color(0.78, 0.71, 0.56))
	var pale_stone := _mat(Color(0.91, 0.84, 0.68))
	var deep_stone := _mat(Color(0.44, 0.39, 0.31))
	var turquoise := _mat(Color(0.08, 0.54, 0.59))
	var light_turquoise := _mat(Color(0.17, 0.70, 0.70))
	var gold := _mat(Color(0.91, 0.67, 0.27))
	var shadow := _mat(Color(0.19, 0.20, 0.19))

	# The base plate is deliberately smaller than the 4x4 footprint,
	# leaving a visible margin of occupied cells around the building.
	_add_box(citadel, Vector3(3.82, 0.28, 3.82), Vector3(0.0, 0.14, 0.0), deep_stone)
	_add_box(citadel, Vector3(3.56, 0.12, 3.56), Vector3(0.0, 0.34, 0.0), gold)
	_add_box(citadel, Vector3(3.34, 1.58, 3.34), Vector3(0.0, 1.16, 0.0), stone)
	_add_box(citadel, Vector3(3.48, 0.18, 3.48), Vector3(0.0, 2.02, 0.0), pale_stone)

	# Central pavilion and turquoise dome.
	_add_box(citadel, Vector3(1.90, 1.72, 1.90), Vector3(0.0, 2.90, 0.0), pale_stone)
	_add_box(citadel, Vector3(2.12, 0.16, 2.12), Vector3(0.0, 3.84, 0.0), gold)
	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.96
	dome_mesh.height = 1.28
	dome.mesh = dome_mesh
	dome.position = Vector3(0.0, 4.47, 0.0)
	dome.material_override = turquoise
	citadel.add_child(dome)
	_add_box(citadel, Vector3(0.12, 0.52, 0.12), Vector3(0.0, 5.34, 0.0), gold)

	# Four compact corner towers stay within the 4x4 grid footprint.
	for x in [-1.34, 1.34]:
		for z in [-1.34, 1.34]:
			_add_box(citadel, Vector3(0.72, 2.25, 0.72), Vector3(x, 1.62, z), pale_stone)
			_add_box(citadel, Vector3(0.84, 0.14, 0.84), Vector3(x, 2.82, z), gold)
			var roof := MeshInstance3D.new()
			var roof_mesh := CylinderMesh.new()
			roof_mesh.top_radius = 0.04
			roof_mesh.bottom_radius = 0.48
			roof_mesh.height = 0.70
			roof.mesh = roof_mesh
			roof.position = Vector3(x, 3.24, z)
			roof.material_override = light_turquoise
			citadel.add_child(roof)

	# Front doorway and pilasters. In the prototype, front faces toward +Z.
	_add_box(citadel, Vector3(0.78, 1.28, 0.10), Vector3(0.0, 0.96, 1.68), shadow)
	_add_box(citadel, Vector3(1.08, 0.14, 0.18), Vector3(0.0, 1.67, 1.70), gold)
	_add_box(citadel, Vector3(0.12, 1.40, 0.18), Vector3(-0.55, 0.92, 1.70), gold)
	_add_box(citadel, Vector3(0.12, 1.40, 0.18), Vector3(0.55, 0.92, 1.70), gold)

	# Window details.
	for x in [-1.05, 1.05]:
		_add_box(citadel, Vector3(0.22, 0.46, 0.07), Vector3(x, 1.35, 1.68), turquoise)
		_add_box(citadel, Vector3(0.06, 0.52, 0.09), Vector3(x, 1.35, 1.72), gold)

func _build_camera() -> void:
	var rig := CameraRig.new()
	rig.name = "StrategyCamera"
	rig.board_size = BOARD_SIZE
	rig.border_cells = float(BORDER_CELLS)
	rig.scenery_margin = SCENERY_MARGIN
	add_child(rig)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var title := Label.new()
	title.text = "DEJARA  /  دژآرا"
	title.position = Vector2(18.0, 16.0)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.97, 0.84))
	layer.add_child(title)

	var info := Label.new()
	info.text = "زمین ۴۴ × ۴۴  •  نوار چمن ۳ خانه‌ای  •  ارگ ۴ × ۴"
	info.position = Vector2(20.0, 47.0)
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.94, 0.97, 0.88))
	layer.add_child(info)

	var controls := Label.new()
	controls.text = "کشیدن: زمین دنبال انگشت  •  دو انگشت: زوم روی نقطه میانی"
	controls.anchor_left = 0.0
	controls.anchor_right = 1.0
	controls.anchor_top = 1.0
	controls.anchor_bottom = 1.0
	controls.offset_left = 12.0
	controls.offset_top = -36.0
	controls.offset_right = -12.0
	controls.offset_bottom = -10.0
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 12)
	controls.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90))
	layer.add_child(controls)

func _mat(color: Color, roughness: float = 0.88, unshaded: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

func _add_box(parent: Node3D, size: Vector3, position_3d: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position_3d
	instance.material_override = material
	parent.add_child(instance)
