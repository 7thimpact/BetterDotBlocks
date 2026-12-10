@tool
class_name BetterDotBlocksPresetStatementMatcher
extends RefCounted
## Recognizes lines of GDScript that a YAML preset block wrote, so reopening a script shows the same
## blocks again (for example `func _on_broadcast_game_over(...)` as the "when I receive" hat) instead
## of generic code blocks. Only single-line presets with sockets and a distinctive start are matched,
## so ordinary code such as `func _ready() -> void:` keeps its core block.

## Patterns must start with this much literal code; it is also the lookup key, so matching stays
## fast on large scripts.
const LOOKUP_PREFIX_CHARACTER_COUNT: int = 6
const MINIMUM_LITERAL_CHARACTER_COUNT: int = 10
const REGEX_SPECIAL_CHARACTERS: String = "\\^$.|?*+()[]{}"
const RANK_SCRIPT_NODE_TYPE: int = 2
const RANK_ANY_SCRIPT: int = 1
const RANK_OTHER_NODE_TYPE: int = 0
const NODE_TYPE_RANK_WEIGHT: int = 1000000
const LITERAL_CHARACTER_WEIGHT: int = 10


class PresetCandidate extends RefCounted:
	var template: BetterDotBlocksTemplate = null
	var pattern_regex: RegEx = null
	var literal_character_count: int = 0
	var node_filter_tag: String = ""


class PresetMatch extends RefCounted:
	var template: BetterDotBlocksTemplate = null
	var socket_texts: Array[String] = []


var _candidates_by_prefix: Dictionary = {}


func build_index(catalog: BetterDotBlocksPaletteCatalog) -> void:
	_candidates_by_prefix.clear()
	for template_id: String in catalog.templates_by_id:
		var template: BetterDotBlocksTemplate = catalog.templates_by_id[template_id]
		var candidate: PresetCandidate = create_candidate(template)
		if candidate == null:
			continue
		var category: BetterDotBlocksPaletteCategory = catalog.categories_by_id.get(template.identity.category_id)
		candidate.node_filter_tag = category.node_filter_tag if category != null else ""
		var lookup_prefix: String = template.format.code_pattern.left(LOOKUP_PREFIX_CHARACTER_COUNT)
		if not _candidates_by_prefix.has(lookup_prefix):
			_candidates_by_prefix[lookup_prefix] = []
		_candidates_by_prefix[lookup_prefix].append(candidate)


## Null for templates that are not distinctive enough to recognize safely.
static func create_candidate(template: BetterDotBlocksTemplate) -> PresetCandidate:
	var code_pattern: String = template.format.code_pattern
	var is_preset: bool = template.identity.template_id.begins_with("yaml_")
	if not is_preset or not template.format.multiline_expansion_source.is_empty() or code_pattern.contains("\n"):
		return null
	var pattern_parts: Array = BetterDotBlocksGdscriptSerializer.split_code_pattern(code_pattern, template.format.default_socket_values.size())
	if pattern_parts.size() < 2 or typeof(pattern_parts[0]) != TYPE_STRING:
		return null
	if str(pattern_parts[0]).length() < LOOKUP_PREFIX_CHARACTER_COUNT:
		return null
	var candidate: PresetCandidate = PresetCandidate.new()
	candidate.template = template
	var regex_source: String = "^"
	for pattern_part: Variant in pattern_parts:
		if typeof(pattern_part) == TYPE_INT:
			regex_source += "(.*?)"
			continue
		regex_source += escape_regex(str(pattern_part))
		candidate.literal_character_count += str(pattern_part).strip_edges().length()
	if candidate.literal_character_count < MINIMUM_LITERAL_CHARACTER_COUNT:
		return null
	candidate.pattern_regex = RegEx.create_from_string(regex_source + "$")
	return candidate


## The best preset for the line: one shown for the script's node type first, then the most
## literal code, so a specific pattern beats a general one, then the fewest empty sockets, so
## `play()` picks the block without an argument rather than `play({1})` with an empty one.
func match_statement(statement_text: String, has_indented_children: bool, script_node_type: String) -> PresetMatch:
	var best_match: PresetMatch = null
	var best_score: int = -1
	for candidate: PresetCandidate in _candidates_by_prefix.get(statement_text.left(LOOKUP_PREFIX_CHARACTER_COUNT), []):
		if candidate.template.structure.has_indent_body != has_indented_children:
			continue
		var regex_match: RegExMatch = candidate.pattern_regex.search(statement_text)
		if regex_match == null or not _are_captures_balanced(regex_match):
			continue
		var score: int = _score_match(candidate, regex_match, script_node_type)
		if score <= best_score:
			continue
		best_score = score
		best_match = PresetMatch.new()
		best_match.template = candidate.template
		for capture_index: int in range(1, regex_match.get_group_count() + 1):
			best_match.socket_texts.append(regex_match.get_string(capture_index))
	return best_match


static func _score_match(candidate: PresetCandidate, regex_match: RegExMatch, script_node_type: String) -> int:
	var empty_capture_count: int = 0
	for capture_index: int in range(1, regex_match.get_group_count() + 1):
		if regex_match.get_string(capture_index).strip_edges().is_empty():
			empty_capture_count += 1
	var node_type_score: int = _rank_node_type(candidate.node_filter_tag, script_node_type) * NODE_TYPE_RANK_WEIGHT
	return node_type_score + candidate.literal_character_count * LITERAL_CHARACTER_WEIGHT - empty_capture_count


static func _rank_node_type(node_filter_tag: String, script_node_type: String) -> int:
	if node_filter_tag == script_node_type:
		return RANK_SCRIPT_NODE_TYPE
	if node_filter_tag == BetterDotBlocksPaletteCategory.FILTER_TAG_CUSTOM:
		return RANK_ANY_SCRIPT
	return RANK_OTHER_NODE_TYPE


## A socket must hold whole expressions: `f(1` is never a socket value, even if the regex allows it.
static func _are_captures_balanced(regex_match: RegExMatch) -> bool:
	for capture_index: int in range(1, regex_match.get_group_count() + 1):
		var capture_text: String = regex_match.get_string(capture_index)
		var nesting_depth: int = 0
		var active_quote: String = ""
		for character_index: int in range(capture_text.length()):
			active_quote = BetterDotBlocksGdscriptClassifier._advance_quote_state(capture_text, character_index, active_quote)
			if active_quote.is_empty():
				nesting_depth += BetterDotBlocksGdscriptClassifier._bracket_delta(capture_text[character_index])
			if nesting_depth < 0:
				return false
		if nesting_depth != 0 or not active_quote.is_empty():
			return false
	return true


static func escape_regex(literal_text: String) -> String:
	var escaped_text: String = ""
	for character: String in literal_text:
		escaped_text += ("\\" + character) if REGEX_SPECIAL_CHARACTERS.contains(character) else character
	return escaped_text
