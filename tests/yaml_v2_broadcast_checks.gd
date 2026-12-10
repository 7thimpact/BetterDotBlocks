extends RefCounted
## Headless checks for the BDBC v2 preset format and the global broadcast runtime.

const SAMPLE_V2_TEXT: String = """BDBC: 2
# header comment
category: Moves
node_types: [Node2D, CharacterBody2D, Node3D, CharacterBody3D]

blocks:
  move (steps) steps:
    inputs: {steps: 10}
    code: position.x += {steps}  # trailing YAML comment
    CharacterBody2D: |
      velocity.x = {steps}
      move_and_slide()
    Node3D:
      code: position.z -= {steps}
      inputs: {steps: 2}
    CharacterBody3D: ~
    note: "moves \\"forward\\""
  glide (secs) secs to (to):
    inputs: {secs: 1, to: Vector2(1, 2)}
    code: create_tween().tween_property(self, "position", {to}, {secs})
  tint (color) (Looks):
    inputs: {color: #ff0000}
    code: modulate = Color("{color}")
  "x: (value)":
    inputs: {value: 0}
    shape: value
    code: position.x + {value}
  facing: Vector2.RIGHT.rotated(rotation)
  hidden block: ~
"""

var _scene_tree: SceneTree = null
var _assert_true: Callable
var _assert_equals: Callable


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_document_reader()
	_verify_v2_loading()
	await _verify_broadcasts()


func _verify_document_reader() -> void:
	var document: Dictionary = BetterDotBlocksYamlDocumentReader.new().read_document(SAMPLE_V2_TEXT)
	var blocks_by_label: Dictionary = document["blocks"]
	var move_block: Dictionary = blocks_by_label["move (steps) steps"]
	_assert_equals.call(document["node_types"], ["Node2D", "CharacterBody2D", "Node3D", "CharacterBody3D"], "Flow lists are read")
	_assert_equals.call(move_block["code"], "position.x += {steps}", "Inline YAML comments are dropped from values")
	_assert_equals.call(move_block["CharacterBody2D"], "velocity.x = {steps}\nmove_and_slide()", "Block scalars keep their lines")
	_assert_equals.call(move_block["CharacterBody3D"], null, "~ reads as null")
	_assert_equals.call(blocks_by_label["tint (color) (Looks)"]["inputs"], {"color": "#ff0000"}, "A # inside a flow map is a value, not a comment")
	_assert_true.call(blocks_by_label.has("x: (value)"), "Quoted keys may contain ': '")


func _verify_v2_loading() -> void:
	var result: BetterDotBlocksYamlParser.ParsedPresetResult = BetterDotBlocksYamlParser.new().parse_yaml_text(SAMPLE_V2_TEXT, "sample")
	var templates_by_title: Dictionary = {}
	for group: BetterDotBlocksYamlParser.ParsedCategoryGroup in result.category_groups:
		var labels: Dictionary = {}
		for template: BetterDotBlocksTemplate in group.templates:
			labels["".join(template.resolve_palette_segments())] = template
		templates_by_title[group.display_title] = labels
	_assert_true.call(result.is_bdbc_preset, "BDBC: 2 files load as presets")
	_assert_true.call(
		templates_by_title.has("Moves CharacterBody3D") and not templates_by_title["Moves CharacterBody3D"].has("move  steps"),
		"A ~ node-type key hides the block for that node type only"
	)
	var node2d_move: BetterDotBlocksTemplate = templates_by_title["Moves Node2D"]["move  steps"]
	var body2d_move: BetterDotBlocksTemplate = templates_by_title["Moves CharacterBody2D"]["move  steps"]
	var node3d_move: BetterDotBlocksTemplate = templates_by_title["Moves Node3D"]["move  steps"]
	_assert_equals.call(node2d_move.format.code_pattern, "position.x += {0}", "Named inputs become sockets")
	_assert_true.call(body2d_move.format.multiline_expansion_source == "velocity.x = 10\nmove_and_slide()", "A node-type key overrides shared code")
	_assert_equals.call(node3d_move.format.default_socket_values, ["2"] as Array[String], "A node-type entry can override input defaults")
	_assert_true.call(node2d_move.format.tooltip_summary.contains("moves \"forward\""), "The note becomes the tooltip")
	var glide: BetterDotBlocksTemplate = templates_by_title["Moves Node2D"]["glide  secs to "]
	_assert_equals.call(glide.format.palette_socket_order, [1, 0] as Array[int], "Palette slots follow the label's input order")
	_assert_true.call(templates_by_title["Moves Node2D"].has("tint  (Looks)"), "Parenthesised words that are not inputs stay label text")
	var reporter: BetterDotBlocksTemplate = templates_by_title["Moves Node2D"]["x: "]
	_assert_equals.call(reporter.identity.shape_kind, BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION, "shape: value makes a reporter")
	_assert_true.call(templates_by_title["Moves Node3D"].has("facing"), "label: code is shorthand for shared code")
	_assert_true.call(not templates_by_title["Moves Node2D"].has("hidden block"), "A ~ block is skipped")


func _verify_broadcasts() -> void:
	_assert_equals.call(
		BetterDotBlocksBroadcasts.receiver_method_name("Game Over!"),
		"_on_broadcast_game_over",
		"Message names ignore case and punctuation"
	)
	var receiver_script: GDScript = GDScript.new()
	receiver_script.source_code = (
		"extends Node\nvar received: Array = []\nvar finished_count: int = 0\n"
		+ "func _on_broadcast_game_over(content: Variant = null) -> void:\n"
		+ "\treceived.append(content)\n\tawait get_tree().process_frame\n\tawait get_tree().process_frame\n\tfinished_count += 1\n"
	)
	receiver_script.reload()
	var first_receiver: Node = receiver_script.new()
	var nested_parent: Node = Node.new()
	var second_receiver: Node = receiver_script.new()
	_scene_tree.root.add_child(first_receiver)
	_scene_tree.root.add_child(nested_parent)
	nested_parent.add_child(second_receiver)
	BetterDotBlocksBroadcasts.broadcast("game over", 42)
	_assert_true.call(first_receiver.received.is_empty(), "A broadcast reaches receivers at the end of the frame, not mid-statement")
	await _scene_tree.process_frame
	_assert_equals.call(first_receiver.received, [42], "Every node with the receiver method gets the content")
	_assert_equals.call(second_receiver.received, [42], "Broadcasts are global: nested nodes receive them too")
	await BetterDotBlocksBroadcasts.broadcast_and_wait("game_over", {"score": 7})
	_assert_equals.call(
		[first_receiver.finished_count, second_receiver.finished_count, second_receiver.received[1]],
		[2, 2, {"score": 7}],
		"broadcast and wait returns after every receiver, including awaiting ones, has finished"
	)
	first_receiver.free()
	nested_parent.free()
