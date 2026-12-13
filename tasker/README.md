# Tasker

The whole Tasker configuration of the Android phone, kept as code. Each
`chezmoi apply` on the phone loads it into Tasker, which then holds only what
is in this folder. A Profile or Task that you make in the Tasker app is gone
after the next load, unless it is added here first.

## Where things are

| Path | What it holds |
| --- | --- |
| `tasker/projects/*.prj.xml` | One Tasker project export per Project, with its Profiles, Tasks and Scenes. |
| `dot_termux/tasker/` | The scripts that Tasker runs through Termux:Tasker, installed to `~/.termux/tasker/`. Termux:Tasker runs only scripts in that folder. |
| `.chezmoiscripts/run_after_sync-tasker.sh.tmpl` | Builds the configuration and loads it into Tasker. |
| monorepo `packages/tasker/` | The Python code: `build_config` merges the projects, and `record_loaded` records which configuration Tasker has loaded. |

Tasker keeps triggers, dialogs and prompts. Logic goes in scripts, which the
Tasker Task calls. A script in `~/.termux/tasker/` that runs Python runs it
from a worktree of the monorepo at `~/.local/share/tasker/monorepo`, which
each apply moves to the newest `master`.

Keys and other secrets never go in this folder, because the repo is public
and Tasker writes its configuration to shared storage in every backup. Keep
them in Termux's private storage, and let the script that needs them read
them. `build_config` refuses global variables and email addresses.

## How a load works

1. `chezmoi apply` builds `~/.local/state/tasker/config.xml`. Its version is
   the start of the file's SHA-256, and the build writes it into every
   `@@CONFIG_VERSION@@`.
2. When Tasker has not reported that version, the script posts a notification
   titled `dotfiles.tasker.APPLY` through Termux:API.
3. The `Dotfiles: Apply` Profile runs `Dotfiles: Apply Config`. It saves the
   current configuration to `Tasker/dotfiles/before-apply.xml`, reads the new
   one from `~/.termux/tasker/tasker-config`, and loads it with Import Data.
   It loads nothing when the text does not end with `</TaskerData>`, because
   Termux:Tasker cuts off output that is too large.
4. The script posts `dotfiles.tasker.PING` until `Dotfiles: Report Loaded`, in
   the new configuration, writes its version to
   `~/.local/state/tasker/loaded-version`.

## First time

The phone needs the Termux:Tasker and Termux:API apps, and the `termux-api`
package. Run `chezmoi apply` once. Tasker does not report a version yet, so
the script copies `Dotfiles.prj.xml` to `Tasker/projects` and prints these
steps:

1. In Tasker, long-press the project tab bar, choose Import Project, and pick
   `Dotfiles.prj.xml`.
2. Give Tasker the "Run commands in Termux environment" permission, in
   Android's settings for Tasker, under Permissions.
3. Give Tasker notification access, and let Termux:API post notifications.
4. Run `chezmoi apply` again.

## Undo a load

In Tasker, open the menu, choose Data, then Restore, and pick
`Tasker/dotfiles/before-apply.xml`.

## Not yet confirmed on a phone

Tasker's help does not say these things, so the first load will show them:

- Whether Import Data asks for confirmation before it loads.
- What a load does to global variables and to Tasker's preferences.
- Whether Data Backup makes a missing folder. The script makes it first.
