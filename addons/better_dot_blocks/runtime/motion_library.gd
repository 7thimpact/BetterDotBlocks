@tool
class_name BetterDotBlocksMotionLibrary
extends RefCounted
## Static motion helpers supporting Scratch and PenguinMod Motion preset blocks.

const DEFAULT_MOUSE_RAY_DISTANCE_UNITS: float = 10.0


## 3D stand-in for Scratch's "mouse-pointer" target: the point a fixed distance along the
## active camera's ray under the mouse. Falls back to the viewer's own position without a camera.
static func get_mouse_position_3d(
	viewer: Node3D,
	ray_distance_units: float = DEFAULT_MOUSE_RAY_DISTANCE_UNITS
) -> Vector3:
	var viewport: Viewport = viewer.get_viewport()
	var camera: Camera3D = viewport.get_camera_3d()
	if camera == null:
		return viewer.position
	var mouse_position_pixels: Vector2 = viewport.get_mouse_position()
	var ray_origin: Vector3 = camera.project_ray_origin(mouse_position_pixels)
	var ray_direction: Vector3 = camera.project_ray_normal(mouse_position_pixels)
	return ray_origin + (ray_direction * ray_distance_units)
