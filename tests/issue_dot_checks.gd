extends RefCounted
## Headless checks for the gutter's live error (red) and warning (yellow) dots and their tooltips.

const ERRORS_PANEL_TEXT: String = "Line 12:Unexpected \"(\" in class body.\nLine 12:Unexpected \"(\" in class body.\n"
const WARNINGS_PANEL_TEXT: String = (
	"[Ignore]Line 4 (UNUSED_VARIABLE):The local variable \"unused_thing\" is declared but never used.\n"
	+ "[Ignore]Line 5 (NARROWING_CONVERSION):Narrowing conversion (float is converted to int and loses precision).\n"
)
const TRANSLATED_ERRORS_PANEL_TEXT: String = "Línea 7:Identificador no declarado.\n"
const SAMPLE_SOURCE: String = "extends Node2D\n\nfunc _ready() -> void:\n\tvar unused_thing = 5\n\tvar whole: int = 3.5\n\tprint(\"hello\")\n"

var _scene_tree: SceneTree = null
var _assert_true: Callable
var _assert_equals: Callable


func run_checks(scene_tree: SceneTree, assert_true: Callable, assert_equals: Callable) -> void:
	_scene_tree = scene_tree
	_assert_true = assert_true
	_assert_equals = assert_equals
	_verify_panel_parsing()
	_verify_fallback_without_panels()
	await _verify_gutter_dots_and_tooltips()


func _verify_panel_parsing() -> void:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_issue_panel_text(report, ERRORS_PANEL_TEXT, false)
	BetterDotBlocksScriptErrorReader.apply_issue_panel_text(report, WARNINGS_PANEL_TEXT, true)
	_assert_equals.call(report.issues.size(), 3, "Errors and warnings are read per line, duplicates once")
	var issues_by_line_number: Dictionary = report.collect_issues_by_line_number()
	var line_four_issue: BetterDotBlocksScriptErrorReport.ScriptIssue = issues_by_line_number[4][0]
	_assert_true.call(
		line_four_issue.is_warning
		and line_four_issue.warning_code == "UNUSED_VARIABLE"
		and line_four_issue.message.begins_with("The local variable"),
		"A warning keeps its line, Godot warning code and message"
	)
	var line_twelve_issue: BetterDotBlocksScriptErrorReport.ScriptIssue = issues_by_line_number[12][0]
	_assert_true.call(
		not line_twelve_issue.is_warning and line_twelve_issue.message == "Unexpected \"(\" in class body.",
		"An error keeps its line and message"
	)
	var translated_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_issue_panel_text(translated_report, TRANSLATED_ERRORS_PANEL_TEXT, false)
	_assert_true.call(
		translated_report.issues.size() == 1 and translated_report.issues[0].line_number == 7,
		"Issue lines are read from a translated editor too"
	)


func _verify_fallback_without_panels() -> void:
	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_status_error_text(report, "Error at (9, 2): Expected end of statement.")
	BetterDotBlocksScriptErrorReader.add_fallback_error_issues(report)
	_assert_true.call(
		report.issues.size() == 1
		and report.issues[0].line_number == 9
		and report.issues[0].message == "Expected end of statement.",
		"Without the issue panels, the status bar's first error still gets a dot"
	)


func _verify_gutter_dots_and_tooltips() -> void:
	var catalog: BetterDotBlocksPaletteCatalog = BetterDotBlocksPaletteCatalog.new()
	var workspace: BetterDotBlocksWorkspaceState = BetterDotBlocksWorkspaceState.new()
	catalog.populate_workspace_palette(workspace)
	var adapter: BetterDotBlocksGdscriptAdapter = BetterDotBlocksGdscriptAdapter.new()
	workspace.reset_document_blocks(
		adapter.parse_source_into_blocks(SAMPLE_SOURCE, catalog),
		adapter.get_last_highest_node_id()
	)
	var view: BetterDotBlocksWorkspaceView = BetterDotBlocksWorkspaceView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene_tree.root.add_child(view)
	view.initialize_workspace(workspace, catalog)
	await _scene_tree.process_frame
	await _scene_tree.process_frame

	var report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()
	BetterDotBlocksScriptErrorReader.apply_issue_panel_text(report, WARNINGS_PANEL_TEXT, true)
	report.warning_count = 2
	view.display_script_error_report(report)
	var canvas_panel: BetterDotBlocksCanvasPanel = view.get_canvas_panel()
	_assert_equals.call(
		canvas_panel.get_gutter_issues_by_line_number().keys(),
		[4, 5],
		"Warning lines get dots in the block gutter"
	)
	var tooltip_text: String = canvas_panel.get_gutter_tooltip_at_line(5)
	_assert_true.call(
		tooltip_text.contains("NARROWING_CONVERSION") and tooltip_text.contains("Narrowing conversion"),
		"Hovering a dot shows the line's warning text"
	)
	_assert_equals.call(canvas_panel.get_gutter_tooltip_at_line(6), "", "Lines without issues have no tooltip")

	view.display_script_error_report(BetterDotBlocksScriptErrorReport.new())
	_assert_true.call(
		canvas_panel.get_gutter_issues_by_line_number().is_empty(),
		"Fixing the script clears the dots"
	)
	view.free()
