@tool
class_name BetterDotBlocksSocketOptionPicker
extends HBoxContainer
## A dropdown socket, Scratch-style: shows the chosen option's label (`mouse-pointer ▾`) instead of
## the code it writes. Choosing "Type a value…" reveals the socket's text field for custom code,
## which also stays the drop target for value blocks.

signal option_chosen(option_expression: String)

const DROPDOWN_ARROW_TEXT: String = "▾"
const CUSTOM_VALUE_LABEL: String = "Type a value…"
const CUSTOM_VALUE_ITEM_ID: int = -1

var _socket_text_field: LineEdit = null
var _choice_button: Button = null
var _options_popup: PopupMenu = null
var _option_expressions_by_label: Dictionary = {}


## The text field is the socket's normal LineEdit; the picker only hides it while an option is shown.
func configure(socket_text_field: LineEdit, option_expressions_by_label: Dictionary, is_interactive: bool) -> void:
	_socket_text_field = socket_text_field
	_option_expressions_by_label = option_expressions_by_label
	add_theme_constant_override("separation", 0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(socket_text_field)
	_choice_button = _create_choice_button(socket_text_field, is_interactive)
	add_child(_choice_button)
	refresh_display()


func get_choice_button() -> Button:
	return _choice_button


## Shows the option label when the socket holds an option's code, otherwise the text field.
func refresh_display() -> void:
	var selected_label: String = BetterDotBlocksSocketData.find_option_label(
		_option_expressions_by_label, _socket_text_field.text
	)
	_socket_text_field.visible = selected_label.is_empty()
	_choice_button.text = DROPDOWN_ARROW_TEXT if selected_label.is_empty() else selected_label + " " + DROPDOWN_ARROW_TEXT


func choose_option(option_label: String) -> void:
	if not _option_expressions_by_label.has(option_label):
		return
	var option_expression: String = str(_option_expressions_by_label[option_label])
	_socket_text_field.text = option_expression
	refresh_display()
	option_chosen.emit(option_expression)


## Reveals the text field with the option's code in it, so it can be edited from there.
func reveal_text_field() -> void:
	_socket_text_field.visible = true
	_choice_button.text = DROPDOWN_ARROW_TEXT
	if not _socket_text_field.is_inside_tree():
		return
	_socket_text_field.grab_focus()
	_socket_text_field.select_all()


func _create_choice_button(socket_text_field: LineEdit, is_interactive: bool) -> Button:
	var choice_button: Button = Button.new()
	choice_button.focus_mode = Control.FOCUS_NONE
	choice_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	choice_button.add_theme_font_override("font", socket_text_field.get_theme_font("font"))
	choice_button.add_theme_font_size_override("font_size", socket_text_field.get_theme_font_size("font_size"))
	var text_color: Color = socket_text_field.get_theme_color("font_color")
	for color_property: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		choice_button.add_theme_color_override(color_property, text_color)
	var socket_style: StyleBox = socket_text_field.get_theme_stylebox("normal")
	for style_property: String in ["normal", "hover", "pressed", "focus"]:
		choice_button.add_theme_stylebox_override(style_property, socket_style)
	if not is_interactive:
		choice_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return choice_button
	choice_button.mouse_filter = Control.MOUSE_FILTER_STOP
	choice_button.pressed.connect(_open_options_popup)
	return choice_button


func _open_options_popup() -> void:
	if _options_popup == null:
		_options_popup = PopupMenu.new()
		_options_popup.id_pressed.connect(_handle_option_id_pressed)
		add_child(_options_popup)
	_options_popup.clear()
	var selected_label: String = BetterDotBlocksSocketData.find_option_label(
		_option_expressions_by_label, _socket_text_field.text
	)
	var option_labels: Array = _option_expressions_by_label.keys()
	for option_index: int in option_labels.size():
		_options_popup.add_radio_check_item(str(option_labels[option_index]), option_index)
		_options_popup.set_item_checked(option_index, option_labels[option_index] == selected_label)
	if not selected_label.is_empty():
		_options_popup.add_separator()
		_options_popup.add_item(CUSTOM_VALUE_LABEL, CUSTOM_VALUE_ITEM_ID)
	_options_popup.position = Vector2i(_choice_button.get_screen_position() + Vector2(0.0, _choice_button.size.y))
	_options_popup.popup()


func _handle_option_id_pressed(item_id: int) -> void:
	if item_id == CUSTOM_VALUE_ITEM_ID:
		reveal_text_field()
		return
	choose_option(str(_option_expressions_by_label.keys()[item_id]))
