extends RefCounted
## Headless checks for live GDScript error display: reading Godot's validation UI, the canvas
## error strip and block outline, and the debounced validation trigger.

const SHORT_DEBOUNCE_SECONDS: float = 0.05
const DEBOUNCE_SETTLE_SECONDS: float = 0.25
const LAYOUT_SETTLE_FRAME_COUNT: int = 3
const RAPID_REQUEST_COUNT: int = 5
const POSITION_TOLERANCE_PIXELS: float = 4.0
const HARNESS_SIZE_PIXELS: Vector2 = Vector2(1200.0, 700.0)
const IF_LINE_NUMBER: int = 7
const NESTED_PRINT_LINE_NUMBER: int = 8
const ERROR_COLUMN_NUMBER: int = 5
const MISSING_CONDITION_MESSAGE: String = "Expected conditional expression after \"if\"."
const MARK_COLOR: Color = Color(1.0, 0.47, 0.42, 0.3)
const EMPTY_IF_PATTERN: String = "^\\s*if\\s*:"

const SAMPLE_SOURCE: String = """extends Node2D

var move_speed_pixels: float = 220.0

func _ready() -> void:
	print("player ready")
	if move_speed_pixels > 100.0:
		print("fast")

func _process(delta_seconds: float) -> void:
	position.x += move_speed_pixels * delta_seconds"""


## Mirrors the Godot 4.3 ScriptTextEditor > CodeTextEditor layout the reader walks, with a
## tiny validator standing in for GDScriptLanguage.validate().
class FakeScriptTextEditor extends VBoxContainer:
	signal edited_script_changed()

	var code_edit: CodeEdit = CodeEdit.new()
	var error_label: Label = Label.new()
	var error_count_button: Button = Button.new()
	var warning_count_button: Button = Button.new()
	var idle_timer: Timer = Timer.new()
	var validation_count: int = 0
	var _empty_if_expression: RegEx = RegEx.create_from_string(EMPTY_IF_PATTERN)

	func _init(source_code: String) -> void:
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		var text_editor: VBoxContainer = VBoxContainer.new()
		text_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(text_editor)
		code_edit.text = source_code
		code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
		text_editor.add_child(code_edit)
		text_editor.add_child(_build_status_bar())
		idle_timer.one_shot = true
		idle_timer.wait_time = 1.5
		idle_timer.timeout.connect(_text_changed_idle_timeout)
		text_editor.add_child(idle_timer)
		code_edit.text_changed.connect(idle_timer.start)

	func _build_status_bar() -> HBoxContainer:
		var status_bar: HBoxContainer = HBoxContainer.new()
		status_bar.add_child(Button.new())
		var error_scroll: ScrollContainer = ScrollContainer.new()
		error_scroll.add_child(error_label)
		status_bar.add_child(error_scroll)
		status_bar.add_child(error_count_button)
		status_bar.add_child(warning_count_button)
		var zoom_button: MenuButton = MenuButton.new()
		zoom_button.text = "100 %"
		status_bar.add_child(zoom_button)
		set_counts(0, 0)
		return status_bar

	func set_counts(error_count: int, warning_count: int) -> void:
		error_count_button.text = str(error_count)
		error_count_button.visible = error_count > 0
		warning_count_button.text = str(warning_count)
		warning_count_button.visible = warning_count > 0

	func _text_changed_idle_timeout() -> void:
		validation_count += 1
		error_label.text = ""
		set_counts(0, 0)
		for line_index: int in range(code_edit.get_line_count()):
			var is_error_line: bool = _empty_if_expression.search(code_edit.get_line(line_index)) != null
			code_edit.set_line_background_color(line_index, MARK_COLOR if is_error_line else Color(0, 0, 0, 0))
			if is_error_line and error_label.text.is_empty():
				error_label.text = "Error at (%d, %d): %s" % [line_index + 1, ERROR_COLUMN_NUMBER, MISSING_CONDITION_MESSAGE]
				set_counts(1, 0)
		edited_script_changed.emit()


class FixtureBridge extends BetterDotBlocksScriptEditorBridge:
	var fake_script: GDScript = null
	var fake_code_edit: CodeEdit = null

	func _resolve_active_script() -> Script:
		return fake_script

	func _resolve_active_code_edit() -> CodeEdit:
		return fake_code_edit


var passed_assertion_count: int = 0
var failed_assertion_count: int = 0
var _scene_tree: SceneTree = null
var _received_reports: Array[BetterDotBlocksScriptErrorReport] = []


func _init(scene_tree: SceneTree) -> void:
	_scene_tree = scene_tree


func run_all_checks() -> void:
	_verify_status_text_parsing()
	_verify_report_formatting()
	_verify_owning_block_resolution()
	await _verify_reader_on_editor_layout()
	await _verify_canvas_shows_and_clears_errors()
	await _verify_debounced_validation()
	await _verify_bridge_shows_socket_errors_live()


func _verify_status_text_parsing() -> void:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_status_error_text(report, "Error at (12, 9): Expected expression after \"=\".")
	_assert_true(
		report.first_error_line_number == 12 and report.first_error_column_number == 9
		and report.first_error_message == "Expected expression after \"=\".",
		"Reader parses line, column and message from the status bar error text"
	)
	var translated_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_status_error_text(translated_report, "Erreur à (3, 1) : Identifiant non déclaré.")
	_assert_true(
		translated_report.first_error_line_number == 3 and translated_report.first_error_message == "Identifiant non déclaré.",
		"Reader parses a translated status text by its (line, column) shape"
	)
	var bare_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_status_error_text(bare_report, "Something unexpected")
	_assert_true(
		bare_report.has_errors() and bare_report.first_error_line_number == BetterDotBlocksScriptErrorReport.NO_LINE_NUMBER,
		"Status text without a location still reports the error message"
	)
	var empty_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_status_error_text(empty_report, "   ")
	_assert_true(not empty_report.has_errors(), "Empty status text means the script is valid")


func _verify_report_formatting() -> void:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	report.first_error_line_number = 12
	report.first_error_message = "Expected expression after \"=\"."
	report.error_count = 3
	_assert_equals(
		BetterDotBlocksCanvasErrorDisplay.format_error_strip_text(report),
		"Line 12: Expected expression after \"=\".  (+2 more)",
		"Error strip text names the line, the message and the other errors"
	)
	_assert_equals(BetterDotBlocksCanvasErrorDisplay.format_warning_text(1), "1 warning", "Single warning count reads naturally")
	_assert_equals(BetterDotBlocksCanvasErrorDisplay.format_warning_text(4), "4 warnings", "Plural warning count reads naturally")


func _verify_owning_block_resolution() -> void:
	var snapshots: Array[Dictionary] = [
		{"line_number": 1, "id": "extends"},
		{"line_number": 3, "id": "multi_line_raw"},
		{"line_number": 3, "id": "nested_same_line"},
		{"line_number": 9, "id": "function"},
	]
	var owner_of_inner_line: Dictionary = BetterDotBlocksCanvasErrorDisplay.find_snapshot_owning_line(snapshots, 5)
	_assert_equals(owner_of_inner_line.get("id", ""), "nested_same_line", "Error inside a multi-line block outlines the innermost block that starts it")
	var owner_of_exact_line: Dictionary = BetterDotBlocksCanvasErrorDisplay.find_snapshot_owning_line(snapshots, 9)
	_assert_equals(owner_of_exact_line.get("id", ""), "function", "Error on a block's own line outlines that block")
	_assert_true(BetterDotBlocksCanvasErrorDisplay.find_snapshot_owning_line(snapshots, 0).is_empty(), "Error before every block outlines nothing")


func _verify_reader_on_editor_layout() -> void:
	var fake_editor: FakeScriptTextEditor = FakeScriptTextEditor.new(SAMPLE_SOURCE.replace("if move_speed_pixels > 100.0:", "if :"))
	_scene_tree.root.add_child(fake_editor)
	fake_editor.set_counts(0, 2)
	fake_editor.idle_timer.timeout.emit()
	fake_editor.set_counts(1, 2)
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReader.read_report(fake_editor.code_edit)
	_assert_true(
		report.has_errors() and report.first_error_line_number == IF_LINE_NUMBER
		and report.first_error_message == MISSING_CONDITION_MESSAGE and report.error_count == 1,
		"Reader finds the error label and count button in the CodeTextEditor status bar"
	)
	_assert_equals(report.error_line_numbers, [IF_LINE_NUMBER] as Array[int], "Reader collects the line Godot marked with the error background")
	_assert_equals(report.warning_count, 2, "Reader reads the warning count button, skipping the zoom MenuButton")
	_assert_true(
		BetterDotBlocksScriptErrorReader.find_idle_validation_timer(fake_editor.code_edit) == fake_editor.idle_timer
		and BetterDotBlocksScriptErrorReader.find_validation_announcer(fake_editor.code_edit) == fake_editor,
		"Reader finds the idle validation timer and the edited_script_changed announcer"
	)
	var lone_code_edit: CodeEdit = CodeEdit.new()
	_assert_true(not BetterDotBlocksScriptErrorReader.read_report(lone_code_edit).has_errors(), "A CodeEdit outside the script editor reads as valid")
	lone_code_edit.free()
	fake_editor.queue_free()
	await _await_frames(1)


func _verify_canvas_shows_and_clears_errors() -> void:
	var canvas: BetterDotBlocksCanvasPanel = BetterDotBlocksCanvasPanel.new()
	canvas.size = HARNESS_SIZE_PIXELS
	_scene_tree.root.add_child(canvas)
	var root_blocks: Array[BetterDotBlocksNode] = BetterDotBlocksGdscriptAdapter.new().parse_source_into_blocks(
		SAMPLE_SOURCE,
		BetterDotBlocksPaletteCatalog.new()
	)
	canvas.render_document_blocks(root_blocks, BetterDotBlocksWorkspaceState.NO_SELECTED_CONTAINER_NODE_ID)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	var display: BetterDotBlocksCanvasErrorDisplay = canvas.get_error_display()
	_assert_true(not display.error_button.visible and display.get_highlight_rects_global().is_empty(), "Canvas shows no error strip for a valid script")

	canvas.display_script_error_report(_build_report(NESTED_PRINT_LINE_NUMBER))
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	_assert_true(
		display.error_button.visible and display.error_button.text.begins_with("Line %d: " % NESTED_PRINT_LINE_NUMBER),
		"Canvas status row shows the error strip with its line"
	)
	_assert_equals(display.get_highlighted_block_line_numbers(), [NESTED_PRINT_LINE_NUMBER] as Array[int], "Nested block on the error line is the one outlined")
	_assert_true(canvas.get_gutter_error_line_numbers().has(NESTED_PRINT_LINE_NUMBER), "Gutter marks the error line number")
	_assert_true(_is_outline_on_line_block(canvas, display, NESTED_PRINT_LINE_NUMBER), "Outline rect sits on the erroring block widget")

	canvas.display_script_error_report(BetterDotBlocksScriptErrorReport.new())
	await _await_frames(1)
	_assert_true(
		not display.error_button.visible and display.get_highlight_rects_global().is_empty()
		and canvas.get_gutter_error_line_numbers().is_empty(),
		"Valid report clears the strip, outline and gutter marker"
	)
	canvas.queue_free()
	await _await_frames(1)


func _verify_debounced_validation() -> void:
	var fake_editor: FakeScriptTextEditor = FakeScriptTextEditor.new(SAMPLE_SOURCE)
	_scene_tree.root.add_child(fake_editor)
	var monitor: BetterDotBlocksScriptErrorMonitor = BetterDotBlocksScriptErrorMonitor.new()
	_scene_tree.root.add_child(monitor)
	monitor.set_debounce_seconds(SHORT_DEBOUNCE_SECONDS)
	monitor.bind_code_edit(fake_editor.code_edit)
	monitor.report_changed.connect(_record_report)
	_received_reports.clear()

	fake_editor.code_edit.set_line(IF_LINE_NUMBER - 1, "\tif :")
	for _request_index: int in range(RAPID_REQUEST_COUNT):
		monitor.request_validation()
		await _await_frames(1)
	_assert_true(monitor.is_validation_pending() and fake_editor.validation_count == 0, "Rapid block edits wait for the debounce before validating")
	await _scene_tree.create_timer(DEBOUNCE_SETTLE_SECONDS).timeout
	_assert_equals(fake_editor.validation_count, 1, "Debounced edits trigger exactly one validation pass")
	_assert_true(fake_editor.idle_timer.is_stopped(), "Early validation stops the editor's own idle pass so it does not run twice")
	_assert_true(_last_received_has_error_on(IF_LINE_NUMBER), "Monitor announces the new error report")

	fake_editor.code_edit.set_line(IF_LINE_NUMBER - 1, "\tif move_speed_pixels > 100.0:")
	monitor.request_validation()
	await _scene_tree.create_timer(DEBOUNCE_SETTLE_SECONDS).timeout
	_assert_true(not _received_reports.is_empty() and not _received_reports[-1].has_errors(), "Monitor announces when the script is valid again")
	var report_count_before_idle_pass: int = _received_reports.size()
	fake_editor.idle_timer.timeout.emit()
	_assert_equals(_received_reports.size(), report_count_before_idle_pass, "An unchanged validation result is not announced again")
	monitor.queue_free()
	fake_editor.queue_free()
	await _await_frames(1)


func _verify_bridge_shows_socket_errors_live() -> void:
	var root_container: VBoxContainer = VBoxContainer.new()
	root_container.size = HARNESS_SIZE_PIXELS
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_child(MenuButton.new())
	root_container.add_child(toolbar)
	var tab_container: TabContainer = TabContainer.new()
	tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_container.add_child(tab_container)
	var fake_editor: FakeScriptTextEditor = FakeScriptTextEditor.new(SAMPLE_SOURCE)
	tab_container.add_child(fake_editor)
	_scene_tree.root.add_child(root_container)
	var bridge: FixtureBridge = _attach_fixture_bridge(toolbar, tab_container, fake_editor)
	bridge.set_block_mode_enabled(true)
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)

	var workspace_view: BetterDotBlocksWorkspaceView = bridge.get_workspace_view() as BetterDotBlocksWorkspaceView
	var display: BetterDotBlocksCanvasErrorDisplay = workspace_view.get_canvas_panel().get_error_display()
	_edit_if_condition(bridge, workspace_view, "")
	_assert_true(not display.error_button.visible, "Typing in a socket does not validate on every keystroke")
	await _scene_tree.create_timer(DEBOUNCE_SETTLE_SECONDS).timeout
	await _await_frames(LAYOUT_SETTLE_FRAME_COUNT)
	_assert_true(display.error_button.visible and display.error_button.text.contains(MISSING_CONDITION_MESSAGE), "Clearing an if condition shows the error in block view")
	_assert_equals(display.get_highlighted_block_line_numbers(), [IF_LINE_NUMBER] as Array[int], "The emptied if block is outlined")

	_edit_if_condition(bridge, workspace_view, "move_speed_pixels > 100.0")
	await _scene_tree.create_timer(DEBOUNCE_SETTLE_SECONDS).timeout
	_assert_true(not display.error_button.visible and display.get_highlighted_block_line_numbers().is_empty(), "Fixing the condition clears the error")
	bridge.detach_from_script_editor()
	root_container.queue_free()
	await _await_frames(1)


func _attach_fixture_bridge(toolbar: HBoxContainer, tab_container: TabContainer, fake_editor: FakeScriptTextEditor) -> FixtureBridge:
	var workspace_state: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	catalog.populate_workspace_palette(workspace_state)
	var bridge: FixtureBridge = FixtureBridge.new()
	bridge.fake_script = GDScript.new()
	bridge.fake_script.source_code = SAMPLE_SOURCE
	bridge.fake_code_edit = fake_editor.code_edit
	bridge.attach_to_editor_containers(toolbar, tab_container, workspace_state, catalog)
	bridge.get_error_monitor().set_debounce_seconds(SHORT_DEBOUNCE_SECONDS)
	return bridge


func _edit_if_condition(bridge: FixtureBridge, workspace_view: BetterDotBlocksWorkspaceView, condition_text: String) -> void:
	var canvas: BetterDotBlocksCanvasPanel = workspace_view.get_canvas_panel()
	var if_node: BetterDotBlocksNode = _find_node_on_line(canvas.get_root_block_widgets(), IF_LINE_NUMBER)
	canvas.socket_value_changed.emit(if_node.identity.node_id, 0, condition_text)


func _find_node_on_line(widgets: Array[BetterDotBlocksBlockWidget], line_number: int) -> BetterDotBlocksNode:
	for widget: BetterDotBlocksBlockWidget in widgets:
		if widget.get_bound_node().structure.line_number == line_number:
			return widget.get_bound_node()
		var nested_match: BetterDotBlocksNode = _find_node_on_line(widget.get_child_block_widgets(), line_number)
		if nested_match != null:
			return nested_match
	return null


func _is_outline_on_line_block(canvas: BetterDotBlocksCanvasPanel, display: BetterDotBlocksCanvasErrorDisplay, line_number: int) -> bool:
	var rects: Array[Rect2] = display.get_highlight_rects_global()
	var snapshots: Array[Dictionary] = []
	for root_widget: BetterDotBlocksBlockWidget in canvas.get_root_block_widgets():
		root_widget.collect_transition_snapshots(snapshots, Rect2(), false, BetterDotBlocksCanvasErrorDisplay.MAXIMUM_SNAPSHOT_COUNT)
	var line_snapshot: Dictionary = BetterDotBlocksCanvasErrorDisplay.find_snapshot_owning_line(snapshots, line_number)
	if rects.size() != 1 or line_snapshot.is_empty():
		return false
	var block_position: Vector2 = line_snapshot["global_position"]
	return rects[0].get_center().distance_to(Rect2(block_position, line_snapshot["block_size"]).get_center()) < POSITION_TOLERANCE_PIXELS


func _build_report(line_number: int) -> BetterDotBlocksScriptErrorReport:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	report.first_error_line_number = line_number
	report.first_error_column_number = ERROR_COLUMN_NUMBER
	report.first_error_message = "Identifier \"fsat\" not declared in the current scope."
	report.error_count = 1
	report.error_line_numbers = [line_number]
	return report


func _record_report(report: BetterDotBlocksScriptErrorReport) -> void:
	_received_reports.append(report)


func _last_received_has_error_on(line_number: int) -> bool:
	if _received_reports.is_empty():
		return false
	return _received_reports[-1].resolve_primary_line_number() == line_number


func _await_frames(frame_count: int) -> void:
	for _frame_index: int in range(frame_count):
		await _scene_tree.process_frame


func _assert_true(condition: bool, description: String) -> void:
	if condition:
		passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	failed_assertion_count += 1
	printerr("  [FAIL] ", description)


func _assert_equals(actual_value: Variant, expected_value: Variant, description: String) -> void:
	if actual_value == expected_value:
		passed_assertion_count += 1
		print("  [PASS] ", description)
		return
	failed_assertion_count += 1
	printerr("  [FAIL] ", description, " | expected=", expected_value, " actual=", actual_value)
