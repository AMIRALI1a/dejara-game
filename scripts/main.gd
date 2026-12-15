extends Node3D

# DejAra stage 1: 44x44 build grid (Clash of Clans standard), a 3-cell border where
# building is not allowed, a stone path, and scenery around so the world is never empty.
const BOARD_SIZE: int = 44
const BORDER_CELLS: int = 3
const SCENERY_MARGIN: float = 14.0
const FIELD_CENTER := Vector3(22.0, 0.0, 22.0)
const CameraRig = preload("res://scripts/world_camera.gd")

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

# Persian display names (proposed; can be renamed later).
const BUILDING_NAMES = {
	"Citadel": "ارگ مرکزی",
	"GoldMine": "معدن زر",
	"ElixirCollector": "چشمه اکسیر",
	"GoldStorage": "گنجینه زر",
	"ElixirStorage": "خمره اکسیر",
	"Barracks": "پادگان",
	"ArmyCamp": "اردوگاه",
	"Cannon": "برج توپ",
	"BuilderHut": "کارگاه استادکار"
}

# How many of each building the player may have at each Citadel level.
# Level 1 follows Clash of Clans Town Hall 1 (2 Builder huts follow the design doc).
const TOWN_HALL_LIMITS = {
	1: {
		"GoldMine": 1,
		"ElixirCollector": 1,
		"GoldStorage": 1,
		"ElixirStorage": 1,
		"Barracks": 1,
		"ArmyCamp": 1,
		"Cannon": 2,
		"BuilderHut": 2
	}
}

# The village a new player starts with (Citadel level 1). Cannons are built by the player.
const START_VILLAGE = [
	["Citadel", Vector2i(20, 20)],
	["GoldMine", Vector2i(13, 18)],
	["ElixirCollector", Vector2i(28, 18)],
	["GoldStorage", Vector2i(14, 25)],
	["ElixirStorage", Vector2i(27, 25)],
	["Barracks", Vector2i(20, 28)],
	["ArmyCamp", Vector2i(20, 13)],
	["BuilderHut", Vector2i(10, 22)],
	["BuilderHut", Vector2i(32, 22)]
]

# Approximate model heights, used so a tap on the roof of a tall building still picks it.
const BUILDING_HEIGHTS = {
	"Citadel": 5.6,
	"GoldMine": 2.2,
	"ElixirCollector": 2.5,
	"GoldStorage": 2.8,
	"ElixirStorage": 2.2,
	"Barracks": 2.8,
	"ArmyCamp": 1.4,
	"BuilderHut": 1.3
}

var citadel_level: int = 1
var camera_rig: Object = null
var selected_id: String = ""
var drag_id: String = ""
var drag_moving: bool = false
var drag_start_screen := Vector2.ZERO
var drag_grab_offset := Vector3.ZERO
var drag_origin := Vector2i.ZERO
var drag_original_origin := Vector2i.ZERO
var drag_valid: bool = true
var marker: MeshInstance3D
var marker_material: StandardMaterial3D
var hud_selected: Label

var occupied_cells: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var building_serial: int = 0
var grid_tiles_multimesh: MultiMesh

func _ready() -> void:
	_build_environment()
	_build_landscape()
	_build_grid()
	_build_scenery()
	_build_marker()
	_place_starting_village()
	_build_camera()
	_build_hud()

# Public placement API. A build menu can call can_place_building()
# before showing a green/red placement ghost, then try_place_building().
# Only cells 0..43 are buildable; the 3-cell border around them is not.
func can_place_building(building_type: String, origin: Vector2i) -> bool:
	return _can_place_ignoring(building_type, origin, "")

func _can_place_ignoring(building_type: String, origin: Vector2i, ignore_id: String) -> bool:
	if not BUILDING_FOOTPRINTS.has(building_type):
		return false
	var footprint: Vector2i = BUILDING_FOOTPRINTS[building_type]
	for z in range(origin.y, origin.y + footprint.y):
		for x in range(origin.x, origin.x + footprint.x):
			var cell := Vector2i(x, z)
			if x < 0 or z < 0 or x >= BOARD_SIZE or z >= BOARD_SIZE:
				return false
			if occupied_cells.has(cell):
				if String(occupied_cells[cell]) != ignore_id:
					return false
	return true

func try_place_building(building_type: String, origin: Vector2i) -> bool:
	return _reserve_building(building_type, origin)

func get_building_at_cell(cell: Vector2i) -> String:
	return String(occupied_cells.get(cell, ""))

func get_building_footprint(building_type: String) -> Vector2i:
	return BUILDING_FOOTPRINTS.get(building_type, Vector2i.ZERO)

func get_building_limit(building_type: String) -> int:
	var limits: Dictionary = TOWN_HALL_LIMITS.get(citadel_level, {})
	return int(limits.get(building_type, 0))

func count_buildings(building_type: String) -> int:
	var total: int = 0
	for data in placed_buildings:
		if String(data["type"]) == building_type:
			total += 1
	return total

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
		var node: Node3D = data["node"]
		node.queue_free()
		placed_buildings.remove_at(i)
		_refresh_grid_cell_colors()
		return true
	return false

func _find_building(building_id: String) -> Dictionary:
	for data in placed_buildings:
		if String(data["id"]) == building_id:
			return data
	return {}

func _cell_center(origin: Vector2i, footprint: Vector2i, height: float) -> Vector3:
	return Vector3(float(origin.x) + float(footprint.x) * 0.5, height, float(origin.y) + float(footprint.y) * 0.5)

func _reserve_building(building_type: String, origin: Vector2i) -> bool:
	if not can_place_building(building_type, origin):
		return false
	building_serial += 1
	var building_id := "%s_%03d" % [building_type, building_serial]
	var footprint: Vector2i = BUILDING_FOOTPRINTS[building_type]
	for z in range(origin.y, origin.y + footprint.y):
		for x in range(origin.x, origin.x + footprint.x):
			occupied_cells[Vector2i(x, z)] = building_id
	var visual: Node3D = _create_building_visual(building_type)
	visual.name = building_id
	visual.position = _cell_center(origin, footprint, 0.1)
	add_child(visual)
	placed_buildings.append({
		"id": building_id,
		"type": building_type,
		"origin": origin,
		"footprint": footprint,
		"node": visual
	})
	_refresh_grid_cell_colors()
	return true

func _place_starting_village() -> void:
	for entry in START_VILLAGE:
		var type_name: String = entry[0]
		var origin: Vector2i = entry[1]
		_reserve_building(type_name, origin)

# ---------- Moving buildings (finger pressed on a building) ----------

func _build_marker() -> void:
	marker = MeshInstance3D.new()
	marker.name = "SelectionMarker"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.0, 1.0)
	marker.mesh = mesh
	marker_material = StandardMaterial3D.new()
	marker_material.albedo_color = Color(1.0, 0.9, 0.3, 0.45)
	marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	marker_material.no_depth_test = true
	marker_material.render_priority = 10
	marker.material_override = marker_material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)

func _set_marker(origin: Vector2i, footprint: Vector2i, color: Color) -> void:
	marker.position = _cell_center(origin, footprint, 0.2)
	marker.scale = Vector3(float(footprint.x), 1.0, float(footprint.y))
	marker_material.albedo_color = color
	marker.visible = true

func _select(building_id: String) -> void:
	selected_id = building_id
	var data: Dictionary = _find_building(building_id)
	if data.is_empty():
		return
	var origin: Vector2i = data["origin"]
	var footprint: Vector2i = data["footprint"]
	_set_marker(origin, footprint, Color(1.0, 0.9, 0.3, 0.45))
	if hud_selected != null:
		var name_text: String = String(BUILDING_NAMES.get(String(data["type"]), String(data["type"])))
		hud_selected.text = "%s  •  %d × %d" % [name_text, footprint.x, footprint.y]

func _clear_selection() -> void:
	selected_id = ""
	if marker != null:
		marker.visible = false
	if hud_selected != null:
		hud_selected.text = ""

# Called by the camera when a finger lands. Returns true if it landed on a building.
func building_press(screen_pos: Vector2) -> bool:
	if camera_rig == null:
		return false
	var ground: Variant = camera_rig.call("screen_to_ground", screen_pos)
	if ground == null:
		return false
	var point: Vector3 = ground
	var building_id: String = _building_under_screen_point(screen_pos)
	if building_id == "":
		_clear_selection()
		return false
	var data: Dictionary = _find_building(building_id)
	if data.is_empty():
		return false
	var footprint: Vector2i = data["footprint"]
	var origin: Vector2i = data["origin"]
	var center: Vector3 = _cell_center(origin, footprint, 0.0)
	drag_id = building_id
	drag_moving = false
	drag_start_screen = screen_pos
	drag_grab_offset = center - point
	drag_grab_offset.y = 0.0
	drag_original_origin = origin
	drag_origin = origin
	drag_valid = true
	_select(building_id)
	return true

# Looks along the view ray from high to low, so the roof of a tall building is hit
# before the ground behind it.
func _building_under_screen_point(screen_pos: Vector2) -> String:
	var ray_origin: Vector3 = camera_rig.call("ray_origin", screen_pos)
	var ray_direction: Vector3 = camera_rig.call("ray_direction", screen_pos)
	if absf(ray_direction.y) < 0.0001:
		return ""
	var height: float = 6.0
	while height >= 0.0:
		var plane := Plane(Vector3.UP, height + 0.1)
		var hit: Variant = plane.intersects_ray(ray_origin, ray_direction)
		if hit != null:
			var hit_point: Vector3 = hit
			var cell := Vector2i(int(floor(hit_point.x)), int(floor(hit_point.z)))
			var found_id: String = String(occupied_cells.get(cell, ""))
			if found_id != "":
				var data: Dictionary = _find_building(found_id)
				if not data.is_empty():
					var type_name: String = String(data["type"])
					var building_height: float = float(BUILDING_HEIGHTS.get(type_name, 1.2))
					if height <= building_height:
						return found_id
		height -= 0.5
	return ""

func building_drag(screen_pos: Vector2) -> void:
	if drag_id == "" or camera_rig == null:
		return
	if not drag_moving:
		if screen_pos.distance_to(drag_start_screen) < 14.0:
			return
		drag_moving = true
	var ground: Variant = camera_rig.call("screen_to_ground", screen_pos)
	if ground == null:
		return
	var point: Vector3 = ground
	var data: Dictionary = _find_building(drag_id)
	if data.is_empty():
		return
	var footprint: Vector2i = data["footprint"]
	var center: Vector3 = point + drag_grab_offset
	var origin := Vector2i(roundi(center.x - float(footprint.x) * 0.5), roundi(center.z - float(footprint.y) * 0.5))
	drag_origin = origin
	drag_valid = _can_place_ignoring(String(data["type"]), origin, drag_id)
	var node: Node3D = data["node"]
	node.position = _cell_center(origin, footprint, 0.45)
	if drag_valid:
		_set_marker(origin, footprint, Color(0.2, 0.9, 0.3, 0.5))
	else:
		_set_marker(origin, footprint, Color(0.95, 0.2, 0.2, 0.5))

func building_release(_screen_pos: Vector2) -> void:
	if drag_id == "":
		return
	var data: Dictionary = _find_building(drag_id)
	if not data.is_empty():
		var footprint: Vector2i = data["footprint"]
		var node: Node3D = data["node"]
		var final_origin: Vector2i = data["origin"]
		if drag_moving and drag_valid:
			# Free the old cells, take the new ones.
			var old_origin: Vector2i = data["origin"]
			for z in range(old_origin.y, old_origin.y + footprint.y):
				for x in range(old_origin.x, old_origin.x + footprint.x):
					occupied_cells.erase(Vector2i(x, z))
			for z in range(drag_origin.y, drag_origin.y + footprint.y):
				for x in range(drag_origin.x, drag_origin.x + footprint.x):
					occupied_cells[Vector2i(x, z)] = drag_id
			data["origin"] = drag_origin
			final_origin = drag_origin
			_refresh_grid_cell_colors()
		node.position = _cell_center(final_origin, footprint, 0.1)
		_set_marker(final_origin, footprint, Color(1.0, 0.9, 0.3, 0.45))
	drag_id = ""
	drag_moving = false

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

# ---------- Building visuals (simple procedural models, replaced by final art later) ----------

func _create_building_visual(building_type: String) -> Node3D:
	match building_type:
		"Citadel":
			return _make_citadel()
		"GoldMine":
			return _make_gold_mine()
		"ElixirCollector":
			return _make_elixir_spring()
		"GoldStorage":
			return _make_gold_storage()
		"ElixirStorage":
			return _make_elixir_storage()
		"Barracks":
			return _make_barracks()
		"ArmyCamp":
			return _make_army_camp()
		"BuilderHut":
			return _make_builder_workshop()
	return _make_generic_block(building_type)

func _make_generic_block(building_type: String) -> Node3D:
	var root := Node3D.new()
	var footprint: Vector2i = BUILDING_FOOTPRINTS.get(building_type, Vector2i(2, 2))
	_add_box(root, Vector3(float(footprint.x) - 0.4, 1.2, float(footprint.y) - 0.4), Vector3(0.0, 0.6, 0.0), _mat(Color(0.70, 0.62, 0.50)))
	return root

func _make_citadel() -> Node3D:
	var citadel := Node3D.new()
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
	_add_sphere(citadel, 0.96, 1.28, Vector3(0.0, 4.47, 0.0), turquoise)
	_add_box(citadel, Vector3(0.12, 0.52, 0.12), Vector3(0.0, 5.34, 0.0), gold)

	# Four compact corner towers stay within the 4x4 grid footprint.
	for x in [-1.34, 1.34]:
		for z in [-1.34, 1.34]:
			_add_box(citadel, Vector3(0.72, 2.25, 0.72), Vector3(x, 1.62, z), pale_stone)
			_add_box(citadel, Vector3(0.84, 0.14, 0.84), Vector3(x, 2.82, z), gold)
			_add_cylinder(citadel, 0.04, 0.48, 0.70, Vector3(x, 3.24, z), light_turquoise, 12)

	# Front doorway and pilasters. In the prototype, front faces toward +Z.
	_add_box(citadel, Vector3(0.78, 1.28, 0.10), Vector3(0.0, 0.96, 1.68), shadow)
	_add_box(citadel, Vector3(1.08, 0.14, 0.18), Vector3(0.0, 1.67, 1.70), gold)
	_add_box(citadel, Vector3(0.12, 1.40, 0.18), Vector3(-0.55, 0.92, 1.70), gold)
	_add_box(citadel, Vector3(0.12, 1.40, 0.18), Vector3(0.55, 0.92, 1.70), gold)

	# Window details.
	for x in [-1.05, 1.05]:
		_add_box(citadel, Vector3(0.22, 0.46, 0.07), Vector3(x, 1.35, 1.68), turquoise)
		_add_box(citadel, Vector3(0.06, 0.52, 0.09), Vector3(x, 1.35, 1.72), gold)
	return citadel

func _make_gold_mine() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var rock := _mat(Color(0.38, 0.33, 0.29))
	var wood := _mat(Color(0.42, 0.28, 0.17))
	var gold := _mat(Color(0.95, 0.74, 0.22), 0.35)
	_add_box(root, Vector3(2.7, 0.2, 2.7), Vector3(0.0, 0.1, 0.0), plate)
	_add_box(root, Vector3(1.9, 0.9, 1.6), Vector3(-0.15, 0.65, 0.1), rock)
	_add_box(root, Vector3(1.1, 0.6, 1.0), Vector3(0.1, 1.3, 0.0), rock)
	for nugget in [Vector3(0.7, 0.45, 0.95), Vector3(-0.8, 0.4, 0.95), Vector3(0.95, 0.35, -0.5), Vector3(0.2, 1.65, 0.1)]:
		_add_box(root, Vector3(0.38, 0.32, 0.34), nugget, gold)
	for post_x in [-1.0, 1.0]:
		_add_box(root, Vector3(0.14, 1.4, 0.14), Vector3(post_x, 0.9, 1.05), wood)
	_add_box(root, Vector3(2.2, 0.14, 0.14), Vector3(0.0, 1.62, 1.05), wood)
	return root

func _make_elixir_spring() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var stone := _mat(Color(0.80, 0.74, 0.60))
	var liquid := _mat(Color(0.62, 0.22, 0.78), 0.2)
	_add_box(root, Vector3(2.7, 0.2, 2.7), Vector3(0.0, 0.1, 0.0), plate)
	_add_cylinder(root, 1.15, 1.2, 0.5, Vector3(0.0, 0.45, 0.0), stone, 20)
	_add_cylinder(root, 0.98, 0.98, 0.06, Vector3(0.0, 0.72, 0.0), liquid, 20)
	_add_cylinder(root, 0.14, 0.26, 1.1, Vector3(0.0, 1.25, 0.0), stone, 12)
	_add_sphere(root, 0.36, 0.72, Vector3(0.0, 2.0, 0.0), liquid)
	return root

func _make_gold_storage() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var sand := _mat(Color(0.78, 0.71, 0.56))
	var gold := _mat(Color(0.92, 0.70, 0.25), 0.35)
	var door := _mat(Color(0.19, 0.20, 0.19))
	_add_box(root, Vector3(2.7, 0.2, 2.7), Vector3(0.0, 0.1, 0.0), plate)
	_add_box(root, Vector3(2.1, 1.2, 2.1), Vector3(0.0, 0.8, 0.0), sand)
	_add_box(root, Vector3(2.25, 0.14, 2.25), Vector3(0.0, 1.47, 0.0), gold)
	_add_sphere(root, 0.85, 1.2, Vector3(0.0, 2.05, 0.0), gold)
	_add_box(root, Vector3(0.6, 0.8, 0.08), Vector3(0.0, 0.6, 1.06), door)
	return root

func _make_elixir_storage() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var clay := _mat(Color(0.62, 0.35, 0.22))
	var liquid := _mat(Color(0.62, 0.22, 0.78), 0.2)
	_add_box(root, Vector3(2.7, 0.2, 2.7), Vector3(0.0, 0.1, 0.0), plate)
	for jar in [Vector3(-0.62, 0.0, -0.45), Vector3(0.62, 0.0, -0.35), Vector3(0.0, 0.0, 0.62)]:
		_add_cylinder(root, 0.46, 0.6, 1.3, Vector3(jar.x, 0.85, jar.z), clay, 14)
		_add_sphere(root, 0.44, 0.5, Vector3(jar.x, 1.55, jar.z), liquid)
	return root

func _make_barracks() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var stone := _mat(Color(0.72, 0.65, 0.52))
	var roof := _mat(Color(0.55, 0.22, 0.18))
	var wood := _mat(Color(0.42, 0.28, 0.17))
	var flag := _mat(Color(0.08, 0.54, 0.59))
	var door := _mat(Color(0.19, 0.20, 0.19))
	_add_box(root, Vector3(2.7, 0.2, 2.7), Vector3(0.0, 0.1, 0.0), plate)
	_add_box(root, Vector3(2.3, 1.0, 1.9), Vector3(0.0, 0.7, 0.0), stone)
	_add_box(root, Vector3(2.6, 0.18, 2.2), Vector3(0.0, 1.28, 0.0), roof)
	_add_box(root, Vector3(1.9, 0.18, 1.6), Vector3(0.0, 1.46, 0.0), roof)
	_add_box(root, Vector3(0.08, 1.3, 0.08), Vector3(1.0, 2.0, -0.7), wood)
	_add_box(root, Vector3(0.5, 0.3, 0.04), Vector3(1.27, 2.4, -0.7), flag)
	_add_box(root, Vector3(0.6, 0.7, 0.08), Vector3(0.0, 0.55, 0.96), door)
	return root

func _make_army_camp() -> Node3D:
	var root := Node3D.new()
	var sand := _mat(Color(0.72, 0.64, 0.46))
	var dark := _mat(Color(0.20, 0.18, 0.16))
	var fire := _mat(Color(0.98, 0.55, 0.12), 0.4)
	_add_cylinder(root, 1.85, 1.85, 0.12, Vector3(0.0, 0.06, 0.0), sand, 24)
	var tents: Array = [
		[Vector3(-0.95, 0.0, -0.75), Color(0.18, 0.28, 0.55)],
		[Vector3(0.95, 0.0, -0.5), Color(0.10, 0.55, 0.58)],
		[Vector3(0.0, 0.0, 1.0), Color(0.80, 0.55, 0.25)]
	]
	for tent in tents:
		var tent_position: Vector3 = tent[0]
		var tent_color: Color = tent[1]
		_add_cylinder(root, 0.04, 0.85, 1.2, Vector3(tent_position.x, 0.72, tent_position.z), _mat(tent_color), 8)
	_add_cylinder(root, 0.26, 0.3, 0.12, Vector3(0.0, 0.18, 0.0), dark, 10)
	_add_sphere(root, 0.2, 0.4, Vector3(0.0, 0.38, 0.0), fire)
	return root

func _make_builder_workshop() -> Node3D:
	var root := Node3D.new()
	var plate := _mat(Color(0.52, 0.46, 0.36))
	var brick := _mat(Color(0.72, 0.44, 0.32))
	var wood := _mat(Color(0.42, 0.28, 0.17))
	var iron := _mat(Color(0.25, 0.26, 0.28))
	_add_box(root, Vector3(1.8, 0.15, 1.8), Vector3(0.0, 0.08, 0.0), plate)
	_add_box(root, Vector3(1.2, 0.8, 1.1), Vector3(-0.1, 0.55, -0.1), brick)
	_add_box(root, Vector3(1.5, 0.14, 1.3), Vector3(-0.1, 1.02, -0.1), wood)
	_add_box(root, Vector3(0.3, 0.26, 0.42), Vector3(0.62, 0.3, 0.55), iron)
	return root

func _add_cylinder(parent: Node3D, top_radius: float, bottom_radius: float, height: float, position_3d: Vector3, material: Material, segments: int = 12) -> void:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	instance.mesh = mesh
	instance.position = position_3d
	instance.material_override = material
	parent.add_child(instance)

func _add_sphere(parent: Node3D, radius: float, height: float, position_3d: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 7
	instance.mesh = mesh
	instance.position = position_3d
	instance.material_override = material
	parent.add_child(instance)

func _build_camera() -> void:
	var rig := CameraRig.new()
	rig.name = "StrategyCamera"
	rig.board_size = BOARD_SIZE
	rig.border_cells = float(BORDER_CELLS)
	rig.scenery_margin = SCENERY_MARGIN
	rig.claim_handler = self
	camera_rig = rig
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
	info.text = "ارگ مرکزی سطح ۱  •  زمین ۴۴ × ۴۴"
	info.position = Vector2(20.0, 47.0)
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.94, 0.97, 0.88))
	layer.add_child(info)

	hud_selected = Label.new()
	hud_selected.position = Vector2(20.0, 72.0)
	hud_selected.add_theme_font_size_override("font_size", 15)
	hud_selected.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	layer.add_child(hud_selected)

	var controls := Label.new()
	controls.text = "کشیدن روی ساختمان: جابه‌جایی  •  کشیدن روی زمین: دوربین  •  دو انگشت: زوم"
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
