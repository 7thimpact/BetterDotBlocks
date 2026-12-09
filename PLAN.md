# BetterDotBlocks — Multi-Agent Implementation Plan

**Goal:** Build **BetterDotBlocks**, a Droplet-inspired Godot 4 `EditorPlugin` (`addons/better_dot_blocks/`) that embeds a **Show Blocks / Show Text** toggle inside Godot's `Script` tab for round-trip visual block and native GDScript editing, custom `.yaml` community block presets (`BDBC: True`), dark-mode & HiDPI zoom support, full canvas/socket drag-and-drop, and Droplet Melt/Freeze transitions.

## Mandatory Coding Rules (All Agents Must Follow)

Every file in this repository must follow the four workspace coding rule specs:
1. **Clean Naming (`clean-naming-coding.md`):**
   - Zero single-letter variables (only `_` when GDScript mandates an unused parameter placeholder).
   - Zero abbreviations (`swap_button`, not `btn`; `vertical_container`, not `vbox`; `character_index`, not `idx`). Established terms (`id`, `GDScript`, `YAML`, `JSON`, `URL`, `UUID`) and Godot engine API names are allowed.
   - Do not include types in variable names (`blocks`, not `block_array`) or decorations on class names (no `I...`, `Base...`, `Abstract...`, `...Impl`).
   - Include units on all dimensional/numeric values (`_pixels`, `_seconds`, `_fraction`, `_columns`, `_degrees`).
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

## Phase 1 Foundation Work Packages `[COMPLETED]`

- **Step 1–3:** Project shell, 3-level state model (`BetterDotBlocksWorkspaceState`, `BetterDotBlocksNode`, `BetterDotBlocksTemplate`), Droplet palette theme, language adapter seam (`BetterDotBlocksLanguageAdapter`), GDScript serializer, and lossless indentation parser.
- **Step 4–6:** Procedural Droplet UI (`Control._draw()`), `ScriptEditor` bridge, and headless Godot 4 test harness.

---

## Phase 2 GitHub Issues Work Packages (Issues #2–#9)

### Agent Package A — Custom YAML Block Presets & PenguinMod GDScript Packs (Issues #7 & #9)
- **Owner:** `YAML Presets & Catalog Builder`
- **Scope:**
  - Pure-GDScript BDBC YAML loader (`bdbc_yaml_parser.gd`) reading any `.yaml`/`.yml` file under `addons/better_dot_blocks/config/` with `BDBC: True`.
  - Parses quoted/unquoted keys, inline `#` comments, `null` markers (mapping Events hats `when blue flag clicked` -> `_ready`, `always` -> `_process`, `When I receive ()` -> `on_broadcast`), `|` multiline block scalars, and `([INPUT,X])` / `[INPUT,X]` autofill socket markers.
  - Friendly palette titles (`N2D move [10] steps`) that expand into real GDScript Droplet blocks on the canvas.
  - Ships all 9 PenguinMod-to-GDScript preset files (`motion`, `looks`, `sound`, `events`, `control`, `sensing`, `operators`, `variables`, `lists`) + `conversion_table_all.csv` + `BetterDotBlocksOperatorLibrary` (`scratch_operator_library.gd`).

### Agent Package B — Authentic Droplet Styling, Full Drag-and-Drop, Dark Mode & Zoom (Issues #2, #3, #4, #5, #8)
- **Owner:** `Droplet UI & Drag-Drop Builder`
- **Scope:**
  - Removes bulky action buttons (`+ Inside`, `↑`, `↓`, `×`) in favor of sleek, text-height Droplet blocks with scaled puzzle notches/tabs, C-tongues, borderless comment blocks, click selection (`Delete` key), and right-click context menu (`Duplicate` / `Delete`).
  - Full drag-and-drop for **both** palette templates and existing canvas blocks: positional `DropSlot` hit-testing + glowing Droplet insertion highlight bar (reorder, nest into `func`/`if`/`for`/`while`, un-nest to root), dropping value/reporter blocks directly into white `LineEdit` sockets, and dragging canvas blocks onto the left palette to delete.
  - Dynamic Dark Mode and Light Mode surfaces, borders, gutters, and sockets.
  - Window-proportional viewport sizing (~77% canvas width) + HiDPI `editor_scale` matching + interactive Zoom (`Ctrl + Mouse Wheel`, `Ctrl + +/-/0`, `− 100% +` bar).

### Agent Package C — Droplet Melt/Freeze Transitions & Live Editor Theme/Scale Sync (Issues #3, #5, #6, #8)
- **Owner:** `Transition & Theme Bridge Builder`
- **Scope:**
  - `editor_theme_detector.gd` reading Godot 4's live dark/light theme, `CodeEdit` luminance, `editor_scale`, and `code_font_size`.
  - `mode_transition_animator.gd` implementing Droplet / Code.org's animated **Melt (`Blocks -> Text`)** and **Freeze (`Text -> Blocks`)** transitions (sliding palette drawer, translating code lines between block and `CodeEdit` coordinates, and fading block shells).

### Agent Package D — Enhanced GDScript Classifier & Full Issue Test Suite (Issues #2–#9)
- **Owner:** `Classifier & Test Suite Builder`
- **Scope:**
  - Enhances `gdscript_statement_classifier.gd` to classify `+=`/`-=`/`*=`/`/=`, `:=`, `await`, `push_error`, and chained method calls (`get_tree().call_group(...)`, `create_tween()...`) into structured socketed Droplet blocks with 100% lossless round-tripping.
  - Expands `tests/run_headless_tests.gd` to verify all 8 issues end-to-end in headless Godot 4.
