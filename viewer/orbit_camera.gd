class_name OrbitCamera
extends Camera3D
## Drag to orbit, right-drag or shift-drag to pan, wheel to zoom.

var target := Vector3.ZERO
var distance := 4.0
var yaw := 0.7
var pitch := -0.35


func _ready() -> void:
	_apply()


func frame(box: AABB) -> void:
	target = box.get_center()
	# Fit the bounding sphere inside the vertical field of view, with a margin.
	var radius: float = max(box.size.length() / 2.0, 0.001)
	distance = radius / sin(deg_to_rad(fov) / 2.0)
	near = distance / 1000.0
	far = distance * 100.0
	_apply()
	# The sphere fit is safe but loose for long, thin builds: close in while every
	# corner of the box stays on screen, then leave a margin.
	var corners: Array[Vector3] = []
	for i in 8:
		corners.append(box.get_endpoint(i))
	for step in 40:
		distance *= 0.95
		_apply()
		if not corners.all(func(c: Vector3) -> bool: return is_position_in_frustum(c)):
			distance /= 0.95
			break
	distance *= 1.08
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		var pan := m.button_mask & MOUSE_BUTTON_MASK_RIGHT or (
			m.button_mask & MOUSE_BUTTON_MASK_LEFT and m.shift_pressed)
		if pan:
			var s := distance * 0.002
			target += (-global_basis.x * m.relative.x + global_basis.y * m.relative.y) * s
		elif m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			yaw -= m.relative.x * 0.01
			pitch = clamp(pitch - m.relative.y * 0.01, -1.55, 1.55)
		else:
			return
		_apply()
	elif event is InputEventMouseButton and event.pressed:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance *= 0.9
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= 1.1
		else:
			return
		_apply()


func _apply() -> void:
	var dir := Vector3(cos(pitch) * sin(yaw), -sin(pitch), cos(pitch) * cos(yaw))
	global_position = target + dir * distance
	look_at(target)
