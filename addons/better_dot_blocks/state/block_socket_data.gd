@tool
class_name BetterDotBlocksSocketData
extends RefCounted
## Editable inline text socket embedded inside a Droplet-style block.

var socket_id: String = ""
var placeholder_text: String = ""
var current_text: String = ""


func _init(
	initial_socket_id: String = "",
	initial_placeholder_text: String = "",
	initial_current_text: String = ""
) -> void:
	socket_id = initial_socket_id
	placeholder_text = initial_placeholder_text
	current_text = initial_current_text


func duplicate_socket() -> BetterDotBlocksSocketData:
	return BetterDotBlocksSocketData.new(socket_id, placeholder_text, current_text)
