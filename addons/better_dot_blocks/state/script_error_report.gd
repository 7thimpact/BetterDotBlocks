@tool
class_name BetterDotBlocksScriptErrorReport
extends RefCounted
## Snapshot of the GDScript errors and warnings Godot's script editor found in the edited script.

const NO_LINE_NUMBER: int = 0

var error_count: int = 0
var warning_count: int = 0
## One-based line of the first error, or NO_LINE_NUMBER when the editor did not say.
var first_error_line_number: int = NO_LINE_NUMBER
var first_error_column_number: int = NO_LINE_NUMBER
var first_error_message: String = ""
## One-based lines Godot marked as erroneous; several when the script has several errors.
var error_line_numbers: Array[int] = []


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
	)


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
