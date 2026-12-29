# Auto Save

A [ttt](https://github.com/eugenioenko/ttt) plugin that saves your files automatically, modeled on the auto save in VS Code and Zed.

## Modes

| Mode | Saves the file | Command |
|---|---|---|
| `afterDelay` (default) | when you stop typing for the delay (1000 ms by default), and when you switch to another file | **Auto Save: Save After Delay** |
| `onFocusChange` | only when you switch to another file | **Auto Save: Save When Switching Files** |
| `off` | never | **Auto Save: Off** |

- **Auto Save: Set Delay** changes the `afterDelay` delay (at least 100 ms).
- **Auto Save: Toggle** turns auto save off, or back on in the last mode you used.

The mode and delay are kept in the plugin's own storage, so they survive restarts. Run the commands from the command palette (**Ctrl+P**).

### Which mode to pick

`afterDelay` writes the file each time you pause, which is what most people expect from auto save. If you'd rather keep disk writes and save hooks to a minimum (file watchers, `file.save` plugins, LSP save notifications), use `onFocusChange`: it writes once per file each time you leave it.

These are the same choices other editors offer:

| Editor | Setting | Options | Default delay |
|---|---|---|---|
| VS Code | `files.autoSave` | `afterDelay`, `onFocusChange`, `onWindowChange` | 1000 ms |
| Zed | `autosave` | `after_delay`, `on_focus_change`, `on_window_change` | 1000 ms |
| Helix | `editor.auto-save` | `after-delay`, `focus-lost` | 3000 ms |

## Format on save

The plugin saves through ttt's normal `file.save` command, so `editor.formatOnSave` and code actions on save run on every auto save. In `afterDelay` mode that means the formatter runs while you are still typing. If the code doesn't parse yet, the formatter fails and the status bar shows a warning until the code is valid again.

VS Code avoids this by skipping format on save for delayed auto saves. A plugin can't skip it, so if you use format on save:

- use `onFocusChange`, so the formatter runs only when you leave a file, or
- set a longer delay with **Auto Save: Set Delay**.

## Trim trailing whitespace on save
If you have the setting "on save - Trim trailing whitespace",
it is very difficult to extend a line, or start a new indented line.
The auto-save will trim the whitespace you are typing.

As a workaround there is a command **Auto Save: Toggle Keep Whitespace**.
This will prevent auto-saving (and trimming) the file
if the current line ends with a space or tab.
This toggle is on by default, and stored with the other settings.

## Platforms

Works on Linux, macOS and Windows. Files are saved when they have an absolute path:

- `/home/me/file.txt`
- `C:\work\file.txt` or `C:/work/file.txt`
- `\\server\share\file.txt`

Untitled buffers are never auto-saved, so no Save As dialog pops up.

Path detection is covered by the tests below, which run on Linux. The plugin hasn't been run on a Windows machine yet; please open an issue if something doesn't work there.

## Details and limits

- **Switching files.** When you switch tabs, the file you left is saved right away: the plugin briefly makes it active, saves it and switches back. If the save opens a dialog (a read-only file, or one changed on disk since you opened it), the plugin stays on that file so the dialog applies to it. Auto save pauses until you answer the dialog and edit again.
- **Not detected.** ttt doesn't tell plugins when focus moves from the editor to the sidebar or terminal, or when the terminal window loses focus. So `onFocusChange` only reacts to switching files, and there's no `onWindowChange` mode.
- **Quitting.** A file you edited but haven't left yet is still covered by ttt's unsaved-changes prompt when you quit. Set `"editor.saveAllOnQuit": true` in `settings.json` to add a **Save All & Quit** button to that prompt.

## Permissions

| Permission | Why |
|---|---|
| `commands` | Run `file.save` and register the commands above |
| `editor.read` | Read the active file's path |
| `events.editor` | Listen for edits and tab switches |
| `events.file` | Know when a save finished, or a file was closed |
| `storage` | Remember the mode and delay |

## Install

Search for "auto-save" in the **Plugins** sidebar tab, or run **Plugins: Install from URL** with `https://github.com/Fishason/ttt-auto-save`.

Updating from 0.1.0 asks you to approve the two new permissions (`events.file` and `storage`).

## Tests

```sh
tests/run.sh
```

The script runs the plugin in a real, headless ttt with a temporary config directory. It needs `ttt` on your `PATH`. It covers path detection (Unix, Windows drive letters, UNC paths and untitled buffers), each mode, switching tabs, untitled buffers, and saving the mode and delay.
