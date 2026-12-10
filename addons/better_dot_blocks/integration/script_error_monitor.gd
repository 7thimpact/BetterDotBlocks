@tool
class_name BetterDotBlocksScriptErrorMonitor
extends Node
## Watches Godot's validation of the bound CodeEdit and announces each changed error report.
##
## Godot re-validates on its own idle timer (text_editor/completion/idle_parse_delay,
## 1.5 seconds by default), so the monitor needs no polling: it listens for
## ScriptEditorBase.edited_script_changed, which fires right after each pass. Block
## edits additionally restart a short debounce timer; when it settles the monitor fires
## the editor's idle timer early, so the result shows sooner than a text-editor user
## would see it, but never more than once per pause in typing.

signal report_changed(report: BetterDotBlocksScriptErrorReport)

const DEFAULT_DEBOUNCE_SECONDS: float = 0.4
## Timer.wait_time must stay positive.
const MINIMUM_DEBOUNCE_SECONDS: float = 0.001

var _debounce_timer: Timer = Timer.new()
## Nullable while nothing is bound (no script open, or block view never enabled).
var _bound_code_edit: CodeEdit = null
var _validation_announcer: Node = null
var _last_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReport.new()


func _init() -> void:
	name = "BetterDotBlocksScriptErrorMonitor"
	_debounce_timer.one_shot = true
	_debounce_timer.wait_time = DEFAULT_DEBOUNCE_SECONDS
	_debounce_timer.timeout.connect(_handle_debounce_timeout)
	add_child(_debounce_timer)


func set_debounce_seconds(debounce_seconds: float) -> void:
	_debounce_timer.wait_time = maxf(MINIMUM_DEBOUNCE_SECONDS, debounce_seconds)


func bind_code_edit(code_edit: CodeEdit) -> void:
	if code_edit == _bound_code_edit and is_instance_valid(code_edit):
		return
	_disconnect_validation_announcer()
	_debounce_timer.stop()
	_bound_code_edit = code_edit if is_instance_valid(code_edit) else null
	_validation_announcer = BetterDotBlocksScriptErrorReader.find_validation_announcer(_bound_code_edit)
	_connect_validation_announcer()
	read_report_now()


func unbind_code_edit() -> void:
	bind_code_edit(null)


func request_validation() -> void:
	if _bound_code_edit == null:
		return
	if is_inside_tree():
		_debounce_timer.start()
		return
	_trigger_editor_validation()


func is_validation_pending() -> bool:
	return not _debounce_timer.is_stopped()


func get_last_report() -> BetterDotBlocksScriptErrorReport:
	return _last_report


func read_report_now() -> void:
	var fresh_report: BetterDotBlocksScriptErrorReport = BetterDotBlocksScriptErrorReader.read_report(
		_bound_code_edit
	)
	if fresh_report.is_same_report_as(_last_report):
		return
	_last_report = fresh_report
	report_changed.emit(fresh_report)


func _handle_debounce_timeout() -> void:
	_trigger_editor_validation()


## Firing the editor's own idle timer runs exactly the pass a pause in typing would;
## without that timer the regular idle pass still arrives through the announcer.
func _trigger_editor_validation() -> void:
	var idle_timer: Timer = BetterDotBlocksScriptErrorReader.find_idle_validation_timer(_bound_code_edit)
	if idle_timer != null:
		idle_timer.stop()
		idle_timer.timeout.emit()
	read_report_now()


func _connect_validation_announcer() -> void:
	if _validation_announcer == null:
		return
	var announcer_signal: Signal = Signal(_validation_announcer, BetterDotBlocksScriptErrorReader.EDITED_SCRIPT_CHANGED_SIGNAL)
	if not announcer_signal.is_connected(read_report_now):
		announcer_signal.connect(read_report_now)


func _disconnect_validation_announcer() -> void:
	if not is_instance_valid(_validation_announcer):
		_validation_announcer = null
		return
	var announcer_signal: Signal = Signal(_validation_announcer, BetterDotBlocksScriptErrorReader.EDITED_SCRIPT_CHANGED_SIGNAL)
	if announcer_signal.is_connected(read_report_now):
		announcer_signal.disconnect(read_report_now)
	_validation_announcer = null


func _exit_tree() -> void:
	_debounce_timer.stop()


func _notification(what_notification: int) -> void:
	if what_notification == NOTIFICATION_PREDELETE:
		_disconnect_validation_announcer()
