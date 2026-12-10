@tool
class_name BetterDotBlocksDeclarationClassifier
extends RefCounted
## Splits `var` / `const` declarations into one block with separate sockets for the annotations,
## name, type and value, so `var health` or `@onready var label: Label = $Label` become real
## blocks instead of whole-line text. The code pattern keeps the exact original spacing.

const VARIABLE_KEYWORD: String = "var"
const CONSTANT_KEYWORD: String = "const"
const STATIC_KEYWORD: String = "static"
const ANNOTATION_PREFIX: String = "@"
const INFERRED_OPERATOR: String = ":="
const TYPE_SEPARATOR: String = ":"
const ASSIGNMENT_OPERATOR: String = "="
const WHITESPACE_CHARACTERS: String = " \t"
const ALLOWED_TYPE_PUNCTUATION: String = ".[], "
const PROPERTY_ACCESSOR_PATTERN: String = "^\\s*(set|get)\\b"
const NO_INDEX: int = -1

const TEMPLATE_INFERRED_VARIABLE_ID: String = "declare_inferred_variable"
## Annotated, static, bare or unusually spaced declarations that no palette template matches.
const TEMPLATE_DETAILED_DECLARATION_ID: String = "declare_detailed_variable"

const ANNOTATION_PLACEHOLDER: String = "annotation"
const NAME_PLACEHOLDER: String = "name"
const TYPE_PLACEHOLDER: String = "Type"
## The socket expander parses sockets with this placeholder as expressions.
const VALUE_PLACEHOLDER: String = "value"

const TYPE_DISPLAY_SEPARATOR: String = ": "
const ASSIGNMENT_DISPLAY_SEPARATOR: String = " = "
const INFERRED_DISPLAY_SEPARATOR: String = " := "


class DeclarationParts extends RefCounted:
	var keyword: String = ""
	var prefix_span: Vector2i = Vector2i(NO_INDEX, NO_INDEX)
	var name_span: Vector2i = Vector2i(NO_INDEX, NO_INDEX)
	var type_span: Vector2i = Vector2i(NO_INDEX, NO_INDEX)
	var value_span: Vector2i = Vector2i(NO_INDEX, NO_INDEX)
	var is_inferred: bool = false

	func has_prefix() -> bool:
		return prefix_span.x != NO_INDEX

	func has_type() -> bool:
		return type_span.x != NO_INDEX

	func has_value() -> bool:
		return value_span.x != NO_INDEX


## Nullable: null when the statement is not a single-line declaration this block can represent.
func try_classify_declaration(assigned_node_id: int, statement_text: String) -> BetterDotBlocksNode:
	var parts: DeclarationParts = _split_declaration(statement_text)
	if parts == null:
		return null
	return _build_declaration_node(assigned_node_id, statement_text, parts)


## Nullable: null when any part of the statement falls outside the declaration grammar.
func _split_declaration(statement_text: String) -> DeclarationParts:
	var parts: DeclarationParts = DeclarationParts.new()
	var keyword_start_index: int = _scan_prefix(statement_text, parts)
	if keyword_start_index == NO_INDEX:
		return null
	var keyword_end_index: int = _scan_identifier_end(statement_text, keyword_start_index)
	parts.keyword = statement_text.substr(keyword_start_index, keyword_end_index - keyword_start_index)
	if parts.keyword not in [VARIABLE_KEYWORD, CONSTANT_KEYWORD]:
		return null
	var name_start_index: int = _skip_whitespace(statement_text, keyword_end_index)
	if name_start_index == keyword_end_index:
		return null
	var name_end_index: int = _scan_identifier_end(statement_text, name_start_index)
	if name_end_index == name_start_index:
		return null
	parts.name_span = Vector2i(name_start_index, name_end_index)
	return parts if _scan_declaration_tail(statement_text, name_end_index, parts) else null


## Records annotations and "static" as one prefix span; returns where the keyword starts, or -1.
func _scan_prefix(statement_text: String, parts: DeclarationParts) -> int:
	var scan_index: int = 0
	var prefix_end_index: int = NO_INDEX
	while scan_index < statement_text.length():
		var element_end_index: int = _scan_prefix_element_end(statement_text, scan_index)
		if element_end_index == NO_INDEX:
			break
		var next_index: int = _skip_whitespace(statement_text, element_end_index)
		if next_index == element_end_index:
			return NO_INDEX
		prefix_end_index = element_end_index
		scan_index = next_index
	if prefix_end_index != NO_INDEX:
		parts.prefix_span = Vector2i(0, prefix_end_index)
	return scan_index


## End of one "@annotation(...)" or "static" at scan_index, or -1 when none starts there.
func _scan_prefix_element_end(statement_text: String, scan_index: int) -> int:
	var word_end_index: int = _scan_identifier_end(statement_text, scan_index)
	if statement_text.substr(scan_index, word_end_index - scan_index) == STATIC_KEYWORD:
		return word_end_index
	if not statement_text.substr(scan_index).begins_with(ANNOTATION_PREFIX):
		return NO_INDEX
	var annotation_name_end_index: int = _scan_identifier_end(statement_text, scan_index + 1)
	if annotation_name_end_index == scan_index + 1:
		return NO_INDEX
	if not statement_text.substr(annotation_name_end_index).begins_with("("):
		return annotation_name_end_index
	return _scan_balanced_group_end(statement_text, annotation_name_end_index)


func _scan_declaration_tail(statement_text: String, name_end_index: int, parts: DeclarationParts) -> bool:
	var operator_index: int = _skip_whitespace(statement_text, name_end_index)
	var remaining_text: String = statement_text.substr(operator_index)
	if remaining_text.is_empty():
		return true
	if remaining_text.begins_with(INFERRED_OPERATOR):
		parts.is_inferred = true
		return _record_value(statement_text, operator_index + INFERRED_OPERATOR.length(), parts)
	if remaining_text.begins_with(TYPE_SEPARATOR):
		return _record_type_and_value(statement_text, operator_index + TYPE_SEPARATOR.length(), parts)
	if remaining_text.begins_with(ASSIGNMENT_OPERATOR):
		return _record_value(statement_text, operator_index + ASSIGNMENT_OPERATOR.length(), parts)
	return false


func _record_type_and_value(statement_text: String, after_colon_index: int, parts: DeclarationParts) -> bool:
	var type_start_index: int = _skip_whitespace(statement_text, after_colon_index)
	var assignment_index: int = _find_top_level_assignment(statement_text, type_start_index)
	var type_region_end_index: int = statement_text.length() if assignment_index == NO_INDEX else assignment_index
	var type_end_index: int = _trim_trailing_whitespace(statement_text, type_start_index, type_region_end_index)
	if type_end_index <= type_start_index:
		return false
	if not _is_type_text(statement_text.substr(type_start_index, type_end_index - type_start_index)):
		return false
	parts.type_span = Vector2i(type_start_index, type_end_index)
	if assignment_index == NO_INDEX:
		return true
	return _record_value(statement_text, assignment_index + ASSIGNMENT_OPERATOR.length(), parts)


func _record_value(statement_text: String, after_operator_index: int, parts: DeclarationParts) -> bool:
	var value_start_index: int = _skip_whitespace(statement_text, after_operator_index)
	var value_end_index: int = _trim_trailing_whitespace(statement_text, value_start_index, statement_text.length())
	if value_end_index <= value_start_index:
		return false
	var value_text: String = statement_text.substr(value_start_index, value_end_index - value_start_index)
	# "var speed = 1: set = _set_speed" declares an accessor that this block cannot show.
	if _has_property_accessor(value_text):
		return false
	parts.value_span = Vector2i(value_start_index, value_end_index)
	return true


func _has_property_accessor(value_text: String) -> bool:
	var colon_index: int = _find_top_level_character(value_text, TYPE_SEPARATOR, 0)
	if colon_index == NO_INDEX:
		return false
	var accessor_pattern: RegEx = RegEx.create_from_string(PROPERTY_ACCESSOR_PATTERN)
	return accessor_pattern.search(value_text.substr(colon_index + 1)) != null


func _build_declaration_node(
	assigned_node_id: int,
	statement_text: String,
	parts: DeclarationParts
) -> BetterDotBlocksNode:
	var declaration_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	declaration_node.identity.node_id = assigned_node_id
	declaration_node.identity.category_id = BetterDotBlocksPaletteCatalog.CATEGORY_VARIABLES
	declaration_node.content.shape_kind = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	var socket_spans: Array[Vector2i] = []
	var placeholders: Array[String] = []
	_collect_socket_spans(parts, socket_spans, placeholders)
	var code_pattern: String = ""
	var copied_index: int = 0
	for socket_index: int in range(socket_spans.size()):
		var socket_span: Vector2i = socket_spans[socket_index]
		code_pattern += statement_text.substr(copied_index, socket_span.x - copied_index) + "{" + str(socket_index) + "}"
		copied_index = socket_span.y
		declaration_node.content.sockets.append(BetterDotBlocksSocketData.new(
			"socket_" + str(socket_index),
			placeholders[socket_index],
			statement_text.substr(socket_span.x, socket_span.y - socket_span.x)
		))
	declaration_node.content.code_pattern = code_pattern + statement_text.substr(copied_index)
	declaration_node.content.label_segments = _build_display_segments(parts)
	declaration_node.identity.template_id = _resolve_template_id(declaration_node.content.code_pattern, parts)
	return declaration_node


func _collect_socket_spans(
	parts: DeclarationParts,
	socket_spans: Array[Vector2i],
	placeholders: Array[String]
) -> void:
	if parts.has_prefix():
		socket_spans.append(parts.prefix_span)
		placeholders.append(ANNOTATION_PLACEHOLDER)
	socket_spans.append(parts.name_span)
	placeholders.append(NAME_PLACEHOLDER)
	if parts.has_type():
		socket_spans.append(parts.type_span)
		placeholders.append(TYPE_PLACEHOLDER)
	if parts.has_value():
		socket_spans.append(parts.value_span)
		placeholders.append(VALUE_PLACEHOLDER)


## Display text is normalized ("var ", ": ", " = "); only the code pattern keeps odd spacing.
func _build_display_segments(parts: DeclarationParts) -> Array[String]:
	var display_segments: Array[String] = []
	if parts.has_prefix():
		display_segments.append("")
		display_segments.append(" " + parts.keyword + " ")
	else:
		display_segments.append(parts.keyword + " ")
	if parts.has_type():
		display_segments.append(TYPE_DISPLAY_SEPARATOR)
	if parts.has_value():
		display_segments.append(INFERRED_DISPLAY_SEPARATOR if parts.is_inferred else ASSIGNMENT_DISPLAY_SEPARATOR)
	display_segments.append("")
	return display_segments


func _resolve_template_id(code_pattern: String, parts: DeclarationParts) -> String:
	if code_pattern == "var {0} = {1}":
		return BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_DECLARE
	if code_pattern == "var {0}: {1} = {2}":
		return BetterDotBlocksPaletteCatalog.TEMPLATE_VAR_TYPED
	if code_pattern == "const {0} = {1}":
		return BetterDotBlocksPaletteCatalog.TEMPLATE_CONST_DECLARE
	if parts.is_inferred and not parts.has_prefix():
		return TEMPLATE_INFERRED_VARIABLE_ID
	return TEMPLATE_DETAILED_DECLARATION_ID


func _is_type_text(type_text: String) -> bool:
	if not BetterDotBlocksExpressionParser.is_identifier_start(type_text[0]):
		return false
	for character_index: int in range(type_text.length()):
		var current_character: String = type_text[character_index]
		if not BetterDotBlocksExpressionParser.is_identifier_body(current_character) and not ALLOWED_TYPE_PUNCTUATION.contains(current_character):
			return false
	return true


func _find_top_level_assignment(statement_text: String, start_index: int) -> int:
	var assignment_index: int = _find_top_level_character(statement_text, ASSIGNMENT_OPERATOR, start_index)
	if assignment_index == NO_INDEX:
		return NO_INDEX
	if statement_text.substr(assignment_index, 2) == "==":
		return NO_INDEX
	return assignment_index


## First occurrence of character outside strings and brackets, or -1.
func _find_top_level_character(text: String, character: String, start_index: int) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	for character_index: int in range(start_index, text.length()):
		var next_quote: String = BetterDotBlocksGdscriptClassifier._advance_quote_state(text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(text[character_index])
		if nesting_depth == 0 and text[character_index] == character:
			return character_index
	return NO_INDEX


## Index just after the bracket group opening at open_index, or -1 when it never closes.
func _scan_balanced_group_end(text: String, open_index: int) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	for character_index: int in range(open_index, text.length()):
		var next_quote: String = BetterDotBlocksGdscriptClassifier._advance_quote_state(text, character_index, active_quote)
		var was_inside_quote: bool = not active_quote.is_empty() or not next_quote.is_empty()
		active_quote = next_quote
		if was_inside_quote:
			continue
		nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(text[character_index])
		if nesting_depth == 0:
			return character_index + 1
	return NO_INDEX


func _scan_identifier_end(text: String, start_index: int) -> int:
	if start_index >= text.length() or not BetterDotBlocksExpressionParser.is_identifier_start(text[start_index]):
		return start_index
	var end_index: int = start_index + 1
	while end_index < text.length() and BetterDotBlocksExpressionParser.is_identifier_body(text[end_index]):
		end_index += 1
	return end_index


func _skip_whitespace(text: String, start_index: int) -> int:
	var end_index: int = start_index
	while end_index < text.length() and WHITESPACE_CHARACTERS.contains(text[end_index]):
		end_index += 1
	return end_index


func _trim_trailing_whitespace(text: String, start_index: int, end_index: int) -> int:
	var trimmed_end_index: int = end_index
	while trimmed_end_index > start_index and WHITESPACE_CHARACTERS.contains(text[trimmed_end_index - 1]):
		trimmed_end_index -= 1
	return trimmed_end_index
