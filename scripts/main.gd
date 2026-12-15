extends Node3D

# DejAra: 40x40 build grid, data-driven footprints, and a procedural prototype citadel.
const BOARD_SIZE: int = 40
const WORLD_MARGIN: float = 9.0
const WORLD_SIZE: float = 58.0 # 40 build cells + 9 world units of margin on each side.
const CameraRig = preload("res://scripts/world_camera.gd")
const CITADEL_ORIGIN := Vector2i(18, 18)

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
	env.background_color = Color(0.49, 0.69, 0.78)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.86, 0.80)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)

func _build_landscape() -> void:
	var base := MeshInstance3D.new()
	base.name = "LandscapeBase"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(WORLD_SIZE, 0.9, WORLD_SIZE)
	base.mesh = base_mesh
	base.position = Vector3(BOARD_SIZE * 0.5, -0.52, BOARD_SIZE * 0.5)
	base.material_override = _mat(Color(0.31, 0.42, 0.29), 1.0, true)
	add_child(base)

	var turf := MeshInstance3D.new()
	turf.name = "LandscapeSurface"
	var turf_mesh := PlaneMesh.new()
	turf_mesh.size = Vector2(WORLD_SIZE - 0.2, WORLD_SIZE - 0.2)
	turf.mesh = turf_mesh
	turf.position = Vector3(BOARD_SIZE * 0.5, -0.045, BOARD_SIZE * 0.5)
	turf.material_override = _mat(Color(0.36, 0.52, 0.32), 1.0, true)
	add_child(turf)

func _build_grid() -> void:
	var grid_root := Node3D.new()
	grid_root.name = "BuildGrid_40x40"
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
			var cell := Vector2i(x, z)
			tiles.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x + 0.5, 0.018, z + 0.5)))
			var color: Color
			if occupied_cells.has(cell):
				color = Color(0.76, 0.61, 0.30)
			elif (x + z) % 2 == 0:
				color = Color(0.50, 0.68, 0.42)
			else:
				color = Color(0.44, 0.61, 0.37)
			tiles.set_instance_color(index, color)
			index += 1

	var tile_instance := MultiMeshInstance3D.new()
	tile_instance.name = "GridCells"
	tile_instance.multimesh = tiles
	tile_instance.material_override = tile_material
	grid_root.add_child(tile_instance)

	# One MultiMesh holds all 82 grid lines: 1,600 cells remain inexpensive to render.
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
		lines.set_instance_transform(line_index, Transform3D(vertical_basis, Vector3(float(i), 0.028, BOARD_SIZE * 0.5)))
		line_index += 1
	for i in range(BOARD_SIZE + 1):
		var horizontal_basis := Basis.from_scale(Vector3(float(BOARD_SIZE), 0.008, 0.018))
		lines.set_instance_transform(line_index, Transform3D(horizontal_basis, Vector3(BOARD_SIZE * 0.5, 0.028, float(i))))
		line_index += 1
	var line_instance := MultiMeshInstance3D.new()
	line_instance.name = "GridLines"
	line_instance.multimesh = lines
	line_instance.material_override = line_material
	grid_root.add_child(line_instance)
	_refresh_grid_cell_colors()

func _refresh_grid_cell_colors() -> void:
	if grid_tiles_multimesh == null:
		return
	var index := 0
	for z in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			var cell := Vector2i(x, z)
			var color: Color
			if occupied_cells.has(cell):
				color = Color(0.76, 0.61, 0.30)
			elif (x + z) % 2 == 0:
				color = Color(0.50, 0.68, 0.42)
			else:
				color = Color(0.44, 0.61, 0.37)
			grid_tiles_multimesh.set_instance_color(index, color)
			index += 1

func _build_scenery() -> void:
	# The buildable area is clear. Scenery sits outside the 40x40 cells.
	for x in range(-7, BOARD_SIZE + 8, 4):
		_add_tree(Vector3(float(x), 0.0, -6.2), 0.88 + float(posmod(x, 3)) * 0.08)
		_add_tree(Vector3(float(x), 0.0, BOARD_SIZE + 6.2), 0.90 + float(posmod(x + 2, 3)) * 0.08)
	for z in range(-3, BOARD_SIZE + 4, 5):
		_add_tree(Vector3(-6.3, 0.0, float(z)), 0.90)
		_add_tree(Vector3(BOARD_SIZE + 6.3, 0.0, float(z)), 0.96)

	_add_pond(Vector3(-3.8, -0.005, 19.0), 2.4)
	_add_rock(Vector3(-6.0, 0.0, 13.0), 0.9)
	_add_rock(Vector3(-5.4, 0.0, 24.0), 0.75)
	_add_rock(Vector3(BOARD_SIZE + 5.2, 0.0, 9.0), 0.85)
	_add_rock(Vector3(BOARD_SIZE + 4.8, 0.0, 29.0), 0.7)

func _add_tree(position_3d: Vector3, scale_factor: float) -> void:
	var tree := Node3D.new()
	tree.position = position_3d
	tree.scale = Vector3.ONE * scale_factor
	add_child(tree)

	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 1.05
	trunk.mesh = trunk_mesh
	trunk.position.y = 0.5
	trunk.material_override = _mat(Color(0.37, 0.25, 0.16))
	tree.add_child(trunk)

	for crown_data in [
		[Vector3(0.0, 1.35, 0.0), 0.88],
		[Vector3(-0.30, 1.10, 0.16), 0.58],
		[Vector3(0.32, 1.12, -0.12), 0.61]
	]:
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = float(crown_data[1])
		crown_mesh.height = float(crown_data[1]) * 1.55
		crown.mesh = crown_mesh
		crown.position = crown_data[0]
		crown.material_override = _mat(Color(0.20, 0.43, 0.25) if int(position_3d.x + position_3d.z) % 2 == 0 else Color(0.27, 0.51, 0.29))
		tree.add_child(crown)

func _add_pond(position_3d: Vector3, radius: float) -> void:
	var pond := MeshInstance3D.new()
	var pond_mesh := CylinderMesh.new()
	pond_mesh.top_radius = radius
	pond_mesh.bottom_radius = radius * 1.04
	pond_mesh.height = 0.08
	pond.mesh = pond_mesh
	pond.position = position_3d
	pond.material_override = _mat(Color(0.20, 0.55, 0.67), 0.28)
	add_child(pond)

func _add_rock(position_3d: Vector3, scale_factor: float) -> void:
	var rock := MeshInstance3D.new()
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 0.55
	rock_mesh.height = 0.68
	rock.mesh = rock_mesh
	rock.position = position_3d + Vector3(0.0, 0.25, 0.0)
	rock.scale = Vector3(1.25, 0.75, 0.92) * scale_factor
	rock.material_override = _mat(Color(0.48, 0.52, 0.47))
	add_child(rock)

func _build_citadel() -> void:
	var footprint: Vector2i = BUILDING_FOOTPRINTS["Citadel"]
	var center_x := float(CITADEL_ORIGIN.x) + float(footprint.x) * 0.5
	var center_z := float(CITADEL_ORIGIN.y) + float(footprint.y) * 0.5
	var citadel := Node3D.new()
	citadel.name = "Citadel_4x4"
	citadel.position = Vector3(center_x, 0.0, center_z)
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
	rig.world_margin = WORLD_MARGIN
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
	info.text = "زمین ۴۰ × ۴۰  •  ارگ مرکزی: ۴ × ۴ خانه"
	info.position = Vector2(20.0, 47.0)
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.94, 0.97, 0.88))
	layer.add_child(info)

	var controls := Label.new()
	controls.text = "کشیدن: حرکت معکوس دوربین  •  دو انگشت: زوم روی نقطه میانی"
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
