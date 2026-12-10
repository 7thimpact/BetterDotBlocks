@tool
class_name BetterDotBlocksSocketExpander
extends RefCounted
## Turns the expression sockets of a classified statement block into nested value blocks:
## conditions, assigned values, returned values, declaration values and every call argument.
## Call argument lists are split first so `print(a + 1, "a")` gets one socket per argument.

const DECLARATION_TEMPLATE_PREFIX: String = "declare_"
const ARGUMENT_DISPLAY_SEPARATOR: String = ", "
const SOCKET_ID_PREFIX: String = "socket_"
const MINIMUM_SPLIT_ARGUMENT_COUNT: int = 2

const EXPRESSION_SOCKET_INDICES_BY_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_IF: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_ELIF: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_WHILE: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_MATCH: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_IF: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_ELIF: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_WHILE: [0],
	BetterDotBlocksPaletteCatalog.TEMPLATE_INLINE_FOR: [1],
	BetterDotBlocksPaletteCatalog.TEMPLATE_FOR: [1],
	BetterDotBlocksPaletteCatalog.TEMPLATE_ASSIGN: [1],
	BetterDotBlocksPaletteCatalog.TEMPLATE_RETURN_VALUE: [0],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_AWAIT_ID: [0],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_COMPOUND_ADD_ID: [1],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_COMPOUND_SUBTRACT_ID: [1],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_COMPOUND_MULTIPLY_ID: [1],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_COMPOUND_DIVIDE_ID: [1],
	BetterDotBlocksGdscriptClassifier.TEMPLATE_COMPOUND_OTHER_ID: [1],
}

const ARGUMENT_LIST_SOCKET_INDEX_BY_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_PRINT: 0,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PRINTERR: 0,
	BetterDotBlocksPaletteCatalog.TEMPLATE_PUSH_WARNING: 0,
	BetterDotBlocksGdscriptClassifier.TEMPLATE_PUSH_ERROR_ID: 0,
	BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_STATEMENT: 1,
	BetterDotBlocksGdscriptClassifier.TEMPLATE_CHAINED_CALL_ID: 2,
}

var _expression_parser: BetterDotBlocksExpressionParser = BetterDotBlocksExpressionParser.new()


## Returns the highest node id allocated, so the caller's id counter stays ahead of nested blocks.
func expand_statement_sockets(statement_block: BetterDotBlocksNode, last_allocated_node_id: int) -> int:
	var id_sequence: BetterDotBlocksExpressionParser.NodeIdSequence = (
		BetterDotBlocksExpressionParser.NodeIdSequence.new(last_allocated_node_id)
	)
	# Collecting may split an argument socket, which replaces the sockets array.
	var expression_socket_indices: Array[int] = _collect_expression_socket_indices(statement_block)
	var sockets: Array[BetterDotBlocksSocketData] = statement_block.content.sockets
	for socket_index: int in expression_socket_indices:
		if socket_index < sockets.size():
			nest_parsed_expression(sockets[socket_index], id_sequence)
	return id_sequence.last_allocated_node_id


## Replaces a text socket's content with nested blocks when its text parses as an expression.
func nest_parsed_expression(
	socket_entry: BetterDotBlocksSocketData,
	id_sequence: BetterDotBlocksExpressionParser.NodeIdSequence
) -> bool:
	if socket_entry.has_nested_block():
		return false
	var parsed_block: BetterDotBlocksNode = _expression_parser.parse_expression(
		socket_entry.current_text,
		id_sequence
	)
	if parsed_block == null:
		return false
	socket_entry.nest_block(parsed_block)
	return true


func _collect_expression_socket_indices(statement_block: BetterDotBlocksNode) -> Array[int]:
	var template_id: String = statement_block.identity.template_id
	var socket_indices: Array[int] = []
	if EXPRESSION_SOCKET_INDICES_BY_TEMPLATE_ID.has(template_id):
		socket_indices.assign(EXPRESSION_SOCKET_INDICES_BY_TEMPLATE_ID[template_id])
	if ARGUMENT_LIST_SOCKET_INDEX_BY_TEMPLATE_ID.has(template_id):
		socket_indices.append_array(_split_argument_socket(
			statement_block,
			int(ARGUMENT_LIST_SOCKET_INDEX_BY_TEMPLATE_ID[template_id])
		))
	if template_id.begins_with(DECLARATION_TEMPLATE_PREFIX):
		socket_indices.append_array(_find_declaration_value_sockets(statement_block))
	return socket_indices


func _find_declaration_value_sockets(statement_block: BetterDotBlocksNode) -> Array[int]:
	var socket_indices: Array[int] = []
	var sockets: Array[BetterDotBlocksSocketData] = statement_block.content.sockets
	for socket_index: int in range(sockets.size()):
		if sockets[socket_index].placeholder_text == BetterDotBlocksDeclarationClassifier.VALUE_PLACEHOLDER:
			socket_indices.append(socket_index)
	return socket_indices


## Splits the socket holding "a, b, c" into one socket per argument and returns their indices.
## The separators (with their exact spacing) move into the block's code pattern.
func _split_argument_socket(statement_block: BetterDotBlocksNode, list_socket_index: int) -> Array[int]:
	var content: BetterDotBlocksNode.BlockNodeContent = statement_block.content
	var argument_indices: Array[int] = [list_socket_index]
	if list_socket_index >= content.sockets.size():
		return argument_indices
	var arguments_text: String = content.sockets[list_socket_index].current_text
	var argument_spans: Array[Vector2i] = _expression_parser.split_argument_list(arguments_text)
	if argument_spans.size() < MINIMUM_SPLIT_ARGUMENT_COUNT:
		return argument_indices
	content.code_pattern = _rebuild_pattern_with_arguments(content, list_socket_index, arguments_text, argument_spans)
	content.label_segments = _rebuild_display_segments(content.label_segments, list_socket_index, argument_spans.size())
	content.sockets = _rebuild_sockets(content.sockets, list_socket_index, arguments_text, argument_spans)
	for argument_offset: int in range(1, argument_spans.size()):
		argument_indices.append(list_socket_index + argument_offset)
	return argument_indices


func _rebuild_pattern_with_arguments(
	content: BetterDotBlocksNode.BlockNodeContent,
	list_socket_index: int,
	arguments_text: String,
	argument_spans: Array[Vector2i]
) -> String:
	var added_socket_count: int = argument_spans.size() - 1
	var rebuilt_pattern: String = ""
	for pattern_part: Variant in BetterDotBlocksGdscriptSerializer.split_code_pattern(content.code_pattern, content.sockets.size()):
		if typeof(pattern_part) != TYPE_INT:
			rebuilt_pattern += str(pattern_part)
			continue
		var socket_index: int = int(pattern_part)
		if socket_index == list_socket_index:
			rebuilt_pattern += _build_argument_pattern(list_socket_index, arguments_text, argument_spans)
			continue
		var shifted_index: int = socket_index + added_socket_count if socket_index > list_socket_index else socket_index
		rebuilt_pattern += "{" + str(shifted_index) + "}"
	return rebuilt_pattern


func _build_argument_pattern(first_socket_index: int, arguments_text: String, argument_spans: Array[Vector2i]) -> String:
	var argument_pattern: String = ""
	var copied_index: int = 0
	for argument_offset: int in range(argument_spans.size()):
		var argument_span: Vector2i = argument_spans[argument_offset]
		argument_pattern += arguments_text.substr(copied_index, argument_span.x - copied_index)
		argument_pattern += "{" + str(first_socket_index + argument_offset) + "}"
		copied_index = argument_span.y
	return argument_pattern + arguments_text.substr(copied_index)


func _rebuild_display_segments(
	label_segments: Array[String],
	list_socket_index: int,
	argument_count: int
) -> Array[String]:
	var rebuilt_segments: Array[String] = label_segments.duplicate()
	var insertion_index: int = mini(list_socket_index + 1, rebuilt_segments.size())
	for _separator_index: int in range(argument_count - 1):
		rebuilt_segments.insert(insertion_index, ARGUMENT_DISPLAY_SEPARATOR)
	return rebuilt_segments


func _rebuild_sockets(
	original_sockets: Array[BetterDotBlocksSocketData],
	list_socket_index: int,
	arguments_text: String,
	argument_spans: Array[Vector2i]
) -> Array[BetterDotBlocksSocketData]:
	var rebuilt_sockets: Array[BetterDotBlocksSocketData] = []
	rebuilt_sockets.append_array(original_sockets.slice(0, list_socket_index))
	var list_placeholder: String = original_sockets[list_socket_index].placeholder_text
	for argument_span: Vector2i in argument_spans:
		var argument_text: String = arguments_text.substr(argument_span.x, argument_span.y - argument_span.x)
		rebuilt_sockets.append(BetterDotBlocksSocketData.new("", list_placeholder, argument_text))
	rebuilt_sockets.append_array(original_sockets.slice(list_socket_index + 1))
	for socket_index: int in range(rebuilt_sockets.size()):
		rebuilt_sockets[socket_index].socket_id = SOCKET_ID_PREFIX + str(socket_index)
	return rebuilt_sockets
