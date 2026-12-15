extends Node3D

@export var board_size: int = 24
@export var min_distance: float = 19.0
@export var max_distance: float = 42.0
@export var zoom_step: float = 1.12
@export var drag_sensitivity: float = 0.018

var target := Vector3.ZERO
var distance: float = 29.0
var camera: Camera3D
var mouse_dragging: bool = false
var last_mouse_position := Vector2.ZERO
var active_touches: Dictionary = {}
var last_pinch_distance: float = 0.0

func _ready() -> void:
	target = Vector3(board_size * 0.5, 0.0, board_size * 0.5)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 43.0
	camera.near = 0.1
	camera.far = 150.0
	camera.current = true
	add_child(camera)
	_update_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			mouse_dragging = event.pressed
			last_mouse_position = event.position
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.0 / zoom_step)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(zoom_step)
	elif event is InputEventMouseMotion and mouse_dragging:
		_pan(event.position - last_mouse_position)
		last_mouse_position = event.position
	elif event is InputEventScreenTouch:
		if event.pressed:
			active_touches[event.index] = event.position
		else:
			active_touches.erase(event.index)
			last_pinch_distance = 0.0
	elif event is InputEventScreenDrag:
		var previous: Vector2 = active_touches.get(event.index, event.position)
		active_touches[event.index] = event.position
		if active_touches.size() >= 2:
			var points: Array = active_touches.values()
			var new_distance: float = points[0].distance_to(points[1])
			if last_pinch_distance > 0.0:
				var ratio := last_pinch_distance / maxf(new_distance, 1.0)
				_zoom(clampf(ratio, 0.90, 1.10))
			last_pinch_distance = new_distance
		else:
			_pan(event.position - previous)

func _pan(screen_delta: Vector2) -> void:
	var forward := Vector3(camera.global_transform.basis.z.x, 0.0, camera.global_transform.basis.z.z).normalized()
	var right := Vector3(camera.global_transform.basis.x.x, 0.0, camera.global_transform.basis.x.z).normalized()
	var scale := distance * drag_sensitivity
	target += (-right * screen_delta.x + forward * screen_delta.y) * scale
	var limit := float(board_size) * 0.35
	target.x = clampf(target.x, -limit, board_size + limit)
	target.z = clampf(target.z, -limit, board_size + limit)
	_update_camera()

func _zoom(multiplier: float) -> void:
	distance = clampf(distance * multiplier, min_distance, max_distance)
	_update_camera()

func _update_camera() -> void:
	if camera == null:
		return
	var offset := Vector3(0.0, distance * 0.72, distance)
	camera.global_position = target + offset
	camera.look_at(target, Vector3.UP)
