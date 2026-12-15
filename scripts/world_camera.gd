extends Node3D

# Fixed-angle orthographic strategy camera.
# The viewport is zoomed out to fit the 40x40 grid; pan unlocks only after zoom-in.
@export var board_size: int = 40
@export var world_margin: float = 9.0
@export_range(0.1, 0.9, 0.01) var elevation_degrees: float = 45.0
@export_range(0.5, 1.0, 0.01) var pan_sensitivity: float = 0.72
@export var smooth_speed: float = 12.0

const AZIMUTH_DEGREES := 45.0
const FIT_PADDING := 1.08
const MIN_ORTHO_SIZE := 18.0
const GROUND_PLANE := Plane(Vector3.UP, 0.0)

var camera: Camera3D
var target_position := Vector3.ZERO
var desired_target_position := Vector3.ZERO
var current_ortho_size := 48.0
var desired_ortho_size := 48.0
var min_ortho_size := MIN_ORTHO_SIZE
var max_ortho_size := 48.0
var far_lock_threshold := 47.0

var touch_points: Dictionary = {}
var previous_pinch_distance := 0.0
var previous_pinch_midpoint := Vector2.ZERO
var mouse_is_dragging := false
var last_mouse_position := Vector2.ZERO

var zoom_anchor_active := false
var zoom_anchor_world := Vector3.ZERO
var zoom_anchor_screen := Vector2.ZERO
var size_uses_width_axis: bool = false

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "StrategyCamera3D"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 300.0
	add_child(camera)

	var center := Vector3(float(board_size) * 0.5, 0.0, float(board_size) * 0.5)
	target_position = center
	desired_target_position = center
	_recalculate_zoom_limits()
	_set_camera_transform()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func _process(delta: float) -> void:
	var weight := 1.0 - exp(-smooth_speed * delta)
	current_ortho_size = lerpf(current_ortho_size, desired_ortho_size, weight)
	target_position = target_position.lerp(desired_target_position, weight)
	camera.size = current_ortho_size
	_clamp_targets()
	_set_camera_transform()

	if zoom_anchor_active:
		var after_zoom: Variant = _screen_to_ground(zoom_anchor_screen)
		if after_zoom != null:
			var correction: Vector3 = zoom_anchor_world - after_zoom
			correction.y = 0.0
			target_position += correction
			desired_target_position += correction
			_clamp_targets()
			_set_camera_transform()
		if absf(current_ortho_size - desired_ortho_size) < 0.03:
			zoom_anchor_active = false

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and mouse_is_dragging:
		var delta: Vector2 = event.position - last_mouse_position
		last_mouse_position = event.position
		_pan_inverted(delta)

func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		touch_points[event.index] = event.position
		if touch_points.size() == 2:
			var points: Array = touch_points.values()
			previous_pinch_midpoint = (points[0] + points[1]) * 0.5
			previous_pinch_distance = points[0].distance_to(points[1])
		else:
			previous_pinch_distance = 0.0
	else:
		touch_points.erase(event.index)
		previous_pinch_distance = 0.0
		if touch_points.size() == 2:
			var remaining: Array = touch_points.values()
			previous_pinch_midpoint = (remaining[0] + remaining[1]) * 0.5

func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if not touch_points.has(event.index):
		touch_points[event.index] = event.position
		return

	if touch_points.size() >= 2:
		var anchor_before: Variant = _screen_to_ground(previous_pinch_midpoint)
		touch_points[event.index] = event.position
		var points: Array = touch_points.values()
		var new_midpoint: Vector2 = (points[0] + points[1]) * 0.5
		var new_distance: float = points[0].distance_to(points[1])
		if previous_pinch_distance > 1.0 and new_distance > 1.0:
			var zoom_factor := previous_pinch_distance / new_distance
			_set_zoom_anchored(desired_ortho_size * zoom_factor, new_midpoint, anchor_before)
		previous_pinch_distance = new_distance
		previous_pinch_midpoint = new_midpoint
	else:
		# Use physical screen pixels to keep sensitivity consistent across resolutions.
		_pan_inverted(event.screen_relative)
		touch_points[event.index] = event.position

func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_LEFT:
		mouse_is_dragging = event.pressed
		last_mouse_position = event.position
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_at_screen_point(0.90, event.position)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_at_screen_point(1.10, event.position)

func _zoom_at_screen_point(factor: float, screen_point: Vector2) -> void:
	var anchor: Variant = _screen_to_ground(screen_point)
	_set_zoom_anchored(desired_ortho_size * factor, screen_point, anchor)

func _set_zoom_anchored(new_size: float, screen_point: Vector2, anchor: Variant) -> void:
	if anchor == null:
		desired_ortho_size = clampf(new_size, min_ortho_size, max_ortho_size)
		return
	zoom_anchor_world = anchor
	zoom_anchor_screen = screen_point
	zoom_anchor_active = true
	desired_ortho_size = clampf(new_size, min_ortho_size, max_ortho_size)
	if desired_ortho_size >= far_lock_threshold:
		zoom_anchor_active = false
		desired_target_position = Vector3(float(board_size) * 0.5, 0.0, float(board_size) * 0.5)

func _screen_to_ground(screen_point: Vector2) -> Variant:
	if camera == null:
		return null
	var ray_origin := camera.project_ray_origin(screen_point)
	var ray_direction := camera.project_ray_normal(screen_point)
	return GROUND_PLANE.intersects_ray(ray_origin, ray_direction)

func _pan_inverted(screen_delta: Vector2) -> void:
	if current_ortho_size >= far_lock_threshold:
		desired_target_position = Vector3(float(board_size) * 0.5, 0.0, float(board_size) * 0.5)
		return

	zoom_anchor_active = false
	var viewport_size := get_viewport().get_visible_rect().size
	var pixel_axis := maxf(viewport_size.x if size_uses_width_axis else viewport_size.y, 1.0)
	var units_per_pixel := current_ortho_size / pixel_axis
	var right := camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var up_ground := camera.global_transform.basis.y
	up_ground.y = 0.0
	up_ground = up_ground.normalized()
	var elevation_sine := maxf(sin(deg_to_rad(elevation_degrees)), 0.1)

	# Inverted drag: finger left -> camera moves left -> world appears right.
	# Finger up (negative screen Y) -> camera moves screen-up -> world appears down.
	var world_delta := right * screen_delta.x * units_per_pixel
	world_delta += up_ground * (-screen_delta.y) * units_per_pixel / elevation_sine
	desired_target_position += world_delta * pan_sensitivity
	_clamp_targets()

func _recalculate_zoom_limits() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := maxf(viewport_size.x / maxf(viewport_size.y, 1.0), 0.25)
	var elevation := deg_to_rad(elevation_degrees)
	var scene_span := float(board_size)
	# Square map projection in the camera's right/up axes at 45-degree azimuth.
	var projected_width := scene_span * sqrt(2.0) * cos(elevation)
	var projected_height := scene_span * sqrt(2.0) * sin(elevation)
	size_uses_width_axis = aspect < 1.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH if size_uses_width_axis else Camera3D.KEEP_HEIGHT
	if size_uses_width_axis:
		max_ortho_size = maxf(projected_width, projected_height * aspect) * FIT_PADDING
	else:
		max_ortho_size = maxf(projected_height, projected_width / aspect) * FIT_PADDING
	min_ortho_size = maxf(MIN_ORTHO_SIZE, max_ortho_size * 0.34)
	far_lock_threshold = max_ortho_size * 0.985
	current_ortho_size = max_ortho_size
	desired_ortho_size = max_ortho_size

func _clamp_targets() -> void:
	var center := Vector3(float(board_size) * 0.5, 0.0, float(board_size) * 0.5)
	if desired_ortho_size >= far_lock_threshold:
		desired_target_position = center
		target_position = target_position.lerp(center, 0.25)
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := maxf(viewport_size.x / maxf(viewport_size.y, 1.0), 0.25)
	var elevation := deg_to_rad(elevation_degrees)
	var half_width := desired_ortho_size * 0.5 if size_uses_width_axis else desired_ortho_size * aspect * 0.5
	var half_height_screen := desired_ortho_size / aspect if size_uses_width_axis else desired_ortho_size
	var half_height_ground := half_height_screen / (2.0 * maxf(sin(elevation), 0.1))
	var diagonal_component := 0.70710678
	var half_extent_x := half_width * diagonal_component + half_height_ground * diagonal_component
	var half_extent_z := half_extent_x
	var world_min := -world_margin
	var world_max := float(board_size) + world_margin
	var available := world_max - world_min

	if half_extent_x * 2.0 >= available:
		desired_target_position.x = center.x
	else:
		desired_target_position.x = clampf(desired_target_position.x, world_min + half_extent_x, world_max - half_extent_x)
	if half_extent_z * 2.0 >= available:
		desired_target_position.z = center.z
	else:
		desired_target_position.z = clampf(desired_target_position.z, world_min + half_extent_z, world_max - half_extent_z)

func _set_camera_transform() -> void:
	if camera == null:
		return
	camera.size = current_ortho_size
	var elevation := deg_to_rad(elevation_degrees)
	var azimuth := deg_to_rad(AZIMUTH_DEGREES)
	var direction := Vector3(
		cos(elevation) * sin(azimuth),
		sin(elevation),
		cos(elevation) * cos(azimuth)
	).normalized()
	var camera_distance := maxf(120.0, current_ortho_size * 2.5)
	camera.global_position = target_position + direction * camera_distance
	camera.look_at(target_position, Vector3.UP)

func _on_viewport_size_changed() -> void:
	var old_zoom_ratio := desired_ortho_size / maxf(max_ortho_size, 0.001)
	_recalculate_zoom_limits()
	desired_ortho_size = clampf(max_ortho_size * old_zoom_ratio, min_ortho_size, max_ortho_size)
	zoom_anchor_active = false
	_clamp_targets()
	_set_camera_transform()
