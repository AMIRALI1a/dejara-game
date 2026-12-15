extends Node3D

const BOARD_SIZE: int = 24
const CameraRig = preload("res://scripts/world_camera.gd")

var camera_rig: Node3D

func _ready() -> void:
	_build_environment()
	_build_board()
	_build_central_keep()
	_build_camera()
	_build_hud()

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.28, 0.48, 0.66)
	sky_material.sky_horizon_color = Color(0.78, 0.86, 0.88)
	sky_material.ground_bottom_color = Color(0.20, 0.29, 0.25)
	sky_material.ground_horizon_color = Color(0.62, 0.70, 0.66)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.84, 0.86)
	environment.ambient_light_energy = 0.8
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.25
	sun.shadow_enabled = false
	add_child(sun)

func _build_board() -> void:
	var board_root := Node3D.new()
	board_root.name = "Board"
	add_child(board_root)

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(BOARD_SIZE + 2.0, BOARD_SIZE + 2.0)
	ground.mesh = ground_mesh
	ground.position = Vector3(BOARD_SIZE * 0.5, -0.10, BOARD_SIZE * 0.5)
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.28, 0.43, 0.31)
	ground_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override = ground_material
	board_root.add_child(ground)

	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(0.975, 0.975)
	var tile_material := StandardMaterial3D.new()
	tile_material.vertex_color_use_as_albedo = true
	tile_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tile_material.roughness = 1.0

	var tiles := MultiMesh.new()
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_colors = true
	tiles.mesh = tile_mesh
	tiles.instance_count = BOARD_SIZE * BOARD_SIZE

	var index := 0
	for z in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			tiles.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x + 0.5, 0.0, z + 0.5)))
			var tile_color := Color(0.43, 0.64, 0.39) if (x + z) % 2 == 0 else Color(0.36, 0.56, 0.34)
			tiles.set_instance_color(index, tile_color)
			index += 1

	var tile_instance := MultiMeshInstance3D.new()
	tile_instance.name = "CheckerGrid"
	tile_instance.multimesh = tiles
	tile_instance.material_override = tile_material
	board_root.add_child(tile_instance)

	var line_material := StandardMaterial3D.new()
	line_material.albedo_color = Color(0.23, 0.39, 0.27, 0.62)
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(BOARD_SIZE + 1):
		_add_grid_line(board_root, Vector3(i, 0.012, 0.0), Vector3(i, 0.012, BOARD_SIZE), line_material)
		_add_grid_line(board_root, Vector3(0.0, 0.012, i), Vector3(BOARD_SIZE, 0.012, i), line_material)

	var border_material := StandardMaterial3D.new()
	border_material.albedo_color = Color(0.20, 0.31, 0.26)
	_add_box(board_root, Vector3(BOARD_SIZE + 0.45, 0.22, 0.32), Vector3(BOARD_SIZE * 0.5, 0.02, -0.18), border_material)
	_add_box(board_root, Vector3(BOARD_SIZE + 0.45, 0.22, 0.32), Vector3(BOARD_SIZE * 0.5, 0.02, BOARD_SIZE + 0.18), border_material)
	_add_box(board_root, Vector3(0.32, 0.22, BOARD_SIZE), Vector3(-0.18, 0.02, BOARD_SIZE * 0.5), border_material)
	_add_box(board_root, Vector3(0.32, 0.22, BOARD_SIZE), Vector3(BOARD_SIZE + 0.18, 0.02, BOARD_SIZE * 0.5), border_material)

func _add_grid_line(parent: Node3D, start: Vector3, finish: Vector3, material: Material) -> void:
	var line := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := start.distance_to(finish)
	mesh.size = Vector3(0.018, 0.012, length) if is_equal_approx(start.x, finish.x) else Vector3(length, 0.012, 0.018)
	line.mesh = mesh
	line.position = (start + finish) * 0.5
	line.material_override = material
	parent.add_child(line)

func _build_central_keep() -> void:
	var keep := Node3D.new()
	keep.name = "CentralKeep"
	keep.position = Vector3(12.0, 0.0, 12.0)
	add_child(keep)

	var stone := _material(Color(0.78, 0.72, 0.57))
	var stone_dark := _material(Color(0.48, 0.43, 0.36))
	var turquoise := _material(Color(0.10, 0.66, 0.66))
	var gold := _material(Color(0.91, 0.68, 0.27))

	_add_box(keep, Vector3(3.2, 0.38, 3.2), Vector3(0, 0.19, 0), stone_dark)
	_add_box(keep, Vector3(2.8, 1.35, 2.8), Vector3(0, 1.02, 0), stone)
	_add_box(keep, Vector3(3.05, 0.18, 3.05), Vector3(0, 1.76, 0), gold)

	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_add_box(keep, Vector3(0.55, 2.1, 0.55), Vector3(x, 1.15, z), stone_dark)
			_add_box(keep, Vector3(0.62, 0.16, 0.62), Vector3(x, 2.28, z), turquoise)

	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.9
	dome_mesh.height = 1.35
	dome.mesh = dome_mesh
	dome.position = Vector3(0, 2.35, 0)
	dome.material_override = turquoise
	keep.add_child(dome)
	_add_box(keep, Vector3(0.16, 0.65, 0.16), Vector3(0, 3.25, 0), gold)

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material

func _add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)

func _build_camera() -> void:
	camera_rig = CameraRig.new()
	camera_rig.name = "WorldCamera"
	camera_rig.set("board_size", BOARD_SIZE)
	add_child(camera_rig)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var title := Label.new()
	title.text = "DEJARA  /  پیش‌نمونه"
	title.position = Vector2(24, 20)
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color(0.97, 0.95, 0.84))
	layer.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "زمین آزمایشی ۲۴ × ۲۴"
	subtitle.position = Vector2(26, 54)
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.88, 0.94, 0.89))
	layer.add_child(subtitle)

	var help := Label.new()
	help.text = "حرکت: کشیدن صفحه  |  بزرگ‌نمایی: دو انگشت یا چرخ ماوس"
	help.anchor_left = 0.5
	help.anchor_top = 1.0
	help.anchor_right = 0.5
	help.anchor_bottom = 1.0
	help.offset_left = -260
	help.offset_top = -42
	help.offset_right = 260
	help.offset_bottom = -14
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 14)
	help.add_theme_color_override("font_color", Color(0.97, 0.97, 0.91))
	layer.add_child(help)
