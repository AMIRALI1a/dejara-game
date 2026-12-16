extends Node3D

# DejAra stage 1: 44x44 build grid (Clash of Clans standard), a 3-cell border where
# building is not allowed, a stone path, and scenery around so the world is never empty.
const BOARD_SIZE: int = 44
const BORDER_CELLS: int = 3
const SCENERY_MARGIN: float = 14.0
const FIELD_CENTER := Vector3(22.0, 0.0, 22.0)
const CameraRig = preload("res://scripts/world_camera.gd")
const Stage1Systems = preload("res://scripts/stage1_systems.gd")
const AtlasData01 = preload("res://assets/ui/atlas_data_01.gd")
const AtlasData02 = preload("res://assets/ui/atlas_data_02.gd")
const AtlasData03 = preload("res://assets/ui/atlas_data_03.gd")
const AtlasData04 = preload("res://assets/ui/atlas_data_04.gd")
const AtlasData05 = preload("res://assets/ui/atlas_data_05.gd")
const AtlasData06 = preload("res://assets/ui/atlas_data_06.gd")
const AtlasData07 = preload("res://assets/ui/atlas_data_07.gd")
const AtlasData08 = preload("res://assets/ui/atlas_data_08.gd")
const AtlasData09 = preload("res://assets/ui/atlas_data_09.gd")
const AtlasData10 = preload("res://assets/ui/atlas_data_10.gd")
const AtlasData11 = preload("res://assets/ui/atlas_data_11.gd")
const AtlasData12 = preload("res://assets/ui/atlas_data_12.gd")
var building_atlas_texture: Texture2D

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
	"Cannon": "توپ سنگ‌انداز",
	"BuilderHut": "کارگاه استادکار"
}

# How many of each building the player may have at each Citadel level.
# Level 1 follows the Town Hall 1 core roster; later unlocks remain locked.
const TOWN_HALL_LIMITS = {
	1: {
		"GoldMine": 1,
		"ElixirCollector": 1,
		"GoldStorage": 1,
		"ElixirStorage": 1,
		"Barracks": 1,
		"ArmyCamp": 1,
		"Cannon": 1,
		"BuilderHut": 1
	}
}

# The village a new player starts with (Citadel level 1), including its first defensive cannon.
const START_VILLAGE = [
	["Citadel", Vector2i(20, 20)],
	["GoldMine", Vector2i(13, 18)],
	["ElixirCollector", Vector2i(28, 18)],
	["GoldStorage", Vector2i(14, 25)],
	["ElixirStorage", Vector2i(27, 25)],
	["Barracks", Vector2i(20, 28)],
	["ArmyCamp", Vector2i(20, 13)],
	["BuilderHut", Vector2i(10, 22)],
	["Cannon", Vector2i(16, 32)]
]

# Approximate model heights, used so a tap on the roof of a tall building still picks it.
const BUILDING_HEIGHTS = {
	"Citadel": 5.2,
	"GoldMine": 4.1,
	"ElixirCollector": 4.1,
	"GoldStorage": 4.1,
	"ElixirStorage": 4.1,
	"Barracks": 4.1,
	"ArmyCamp": 4.1,
	"BuilderHut": 3.8,
	"Cannon": 4.1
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

# ---------- Obstacles (trees, stumps, rocks...) ----------
# Sizes, removal costs and respawn weights follow Clash of Clans' public obstacle tables.
# Names are DejAra's own. Removal itself comes in a later step.
const OBSTACLE_TYPES = {
	"Mushroom": {"name": "قارچ", "size": 2, "weight": 10, "cost": 100, "currency": "اکسیر", "height": 1.3},
	"TrunkA": {"name": "کنده‌ی درخت", "size": 2, "weight": 10, "cost": 1000, "currency": "اکسیر", "height": 1.2},
	"TrunkB": {"name": "کنده‌ی شکسته", "size": 2, "weight": 10, "cost": 1000, "currency": "اکسیر", "height": 2.2},
	"FallenTrunk": {"name": "تنه‌ی افتاده", "size": 2, "weight": 20, "cost": 1000, "currency": "اکسیر", "height": 1.0},
	"Bush": {"name": "بوته‌ی گز", "size": 2, "weight": 10, "cost": 250, "currency": "اکسیر", "height": 1.1},
	"SmallTree": {"name": "سرو", "size": 2, "weight": 20, "cost": 2000, "currency": "اکسیر", "height": 3.0},
	"MediumTree": {"name": "چنار جوان", "size": 3, "weight": 5, "cost": 7500, "currency": "اکسیر", "height": 3.4},
	"LargeTree": {"name": "چنار کهنسال", "size": 3, "weight": 5, "cost": 10000, "currency": "اکسیر", "height": 4.2},
	"SmallRock": {"name": "تخته‌سنگ کوچک", "size": 2, "weight": 0, "cost": 500, "currency": "زر", "height": 1.0},
	"RockPillar": {"name": "ستون سنگی", "size": 2, "weight": 0, "cost": 10000, "currency": "زر", "height": 2.0},
	"LargeRock": {"name": "تخته‌سنگ بزرگ", "size": 3, "weight": 0, "cost": 20000, "currency": "زر", "height": 1.8},
	"GemBox": {"name": "صندوقچه‌ی گوهر", "size": 2, "weight": 0, "cost": 1000, "currency": "اکسیر", "height": 1.3}
}

# Cell range of the whole 50x50 area (field + 3-cell border): -3 .. 46.
# Obstacles may sit anywhere in it; buildings only in 0 .. 43.
const OBSTACLE_LIMIT: int = 45
const START_OBSTACLES: int = 40
# Small vegetation chosen by weight for the start layout.
const START_VEGETATION = ["Mushroom", "TrunkA", "TrunkB", "FallenTrunk", "Bush", "SmallTree"]

var obstacles: Array[Dictionary] = []
var obstacle_cells: Dictionary = {}
var obstacle_serial: int = 0
var shared_materials: Dictionary = {}
var press_obstacle: bool = false

var occupied_cells: Dictionary = {}
var placed_buildings: Array[Dictionary] = []
var building_serial: int = 0
var grid_tiles_multimesh: MultiMesh
var stage1_systems: Variant = null

func _ready() -> void:
	_load_building_atlas()
	_build_environment()
	_build_landscape()
	_build_grid()
	_build_scenery()
	_build_marker()
	_place_starting_village()
	_spawn_start_obstacles()
	_build_camera()
	stage1_systems = Stage1Systems.new()
	stage1_systems.name = "Stage1Systems"
	add_child(stage1_systems)
	stage1_systems.initialize(self)


func _load_building_atlas() -> void:
	var encoded := AtlasData01.DATA + AtlasData02.DATA + AtlasData03.DATA + AtlasData04.DATA
	encoded += AtlasData05.DATA + AtlasData06.DATA + AtlasData07.DATA + AtlasData08.DATA
	encoded += AtlasData09.DATA + AtlasData10.DATA + AtlasData11.DATA + AtlasData12.DATA
	var image := Image.new()
	var error: Error = image.load_webp_from_buffer(Marshalls.base64_to_raw(encoded))
	if error != OK:
		push_error("DejAra: building atlas could not be decoded (%s)." % error_string(error))
		return
	building_atlas_texture = ImageTexture.create_from_image(image)

# ---------- World setup: environment, 50x50 ground and build grid ----------

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.48, 0.60, 0.48)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.82, 0.88, 0.76)
	environment.ambient_light_energy = 0.85
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "SoftDaylight"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.78)
	sun.light_energy = 0.9
	sun.shadow_enabled = false
	add_child(sun)


func _build_landscape() -> void:
	# A broad ground plane prevents the camera from ever showing the blue clear-color.
	var distant_ground := _mat(Color(0.25, 0.36, 0.27), 1.0, true)
	_add_box(self, Vector3(180.0, 0.20, 180.0), Vector3(22.0, -0.30, 22.0), distant_ground)

	# The playable field plus its three-cell obstacle border is exactly 50x50.
	var field_ground := _mat(Color(0.43, 0.51, 0.34), 1.0, true)
	_add_box(self, Vector3(50.0, 0.16, 50.0), Vector3(22.0, -0.10, 22.0), field_ground)


func _build_grid() -> void:
	var total_cells: int = BOARD_SIZE + BORDER_CELLS * 2
	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(0.94, 0.94)
	var tile_material := StandardMaterial3D.new()
	tile_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tile_material.vertex_color_use_as_albedo = true
	tile_material.roughness = 1.0
	tile_mesh.material = tile_material

	grid_tiles_multimesh = MultiMesh.new()
	grid_tiles_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	grid_tiles_multimesh.use_colors = true
	grid_tiles_multimesh.mesh = tile_mesh
	grid_tiles_multimesh.instance_count = total_cells * total_cells

	var index: int = 0
	for z in range(-BORDER_CELLS, BOARD_SIZE + BORDER_CELLS):
		for x in range(-BORDER_CELLS, BOARD_SIZE + BORDER_CELLS):
			var center := Vector3(float(x) + 0.5, 0.002, float(z) + 0.5)
			grid_tiles_multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, center))
			index += 1

	var tiles := MultiMeshInstance3D.new()
	tiles.name = "GroundGrid50x50"
	tiles.multimesh = grid_tiles_multimesh
	tiles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tiles)
	_refresh_grid_cell_colors()


func _refresh_grid_cell_colors() -> void:
	if grid_tiles_multimesh == null:
		return
	var total_cells: int = BOARD_SIZE + BORDER_CELLS * 2
	var index: int = 0
	for z in range(-BORDER_CELLS, BOARD_SIZE + BORDER_CELLS):
		for x in range(-BORDER_CELLS, BOARD_SIZE + BORDER_CELLS):
			var color := Color(0.34, 0.43, 0.31)
			if x >= 0 and x < BOARD_SIZE and z >= 0 and z < BOARD_SIZE:
				color = Color(0.51, 0.59, 0.39)
				if occupied_cells.has(Vector2i(x, z)):
					color = Color(0.44, 0.52, 0.35)
			grid_tiles_multimesh.set_instance_color(index, color)
			index += 1


func _build_scenery() -> void:
	# A stone path sits outside the 50x50 field; obstacle placement cannot overlap it.
	var road_material := _mat(Color(0.55, 0.54, 0.46), 1.0, true)
	var road_edge_material := _mat(Color(0.36, 0.39, 0.33), 1.0, true)
	_add_box(self, Vector3(2.5, 0.14, 58.0), Vector3(-6.0, -0.005, 22.0), road_material)
	_add_box(self, Vector3(2.5, 0.14, 58.0), Vector3(50.0, -0.005, 22.0), road_material)
	_add_box(self, Vector3(58.0, 0.14, 2.5), Vector3(22.0, -0.005, -6.0), road_material)
	_add_box(self, Vector3(58.0, 0.14, 2.5), Vector3(22.0, -0.005, 50.0), road_material)

	# Thin dark stone joints make the road readable without placing props on it.
	for offset in range(-6, 51, 6):
		_add_box(self, Vector3(0.07, 0.145, 2.5), Vector3(float(offset), 0.0, -6.0), road_edge_material)
		_add_box(self, Vector3(0.07, 0.145, 2.5), Vector3(float(offset), 0.0, 50.0), road_edge_material)

	# Scenic props begin at least 12 cells beyond the outer edge of the field.
	# South and east receive extra landmarks, as requested.
	var scenic_items: Array[Dictionary] = [
		{"type": "LargeTree", "position": Vector3(-16.0, 0.0, -15.0)},
		{"type": "MediumTree", "position": Vector3(4.0, 0.0, -17.0)},
		{"type": "LargeRock", "position": Vector3(27.0, 0.0, -16.0)},
		{"type": "LargeTree", "position": Vector3(59.0, 0.0, -14.0)},
		{"type": "MediumTree", "position": Vector3(-17.0, 0.0, 10.0)},
		{"type": "LargeRock", "position": Vector3(-17.0, 0.0, 38.0)},
		{"type": "LargeTree", "position": Vector3(60.0, 0.0, 7.0)},
		{"type": "MediumTree", "position": Vector3(61.0, 0.0, 25.0)},
		{"type": "LargeTree", "position": Vector3(60.0, 0.0, 43.0)},
		{"type": "LargeTree", "position": Vector3(-14.0, 0.0, 60.0)},
		{"type": "MediumTree", "position": Vector3(5.0, 0.0, 61.0)},
		{"type": "LargeRock", "position": Vector3(25.0, 0.0, 61.0)},
		{"type": "LargeTree", "position": Vector3(43.0, 0.0, 60.0)},
		{"type": "LargeTree", "position": Vector3(60.0, 0.0, 59.0)}
	]
	for item in scenic_items:
		var scenic: Node3D = _create_obstacle_visual(String(item["type"]), 0.35)
		scenic.name = "Scenery_" + String(item["type"])
		scenic.position = item["position"]
		_disable_shadows_recursive(scenic)
		add_child(scenic)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)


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
			if _cell_near_obstacle(cell):
				return false
			if occupied_cells.has(cell):
				if String(occupied_cells[cell]) != ignore_id:
					return false
	return true

func _cell_near_obstacle(cell: Vector2i) -> bool:
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			if obstacle_cells.has(Vector2i(x, z)):
				return true
	return false

func try_place_building(building_type: String, origin: Vector2i) -> bool:
	var limit: int = get_building_limit(building_type)
	if limit <= 0 or count_buildings(building_type) >= limit:
		return false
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
	_disable_shadows_recursive(visual)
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
	var name_text: String = String(BUILDING_NAMES.get(String(data["type"]), String(data["type"])))
	if hud_selected != null:
		hud_selected.text = "%s  •  %d × %d" % [name_text, footprint.x, footprint.y]
	if stage1_systems != null:
		stage1_systems.on_building_selected(String(data["type"]), name_text, footprint)

func _clear_selection() -> void:
	selected_id = ""
	if marker != null:
		marker.visible = false
	if hud_selected != null:
		hud_selected.text = ""
	if stage1_systems != null:
		stage1_systems.on_selection_cleared()

# Called by the camera when a finger lands. Returns true if it landed on a building
# or an obstacle (the camera then leaves that finger to the game).
func is_ui_touch(screen_pos: Vector2) -> bool:
	if stage1_systems == null or not is_instance_valid(stage1_systems):
		return false
	return bool(stage1_systems.call("is_ui_touch", screen_pos))

func building_press(screen_pos: Vector2) -> bool:
	press_obstacle = false
	drag_id = ""
	if camera_rig == null:
		return false
	var ground: Variant = camera_rig.call("screen_to_ground", screen_pos)
	if ground == null:
		return false
	var point: Vector3 = ground
	var pick: Dictionary = _pick_under_screen_point(screen_pos)
	if pick.is_empty():
		_clear_selection()
		return false
	if String(pick["kind"]) == "obstacle":
		_select_obstacle(String(pick["id"]))
		press_obstacle = true
		drag_start_screen = screen_pos
		return true
	var building_id: String = String(pick["id"])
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

# Returns false to hand the finger back to the camera (an obstacle was pressed and the
# finger started to slide, so the player wants to move the view, not the obstacle).
func building_drag(screen_pos: Vector2) -> bool:
	if press_obstacle:
		if screen_pos.distance_to(drag_start_screen) > 14.0:
			press_obstacle = false
			return false
		return true
	if drag_id == "" or camera_rig == null:
		return true
	if not drag_moving:
		if screen_pos.distance_to(drag_start_screen) < 14.0:
			return true
		drag_moving = true
	var ground: Variant = camera_rig.call("screen_to_ground", screen_pos)
	if ground == null:
		return true
	var point: Vector3 = ground
	var data: Dictionary = _find_building(drag_id)
	if data.is_empty():
		return true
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
	return true

func building_release(_screen_pos: Vector2) -> void:
	press_obstacle = false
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

# ---------- Obstacle placement ----------

func _shared_mat(color: Color) -> StandardMaterial3D:
	if shared_materials.has(color):
		return shared_materials[color]
	var material := _mat(color, 0.95)
	shared_materials[color] = material
	return material

func _find_obstacle(obstacle_id: String) -> Dictionary:
	for data in obstacles:
		if String(data["id"]) == obstacle_id:
			return data
	return {}

func _obstacle_area_free(origin: Vector2i, size: int) -> bool:
	# The footprint itself and a one-cell buffer around it must be empty.
	for z in range(origin.y - 1, origin.y + size + 1):
		for x in range(origin.x - 1, origin.x + size + 1):
			var cell := Vector2i(x, z)
			if occupied_cells.has(cell) or obstacle_cells.has(cell):
				return false
	return true

func _spawn_obstacle(type_key: String, rng: RandomNumberGenerator) -> bool:
	var info: Dictionary = OBSTACLE_TYPES[type_key]
	var size: int = int(info["size"])
	var min_cell: int = -BORDER_CELLS
	var max_cell: int = BOARD_SIZE + BORDER_CELLS - 1
	for attempt in range(400):
		var ox: int = rng.randi_range(min_cell, max_cell - size + 1)
		var oz: int = rng.randi_range(min_cell, max_cell - size + 1)
		# Obstacles gather more toward the outer edges of the 50x50 area.
		var edge_distance: int = mini(mini(ox - min_cell, max_cell - (ox + size - 1)), mini(oz - min_cell, max_cell - (oz + size - 1)))
		if edge_distance > 9 and rng.randf() > 0.3:
			continue
		var origin := Vector2i(ox, oz)
		if not _obstacle_area_free(origin, size):
			continue
		obstacle_serial += 1
		var obstacle_id := "%s_%03d" % [type_key, obstacle_serial]
		var footprint := Vector2i(size, size)
		for z in range(oz, oz + size):
			for x in range(ox, ox + size):
				obstacle_cells[Vector2i(x, z)] = obstacle_id
		var variant: float = rng.randf()
		var visual: Node3D = _create_obstacle_visual(type_key, variant)
		_disable_shadows_recursive(visual)
		visual.name = obstacle_id
		visual.position = _cell_center(origin, footprint, 0.1)
		visual.rotation_degrees.y = variant * 360.0
		add_child(visual)
		obstacles.append({
			"id": obstacle_id,
			"type": type_key,
			"origin": origin,
			"footprint": footprint,
			"height": float(info["height"]),
			"node": visual
		})
		return true
	return false

# A new village starts with about 40 obstacles (+1 gem box), spread randomly.
func _spawn_start_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Big ones first so they always find room.
	var plan: Array[String] = ["LargeTree", "MediumTree", "MediumTree", "LargeRock", "RockPillar", "RockPillar"]
	for i in range(7):
		plan.append("SmallRock")
	while plan.size() < START_OBSTACLES:
		plan.append(_pick_weighted_vegetation(rng))
	for type_key in plan:
		_spawn_obstacle(type_key, rng)
	_spawn_obstacle("GemBox", rng)

func _pick_weighted_vegetation(rng: RandomNumberGenerator) -> String:
	var total: int = 0
	for key in START_VEGETATION:
		var entry: Dictionary = OBSTACLE_TYPES[key]
		total += int(entry["weight"])
	var roll: int = rng.randi_range(1, total)
	for key in START_VEGETATION:
		var entry: Dictionary = OBSTACLE_TYPES[key]
		roll -= int(entry["weight"])
		if roll <= 0:
			return String(key)
	return "Mushroom"

func _count_obstacles_without_gem_box() -> int:
	var total: int = 0
	for data in obstacles:
		if String(data["type"]) != "GemBox":
			total += 1
	return total

func _select_obstacle(obstacle_id: String) -> void:
	selected_id = obstacle_id
	var data: Dictionary = _find_obstacle(obstacle_id)
	if data.is_empty():
		return
	var origin: Vector2i = data["origin"]
	var footprint: Vector2i = data["footprint"]
	_set_marker(origin, footprint, Color(1.0, 0.9, 0.3, 0.45))
	var info: Dictionary = OBSTACLE_TYPES[String(data["type"])]
	var obstacle_text: String = "%s  •  %d × %d  •  پاک‌سازی: %d %s" % [String(info["name"]), footprint.x, footprint.y, int(info["cost"]), String(info["currency"])]
	if hud_selected != null:
		hud_selected.text = obstacle_text
	if stage1_systems != null:
		stage1_systems.on_obstacle_selected(obstacle_text)

# Finds what is under a screen point (a building or an obstacle). The view ray is checked
# from high to low, so the roof of a tall thing is hit before the ground behind it.
func _pick_under_screen_point(screen_pos: Vector2) -> Dictionary:
	var ray_origin: Vector3 = camera_rig.call("ray_origin", screen_pos)
	var ray_direction: Vector3 = camera_rig.call("ray_direction", screen_pos)
	if absf(ray_direction.y) < 0.0001:
		return {}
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
						return {"kind": "building", "id": found_id}
			var obstacle_id: String = String(obstacle_cells.get(cell, ""))
			if obstacle_id != "":
				var obstacle: Dictionary = _find_obstacle(obstacle_id)
				if not obstacle.is_empty():
					if height <= float(obstacle["height"]):
						return {"kind": "obstacle", "id": obstacle_id}
		height -= 0.5
	return {}

# ---------- Obstacle models (simple shapes; final art comes later) ----------

func _create_obstacle_visual(type_key: String, variant: float) -> Node3D:
	var root := Node3D.new()
	var bark := _shared_mat(Color(0.36, 0.26, 0.17))
	var wood_light := _shared_mat(Color(0.62, 0.50, 0.34))
	var leaf := _shared_mat(Color(0.28, 0.42, 0.26 + 0.08 * variant))
	var leaf_dark := _shared_mat(Color(0.16, 0.30, 0.20))
	var leaf_light := _shared_mat(Color(0.40 + 0.06 * variant, 0.50, 0.28))
	var stone := _shared_mat(Color(0.50 + 0.08 * variant, 0.49 + 0.06 * variant, 0.45))
	var stone_dark := _shared_mat(Color(0.38, 0.37, 0.34))
	match type_key:
		"Mushroom":
			var stem := _shared_mat(Color(0.86, 0.80, 0.68))
			_add_cylinder(root, 0.16, 0.20, 0.7, Vector3(-0.2, 0.35, -0.1), stem, 8)
			_add_sphere(root, 0.62, 0.66, Vector3(-0.2, 0.82, -0.1), _shared_mat(Color(0.76, 0.30, 0.26)))
			_add_cylinder(root, 0.12, 0.16, 0.45, Vector3(0.5, 0.22, 0.35), stem, 8)
			_add_sphere(root, 0.34, 0.36, Vector3(0.5, 0.5, 0.35), _shared_mat(Color(0.82, 0.42, 0.30)))
		"TrunkA":
			_add_cylinder(root, 0.50, 0.62, 1.1, Vector3(0.0, 0.55, 0.0), bark, 10)
			_add_cylinder(root, 0.46, 0.46, 0.06, Vector3(0.0, 1.12, 0.0), wood_light, 10)
			_add_box(root, Vector3(0.5, 0.25, 0.3), Vector3(0.6, 0.12, 0.2), bark)
		"TrunkB":
			_add_cylinder(root, 0.38, 0.55, 1.7, Vector3(0.0, 0.85, 0.0), bark, 10)
			_add_cylinder(root, 0.18, 0.30, 0.6, Vector3(0.18, 1.95, 0.0), bark, 8)
			_add_cylinder(root, 0.16, 0.16, 0.05, Vector3(0.18, 2.26, 0.0), wood_light, 8)
		"FallenTrunk":
			var log := MeshInstance3D.new()
			var log_mesh := CylinderMesh.new()
			log_mesh.top_radius = 0.40
			log_mesh.bottom_radius = 0.46
			log_mesh.height = 1.8
			log_mesh.radial_segments = 10
			log.mesh = log_mesh
			log.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			log.position = Vector3(0.0, 0.46, 0.0)
			log.material_override = bark
			root.add_child(log)
			_add_cylinder(root, 0.30, 0.30, 0.05, Vector3(0.92, 0.46, 0.0), wood_light, 8)
		"Bush":
			_add_sphere(root, 0.55, 0.9, Vector3(-0.3, 0.45, -0.1), leaf)
			_add_sphere(root, 0.5, 0.8, Vector3(0.35, 0.4, 0.2), leaf_light)
			_add_sphere(root, 0.4, 0.7, Vector3(0.0, 0.35, 0.55), leaf)
		"SmallTree":
			_add_cylinder(root, 0.10, 0.14, 0.6, Vector3(0.0, 0.3, 0.0), bark, 6)
			_add_cylinder(root, 0.02, 0.62, 2.4, Vector3(0.0, 1.7, 0.0), leaf_dark, 8)
		"MediumTree":
			_add_cylinder(root, 0.20, 0.30, 1.4, Vector3(0.0, 0.7, 0.0), bark, 8)
			_add_sphere(root, 0.95, 1.5, Vector3(0.0, 1.95, 0.0), leaf)
			_add_sphere(root, 0.7, 1.2, Vector3(0.55, 2.45, 0.2), leaf_light)
			_add_sphere(root, 0.65, 1.1, Vector3(-0.5, 2.3, -0.3), leaf)
		"LargeTree":
			_add_cylinder(root, 0.30, 0.45, 1.9, Vector3(0.0, 0.95, 0.0), bark, 10)
			_add_sphere(root, 1.15, 1.8, Vector3(0.0, 2.7, 0.0), leaf)
			_add_sphere(root, 0.95, 1.5, Vector3(0.8, 2.3, 0.3), leaf_light)
			_add_sphere(root, 0.9, 1.4, Vector3(-0.75, 2.4, -0.4), leaf)
			_add_sphere(root, 0.8, 1.3, Vector3(0.1, 3.3, -0.4), leaf_light)
			_add_sphere(root, 0.75, 1.2, Vector3(-0.3, 2.1, 0.9), leaf)
		"SmallRock":
			_add_sphere(root, 0.7, 0.9, Vector3(-0.2, 0.4, -0.1), stone)
			_add_sphere(root, 0.5, 0.6, Vector3(0.5, 0.25, 0.4), stone_dark)
			_add_sphere(root, 0.35, 0.45, Vector3(0.3, 0.2, -0.6), stone)
		"RockPillar":
			_add_box(root, Vector3(0.9, 1.8, 0.8), Vector3(0.0, 0.9, 0.0), stone)
			_add_box(root, Vector3(0.7, 0.9, 0.6), Vector3(0.1, 2.0, 0.05), stone_dark)
			_add_box(root, Vector3(0.6, 0.5, 0.5), Vector3(-0.55, 0.25, 0.4), stone)
		"LargeRock":
			_add_sphere(root, 1.25, 1.6, Vector3(0.0, 0.75, 0.0), stone)
			_add_sphere(root, 0.9, 1.1, Vector3(0.95, 0.5, 0.55), stone_dark)
			_add_sphere(root, 0.8, 1.0, Vector3(-0.85, 0.45, -0.55), stone)
		"GemBox":
			_add_box(root, Vector3(1.2, 0.7, 0.9), Vector3(0.0, 0.35, 0.0), _shared_mat(Color(0.45, 0.30, 0.18)))
			_add_box(root, Vector3(1.26, 0.18, 0.96), Vector3(0.0, 0.78, 0.0), _shared_mat(Color(0.92, 0.70, 0.25)))
			_add_sphere(root, 0.26, 0.5, Vector3(0.0, 1.05, 0.0), _shared_mat(Color(0.20, 0.85, 0.90)))
	return root

# ---------- Building visuals (simple procedural models, replaced by final art later) ----------

func _create_building_visual(building_type: String) -> Node3D:
	var illustrated := _make_building_atlas_sprite(building_type)
	if illustrated != null:
		return illustrated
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
		"Cannon":
			return _make_cannon()
		"BuilderHut":
			return _make_builder_workshop()
	return _make_generic_block(building_type)

func _make_building_atlas_sprite(building_type: String) -> Node3D:
	var atlas_cell: Vector2i = Vector2i(-1, -1)
	match building_type:
		"Citadel": atlas_cell = Vector2i(0, 0)
		"GoldMine": atlas_cell = Vector2i(1, 0)
		"ElixirCollector": atlas_cell = Vector2i(2, 0)
		"GoldStorage": atlas_cell = Vector2i(0, 1)
		"ElixirStorage": atlas_cell = Vector2i(1, 1)
		"Barracks": atlas_cell = Vector2i(2, 1)
		"ArmyCamp": atlas_cell = Vector2i(0, 2)
		"BuilderHut": atlas_cell = Vector2i(1, 2)
		"Cannon": atlas_cell = Vector2i(2, 2)
		_:
			return null
	if building_atlas_texture == null:
		return null
	var cell_size := float(building_atlas_texture.get_width()) / 3.0
	var frame := AtlasTexture.new()
	frame.atlas = building_atlas_texture
	frame.region = Rect2(float(atlas_cell.x) * cell_size, float(atlas_cell.y) * cell_size, cell_size, cell_size)
	var root := Node3D.new()
	root.name = "%s_Illustrated" % building_type
	var sprite := Sprite3D.new()
	sprite.name = "HighQualityBuildingArt"
	sprite.texture = frame
	sprite.pixel_size = 0.031
	sprite.position = Vector3(0.0, cell_size * 0.0155, 0.0)
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.alpha_scissor_threshold = 0.08
	sprite.double_sided = true
	sprite.shaded = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sprite)
	return root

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

func _make_cannon() -> Node3D:
	var root := Node3D.new()
	var stone := _mat(Color(0.52, 0.49, 0.42))
	var metal := _mat(Color(0.23, 0.25, 0.27))
	var bronze := _mat(Color(0.68, 0.48, 0.25))
	_add_cylinder(root, 1.05, 1.15, 0.32, Vector3(0.0, 0.16, 0.0), stone, 16)
	_add_cylinder(root, 0.68, 0.82, 0.55, Vector3(0.0, 0.58, 0.0), bronze, 14)
	_add_box(root, Vector3(0.32, 0.38, 1.5), Vector3(0.0, 1.05, -0.12), metal)
	_add_cylinder(root, 0.18, 0.24, 1.5, Vector3(0.0, 1.62, -0.68), metal, 12)
	_add_sphere(root, 0.23, 0.25, Vector3(0.0, 2.25, -1.36), bronze)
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
	info.text = "ارگ مرکزی سطح ۱  •  زمین ۴۴ × ۴۴  •  موانع: %d از %d" % [_count_obstacles_without_gem_box(), OBSTACLE_LIMIT]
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
	controls.text = "لمس ساختمان یا مانع: اطلاعات  •  کشیدن ساختمان: جابه‌جایی  •  کشیدن زمین: دوربین  •  دو انگشت: زوم"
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
