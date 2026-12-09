# BetterDotBlocks — Multi-Agent Implementation Plan

**Goal:** Build **BetterDotBlocks**, a Droplet-inspired Godot 4 `EditorPlugin` (`addons/better_dot_blocks/`) that embeds a **Show Blocks / Show Text** toggle inside Godot's `Script` tab for round-trip visual block and native GDScript editing (with a language-adapter seam for future C# support).

## Mandatory Coding Rules (All Agents Must Follow)

Every file in this repository must follow the four workspace coding rule specs:
1. **Clean Naming (`clean-naming-coding.md`):**
   - Zero single-letter variables (only `_` when GDScript mandates an unused parameter placeholder).
   - Zero abbreviations (`swap_button`, not `btn`; `vertical_container`, not `vbox`; `character_index`, not `idx`). Established terms (`id`, `GDScript`, `JSON`, `URL`, `UUID`) and Godot engine API names are allowed.
   - Do not include types in variable names (`blocks`, not `block_array`) or decorations on class names (no `I...`, `Base...`, `Abstract...`, `...Impl`).
   - Include units on all dimensional/numeric values (`_pixels`, `_seconds`, `_fraction`, `_columns`).
   - No `Utils` / `Helpers` / `Common` grab-bag modules.
2. **Variable Structure (`variable-structure-SKILL.md`):**
   - Organize grouped state as real nested objects with `entity.group.field` paths (**max 3 dot levels**).
   - Every field has an explicit static type and default value (or explicit nullable `Script = null` when absence is a valid domain state).
   - Booleans start with `is_`, `has_`, or `can_`. Lookup dictionaries use `<things>_by_<key>`.
3. **Never Nesting (`never-nesting.md`):**
   - Guard clauses and early returns/continues at the top of functions.
   - Never write `else` after `return`, `continue`, or `break`.
   - Maximum **2 levels of indentation** inside any function body; extract inner blocks into named methods.
4. **Self-Documenting Code (`self-documenting-code.md`):**
   - Verb-phrase function names, named constants instead of magic numbers, ~20 lines per function, `@tool` on every editor script, and *why*-only comments.

---

## Agent Work Packages (Split into 6 Self-Contained Steps)

### Step 1 — Project Shell, State Model & Block Tree Editor `[COMPLETED]`
- **Scope:** Project manifest, 3-level nested workspace/block state classes, and tree mutation operations (insert, update socket, move, delete).
- **Files:**
  - `project.godot`
  - `addons/better_dot_blocks/plugin.cfg`
  - `addons/better_dot_blocks/state/palette_category.gd`
  - `addons/better_dot_blocks/state/block_socket_data.gd`
  - `addons/better_dot_blocks/state/block_template.gd`
  - `addons/better_dot_blocks/state/block_node.gd`
  - `addons/better_dot_blocks/state/workspace_state.gd`
  - `addons/better_dot_blocks/state/block_tree_editor.gd`

### Step 2 — Droplet Theme & GDScript Block Catalog `[COMPLETED]`
- **Scope:** Droplet color palette, pixel geometry constants, and the 6 GDScript categories (`Output`, `Variables`, `Functions`, `Logic`, `Operators`, `Control flow`) + starter block templates.
- **Files:**
  - `addons/better_dot_blocks/catalog/droplet_palette_theme.gd`
  - `addons/better_dot_blocks/catalog/gdscript_palette_catalog.gd`

### Step 3 — Language Adapter Seam, GDScript Serializer & Lossless Parser `[COMPLETED]`
- **Scope:** Multi-language adapter contract (ready for future C#), Blocks → GDScript code generator with line-number tracking, and indentation-aware GDScript → Blocks parser with `Raw GDScript` fallback so user code is never lost.
- **Files:**
  - `addons/better_dot_blocks/language/language_adapter.gd`
  - `addons/better_dot_blocks/language/gdscript_serializer.gd`
  - `addons/better_dot_blocks/language/gdscript_statement_classifier.gd`
  - `addons/better_dot_blocks/language/gdscript_parser.gd`
  - `addons/better_dot_blocks/language/gdscript_language_adapter.gd`

### Step 4 — Droplet Block Widget, Palette Drawer & Line-Numbered Canvas `[COMPLETED]`
- **Scope:** Build the visual Droplet UI components using procedural `Control._draw()` block shapes:
  - Beveled statement, value, and C-shaped compound polygons with puzzle tabs/notches (`block_polygon_geometry.gd`).
  - Two-column colored category selector header with `10px` left color bars and `2px` bottom divider (`palette_category_header.gd`).
  - `droplet_block_widget.gd`: Renders block polygon, monospace label segments, rounded white editable `LineEdit` sockets, indented child `VBoxContainer` body for C-blocks (`func`, `if`, `for`, `while`), and move/delete/target controls.
  - `block_palette_drawer.gd`: Scrollable block list under the category header supporting click-to-insert and drag-and-drop.
  - `block_canvas_panel.gd`: Synchronized gray line-number gutter (`1`, `2`, `3`, ...) + white scrollable block canvas + drop handling.
  - `block_workspace_view.gd`: `HSplitContainer` combining the `300px` left palette and right canvas panel.
- **Files:**
  - `addons/better_dot_blocks/ui/block_polygon_geometry.gd`
  - `addons/better_dot_blocks/ui/palette_category_header.gd`
  - `addons/better_dot_blocks/ui/droplet_block_widget.gd`
  - `addons/better_dot_blocks/ui/block_palette_drawer.gd`
  - `addons/better_dot_blocks/ui/block_canvas_panel.gd`
  - `addons/better_dot_blocks/ui/block_workspace_view.gd`

### Step 5 — Godot 4 `Script` Tab Bridge & Plugin Entry Point `[COMPLETED]`
- **Scope:** Wire BetterDotBlocks into Godot 4's built-in `ScriptEditor` without polluting `TabContainer` tab indices:
  - Inject a `Show Blocks` / `Show Text` toggle button into `ScriptEditor`'s top menu `HBoxContainer`.
  - Mount `BetterDotBlocksWorkspaceView` inside `TabContainer`'s parent `VBoxContainer` (`SIZE_EXPAND_FILL`).
  - Listen to `ScriptEditor.editor_script_changed` and `TabContainer.tab_changed`.
  - On **Show Blocks**: read active `CodeEdit.text`, parse into `BetterDotBlocksNode` tree, hide `TabContainer`, show `BetterDotBlocksWorkspaceView`.
  - On block edits / **Show Text**: serialize blocks back into `CodeEdit.text`, restore `TabContainer` visibility, and clean up all injected UI in `_exit_tree()`.
- **Files:**
  - `addons/better_dot_blocks/integration/script_editor_bridge.gd`
  - `addons/better_dot_blocks/better_dot_blocks_plugin.gd`
  - `examples/sample_player.gd`

### Step 6 — Automated Headless Godot 4 Verification & Coding-Rules Audit `[COMPLETED]`
- **Scope:** Verify zero GDScript compile/type errors, round-trip parser/serializer fidelity, real `ScriptEditor` swap behavior in headless/Xvfb Godot 4, and 100% compliance with all four coding rule specs.
- **Files:**
  - `tests/run_headless_tests.gd`
