@tool
class_name BetterDotBlocksScriptErrorReport
extends RefCounted
## Snapshot of the GDScript errors and warnings Godot's script editor found in the edited script.

const NO_LINE_NUMBER: int = 0


## One problem on one line, as Godot's script editor lists it.
class ScriptIssue extends RefCounted:
	var line_number: int = NO_LINE_NUMBER
	var is_warning: bool = false
	## Godot's warning name such as UNUSED_VARIABLE; empty for errors.
	var warning_code: String = ""
	var message: String = ""

	func _init(
		issue_line_number: int = NO_LINE_NUMBER,
		issue_is_warning: bool = false,
		issue_message: String = "",
		issue_warning_code: String = ""
	) -> void:
		line_number = issue_line_number
		is_warning = issue_is_warning
		message = issue_message
		warning_code = issue_warning_code

	func format_for_tooltip() -> String:
		if not is_warning:
			return "Error: " + message
		if warning_code.is_empty():
			return "Warning: " + message
		return "Warning (" + warning_code + "): " + message


var error_count: int = 0
var warning_count: int = 0
## One-based line of the first error, or NO_LINE_NUMBER when the editor did not say.
var first_error_line_number: int = NO_LINE_NUMBER
var first_error_column_number: int = NO_LINE_NUMBER
var first_error_message: String = ""
## One-based lines Godot marked as erroneous; several when the script has several errors.
var error_line_numbers: Array[int] = []
## Every error and warning with its line and message, in the order Godot listed them.
var issues: Array[ScriptIssue] = []


func has_errors() -> bool:
	return error_count > 0 or not first_error_message.is_empty()


func has_warnings() -> bool:
	return warning_count > 0


func is_same_report_as(other_report: BetterDotBlocksScriptErrorReport) -> bool:
	if other_report == null:
		return false
	return (
		error_count == other_report.error_count
		and warning_count == other_report.warning_count
		and first_error_line_number == other_report.first_error_line_number
		and first_error_column_number == other_report.first_error_column_number
		and first_error_message == other_report.first_error_message
		and error_line_numbers == other_report.error_line_numbers
		and _describe_issues() == other_report._describe_issues()
	)


## Godot sometimes lists the same error twice for one line; the tooltip shows it once.
func add_issue(issue: ScriptIssue) -> void:
	for existing_issue: ScriptIssue in issues:
		if (
			existing_issue.line_number == issue.line_number
			and existing_issue.is_warning == issue.is_warning
			and existing_issue.message == issue.message
		):
			return
	issues.append(issue)


## Line number -> Array of ScriptIssue, so the gutter can mark and explain each line.
func collect_issues_by_line_number() -> Dictionary:
	var issues_by_line_number: Dictionary = {}
	for issue: ScriptIssue in issues:
		if not issues_by_line_number.has(issue.line_number):
			issues_by_line_number[issue.line_number] = []
		(issues_by_line_number[issue.line_number] as Array).append(issue)
	return issues_by_line_number


func _describe_issues() -> String:
	var descriptions: PackedStringArray = []
	for issue: ScriptIssue in issues:
		descriptions.append(str(issue.line_number) + ":" + str(issue.is_warning) + ":" + issue.message)
	return "\n".join(descriptions)


## The line the canvas should point at: the reported first error, else the first marked line.
func resolve_primary_line_number() -> int:
	if first_error_line_number != NO_LINE_NUMBER:
		return first_error_line_number
	if error_line_numbers.is_empty():
		return NO_LINE_NUMBER
	return error_line_numbers[0]


## Every line to highlight, always including the primary line even when no line was marked.
func collect_highlight_line_numbers() -> Array[int]:
	var highlight_line_numbers: Array[int] = error_line_numbers.duplicate()
	var primary_line_number: int = resolve_primary_line_number()
	if primary_line_number != NO_LINE_NUMBER and not highlight_line_numbers.has(primary_line_number):
		highlight_line_numbers.append(primary_line_number)
	return highlight_line_numbers
