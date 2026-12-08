# Files

[Files](https://files.community) is the Windows file manager that winget
installs (`FilesCommunity.Files` in `dot_config/powershell/winget/packages.json`)
and that Win+E opens (PowerToys Keyboard Manager). It reads its settings from
`%LOCALAPPDATA%\Packages\Files_1y0xx7n9077q4\LocalState\settings\user_settings.json`.

## How it is applied

That file holds Files' preferences and also its own running state: the open
tabs, column widths, sidebar width and toolbar layout. So this directory does
not track the whole file. `user_settings.json.tmpl` holds only the keys this
repo sets, and `run_onchange_after_push-windows-configs.sh` merges them in from
WSL2:

- Each top-level key in the template replaces the live key. Every other key is
  left as Files wrote it.
- Files watches the file and reloads it, so a running Files picks the change
  up. When Files saves, it writes only the keys it changed, so it does not undo
  the merge.
- The first merge that changes something keeps the previous file once, as
  `user_settings.json.chezmoi-backup-<timestamp>`.

The keys in the template belong to the repo. If you change one of them in
Files' settings UI, the change lasts only until the next apply that reruns the
push, which is any apply that changes a pushed file. Change the template
instead. To find a key's name, change the setting in the UI, then look in
`user_settings.json` (Ctrl+Shift+, opens it).

A native-Windows apply does not merge these keys, and the folder aliases point
into the WSL2 distro. Without WSL2, open `user_settings.json` (Ctrl+Shift+,)
and copy the keys you want from the table below by hand. Do not use Settings >
Advanced > Import for this: it replaces the whole file.

## Settings

| Key | Value | Why |
| --- | --- | --- |
| `DefaultLayoutMode` | `0`, Details | Finder opens new windows in list view (`FXPreferredViewStyle Nlsv` in `run_onchange_after_macos-defaults.sh`). Details is the Files view with a list and columns. |
| `SyncFolderPreferencesAcrossDirectories` | `true` | Every folder gets the same layout and sort, like a terminal listing. With this off, Files keeps a layout for each folder, and the adaptive layout can change the view. |
| `DefaultSortOption`, `DefaultSortDirectoriesAlongsideFiles`, `DefaultSortFilesFirst` | `0` (Name), `false`, `false` | Sort by name, folders first. `ls` does this (`eza --group-directories-first`), yazi does too, and Finder also sorts by Name. |
| `ShowDotFiles` | `false` | Finder, yazi and eza all hide dotfiles until you ask for them. Alt+Shift+. shows them, as Cmd+Shift+. does in Finder. Ctrl+H still toggles items with the Windows hidden attribute. |
| `ShowGitStatusColumn` | `true` | yazi shows the Git status of each file (git.yazi in `dot_config/yazi/yazi.toml.tmpl`). Files shows the same thing as a Details column in a repository. If repositories under `\\wsl.localhost` are slow to open, turn this off first. |
| `DateTimeFormat` | `2`, Universal | 24-hour time with the year first. macOS is set to 24-hour time (`AppleICUForce24HourTime`), and the Australian and Japanese date orders are different. |
| `DeleteConfirmationPolicy` | `1`, only for permanent deletes | In Finder, Cmd+Delete moves an item to the Bin and does not ask first. Delete and Alt+Backspace now work the same way. Shift+Delete still asks. |
| `FolderAliases` | see the template | Type `@name` in the address bar to go to the folder. The list has the six Windows defaults and `jack06215` from the earlier live settings. It also has `wsl`, `workspace`, `dotfiles` and `monorepo`, which point to the WSL2 home and repos through `\\wsl.localhost`. Files replaces the whole list, so add a new alias here, not in the UI. |
| `ActionsV2` | see below | Custom keyboard shortcuts. |

## Shortcuts

Alt is in the place of Cmd, so here Alt does what Cmd does on a Mac (see
`dot_config/powertoys/README.md`). Keyboard Manager already makes Alt+C, V, X,
A, Z, Shift+Z and F do the same as the Ctrl keys, and Alt+[ and Alt+] go back
and forward, in Files and in Explorer. The keys below are for actions that only
Files has. Files binds them itself, so they appear in its Actions settings page
and in its command palette.

| On a Mac | Files action | Key added |
| --- | --- | --- |
| Cmd+T | `NewTab` | Alt+T |
| Cmd+W | `CloseSelectedTab` | Alt+W |
| Cmd+Shift+T (browsers) | `ReopenClosedTab` | Alt+Shift+T |
| Cmd+Shift+[ and Cmd+Shift+] | `PreviousTab`, `NextTab` | Alt+Shift+[ and Alt+Shift+] |
| Cmd+N | `NewWindow` | Alt+N |
| Cmd+Shift+N | `CreateFolder` | Alt+Shift+N |
| Cmd+Delete | `DeleteItem` | Alt+Backspace |
| Cmd+O, Cmd+Down | `OpenItem` | Alt+O, Alt+Down |
| Cmd+I | `OpenProperties` | Alt+I |
| Cmd+Shift+G, and Cmd+L in a browser | `EditPath` | Alt+Shift+G, Alt+L |
| Cmd+, | `OpenSettings` | Alt+, |
| Cmd+Shift+. | `ToggleDotFilesSetting` | Alt+Shift+. |
| Cmd+1, 2, 3, 4 (icons, list, columns, gallery) | `LayoutGrid`, `LayoutDetails`, `LayoutColumns`, `LayoutCards` | Alt+1, 2, 3, 4 |
| tmux `M-b` (side by side) | `SplitPaneVertically` | Alt+B |
| | `SplitPaneHorizontally` | Alt+Shift+B |

These need no entry, because they already work: Alt+Up goes up a folder
(Cmd+Up), Space opens Peek (Quick Look), Ctrl+Shift+S toggles dual pane, and
Ctrl+` opens a terminal.

Things to know before you change `ActionsV2`. They come from the Files source
(`CommandManager.cs`, `HotKey.cs`):

- **An entry replaces all the default keys of its command.** So each command
  above lists its default keys too, such as `Ctrl+T` next to `Alt+T`. To remove
  a key, leave it out.
- **Two commands must not have the same key.** If they do, Files puts back the
  defaults of both commands. It also removes the entries with that key from
  `ActionsV2` and writes the file again. Before you add a key, look for it on
  the Actions page in Settings.
- **Key names come from Files' `Keys` enum**, not from the characters: `Back`,
  `OemComma`, `OemPeriod`, `Oem4` for `[`, `Oem6` for `]`, and `Number1` for 1.
  Write the modifiers in the order Alt, Ctrl, Shift. Files skips a name it
  does not know without an error and keeps the rest, so a typo gives a
  different key.
- **GlazeWM gets some keys before Files does.** It binds Alt+Shift with H, J, K,
  L, the arrows, 1 to 9, P, V, Space, Q, R, W and E, and many Alt+Ctrl chords
  (`dot_glzr/glazewm/config.yaml.tmpl`). The default Files keys for split pane
  (Alt+Shift+V and Alt+Shift+H) therefore never got to Files. That is why split
  pane now has Alt+B and Alt+Shift+B.
- **Shortcuts do not work while a text box has focus**, for example when you
  rename an item or type a search. So Alt+Backspace in a text box does not
  delete the selected item.

## What is not set here

- **Files' running state:** tabs, column widths, sidebar width and sections,
  toolbar layout, and path history. Files writes these as you use it, and the
  merge does not change them.
- **Theme:** `AppThemeMode` stays `Default`, so Files follows the Windows light
  or dark mode, as macOS switches automatically. Custom `AppTheme*` colours
  stay the same in light and dark mode.
- **Tags (`filetags.json`):** Files stores tags in NTFS alternate data streams,
  where each tag is found by its `Uid`. If you replace the tag list, files that
  have the old tags lose them.
- **Terminal:** Files has no setting for which terminal opens. Ctrl+` opens the
  default profile of Windows Terminal, which is PowerShell
  (`dot_config/windows-terminal`).
- **IDE:** `IDEPath` stays `code` (VS Code), which Files finds by itself.
