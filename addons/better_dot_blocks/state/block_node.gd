@tool
class_name BetterDotBlocksNode
extends RefCounted
## Live block instance placed on the block canvas or nested inside an indent block.


class BlockNodeIdentity extends RefCounted:
	var node_id: int = 0
	var template_id: String = ""
	var category_id: String = ""


class BlockNodeContent extends RefCounted:
	var shape_kind: int = BetterDotBlocksTemplate.ShapeKind.STATEMENT
	var value_kind: int = BetterDotBlocksTemplate.ValueKind.ANY
	var label_segments: Array[String] = []
	var sockets: Array[BetterDotBlocksSocketData] = []
	var code_pattern: String = ""
	## A `# note` written after the code on the same line, kept with its leading spacing so
	## text round-trips exactly; shown beside the block rather than inside it.
	var trailing_comment: String = ""


class BlockNodeStructure extends RefCounted:
	var has_indent_body: bool = false
	var is_blank_line: bool = false
	var child_blocks: Array[BetterDotBlocksNode] = []
	var line_number: int = 1
	## Whitespace read from the script, so it is written back as it was. For a compound block:
	## how much deeper than the block its body is indented (a tab, four spaces, two tabs...).
	var body_indentation: String = ""
	## For comment and blank lines: their exact leading whitespace and the body depth it was read
	## at. Comments can sit at any column, so they keep theirs while they stay at that depth.
	var source_indentation: String = ""
	var source_depth: int = -1


var identity: BlockNodeIdentity = BlockNodeIdentity.new()
var content: BlockNodeContent = BlockNodeContent.new()
var structure: BlockNodeStructure = BlockNodeStructure.new()


static func create_from_template(
	assigned_node_id: int,
	template: BetterDotBlocksTemplate
) -> BetterDotBlocksNode:
	var created_node: BetterDotBlocksNode = BetterDotBlocksNode.new()
	var template_identity: BetterDotBlocksTemplate.TemplateIdentity = template.identity
	var template_format: BetterDotBlocksTemplate.TemplateFormat = template.format
	var template_structure: BetterDotBlocksTemplate.TemplateStructure = template.structure

	created_node.identity.node_id = assigned_node_id
	created_node.identity.template_id = template_identity.template_id
	created_node.identity.category_id = template_identity.category_id

	created_node.content.shape_kind = template_identity.shape_kind
	created_node.content.value_kind = template_identity.value_kind
	created_node.content.label_segments = template_format.label_segments.duplicate()
	created_node.content.code_pattern = template_format.code_pattern
	created_node.content.sockets = _build_default_sockets(template_format)

	created_node.structure.has_indent_body = template_structure.has_indent_body
	return created_node


static func _build_default_sockets(
	template_format: BetterDotBlocksTemplate.TemplateFormat
) -> Array[BetterDotBlocksSocketData]:
	var built_sockets: Array[BetterDotBlocksSocketData] = []
	var socket_count: int = template_format.default_socket_values.size()
	for socket_index in range(socket_count):
		var default_value: String = template_format.default_socket_values[socket_index]
		var placeholder_value: String = default_value
		if socket_index < template_format.socket_placeholders.size():
			placeholder_value = template_format.socket_placeholders[socket_index]
		var socket_identifier: String = "socket_" + str(socket_index)
		var built_socket: BetterDotBlocksSocketData = BetterDotBlocksSocketData.new(
			socket_identifier, placeholder_value, default_value
		)
		built_socket.apply_template_options(template_format, socket_index)
		built_sockets.append(built_socket)
	return built_sockets
