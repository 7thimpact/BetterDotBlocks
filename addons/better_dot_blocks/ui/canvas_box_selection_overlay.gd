@tool
class_name BetterDotBlocksBoxSelectionOverlay
extends Control
## Draws the rubber-band box dragged over empty canvas space and reports the box on release.

signal box_selection_finished(selection_rect_global: Rect2, is_additive: bool)
## A press and release on empty space without dragging out a box.
signal empty_space_clicked(is_additive: bool)

## Smaller drags count as a click, so a shaky click on empty space still clears the selection.
const MINIMUM_BOX_EXTENT_PIXELS: float = 6.0
const BOX_FILL_ALPHA_FRACTION: float = 0.12
const BOX_OUTLINE_WIDTH_PIXELS: float = 1.0
const BOX_Z_INDEX: int = 2

var _is_dragging_box: bool = false
var _is_additive: bool = false
var _start_global_pixels: Vector2 = Vector2.ZERO
var _current_global_pixels: Vector2 = Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = BOX_Z_INDEX
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Fed the mouse events that reach empty canvas space; returns true when the event was used.
func handle_background_mouse_event(input_event: InputEvent, global_point_pixels: Vector2) -> bool:
	if input_event is InputEventMouseButton:
		return _handle_mouse_button(input_event as InputEventMouseButton, global_point_pixels)
	if input_event is InputEventMouseMotion and _is_dragging_box:
		_current_global_pixels = global_point_pixels
		queue_redraw()
		return true
	return false


func _handle_mouse_button(mouse_button_event: InputEventMouseButton, global_point_pixels: Vector2) -> bool:
	if mouse_button_event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if mouse_button_event.pressed:
		_is_dragging_box = true
		_is_additive = BetterDotBlocksBlockWidget.is_selection_toggle_modifier_held(mouse_button_event)
		_start_global_pixels = global_point_pixels
		_current_global_pixels = global_point_pixels
		return true
	if not _is_dragging_box:
		return false
	_is_dragging_box = false
	_current_global_pixels = global_point_pixels
	queue_redraw()
	var selection_rect_global: Rect2 = get_selection_rect_global()
	if maxf(selection_rect_global.size.x, selection_rect_global.size.y) < MINIMUM_BOX_EXTENT_PIXELS:
		empty_space_clicked.emit(_is_additive)
		return true
	box_selection_finished.emit(selection_rect_global, _is_additive)
	return true


func get_selection_rect_global() -> Rect2:
	return Rect2(_start_global_pixels, Vector2.ZERO).expand(_current_global_pixels)


func is_dragging_box() -> bool:
	return _is_dragging_box


func _draw() -> void:
	if not _is_dragging_box:
		return
	var local_rect: Rect2 = get_selection_rect_global()
	local_rect.position -= global_position
	var outline_color: Color = BetterDotBlocksPaletteTheme.ACTIVE_CONTAINER_HIGHLIGHT_COLOR
	var fill_color: Color = Color(outline_color, BOX_FILL_ALPHA_FRACTION)
	draw_rect(local_rect, fill_color, true)
	draw_rect(local_rect, outline_color, false, BOX_OUTLINE_WIDTH_PIXELS)
