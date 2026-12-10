@tool
class_name BetterDotBlocksGdscriptParser
extends RefCounted
## Parses indentation-structured GDScript source code into BetterDotBlocksNode trees.

const TAB_WIDTH_COLUMNS: int = 4


const TRIPLE_QUOTE_DELIMITERS: Array[String] = ['"""', "'''"]
const COMMENT_PREFIX: String = "#"
## Private-use character standing in for line breaks while a multi-line statement is classified.
const LINE_BREAK_STAND_IN: String = "\uE000"
## Comments inside a multi-line statement are each held by one private-use character from here
## up, so a quote or bracket in the comment's prose cannot confuse the classifier.
const FIRST_COMMENT_STAND_IN_CODE_POINT: int = 0xE100
const LAST_STAND_IN_CODE_POINT: int = 0xE8FF
const STATEMENT_TERMINATOR: String = ";"
## Never equal to real leading whitespace, so lines compared against it keep their own.
const UNMATCHABLE_WHITESPACE: String = "\n"


class LogicalChunk extends RefCounted:
	var is_blank_line: bool = false
	var indentation_columns: int = 0
	var statement_text: String = ""
	## The line's exact leading whitespace (for a blank line, the whole line).
	var leading_whitespace: String = ""

	func is_comment() -> bool:
		return not is_blank_line and statement_text.begins_with(COMMENT_PREFIX)


class IndentFrame extends RefCounted:
	var indentation_columns: int = 0
	var target_blocks: Array[BetterDotBlocksNode] = []
	## The block whose body this frame fills; empty at the top level.
	var owner_template_id: String = ""
	## Nullable: the block whose body this frame fills (null at the top level).
	var owner_node: BetterDotBlocksNode = null
	var owner_leading_whitespace: String = ""
	var has_recorded_body_indentation: bool = false
	## The whitespace this body's lines are written with; a line that differs keeps its own.
	var expected_leading_whitespace: String = ""


class LineScan extends RefCounted:
	var bracket_delta: int = 0
	var open_triple_quote: String = ""
	## The line's code (before any comment) ends in `\`, joining the next line to it.
	var has_backslash_continuation: bool = false


class ParseResult extends RefCounted:
	var root_blocks: Array[BetterDotBlocksNode] = []
	var highest_node_id: int = 0


var _classifier: BetterDotBlocksGdscriptClassifier = BetterDotBlocksGdscriptClassifier.new()
var _structure_classifier: BetterDotBlocksStructureClassifier = BetterDotBlocksStructureClassifier.new()
var _serializer: BetterDotBlocksGdscriptSerializer = BetterDotBlocksGdscriptSerializer.new()
var _socket_expander: BetterDotBlocksSocketExpander = BetterDotBlocksSocketExpander.new()
## Set per parse from the `extends` line, so preset blocks for the script's node type are preferred.
var _script_node_type: String = ""
var _extends_regex: RegEx = RegEx.create_from_string("(?m)^extends\\s+([\\p{L}_][\\p{L}\\p{N}_]*)")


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
			var blank_chunk: LogicalChunk = _create_blank_chunk()
			blank_chunk.leading_whitespace = current_line
			chunks.append(blank_chunk)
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
	chunk.leading_whitespace = first_line.substr(0, first_line.length() - trimmed_first_line.length())

	var accumulated_lines: PackedStringArray = PackedStringArray([trimmed_first_line])
	var line_scan: LineScan = scan_line(trimmed_first_line, "")
	var bracket_balance: int = line_scan.bracket_delta
	var has_backslash_continuation: bool = line_scan.has_backslash_continuation
	var consumed_lines: int = 1

	# A triple-quoted string may hold blank or unindented lines; they belong to the statement.
	while (
		(bracket_balance > 0 or has_backslash_continuation or not line_scan.open_triple_quote.is_empty())
		and (start_index + consumed_lines) < physical_lines.size()
	):
		var continuation_line: String = physical_lines[start_index + consumed_lines]
		accumulated_lines.append(continuation_line)
		line_scan = scan_line(continuation_line, line_scan.open_triple_quote)
		bracket_balance += line_scan.bracket_delta
		has_backslash_continuation = line_scan.has_backslash_continuation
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
	root_frame.has_recorded_body_indentation = true
	var frame_stack: Array[IndentFrame] = [root_frame]
	var pending_blank_chunks: Array[LogicalChunk] = []

	for chunk_index in range(chunks.size()):
		var chunk: LogicalChunk = chunks[chunk_index]
		if chunk.is_blank_line:
			pending_blank_chunks.append(chunk)
			continue
		_unwind_frames_to_columns(frame_stack, _resolve_placement_columns(chunks, chunk_index))
		var active_frame: IndentFrame = frame_stack[frame_stack.size() - 1]
		var body_depth: int = frame_stack.size() - 1
		_flush_blank_lines(pending_blank_chunks, active_frame.target_blocks, body_depth, result)
		pending_blank_chunks.clear()
		_record_body_indentation(active_frame, chunk)

		# A comment never owns a body: code indented under it belongs to the code around it.
		var has_indented_children: bool = (
			not chunk.is_comment() and _next_non_blank_is_more_indented(chunks, chunk_index, chunk.indentation_columns)
		)
		var block_node: BetterDotBlocksNode = _build_chunk_block(chunk, has_indented_children, active_frame, catalog, result)
		if chunk.is_comment() or chunk.leading_whitespace != active_frame.expected_leading_whitespace:
			block_node.structure.source_indentation = chunk.leading_whitespace
			block_node.structure.source_depth = body_depth
		active_frame.target_blocks.append(block_node)
		if block_node.structure.has_indent_body:
			_push_child_frame(frame_stack, chunk, block_node)

	_flush_blank_lines(pending_blank_chunks, result.root_blocks, 0, result)


func _build_chunk_block(
	chunk: LogicalChunk,
	has_indented_children: bool,
	active_frame: IndentFrame,
	catalog: BetterDotBlocksPaletteCatalog,
	result: ParseResult
) -> BetterDotBlocksNode:
	result.highest_node_id += 1
	var code_and_comment: PackedStringArray = split_trailing_comment(chunk.statement_text)
	var block_node: BetterDotBlocksNode = null
	var is_inside_match: bool = active_frame.owner_template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH
	if is_inside_match and has_indented_children and catalog != null:
		block_node = _structure_classifier.build_match_branch(result.highest_node_id, code_and_comment[0], catalog)
	if block_node == null:
		block_node = _build_preset_block(result, code_and_comment[0], has_indented_children, catalog)
	if block_node == null and code_and_comment[0].contains("\n"):
		block_node = _classify_multi_line_statement(result.highest_node_id, code_and_comment[0], has_indented_children, catalog)
	if block_node == null:
		block_node = _classifier.classify_statement(
			result.highest_node_id,
			code_and_comment[0],
			has_indented_children,
			catalog
		)
		result.highest_node_id = _socket_expander.expand_statement_sockets(block_node, result.highest_node_id)
	block_node.content.trailing_comment = code_and_comment[1]
	return block_node


## A statement spread over several lines (a call whose arguments wrap, a dictionary, a condition
## continued with `\`) is read as its one-line self with each line break held by a stand-in, so
## `var stats := {⏎...}` becomes a variable block whose value socket keeps the lines. The block is
## kept only if it writes the statement back exactly; otherwise the lines stay one raw block.
func _classify_multi_line_statement(
	node_id: int,
	statement_text: String,
	has_indented_children: bool,
	catalog: BetterDotBlocksPaletteCatalog
) -> BetterDotBlocksNode:
	if _has_stand_in_character(statement_text):
		return null
	var inner_comments: PackedStringArray = []
	var masked_text: String = _mask_inner_comments(statement_text, inner_comments)
	if masked_text.is_empty():
		return null
	var block_node: BetterDotBlocksNode = _classifier.classify_statement(
		node_id, masked_text.replace("\n", LINE_BREAK_STAND_IN), has_indented_children, catalog
	)
	if block_node.identity.template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_RAW_CODE:
		return null
	if not _restore_line_breaks(block_node, inner_comments):
		return null
	if BetterDotBlocksGdscriptSerializer.format_block_code(block_node) != statement_text:
		return null
	return block_node


static func _has_stand_in_character(statement_text: String) -> bool:
	for character_index: int in range(statement_text.length()):
		var code_point: int = statement_text.unicode_at(character_index)
		if code_point >= LINE_BREAK_STAND_IN.unicode_at(0) and code_point <= LAST_STAND_IN_CODE_POINT:
			return true
	return false


## Swaps each comment for its stand-in character, collecting the comment texts in order. Empty
## when there are more comments than stand-ins.
static func _mask_inner_comments(statement_text: String, inner_comments: PackedStringArray) -> String:
	var comment_spans: Array[Vector2i] = find_comment_spans(statement_text)
	if FIRST_COMMENT_STAND_IN_CODE_POINT + comment_spans.size() > LAST_STAND_IN_CODE_POINT:
		return ""
	var masked_text: String = statement_text
	for span_index: int in range(comment_spans.size() - 1, -1, -1):
		var comment_span: Vector2i = comment_spans[span_index]
		var stand_in: String = String.chr(FIRST_COMMENT_STAND_IN_CODE_POINT + span_index)
		masked_text = masked_text.substr(0, comment_span.x) + stand_in + masked_text.substr(comment_span.y)
	for comment_span: Vector2i in comment_spans:
		inner_comments.append(statement_text.substr(comment_span.x, comment_span.y - comment_span.x))
	return masked_text


## False when a line break or comment landed outside a text socket, where it could not be
## written back.
static func _restore_line_breaks(block_node: BetterDotBlocksNode, inner_comments: PackedStringArray) -> bool:
	for label_segment: String in block_node.content.label_segments:
		if _has_stand_in_character(label_segment):
			return false
	for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
		if socket_entry.has_nested_block() and not _restore_line_breaks(socket_entry.nested_block, inner_comments):
			return false
		socket_entry.current_text = _restore_stand_ins(socket_entry.current_text, inner_comments)
	return true


static func _restore_stand_ins(socket_text: String, inner_comments: PackedStringArray) -> String:
	var restored_text: String = socket_text.replace(LINE_BREAK_STAND_IN, "\n")
	for comment_index: int in range(inner_comments.size()):
		restored_text = restored_text.replace(String.chr(FIRST_COMMENT_STAND_IN_CODE_POINT + comment_index), inner_comments[comment_index])
	return restored_text


## Godot ignores comments when it reads indentation, so a comment joins the body of the code
## around it: a column-0 comment inside a function stays in that function, and a commented-out
## line at the end of a body stays in that body.
static func _resolve_placement_columns(chunks: Array[LogicalChunk], chunk_index: int) -> int:
	var chunk: LogicalChunk = chunks[chunk_index]
	if not chunk.is_comment():
		return chunk.indentation_columns
	for lookahead_index: int in range(chunk_index + 1, chunks.size()):
		var candidate_chunk: LogicalChunk = chunks[lookahead_index]
		if candidate_chunk.is_blank_line or candidate_chunk.is_comment():
			continue
		return maxi(chunk.indentation_columns, candidate_chunk.indentation_columns)
	return chunk.indentation_columns


## The first code line of a body sets how far that body is indented past its block's header.
static func _record_body_indentation(frame: IndentFrame, chunk: LogicalChunk) -> void:
	if frame.owner_node == null or frame.has_recorded_body_indentation or chunk.is_comment():
		return
	frame.has_recorded_body_indentation = true
	frame.expected_leading_whitespace = chunk.leading_whitespace
	var body_step: String = chunk.leading_whitespace.substr(frame.owner_leading_whitespace.length())
	if chunk.leading_whitespace.begins_with(frame.owner_leading_whitespace) and not body_step.is_empty():
		frame.owner_node.structure.body_indentation = body_step
		return
	# No clean step past the header: every line of this body keeps its exact whitespace.
	frame.expected_leading_whitespace = UNMATCHABLE_WHITESPACE


## [code, comment]: `pass # note` becomes ["pass", " # note"]. Whole-line comments and lines
## spanning several physical lines (where a `#` may sit inside brackets) keep their text whole.
static func split_trailing_comment(statement_text: String) -> PackedStringArray:
	var whole_statement: PackedStringArray = [statement_text, ""]
	if statement_text.begins_with("#"):
		return whole_statement
	if statement_text.contains("\n"):
		return _split_last_line_comment(statement_text)
	var code_and_comment: PackedStringArray = _split_statement_terminator(_split_comment_suffix(statement_text))
	return _split_trailing_whitespace(code_and_comment)


## A comment after the closing line of a multi-line statement (`] # Colors per player.`) is the
## statement's trailing comment, as it would be on a one-line statement.
static func _split_last_line_comment(statement_text: String) -> PackedStringArray:
	var whole_statement: PackedStringArray = [statement_text, ""]
	var comment_spans: Array[Vector2i] = find_comment_spans(statement_text)
	if comment_spans.is_empty():
		return whole_statement
	var last_span: Vector2i = comment_spans.back()
	if last_span.x < statement_text.rfind("\n"):
		return whole_statement
	var code_text: String = statement_text.substr(0, last_span.x).strip_edges(false, true)
	if code_text.is_empty() or code_text.ends_with("\n"):
		return whole_statement
	return PackedStringArray([code_text, statement_text.substr(code_text.length())])


## Start and end (exclusive) of every comment outside strings; each runs to its line's end, so
## quotes inside a comment's prose do not open strings.
static func find_comment_spans(statement_text: String) -> Array[Vector2i]:
	var comment_spans: Array[Vector2i] = []
	var active_quote: String = ""
	var character_index: int = 0
	while character_index < statement_text.length():
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(statement_text, character_index, active_quote)
		if active_quote.is_empty() and statement_text[character_index] == COMMENT_PREFIX:
			var line_end_index: int = statement_text.find("\n", character_index)
			if line_end_index == -1:
				line_end_index = statement_text.length()
			comment_spans.append(Vector2i(character_index, line_end_index))
			character_index = line_end_index
		character_index += 1
	return comment_spans


## Spaces left after the code (common in hand-edited files) ride along with the trailing text, so
## `pass  ` is still a pass block and the spaces are written back as they were.
static func _split_trailing_whitespace(code_and_comment: PackedStringArray) -> PackedStringArray:
	var bare_code: String = code_and_comment[0].strip_edges(false, true)
	if bare_code.is_empty() or bare_code.length() == code_and_comment[0].length():
		return code_and_comment
	return PackedStringArray([bare_code, code_and_comment[0].substr(bare_code.length()) + code_and_comment[1]])


## GDScript allows `;` after a statement; it rides along with the trailing text so the line keeps
## its real block. Lines holding several `;`-separated statements stay whole.
static func _split_statement_terminator(code_and_comment: PackedStringArray) -> PackedStringArray:
	var code_text: String = code_and_comment[0]
	if not code_text.ends_with(STATEMENT_TERMINATOR):
		return code_and_comment
	var bare_code: String = code_text.trim_suffix(STATEMENT_TERMINATOR).strip_edges(false, true)
	if bare_code.is_empty() or _has_unquoted_terminator(bare_code):
		return code_and_comment
	return PackedStringArray([bare_code, code_text.substr(bare_code.length()) + code_and_comment[1]])


static func _has_unquoted_terminator(code_text: String) -> bool:
	var active_quote: String = ""
	for character_index: int in range(code_text.length()):
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(code_text, character_index, active_quote)
		if active_quote.is_empty() and code_text[character_index] == STATEMENT_TERMINATOR:
			return true
	return false


static func _split_comment_suffix(statement_text: String) -> PackedStringArray:
	var whole_statement: PackedStringArray = [statement_text, ""]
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
	header_chunk: LogicalChunk,
	compound_node: BetterDotBlocksNode
) -> void:
	var child_frame: IndentFrame = IndentFrame.new()
	child_frame.indentation_columns = header_chunk.indentation_columns + 1
	child_frame.target_blocks = compound_node.structure.child_blocks
	child_frame.owner_template_id = compound_node.identity.template_id
	child_frame.owner_node = compound_node
	child_frame.owner_leading_whitespace = header_chunk.leading_whitespace
	frame_stack.append(child_frame)


func _flush_blank_lines(
	blank_chunks: Array[LogicalChunk],
	target_blocks: Array[BetterDotBlocksNode],
	body_depth: int,
	result: ParseResult
) -> void:
	for blank_chunk: LogicalChunk in blank_chunks:
		result.highest_node_id += 1
		var blank_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
		blank_node.identity.node_id = result.highest_node_id
		blank_node.identity.template_id = BetterDotBlocksPaletteCatalog.TEMPLATE_BLANK_LINE
		blank_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_STRUCTURE
		blank_node.structure.is_blank_line = true
		blank_node.structure.source_indentation = blank_chunk.leading_whitespace
		blank_node.structure.source_depth = body_depth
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
		# Comments say nothing about a body, wherever they sit; Godot skips them too.
		if candidate_chunk.is_comment():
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


## Walks one physical line: how much it opens brackets, and which triple-quoted string (if any)
## is still open at its end. Strings and comments never count as brackets.
static func scan_line(line_text: String, open_triple_quote: String) -> LineScan:
	var line_scan: LineScan = LineScan.new()
	line_scan.open_triple_quote = open_triple_quote
	var active_quote: String = ""
	var character_index: int = 0
	var code_end_index: int = line_text.length()
	while character_index < line_text.length():
		if not line_scan.open_triple_quote.is_empty():
			character_index = _skip_past_triple_quote(line_text, character_index, line_scan)
			continue
		var current_character: String = line_text[character_index]
		if not active_quote.is_empty():
			if current_character == active_quote and not BetterDotBlocksGdscriptClassifier._is_character_escaped(line_text, character_index):
				active_quote = ""
			character_index += 1
			continue
		if current_character == COMMENT_PREFIX:
			code_end_index = character_index
			break
		var triple_candidate: String = line_text.substr(character_index, 3)
		if TRIPLE_QUOTE_DELIMITERS.has(triple_candidate):
			line_scan.open_triple_quote = triple_candidate
			character_index += 3
			continue
		if current_character == '"' or current_character == "'":
			active_quote = current_character
		else:
			line_scan.bracket_delta += BetterDotBlocksGdscriptClassifier._bracket_delta(current_character)
		character_index += 1
	var code_text: String = line_text.substr(0, code_end_index).strip_edges(false, true)
	line_scan.has_backslash_continuation = line_scan.open_triple_quote.is_empty() and active_quote.is_empty() and code_text.ends_with("\\")
	return line_scan


## Returns the index after the closing delimiter, or the line's end while the string stays open.
static func _skip_past_triple_quote(line_text: String, start_index: int, line_scan: LineScan) -> int:
	var search_index: int = start_index
	while true:
		var closing_index: int = line_text.find(line_scan.open_triple_quote, search_index)
		if closing_index < 0:
			return line_text.length()
		if not BetterDotBlocksGdscriptClassifier._is_character_escaped(line_text, closing_index):
			line_scan.open_triple_quote = ""
			return closing_index + 3
		search_index = closing_index + 1
	return line_text.length()
