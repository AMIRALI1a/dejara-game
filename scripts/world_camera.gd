extends Node3D

# Fixed isometric strategy-game camera.
@export var board_size: int = 24
@export var world_margin: float = 7.0
@export var min_distance: float = 19.0
@export var max_distance: float = 43.0
@export var start_distance: float = 40.0
@export var zoom_sensitivity: float = 0.008
@export var drag_sensitivity: float = 0.010
@export var smooth_speed: float = 10.0
@export var far_lock_distance: float = 37.0

var target := Vector3.ZERO
var desired_target := Vector3.ZERO
var distance: float = 40.0
var desired_distance: float = 40.0
var camera: Camera3D
var mouse_dragging := false
var last_mouse_position := Vector2.ZERO
var active_touches: Dictionary = {}
var last_pinch_distance := 0.0

const CAMERA_ELEVATION_HEIGHT := 1.05
const CAMERA_DIAGONAL_OFFSET := 0.72
const CAMERA_FOV := 39.0

func _ready() -> void:
	target = Vector3(board_size * 0.5, 0.0, board_size * 0.5)
	desired_target = target
	distance = start_distance
	desired_distance = start_distance

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = CAMERA_FOV
	camera.near = 0.1
	camera.far = 180.0
	camera.current = true
	add_child(camera)
	_update_camera()

func _process(delta: float) -> void:
	var weight := 1.0 - exp(-smooth_speed * delta)
	distance = lerpf(distance, desired_distance, weight)
	target = target.lerp(desired_target, weight)
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			mouse_dragging = event.pressed
			last_mouse_position = event.position
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-0.12)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(0.12)
	elif event is InputEventMouseMotion and mouse_dragging:
		_pan(event.position - last_mouse_position)
		last_mouse_position = event.position
	elif event is InputEventScreenTouch:
		if event.pressed:
			active_touches[event.index] = event.position
			last_pinch_distance = 0.0
		else:
			active_touches.erase(event.index)
			last_pinch_distance = 0.0
	elif event is InputEventScreenDrag:
		var previous: Vector2 = active_touches.get(event.index, event.position)
		active_touches[event.index] = event.position
		if active_touches.size() >= 2:
			var points: Array = active_touches.values()
			var pinch_distance: float = points[0].distance_to(points[1])
			if last_pinch_distance > 0.0:
				var change := pinch_distance - last_pinch_distance
				_zoom(-change * zoom_sensitivity * 0.15)
			last_pinch_distance = pinch_distance
		else:
			_pan(event.position - previous)

func _zoom(amount: float) -> void:
	desired_distance = clampf(desired_distance + amount * desired_distance, min_distance, max_distance)
	_apply_bounds()

func _pan(screen_delta: Vector2) -> void:
	# At maximum zoom-out the whole settlement is visible and the camera is locked.
	if desired_distance >= far_lock_distance:
		desired_target = Vector3(board_size * 0.5, 0.0, board_size * 0.5)
		return

	var right := Vector3(camera.global_transform.basis.x.x, 0.0, camera.global_transform.basis.x.z).normalized()
	var back := Vector3(camera.global_transform.basis.z.x, 0.0, camera.global_transform.basis.z.z).normalized()
	var world_per_pixel := desired_distance * drag_sensitivity
	desired_target += (-right * screen_delta.x + back * screen_delta.y) * world_per_pixel
	_apply_bounds()

func _apply_bounds() -> void:
	var center := Vector3(board_size * 0.5, 0.0, board_size * 0.5)
	if desired_distance >= far_lock_distance:
		desired_target = center
		return

	# Keep the camera's ground footprint inside the scenic island.
	var horizontal_half_view := desired_distance * 0.43
	var vertical_half_view := desired_distance * 0.56
	var margin := world_margin - 1.2
	var low := -margin + horizontal_half_view * 0.35
	var high := board_size + margin - horizontal_half_view * 0.35
	var depth_low := -margin + vertical_half_view * 0.32
	var depth_high := board_size + margin - vertical_half_view * 0.32
	desired_target.x = clampf(desired_target.x, low, high)
	desired_target.z = clampf(desired_target.z, depth_low, depth_high)

func _update_camera() -> void:
	if camera == null:
		return
	var offset := Vector3(distance * CAMERA_DIAGONAL_OFFSET, distance * CAMERA_ELEVATION_HEIGHT, distance * CAMERA_DIAGONAL_OFFSET)
	camera.position = target + offset
	camera.look_at(target, Vector3.UP)
