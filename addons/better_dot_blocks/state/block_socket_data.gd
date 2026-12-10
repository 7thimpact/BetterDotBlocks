@tool
class_name BetterDotBlocksSocketData
extends RefCounted
## Inline socket embedded inside a Droplet-style block. It holds either editable text or,
## Scratch-style, a nested value block whose code replaces the text when serialized.

var socket_id: String = ""
var placeholder_text: String = ""
var current_text: String = ""
## Nullable: a socket without a nested block is a plain text socket.
var nested_block: BetterDotBlocksNode = null
## A dropdown socket's choices: option label -> the code it writes. Empty for a plain socket.
var option_expressions_by_label: Dictionary = {}


func _init(
	initial_socket_id: String = "",
	initial_placeholder_text: String = "",
	initial_current_text: String = ""
) -> void:
	socket_id = initial_socket_id
	placeholder_text = initial_placeholder_text
	current_text = initial_current_text


func has_nested_block() -> bool:
	return nested_block != null


func has_options() -> bool:
	return not option_expressions_by_label.is_empty()


## The label of the option whose code the socket holds, or "" when it holds custom code.
func find_selected_option_label() -> String:
	return find_option_label(option_expressions_by_label, current_text)


static func find_option_label(expressions_by_label: Dictionary, socket_text: String) -> String:
	var trimmed_text: String = socket_text.strip_edges()
	for option_label: String in expressions_by_label:
		if str(expressions_by_label[option_label]).strip_edges() == trimmed_text:
			return option_label
	return ""


## Fills a template-built socket with code read from a script. When that code leaves the socket
## empty, the template's sample value (such as "hello") stops showing as grey text, because in
## real code it would read as an argument that is not there. Descriptive hints stay.
func assign_code_text(code_text: String) -> void:
	var template_default_text: String = current_text
	current_text = code_text
	if code_text.strip_edges().is_empty() and placeholder_text == template_default_text:
		placeholder_text = ""


## Puts a value block into the socket; the text is cleared so stale text never resurfaces.
func nest_block(value_block: BetterDotBlocksNode) -> void:
	nested_block = value_block
	current_text = ""


## Empties the socket after its nested block is dragged out, leaving an editable text socket.
func clear_nested_block() -> void:
	nested_block = null
	current_text = ""


## Copies text only; the tree editor clones any nested block so it can assign fresh node ids.
func duplicate_socket() -> BetterDotBlocksSocketData:
	var copied_socket: BetterDotBlocksSocketData = BetterDotBlocksSocketData.new(socket_id, placeholder_text, current_text)
	copied_socket.option_expressions_by_label = option_expressions_by_label
	return copied_socket


## Options are shared with the template, never edited, so the dictionary is not copied.
func apply_template_options(template_format: BetterDotBlocksTemplate.TemplateFormat, socket_index: int) -> void:
	option_expressions_by_label = template_format.socket_option_sets_by_index.get(socket_index, {})
