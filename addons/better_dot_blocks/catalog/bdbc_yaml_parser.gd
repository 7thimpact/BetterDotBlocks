@tool
class_name BetterDotBlocksYamlParser
extends RefCounted
## Pure-GDScript parser for BetterDotBlocks (BDBC) YAML block preset files.

const DEFAULT_PRESET_NAME: String = "custom_preset"
const BDBC_HEADER_KEY: String = "bdbc"
const CATEGORIES_SECTION_KEY: String = "categories"

const NODE_TAG_NODE_2D: String = "Node2D"
const NODE_TAG_CHARACTER_BODY_2D: String = "CharacterBody2D"
const NODE_TAG_NODE_3D: String = "Node3D"
const NODE_TAG_CHARACTER_BODY_3D: String = "CharacterBody3D"

const INPUT_MARKER_PREFIX: String = "[INPUT,"
const INPUT_MARKER_SUFFIX: String = "]"
const EMPTY_SOCKET_TOKEN: String = "()"
const DROPDOWN_SOCKET_TOKEN: String = "(v)"
const COMPANION_ELSE_KEY_FRAGMENT: String = "else ()"

const SPACES_PER_TAB_INDENT_COUNT: int = 2
const GDSCRIPT_SPACES_PER_INDENT_LEVEL_COUNT: int = 4
const HASH_SIGNATURE_CHARACTER_COUNT: int = 8
const MAXIMUM_TOOLTIP_NOTE_CHARACTER_COUNT: int = 140
const LARGE_INDENT_SENTINEL_SPACES: int = 999999


class ParsedCategoryGroup extends RefCounted:
	var category_id: String = ""
	var display_title: String = ""
	var node_filter_tag: String = BetterDotBlocksPaletteCategory.FILTER_TAG_CUSTOM
	var source_preset_name: String = DEFAULT_PRESET_NAME
	var templates: Array[BetterDotBlocksTemplate] = []


class ParsedPresetResult extends RefCounted:
	var is_bdbc_preset: bool = false
	var source_preset_name: String = DEFAULT_PRESET_NAME
	var category_groups: Array[ParsedCategoryGroup] = []


class KeyValueLine extends RefCounted:
	var is_valid: bool = false
	var indent_spaces: int = 0
	var key_text: String = ""
	var raw_value: String = ""
	var inline_comment: String = ""


class ValueCommentSplit extends RefCounted:
	var raw_value: String = ""
	var inline_comment: String = ""


class MultilineScalarCapture extends RefCounted:
	var code_lines: Array[String] = []
	var next_line_index: int = 0


class ParsedSnippetTokens extends RefCounted:
	var label_segments: Array[String] = []
	var default_socket_values: Array[String] = []
	var code_pattern: String = ""
	var expanded_preview_code: String = ""
	## v2 only: the input name behind each socket, so palette slots can be matched by name.
	var input_names: Array[String] = []


func parse_yaml_file(file_path: String) -> ParsedPresetResult:
	var resolved_preset_name: String = _extract_preset_name_from_path(file_path)
	if not FileAccess.file_exists(file_path):
		return ParsedPresetResult.new()
	var file_handle: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file_handle == null:
		return ParsedPresetResult.new()
	var yaml_source_text: String = file_handle.get_as_text()
	return parse_yaml_text(yaml_source_text, resolved_preset_name)


func parse_yaml_text(
	yaml_source_text: String,
	source_preset_name: String = DEFAULT_PRESET_NAME
) -> ParsedPresetResult:
	var result: ParsedPresetResult = ParsedPresetResult.new()
	result.source_preset_name = (
		DEFAULT_PRESET_NAME if source_preset_name.is_empty() else source_preset_name
	)
	if is_version_two_text(yaml_source_text):
		return BetterDotBlocksYamlV2Loader.new().load_text(yaml_source_text, result.source_preset_name)
	var normalized_text: String = yaml_source_text.replace("\r\n", "\n").replace("\r", "\n")
	var source_lines: PackedStringArray = normalized_text.split("\n")
	if not _has_enabled_bdbc_flag(source_lines):
		return result

	result.is_bdbc_preset = true
	_parse_categories_section(source_lines, result)
	return result


## `BDBC: 2` files use the compact format read by BetterDotBlocksYamlV2Loader.
static func is_version_two_text(yaml_source_text: String) -> bool:
	var header_pattern: RegEx = RegEx.create_from_string("(?m)^BDBC:\\s*[\"']?2[\"']?\\s*(#.*)?$")
	return header_pattern.search(yaml_source_text) != null


static func convert_category_title_to_id(display_title: String) -> String:
	var generated_slug: String = _slugify_ascii_identifier(display_title)
	if generated_slug.is_empty():
		return "custom_category"
	return generated_slug


static func infer_node_filter_tag(display_title: String) -> String:
	var trimmed_title: String = display_title.strip_edges()
	if trimmed_title.ends_with(" CharacterBody2D"):
		return NODE_TAG_CHARACTER_BODY_2D
	if trimmed_title.ends_with(" CharacterBody3D"):
		return NODE_TAG_CHARACTER_BODY_3D
	if trimmed_title.ends_with(" Node2D"):
		return NODE_TAG_NODE_2D
	if trimmed_title.ends_with(" Node3D"):
		return NODE_TAG_NODE_3D
	return BetterDotBlocksPaletteCategory.FILTER_TAG_CUSTOM


static func build_template_id(category_id: String, display_key: String) -> String:
	var key_slug: String = _slugify_ascii_identifier(display_key)
	if key_slug.is_empty():
		key_slug = "block"
	var composite_key: String = category_id + "::" + display_key
	var hash_signature: String = composite_key.md5_text().substr(
		0,
		HASH_SIGNATURE_CHARACTER_COUNT
	)
	return "yaml_" + category_id + "_" + key_slug + "_" + hash_signature


func _parse_categories_section(
	source_lines: PackedStringArray,
	result: ParsedPresetResult
) -> void:
	var is_inside_categories: bool = false
	var category_indent_spaces: int = -1
	var active_group: ParsedCategoryGroup = null
	var groups_by_id: Dictionary = {}
	var line_index: int = 0

	while line_index < source_lines.size():
		var parsed_line: KeyValueLine = _parse_key_value_line(source_lines[line_index])
		if not parsed_line.is_valid:
			line_index += 1
			continue
		if parsed_line.indent_spaces == 0:
			is_inside_categories = (parsed_line.key_text.to_lower() == CATEGORIES_SECTION_KEY)
			active_group = null
			line_index += 1
			continue
		if not is_inside_categories:
			line_index += 1
			continue
		if category_indent_spaces < 0:
			category_indent_spaces = parsed_line.indent_spaces
		if parsed_line.indent_spaces <= category_indent_spaces:
			category_indent_spaces = parsed_line.indent_spaces
			active_group = _get_or_create_category_group(
				parsed_line.key_text,
				result,
				groups_by_id
			)
			line_index += 1
			continue
		line_index = _consume_block_entry(
			source_lines,
			line_index,
			parsed_line,
			active_group
		)


func _get_or_create_category_group(
	display_title: String,
	result: ParsedPresetResult,
	groups_by_id: Dictionary
) -> ParsedCategoryGroup:
	var category_id: String = convert_category_title_to_id(display_title)
	if groups_by_id.has(category_id):
		return groups_by_id[category_id] as ParsedCategoryGroup

	var created_group: ParsedCategoryGroup = ParsedCategoryGroup.new()
	created_group.category_id = category_id
	created_group.display_title = display_title.strip_edges()
	created_group.node_filter_tag = infer_node_filter_tag(created_group.display_title)
	created_group.source_preset_name = result.source_preset_name
	groups_by_id[category_id] = created_group
	result.category_groups.append(created_group)
	return created_group


func _consume_block_entry(
	source_lines: PackedStringArray,
	entry_line_index: int,
	parsed_line: KeyValueLine,
	active_group: ParsedCategoryGroup
) -> int:
	if active_group == null:
		return entry_line_index + 1

	if _is_block_scalar_indicator(parsed_line.raw_value):
		var capture: MultilineScalarCapture = _collect_multiline_scalar_lines(
			source_lines,
			entry_line_index + 1,
			parsed_line.indent_spaces
		)
		var multiline_template: BetterDotBlocksTemplate = _build_template_from_multiline(
			active_group,
			parsed_line.key_text,
			capture.code_lines,
			parsed_line.inline_comment
		)
		if multiline_template != null:
			active_group.templates.append(multiline_template)
		return capture.next_line_index

	var single_template: BetterDotBlocksTemplate = _build_template_from_scalar(
		active_group,
		parsed_line.key_text,
		parsed_line.raw_value,
		parsed_line.inline_comment
	)
	if single_template != null:
		active_group.templates.append(single_template)
	return entry_line_index + 1


func _build_template_from_multiline(
	category_group: ParsedCategoryGroup,
	display_key: String,
	code_lines: Array[String],
	inline_comment: String
) -> BetterDotBlocksTemplate:
	if code_lines.is_empty():
		return null
	if code_lines.size() == 1:
		var single_line_split: ValueCommentSplit = _split_inline_comment(code_lines[0])
		var merged_comment: String = inline_comment
		if merged_comment.is_empty():
			merged_comment = single_line_split.inline_comment
		return _build_single_line_template(
			category_group,
			display_key,
			single_line_split.raw_value,
			merged_comment
		)

	var cleaned_lines: Array[String] = _strip_comments_from_multiline_lines(code_lines)
	var snippet_tokens: ParsedSnippetTokens = _parse_snippet_tokens("\n".join(cleaned_lines))
	return build_multiline_template_from_tokens(category_group, display_key, cleaned_lines, snippet_tokens, inline_comment)


## Shared by v1 and v2 presets once their code is split into sockets.
func build_multiline_template_from_tokens(
	category_group: ParsedCategoryGroup,
	display_key: String,
	cleaned_lines: Array[String],
	snippet_tokens: ParsedSnippetTokens,
	inline_comment: String
) -> BetterDotBlocksTemplate:
	var is_single_opener: bool = is_single_compound_opener(cleaned_lines)
	var template: BetterDotBlocksTemplate = _populate_common_template_fields(
		category_group,
		display_key,
		snippet_tokens,
		(
			BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT
			if is_single_opener
			else BetterDotBlocksTemplate.ShapeKind.STATEMENT
		),
		inline_comment
	)
	# Drawn and dragged as a C-block, so users see where their blocks go, e.g. under forever's frame wait.
	template.structure.has_indent_body = is_single_opener
	template.format.multiline_expansion_source = snippet_tokens.expanded_preview_code
	return template


## True when the lines form one block opener (ending in ':') whose other lines are all its body.
static func is_single_compound_opener(code_lines: Array[String]) -> bool:
	if code_lines.size() < 2 or not code_lines[0].strip_edges().ends_with(":"):
		return false
	var opener_indent_length: int = _measure_indent_length(code_lines[0])
	for body_line: String in code_lines.slice(1):
		if body_line.strip_edges().is_empty():
			continue
		if _measure_indent_length(body_line) <= opener_indent_length:
			return false
	return true


static func _measure_indent_length(code_line: String) -> int:
	return code_line.length() - code_line.lstrip(" \t").length()


func _build_template_from_scalar(
	category_group: ParsedCategoryGroup,
	display_key: String,
	raw_value: String,
	inline_comment: String
) -> BetterDotBlocksTemplate:
	if _is_null_yaml_scalar(raw_value):
		var event_hat_snippet: String = _resolve_null_event_hat_snippet(display_key)
		if event_hat_snippet.is_empty():
			return null
		return _build_single_line_template(
			category_group,
			display_key,
			event_hat_snippet,
			inline_comment
		)

	var unquoted_snippet: String = _unquote_yaml_scalar(raw_value)
	if unquoted_snippet.is_empty():
		unquoted_snippet = '""'
	return _build_single_line_template(
		category_group,
		display_key,
		unquoted_snippet,
		inline_comment
	)


func _build_single_line_template(
	category_group: ParsedCategoryGroup,
	display_key: String,
	gdscript_snippet: String,
	inline_comment: String
) -> BetterDotBlocksTemplate:
	var trimmed_snippet: String = gdscript_snippet.strip_edges()
	if trimmed_snippet.is_empty():
		return null

	var shape_kind: int = _determine_single_line_shape_kind(
		category_group.display_title,
		display_key,
		trimmed_snippet,
		inline_comment
	)
	return build_single_line_template_from_tokens(
		category_group, display_key, _parse_snippet_tokens(trimmed_snippet), shape_kind, inline_comment
	)


## Shared by v1 and v2 presets once their code is split into sockets.
func build_single_line_template_from_tokens(
	category_group: ParsedCategoryGroup,
	display_key: String,
	snippet_tokens: ParsedSnippetTokens,
	shape_kind: int,
	inline_comment: String
) -> BetterDotBlocksTemplate:
	var template: BetterDotBlocksTemplate = _populate_common_template_fields(
		category_group,
		display_key,
		snippet_tokens,
		shape_kind,
		inline_comment
	)
	var is_compound: bool = (shape_kind == BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT)
	template.structure.has_indent_body = is_compound
	if is_compound and display_key.to_lower().contains(COMPANION_ELSE_KEY_FRAGMENT):
		template.structure.spawns_companion_else_block = true
	return template


func _populate_common_template_fields(
	category_group: ParsedCategoryGroup,
	display_key: String,
	snippet_tokens: ParsedSnippetTokens,
	shape_kind: int,
	inline_comment: String
) -> BetterDotBlocksTemplate:
	var template: BetterDotBlocksTemplate = BetterDotBlocksTemplate.new()
	var template_identity: BetterDotBlocksTemplate.TemplateIdentity = template.identity
	var template_format: BetterDotBlocksTemplate.TemplateFormat = template.format

	template_identity.template_id = build_template_id(category_group.category_id, display_key)
	template_identity.category_id = category_group.category_id
	template_identity.shape_kind = shape_kind

	var socket_defaults: Array[String] = snippet_tokens.default_socket_values
	template_format.palette_label_segments = _build_palette_label_segments(
		display_key,
		socket_defaults.size()
	)
	template_format.label_segments = snippet_tokens.label_segments
	template_format.default_socket_values = socket_defaults
	template_format.socket_placeholders = socket_defaults.duplicate()
	template_format.code_pattern = snippet_tokens.code_pattern
	template_format.tooltip_summary = _format_tooltip_summary(
		snippet_tokens.expanded_preview_code,
		inline_comment
	)
	return template


func _has_enabled_bdbc_flag(source_lines: PackedStringArray) -> bool:
	for raw_line: String in source_lines:
		var parsed_line: KeyValueLine = _parse_key_value_line(raw_line)
		if not parsed_line.is_valid or parsed_line.indent_spaces != 0:
			continue
		if parsed_line.key_text.to_lower() != BDBC_HEADER_KEY:
			continue
		var normalized_flag: String = _unquote_yaml_scalar(parsed_line.raw_value).to_lower()
		return normalized_flag == "true" or normalized_flag == "yes"
	return false


func _collect_multiline_scalar_lines(
	source_lines: PackedStringArray,
	start_line_index: int,
	entry_indent_spaces: int
) -> MultilineScalarCapture:
	var capture: MultilineScalarCapture = MultilineScalarCapture.new()
	var raw_body_lines: Array[String] = []
	var scan_index: int = start_line_index

	while scan_index < source_lines.size():
		var candidate_line: String = source_lines[scan_index]
		var trimmed_candidate: String = candidate_line.strip_edges()
		if trimmed_candidate.is_empty():
			scan_index += 1
			continue
		var candidate_indent: int = _count_leading_indent_spaces(candidate_line)
		if candidate_indent <= entry_indent_spaces:
			break
		scan_index += 1
		if trimmed_candidate.begins_with("#"):
			continue
		raw_body_lines.append(candidate_line)

	capture.next_line_index = scan_index
	capture.code_lines = _dedent_and_tabify_lines(raw_body_lines)
	return capture


func _dedent_and_tabify_lines(raw_body_lines: Array[String]) -> Array[String]:
	var formatted_lines: Array[String] = []
	if raw_body_lines.is_empty():
		return formatted_lines

	var minimum_indent_spaces: int = LARGE_INDENT_SENTINEL_SPACES
	for body_line: String in raw_body_lines:
		minimum_indent_spaces = mini(
			minimum_indent_spaces,
			_count_leading_indent_spaces(body_line)
		)

	for body_line: String in raw_body_lines:
		var dedented_line: String = _strip_leading_spaces(body_line, minimum_indent_spaces)
		var right_trimmed_line: String = dedented_line.strip_edges(false, true)
		formatted_lines.append(_convert_leading_spaces_to_tabs(right_trimmed_line))
	return formatted_lines


func _strip_comments_from_multiline_lines(code_lines: Array[String]) -> Array[String]:
	var cleaned_lines: Array[String] = []
	for code_line: String in code_lines:
		var leading_tabs_count: int = _count_leading_tabs(code_line)
		var tab_prefix: String = "\t".repeat(leading_tabs_count)
		var line_body: String = code_line.substr(leading_tabs_count)
		var split_part: ValueCommentSplit = _split_inline_comment(line_body)
		if not split_part.raw_value.is_empty():
			cleaned_lines.append(tab_prefix + split_part.raw_value)
	return cleaned_lines


static func _parse_snippet_tokens(snippet_text: String) -> ParsedSnippetTokens:
	var parsed: ParsedSnippetTokens = ParsedSnippetTokens.new()
	var cursor_index: int = 0
	var socket_index: int = 0

	while cursor_index <= snippet_text.length():
		var marker_open_index: int = snippet_text.find(INPUT_MARKER_PREFIX, cursor_index)
		if marker_open_index < 0:
			break
		var value_start_index: int = marker_open_index + INPUT_MARKER_PREFIX.length()
		var marker_close_index: int = snippet_text.find(INPUT_MARKER_SUFFIX, value_start_index)
		if marker_close_index < 0:
			break

		var has_wrapping_parentheses: bool = _has_wrapping_marker_parentheses(
			snippet_text,
			marker_open_index,
			marker_close_index,
			cursor_index
		)
		var token_start_index: int = (
			marker_open_index - 1 if has_wrapping_parentheses else marker_open_index
		)
		var token_end_index: int = (
			marker_close_index + 2 if has_wrapping_parentheses else marker_close_index + 1
		)
		var prefix_segment: String = snippet_text.substr(
			cursor_index,
			token_start_index - cursor_index
		)
		var default_value: String = snippet_text.substr(
			value_start_index,
			marker_close_index - value_start_index
		)

		parsed.label_segments.append(prefix_segment)
		parsed.default_socket_values.append(default_value)
		parsed.code_pattern += prefix_segment + "{" + str(socket_index) + "}"
		parsed.expanded_preview_code += prefix_segment + default_value
		cursor_index = token_end_index
		socket_index += 1

	var trailing_segment: String = snippet_text.substr(cursor_index)
	parsed.label_segments.append(trailing_segment)
	parsed.code_pattern += trailing_segment
	parsed.expanded_preview_code += trailing_segment
	return parsed


static func _has_wrapping_marker_parentheses(
	snippet_text: String,
	marker_open_index: int,
	marker_close_index: int,
	lower_bound_index: int
) -> bool:
	if marker_open_index <= lower_bound_index:
		return false
	if marker_close_index + 1 >= snippet_text.length():
		return false
	if snippet_text[marker_open_index - 1] != "(" or snippet_text[marker_close_index + 1] != ")":
		return false

	var parenthesis_index: int = marker_open_index - 1
	if _is_index_inside_quotes(snippet_text, parenthesis_index):
		return true
	if parenthesis_index > 0 and _is_identifier_character(snippet_text[parenthesis_index - 1]):
		return false
	return true


static func _build_palette_label_segments(
	display_key: String,
	socket_count: int
) -> Array[String]:
	var segments: Array[String] = []
	if socket_count <= 0:
		segments.append(display_key)
		return segments

	var cursor_index: int = 0
	var matched_slots_count: int = 0
	while matched_slots_count < socket_count:
		var slot_offset: Vector2i = _find_next_display_slot(display_key, cursor_index)
		if slot_offset.x < 0:
			break
		segments.append(display_key.substr(cursor_index, slot_offset.x - cursor_index))
		cursor_index = slot_offset.x + slot_offset.y
		matched_slots_count += 1

	segments.append(display_key.substr(cursor_index))
	while segments.size() < socket_count + 1:
		var last_index: int = segments.size() - 1
		if not segments[last_index].is_empty() and not segments[last_index].ends_with(" "):
			segments[last_index] = segments[last_index] + " "
		segments.append("")
	return segments


static func _find_next_display_slot(display_key: String, start_index: int) -> Vector2i:
	var empty_slot_index: int = display_key.find(EMPTY_SOCKET_TOKEN, start_index)
	var dropdown_slot_index: int = display_key.find(DROPDOWN_SOCKET_TOKEN, start_index)
	if empty_slot_index < 0 and dropdown_slot_index < 0:
		return Vector2i(-1, 0)
	if empty_slot_index >= 0 and (dropdown_slot_index < 0 or empty_slot_index < dropdown_slot_index):
		return Vector2i(empty_slot_index, EMPTY_SOCKET_TOKEN.length())
	return Vector2i(dropdown_slot_index, DROPDOWN_SOCKET_TOKEN.length())


static func _determine_single_line_shape_kind(
	category_display_title: String,
	display_key: String,
	gdscript_snippet: String,
	inline_comment: String
) -> int:
	if gdscript_snippet.ends_with(":"):
		return BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT
	if category_display_title.strip_edges().to_lower().begins_with("operators"):
		return BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	# Only a leading "reporter" marks a value block; comments may mention other reporters in passing.
	if inline_comment.strip_edges().to_lower().begins_with("reporter"):
		return BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	if display_key.strip_edges().ends_with("?"):
		return BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	return BetterDotBlocksTemplate.ShapeKind.STATEMENT


static func _resolve_null_event_hat_snippet(display_key: String) -> String:
	var normalized_key: String = display_key.strip_edges().to_lower()
	if (
		normalized_key == "when blue flag clicked"
		or normalized_key.ends_with(" when blue flag clicked")
	):
		return "func _ready() -> void:"
	if normalized_key == "always" or normalized_key.ends_with(" always"):
		return "func _process(delta_seconds: float) -> void:"
	if normalized_key == "when i receive ()" or normalized_key.ends_with(" when i receive ()"):
		return "func on_broadcast() -> void:"
	return ""


static func _format_tooltip_summary(
	expanded_preview_code: String,
	inline_comment: String
) -> String:
	var summary_prefix: String = (
		"GDScript:\n" + expanded_preview_code
		if expanded_preview_code.contains("\n")
		else "GDScript: " + expanded_preview_code
	)
	if inline_comment.is_empty():
		return summary_prefix
	var trimmed_note: String = inline_comment.strip_edges()
	if trimmed_note.length() > MAXIMUM_TOOLTIP_NOTE_CHARACTER_COUNT:
		trimmed_note = trimmed_note.substr(0, MAXIMUM_TOOLTIP_NOTE_CHARACTER_COUNT - 3) + "..."
	return summary_prefix + "\nNote: " + trimmed_note


static func _parse_key_value_line(raw_line: String) -> KeyValueLine:
	var parsed: KeyValueLine = KeyValueLine.new()
	parsed.indent_spaces = _count_leading_indent_spaces(raw_line)
	var trimmed_line: String = raw_line.strip_edges()
	if trimmed_line.is_empty() or trimmed_line.begins_with("#"):
		return parsed

	var colon_index: int = _find_mapping_colon_index(trimmed_line)
	if colon_index < 0:
		return parsed

	var raw_key: String = trimmed_line.substr(0, colon_index).strip_edges()
	var remainder: String = trimmed_line.substr(colon_index + 1).strip_edges()
	var value_split: ValueCommentSplit = _split_inline_comment(remainder)

	parsed.is_valid = true
	parsed.key_text = _unquote_yaml_scalar(raw_key)
	parsed.raw_value = value_split.raw_value
	parsed.inline_comment = value_split.inline_comment
	return parsed


static func _find_mapping_colon_index(trimmed_line: String) -> int:
	var active_quote: String = ""
	var is_escaped: bool = false
	var character_count: int = trimmed_line.length()

	for character_index in range(character_count):
		var current_character: String = trimmed_line[character_index]
		if is_escaped:
			is_escaped = false
			continue
		if active_quote == '"' and current_character == "\\":
			is_escaped = true
			continue
		if not active_quote.is_empty():
			if current_character == active_quote:
				active_quote = ""
			continue
		if current_character == '"' or current_character == "'":
			active_quote = current_character
			continue
		if current_character == ":" and _is_mapping_colon_boundary(trimmed_line, character_index):
			return character_index
	return -1


static func _is_mapping_colon_boundary(trimmed_line: String, colon_index: int) -> bool:
	if colon_index + 1 >= trimmed_line.length():
		return true
	var following_character: String = trimmed_line[colon_index + 1]
	return following_character == " " or following_character == "\t"


static func _split_inline_comment(value_with_optional_comment: String) -> ValueCommentSplit:
	var result: ValueCommentSplit = ValueCommentSplit.new()
	var active_quote: String = ""
	var is_escaped: bool = false
	var text_length: int = value_with_optional_comment.length()

	for character_index in range(text_length):
		var current_character: String = value_with_optional_comment[character_index]
		if is_escaped:
			is_escaped = false
			continue
		if active_quote == '"' and current_character == "\\":
			is_escaped = true
			continue
		if not active_quote.is_empty():
			if current_character == active_quote:
				active_quote = ""
			continue
		if current_character == '"' or current_character == "'":
			active_quote = current_character
			continue
		if (
			current_character == "#"
			and _has_comment_whitespace_prefix(value_with_optional_comment, character_index)
		):
			result.raw_value = value_with_optional_comment.substr(0, character_index).strip_edges()
			result.inline_comment = value_with_optional_comment.substr(
				character_index + 1
			).strip_edges()
			return result

	result.raw_value = value_with_optional_comment.strip_edges()
	return result


static func _has_comment_whitespace_prefix(source_text: String, hash_index: int) -> bool:
	if hash_index <= 0:
		return true
	var preceding_character: String = source_text[hash_index - 1]
	return preceding_character == " " or preceding_character == "\t"


static func _unquote_yaml_scalar(raw_scalar: String) -> String:
	var trimmed_scalar: String = raw_scalar.strip_edges()
	if _is_wrapped_in_double_quotes(trimmed_scalar):
		var inner_double_quoted: String = trimmed_scalar.substr(1, trimmed_scalar.length() - 2)
		return _unescape_yaml_double_quoted_text(inner_double_quoted)
	if _is_wrapped_in_single_quotes(trimmed_scalar):
		var inner_single_quoted: String = trimmed_scalar.substr(1, trimmed_scalar.length() - 2)
		return inner_single_quoted.replace("''", "'")
	return trimmed_scalar


static func _is_wrapped_in_double_quotes(scalar_text: String) -> bool:
	if scalar_text.length() < 2:
		return false
	if not scalar_text.begins_with('"') or not scalar_text.ends_with('"'):
		return false

	var is_escaped: bool = false
	var last_index: int = scalar_text.length() - 1
	for character_index in range(1, last_index):
		var current_character: String = scalar_text[character_index]
		if is_escaped:
			is_escaped = false
			continue
		if current_character == "\\":
			is_escaped = true
			continue
		if current_character == '"':
			return false
	return not is_escaped


static func _is_wrapped_in_single_quotes(scalar_text: String) -> bool:
	if scalar_text.length() < 2:
		return false
	if not scalar_text.begins_with("'") or not scalar_text.ends_with("'"):
		return false

	var character_index: int = 1
	var last_index: int = scalar_text.length() - 1
	while character_index < last_index:
		if scalar_text[character_index] != "'":
			character_index += 1
			continue
		if character_index + 1 < last_index and scalar_text[character_index + 1] == "'":
			character_index += 2
			continue
		return false
	return true


static func _unescape_yaml_double_quoted_text(inner_text: String) -> String:
	var unescaped_output: String = ""
	var character_index: int = 0
	var total_characters: int = inner_text.length()

	while character_index < total_characters:
		var current_character: String = inner_text[character_index]
		if current_character == "\\" and character_index + 1 < total_characters:
			var escaped_target: String = inner_text[character_index + 1]
			if escaped_target == '"' or escaped_target == "\\":
				unescaped_output += escaped_target
				character_index += 2
				continue
		unescaped_output += current_character
		character_index += 1
	return unescaped_output


static func _is_index_inside_quotes(source_text: String, target_index: int) -> bool:
	var active_quote: String = ""
	var is_escaped: bool = false
	var limit_index: int = mini(target_index, source_text.length())

	for character_index in range(limit_index):
		var current_character: String = source_text[character_index]
		if is_escaped:
			is_escaped = false
			continue
		if active_quote == '"' and current_character == "\\":
			is_escaped = true
			continue
		if not active_quote.is_empty():
			if current_character == active_quote:
				active_quote = ""
			continue
		if current_character == '"' or current_character == "'":
			active_quote = current_character
	return not active_quote.is_empty()


static func _is_null_yaml_scalar(raw_value: String) -> bool:
	var trimmed_value: String = raw_value.strip_edges()
	if trimmed_value.is_empty() or trimmed_value == "~":
		return true
	return trimmed_value.to_lower() == "null"


static func _is_block_scalar_indicator(raw_value: String) -> bool:
	var trimmed_value: String = raw_value.strip_edges()
	return trimmed_value == "|" or trimmed_value == "|-" or trimmed_value == "|+"


static func _count_leading_indent_spaces(raw_line: String) -> int:
	var space_count: int = 0
	for character_index in range(raw_line.length()):
		var current_character: String = raw_line[character_index]
		if current_character == " ":
			space_count += 1
			continue
		if current_character == "\t":
			space_count += SPACES_PER_TAB_INDENT_COUNT
			continue
		break
	return space_count


static func _count_leading_tabs(raw_line: String) -> int:
	var tab_count: int = 0
	for character_index in range(raw_line.length()):
		if raw_line[character_index] != "\t":
			break
		tab_count += 1
	return tab_count


static func _strip_leading_spaces(raw_line: String, spaces_to_remove_count: int) -> String:
	var removed_spaces: int = 0
	var slice_index: int = 0
	while slice_index < raw_line.length() and removed_spaces < spaces_to_remove_count:
		if raw_line[slice_index] == " ":
			removed_spaces += 1
			slice_index += 1
			continue
		if raw_line[slice_index] == "\t":
			removed_spaces += SPACES_PER_TAB_INDENT_COUNT
			slice_index += 1
			continue
		break
	return raw_line.substr(slice_index)


static func _convert_leading_spaces_to_tabs(dedented_line: String) -> String:
	var leading_spaces_count: int = 0
	while (
		leading_spaces_count < dedented_line.length()
		and dedented_line[leading_spaces_count] == " "
	):
		leading_spaces_count += 1
	if leading_spaces_count <= 0:
		return dedented_line
	var indent_levels_count: int = maxi(
		1,
		leading_spaces_count / GDSCRIPT_SPACES_PER_INDENT_LEVEL_COUNT
	)
	return "\t".repeat(indent_levels_count) + dedented_line.substr(leading_spaces_count)


static func _slugify_ascii_identifier(raw_text: String) -> String:
	var lower_text: String = raw_text.strip_edges().to_lower()
	var slug_output: String = ""
	var has_pending_separator: bool = false

	for character_index in range(lower_text.length()):
		var current_character: String = lower_text[character_index]
		if not _is_ascii_alphanumeric(current_character):
			has_pending_separator = true
			continue
		if has_pending_separator and not slug_output.is_empty():
			slug_output += "_"
		slug_output += current_character
		has_pending_separator = false
	return slug_output


static func _is_ascii_alphanumeric(character_text: String) -> bool:
	if character_text.is_empty():
		return false
	var first_character: String = character_text[0]
	return (
		(first_character >= "a" and first_character <= "z")
		or (first_character >= "0" and first_character <= "9")
	)


static func _is_identifier_character(character_text: String) -> bool:
	if character_text.is_empty():
		return false
	var first_character: String = character_text[0]
	return (
		first_character == "_"
		or (first_character >= "a" and first_character <= "z")
		or (first_character >= "A" and first_character <= "Z")
		or (first_character >= "0" and first_character <= "9")
	)


static func _extract_preset_name_from_path(file_path: String) -> String:
	var basename_text: String = file_path.get_file().get_basename().strip_edges()
	if basename_text.is_empty():
		return DEFAULT_PRESET_NAME
	return basename_text
