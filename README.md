# Auto Save

A [ttt](https://github.com/eugenioenko/ttt) plugin that saves the active file automatically 1 second after you stop typing, like VS Code's `"files.autoSave": "afterDelay"`.

## Behavior

- Saves the active file 1 second after the last edit.
- Only files that already exist on disk are saved. Untitled buffers are never auto-saved, so no "Save As" dialog pops up.
- If you switch tabs before the delay runs out, the edited file is saved as soon as you switch back to it. Unsaved files are still covered by ttt's normal quit prompt.

## Commands

| Command | Description |
|---|---|
| `Auto Save: Toggle` | Turn auto save on or off for the current session |

## Permissions

| Permission | Why |
|---|---|
| `commands` | Run `file.save` and register the toggle command |
| `editor.read` | Read the active file's path |
| `events.editor` | Listen for edits and tab switches |

## Install

Search for "auto-save" in the **Plugins** sidebar tab, or run **Plugins: Install from URL** with this repository's URL.
