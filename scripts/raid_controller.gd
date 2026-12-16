extends Node3D

signal progress_changed(percent: int, core_destroyed: bool, destroyed_count: int, total_count: int)
signal battle_finished(stars: int, percent: int, core_destroyed: bool)

var battle_level: int = 1
var enemies: Array[Dictionary] = []
var troops: Array[Dictionary] = []
var destroyed_count: int = 0
var core_destroyed: bool = false
var finished: bool = false
var battle_camera: Camera3D
var field_root: Node3D

func _ready() -> void:
	visible = false

func setup_level(level: int) -> void:
	battle_level = clampi(level, 1, 3)
	finished = false
	destroyed_count = 0
	core_destroyed = false
	enemies.clear()
	troops.clear()
	for child in get_children():
		child.queue_free()
	field_root = Node3D.new()
	field_root.name = "DīvWarCamp"
	add_child(field_root)
	_build_arena()
	_build_enemy_camp()
	_build_camera()
	visible = true
	_emit_progress()

func _build_arena() -> void:
	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(32.0, 32.0)
	ground.mesh = ground_mesh
	ground.material_override = _material(Color(0.31, 0.38, 0.27))
	ground.position = Vector3(15.0, -0.12, 15.0)
	field_root.add_child(ground)
	for x in range(0, 31, 2):
		_add_box(Vector3(0.035, 0.02, 32.0), Vector3(float(x), 0.0, 15.0), Color(0.38, 0.43, 0.31))
	for z in range(0, 31, 2):
		_add_box(Vector3(32.0, 0.02, 0.035), Vector3(15.0, 0.0, float(z)), Color(0.38, 0.43, 0.31))
	# A low stone boundary frames the arena.
	var stone := Color(0.43, 0.42, 0.36)
	_add_box(Vector3(32.0, 0.7, 0.45), Vector3(15.0, 0.25, -0.1), stone)
	_add_box(Vector3(32.0, 0.7, 0.45), Vector3(15.0, 0.25, 30.1), stone)
	_add_box(Vector3(0.45, 0.7, 30.0), Vector3(-0.1, 0.25, 15.0), stone)
	_add_box(Vector3(0.45, 0.7, 30.0), Vector3(30.1, 0.25, 15.0), stone)

func _build_enemy_camp() -> void:
	var hp_scale: float = 1.0 + float(battle_level - 1) * 0.45
	_add_enemy("هسته دیوان", Vector3(15.0, 0.0, 11.0), Vector2(3.2, 3.2), 180.0 * hp_scale, true, Color(0.36, 0.22, 0.19))
	_add_enemy("برج دیده‌بانی", Vector3(8.0, 0.0, 8.0), Vector2(2.2, 2.2), 90.0 * hp_scale, false, Color(0.48, 0.35, 0.23))
	_add_enemy("انبار غنیمت", Vector3(22.0, 0.0, 8.0), Vector2(2.5, 2.5), 80.0 * hp_scale, false, Color(0.63, 0.47, 0.22))
	if battle_level >= 2:
		_add_enemy("چادر دیوان", Vector3(8.0, 0.0, 17.0), Vector2(2.4, 2.4), 70.0 * hp_scale, false, Color(0.42, 0.25, 0.22))
	if battle_level >= 3:
		_add_enemy("کارگاه جنگی", Vector3(22.0, 0.0, 17.0), Vector2(2.5, 2.5), 85.0 * hp_scale, false, Color(0.38, 0.34, 0.28))
	# The rear guard is a visual landmark and is not counted as a destructible building.
	_add_box(Vector3(1.0, 2.2, 1.0), Vector3(15.0, 1.1, 4.0), Color(0.25, 0.22, 0.20))
	_add_sphere(0.72, Vector3(15.0, 2.5, 4.0), Color(0.48, 0.22, 0.18))

func _add_enemy(enemy_name: String, pos: Vector3, footprint: Vector2, hp: float, is_core: bool, color: Color) -> void:
	var root := Node3D.new()
	root.name = "Enemy_" + str(enemies.size() + 1)
	root.position = pos
	field_root.add_child(root)
	_add_box_to(root, Vector3(footprint.x, 1.15, footprint.y), Vector3(0.0, 0.58, 0.0), color)
	_add_box_to(root, Vector3(footprint.x * 0.88, 0.18, footprint.y * 0.88), Vector3(0.0, 1.22, 0.0), Color(0.70, 0.55, 0.34))
	if is_core:
		_add_sphere_to(root, 0.95, Vector3(0.0, 2.0, 0.0), Color(0.10, 0.55, 0.56))
	else:
		_add_box_to(root, Vector3(0.25, 1.0, 0.25), Vector3(0.0, 1.7, 0.0), Color(0.24, 0.20, 0.18))
	enemies.append({"name": enemy_name, "node": root, "position": pos, "hp": hp, "max_hp": hp, "core": is_core, "destroyed": false})

func deploy_troop() -> bool:
	if finished or _alive_troop_count() >= 10:
		return false
	var unit := Node3D.new()
	unit.name = "ArvanWarrior_%02d" % (troops.size() + 1)
	unit.position = Vector3(15.0 + randf_range(-2.0, 2.0), 0.0, 27.0 + randf_range(-1.0, 1.0))
	field_root.add_child(unit)
	_add_cylinder_to(unit, 0.28, 0.34, 0.9, Vector3(0.0, 0.55, 0.0), Color(0.17, 0.38, 0.48))
	_add_sphere_to(unit, 0.28, Vector3(0.0, 1.12, 0.0), Color(0.78, 0.61, 0.42))
	_add_box_to(unit, Vector3(0.12, 1.1, 0.12), Vector3(0.38, 0.65, 0.0), Color(0.72, 0.68, 0.55))
	troops.append({"node": unit, "cooldown": 0.0, "target": -1})
	return true

func _process(delta: float) -> void:
	if not visible or finished:
		return
	for i in range(troops.size()):
		var troop: Dictionary = troops[i]
		var unit: Node3D = troop["node"]
		if not is_instance_valid(unit):
			continue
		var target_index: int = int(troop["target"])
		if target_index < 0 or target_index >= enemies.size() or bool(enemies[target_index]["destroyed"]):
			target_index = _nearest_enemy(unit.global_position)
			troop["target"] = target_index
		if target_index < 0:
			continue
		var enemy: Dictionary = enemies[target_index]
		var target_pos: Vector3 = enemy["position"]
		var distance: float = unit.position.distance_to(target_pos)
		if distance > 1.65:
			unit.position = unit.position.move_toward(Vector3(target_pos.x, 0.0, target_pos.z), 3.0 * delta)
		else:
			troop["cooldown"] = float(troop["cooldown"]) - delta
			if float(troop["cooldown"]) <= 0.0:
				troop["cooldown"] = 0.65
				enemy["hp"] = float(enemy["hp"]) - (16.0 + float(battle_level - 1) * 2.0)
				if float(enemy["hp"]) <= 0.0:
					enemy["destroyed"] = true
					if bool(enemy["core"]):
						core_destroyed = true
					var enemy_node: Node3D = enemy["node"]
					enemy_node.queue_free()
					destroyed_count += 1
					_emit_progress()
					if destroyed_count >= enemies.size():
						finish_battle()
			troops[i] = troop

func _nearest_enemy(from_pos: Vector3) -> int:
	var best_index: int = -1
	var best_distance: float = INF
	for i in range(enemies.size()):
		var enemy: Dictionary = enemies[i]
		if bool(enemy["destroyed"]):
			continue
		var distance: float = from_pos.distance_to(enemy["position"])
		if distance < best_distance:
			best_distance = distance
			best_index = i
	return best_index

func _alive_troop_count() -> int:
	var total: int = 0
	for troop in troops:
		if is_instance_valid(troop["node"]):
			total += 1
	return total

func get_destruction_percent() -> int:
	if enemies.is_empty():
		return 0
	return int(round(float(destroyed_count) * 100.0 / float(enemies.size())))

func get_stars() -> int:
	var percent: int = get_destruction_percent()
	var stars: int = 0
	if percent >= 50 or core_destroyed:
		stars = 1
	if percent >= 50 and core_destroyed:
		stars = 2
	if percent >= 100:
		stars = 3
	return stars

func finish_battle() -> void:
	if finished:
		return
	finished = true
	var percent: int = get_destruction_percent()
	var stars: int = get_stars()
	battle_finished.emit(stars, percent, core_destroyed)

func _emit_progress() -> void:
	progress_changed.emit(get_destruction_percent(), core_destroyed, destroyed_count, enemies.size())

func _build_camera() -> void:
	battle_camera = Camera3D.new()
	battle_camera.name = "DīvBattleCamera"
	battle_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	battle_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	battle_camera.size = 37.0
	battle_camera.position = Vector3(15.0, 27.0, 34.0)
	battle_camera.look_at(Vector3(15.0, 0.0, 14.0), Vector3.UP)
	battle_camera.current = true
	add_child(battle_camera)

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material

func _add_box(size: Vector3, pos: Vector3, color: Color) -> void:
	_add_box_to(field_root, size, pos, color)

func _add_box_to(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.position = pos
	mesh_instance.material_override = _material(color)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)

func _add_sphere(radius: float, pos: Vector3, color: Color) -> void:
	_add_sphere_to(field_root, radius, pos, color)

func _add_sphere_to(parent: Node3D, radius: float, pos: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh_instance.mesh = mesh
	mesh_instance.position = pos
	mesh_instance.material_override = _material(color)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)

func _add_cylinder_to(parent: Node3D, top_radius: float, bottom_radius: float, height: float, pos: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh_instance.mesh = mesh
	mesh_instance.position = pos
	mesh_instance.material_override = _material(color)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_instance)
