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
	var formatted_code: String = format_block_code(block_node) + block_node.content.trailing_comment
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


## Formats one block's code. Nested value blocks are formatted recursively in place of their socket.
static func format_block_code(block_node: BetterDotBlocksNode) -> String:
	var content: BetterDotBlocksNode.BlockNodeContent = block_node.content
	var pattern_parts: Array = split_code_pattern(content.code_pattern, content.sockets.size())
	var formatted_parts: PackedStringArray = PackedStringArray()
	for pattern_part: Variant in pattern_parts:
		if typeof(pattern_part) == TYPE_INT:
			formatted_parts.append(format_socket_code(content.sockets[int(pattern_part)]))
			continue
		formatted_parts.append(str(pattern_part))
	return "".join(formatted_parts)


static func format_socket_code(socket_entry: BetterDotBlocksSocketData) -> String:
	if socket_entry.has_nested_block():
		return format_block_code(socket_entry.nested_block)
	return socket_entry.current_text


## Splits a code pattern into literal Strings and int socket indices in one pass, so socket
## text that happens to contain "{1}" is never substituted a second time.
static func split_code_pattern(code_pattern: String, socket_count: int) -> Array:
	var pattern_parts: Array = []
	var literal_start_index: int = 0
	var scan_index: int = code_pattern.find("{")
	while scan_index >= 0:
		var token_length: int = _measure_socket_token_length(code_pattern, scan_index, socket_count)
		if token_length <= 0:
			scan_index = code_pattern.find("{", scan_index + 1)
			continue
		pattern_parts.append(code_pattern.substr(literal_start_index, scan_index - literal_start_index))
		pattern_parts.append(code_pattern.substr(scan_index + 1, token_length - 2).to_int())
		literal_start_index = scan_index + token_length
		scan_index = code_pattern.find("{", literal_start_index)
	pattern_parts.append(code_pattern.substr(literal_start_index))
	return pattern_parts


## Length of a "{N}" token at token_start_index, or 0 when the brace is literal text.
static func _measure_socket_token_length(
	code_pattern: String,
	token_start_index: int,
	socket_count: int
) -> int:
	var closing_index: int = code_pattern.find("}", token_start_index)
	if closing_index <= token_start_index + 1:
		return 0
	var digits_text: String = code_pattern.substr(token_start_index + 1, closing_index - token_start_index - 1)
	if not digits_text.is_valid_int() or digits_text.begins_with("-") or digits_text.begins_with("+"):
		return 0
	if digits_text.to_int() >= socket_count:
		return 0
	return closing_index - token_start_index + 1
