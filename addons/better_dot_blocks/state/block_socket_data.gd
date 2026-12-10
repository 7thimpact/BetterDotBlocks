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
	return BetterDotBlocksSocketData.new(socket_id, placeholder_text, current_text)
