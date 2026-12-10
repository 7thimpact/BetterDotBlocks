@tool
class_name BetterDotBlocksCodeEditPatcher
extends RefCounted
## Writes block-generated source into a CodeEdit by replacing only the changed line range.
##
## Assigning CodeEdit.text resets the caret to line 1 and drops every breakpoint,
## which happened on each socket keystroke; patching the changed lines keeps the
## caret, scroll position and breakpoints on untouched lines, and is one undo step.

const LINE_SEPARATOR: String = "\n"


class LineRangeEdit extends RefCounted:
	var from_line: int = 0
	var from_column: int = 0
	var to_line: int = 0
	var to_column: int = 0
	var inserted_text: String = ""


static func apply_source_text(code_edit: CodeEdit, updated_source: String) -> bool:
	if not is_instance_valid(code_edit) or code_edit.text == updated_source:
		return false
	var range_edit: LineRangeEdit = compute_line_range_edit(
		code_edit.text.split(LINE_SEPARATOR),
		updated_source.split(LINE_SEPARATOR)
	)
	var caret_line: int = code_edit.get_caret_line()
	var caret_column: int = code_edit.get_caret_column()
	var vertical_scroll: float = code_edit.scroll_vertical
	var horizontal_scroll: int = code_edit.scroll_horizontal
	code_edit.begin_complex_operation()
	code_edit.remove_text(range_edit.from_line, range_edit.from_column, range_edit.to_line, range_edit.to_column)
	code_edit.insert_text(range_edit.inserted_text, range_edit.from_line, range_edit.from_column)
	code_edit.end_complex_operation()
	_restore_caret_and_scroll(code_edit, caret_line, caret_column, vertical_scroll, horizontal_scroll)
	return true


static func compute_line_range_edit(
	previous_lines: PackedStringArray,
	updated_lines: PackedStringArray
) -> LineRangeEdit:
	var prefix_count: int = _count_common_prefix_lines(previous_lines, updated_lines)
	var suffix_count: int = _count_common_suffix_lines(previous_lines, updated_lines, prefix_count)
	var previous_end_index: int = previous_lines.size() - suffix_count
	var replacement_lines: PackedStringArray = updated_lines.slice(prefix_count, updated_lines.size() - suffix_count)
	if previous_end_index < previous_lines.size():
		return _build_edit_before_unchanged_line(prefix_count, previous_end_index, replacement_lines)
	if prefix_count > 0:
		return _build_edit_after_unchanged_line(previous_lines, prefix_count, replacement_lines)
	return _build_whole_text_edit(previous_lines, replacement_lines)


static func _count_common_prefix_lines(previous_lines: PackedStringArray, updated_lines: PackedStringArray) -> int:
	var maximum_count: int = mini(previous_lines.size(), updated_lines.size())
	var prefix_count: int = 0
	while prefix_count < maximum_count and previous_lines[prefix_count] == updated_lines[prefix_count]:
		prefix_count += 1
	return prefix_count


static func _count_common_suffix_lines(
	previous_lines: PackedStringArray,
	updated_lines: PackedStringArray,
	prefix_count: int
) -> int:
	var maximum_count: int = mini(previous_lines.size(), updated_lines.size()) - prefix_count
	var suffix_count: int = 0
	while suffix_count < maximum_count and _are_suffix_lines_equal(previous_lines, updated_lines, suffix_count):
		suffix_count += 1
	return suffix_count


static func _are_suffix_lines_equal(
	previous_lines: PackedStringArray,
	updated_lines: PackedStringArray,
	suffix_offset: int
) -> bool:
	var previous_line: String = previous_lines[previous_lines.size() - 1 - suffix_offset]
	return previous_line == updated_lines[updated_lines.size() - 1 - suffix_offset]


## The changed range ends before an unchanged line, so whole lines including
## their newlines are replaced and the following line is never touched.
static func _build_edit_before_unchanged_line(
	prefix_count: int,
	previous_end_index: int,
	replacement_lines: PackedStringArray
) -> LineRangeEdit:
	var range_edit: LineRangeEdit = LineRangeEdit.new()
	range_edit.from_line = prefix_count
	range_edit.to_line = previous_end_index
	for replacement_line: String in replacement_lines:
		range_edit.inserted_text += replacement_line + LINE_SEPARATOR
	return range_edit


## The change runs to the end of the text, so the edit is anchored at the end
## of the last unchanged line and each replacement line brings its own newline.
static func _build_edit_after_unchanged_line(
	previous_lines: PackedStringArray,
	prefix_count: int,
	replacement_lines: PackedStringArray
) -> LineRangeEdit:
	var range_edit: LineRangeEdit = LineRangeEdit.new()
	range_edit.from_line = prefix_count - 1
	range_edit.from_column = previous_lines[prefix_count - 1].length()
	range_edit.to_line = previous_lines.size() - 1
	range_edit.to_column = previous_lines[previous_lines.size() - 1].length()
	for replacement_line: String in replacement_lines:
		range_edit.inserted_text += LINE_SEPARATOR + replacement_line
	return range_edit


static func _build_whole_text_edit(
	previous_lines: PackedStringArray,
	replacement_lines: PackedStringArray
) -> LineRangeEdit:
	var range_edit: LineRangeEdit = LineRangeEdit.new()
	range_edit.to_line = previous_lines.size() - 1
	range_edit.to_column = previous_lines[previous_lines.size() - 1].length()
	range_edit.inserted_text = LINE_SEPARATOR.join(replacement_lines)
	return range_edit


static func _restore_caret_and_scroll(
	code_edit: CodeEdit,
	caret_line: int,
	caret_column: int,
	vertical_scroll: float,
	horizontal_scroll: int
) -> void:
	var clamped_line: int = clampi(caret_line, 0, code_edit.get_line_count() - 1)
	code_edit.set_caret_line(clamped_line, false)
	code_edit.set_caret_column(mini(caret_column, code_edit.get_line(clamped_line).length()), false)
	code_edit.scroll_vertical = vertical_scroll
	code_edit.scroll_horizontal = horizontal_scroll
