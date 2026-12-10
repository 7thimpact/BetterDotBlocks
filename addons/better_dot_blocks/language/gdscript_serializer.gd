@tool
class_name BetterDotBlocksGdscriptSerializer
extends RefCounted
## Serializes BetterDotBlocksNode trees into tab-indented GDScript and updates line numbers.

const INDENTATION_UNIT: String = "\t"
const FALLBACK_EMPTY_BODY_STATEMENT: String = "pass"


## Indentation for one body while writing: its depth, the whitespace in front of its lines, and
## the unit new bodies inside it use.
class BodyIndentation extends RefCounted:
	var depth: int = 0
	var prefix: String = ""
	var unit: String = INDENTATION_UNIT

	func enter_body(compound_structure: BetterDotBlocksNode.BlockNodeStructure) -> BodyIndentation:
		var child_indentation: BodyIndentation = BodyIndentation.new()
		child_indentation.depth = depth + 1
		var body_step: String = compound_structure.body_indentation
		child_indentation.prefix = prefix + (body_step if not body_step.is_empty() else unit)
		child_indentation.unit = unit
		return child_indentation


func serialize_blocks(root_blocks: Array[BetterDotBlocksNode]) -> String:
	var output_lines: PackedStringArray = PackedStringArray()
	_append_block_sequence(root_blocks, _create_root_indentation(root_blocks), output_lines)
	return "\n".join(output_lines)


func assign_line_numbers_only(root_blocks: Array[BetterDotBlocksNode]) -> int:
	var output_lines: PackedStringArray = PackedStringArray()
	_append_block_sequence(root_blocks, _create_root_indentation(root_blocks), output_lines)
	return maxi(1, output_lines.size())


func _create_root_indentation(root_blocks: Array[BetterDotBlocksNode]) -> BodyIndentation:
	var root_indentation: BodyIndentation = BodyIndentation.new()
	root_indentation.unit = detect_indentation_unit(root_blocks)
	return root_indentation


## The script's own indentation step (a tab, or so many spaces), so new blocks match it and Godot
## never sees tabs and spaces mixed. The most common step wins; scripts without one use a tab.
static func detect_indentation_unit(root_blocks: Array[BetterDotBlocksNode]) -> String:
	var step_counts_by_step: Dictionary = {}
	_count_body_steps(root_blocks, step_counts_by_step)
	var best_step: String = INDENTATION_UNIT
	var best_count: int = 0
	for body_step: String in step_counts_by_step:
		if int(step_counts_by_step[body_step]) > best_count:
			best_step = body_step
			best_count = int(step_counts_by_step[body_step])
	return best_step


static func _count_body_steps(blocks: Array[BetterDotBlocksNode], step_counts_by_step: Dictionary) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		var body_step: String = block_node.structure.body_indentation
		if not body_step.is_empty():
			step_counts_by_step[body_step] = int(step_counts_by_step.get(body_step, 0)) + 1
		_count_body_steps(block_node.structure.child_blocks, step_counts_by_step)


## Blocks parsed from text that is not this script (a paste, a preset's expansion) drop the
## whitespace they were read with, so they are written with the script's own indentation.
static func forget_source_whitespace(blocks: Array[BetterDotBlocksNode]) -> void:
	for block_node: BetterDotBlocksNode in blocks:
		block_node.structure.body_indentation = ""
		block_node.structure.source_indentation = ""
		block_node.structure.source_depth = -1
		forget_source_whitespace(block_node.structure.child_blocks)


func _append_block_sequence(
	blocks: Array[BetterDotBlocksNode],
	indentation: BodyIndentation,
	output_lines: PackedStringArray
) -> void:
	for block_node in blocks:
		_append_single_block(block_node, indentation, output_lines)


func _append_single_block(
	block_node: BetterDotBlocksNode,
	indentation: BodyIndentation,
	output_lines: PackedStringArray
) -> void:
	var structure: BetterDotBlocksNode.BlockNodeStructure = block_node.structure
	var kept_whitespace: String = structure.source_indentation if structure.source_depth == indentation.depth else ""
	if structure.is_blank_line:
		output_lines.append(kept_whitespace)
		structure.line_number = output_lines.size()
		return

	var indentation_prefix: String = indentation.prefix
	if structure.source_depth == indentation.depth:
		indentation_prefix = kept_whitespace
	var formatted_code: String = format_block_code(block_node) + block_node.content.trailing_comment
	_append_code_lines_with_number(formatted_code, indentation_prefix, structure, output_lines)

	if not structure.has_indent_body:
		return
	_append_compound_body(structure, indentation.enter_body(structure), output_lines)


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
	child_indentation: BodyIndentation,
	output_lines: PackedStringArray
) -> void:
	if not _has_executable_child(structure.child_blocks):
		output_lines.append(child_indentation.prefix + FALLBACK_EMPTY_BODY_STATEMENT)
		return
	_append_block_sequence(structure.child_blocks, child_indentation, output_lines)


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
