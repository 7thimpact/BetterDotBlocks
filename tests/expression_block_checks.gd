extends RefCounted
## Nested expression blocks: expression parsing, declarations, byte-exact round trips, and
## Scratch-style nesting by real mouse drags through the viewport.

const DRAG_STEP_COUNT: int = 8
const DRAG_START_NUDGE_PIXELS: Vector2 = Vector2(0.0, 14.0)
const GRAB_INSET_PIXELS: Vector2 = Vector2(6.0, 6.0)
const VALUE_GRAB_INSET_PIXELS: Vector2 = Vector2(3.0, 0.0)
const VIEWPORT_SIZE_PIXELS: Vector2i = Vector2i(1280, 720)
const SETTLE_FRAME_COUNT: int = 2
const SAMPLE_SCRIPT_PATH: String = "res://examples/sample_player.gd"
const MINIMUM_REALISTIC_NESTED_BLOCK_COUNT: int = 25

const NESTING_SOURCE_LINES: Array[String] = [
	"extends Node2D",
	"",
	"var my_variable = 0",
	"",
	"func _ready() -> void:",
	"\tif (50 != my_variable):",
	"\t\tprint(score)",
	"\tmy_variable = (50 != my_variable)",
	"\tprint(my_variable + 1, \"a\")",
]

## Exercises every statement and expression form the parser knows, plus forms that must stay text.
const REALISTIC_SOURCE_LINES: Array[String] = [
	"@tool",
	"class_name EnemySpawner",
	"extends Node2D",
	"## Spawns waves of enemies.",
	"",
	"signal wave_started(wave_index: int)",
	"",
	"const MAXIMUM_ENEMY_COUNT: int = 12",
	"const SPAWN_RADIUS_PIXELS := 240.0",
	"const DIRECTIONS = [Vector2.LEFT, Vector2.RIGHT]",
	"",
	"@export var wave_count: int = 3",
	"@export_range(0.5, 10.0, 0.5) var spawn_interval_seconds: float = 2.0",
	"@export var enemy_scene: PackedScene",
	"@onready var timer: Timer = $SpawnTimer",
	"@onready var label := %WaveLabel as Label",
	"static var total_spawned = 0",
	"var health",
	"var score: int",
	"var  spaced_out   =   1 +  2",
	"var lookup: Dictionary = {\"a\": 1, \"b\": [1, 2]}",
	"var callback = func(value): return value * 2",
	"var speed: float = 1.0: set = _set_speed",
	"",
	"",
	"func _ready() -> void:",
	"\tvar wave_index := 0",
	"\twhile wave_index < wave_count and not is_queued_for_deletion():",
	"\t\tawait get_tree().create_timer(spawn_interval_seconds).timeout",
	"\t\twave_index += 1",
	"\t\twave_started.emit(wave_index)",
	"\tif (50 != score) or (health == null):",
	"\t\tprint(\"score: %d\" % score, \" health \", health)",
	"\telif score >= MAXIMUM_ENEMY_COUNT * 2 - -1:",
	"\t\tprinterr(\"too many\")",
	"\telse:",
	"\t\tpush_warning(str(score) + \" + \" + str(-score))",
	"\tfor direction in DIRECTIONS:",
	"\t\tposition += direction * SPAWN_RADIUS_PIXELS * (1.0 if score > 0 else -1.0)",
	"\tvar is_far: bool = position.length() > SPAWN_RADIUS_PIXELS ** 2 and not (score in [1, 2])",
	"\tlabel.text = \"Wave %s\" % [wave_count]",
	"\tscore = clampi(score + absi(-3), 0, MAXIMUM_ENEMY_COUNT) << 1",
	"\ttotal_spawned = total_spawned | 4 & ~2 ^ 1",
	"\tif timer is Timer and not timer is not Node:",
	"\t\ttimer.start( spawn_interval_seconds )",
	"\t$SpawnTimer.wait_time = max(0.1, spawn_interval_seconds - 0.25e-1)",
	"\tvar matrix = [[1, 2], [3, 4]]",
	"\tmatrix[0][1] = matrix[1][0] * -matrix[0][0]",
	"\tprint('single \\' quote + ', \"double \\\" quote\", r\"raw \\d\")",
	"",
	"",
	"func _set_speed(value: float) -> void:",
	"\tspeed = value  # inline comment stays raw",
	"",
	"",
	"func compute_damage(base_damage: float, multiplier: float = 1.5) -> float:",
	"\treturn base_damage * multiplier + (base_damage / 2.0 if multiplier > 1.0 else 0.0)",
]


class MountedWorkspace extends RefCounted:
	var view: BetterDotBlocksWorkspaceView = null
	var workspace: BetterDotBlocksWorkspaceState = null
	var catalog: BetterDotBlocksPaletteCatalog = null
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()

	func serialize() -> String:
		return adapter.serialize_blocks_into_source(workspace.document.root_blocks)


var _scene_tree: SceneTree = null
var _assert_true: Callable = Callable()
var _assert_equals: Callable = Callable()
var _catalog: BetterDotBlocksPaletteCatalog = null


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_catalog = BetterDotBlocksPaletteCatalog.new()
	_scene_tree.root.size = VIEWPORT_SIZE_PIXELS
	_check_expression_trees()
	_check_expressions_that_stay_text()
	_check_reported_statements()
	_check_declaration_forms()
	_check_realistic_round_trips()
	_check_parentheses_added_when_nesting_changes_meaning()
	await _check_palette_value_block_nests_by_drag()
	await _check_depth_three_nesting_by_drag()
	await _check_drag_nested_block_out_to_line()
	await _check_drag_nested_block_into_other_nested_socket()
	await _check_never_drops_into_own_descendant()
	await _check_nested_block_dragged_to_palette_is_deleted()
	await _check_editing_nested_socket_text_updates_code()
	await _check_statement_stacking_into_nested_body()
	await _check_error_outline_skips_nested_value_blocks()


# --- Parsing ------------------------------------------------------------------------------------

func _check_expression_trees() -> void:
	var expected_trees_by_expression: Dictionary = {
		"(50 != my_variable)": "logic_not_equals['50', 'my_variable']",
		"a + b * 2": "operator_add['a', operator_multiply['b', '2']]",
		"print(a + 1, \"a\")": "call_expression[operator_add['a', '1'], '\"a\"']",
		"\"a + b\" == c": "logic_equals['\"a + b\"', 'c']",
		"\"say \\\"hi\\\" + 1\" + name": "operator_add['\"say \\\"hi\\\" + 1\"', 'name']",
		"foo(bar(1, 2), -3)": "call_expression[call_expression['1', '2'], '-3']",
		"-speed * 2": "operator_multiply[operator_negate['speed'], '2']",
		"-x ** 2": "operator_negate[operator_power['x', '2']]",
		"a < b < c": "logic_less_than[logic_less_than['a', 'b'], 'c']",
		"not is_paused and x >= 3": "logic_and[logic_not['is_paused'], logic_greater_or_equal['x', '3']]",
		"item not in items": "logic_not_in['item', 'items']",
		"body is not Node2D": "logic_is_not['body', 'Node2D']",
		"$Sprite2D.position.x * 2": "operator_multiply['$Sprite2D.position.x', '2']",
		"%Label.text + \"!\"": "operator_add['%Label.text', '\"!\"']",
		"  ( a  +  b )  ": "operator_add['a', 'b']",
		"((a or b)) && !c": "logic_and[logic_or['a', 'b'], logic_not['c']]",
		"vec.length() > 0.5e-3": "logic_greater_than['vec.length()', '0.5e-3']",
		"(x as Node2D).position + offset": "operator_add['(x as Node2D).position', 'offset']",
		"list[index + 1] % 2": "operator_modulo['list[index + 1]', '2']",
	}
	for expression_text: String in expected_trees_by_expression:
		var parsed_block: BetterDotBlocksNode = _parse_expression(expression_text)
		_assert_equals.call(
			_describe_block(parsed_block),
			expected_trees_by_expression[expression_text],
			"Expression parses into nested blocks: " + expression_text
		)
		_assert_equals.call(
			_format_or_empty(parsed_block),
			expression_text,
			"Nested blocks format back byte-for-byte: " + expression_text
		)
	var comparison_block: BetterDotBlocksNode = _parse_expression("a == b")
	var sum_block: BetterDotBlocksNode = _parse_expression("a + b")
	_assert_true.call(
		comparison_block.content.value_kind == BetterDotBlocksTemplate.ValueKind.BOOLEAN
		and sum_block.content.value_kind == BetterDotBlocksTemplate.ValueKind.ANY,
		"Comparisons are boolean blocks and arithmetic stays a reporter"
	)


func _check_expressions_that_stay_text() -> void:
	var text_expressions: Array[String] = [
		"func(value): return value", "{\"a\": 1}", "x if y else z", "x as Node2D", "await foo()",
		"\"unterminated", "a # comment", "foo(a,)", "-5", "is_on_floor()", "speed", "[1, 2 + 3]",
		"a = b", "a +", "(a", "a b",
	]
	var parsed_count: int = 0
	for expression_text: String in text_expressions:
		if _parse_expression(expression_text) != null:
			parsed_count += 1
			printerr("    unexpectedly parsed: ", expression_text)
	_assert_equals.call(parsed_count, 0, "Lambdas, dictionaries, ternaries, casts, leaves and broken code stay text")


func _check_reported_statements() -> void:
	var root_blocks: Array[BetterDotBlocksNode] = _parse_source("\n".join(NESTING_SOURCE_LINES))
	var ready_block: BetterDotBlocksNode = root_blocks[4]
	var if_block: BetterDotBlocksNode = ready_block.structure.child_blocks[0]
	var if_condition: BetterDotBlocksSocketData = if_block.content.sockets[0]
	_assert_true.call(
		if_condition.has_nested_block()
		and if_condition.nested_block.identity.template_id == BetterDotBlocksPaletteCatalog.TEMPLATE_NOT_EQUALS
		and if_condition.nested_block.content.sockets.size() == 2,
		"`if (50 != my_variable):` holds a != block with two inputs (maintainer report 2)"
	)
	_assert_equals.call(
		if_condition.nested_block.content.label_segments,
		["(", " != ", ")"] as Array[String],
		"The != block shows its parentheses around two inputs"
	)
	var assign_block: BetterDotBlocksNode = ready_block.structure.child_blocks[1]
	_assert_equals.call(
		_describe_block(assign_block),
		"assign_variable['my_variable', logic_not_equals['50', 'my_variable']]",
		"An assigned comparison nests as a != block"
	)
	_assert_equals.call(
		_describe_block(ready_block.structure.child_blocks[2]),
		"print_message[operator_add['my_variable', '1'], '\"a\"']",
		"print(a + 1, \"a\") gets one socket per argument, the first holding a + block"
	)


func _check_declaration_forms() -> void:
	var expected_trees_by_declaration: Dictionary = {
		"var health": "declare_detailed_variable['health']",
		"var score: int": "declare_detailed_variable['score', 'int']",
		"var speed := 2.0 * 3": "declare_inferred_variable['speed', operator_multiply['2.0', '3']]",
		"var speed: float = 2.0": "declare_typed_variable['speed', 'float', '2.0']",
		"var score = 0": "declare_variable['score', '0']",
		"const LIMIT := 10": "declare_inferred_variable['LIMIT', '10']",
		"const LIMIT: int = 10": "declare_detailed_variable['LIMIT', 'int', '10']",
		"@export var hit_points = 10": "declare_detailed_variable['@export', 'hit_points', '10']",
		"@onready var label: Label = $Label": "declare_detailed_variable['@onready', 'label', 'Label', '$Label']",
		"@export_range(0, 10, 0.5) var level: float = 1.0": "declare_detailed_variable['@export_range(0, 10, 0.5)', 'level', 'float', '1.0']",
		"@export @onready var cached_node: Node": "declare_detailed_variable['@export @onready', 'cached_node', 'Node']",
		"static var total = 0": "declare_detailed_variable['static', 'total', '0']",
		"var  spaced   =  a+b": "declare_detailed_variable['spaced', operator_add['a', 'b']]",
		"var items: Array[int] = []": "declare_typed_variable['items', 'Array[int]', '[]']",
		"var speed: float = 1.0: set = _set_speed": "raw_gdscript_line['var speed: float = 1.0: set = _set_speed']",
		"@tool": "raw_gdscript_line['@tool']",
	}
	for declaration_text: String in expected_trees_by_declaration:
		var root_blocks: Array[BetterDotBlocksNode] = _parse_source(declaration_text)
		_assert_equals.call(
			_describe_block(root_blocks[0]),
			expected_trees_by_declaration[declaration_text],
			"Declaration gets separate sockets: " + declaration_text
		)
		_assert_equals.call(
			BetterDotBlocksGdscriptSerializer.format_block_code(root_blocks[0]),
			declaration_text,
			"Declaration round-trips byte-for-byte: " + declaration_text
		)


func _check_realistic_round_trips() -> void:
	var sample_source: String = FileAccess.get_file_as_string(SAMPLE_SCRIPT_PATH)
	var realistic_source: String = "\n".join(REALISTIC_SOURCE_LINES)
	for source_entry: Array in [["sample_player.gd", sample_source], ["realistic spawner script", realistic_source]]:
		var source_text: String = str(source_entry[1])
		var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
		var root_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(source_text, _catalog)
		_assert_with_detail(
			adapter.serialize_blocks_into_source(root_blocks) == source_text,
			"Script with nested blocks round-trips byte-for-byte: " + str(source_entry[0]),
			adapter.serialize_blocks_into_source(root_blocks)
		)
	var realistic_blocks: Array[BetterDotBlocksNode] = _parse_source(realistic_source)
	var nested_block_count: int = _count_nested_blocks(realistic_blocks)
	_assert_true.call(
		nested_block_count >= MINIMUM_REALISTIC_NESTED_BLOCK_COUNT,
		"A realistic script produces many nested value blocks (" + str(nested_block_count) + ")"
	)
	_assert_true.call(
		_has_unique_node_ids(realistic_blocks),
		"Nested blocks get node ids that never collide with line blocks"
	)


func _check_parentheses_added_when_nesting_changes_meaning() -> void:
	var workspace: BetterDotBlocksWorkspaceState = _create_workspace_from_source("print(a * b)\nprint(c)")
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	var multiply_block: BetterDotBlocksNode = workspace.document.root_blocks[0].content.sockets[0].nested_block
	var add_template: BetterDotBlocksTemplate = _catalog.find_template_by_id(BetterDotBlocksPaletteCatalog.TEMPLATE_ADD)
	tree_editor.drop_template_into_socket(workspace, add_template, multiply_block.identity.node_id, 0)
	_assert_equals.call(
		_serialize_workspace(workspace),
		"print((first + second) * b)\nprint(c)",
		"Dropping + into the left of * adds parentheses so the meaning is kept"
	)
	var duplicated_block: BetterDotBlocksNode = tree_editor.duplicate_node_by_id(
		workspace,
		workspace.document.root_blocks[0].identity.node_id
	)
	_assert_true.call(
		duplicated_block != null
		and _serialize_workspace(workspace) == "print((first + second) * b)\nprint((first + second) * b)\nprint(c)"
		and _has_unique_node_ids(workspace.document.root_blocks),
		"Duplicating a block deep-copies its nested blocks with fresh node ids"
	)


# --- Drag and drop through real mouse events ---------------------------------------------------

func _check_palette_value_block_nests_by_drag() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	await _select_category(mounted, BetterDotBlocksPaletteCatalog.CATEGORY_OPERATORS)
	var add_preview: BetterDotBlocksBlockWidget = _find_palette_preview(mounted, BetterDotBlocksPaletteCatalog.TEMPLATE_ADD)
	var print_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(score)")
	await _drag_with_mouse(add_preview.global_position + Vector2(2.0, 2.0), _own_sockets(print_widget)[0].get_global_rect().get_center())
	_assert_source_contains(mounted, "\t\tprint(first + second)\n", "A palette + block dropped on a socket nests there")
	var print_node: BetterDotBlocksNode = _find_node_by_code(mounted, "print(first + second)")
	_assert_true.call(
		print_node != null and print_node.content.sockets[0].has_nested_block(),
		"The dropped value block is a nested block, not flattened text (maintainer report 1)"
	)
	var nested_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "first + second")
	_assert_true.call(
		nested_widget != null and _own_sockets(nested_widget).size() == 2,
		"The nested + block renders inside the print block with its own two inputs"
	)
	_unmount(mounted)


func _check_depth_three_nesting_by_drag() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	await _select_category(mounted, BetterDotBlocksPaletteCatalog.CATEGORY_OPERATORS)
	await _drag_palette_into_socket(mounted, BetterDotBlocksPaletteCatalog.TEMPLATE_ADD, "print(score)", 0)
	await _drag_palette_into_socket(mounted, BetterDotBlocksPaletteCatalog.TEMPLATE_MULTIPLY, "first + second", 0)
	await _drag_palette_into_socket(mounted, BetterDotBlocksPaletteCatalog.TEMPLATE_SUBTRACT, "speed * delta_seconds", 1)
	_assert_source_contains(
		mounted,
		"\t\tprint(speed * (first - second) + second)\n",
		"Three levels of value blocks nest by drag, with parentheses where precedence needs them"
	)
	var print_node: BetterDotBlocksNode = _find_node_by_code(mounted, "print(speed * (first - second) + second)")
	_assert_equals.call(_measure_nesting_depth(print_node), 3, "The nested blocks are three levels deep")
	_unmount(mounted)


func _check_drag_nested_block_out_to_line() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	var comparison_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "(50 != my_variable)")
	var last_print_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(my_variable + 1, \"a\")")
	var grab_point: Vector2 = _value_grab_point(comparison_widget)
	var grab_offset: Vector2 = grab_point - comparison_widget.global_position
	var drop_top_left: Vector2 = last_print_widget.global_position + Vector2(0.0, last_print_widget.size.y)
	await _drag_with_mouse(grab_point, drop_top_left + grab_offset)
	var if_node: BetterDotBlocksNode = mounted.workspace.document.root_blocks[4].structure.child_blocks[0]
	_assert_true.call(
		not if_node.content.sockets[0].has_nested_block() and if_node.content.sockets[0].current_text.is_empty(),
		"Dragging a nested block out leaves its socket empty and editable"
	)
	_assert_source_contains(
		mounted,
		"\tif :\n\t\tprint(score)\n",
		"The emptied socket serializes as empty text"
	)
	_assert_source_contains(
		mounted,
		"\tprint(my_variable + 1, \"a\")\n\t(50 != my_variable)",
		"The dragged-out block becomes its own line where it was dropped"
	)
	await _settle_frames()
	var empty_socket: LineEdit = _own_sockets(_find_canvas_widget(mounted, "if :"))[0]
	_assert_true.call(empty_socket != null and empty_socket.editable, "The emptied socket is a text field again")
	_unmount(mounted)


func _check_drag_nested_block_into_other_nested_socket() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	var comparison_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "(50 != my_variable)")
	var sum_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "my_variable + 1")
	await _drag_with_mouse(_value_grab_point(comparison_widget), _own_sockets(sum_widget)[1].get_global_rect().get_center())
	_assert_source_contains(
		mounted,
		"\tprint(my_variable + (50 != my_variable), \"a\")",
		"A nested block dragged onto another nested block's socket moves there"
	)
	_assert_source_contains(mounted, "\tif :\n", "The block's old socket is emptied")
	_unmount(mounted)


func _check_never_drops_into_own_descendant() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(["func _ready() -> void:", "\tprint((a + b * c))"])
	var sum_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "(a + b * c)")
	var product_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "b * c")
	var product_socket: LineEdit = _own_sockets(product_widget)[1]
	var drag_payload: Variant = sum_widget._get_drag_data(VALUE_GRAB_INSET_PIXELS)
	_assert_true.call(
		not product_socket._can_accept_payload(drag_payload),
		"A block's own nested sockets refuse it while dragging"
	)
	var tree_editor: BetterDotBlocksTreeEditor = BetterDotBlocksTreeEditor.new()
	_assert_true.call(
		not tree_editor.drop_existing_node_into_socket(mounted.workspace, sum_widget.get_node_id(), product_widget.get_node_id(), 1),
		"The tree editor refuses to nest a block inside its own descendant"
	)
	var ready_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "func _ready() -> void:")
	_assert_true.call(
		not BetterDotBlocksBlockWidget.can_drop_payload_into_socket(ready_widget._get_drag_data(GRAB_INSET_PIXELS), product_widget.get_node_id()),
		"C-blocks can never go into sockets"
	)
	_assert_equals.call(mounted.serialize(), "func _ready() -> void:\n\tprint((a + b * c))", "Refused drops change nothing")
	_unmount(mounted)


func _check_nested_block_dragged_to_palette_is_deleted() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	var sum_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "my_variable + 1")
	var palette_center: Vector2 = mounted.view.get_palette_drawer().get_global_rect().get_center()
	await _drag_with_mouse(_value_grab_point(sum_widget), palette_center)
	_assert_source_contains(mounted, "\tprint(, \"a\")", "Dragging a nested block onto the palette deletes it and empties its socket")
	_unmount(mounted)


func _check_editing_nested_socket_text_updates_code() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	var sum_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "my_variable + 1")
	var right_socket: LineEdit = _own_sockets(sum_widget)[1]
	right_socket.text = "42"
	right_socket.text_changed.emit("42")
	_assert_source_contains(mounted, "\tprint(my_variable + 42, \"a\")", "Typing into a nested block's socket updates the code")
	_unmount(mounted)


func _check_statement_stacking_into_nested_body() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	_assert_true.call(
		_find_canvas_widget(mounted, "if (50 != my_variable):") != null,
		"The if block with a nested condition is on the canvas"
	)
	var last_print_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(my_variable + 1, \"a\")")
	var score_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "print(score)")
	var drop_top_left: Vector2 = score_widget.global_position + Vector2(0.0, score_widget.size.y)
	await _drag_with_mouse(last_print_widget.global_position + GRAB_INSET_PIXELS, drop_top_left + GRAB_INSET_PIXELS)
	_assert_source_contains(
		mounted,
		"\tif (50 != my_variable):\n\t\tprint(score)\n\t\tprint(my_variable + 1, \"a\")\n",
		"A statement block stacks into an if body below its first line"
	)
	_unmount(mounted)


func _check_error_outline_skips_nested_value_blocks() -> void:
	var mounted: MountedWorkspace = await _mount_workspace(NESTING_SOURCE_LINES)
	var if_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, "if (50 != my_variable):")
	var error_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	error_report.first_error_line_number = if_widget.get_bound_node().structure.line_number
	error_report.error_count = 1
	error_report.error_line_numbers = [error_report.first_error_line_number]
	var canvas_panel: BetterDotBlocksCanvasPanel = mounted.view.get_canvas_panel()
	canvas_panel.display_script_error_report(error_report)
	await _settle_frames()
	var outline_rects: Array[Rect2] = canvas_panel._layout.error_display.get_highlight_rects_global()
	var if_header_rect: Rect2 = Rect2(if_widget.global_position, if_widget.get_combined_minimum_size())
	_assert_true.call(
		outline_rects.size() == 1 and outline_rects[0].encloses(Rect2(if_header_rect.position, Vector2(if_header_rect.size.x, 1.0))),
		"An error on a line with nested value blocks outlines the line's statement block, not a nested block"
	)
	_unmount(mounted)


# --- Helpers -------------------------------------------------------------------------------------

func _parse_expression(expression_text: String) -> BetterDotBlocksNode:
	var parser: BetterDotBlocksExpressionParser = BetterDotBlocksExpressionParser.new()
	return parser.parse_expression(expression_text, BetterDotBlocksExpressionParser.NodeIdSequence.new())


func _parse_source(source_text: String) -> Array[BetterDotBlocksNode]:
	return BetterDotBlocksGdscriptAdapter.new().parse_source_into_blocks(source_text, _catalog)


func _format_or_empty(block_node: BetterDotBlocksNode) -> String:
	if block_node == null:
		return ""
	return BetterDotBlocksGdscriptSerializer.format_block_code(block_node)


func _describe_block(block_node: BetterDotBlocksNode) -> String:
	if block_node == null:
		return "<text>"
	var socket_descriptions: PackedStringArray = []
	for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
		if socket_entry.has_nested_block():
			socket_descriptions.append(_describe_block(socket_entry.nested_block))
			continue
		socket_descriptions.append("'" + socket_entry.current_text + "'")
	return block_node.identity.template_id + "[" + ", ".join(socket_descriptions) + "]"


func _count_nested_blocks(blocks: Array[BetterDotBlocksNode]) -> int:
	var nested_count: int = 0
	for block_node: BetterDotBlocksNode in _collect_all_blocks(blocks):
		if block_node.content.shape_kind == BetterDotBlocksTemplate.ShapeKind.VALUE_EXPRESSION:
			nested_count += 1
	return nested_count


func _has_unique_node_ids(blocks: Array[BetterDotBlocksNode]) -> bool:
	var seen_node_ids: Dictionary = {}
	for block_node: BetterDotBlocksNode in _collect_all_blocks(blocks):
		if seen_node_ids.has(block_node.identity.node_id):
			return false
		seen_node_ids[block_node.identity.node_id] = true
	return true


func _collect_all_blocks(blocks: Array[BetterDotBlocksNode]) -> Array[BetterDotBlocksNode]:
	var collected_blocks: Array[BetterDotBlocksNode] = []
	for block_node: BetterDotBlocksNode in blocks:
		collected_blocks.append(block_node)
		collected_blocks.append_array(_collect_all_blocks(block_node.structure.child_blocks))
		collected_blocks.append_array(_collect_socket_blocks(block_node))
	return collected_blocks


func _collect_socket_blocks(block_node: BetterDotBlocksNode) -> Array[BetterDotBlocksNode]:
	var nested_blocks: Array[BetterDotBlocksNode] = []
	for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
		if socket_entry.has_nested_block():
			nested_blocks.append_array(_collect_all_blocks([socket_entry.nested_block] as Array[BetterDotBlocksNode]))
	return nested_blocks


func _measure_nesting_depth(block_node: BetterDotBlocksNode) -> int:
	var deepest_child_depth: int = 0
	for socket_entry: BetterDotBlocksSocketData in block_node.content.sockets:
		if socket_entry.has_nested_block():
			deepest_child_depth = maxi(deepest_child_depth, 1 + _measure_nesting_depth(socket_entry.nested_block))
	return deepest_child_depth


func _create_workspace_from_source(source_text: String) -> BetterDotBlocksWorkspaceState:
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var root_blocks: Array[BetterDotBlocksNode] = adapter.parse_source_into_blocks(source_text, _catalog)
	workspace.reset_document_blocks(root_blocks, adapter.get_last_highest_node_id())
	return workspace


func _serialize_workspace(workspace: BetterDotBlocksWorkspaceState) -> String:
	return BetterDotBlocksGdscriptAdapter.new().serialize_blocks_into_source(workspace.document.root_blocks)


func _mount_workspace(source_lines: Array[String]) -> MountedWorkspace:
	var mounted: MountedWorkspace = MountedWorkspace.new()
	mounted.catalog = _catalog
	mounted.workspace = _create_workspace_from_source("\n".join(source_lines))
	mounted.catalog.populate_workspace_palette(mounted.workspace)
	mounted.view = BetterDotBlocksWorkspaceView.new()
	mounted.view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_tree.root.add_child(mounted.view)
	mounted.view.initialize_workspace(mounted.workspace, mounted.catalog)
	await _settle_frames()
	return mounted


func _unmount(mounted: MountedWorkspace) -> void:
	mounted.view.free()


func _select_category(mounted: MountedWorkspace, category_id: String) -> void:
	mounted.view.get_category_header().category_selected.emit(category_id)
	await _settle_frames()


func _drag_palette_into_socket(
	mounted: MountedWorkspace,
	template_id: String,
	target_code: String,
	socket_index: int
) -> void:
	var preview: BetterDotBlocksBlockWidget = _find_palette_preview(mounted, template_id)
	var target_widget: BetterDotBlocksBlockWidget = _find_canvas_widget(mounted, target_code)
	if preview == null or target_widget == null:
		_assert_true.call(false, "Drag source and target exist for " + template_id + " into " + target_code)
		return
	var target_socket: LineEdit = _own_sockets(target_widget)[socket_index]
	await _drag_with_mouse(preview.global_position + Vector2(2.0, 2.0), target_socket.get_global_rect().get_center())


func _value_grab_point(value_widget: BetterDotBlocksBlockWidget) -> Vector2:
	return value_widget.global_position + Vector2(VALUE_GRAB_INSET_PIXELS.x, value_widget.size.y * 0.5)


func _settle_frames() -> void:
	for _frame_index: int in range(SETTLE_FRAME_COUNT):
		await _scene_tree.process_frame


func _drag_with_mouse(start_point: Vector2, end_point: Vector2) -> void:
	_push_left_button(start_point, true)
	await _scene_tree.process_frame
	var previous_point: Vector2 = start_point
	var nudged_start: Vector2 = start_point + DRAG_START_NUDGE_PIXELS
	for step_index: int in range(DRAG_STEP_COUNT + 1):
		var motion_point: Vector2 = nudged_start.lerp(end_point, float(step_index) / float(DRAG_STEP_COUNT))
		_push_motion(motion_point, motion_point - previous_point)
		previous_point = motion_point
		await _scene_tree.process_frame
	_push_left_button(end_point, false)
	await _settle_frames()


func _push_left_button(point: Vector2, is_pressed: bool) -> void:
	var button_event: InputEventMouseButton = InputEventMouseButton.new()
	button_event.button_index = MOUSE_BUTTON_LEFT
	button_event.pressed = is_pressed
	button_event.button_mask = MOUSE_BUTTON_MASK_LEFT if is_pressed else 0
	button_event.position = point
	button_event.global_position = point
	_scene_tree.root.push_input(button_event)


func _push_motion(point: Vector2, relative_pixels: Vector2) -> void:
	var motion_event: InputEventMouseMotion = InputEventMouseMotion.new()
	motion_event.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion_event.position = point
	motion_event.global_position = point
	motion_event.relative = relative_pixels
	_scene_tree.root.push_input(motion_event)


func _assert_source_contains(mounted: MountedWorkspace, expected_fragment: String, description: String) -> void:
	_assert_with_detail(mounted.serialize().contains(expected_fragment), description, mounted.serialize())


func _assert_with_detail(condition: bool, description: String, detail_text: String) -> void:
	_assert_true.call(condition, description)
	if not condition:
		printerr("    actual: ", detail_text.c_escape())


func _find_palette_preview(mounted: MountedWorkspace, template_id: String) -> BetterDotBlocksBlockWidget:
	var previews: Array[BetterDotBlocksBlockWidget] = []
	_collect_block_widgets(mounted.view.get_palette_drawer(), previews)
	for preview: BetterDotBlocksBlockWidget in previews:
		var drag_payload: Variant = preview._get_drag_data(Vector2.ZERO)
		if BetterDotBlocksBlockWidget.extract_dragged_template_id(drag_payload) == template_id:
			return preview
	return null


func _find_canvas_widget(mounted: MountedWorkspace, block_code: String) -> BetterDotBlocksBlockWidget:
	var canvas_widgets: Array[BetterDotBlocksBlockWidget] = []
	_collect_block_widgets(mounted.view.get_canvas_panel(), canvas_widgets)
	for canvas_widget: BetterDotBlocksBlockWidget in canvas_widgets:
		var bound_node: BetterDotBlocksNode = canvas_widget.get_bound_node()
		if bound_node != null and BetterDotBlocksGdscriptSerializer.format_block_code(bound_node) == block_code:
			return canvas_widget
	return null


func _find_node_by_code(mounted: MountedWorkspace, block_code: String) -> BetterDotBlocksNode:
	for block_node: BetterDotBlocksNode in _collect_all_blocks(mounted.workspace.document.root_blocks):
		if BetterDotBlocksGdscriptSerializer.format_block_code(block_node) == block_code:
			return block_node
	return null


## Only the text sockets that belong to this block, not to blocks nested inside it.
func _own_sockets(block_widget: BetterDotBlocksBlockWidget) -> Array[LineEdit]:
	var own_sockets: Array[LineEdit] = []
	for descendant: Node in block_widget.find_children("*", "LineEdit", true, false):
		if _find_owning_block_widget(descendant) == block_widget:
			own_sockets.append(descendant as LineEdit)
	return own_sockets


func _find_owning_block_widget(descendant: Node) -> BetterDotBlocksBlockWidget:
	var ancestor_node: Node = descendant.get_parent()
	while ancestor_node != null and not (ancestor_node is BetterDotBlocksBlockWidget):
		ancestor_node = ancestor_node.get_parent()
	return ancestor_node as BetterDotBlocksBlockWidget


func _collect_block_widgets(search_root: Node, collected: Array[BetterDotBlocksBlockWidget]) -> void:
	for child_node: Node in search_root.get_children():
		if child_node is BetterDotBlocksBlockWidget:
			collected.append(child_node as BetterDotBlocksBlockWidget)
		_collect_block_widgets(child_node, collected)
