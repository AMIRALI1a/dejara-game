extends Node3D

# DejAra visual foundation: procedural, low-poly and mobile-friendly.
const BOARD_SIZE := 24
const WORLD_MARGIN := 7.0
const WORLD_SIZE := BOARD_SIZE + WORLD_MARGIN * 2.0
const CameraRig = preload("res://scripts/world_camera.gd")

var camera_rig: Node3D

func _ready() -> void:
	_build_environment()
	_build_world_base()
	_build_checkerboard()
	_build_world_border()
	_build_scenery()
	_build_citadel()
	_build_camera()
	_build_hud()

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.48, 0.68, 0.76)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.84, 0.82)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)

func _build_world_base() -> void:
	var base := MeshInstance3D.new()
	base.name = "LandscapeBase"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(WORLD_SIZE, 0.8, WORLD_SIZE)
	base.mesh = mesh
	base.position = Vector3(BOARD_SIZE * 0.5, -0.48, BOARD_SIZE * 0.5)
	base.material_override = _mat(Color(0.28, 0.39, 0.28), 1.0)
	add_child(base)

	var turf := MeshInstance3D.new()
	turf.name = "LandscapeTop"
	var turf_mesh := PlaneMesh.new()
	turf_mesh.size = Vector2(WORLD_SIZE - 0.15, WORLD_SIZE - 0.15)
	turf.mesh = turf_mesh
	turf.position = Vector3(BOARD_SIZE * 0.5, -0.055, BOARD_SIZE * 0.5)
	turf.material_override = _mat(Color(0.38, 0.55, 0.34), 1.0)
	add_child(turf)

func _build_checkerboard() -> void:
	var board := Node3D.new()
	board.name = "BuildableGrid"
	add_child(board)

	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(0.985, 0.985)
	var tile_mat := StandardMaterial3D.new()
	tile_mat.vertex_color_use_as_albedo = true
	tile_mat.roughness = 1.0
	tile_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = tile_mesh
	multi.instance_count = BOARD_SIZE * BOARD_SIZE

	var idx := 0
	for z in range(BOARD_SIZE):
		for x in range(BOARD_SIZE):
			multi.set_instance_transform(idx, Transform3D(Basis.IDENTITY, Vector3(x + 0.5, 0.012, z + 0.5)))
			var light := Color(0.52, 0.69, 0.43)
			var dark := Color(0.44, 0.61, 0.38)
			multi.set_instance_color(idx, light if (x + z) % 2 == 0 else dark)
			idx += 1

	var tiles := MultiMeshInstance3D.new()
	tiles.name = "CheckerTiles"
	tiles.multimesh = multi
	tiles.material_override = tile_mat
	board.add_child(tiles)

	# Thin inset lines make cell boundaries legible without a heavy chessboard look.
	var line_mat := _mat(Color(0.31, 0.48, 0.31), 1.0)
	for i in range(BOARD_SIZE + 1):
		_add_box(board, Vector3(0.018, 0.012, BOARD_SIZE), Vector3(float(i), 0.02, BOARD_SIZE * 0.5), line_mat)
		_add_box(board, Vector3(BOARD_SIZE, 0.012, 0.018), Vector3(BOARD_SIZE * 0.5, 0.02, float(i)), line_mat)

func _build_world_border() -> void:
	var stone := _mat(Color(0.37, 0.43, 0.38), 0.95)
	var moss := _mat(Color(0.30, 0.46, 0.31), 1.0)
	# Low retaining edges define the playable island and hide the hard board edge.
	_add_box(self, Vector3(WORLD_SIZE, 0.65, 0.65), Vector3(BOARD_SIZE * 0.5, -0.05, -WORLD_MARGIN + 0.15), stone)
	_add_box(self, Vector3(WORLD_SIZE, 0.65, 0.65), Vector3(BOARD_SIZE * 0.5, -0.05, BOARD_SIZE + WORLD_MARGIN - 0.15), stone)
	_add_box(self, Vector3(0.65, 0.65, WORLD_SIZE), Vector3(-WORLD_MARGIN + 0.15, -0.05, BOARD_SIZE * 0.5), stone)
	_add_box(self, Vector3(0.65, 0.65, WORLD_SIZE), Vector3(BOARD_SIZE + WORLD_MARGIN - 0.15, -0.05, BOARD_SIZE * 0.5), stone)
	for i in range(-5, BOARD_SIZE + 6, 3):
		_add_box(self, Vector3(0.48, 0.13, 0.48), Vector3(i + 0.5, 0.34, -WORLD_MARGIN + 0.15), moss)
		_add_box(self, Vector3(0.48, 0.13, 0.48), Vector3(i + 0.5, 0.34, BOARD_SIZE + WORLD_MARGIN - 0.15), moss)

func _build_scenery() -> void:
	var tree_positions := [
		Vector2(-5.4, -5.2), Vector2(-1.8, -5.4), Vector2(3.0, -5.5), Vector2(8.0, -5.6), Vector2(13.0, -5.5), Vector2(19.0, -5.4), Vector2(26.5, -5.0),
		Vector2(-5.5, 1.0), Vector2(-5.7, 6.0), Vector2(-5.4, 12.0), Vector2(-5.5, 18.0), Vector2(-5.0, 25.5),
		Vector2(29.0, 1.0), Vector2(29.2, 6.0), Vector2(29.0, 12.0), Vector2(29.1, 18.0), Vector2(28.5, 25.0),
		Vector2(-4.8, 29.0), Vector2(0.0, 29.2), Vector2(5.0, 29.0), Vector2(10.0, 29.3), Vector2(16.0, 29.0), Vector2(22.0, 29.2), Vector2(28.0, 29.0)
	]
	for i in range(tree_positions.size()):
		var p: Vector2 = tree_positions[i]
		_add_tree(Vector3(p.x, 0.0, p.y), 0.82 + float(i % 4) * 0.11)

	# A small pond and rock clusters decorate the landscape without intruding on the grid.
	var pond := MeshInstance3D.new()
	var pond_mesh := CylinderMesh.new()
	pond_mesh.top_radius = 2.0
	pond_mesh.bottom_radius = 2.0
	pond_mesh.height = 0.08
	pond.mesh = pond_mesh
	pond.position = Vector3(-3.5, 0.0, 17.0)
	pond.material_override = _mat(Color(0.20, 0.57, 0.68), 0.28)
	add_child(pond)
	for p in [Vector3(-5.1, 0.0, 15.0), Vector3(-1.6, 0.0, 15.0), Vector3(-5.0, 0.0, 19.0), Vector3(-1.8, 0.0, 19.1), Vector3(27.5, 0.0, 3.0), Vector3(28.0, 0.0, 4.0), Vector3(-4.0, 0.0, 4.0)]:
		_add_rock(p)

func _add_tree(pos: Vector3, scale_factor: float) -> void:
	var tree := Node3D.new()
	tree.position = pos
	tree.scale = Vector3.ONE * scale_factor
	add_child(tree)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.23
	trunk_mesh.height = 1.15
	trunk.mesh = trunk_mesh
	trunk.position.y = 0.55
	trunk.material_override = _mat(Color(0.38, 0.25, 0.15), 1.0)
	tree.add_child(trunk)
	for data in [[Vector3(0, 1.55, 0), 0.92], [Vector3(-0.36, 1.25, 0.12), 0.62], [Vector3(0.34, 1.28, -0.12), 0.66]]:
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = data[1]
		crown_mesh.height = data[1] * 1.65
		crown.mesh = crown_mesh
		crown.position = data[0]
		crown.material_override = _mat(Color(0.20, 0.43, 0.25) if int(pos.x * 10.0 + pos.z) % 2 == 0 else Color(0.26, 0.51, 0.29), 1.0)
		tree.add_child(crown)

func _add_rock(pos: Vector3) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.55
	mesh.height = 0.7
	rock.mesh = mesh
	rock.position = pos + Vector3(0, 0.28, 0)
	rock.scale = Vector3(1.2, 0.75, 0.9)
	rock.material_override = _mat(Color(0.49, 0.52, 0.47), 1.0)
	add_child(rock)

func _build_citadel() -> void:
	var citadel := Node3D.new()
	citadel.name = "Citadel"
	citadel.position = Vector3(12.0, 0.0, 12.0)
	add_child(citadel)

	var foundation := _mat(Color(0.48, 0.43, 0.34), 0.95)
	var sandstone := _mat(Color(0.82, 0.74, 0.58), 0.9)
	var sandstone_light := _mat(Color(0.92, 0.84, 0.67), 0.9)
	var teal := _mat(Color(0.08, 0.53, 0.58), 0.72)
	var teal_light := _mat(Color(0.15, 0.70, 0.70), 0.65)
	var gold := _mat(Color(0.92, 0.68, 0.27), 0.62)
	var dark := _mat(Color(0.25, 0.24, 0.21), 1.0)

	# Layered plinth and main keep body.
	_add_box(citadel, Vector3(5.8, 0.38, 5.8), Vector3(0, 0.19, 0), foundation)
	_add_box(citadel, Vector3(5.3, 0.22, 5.3), Vector3(0, 0.48, 0), gold)
	_add_box(citadel, Vector3(4.9, 1.85, 4.9), Vector3(0, 1.48, 0), sandstone)
	_add_box(citadel, Vector3(5.15, 0.25, 5.15), Vector3(0, 2.48, 0), sandstone_light)

	# Tall central hall and turquoise dome.
	_add_box(citadel, Vector3(2.65, 2.0, 2.65), Vector3(0, 3.55, 0), sandstone_light)
	_add_box(citadel, Vector3(2.9, 0.22, 2.9), Vector3(0, 4.62, 0), gold)
	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 1.42
	dome_mesh.height = 1.85
	dome.mesh = dome_mesh
	dome.position = Vector3(0, 5.48, 0)
	dome.material_override = teal
	citadel.add_child(dome)
	_add_box(citadel, Vector3(0.16, 0.72, 0.16), Vector3(0, 6.55, 0), gold)

	# Four corner towers with stepped turquoise roofs.
	for x in [-2.0, 2.0]:
		for z in [-2.0, 2.0]:
			_add_box(citadel, Vector3(1.12, 2.7, 1.12), Vector3(x, 1.85, z), sandstone)
			_add_box(citadel, Vector3(1.3, 0.22, 1.3), Vector3(x, 3.22, z), gold)
			_add_box(citadel, Vector3(1.0, 0.62, 1.0), Vector3(x, 3.62, z), teal_light)
			var roof := MeshInstance3D.new()
			var roof_mesh := CylinderMesh.new()
			roof_mesh.top_radius = 0.05
			roof_mesh.bottom_radius = 0.68
			roof_mesh.height = 0.8
			roof.mesh = roof_mesh
			roof.position = Vector3(x, 4.32, z)
			roof.material_override = teal
			citadel.add_child(roof)

	# Front entrance, dark doorway and gold trim.
	_add_box(citadel, Vector3(1.05, 1.55, 0.12), Vector3(0, 1.02, 2.47), dark)
	_add_box(citadel, Vector3(1.42, 0.16, 0.22), Vector3(0, 1.86, 2.48), gold)
	_add_box(citadel, Vector3(0.12, 1.75, 0.22), Vector3(-0.72, 1.0, 2.48), gold)
	_add_box(citadel, Vector3(0.12, 1.75, 0.22), Vector3(0.72, 1.0, 2.48), gold)

	# Small decorative windows on visible faces.
	for x in [-1.45, 1.45]:
		_add_box(citadel, Vector3(0.34, 0.62, 0.08), Vector3(x, 1.55, 2.47), teal)
		_add_box(citadel, Vector3(0.08, 0.72, 0.10), Vector3(x, 1.55, 2.52), gold)

func _build_camera() -> void:
	camera_rig = CameraRig.new()
	camera_rig.name = "WorldCamera"
	camera_rig.set("board_size", BOARD_SIZE)
	camera_rig.set("world_margin", WORLD_MARGIN)
	add_child(camera_rig)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	var title := Label.new()
	title.text = "DEJARA  /  دژآرا"
	title.position = Vector2(24, 18)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
	layer.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "پیش‌نمونه محیط و دوربین"
	subtitle.position = Vector2(26, 49)
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.91, 0.96, 0.89))
	layer.add_child(subtitle)

	var help := Label.new()
	help.text = "حرکت: کشیدن یک انگشت  •  زوم: دو انگشت"
	help.anchor_left = 0.5
	help.anchor_top = 1.0
	help.anchor_right = 0.5
	help.anchor_bottom = 1.0
	help.offset_left = -230
	help.offset_top = -40
	help.offset_right = 230
	help.offset_bottom = -12
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(1.0, 0.98, 0.90))
	layer.add_child(help)

func _mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

func _add_box(parent: Node3D, size: Vector3, position: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	parent.add_child(instance)
