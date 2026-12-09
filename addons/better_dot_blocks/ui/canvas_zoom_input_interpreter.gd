@tool
class_name BetterDotBlocksZoomInputInterpreter
extends RefCounted
## Turns mouse wheel, trackpad gesture, and keyboard events into canvas zoom requests.
##
## Accepts Ctrl on every platform plus Cmd on macOS, because macOS users reach for either key
## and Godot's is_command_or_control_pressed() only reports Cmd there. Trackpads send small
## fractional gesture deltas, so they are accumulated until they add up to whole zoom steps.

enum RequestKind {
	NONE = 0,
	STEP = 1,
	RESET = 2,
}

const DEFAULT_WHEEL_FACTOR: float = 1.0
## One zoom step for every 10% of pinch growth, matching the 10% ZOOM_STEP_FRACTION.
const PINCH_STEPS_PER_FACTOR_UNIT: float = 10.0
const PAN_GESTURE_STEPS_PER_DELTA_UNIT: float = 0.5


class ZoomRequest extends RefCounted:
	var kind: int = RequestKind.NONE
	var step_count: int = 0

	func is_zoom_request() -> bool:
		return kind != RequestKind.NONE


var _pending_fractional_steps: float = 0.0


static func is_zoom_modifier_pressed(modifier_event: InputEventWithModifiers) -> bool:
	if modifier_event == null:
		return false
	return modifier_event.ctrl_pressed or modifier_event.meta_pressed


func interpret_input_event(input_event: InputEvent) -> ZoomRequest:
	if input_event is InputEventMouseButton:
		return _interpret_wheel_event(input_event as InputEventMouseButton)
	if input_event is InputEventMagnifyGesture:
		return _interpret_pinch_gesture(input_event as InputEventMagnifyGesture)
	if input_event is InputEventPanGesture:
		return _interpret_pan_gesture(input_event as InputEventPanGesture)
	if input_event is InputEventKey:
		return _interpret_key_event(input_event as InputEventKey)
	return ZoomRequest.new()


func _interpret_wheel_event(wheel_event: InputEventMouseButton) -> ZoomRequest:
	if not wheel_event.pressed or not is_zoom_modifier_pressed(wheel_event):
		return ZoomRequest.new()
	var wheel_factor: float = wheel_event.factor
	if wheel_factor <= 0.0:
		wheel_factor = DEFAULT_WHEEL_FACTOR
	if wheel_event.button_index == MOUSE_BUTTON_WHEEL_UP:
		return _accumulate_fractional_steps(wheel_factor)
	if wheel_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		return _accumulate_fractional_steps(-wheel_factor)
	return ZoomRequest.new()


func _interpret_pinch_gesture(pinch_event: InputEventMagnifyGesture) -> ZoomRequest:
	var pinch_growth_fraction: float = pinch_event.factor - 1.0
	return _accumulate_fractional_steps(pinch_growth_fraction * PINCH_STEPS_PER_FACTOR_UNIT)


func _interpret_pan_gesture(pan_event: InputEventPanGesture) -> ZoomRequest:
	if not is_zoom_modifier_pressed(pan_event):
		return ZoomRequest.new()
	# Scrolling up (negative delta) zooms in, matching the wheel direction.
	return _accumulate_fractional_steps(-pan_event.delta.y * PAN_GESTURE_STEPS_PER_DELTA_UNIT)


func _interpret_key_event(key_event: InputEventKey) -> ZoomRequest:
	var request: ZoomRequest = ZoomRequest.new()
	if not key_event.pressed or not is_zoom_modifier_pressed(key_event):
		return request
	var pressed_keycode: Key = key_event.physical_keycode
	if pressed_keycode == KEY_NONE:
		pressed_keycode = key_event.keycode
	if pressed_keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		request.kind = RequestKind.STEP
		request.step_count = 1
		return request
	if pressed_keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		request.kind = RequestKind.STEP
		request.step_count = -1
		return request
	if pressed_keycode in [KEY_0, KEY_KP_0]:
		request.kind = RequestKind.RESET
	return request


func _accumulate_fractional_steps(added_steps: float) -> ZoomRequest:
	var request: ZoomRequest = ZoomRequest.new()
	# A gesture that reverses direction should not have to unwind leftovers first.
	if signf(added_steps) != signf(_pending_fractional_steps):
		_pending_fractional_steps = 0.0
	_pending_fractional_steps += added_steps
	var whole_steps: int = int(_pending_fractional_steps)
	# Even a tiny wheel notch counts as a zoom gesture, so the scroll area must not also scroll.
	request.kind = RequestKind.STEP
	if whole_steps == 0:
		return request
	_pending_fractional_steps -= float(whole_steps)
	request.step_count = whole_steps
	return request
