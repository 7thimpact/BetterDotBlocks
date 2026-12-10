@tool
class_name BetterDotBlocksYamlDocumentReader
extends RefCounted
## Reads the small YAML subset BDBC v2 preset files use into nested Dictionaries, Arrays and Strings.
##
## Supported: indented block mappings, `key: value`, `|` block scalars, flow maps `{a: 1, b: 2}`,
## flow lists `[a, b]`, full-line and ` # inline` comments, and quoted keys. Scalar values are
## returned verbatim (quotes kept), because preset values are GDScript code, where quotes matter.
## A null value (`~`, `null` or nothing after the colon) is returned as null.

const SPACES_PER_TAB_COUNT: int = 2
const BLOCK_SCALAR_INDICATORS: Array[String] = ["|", "|-", "|+"]


class SourceLine extends RefCounted:
	var indent_spaces: int = 0
	var text: String = ""
	var raw_text: String = ""


var _lines: Array[SourceLine] = []
var _cursor_index: int = 0


func read_document(source_text: String) -> Dictionary:
	_lines.clear()
	_cursor_index = 0
	for raw_line: String in source_text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
		var source_line: SourceLine = SourceLine.new()
		source_line.raw_text = raw_line
		source_line.indent_spaces = count_indent_spaces(raw_line)
		source_line.text = raw_line.strip_edges()
		_lines.append(source_line)
	return _read_mapping(0)


func _read_mapping(minimum_indent_spaces: int) -> Dictionary:
	var values_by_key: Dictionary = {}
	var mapping_indent_spaces: int = -1
	while _skip_to_next_content_line():
		var source_line: SourceLine = _lines[_cursor_index]
		if source_line.indent_spaces < minimum_indent_spaces:
			break
		if mapping_indent_spaces < 0:
			mapping_indent_spaces = source_line.indent_spaces
		if source_line.indent_spaces != mapping_indent_spaces:
			break
		_cursor_index += 1
		_read_mapping_entry(source_line, values_by_key)
	return values_by_key


func _read_mapping_entry(source_line: SourceLine, values_by_key: Dictionary) -> void:
	var colon_index: int = find_mapping_colon_index(source_line.text)
	if colon_index < 0:
		return
	var key_text: String = unquote_scalar(source_line.text.substr(0, colon_index))
	var value_text: String = strip_inline_comment(source_line.text.substr(colon_index + 1))
	if BLOCK_SCALAR_INDICATORS.has(value_text):
		values_by_key[key_text] = _read_block_scalar(source_line.indent_spaces)
		return
	if not value_text.is_empty():
		values_by_key[key_text] = parse_inline_value(value_text)
		return
	if _skip_to_next_content_line() and _lines[_cursor_index].indent_spaces > source_line.indent_spaces:
		values_by_key[key_text] = _read_mapping(_lines[_cursor_index].indent_spaces)
		return
	values_by_key[key_text] = null


## Keeps the lines' indentation relative to the least indented one, and their comments.
func _read_block_scalar(owner_indent_spaces: int) -> String:
	var body_lines: Array[SourceLine] = []
	while _cursor_index < _lines.size():
		var source_line: SourceLine = _lines[_cursor_index]
		if not source_line.text.is_empty() and source_line.indent_spaces <= owner_indent_spaces:
			break
		body_lines.append(source_line)
		_cursor_index += 1
	while not body_lines.is_empty() and body_lines[body_lines.size() - 1].text.is_empty():
		body_lines.pop_back()
	var common_indent_spaces: int = 1 << 30
	for body_line: SourceLine in body_lines:
		if not body_line.text.is_empty():
			common_indent_spaces = mini(common_indent_spaces, body_line.indent_spaces)
	var dedented_lines: PackedStringArray = []
	for body_line: SourceLine in body_lines:
		dedented_lines.append(strip_indent_spaces(body_line.raw_text, common_indent_spaces).strip_edges(false, true))
	return "\n".join(dedented_lines)


func _skip_to_next_content_line() -> bool:
	while _cursor_index < _lines.size():
		var line_text: String = _lines[_cursor_index].text
		if not line_text.is_empty() and not line_text.begins_with("#"):
			return true
		_cursor_index += 1
	return false


## Flow maps and lists become Dictionaries and Arrays; anything else is returned as written.
static func parse_inline_value(value_text: String) -> Variant:
	if value_text == "~" or value_text.to_lower() == "null":
		return null
	if value_text.begins_with("{") and value_text.ends_with("}"):
		var entries_by_key: Dictionary = {}
		for entry_text: String in split_top_level(value_text.substr(1, value_text.length() - 2)):
			var colon_index: int = find_mapping_colon_index(entry_text)
			if colon_index >= 0:
				entries_by_key[unquote_scalar(entry_text.substr(0, colon_index))] = entry_text.substr(colon_index + 1).strip_edges()
		return entries_by_key
	if value_text.begins_with("[") and value_text.ends_with("]"):
		var items: Array = []
		for item_text: String in split_top_level(value_text.substr(1, value_text.length() - 2)):
			items.append(unquote_scalar(item_text))
		return items
	return value_text


## Splits on commas outside quotes and brackets, so `{text: "a, b", size: Vector2(1, 2)}` keeps both values.
static func split_top_level(list_text: String) -> PackedStringArray:
	var parts: PackedStringArray = []
	var nesting_depth: int = 0
	var active_quote: String = ""
	var part_start_index: int = 0
	for character_index: int in range(list_text.length()):
		var current_character: String = list_text[character_index]
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(list_text, character_index, active_quote)
		if not active_quote.is_empty() or current_character == "\"" or current_character == "'":
			continue
		nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(current_character)
		if current_character == "," and nesting_depth == 0:
			parts.append(list_text.substr(part_start_index, character_index - part_start_index).strip_edges())
			part_start_index = character_index + 1
	var last_part: String = list_text.substr(part_start_index).strip_edges()
	if not last_part.is_empty():
		parts.append(last_part)
	return parts


## The `:` that ends a key: followed by whitespace or the line end, and outside quotes and brackets.
static func find_mapping_colon_index(line_text: String) -> int:
	var nesting_depth: int = 0
	var active_quote: String = ""
	for character_index: int in range(line_text.length()):
		var current_character: String = line_text[character_index]
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(line_text, character_index, active_quote)
		if not active_quote.is_empty() or current_character == "\"" or current_character == "'":
			continue
		nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(current_character)
		if current_character != ":" or nesting_depth > 0:
			continue
		var is_at_end: bool = character_index + 1 >= line_text.length()
		if is_at_end or line_text[character_index + 1] == " " or line_text[character_index + 1] == "\t":
			return character_index
	return -1


## A ` #` outside quotes and brackets starts a comment, so `Color("#ff0000")` and
## `{color: #ff0000}` stay values.
static func strip_inline_comment(value_text: String) -> String:
	var active_quote: String = ""
	var nesting_depth: int = 0
	for character_index: int in range(value_text.length()):
		var current_character: String = value_text[character_index]
		active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(value_text, character_index, active_quote)
		if not active_quote.is_empty() or current_character == "\"" or current_character == "'":
			continue
		nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(current_character)
		if current_character != "#" or nesting_depth > 0:
			continue
		if character_index == 0 or value_text[character_index - 1] == " " or value_text[character_index - 1] == "\t":
			return value_text.substr(0, character_index).strip_edges()
	return value_text.strip_edges()


static func unquote_scalar(scalar_text: String) -> String:
	var trimmed_text: String = scalar_text.strip_edges()
	var is_quoted: bool = trimmed_text.length() >= 2 and (
		(trimmed_text.begins_with("\"") and trimmed_text.ends_with("\""))
		or (trimmed_text.begins_with("'") and trimmed_text.ends_with("'"))
	)
	if not is_quoted:
		return trimmed_text
	var inner_text: String = trimmed_text.substr(1, trimmed_text.length() - 2)
	if trimmed_text.begins_with("'"):
		return inner_text.replace("''", "'")
	return inner_text.replace("\\\"", "\"").replace("\\\\", "\\")


static func count_indent_spaces(raw_line: String) -> int:
	var indent_spaces: int = 0
	for character_index: int in range(raw_line.length()):
		if raw_line[character_index] == " ":
			indent_spaces += 1
			continue
		if raw_line[character_index] == "\t":
			indent_spaces += SPACES_PER_TAB_COUNT
			continue
		break
	return indent_spaces


static func strip_indent_spaces(raw_line: String, indent_spaces_to_remove: int) -> String:
	var removed_spaces: int = 0
	var slice_index: int = 0
	while slice_index < raw_line.length() and removed_spaces < indent_spaces_to_remove:
		var current_character: String = raw_line[slice_index]
		if current_character != " " and current_character != "\t":
			break
		removed_spaces += SPACES_PER_TAB_COUNT if current_character == "\t" else 1
		slice_index += 1
	return raw_line.substr(slice_index)
