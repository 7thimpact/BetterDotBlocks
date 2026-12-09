# BetterDotBlocks

**BetterDotBlocks** is a pure-GDScript **Godot 4.3+** `EditorPlugin` (`addons/better_dot_blocks/`) inspired by Code.org's [Droplet](https://github.com/droplet-editor/droplet). It adds a **Show Blocks / Show Text** toggle directly inside Godot's built-in **Script** tab so learners and developers can edit real `.gd` scripts visually as Droplet blocks and swap seamlessly back to Godot's native GDScript editor at any time.

## Features

- **In-Place `Script` Tab Swap:** Injects a `Show Blocks` / `Show Text` toggle button into Godot 4's `ScriptEditor` toolbar while keeping your left open-scripts list and native `CodeEdit` features intact.
- **Droplet-Style Block Workspace:**
  - **2-Column Colored Category Header:** `Output`, `Variables`, `Functions`, `Logic`, `Operators`, and `Control flow` with Droplet's signature `10px` category color bars and active full-color fill.
  - **Procedural Beveled Blocks & White Sockets:** Custom `_draw()` statement blocks (with top puzzle notch and bottom tab), beveled value blocks, C-shaped compound indent blocks (`func`, `if`, `elif`, `else`, `for`, `while`), and auto-expanding white `LineEdit` sockets.
  - **Synchronized Line-Number Gutter:** Gray line-number gutter on the left of the canvas aligned vertically with every block and nested block's generated GDScript line number.
- **Lossless Round-Trip `.gd` Editing:**
  - Edits real `.gd` files directly—no custom file extension or sidecar files.
  - Any advanced or multiline GDScript construct (such as `@tool`, `match`, multiline dictionaries/arrays, or trailing inline comments) wraps safely in a **Raw GDScript** block so toggling between Blocks and Text never loses user code.
- **Multi-Language Adapter Seam:** Built around `BetterDotBlocksLanguageAdapter` (`addons/better_dot_blocks/language/language_adapter.gd`) so future C# support can plug into the same block workspace UI.

## Installation & Usage

1. Copy `addons/better_dot_blocks/` into your Godot 4 project (or open this repository directly in Godot 4.3+).
2. Enable **BetterDotBlocks** in **Project → Project Settings → Plugins**.
3. Open any `.gd` file (for example, `res://examples/sample_player.gd`) in the **Script** tab.
4. Click **Show Blocks** in the top `Script` toolbar to edit visually with blocks:
   - Click a category in the top-left 2-column grid, then **click** or **drag-and-drop** any block onto the canvas (or onto a C-block's `+ Inside` target).
   - Edit arguments directly inside the white rounded sockets, or use `↑`, `↓`, and `×` to reorder and remove blocks.
5. Click **Show Text** at any time to switch back to Godot's native GDScript text editor with all edits synchronized.

## Running Automated Verification

With a Godot 4 binary on your machine:

```bash
godot4 --headless --import
godot4 --headless -s res://tests/run_headless_tests.gd
```
