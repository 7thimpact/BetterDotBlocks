@tool
class_name BetterDotBlocksGdscriptParser
extends RefCounted
## Parses indentation-structured GDScript source code into BetterDotBlocksNode trees.

const TAB_WIDTH_COLUMNS: int = 4


class LogicalChunk extends RefCounted:
	var is_blank_line: bool = false
	var indentation_columns: int = 0
	var statement_text: String = ""


class IndentFrame extends RefCounted:
	var indentation_columns: int = 0
	var target_blocks: Array[BetterDotBlocksNode] = []
	## The block whose body this frame fills; empty at the top level.
	var owner_template_id: String = ""


class ParseResult extends RefCounted:
	var root_blocks: Array[BetterDotBlocksNode] = []
	var highest_node_id: int = 0


var _classifier: BetterDotBlocksGdscriptClassifier = BetterDotBlocksGdscriptClassifier.new()
var _structure_classifier: BetterDotBlocksStructureClassifier = BetterDotBlocksStructureClassifier.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()
var _socket_expander: BetterDotBlocksSocketExpander = BetterDotBlocksSocketExpander.new()
## Set per parse from the `extends` line, so preset blocks for the script's node type are preferred.
var _script_node_type: String = ""
var _extends_regex: RegEx = RegEx.create_from_string("(?m)^extends\\s+([A-Za-z_][A-Za-z0-9_]*)")


func parse_source(
	source_code: String,
	catalog: BetterDotBlocksPaletteCatalog,
	starting_node_id: int = 1
) -> ParseResult:
	var result: ParseResult = ParseResult.new()
	result.highest_node_id = starting_node_id - 1
	if source_code.is_empty():
		return result

	var extends_match: RegExMatch = _extends_regex.search(source_code)
	_script_node_type = extends_match.get_string(1) if extends_match != null else ""
	var logical_chunks: Array[LogicalChunk] = _collect_logical_chunks(source_code)
	_build_block_hierarchy(logical_chunks, catalog, result)
	_serializer.assign_line_numbers_only(result.root_blocks)
	return result


func _collect_logical_chunks(source_code: String) -> Array[LogicalChunk]:
	var normalized_source: String = source_code.replace("\r\n", "\n").replace("\r", "\n")
	var physical_lines: PackedStringArray = normalized_source.split("\n")
	var chunks: Array[LogicalChunk] = []
	var line_index: int = 0
	while line_index < physical_lines.size():
		var current_line: String = physical_lines[line_index]
		if current_line.strip_edges().is_empty():
			chunks.append(_create_blank_chunk())
			line_index += 1
			continue
		var consumed_count: int = _append_merged_chunk(physical_lines, line_index, chunks)
		line_index += consumed_count
	return chunks


func _create_blank_chunk() -> LogicalChunk:
	var blank_chunk: LogicalChunk = LogicalChunk.new()
	blank_chunk.is_blank_line = true
	return blank_chunk


func _append_merged_chunk(
	physical_lines: PackedStringArray,
	start_index: int,
	chunks: Array[LogicalChunk]
) -> int:
	var first_line: String = physical_lines[start_index]
	var chunk: LogicalChunk = LogicalChunk.new()
	chunk.indentation_columns = _measure_indentation_columns(first_line)
	var trimmed_first_line: String = _strip_leading_indentation(first_line)

	var accumulated_lines: PackedStringArray = PackedStringArray([trimmed_first_line])
	var bracket_balance: int = _measure_line_bracket_delta(trimmed_first_line)
	var has_backslash_continuation: bool = trimmed_first_line.ends_with("\\")
	var consumed_lines: int = 1

	while (bracket_balance > 0 or has_backslash_continuation) and (start_index + consumed_lines) < physical_lines.size():
		var continuation_line: String = physical_lines[start_index + consumed_lines]
		accumulated_lines.append(continuation_line)
		bracket_balance += _measure_line_bracket_delta(continuation_line)
		has_backslash_continuation = continuation_line.strip_edges().ends_with("\\")
		consumed_lines += 1

	chunk.statement_text = "\n".join(accumulated_lines)
	chunks.append(chunk)
	return consumed_lines


func _build_block_hierarchy(
	chunks: Array[LogicalChunk],
	catalog: BetterDotBlocksPaletteCatalog,
	result: ParseResult
) -> void:
	var root_frame: IndentFrame = IndentFrame.new()
	root_frame.indentation_columns = 0
	root_frame.target_blocks = result.root_blocks
	var frame_stack: Array[IndentFrame] = [root_frame]
	var pending_blank_count: int = 0

	for chunk_index in range(chunks.size()):
		var chunk: LogicalChunk = chunks[chunk_index]
		if chunk.is_blank_line:
			pending_blank_count += 1
			continue

		_unwind_frames_to_columns(frame_stack, chunk.indentation_columns)
		var active_target: Array[BetterDotBlocksNode] = frame_stack[frame_stack.size() - 1].target_blocks
		_flush_blank_lines(pending_blank_count, active_target, result)
		pending_blank_count = 0

		var has_indented_children: bool = _next_non_blank_is_more_indented(chunks, chunk_index, chunk.indentation_columns)
		result.highest_node_id += 1
		var code_and_comment: PackedStringArray = split_trailing_comment(chunk.statement_text)
		var block_node: BetterDotBlocksNode = null
		var is_inside_match: bool = frame_stack[frame_stack.size() - 1].owner_template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH
		if is_inside_match and has_indented_children and catalog != null:
			block_node = _structure_classifier.build_match_branch(result.highest_node_id, code_and_comment[0], catalog)
		if block_node == null:
			block_node = _build_preset_block(result, code_and_comment[0], has_indented_children, catalog)
		if block_node == null:
			block_node = _classifier.classify_statement(
				result.highest_node_id,
				code_and_comment[0],
				has_indented_children,
				catalog
			)
			result.highest_node_id = _socket_expander.expand_statement_sockets(block_node, result.highest_node_id)
		block_node.content.trailing_comment = code_and_comment[1]
		active_target.append(block_node)
		if block_node.structure.has_indent_body:
			_push_child_frame(frame_stack, chunk.indentation_columns, block_node)

	_flush_blank_lines(pending_blank_count, result.root_blocks, result)


## [code, comment]: `pass # note` becomes ["pass", " # note"]. Whole-line comments and lines
## spanning several physical lines (where a `#` may sit inside brackets) keep their text whole.
static func split_trailing_comment(statement_text: String) -> PackedStringArray:
	var whole_statement: PackedStringArray = [statement_text, ""]
	if statement_text.contains("\n") or statement_text.begins_with("#"):
		return whole_statement
	var active_quote: String = ""
	for character_index: int in range(statement_text.length()):
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(statement_text, character_index, active_quote)
		if not active_quote.is_empty() or statement_text[character_index] != "#":
			continue
		var code_text: String = statement_text.substr(0, character_index).strip_edges(false, true)
		if code_text.is_empty():
			return whole_statement
		return PackedStringArray([code_text, statement_text.substr(code_text.length())])
	return whole_statement


## Rebuilds the preset block that wrote this line, if any; its sockets get the line's values, and
## sockets outside quotes nest expressions like any other block.
func _build_preset_block(
	result: ParseResult,
	statement_text: String,
	has_indented_children: bool,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if catalog == null or statement_text.contains("\n") or statement_text.begins_with("#"):
		return null
	var preset_match: BetterDotBlocksPresetStatementMatcher.PresetMatch = catalog.match_preset_statement(
		statement_text, has_indented_children, _script_node_type
	)
	if preset_match == null:
		return null
	var block_node: BetterDotBlocksNode = BetterDotBlocksNode.create_from_template(result.highest_node_id, preset_match.template)
	var id_sequence: BetterDotBlocksExpressionParser.NodeIdSequence = (
		BetterDotBlocksExpressionParser.NodeIdSequence.new(result.highest_node_id)
	)
	var quoted_socket_indices: Array[int] = list_quoted_socket_indices(preset_match.template.format.code_pattern)
	for socket_index: int in preset_match.socket_texts.size():
		var socket_entry: BetterDotBlocksSocketData = block_node.content.sockets[socket_index]
		socket_entry.assign_code_text(preset_match.socket_texts[socket_index])
		# A chosen dropdown option stays a dropdown instead of turning into expression blocks.
		var is_chosen_option: bool = not socket_entry.find_selected_option_label().is_empty()
		if not quoted_socket_indices.has(socket_index) and not is_chosen_option:
			_socket_expander.nest_parsed_expression(socket_entry, id_sequence)
	result.highest_node_id = id_sequence.last_allocated_node_id
	return block_node


## Sockets written inside a string literal ("{0}") hold text, not expressions to turn into blocks.
static func list_quoted_socket_indices(code_pattern: String) -> Array[int]:
	var quoted_socket_indices: Array[int] = []
	var active_quote: String = ""
	for character_index: int in range(code_pattern.length()):
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(code_pattern, character_index, active_quote)
		if active_quote.is_empty() or code_pattern[character_index] != "{":
			continue
		var closing_index: int = code_pattern.find("}", character_index)
		var socket_text: String = code_pattern.substr(character_index + 1, closing_index - character_index - 1)
		if closing_index > 0 and socket_text.is_valid_int():
			quoted_socket_indices.append(int(socket_text))
	return quoted_socket_indices


func _unwind_frames_to_columns(frame_stack: Array[IndentFrame], current_columns: int) -> void:
	while frame_stack.size() > 1 and current_columns < frame_stack[frame_stack.size() - 1].indentation_columns:
		frame_stack.pop_back()


func _push_child_frame(
	frame_stack: Array[IndentFrame],
	parent_columns: int,
	compound_node: BetterDotBlocksNode
) -> void:
	var child_frame: IndentFrame = IndentFrame.new()
	child_frame.indentation_columns = parent_columns + 1
	child_frame.target_blocks = compound_node.structure.child_blocks
	child_frame.owner_template_id = compound_node.identity.template_id
	frame_stack.append(child_frame)


func _flush_blank_lines(
	blank_count: int,
	target_blocks: Array[BetterDotBlocksNode],
	result: ParseResult
) -> void:
	for _blank_offset in range(blank_count):
		result.highest_node_id += 1
		var blank_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
		blank_node.identity.node_id = result.highest_node_id
		blank_node.identity.template_id = BetterDotBlocksPaletteCatalog.TEMPLATE_BLANK_LINE
		blank_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_STRUCTURE
		blank_node.structure.is_blank_line = true
		target_blocks.append(blank_node)


func _next_non_blank_is_more_indented(
	chunks: Array[LogicalChunk],
	current_index: int,
	current_columns: int
) -> bool:
	for lookahead_index in range(current_index + 1, chunks.size()):
		var candidate_chunk: LogicalChunk = chunks[lookahead_index]
		if candidate_chunk.is_blank_line:
			continue
		return candidate_chunk.indentation_columns > current_columns
	return false


func _measure_indentation_columns(raw_line: String) -> int:
	var measured_columns: int = 0
	for character_index in range(raw_line.length()):
		var current_character: String = raw_line[character_index]
		if current_character == "\t":
			measured_columns += TAB_WIDTH_COLUMNS
			continue
		if current_character == " ":
			measured_columns += 1
			continue
		break
	return measured_columns


func _strip_leading_indentation(raw_line: String) -> String:
	var start_index: int = 0
	while start_index < raw_line.length() and (raw_line[start_index] == "\t" or raw_line[start_index] == " "):
		start_index += 1
	return raw_line.substr(start_index)


func _measure_line_bracket_delta(line_text: String) -> int:
	var delta: int = 0
	var active_quote: String = ""
	for character_index in range(line_text.length()):
		var current_character: String = line_text[character_index]
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(
			line_text,
			character_index,
			active_quote
		)
		if not active_quote.is_empty():
			continue
		if current_character == "#":
			break
		delta += BetterDotBlocksGdscriptClassifier._bracket_delta(current_character)
	return delta
