@tool
class_name BetterDotBlocksExpressionParser
extends RefCounted
## Turns one GDScript expression into nested value blocks (operators, parenthesised groups and
## calls) so every operand gets its own socket, like Scratch reporters inside inputs.
## Identifiers, literals, member chains, subscripts and node paths stay text sockets.
## Anything it cannot parse confidently stays text, and the produced blocks always format back
## to the exact input, including spacing and parentheses.

enum TokenKind {
	WORD = 0,
	NUMBER = 1,
	STRING = 2,
	NODE_PATH = 3,
	OPERATOR = 4,
	OPEN_BRACKET = 5,
	CLOSE_BRACKET = 6,
	COMMA = 7,
	PERIOD = 8,
	UNSUPPORTED = 9,
	## Text that makes the whole expression unparseable, such as an unterminated string.
	FATAL = 10,
}

## Parenthesised blocks and calls bind tighter than any operator.
const FIRST_LATIN_LETTER_CODE_POINT: int = 0xC0
const MULTIPLICATION_SIGN_CODE_POINT: int = 0xD7
const DIVISION_SIGN_CODE_POINT: int = 0xF7
## Punctuation, arrows, math and technical symbols, box drawing, CJK punctuation, full-width
## punctuation and emoji: none of these may start or continue a name.
const NON_LETTER_CODE_POINT_RANGES: Array[Vector2i] = [
	Vector2i(0x2000, 0x2BFF),
	Vector2i(0x3000, 0x303F),
	Vector2i(0xFE30, 0xFE4F),
	Vector2i(0xFF00, 0xFF0F),
	Vector2i(0xFF1A, 0xFF20),
	Vector2i(0x1F000, 0x1FAFF),
]
const ATOMIC_BINDING_POWER: int = 100
const LOWEST_BINDING_POWER: int = 0
const NO_MATCHING_BRACKET_INDEX: int = -1

const BINDING_POWER_BY_BINARY_OPERATOR: Dictionary = {
	"or": 1, "||": 1,
	"and": 2, "&&": 2,
	"in": 4, "not in": 4,
	"<": 5, ">": 5, "<=": 5, ">=": 5, "==": 5, "!=": 5,
	"|": 6,
	"^": 7,
	"&": 8,
	"<<": 9, ">>": 9,
	"+": 10, "-": 10,
	"*": 11, "/": 11, "%": 11,
	"**": 14,
	"is": 15, "is not": 15,
}

const BINDING_POWER_BY_PREFIX_OPERATOR: Dictionary = {
	"not": 3, "!": 3,
	"-": 12, "+": 12,
	"~": 13,
}

const TEMPLATE_ID_BY_BINARY_OPERATOR: Dictionary = {
	"or": BetterDotBlocksPaletteCatalog.TEMPLATE_OR,
	"||": BetterDotBlocksPaletteCatalog.TEMPLATE_OR,
	"and": BetterDotBlocksPaletteCatalog.TEMPLATE_AND,
	"&&": BetterDotBlocksPaletteCatalog.TEMPLATE_AND,
	"in": BetterDotBlocksPaletteCatalog.TEMPLATE_IN,
	"not in": BetterDotBlocksPaletteCatalog.TEMPLATE_NOT_IN,
	"<": BetterDotBlocksPaletteCatalog.TEMPLATE_LESS_THAN,
	">": BetterDotBlocksPaletteCatalog.TEMPLATE_GREATER_THAN,
	"<=": BetterDotBlocksPaletteCatalog.TEMPLATE_LESS_OR_EQUAL,
	">=": BetterDotBlocksPaletteCatalog.TEMPLATE_GREATER_OR_EQUAL,
	"==": BetterDotBlocksPaletteCatalog.TEMPLATE_EQUALS,
	"!=": BetterDotBlocksPaletteCatalog.TEMPLATE_NOT_EQUALS,
	"|": BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_OR,
	"^": BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_XOR,
	"&": BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_AND,
	"<<": BetterDotBlocksPaletteCatalog.TEMPLATE_SHIFT_LEFT,
	">>": BetterDotBlocksPaletteCatalog.TEMPLATE_SHIFT_RIGHT,
	"+": BetterDotBlocksPaletteCatalog.TEMPLATE_ADD,
	"-": BetterDotBlocksPaletteCatalog.TEMPLATE_SUBTRACT,
	"*": BetterDotBlocksPaletteCatalog.TEMPLATE_MULTIPLY,
	"/": BetterDotBlocksPaletteCatalog.TEMPLATE_DIVIDE,
	"%": BetterDotBlocksPaletteCatalog.TEMPLATE_MODULO,
	"**": BetterDotBlocksPaletteCatalog.TEMPLATE_POWER,
	"is": BetterDotBlocksPaletteCatalog.TEMPLATE_IS,
	"is not": BetterDotBlocksPaletteCatalog.TEMPLATE_IS_NOT,
}

const TEMPLATE_ID_BY_PREFIX_OPERATOR: Dictionary = {
	"not": BetterDotBlocksPaletteCatalog.TEMPLATE_NOT,
	"!": BetterDotBlocksPaletteCatalog.TEMPLATE_NOT,
	"-": BetterDotBlocksPaletteCatalog.TEMPLATE_NEGATE,
	"+": BetterDotBlocksPaletteCatalog.TEMPLATE_POSITIVE,
	"~": BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_NOT,
}

## Binding powers per block template, used to add parentheses when blocks are nested by drag.
const BINDING_POWER_BY_BINARY_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_OR: 1,
	BetterDotBlocksPaletteCatalog.TEMPLATE_AND: 2,
	BetterDotBlocksPaletteCatalog.TEMPLATE_IN: 4,
	BetterDotBlocksPaletteCatalog.TEMPLATE_NOT_IN: 4,
	BetterDotBlocksPaletteCatalog.TEMPLATE_LESS_THAN: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_GREATER_THAN: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_LESS_OR_EQUAL: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_GREATER_OR_EQUAL: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_EQUALS: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_NOT_EQUALS: 5,
	BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_OR: 6,
	BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_XOR: 7,
	BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_AND: 8,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SHIFT_LEFT: 9,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SHIFT_RIGHT: 9,
	BetterDotBlocksPaletteCatalog.TEMPLATE_ADD: 10,
	BetterDotBlocksPaletteCatalog.TEMPLATE_SUBTRACT: 10,
	BetterDotBlocksPaletteCatalog.TEMPLATE_MULTIPLY: 11,
	BetterDotBlocksPaletteCatalog.TEMPLATE_DIVIDE: 11,
	BetterDotBlocksPaletteCatalog.TEMPLATE_MODULO: 11,
	BetterDotBlocksPaletteCatalog.TEMPLATE_POWER: 14,
	BetterDotBlocksPaletteCatalog.TEMPLATE_IS: 15,
	BetterDotBlocksPaletteCatalog.TEMPLATE_IS_NOT: 15,
}

const BINDING_POWER_BY_PREFIX_TEMPLATE_ID: Dictionary = {
	BetterDotBlocksPaletteCatalog.TEMPLATE_NOT: 3,
	BetterDotBlocksPaletteCatalog.TEMPLATE_NEGATE: 12,
	BetterDotBlocksPaletteCatalog.TEMPLATE_POSITIVE: 12,
	BetterDotBlocksPaletteCatalog.TEMPLATE_BITWISE_NOT: 13,
}

const MULTI_CHARACTER_OPERATORS: Array[String] = ["**", "<<", ">>", "<=", ">=", "==", "!=", "&&", "||"]
const SINGLE_CHARACTER_OPERATORS: String = "+-*/%<>&|^~!"
const WHITESPACE_CHARACTERS: String = " \t\n\r"
const QUOTE_CHARACTERS: String = "\"'"
const OPEN_BRACKET_CHARACTERS: String = "([{"
const CLOSE_BRACKET_CHARACTERS: String = ")]}"
const TRIPLE_QUOTE_LENGTH: int = 3
const RAW_STRING_PREFIX: String = "r"
const STRING_NAME_OR_NODE_PATH_PREFIXES: String = "&^"
const NODE_PATH_PREFIX: String = "$"
const UNIQUE_NODE_PREFIX: String = "%"

## Words that can never begin an operand; meeting one makes the expression stay text.
const NON_OPERAND_WORDS: Array[String] = [
	"and", "or", "in", "is", "as", "if", "else", "await", "func", "var", "const", "return",
	"match", "when", "pass", "break", "continue", "extends", "class", "signal", "static", "enum",
]

const BINARY_DISPLAY_PADDING: String = " "
const NOT_DISPLAY_TEXT: String = "not "
const ARGUMENT_DISPLAY_SEPARATOR: String = ", "
const OPEN_GROUP_TEXT: String = "("
const CLOSE_GROUP_TEXT: String = ")"
const LEFT_OPERAND_PLACEHOLDER: String = "left"
const RIGHT_OPERAND_PLACEHOLDER: String = "right"
const SINGLE_OPERAND_PLACEHOLDER: String = "value"
const ARGUMENT_PLACEHOLDER: String = "argument"
const RIGHT_OPERAND_SOCKET_INDEX: int = 1


class ExpressionToken extends RefCounted:
	var kind: int = TokenKind.UNSUPPORTED
	var start_index: int = 0
	var end_index: int = 0
	var text: String = ""


## A parsed span of the source: a nested value block, or plain text when nested_block is null.
class ParsedFragment extends RefCounted:
	var start_index: int = 0
	var end_index: int = 0
	var nested_block: BetterDotBlocksNode = null


## Hands out node ids so nested blocks stay addressable by drag and drop like line blocks.
class NodeIdSequence extends RefCounted:
	var last_allocated_node_id: int = 0

	func _init(initial_last_allocated_node_id: int = 0) -> void:
		last_allocated_node_id = initial_last_allocated_node_id

	func allocate_node_id() -> int:
		last_allocated_node_id += 1
		return last_allocated_node_id


var _source_text: String = ""
var _tokens: Array[ExpressionToken] = []
var _matching_close_index_by_open_index: Dictionary = {}
var _cursor_token_index: int = 0
var _range_end_token_index: int = 0
## Nullable until parse_expression supplies the caller's id sequence.
var _id_sequence: NodeIdSequence = null


## Nullable: returns null when the expression is a single leaf or cannot be parsed confidently.
func parse_expression(expression_text: String, id_sequence: NodeIdSequence) -> BetterDotBlocksNode:
	if not _prepare_tokens(expression_text):
		return null
	_id_sequence = id_sequence
	var root_fragment: ParsedFragment = _parse_token_range(0, _tokens.size())
	if root_fragment == null or root_fragment.nested_block == null:
		return null
	var root_block: BetterDotBlocksNode = root_fragment.nested_block
	# Surrounding whitespace belongs to the root block so the round trip stays exact.
	var leading_text: String = _source_text.substr(0, root_fragment.start_index)
	var trailing_text: String = _source_text.substr(root_fragment.end_index)
	root_block.content.code_pattern = leading_text + root_block.content.code_pattern + trailing_text
	return root_block


## Character spans (x = start, y = end) of each top-level comma-separated argument, or an empty
## array when the list is empty or cannot be split confidently (such as a trailing comma).
func split_argument_list(arguments_text: String) -> Array[Vector2i]:
	var argument_spans: Array[Vector2i] = []
	if not _prepare_tokens(arguments_text):
		return argument_spans
	for token_range: Vector2i in _split_top_level_commas(0, _tokens.size()):
		if token_range.x >= token_range.y:
			argument_spans.clear()
			return argument_spans
		argument_spans.append(Vector2i(_tokens[token_range.x].start_index, _tokens[token_range.y - 1].end_index))
	return argument_spans


## Operator strength of a block as an operand: parenthesised and non-operator blocks are atomic.
static func resolve_operand_binding_power(value_block: BetterDotBlocksNode) -> int:
	if is_wrapped_in_parentheses(value_block):
		return ATOMIC_BINDING_POWER
	return _resolve_template_binding_power(value_block.identity.template_id)


static func is_wrapped_in_parentheses(value_block: BetterDotBlocksNode) -> bool:
	var code_pattern: String = value_block.content.code_pattern.strip_edges()
	return code_pattern.begins_with(OPEN_GROUP_TEXT) and code_pattern.ends_with(CLOSE_GROUP_TEXT)


## True when dropping child_block into parent_block's socket would change what the code means
## unless the child is parenthesised, such as "a + b" into the left side of "_ * c".
static func needs_parentheses_in_socket(
	child_block: BetterDotBlocksNode,
	parent_block: BetterDotBlocksNode,
	socket_index: int
) -> bool:
	var child_binding_power: int = resolve_operand_binding_power(child_block)
	var parent_template_id: String = parent_block.identity.template_id
	if BINDING_POWER_BY_PREFIX_TEMPLATE_ID.has(parent_template_id):
		return child_binding_power < int(BINDING_POWER_BY_PREFIX_TEMPLATE_ID[parent_template_id])
	if not BINDING_POWER_BY_BINARY_TEMPLATE_ID.has(parent_template_id):
		return false
	var parent_binding_power: int = int(BINDING_POWER_BY_BINARY_TEMPLATE_ID[parent_template_id])
	if child_binding_power < parent_binding_power:
		return true
	return child_binding_power == parent_binding_power and socket_index == RIGHT_OPERAND_SOCKET_INDEX


static func wrap_block_in_parentheses(value_block: BetterDotBlocksNode) -> void:
	var content: BetterDotBlocksNode.BlockNodeContent = value_block.content
	content.code_pattern = OPEN_GROUP_TEXT + content.code_pattern + CLOSE_GROUP_TEXT
	_wrap_display_segments(content, content.sockets.size())


static func _resolve_template_binding_power(template_id: String) -> int:
	if BINDING_POWER_BY_BINARY_TEMPLATE_ID.has(template_id):
		return int(BINDING_POWER_BY_BINARY_TEMPLATE_ID[template_id])
	if BINDING_POWER_BY_PREFIX_TEMPLATE_ID.has(template_id):
		return int(BINDING_POWER_BY_PREFIX_TEMPLATE_ID[template_id])
	return ATOMIC_BINDING_POWER


static func _wrap_display_segments(content: BetterDotBlocksNode.BlockNodeContent, socket_count: int) -> void:
	var display_segments: Array[String] = content.label_segments.duplicate()
	while display_segments.size() < socket_count + 1:
		display_segments.append("")
	display_segments[0] = OPEN_GROUP_TEXT + display_segments[0]
	display_segments[display_segments.size() - 1] += CLOSE_GROUP_TEXT
	content.label_segments = display_segments


# --- Tokens -------------------------------------------------------------------------------------

func _prepare_tokens(expression_text: String) -> bool:
	_source_text = expression_text
	_tokens = _tokenize(expression_text)
	_matching_close_index_by_open_index = {}
	if _tokens.is_empty():
		return false
	if _tokens[_tokens.size() - 1].kind == TokenKind.FATAL:
		return false
	return _match_brackets()


func _tokenize(source_text: String) -> Array[ExpressionToken]:
	var tokens: Array[ExpressionToken] = []
	var character_index: int = 0
	while character_index < source_text.length():
		if WHITESPACE_CHARACTERS.contains(source_text[character_index]):
			character_index += 1
			continue
		var token: ExpressionToken = _scan_token(source_text, character_index, _ends_operand(tokens))
		tokens.append(token)
		if token.kind == TokenKind.FATAL:
			return tokens
		character_index = token.end_index
	return tokens


func _ends_operand(tokens: Array[ExpressionToken]) -> bool:
	if tokens.is_empty():
		return false
	var last_token: ExpressionToken = tokens[tokens.size() - 1]
	if last_token.kind == TokenKind.WORD:
		return not NON_OPERAND_WORDS.has(last_token.text) and last_token.text != "not"
	return last_token.kind in [
		TokenKind.NUMBER, TokenKind.STRING, TokenKind.NODE_PATH, TokenKind.CLOSE_BRACKET,
	]


func _scan_token(source_text: String, start_index: int, follows_operand: bool) -> ExpressionToken:
	var current_character: String = source_text[start_index]
	var next_character: String = _character_at(source_text, start_index + 1)
	if is_identifier_start(current_character):
		return _scan_word_or_raw_string(source_text, start_index)
	if _is_digit(current_character) or (current_character == "." and _is_digit(next_character)):
		return _scan_number(source_text, start_index)
	if QUOTE_CHARACTERS.contains(current_character):
		return _scan_string(source_text, start_index, start_index)
	var is_prefixed_string: bool = (
		STRING_NAME_OR_NODE_PATH_PREFIXES.contains(current_character)
		and QUOTE_CHARACTERS.contains(next_character)
		and not follows_operand
	)
	if is_prefixed_string:
		return _scan_string(source_text, start_index, start_index + 1)
	if current_character == NODE_PATH_PREFIX:
		return _scan_node_path(source_text, start_index)
	if current_character == UNIQUE_NODE_PREFIX and not follows_operand and is_identifier_start(next_character):
		return _scan_node_path(source_text, start_index)
	return _scan_punctuation(source_text, start_index)


func _scan_punctuation(source_text: String, start_index: int) -> ExpressionToken:
	var current_character: String = source_text[start_index]
	if current_character == "#" or current_character == "\\":
		return _create_token(TokenKind.FATAL, source_text, start_index, start_index + 1)
	if OPEN_BRACKET_CHARACTERS.contains(current_character):
		return _create_token(TokenKind.OPEN_BRACKET, source_text, start_index, start_index + 1)
	if CLOSE_BRACKET_CHARACTERS.contains(current_character):
		return _create_token(TokenKind.CLOSE_BRACKET, source_text, start_index, start_index + 1)
	if current_character == ",":
		return _create_token(TokenKind.COMMA, source_text, start_index, start_index + 1)
	if current_character == ".":
		return _create_token(TokenKind.PERIOD, source_text, start_index, start_index + 1)
	for operator_symbol: String in MULTI_CHARACTER_OPERATORS:
		if source_text.substr(start_index, operator_symbol.length()) == operator_symbol:
			return _create_token(TokenKind.OPERATOR, source_text, start_index, start_index + operator_symbol.length())
	if SINGLE_CHARACTER_OPERATORS.contains(current_character):
		return _create_token(TokenKind.OPERATOR, source_text, start_index, start_index + 1)
	return _create_token(TokenKind.UNSUPPORTED, source_text, start_index, start_index + 1)


func _scan_word_or_raw_string(source_text: String, start_index: int) -> ExpressionToken:
	var end_index: int = start_index
	while end_index < source_text.length() and is_identifier_body(source_text[end_index]):
		end_index += 1
	var word_text: String = source_text.substr(start_index, end_index - start_index)
	if word_text == RAW_STRING_PREFIX and QUOTE_CHARACTERS.contains(_character_at(source_text, end_index)):
		return _scan_string(source_text, start_index, end_index)
	return _create_token(TokenKind.WORD, source_text, start_index, end_index)


func _scan_number(source_text: String, start_index: int) -> ExpressionToken:
	var is_based_literal: bool = source_text.substr(start_index, 2).to_lower() in ["0x", "0b"]
	var has_decimal_point: bool = false
	var end_index: int = start_index
	while end_index < source_text.length():
		var current_character: String = source_text[end_index]
		var next_character: String = _character_at(source_text, end_index + 1)
		if not is_based_literal and current_character in ["e", "E"] and next_character in ["+", "-"]:
			end_index += 2
			continue
		if current_character == "." and not has_decimal_point and not is_identifier_start(next_character):
			has_decimal_point = true
			end_index += 1
			continue
		if not is_identifier_body(current_character):
			break
		end_index += 1
	return _create_token(TokenKind.NUMBER, source_text, start_index, end_index)


func _scan_string(source_text: String, token_start_index: int, quote_start_index: int) -> ExpressionToken:
	var quote_character: String = source_text[quote_start_index]
	var delimiter: String = quote_character
	if source_text.substr(quote_start_index, TRIPLE_QUOTE_LENGTH) == quote_character.repeat(TRIPLE_QUOTE_LENGTH):
		delimiter = quote_character.repeat(TRIPLE_QUOTE_LENGTH)
	var scan_index: int = quote_start_index + delimiter.length()
	while scan_index < source_text.length():
		if source_text[scan_index] == "\\":
			scan_index += 2
			continue
		if source_text.substr(scan_index, delimiter.length()) == delimiter:
			return _create_token(TokenKind.STRING, source_text, token_start_index, scan_index + delimiter.length())
		scan_index += 1
	return _create_token(TokenKind.FATAL, source_text, token_start_index, source_text.length())


func _scan_node_path(source_text: String, start_index: int) -> ExpressionToken:
	if QUOTE_CHARACTERS.contains(_character_at(source_text, start_index + 1)):
		var quoted_token: ExpressionToken = _scan_string(source_text, start_index, start_index + 1)
		if quoted_token.kind == TokenKind.STRING:
			quoted_token.kind = TokenKind.NODE_PATH
		return quoted_token
	var end_index: int = start_index + 1
	while end_index < source_text.length() and _is_node_path_character(source_text[end_index]):
		end_index += 1
	if end_index == start_index + 1:
		return _create_token(TokenKind.UNSUPPORTED, source_text, start_index, end_index)
	return _create_token(TokenKind.NODE_PATH, source_text, start_index, end_index)


func _create_token(kind: int, source_text: String, start_index: int, end_index: int) -> ExpressionToken:
	var token: ExpressionToken = ExpressionToken.new()
	token.kind = kind
	token.start_index = start_index
	token.end_index = end_index
	token.text = source_text.substr(start_index, end_index - start_index)
	return token


func _match_brackets() -> bool:
	var open_token_indices: Array[int] = []
	for token_index: int in range(_tokens.size()):
		var token: ExpressionToken = _tokens[token_index]
		if token.kind == TokenKind.OPEN_BRACKET:
			open_token_indices.append(token_index)
			continue
		if token.kind != TokenKind.CLOSE_BRACKET:
			continue
		if open_token_indices.is_empty():
			return false
		var open_token_index: int = open_token_indices.pop_back()
		if not _are_paired_brackets(_tokens[open_token_index].text, token.text):
			return false
		_matching_close_index_by_open_index[open_token_index] = token_index
	return open_token_indices.is_empty()


func _are_paired_brackets(open_text: String, close_text: String) -> bool:
	return OPEN_BRACKET_CHARACTERS.find(open_text) == CLOSE_BRACKET_CHARACTERS.find(close_text)


# --- Grammar ------------------------------------------------------------------------------------

## Nullable: parses tokens [first_token_index, end_token_index) as one complete expression.
func _parse_token_range(first_token_index: int, end_token_index: int) -> ParsedFragment:
	if first_token_index >= end_token_index:
		return null
	var saved_cursor_token_index: int = _cursor_token_index
	var saved_range_end_token_index: int = _range_end_token_index
	_cursor_token_index = first_token_index
	_range_end_token_index = end_token_index
	var parsed_fragment: ParsedFragment = _parse_binary_expression(LOWEST_BINDING_POWER)
	var is_complete: bool = parsed_fragment != null and _cursor_token_index == end_token_index
	_cursor_token_index = saved_cursor_token_index
	_range_end_token_index = saved_range_end_token_index
	return parsed_fragment if is_complete else null


## Precedence climbing: operators stronger than minimum_binding_power keep extending the left side.
func _parse_binary_expression(minimum_binding_power: int) -> ParsedFragment:
	var left_fragment: ParsedFragment = _parse_prefix_expression()
	while left_fragment != null:
		var operator_symbol: String = _peek_binary_operator()
		if operator_symbol.is_empty():
			return left_fragment
		var binding_power: int = int(BINDING_POWER_BY_BINARY_OPERATOR[operator_symbol])
		if binding_power <= minimum_binding_power:
			return left_fragment
		_cursor_token_index += operator_symbol.split(" ").size()
		var right_fragment: ParsedFragment = _parse_binary_expression(binding_power)
		if right_fragment == null:
			return null
		left_fragment = _build_binary_fragment(operator_symbol, left_fragment, right_fragment)
	return null


func _peek_binary_operator() -> String:
	if _cursor_token_index >= _range_end_token_index:
		return ""
	var token: ExpressionToken = _tokens[_cursor_token_index]
	if token.kind == TokenKind.OPERATOR:
		return token.text if BINDING_POWER_BY_BINARY_OPERATOR.has(token.text) else ""
	if token.kind != TokenKind.WORD:
		return ""
	var two_word_operator: String = token.text + " " + _peek_word_text(_cursor_token_index + 1)
	if two_word_operator in ["not in", "is not"]:
		return two_word_operator
	return token.text if token.text in ["and", "or", "in", "is"] else ""


func _peek_word_text(token_index: int) -> String:
	if token_index >= _range_end_token_index:
		return ""
	var token: ExpressionToken = _tokens[token_index]
	return token.text if token.kind == TokenKind.WORD else ""


func _parse_prefix_expression() -> ParsedFragment:
	if _cursor_token_index >= _range_end_token_index:
		return null
	var operator_token: ExpressionToken = _tokens[_cursor_token_index]
	if not _is_prefix_operator_token(operator_token):
		return _parse_primary_expression()
	_cursor_token_index += 1
	var operand_fragment: ParsedFragment = _parse_binary_expression(
		int(BINDING_POWER_BY_PREFIX_OPERATOR[operator_token.text])
	)
	if operand_fragment == null:
		return null
	if _is_signed_number_literal(operator_token, operand_fragment):
		return _create_text_fragment(operator_token.start_index, operand_fragment.end_index)
	return _build_prefix_fragment(operator_token, operand_fragment)


func _is_prefix_operator_token(token: ExpressionToken) -> bool:
	if token.kind == TokenKind.WORD:
		return token.text == "not"
	return token.kind == TokenKind.OPERATOR and BINDING_POWER_BY_PREFIX_OPERATOR.has(token.text)


# "-5" is a literal number to the reader, so it stays one text socket instead of a negate block.
func _is_signed_number_literal(operator_token: ExpressionToken, operand_fragment: ParsedFragment) -> bool:
	if operator_token.text not in ["-", "+"]:
		return false
	if operand_fragment.nested_block != null or operand_fragment.start_index != operator_token.end_index:
		return false
	return _slice_source(operand_fragment.start_index, operand_fragment.end_index).is_valid_float()


func _parse_primary_expression() -> ParsedFragment:
	var first_token_index: int = _cursor_token_index
	if not _can_start_operand(_tokens[first_token_index]):
		return null
	_cursor_token_index = _skip_past_token_or_bracket(first_token_index)
	while _cursor_token_index < _range_end_token_index and _is_postfix_start(_cursor_token_index):
		_cursor_token_index = _skip_postfix(_cursor_token_index)
	return _interpret_primary(first_token_index, _cursor_token_index)


func _can_start_operand(token: ExpressionToken) -> bool:
	if token.kind == TokenKind.WORD:
		return not NON_OPERAND_WORDS.has(token.text)
	return token.kind in [
		TokenKind.NUMBER, TokenKind.STRING, TokenKind.NODE_PATH, TokenKind.OPEN_BRACKET,
	]


func _skip_past_token_or_bracket(token_index: int) -> int:
	if _tokens[token_index].kind != TokenKind.OPEN_BRACKET:
		return token_index + 1
	return int(_matching_close_index_by_open_index[token_index]) + 1


func _is_postfix_start(token_index: int) -> bool:
	var token: ExpressionToken = _tokens[token_index]
	if token.kind == TokenKind.PERIOD:
		return not _peek_word_text(token_index + 1).is_empty()
	return token.kind == TokenKind.OPEN_BRACKET and token.text != "{"


func _skip_postfix(token_index: int) -> int:
	if _tokens[token_index].kind == TokenKind.PERIOD:
		return token_index + 2
	return _skip_past_token_or_bracket(token_index)


## Interprets tokens [first_token_index, end_token_index) of one operand with its postfix chain.
func _interpret_primary(first_token_index: int, end_token_index: int) -> ParsedFragment:
	var whole_operand: ParsedFragment = _create_text_fragment(
		_tokens[first_token_index].start_index,
		_tokens[end_token_index - 1].end_index
	)
	if _is_parenthesised_range(first_token_index, end_token_index):
		return _interpret_group(first_token_index, end_token_index, whole_operand)
	var call_open_token_index: int = _find_simple_call_open(first_token_index, end_token_index)
	if call_open_token_index == NO_MATCHING_BRACKET_INDEX:
		return whole_operand
	return _interpret_call(first_token_index, call_open_token_index, end_token_index, whole_operand)


func _is_parenthesised_range(first_token_index: int, end_token_index: int) -> bool:
	if _tokens[first_token_index].text != OPEN_GROUP_TEXT:
		return false
	return int(_matching_close_index_by_open_index.get(first_token_index, NO_MATCHING_BRACKET_INDEX)) == end_token_index - 1


## A group whose content is itself a block keeps its parentheses on that block; anything else
## inside parentheses stays one text socket.
func _interpret_group(
	first_token_index: int,
	end_token_index: int,
	whole_operand: ParsedFragment
) -> ParsedFragment:
	var inner_fragment: ParsedFragment = _parse_token_range(first_token_index + 1, end_token_index - 1)
	if inner_fragment == null or inner_fragment.nested_block == null:
		return whole_operand
	var inner_content: BetterDotBlocksNode.BlockNodeContent = inner_fragment.nested_block.content
	inner_content.code_pattern = (
		_slice_source(whole_operand.start_index, inner_fragment.start_index)
		+ inner_content.code_pattern
		+ _slice_source(inner_fragment.end_index, whole_operand.end_index)
	)
	_wrap_display_segments(inner_content, inner_content.sockets.size())
	whole_operand.nested_block = inner_fragment.nested_block
	return whole_operand


## Index of the "(" in "name(...)" or "a.b.name(...)" spanning the whole range, or -1.
func _find_simple_call_open(first_token_index: int, end_token_index: int) -> int:
	var token_index: int = first_token_index
	while token_index < end_token_index and _tokens[token_index].kind == TokenKind.WORD:
		if NON_OPERAND_WORDS.has(_tokens[token_index].text):
			return NO_MATCHING_BRACKET_INDEX
		var following_index: int = token_index + 1
		if following_index < end_token_index and _tokens[following_index].kind == TokenKind.PERIOD:
			token_index = following_index + 1
			continue
		token_index = following_index
		break
	if token_index >= end_token_index or not _is_parenthesised_range(token_index, end_token_index):
		return NO_MATCHING_BRACKET_INDEX
	return token_index if token_index > first_token_index else NO_MATCHING_BRACKET_INDEX


func _interpret_call(
	first_token_index: int,
	open_token_index: int,
	end_token_index: int,
	whole_operand: ParsedFragment
) -> ParsedFragment:
	var argument_ranges: Array[Vector2i] = _split_top_level_commas(open_token_index + 1, end_token_index - 1)
	if argument_ranges.is_empty():
		return whole_operand
	var argument_fragments: Array[ParsedFragment] = []
	for argument_range: Vector2i in argument_ranges:
		if argument_range.x >= argument_range.y:
			return whole_operand
		argument_fragments.append(_parse_argument(argument_range))
	var callee_text: String = _slice_source(
		whole_operand.start_index,
		_tokens[open_token_index].start_index
	).replace(" ", "")
	return _build_call_fragment(callee_text, whole_operand, argument_fragments)


func _parse_argument(argument_range: Vector2i) -> ParsedFragment:
	var parsed_fragment: ParsedFragment = _parse_token_range(argument_range.x, argument_range.y)
	if parsed_fragment != null:
		return parsed_fragment
	return _create_text_fragment(
		_tokens[argument_range.x].start_index,
		_tokens[argument_range.y - 1].end_index
	)


## Token ranges between top-level commas; empty when the range holds no tokens at all.
func _split_top_level_commas(first_token_index: int, end_token_index: int) -> Array[Vector2i]:
	var token_ranges: Array[Vector2i] = []
	if first_token_index >= end_token_index:
		return token_ranges
	var range_start_index: int = first_token_index
	var token_index: int = first_token_index
	while token_index < end_token_index:
		if _tokens[token_index].kind == TokenKind.COMMA:
			token_ranges.append(Vector2i(range_start_index, token_index))
			range_start_index = token_index + 1
		token_index = _skip_past_token_or_bracket(token_index)
	token_ranges.append(Vector2i(range_start_index, end_token_index))
	return token_ranges


# --- Block construction -------------------------------------------------------------------------

func _build_binary_fragment(
	operator_symbol: String,
	left_fragment: ParsedFragment,
	right_fragment: ParsedFragment
) -> ParsedFragment:
	var display_operator: String = BINARY_DISPLAY_PADDING + operator_symbol + BINARY_DISPLAY_PADDING
	return _build_block_fragment(
		str(TEMPLATE_ID_BY_BINARY_OPERATOR[operator_symbol]),
		left_fragment.start_index,
		right_fragment.end_index,
		[left_fragment, right_fragment],
		["", display_operator, ""],
		[LEFT_OPERAND_PLACEHOLDER, RIGHT_OPERAND_PLACEHOLDER]
	)


func _build_prefix_fragment(operator_token: ExpressionToken, operand_fragment: ParsedFragment) -> ParsedFragment:
	var display_operator: String = NOT_DISPLAY_TEXT if operator_token.text == "not" else operator_token.text
	return _build_block_fragment(
		str(TEMPLATE_ID_BY_PREFIX_OPERATOR[operator_token.text]),
		operator_token.start_index,
		operand_fragment.end_index,
		[operand_fragment],
		[display_operator, ""],
		[SINGLE_OPERAND_PLACEHOLDER]
	)


func _build_call_fragment(
	callee_text: String,
	whole_operand: ParsedFragment,
	argument_fragments: Array[ParsedFragment]
) -> ParsedFragment:
	var display_segments: Array[String] = [callee_text + OPEN_GROUP_TEXT]
	var placeholders: Array[String] = []
	for argument_index: int in range(argument_fragments.size()):
		placeholders.append(ARGUMENT_PLACEHOLDER)
		if argument_index > 0:
			display_segments.append(ARGUMENT_DISPLAY_SEPARATOR)
	display_segments.append(CLOSE_GROUP_TEXT)
	return _build_block_fragment(
		BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_EXPRESSION,
		whole_operand.start_index,
		whole_operand.end_index,
		argument_fragments,
		display_segments,
		placeholders
	)


## The code pattern keeps the exact source text between operands, so formatting reproduces it.
func _build_block_fragment(
	template_id: String,
	span_start_index: int,
	span_end_index: int,
	operand_fragments: Array[ParsedFragment],
	display_segments: Array[String],
	placeholders: Array[String]
) -> ParsedFragment:
	var value_block: BetterDotBlocksNode = _create_value_block(template_id)
	var code_pattern: String = ""
	var copied_index: int = span_start_index
	for operand_index: int in range(operand_fragments.size()):
		var operand_fragment: ParsedFragment = operand_fragments[operand_index]
		code_pattern += _slice_source(copied_index, operand_fragment.start_index) + "{" + str(operand_index) + "}"
		copied_index = operand_fragment.end_index
		value_block.content.sockets.append(_create_operand_socket(operand_index, placeholders[operand_index], operand_fragment))
	value_block.content.code_pattern = code_pattern + _slice_source(copied_index, span_end_index)
	value_block.content.label_segments = display_segments
	var built_fragment: ParsedFragment = _create_text_fragment(span_start_index, span_end_index)
	built_fragment.nested_block = value_block
	return built_fragment


func _create_value_block(template_id: String) -> BetterDotBlocksNode:
	var value_block: BetterDotBlocksNode = BetterDotBlocksNode.new()
	value_block.identity.node_id = _id_sequence.allocate_node_id()
	value_block.identity.template_id = template_id
	value_block.identity.category_id = resolve_category_id(template_id)
	value_block.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	value_block.content.value_kind = resolve_value_kind(template_id)
	return value_block


static func resolve_category_id(template_id: String) -> String:
	if template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_CALL_EXPRESSION:
		return BetterDotBlocksPaletteCatalog.CATEGORY_FUNCTIONS
	if template_id.begins_with(BetterDotBlocksPaletteCatalog.LOGIC_TEMPLATE_PREFIX):
		return BetterDotBlocksPaletteCatalog.CATEGORY_LOGIC
	return BetterDotBlocksPaletteCatalog.CATEGORY_OPERATORS


## Every core logic block (comparisons, and/or/not, in, is) produces a bool.
static func resolve_value_kind(template_id: String) -> int:
	if template_id.begins_with(BetterDotBlocksPaletteCatalog.LOGIC_TEMPLATE_PREFIX):
		return BetterDotBlocksTemplate.ValueKind.BOOLEAN
	return BetterDotBlocksTemplate.ValueKind.ANY


func _create_operand_socket(
	operand_index: int,
	placeholder_text: String,
	operand_fragment: ParsedFragment
) -> BetterDotBlocksSocketData:
	var operand_socket: BetterDotBlocksSocketData = BetterDotBlocksSocketData.new(
		"socket_" + str(operand_index),
		placeholder_text,
		_slice_source(operand_fragment.start_index, operand_fragment.end_index)
	)
	if operand_fragment.nested_block != null:
		operand_socket.nest_block(operand_fragment.nested_block)
	return operand_socket


func _create_text_fragment(start_index: int, end_index: int) -> ParsedFragment:
	var text_fragment: ParsedFragment = ParsedFragment.new()
	text_fragment.start_index = start_index
	text_fragment.end_index = end_index
	return text_fragment


func _slice_source(start_index: int, end_index: int) -> String:
	return _source_text.substr(start_index, end_index - start_index)


static func _character_at(text: String, character_index: int) -> String:
	if character_index < 0 or character_index >= text.length():
		return ""
	return text[character_index]


## GDScript names may use any script's letters (`var größe`, `var 名前`), so letters past ASCII
## count too; symbol and punctuation blocks outside ASCII do not.
static func is_identifier_start(character: String) -> bool:
	if character.is_empty():
		return false
	if character == "_" or (character >= "a" and character <= "z") or (character >= "A" and character <= "Z"):
		return true
	return _is_non_ascii_letter(character.unicode_at(0))


static func _is_non_ascii_letter(code_point: int) -> bool:
	if code_point < FIRST_LATIN_LETTER_CODE_POINT or code_point == MULTIPLICATION_SIGN_CODE_POINT or code_point == DIVISION_SIGN_CODE_POINT:
		return false
	for symbol_range: Vector2i in NON_LETTER_CODE_POINT_RANGES:
		if code_point >= symbol_range.x and code_point <= symbol_range.y:
			return false
	return true


static func is_identifier_body(character: String) -> bool:
	return is_identifier_start(character) or _is_digit(character)


static func _is_digit(character: String) -> bool:
	return not character.is_empty() and character >= "0" and character <= "9"


static func _is_node_path_character(character: String) -> bool:
	return is_identifier_body(character) or character == "/" or character == UNIQUE_NODE_PREFIX
