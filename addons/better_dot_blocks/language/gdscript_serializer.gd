@tool
class_name BetterDotBlocksGdscriptSerializer
extends RefCounted
## Serializes BetterDotBlocksNode trees into tab-indented GDScript and updates line numbers.

const INDENTATION_UNIT: String = "\t"
const FALLBACK_EMPTY_BODY_STATEMENT: String = "pass"


func serialize_blocks(root_blocks: Array[BetterDotBlocksNode]) -> String:
	var output_lines: PackedStringArray = PackedStringArray()
	_append_block_sequence(root_blocks, 0, output_lines)
	return "\n".join(output_lines)


func assign_line_numbers_only(root_blocks: Array[BetterDotBlocksNode]) -> int:
	var output_lines: PackedStringArray = PackedStringArray()
	_append_block_sequence(root_blocks, 0, output_lines)
	return maxi(1, output_lines.size())


func _append_block_sequence(
	blocks: Array[BetterDotBlocksNode],
	indentation_depth: int,
	output_lines: PackedStringArray
) -> void:
	for block_node in blocks:
		_append_single_block(block_node, indentation_depth, output_lines)


func _append_single_block(
	block_node: BetterDotBlocksNode,
	indentation_depth: int,
	output_lines: PackedStringArray
) -> void:
	var structure: BetterDotBlocksNode.BlockNodeStructure = block_node.structure
	if structure.is_blank_line:
		output_lines.append("")
		structure.line_number = output_lines.size()
		return

	var indentation_prefix: String = INDENTATION_UNIT.repeat(indentation_depth)
	var formatted_code: String = format_block_code(block_node)
	_append_code_lines_with_number(formatted_code, indentation_prefix, structure, output_lines)

	if not structure.has_indent_body:
		return
	_append_compound_body(structure, indentation_depth + 1, output_lines)


func _append_code_lines_with_number(
	formatted_code: String,
	indentation_prefix: String,
	structure: BetterDotBlocksNode.BlockNodeStructure,
	output_lines: PackedStringArray
) -> void:
	var raw_sublines: PackedStringArray = formatted_code.split("\n")
	var first_line_recorded: bool = false
	for subline_index in range(raw_sublines.size()):
		var subline_text: String = raw_sublines[subline_index]
		var prefixed_line: String = indentation_prefix + subline_text if subline_index == 0 else subline_text
		output_lines.append(prefixed_line)
		if not first_line_recorded:
			structure.line_number = output_lines.size()
			first_line_recorded = true


func _append_compound_body(
	structure: BetterDotBlocksNode.BlockNodeStructure,
	child_indentation_depth: int,
	output_lines: PackedStringArray
) -> void:
	if not _has_executable_child(structure.child_blocks):
		output_lines.append(INDENTATION_UNIT.repeat(child_indentation_depth) + FALLBACK_EMPTY_BODY_STATEMENT)
		return
	_append_block_sequence(structure.child_blocks, child_indentation_depth, output_lines)


func _has_executable_child(child_blocks: Array[BetterDotBlocksNode]) -> bool:
	for child_node in child_blocks:
		if not child_node.structure.is_blank_line:
			return true
	return false


static func format_block_code(block_node: BetterDotBlocksNode) -> String:
	var content: BetterDotBlocksNode.BlockNodeContent = block_node.content
	var formatted_result: String = content.code_pattern
	var sockets: Array[BetterDotBlocksSocketData] = content.sockets
	for socket_index in range(sockets.size()):
		var socket_entry: BetterDotBlocksSocketData = sockets[socket_index]
		var token_placeholder: String = "{" + str(socket_index) + "}"
		formatted_result = formatted_result.replace(token_placeholder, socket_entry.current_text)
	return formatted_result
