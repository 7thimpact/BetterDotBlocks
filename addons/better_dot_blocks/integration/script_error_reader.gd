@tool
class_name BetterDotBlocksScriptErrorReader
extends RefCounted
## Reads the result of Godot's own GDScript validation out of the script editor's UI.
##
## Godot 4.3 exposes no scripting API for ScriptLanguage.validate(), and compiling
## a GDScript copy prints every parse error to the Output panel. The hidden
## ScriptTextEditor keeps validating on its idle timer (measured: it runs while
## its TabContainer is hidden), so the canvas reads what that pass leaves behind:
## the CodeTextEditor status bar (error Label "Error at (line, column): message",
## then the error-count and warning-count Buttons) and the line background
## colour it puts on every error line. Controls are found by structure, not by
## their translated tooltips, so non-English editors read the same way.

const IDLE_TIMEOUT_METHOD_SUFFIX: String = "_text_changed_idle_timeout"
const EDITED_SCRIPT_CHANGED_SIGNAL: String = "edited_script_changed"
const ERROR_LOCATION_PATTERN: String = "\\((\\d+)\\s*,\\s*(\\d+)\\)\\s*:?\\s*(.*)$"
const LINE_GROUP_INDEX: int = 1
const COLUMN_GROUP_INDEX: int = 2
const MESSAGE_GROUP_INDEX: int = 3
const ERROR_COUNT_BUTTON_OFFSET: int = 0
const WARNING_COUNT_BUTTON_OFFSET: int = 1
const FIRST_LINE_NUMBER: int = 1
## Panel lines read "Line 8:message" (errors) or "[Ignore]Line 6 (UNUSED_VARIABLE):message"
## (warnings). "Line" and "Ignore" are translated, so only the number, code and colon are matched.
const ISSUE_LINE_PATTERN: String = "^\\D*?(\\d+)(?:\\s*\\(([A-Z0-9_]+)\\))?\\s*:(.*)$"
const ISSUE_LINE_GROUP_INDEX: int = 1
const ISSUE_CODE_GROUP_INDEX: int = 2
const ISSUE_MESSAGE_GROUP_INDEX: int = 3
## ScriptTextEditor puts its warnings panel, then its errors panel, after the CodeTextEditor.
const WARNINGS_PANEL_ORDER: int = 0
const ERRORS_PANEL_ORDER: int = 1


class StatusBarControls extends RefCounted:
	## Nullable when the CodeEdit is not inside a CodeTextEditor (headless or a future layout).
	var error_label: Label = null
	var error_count_button: Button = null
	var warning_count_button: Button = null


static var _location_expression: RegEx = null
static var _issue_line_expression: RegEx = null


static func read_report(code_edit: CodeEdit) -> BetterDotBlocksScriptErrorReport:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	if not is_instance_valid(code_edit):
		return report
	report.error_line_numbers = collect_marked_line_numbers(code_edit)
	var status_controls: StatusBarControls = find_status_bar_controls(code_edit)
	if status_controls.error_label != null:
		apply_status_error_text(report, status_controls.error_label.text)
	report.error_count = maxi(
		read_count_button(status_controls.error_count_button),
		1 if report.has_errors() else 0
	)
	report.warning_count = read_count_button(status_controls.warning_count_button)
	read_issue_panels(code_edit, report)
	if report.issues.is_empty():
		add_fallback_error_issues(report)
	return report


## Reads every listed error and warning, with messages, from the editor's hidden issue panels.
static func read_issue_panels(code_edit: CodeEdit, report: BetterDotBlocksScriptErrorReport) -> void:
	var issue_panels: Array[RichTextLabel] = find_issue_panels(code_edit)
	if issue_panels.size() <= ERRORS_PANEL_ORDER:
		return
	apply_issue_panel_text(report, issue_panels[ERRORS_PANEL_ORDER].get_parsed_text(), false)
	apply_issue_panel_text(report, issue_panels[WARNINGS_PANEL_ORDER].get_parsed_text(), true)
	report.warning_count = maxi(report.warning_count, _count_warnings(report))


static func apply_issue_panel_text(
	report: BetterDotBlocksScriptErrorReport,
	panel_text: String,
	is_warning_panel: bool
) -> void:
	for panel_line: String in panel_text.split("\n", false):
		var issue_match: RegExMatch = _resolve_issue_line_expression().search(panel_line.strip_edges())
		if issue_match == null:
			continue
		report.add_issue(BetterDotBlocksScriptErrorReport.ScriptIssue.new(
			issue_match.get_string(ISSUE_LINE_GROUP_INDEX).to_int(),
			is_warning_panel,
			issue_match.get_string(ISSUE_MESSAGE_GROUP_INDEX).strip_edges(),
			issue_match.get_string(ISSUE_CODE_GROUP_INDEX)
		))


## Without the panels (another editor layout) the status bar's first error still gets a dot.
static func add_fallback_error_issues(report: BetterDotBlocksScriptErrorReport) -> void:
	var primary_line_number: int = report.resolve_primary_line_number()
	for line_number: int in report.collect_highlight_line_numbers():
		var message: String = report.first_error_message if line_number == primary_line_number else ""
		report.add_issue(BetterDotBlocksScriptErrorReport.ScriptIssue.new(
			line_number,
			false,
			message if not message.is_empty() else "This line has an error."
		))


## The RichTextLabels next to the CodeTextEditor, in order: warnings panel, then errors panel.
static func find_issue_panels(code_edit: CodeEdit) -> Array[RichTextLabel]:
	var issue_panels: Array[RichTextLabel] = []
	if not is_instance_valid(code_edit) or code_edit.get_parent() == null:
		return issue_panels
	var editor_split: Node = code_edit.get_parent().get_parent()
	if editor_split == null:
		return issue_panels
	for sibling_node: Node in editor_split.get_children():
		if sibling_node is RichTextLabel:
			issue_panels.append(sibling_node as RichTextLabel)
	return issue_panels


static func _count_warnings(report: BetterDotBlocksScriptErrorReport) -> int:
	var warning_count: int = 0
	for issue: BetterDotBlocksScriptErrorReport.ScriptIssue in report.issues:
		if issue.is_warning:
			warning_count += 1
	return warning_count


static func apply_status_error_text(report: BetterDotBlocksScriptErrorReport, status_text: String) -> void:
	var trimmed_text: String = status_text.strip_edges()
	if trimmed_text.is_empty():
		return
	var location_match: RegExMatch = _resolve_location_expression().search(trimmed_text)
	if location_match == null:
		report.first_error_message = trimmed_text
		return
	report.first_error_line_number = location_match.get_string(LINE_GROUP_INDEX).to_int()
	report.first_error_column_number = location_match.get_string(COLUMN_GROUP_INDEX).to_int()
	report.first_error_message = location_match.get_string(MESSAGE_GROUP_INDEX).strip_edges()


static func collect_marked_line_numbers(code_edit: CodeEdit) -> Array[int]:
	var marked_line_numbers: Array[int] = []
	for line_index: int in range(code_edit.get_line_count()):
		if code_edit.get_line_background_color(line_index).a > 0.0:
			marked_line_numbers.append(line_index + FIRST_LINE_NUMBER)
	return marked_line_numbers


static func read_count_button(count_button: Button) -> int:
	if count_button == null or not count_button.visible:
		return 0
	var count_text: String = count_button.text.strip_edges()
	return count_text.to_int() if count_text.is_valid_int() else 0


static func find_status_bar_controls(code_edit: CodeEdit) -> StatusBarControls:
	var status_controls: StatusBarControls = StatusBarControls.new()
	var text_editor_root: Node = code_edit.get_parent()
	if text_editor_root == null:
		return status_controls
	for candidate_node: Node in text_editor_root.get_children():
		if candidate_node is HBoxContainer and _fill_status_controls(candidate_node, status_controls):
			return status_controls
	return status_controls


## Nullable: the CodeTextEditor timer whose timeout re-validates the script.
static func find_idle_validation_timer(code_edit: CodeEdit) -> Timer:
	if not is_instance_valid(code_edit) or code_edit.get_parent() == null:
		return null
	for candidate_node: Node in code_edit.get_parent().get_children():
		if candidate_node is Timer and _is_idle_validation_timer(candidate_node as Timer):
			return candidate_node as Timer
	return null


## Nullable: the ScriptEditorBase ancestor that announces each finished validation.
static func find_validation_announcer(code_edit: CodeEdit) -> Node:
	if not is_instance_valid(code_edit):
		return null
	var ancestor_node: Node = code_edit.get_parent()
	while ancestor_node != null:
		if ancestor_node.has_signal(EDITED_SCRIPT_CHANGED_SIGNAL):
			return ancestor_node
		ancestor_node = ancestor_node.get_parent()
	return null


static func _fill_status_controls(status_bar: Node, status_controls: StatusBarControls) -> bool:
	var error_scroll: ScrollContainer = _find_first_child_scroll(status_bar)
	if error_scroll == null:
		return false
	status_controls.error_label = _find_first_child_label(error_scroll)
	var trailing_buttons: Array[Button] = _collect_buttons_after(status_bar, error_scroll.get_index())
	if trailing_buttons.size() > ERROR_COUNT_BUTTON_OFFSET:
		status_controls.error_count_button = trailing_buttons[ERROR_COUNT_BUTTON_OFFSET]
	if trailing_buttons.size() > WARNING_COUNT_BUTTON_OFFSET:
		status_controls.warning_count_button = trailing_buttons[WARNING_COUNT_BUTTON_OFFSET]
	return status_controls.error_label != null


static func _find_first_child_scroll(parent_node: Node) -> ScrollContainer:
	for child_node: Node in parent_node.get_children():
		if child_node is ScrollContainer:
			return child_node as ScrollContainer
	return null


static func _find_first_child_label(parent_node: Node) -> Label:
	for child_node: Node in parent_node.get_children():
		if child_node is Label:
			return child_node as Label
	return null


## Plain Buttons only: the zoom MenuButton that follows in the status bar is not a count.
static func _collect_buttons_after(parent_node: Node, start_index: int) -> Array[Button]:
	var buttons: Array[Button] = []
	for child_index: int in range(start_index + 1, parent_node.get_child_count()):
		var child_node: Node = parent_node.get_child(child_index)
		if child_node is Button and not (child_node is MenuButton):
			buttons.append(child_node as Button)
	return buttons


static func _is_idle_validation_timer(candidate_timer: Timer) -> bool:
	for connection: Dictionary in candidate_timer.timeout.get_connections():
		var connected_callable: Callable = connection.get("callable", Callable())
		if str(connected_callable.get_method()).ends_with(IDLE_TIMEOUT_METHOD_SUFFIX):
			return true
	return false


static func _resolve_issue_line_expression() -> RegEx:
	if _issue_line_expression == null:
		_issue_line_expression = RegEx.create_from_string(ISSUE_LINE_PATTERN)
	return _issue_line_expression


static func _resolve_location_expression() -> RegEx:
	if _location_expression == null:
		_location_expression = RegEx.create_from_string(ERROR_LOCATION_PATTERN)
	return _location_expression
