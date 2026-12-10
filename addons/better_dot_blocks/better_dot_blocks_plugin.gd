@tool
extends EditorPlugin
## EditorPlugin entry point wiring BetterDotBlocks into Godot 4's built-in ScriptEditor.

var _workspace_state: BetterDotBlocksWorkspaceState = null
var _palette_catalog: BetterDotBlocksPaletteCatalog = null
var _palette_memory_store: BetterDotBlocksPaletteMemoryStore = null
var _script_editor_bridge: BetterDotBlocksScriptEditorBridge = null
var _is_bridge_attached: bool = false


func _enter_tree() -> void:
	_workspace_state = BetterDotBlocksWorkspaceState.new()
	_palette_catalog = BetterDotBlocksPaletteCatalog.new()
	_palette_catalog.populate_workspace_palette(_workspace_state)
	_palette_memory_store = BetterDotBlocksPaletteMemoryStore.new(
		BetterDotBlocksPaletteMemoryStore.resolve_editor_storage_file_path()
	)
	_palette_memory_store.load_into_workspace(_workspace_state)
	_script_editor_bridge = BetterDotBlocksScriptEditorBridge.new()
	_script_editor_bridge.palette_memory_store = _palette_memory_store

	_try_attach_script_editor_bridge()
	if not _is_bridge_attached:
		call_deferred("_try_attach_script_editor_bridge")


func _apply_changes() -> void:
	_flush_unsynced_block_edits()


func _save_external_data() -> void:
	_flush_unsynced_block_edits()


func _exit_tree() -> void:
	_flush_unsynced_block_edits()
	if _script_editor_bridge != null:
		_script_editor_bridge.detach_from_script_editor()

	_is_bridge_attached = false
	_script_editor_bridge = null
	_palette_catalog = null
	_palette_memory_store = null
	_workspace_state = null


func get_workspace_state() -> BetterDotBlocksWorkspaceState:
	return _workspace_state


func get_palette_catalog() -> BetterDotBlocksPaletteCatalog:
	return _palette_catalog


func get_script_editor_bridge() -> BetterDotBlocksScriptEditorBridge:
	return _script_editor_bridge


func _try_attach_script_editor_bridge() -> void:
	if _is_bridge_attached or not is_inside_tree() or _script_editor_bridge == null:
		return
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	if not is_instance_valid(script_editor):
		return
	_is_bridge_attached = _script_editor_bridge.attach_to_script_editor(
		script_editor,
		_workspace_state,
		_palette_catalog
	)


func _flush_unsynced_block_edits() -> void:
	if _workspace_state == null or _script_editor_bridge == null:
		return
	if not _workspace_state.mode.has_unsynced_block_changes:
		return
	_script_editor_bridge.flush_blocks_to_code_edit()
