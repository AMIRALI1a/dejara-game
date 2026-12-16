extends Node3D

# DejAra camera, modelled on the Clash of Clans feel:
# - fixed angled orthographic view, no rotation
# - one finger: the ground stays exactly under the finger (like scrolling a page)
# - two fingers: zoom around the point between the fingers (and pan with it)
# - zoomed all the way out: the whole field + border fits the screen height,
#   with scenery visible left and right
# - panning stops a little beyond the border, so the empty void is never shown
# - if a finger lands on a building, the game (claim_handler) takes that finger
#   to move the building, and the camera ignores it

@export var board_size: int = 44
@export var border_cells: float = 3.0
@export var scenery_margin: float = 14.0

const ELEVATION_DEG := 33.0
const AZIMUTH_DEG := 45.0
const CAMERA_DISTANCE := 150.0
const MIN_ZOOM_RATIO := 0.36
const OVERSHOOT_IN := 0.88
const OVERSHOOT_OUT := 1.05
const FRICTION := 5.5
const MAX_FLICK_SPEED := 140.0

# The game sets this. It must offer: building_press(pos) -> bool,
# building_drag(pos), building_release(pos).
var claim_handler: Object = null
var claimed_index: int = -1
var ui_touch_indices: Dictionary = {}

var camera: Camera3D
var ground_plane := Plane(Vector3.UP, 0.0)
var field_center := Vector3.ZERO
var right_axis := Vector3(1.0, 0.0, 0.0)
var forward_axis := Vector3(0.0, 0.0, -1.0)
var scenery_half: float = 50.0
var max_ortho: float = 40.0
var min_ortho: float = 14.0
var ortho_size: float = 40.0
var target_position := Vector3.ZERO

var touch_points: Dictionary = {}
var pinch_distance: float = 0.0
var pinch_midpoint := Vector2.ZERO
var inertia_velocity := Vector3.ZERO
var last_drag_msec: int = 0
var mouse_dragging: bool = false

func _ready() -> void:
	field_center = Vector3(float(board_size) * 0.5, 0.0, float(board_size) * 0.5)
	var az: float = deg_to_rad(AZIMUTH_DEG)
	right_axis = Vector3(cos(az), 0.0, -sin(az))
	forward_axis = Vector3(-sin(az), 0.0, -cos(az))

	camera = Camera3D.new()
	camera.name = "StrategyCamera3D"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	camera.near = 1.0
	camera.far = 400.0
	add_child(camera)

	target_position = field_center
	_recalculate_limits(true)
	_apply_camera()
	get_viewport().size_changed.connect(_on_viewport_size_changed)

# Public: the ground point (Vector3) under a screen position, or null.
func screen_to_ground(screen_point: Vector2) -> Variant:
	return _screen_to_ground(screen_point)

# Public: the view ray under a screen position (used to pick tall buildings).
func ray_origin(screen_point: Vector2) -> Vector3:
	return camera.project_ray_origin(screen_point)

func ray_direction(screen_point: Vector2) -> Vector3:
	return camera.project_ray_normal(screen_point)

func _process(delta: float) -> void:
	var pinching: bool = touch_points.size() >= 2
	if not pinching:
		# Gentle rubber band back into the allowed zoom range.
		var wanted: float = clampf(ortho_size, min_ortho, max_ortho)
		if absf(wanted - ortho_size) > 0.01:
			ortho_size = lerpf(ortho_size, wanted, 1.0 - exp(-9.0 * delta))
		else:
			ortho_size = wanted

	if touch_points.is_empty() and not mouse_dragging:
		if inertia_velocity.length() > 0.05:
			target_position += inertia_velocity * delta
			inertia_velocity = inertia_velocity * exp(-FRICTION * delta)
		else:
			inertia_velocity = Vector3.ZERO

	_clamp_target()
	_apply_camera()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)

func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		# A UI press belongs to Godot Controls; never let the camera consume it.
		if claim_handler != null and claim_handler.has_method("is_ui_touch") and bool(claim_handler.call("is_ui_touch", event.position)):
			ui_touch_indices[event.index] = true
			return
		if claimed_index >= 0:
			return
		if touch_points.is_empty() and claim_handler != null:
			var claimed: bool = claim_handler.call("building_press", event.position)
			if claimed:
				claimed_index = event.index
				inertia_velocity = Vector3.ZERO
				return
		touch_points[event.index] = event.position
		inertia_velocity = Vector3.ZERO
		if touch_points.size() == 2:
			var keys: Array = touch_points.keys()
			var a: Vector2 = touch_points[keys[0]]
			var b: Vector2 = touch_points[keys[1]]
			pinch_distance = a.distance_to(b)
			pinch_midpoint = (a + b) * 0.5
	else:
		if ui_touch_indices.has(event.index):
			ui_touch_indices.erase(event.index)
			return
		if event.index == claimed_index:
			claimed_index = -1
			if claim_handler != null:
				claim_handler.call("building_release", event.position)
			return
		touch_points.erase(event.index)
		if touch_points.size() < 2:
			pinch_distance = 0.0
		if touch_points.size() == 1:
			inertia_velocity = Vector3.ZERO
		elif touch_points.is_empty():
			# Only keep the flick if the finger was still moving when it lifted.
			if Time.get_ticks_msec() - last_drag_msec > 90:
				inertia_velocity = Vector3.ZERO

func _on_drag(event: InputEventScreenDrag) -> void:
	if ui_touch_indices.has(event.index):
		return
	if claimed_index >= 0:
		if event.index == claimed_index and claim_handler != null:
			var keep_claim: bool = claim_handler.call("building_drag", event.position)
			if not keep_claim:
				# The game gave the finger back (it was only a view drag): pan from here.
				claimed_index = -1
				touch_points[event.index] = event.position
		return
	touch_points[event.index] = event.position
	if touch_points.size() >= 2:
		_update_pinch()
	else:
		_drag_world(event.position - event.relative, event.position)

func _on_mouse_button(event: InputEventMouseButton) -> void:
	# Touches also create emulated mouse events; the GUI receives those itself.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if claim_handler != null and claim_handler.has_method("is_ui_touch") and bool(claim_handler.call("is_ui_touch", event.position)):
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		mouse_dragging = event.pressed
		if event.pressed:
			inertia_velocity = Vector3.ZERO
		elif Time.get_ticks_msec() - last_drag_msec > 90:
			inertia_velocity = Vector3.ZERO
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_anchored(ortho_size * 0.9, event.position, event.position, false)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_anchored(ortho_size * 1.1, event.position, event.position, false)

func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if claim_handler != null and claim_handler.has_method("is_ui_touch") and bool(claim_handler.call("is_ui_touch", event.position)):
		return
	if mouse_dragging:
		_drag_world(event.position - event.relative, event.position)

func _update_pinch() -> void:
	var keys: Array = touch_points.keys()
	var a: Vector2 = touch_points[keys[0]]
	var b: Vector2 = touch_points[keys[1]]
	var new_distance: float = a.distance_to(b)
	var new_mid: Vector2 = (a + b) * 0.5
	if pinch_distance > 1.0 and new_distance > 1.0:
		var factor: float = pinch_distance / new_distance
		_zoom_anchored(ortho_size * factor, pinch_midpoint, new_mid, true)
	pinch_distance = new_distance
	pinch_midpoint = new_mid

# Keeps the ground point that was under from_point under to_point after zooming.
func _zoom_anchored(new_size: float, from_point: Vector2, to_point: Vector2, allow_overshoot: bool) -> void:
	var before: Variant = _screen_to_ground(from_point)
	var low: float = min_ortho
	var high: float = max_ortho
	if allow_overshoot:
		low = min_ortho * OVERSHOOT_IN
		high = max_ortho * OVERSHOOT_OUT
	ortho_size = clampf(new_size, low, high)
	camera.size = ortho_size
	var after: Variant = _screen_to_ground(to_point)
	if before != null and after != null:
		var point_before: Vector3 = before
		var point_after: Vector3 = after
		var shift: Vector3 = point_before - point_after
		shift.y = 0.0
		target_position += shift
		_clamp_target()
		_apply_camera()

# The ground follows the finger: the point under the old finger position
# ends up under the new finger position.
func _drag_world(from_point: Vector2, to_point: Vector2) -> void:
	var from_ground: Variant = _screen_to_ground(from_point)
	var to_ground: Variant = _screen_to_ground(to_point)
	if from_ground == null or to_ground == null:
		return
	var point_from: Vector3 = from_ground
	var point_to: Vector3 = to_ground
	var shift: Vector3 = point_from - point_to
	shift.y = 0.0
	target_position += shift
	_clamp_target()
	_apply_camera()

	var now: int = Time.get_ticks_msec()
	var dt: float = float(now - last_drag_msec) / 1000.0
	if last_drag_msec > 0 and dt > 0.0005 and dt < 0.2:
		var speed_vector: Vector3 = shift / dt
		if speed_vector.length() > MAX_FLICK_SPEED:
			speed_vector = speed_vector.normalized() * MAX_FLICK_SPEED
		inertia_velocity = inertia_velocity.lerp(speed_vector, 0.35)
	last_drag_msec = now

func _screen_to_ground(screen_point: Vector2) -> Variant:
	if camera == null:
		return null
	var origin: Vector3 = camera.project_ray_origin(screen_point)
	var direction: Vector3 = camera.project_ray_normal(screen_point)
	return ground_plane.intersects_ray(origin, direction)

func _recalculate_limits(reset_zoom: bool) -> void:
	var size_px: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = maxf(size_px.x / maxf(size_px.y, 1.0), 0.5)
	var elev: float = deg_to_rad(ELEVATION_DEG)
	var diamond_half: float = (float(board_size) * 0.5 + border_cells) * sqrt(2.0)
	scenery_half = diamond_half + scenery_margin
	# Zoomed all the way out: screen height ~ the height of the whole field diamond.
	var fit_height: float = 2.0 * diamond_half * sin(elev) * 1.04
	var fit_width: float = 2.0 * diamond_half / aspect
	max_ortho = maxf(fit_height, fit_width)
	min_ortho = max_ortho * MIN_ZOOM_RATIO
	if reset_zoom:
		ortho_size = max_ortho
	else:
		ortho_size = clampf(ortho_size, min_ortho * OVERSHOOT_IN, max_ortho * OVERSHOOT_OUT)

func _clamp_target() -> void:
	var size_px: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = maxf(size_px.x / maxf(size_px.y, 1.0), 0.5)
	var elev: float = deg_to_rad(ELEVATION_DEG)
	var half_width: float = ortho_size * aspect * 0.5
	var half_height: float = ortho_size * 0.5 / maxf(sin(elev), 0.1)
	var limit_u: float = maxf(scenery_half - half_width, 0.0)
	var limit_v: float = maxf(scenery_half - half_height, 0.0)
	var offset: Vector3 = target_position - field_center
	var u: float = clampf(offset.dot(right_axis), -limit_u, limit_u)
	var v: float = clampf(offset.dot(forward_axis), -limit_v, limit_v)
	target_position = field_center + right_axis * u + forward_axis * v

func _apply_camera() -> void:
	if camera == null:
		return
	camera.size = ortho_size
	var elev: float = deg_to_rad(ELEVATION_DEG)
	var az: float = deg_to_rad(AZIMUTH_DEG)
	var direction := Vector3(
		cos(elev) * sin(az),
		sin(elev),
		cos(elev) * cos(az)
	).normalized()
	camera.global_position = target_position + direction * CAMERA_DISTANCE
	camera.look_at(target_position, Vector3.UP)

func _on_viewport_size_changed() -> void:
	_recalculate_limits(false)
	_clamp_target()
	_apply_camera()
