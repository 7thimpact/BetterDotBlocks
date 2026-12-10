@tool
class_name BetterDotBlocksYamlV2Loader
extends RefCounted
## Turns a `BDBC: 2` preset into palette categories. One entry describes a block once: its label,
## named inputs with defaults, and its code, with per-node-type code only where it differs.
##
##   BDBC: 2
##   category: Motion
##   node_types: [Node2D, CharacterBody2D, Node3D, CharacterBody3D]
##   blocks:
##     move (steps) steps:
##       inputs: {steps: 10}
##       code: position += {steps} * Vector2.RIGHT.rotated(rotation)
##       CharacterBody2D: |
##         velocity = {steps} * Vector2.RIGHT.rotated(rotation)
##         move_and_slide()
##       Node3D:                    # a per-type entry may also override inputs or the note
##         code: position.x += {steps}
##         inputs: {steps: 1}
##       CharacterBody3D: ~         # not available for this node type
##     go to (target):
##       code: position = {target}
##       options:                   # a dropdown input: option label -> the code it writes
##         target:                  # (its default is the first option unless `inputs` says otherwise)
##           mouse-pointer: get_global_mouse_position()
##           center: get_viewport_rect().size / 2.0

const NODE_TYPE_ANY: String = "any"
const KNOWN_NODE_TYPES: Array[String] = ["Node2D", "CharacterBody2D", "Node3D", "CharacterBody3D"]
## A CharacterBody2D is a Node2D, so it uses Node2D code unless it has its own.
const FALLBACK_NODE_TYPE_BY_NODE_TYPE: Dictionary = {"CharacterBody2D": "Node2D", "CharacterBody3D": "Node3D"}
const SHARED_CODE_KEY: String = "code"
const INPUTS_KEY: String = "inputs"
const OPTIONS_KEY: String = "options"
const SHAPE_VALUE: String = "value"
const SHAPE_STATEMENT: String = "statement"
const SHAPE_C_BLOCK: String = "c-block"
const SHAPE_HAT: String = "hat"
const DEFAULT_CATEGORY_TITLE: String = "Custom"
const LABEL_SLOT_PATTERN: String = "\\(\\s*[A-Za-z_][A-Za-z0-9_]*(\\s+v)?\\s*\\)|\\(\\s*\\)"
const PLACEHOLDER_PATTERN: String = "\\{([A-Za-z_][A-Za-z0-9_]*)\\}"


## One block's code for one node type, ready to become a template.
class ResolvedBlockCode extends RefCounted:
	var code_text: String = ""
	var note: String = ""
	## Defaults that differ for this node type, e.g. a 3D mouse position instead of a 2D one.
	var input_defaults_by_name: Dictionary = {}
	## Dropdowns that differ for this node type: input name -> {option label: code}.
	var option_sets_by_input_name: Dictionary = {}


var _template_builder: BetterDotBlocksYamlParser = BetterDotBlocksYamlParser.new()
var _label_slot_regex: RegEx = RegEx.create_from_string(LABEL_SLOT_PATTERN)
var _placeholder_regex: RegEx = RegEx.create_from_string(PLACEHOLDER_PATTERN)


func load_text(yaml_source_text: String, source_preset_name: String) -> BetterDotBlocksYamlParser.ParsedPresetResult:
	var document: Dictionary = BetterDotBlocksYamlDocumentReader.new().read_document(yaml_source_text)
	var result: BetterDotBlocksYamlParser.ParsedPresetResult = BetterDotBlocksYamlParser.ParsedPresetResult.new()
	result.is_bdbc_preset = true
	result.source_preset_name = source_preset_name
	var category_title: String = BetterDotBlocksYamlDocumentReader.unquote_scalar(str(document.get("category", DEFAULT_CATEGORY_TITLE)))
	var file_node_types: Array[String] = read_node_types(document.get("node_types", NODE_TYPE_ANY))
	var blocks_by_label: Variant = document.get("blocks", {})
	if typeof(blocks_by_label) != TYPE_DICTIONARY:
		return result
	var groups_by_node_type: Dictionary = {}
	for label: String in blocks_by_label:
		_add_block_templates(label, blocks_by_label[label], category_title, file_node_types, groups_by_node_type, result)
	return result


func _add_block_templates(
	label: String,
	block_value: Variant,
	category_title: String,
	file_node_types: Array[String],
	groups_by_node_type: Dictionary,
	result: BetterDotBlocksYamlParser.ParsedPresetResult
) -> void:
	var block_spec: Dictionary = normalize_block_spec(block_value)
	if block_spec.is_empty():
		return
	var node_types: Array[String] = file_node_types
	if block_spec.has("node_types"):
		node_types = read_node_types(block_spec["node_types"])
	for node_type: String in node_types:
		var resolved_code: ResolvedBlockCode = resolve_code_for_node_type(block_spec, node_type)
		if resolved_code == null:
			continue
		var category_group: BetterDotBlocksYamlParser.ParsedCategoryGroup = _get_or_create_group(
			category_title, node_type, groups_by_node_type, result
		)
		var template: BetterDotBlocksTemplate = build_template(category_group, label, block_spec, resolved_code)
		if template != null:
			category_group.templates.append(template)


## A bare `label: code` line is shorthand for `label: {code: ...}`; a null block is skipped.
static func normalize_block_spec(block_value: Variant) -> Dictionary:
	if block_value == null:
		return {}
	if typeof(block_value) == TYPE_DICTIONARY:
		return block_value
	return {SHARED_CODE_KEY: str(block_value)}


static func read_node_types(node_types_value: Variant) -> Array[String]:
	var node_types: Array[String] = []
	if typeof(node_types_value) == TYPE_ARRAY:
		for node_type: Variant in node_types_value:
			node_types.append(str(node_type))
		return node_types
	node_types.append(BetterDotBlocksYamlDocumentReader.unquote_scalar(str(node_types_value)))
	return node_types


## Null when the block is unavailable for that node type (an explicit `~`, or no code at all).
static func resolve_code_for_node_type(block_spec: Dictionary, node_type: String) -> ResolvedBlockCode:
	var lookup_keys: Array[String] = [node_type]
	if FALLBACK_NODE_TYPE_BY_NODE_TYPE.has(node_type):
		lookup_keys.append(FALLBACK_NODE_TYPE_BY_NODE_TYPE[node_type])
	lookup_keys.append(SHARED_CODE_KEY)
	for lookup_key: String in lookup_keys:
		if not block_spec.has(lookup_key):
			continue
		var code_value: Variant = block_spec[lookup_key]
		if code_value == null:
			return null
		var resolved_code: ResolvedBlockCode = ResolvedBlockCode.new()
		resolved_code.note = BetterDotBlocksYamlDocumentReader.unquote_scalar(str(block_spec.get("note", "")))
		if typeof(code_value) == TYPE_DICTIONARY:
			resolved_code.note = BetterDotBlocksYamlDocumentReader.unquote_scalar(str(code_value.get("note", resolved_code.note)))
			resolved_code.input_defaults_by_name = read_mapping(code_value, INPUTS_KEY)
			resolved_code.option_sets_by_input_name = read_mapping(code_value, OPTIONS_KEY)
			code_value = code_value.get(SHARED_CODE_KEY)
		if code_value == null:
			return null
		resolved_code.code_text = str(code_value)
		return resolved_code
	return null


func build_template(
	category_group: BetterDotBlocksYamlParser.ParsedCategoryGroup,
	label: String,
	block_spec: Dictionary,
	resolved_code: ResolvedBlockCode
) -> BetterDotBlocksTemplate:
	var option_sets_by_input_name: Dictionary = read_mapping(block_spec, OPTIONS_KEY).duplicate()
	option_sets_by_input_name.merge(resolved_code.option_sets_by_input_name, true)
	var defaults_by_name: Dictionary = read_mapping(block_spec, INPUTS_KEY).duplicate()
	defaults_by_name.merge(resolved_code.input_defaults_by_name, true)
	add_first_options_as_defaults(defaults_by_name, option_sets_by_input_name)
	var display_key: String = to_display_key(label, defaults_by_name)
	var code_lines: Array[String] = _to_tabbed_code_lines(resolved_code.code_text)
	if code_lines.is_empty():
		return null
	var snippet_tokens: BetterDotBlocksYamlParser.ParsedSnippetTokens = parse_named_snippet_tokens(
		"\n".join(code_lines), defaults_by_name
	)
	var template: BetterDotBlocksTemplate = null
	if code_lines.size() == 1:
		var shape_kind: int = resolve_shape_kind(str(block_spec.get("shape", "")), display_key, code_lines[0])
		template = _template_builder.build_single_line_template_from_tokens(
			category_group, display_key, snippet_tokens, shape_kind, resolved_code.note
		)
	else:
		template = _template_builder.build_multiline_template_from_tokens(
			category_group, display_key, code_lines, snippet_tokens, resolved_code.note
		)
	template.format.palette_socket_order = resolve_palette_socket_order(label, snippet_tokens.input_names, defaults_by_name)
	template.format.socket_option_sets_by_index = index_option_sets_by_socket(snippet_tokens.input_names, option_sets_by_input_name)
	return template


## A dropdown input with no default in `inputs` starts on its first option.
static func add_first_options_as_defaults(defaults_by_name: Dictionary, option_sets_by_input_name: Dictionary) -> void:
	for input_name: String in option_sets_by_input_name:
		var option_set: Variant = option_sets_by_input_name[input_name]
		if defaults_by_name.has(input_name) or typeof(option_set) != TYPE_DICTIONARY or option_set.is_empty():
			continue
		defaults_by_name[input_name] = str(option_set.values()[0])


static func index_option_sets_by_socket(socket_input_names: Array[String], option_sets_by_input_name: Dictionary) -> Dictionary:
	var option_sets_by_socket_index: Dictionary = {}
	for socket_index: int in socket_input_names.size():
		var option_set: Variant = option_sets_by_input_name.get(socket_input_names[socket_index])
		if typeof(option_set) != TYPE_DICTIONARY or option_set.is_empty():
			continue
		var expressions_by_label: Dictionary = {}
		for option_label: Variant in option_set:
			expressions_by_label[BetterDotBlocksYamlDocumentReader.unquote_scalar(str(option_label))] = str(option_set[option_label])
		option_sets_by_socket_index[socket_index] = expressions_by_label
	return option_sets_by_socket_index


## Empty when the label's slots already follow the code's socket order (or cannot be matched).
func resolve_palette_socket_order(
	label: String,
	socket_input_names: Array[String],
	defaults_by_name: Dictionary
) -> Array[int]:
	var socket_order: Array[int] = []
	for slot_match: RegExMatch in _label_slot_regex.search_all(label):
		if not is_input_slot(slot_match.get_string(), defaults_by_name):
			continue
		var slot_name: String = read_slot_name(slot_match.get_string())
		var socket_index: int = socket_input_names.find(slot_name)
		if socket_index < 0 or socket_order.has(socket_index):
			return []
		socket_order.append(socket_index)
	if socket_order.size() != socket_input_names.size():
		return []
	for slot_index: int in socket_order.size():
		if socket_order[slot_index] != slot_index:
			return socket_order
	return []


## `move (steps) steps` is shown as `move () steps`, with the socket in the slot. Parentheses
## around anything but an input name stay text, so `length of (text) (Operators)` keeps its tag.
func to_display_key(label: String, defaults_by_name: Dictionary) -> String:
	var display_key: String = ""
	var cursor_index: int = 0
	var trimmed_label: String = label.strip_edges()
	for slot_match: RegExMatch in _label_slot_regex.search_all(trimmed_label):
		if not is_input_slot(slot_match.get_string(), defaults_by_name):
			continue
		display_key += trimmed_label.substr(cursor_index, slot_match.get_start() - cursor_index) + "()"
		cursor_index = slot_match.get_end()
	return display_key + trimmed_label.substr(cursor_index)


static func is_input_slot(slot_text: String, defaults_by_name: Dictionary) -> bool:
	var slot_name: String = read_slot_name(slot_text)
	return slot_name.is_empty() or defaults_by_name.has(slot_name)


static func read_slot_name(slot_text: String) -> String:
	return slot_text.trim_prefix("(").trim_suffix(")").strip_edges().trim_suffix(" v").strip_edges()


## A nested mapping such as `inputs:` or `options:`; empty when missing or not a mapping.
static func read_mapping(block_spec: Dictionary, mapping_key: String) -> Dictionary:
	var mapping_value: Variant = block_spec.get(mapping_key, {})
	if typeof(mapping_value) != TYPE_DICTIONARY:
		return {}
	return mapping_value


## Each `{name}` of a declared input becomes a socket holding its default; other braces stay code.
func parse_named_snippet_tokens(code_text: String, defaults_by_name: Dictionary) -> BetterDotBlocksYamlParser.ParsedSnippetTokens:
	var tokens: BetterDotBlocksYamlParser.ParsedSnippetTokens = BetterDotBlocksYamlParser.ParsedSnippetTokens.new()
	var cursor_index: int = 0
	for placeholder_match: RegExMatch in _placeholder_regex.search_all(code_text):
		var input_name: String = placeholder_match.get_string(1)
		if not defaults_by_name.has(input_name):
			continue
		var prefix_segment: String = code_text.substr(cursor_index, placeholder_match.get_start() - cursor_index)
		var default_value: String = str(defaults_by_name[input_name])
		tokens.code_pattern += prefix_segment + "{" + str(tokens.default_socket_values.size()) + "}"
		tokens.label_segments.append(prefix_segment)
		tokens.default_socket_values.append(default_value)
		tokens.input_names.append(input_name)
		tokens.expanded_preview_code += prefix_segment + default_value
		cursor_index = placeholder_match.get_end()
	var trailing_segment: String = code_text.substr(cursor_index)
	tokens.label_segments.append(trailing_segment)
	tokens.code_pattern += trailing_segment
	tokens.expanded_preview_code += trailing_segment
	return tokens


## Explicit shapes win; otherwise a line ending in `:` is a C-block and a `?` label a value.
static func resolve_shape_kind(shape_name: String, display_key: String, code_line: String) -> int:
	var normalized_shape: String = BetterDotBlocksYamlDocumentReader.unquote_scalar(shape_name).to_lower()
	if normalized_shape == SHAPE_VALUE:
		return BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	if normalized_shape == SHAPE_C_BLOCK or normalized_shape == SHAPE_HAT or code_line.strip_edges().ends_with(":"):
		return BetterDotBlocksTemplate.ShapeKind.COMPOUND_INDENT
	if normalized_shape.is_empty() and display_key.strip_edges().ends_with("?"):
		return BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION
	return BetterDotBlocksTemplate.ShapeKind.STATEMENT


## Leading spaces become tabs (four per level), matching v1, so YAML can be indented with spaces.
static func _to_tabbed_code_lines(code_text: String) -> Array[String]:
	var code_lines: Array[String] = []
	for raw_line: String in code_text.strip_edges(false, true).split("\n"):
		if raw_line.strip_edges().is_empty():
			continue
		code_lines.append(BetterDotBlocksYamlParser._convert_leading_spaces_to_tabs(raw_line.strip_edges(false, true)))
	if code_lines.size() == 1:
		code_lines[0] = code_lines[0].strip_edges()
	return code_lines


func _get_or_create_group(
	category_title: String,
	node_type: String,
	groups_by_node_type: Dictionary,
	result: BetterDotBlocksYamlParser.ParsedPresetResult
) -> BetterDotBlocksYamlParser.ParsedCategoryGroup:
	if groups_by_node_type.has(node_type):
		return groups_by_node_type[node_type]
	var group: BetterDotBlocksYamlParser.ParsedCategoryGroup = BetterDotBlocksYamlParser.ParsedCategoryGroup.new()
	group.display_title = category_title if node_type == NODE_TYPE_ANY else category_title + " " + node_type
	group.category_id = BetterDotBlocksYamlParser.convert_category_title_to_id(group.display_title)
	group.node_filter_tag = BetterDotBlocksYamlParser.infer_node_filter_tag(group.display_title)
	group.source_preset_name = result.source_preset_name
	groups_by_node_type[node_type] = group
	result.category_groups.append(group)
	return group
