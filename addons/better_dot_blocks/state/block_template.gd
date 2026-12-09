@tool
class_name BetterDotBlocksTemplate
extends RefCounted
## Blueprint for constructing a block node from the palette, YAML preset, or parser.

enum ShapeKind {
	STATEMENT = 0,
	VALUE_EXPRESSION = 1,
	COMPOUND_INDENT = 2,
	COMMENT_LINE = 3,
}


class TemplateIdentity extends RefCounted:
	var template_id: String = ""
	var category_id: String = ""
	var shape_kind: int = ShapeKind.STATEMENT


class TemplateFormat extends RefCounted:
	var palette_label_segments: Array[String] = []
	var label_segments: Array[String] = []
	var socket_placeholders: Array[String] = []
	var default_socket_values: Array[String] = []
	var code_pattern: String = ""
	var multiline_expansion_source: String = ""
	var tooltip_summary: String = ""


class TemplateStructure extends RefCounted:
	var has_indent_body: bool = false
	var adds_default_pass_child: bool = false
	var spawns_companion_else_block: bool = false


var identity: TemplateIdentity = TemplateIdentity.new()
var format: TemplateFormat = TemplateFormat.new()
var structure: TemplateStructure = TemplateStructure.new()


func resolve_palette_segments() -> Array[String]:
	if not format.palette_label_segments.is_empty():
		return format.palette_label_segments
	return format.label_segments
