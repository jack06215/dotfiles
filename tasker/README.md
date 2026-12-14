# Tasker

The whole Tasker configuration of the Android phone, kept as code. Each
`chezmoi apply` on the phone loads it into Tasker, which then holds only what
is in this folder. A Profile or Task that you make in the Tasker app is gone
after the next load, unless it is added here first.

**Close the Tasker app before `chezmoi apply`.** While the app is open, it
keeps its own copy of the configuration. When you leave the app, Tasker
writes that copy back, and so undoes a load that ran in the meantime. The
next `chezmoi apply` sees this and loads again.

## Where things are

| Path | What it holds |
| --- | --- |
| `tasker/projects/*.prj.xml` | One Tasker project export per Project, with its Profiles, Tasks and Scenes. |
| `dot_termux/tasker/` | The scripts that Tasker runs through Termux:Tasker, installed to `~/.termux/tasker/`. Termux:Tasker runs only scripts in that folder. |
| `.chezmoiscripts/run_after_sync-tasker.sh.tmpl` | Builds the configuration and loads it into Tasker. |
| monorepo `packages/tasker/` | The Python code. `build_config` merges the projects, `record_loaded` records which configuration Tasker has loaded, and the other modules do the work of Tasks. |

Tasker keeps triggers, dialogs and prompts. Logic goes in scripts, which the
Tasker Task calls. A script in `~/.termux/tasker/` that runs Python runs it
from a worktree of the monorepo at `~/.local/share/tasker/monorepo`, which
each apply moves to the newest `master`.

Keys and other secrets never go in this folder, because the repo is public
and Tasker writes its configuration to shared storage in every backup. Keep
them in Termux's private storage, and let the script that needs them read
them. `build_config` refuses global variables and email addresses.

## Projects

| Project | Ids | What it does |
| --- | --- | --- |
| Dotfiles | 9001-9099 | Loads the configuration on `chezmoi apply`. |
| Phone | 9101-9199 | `Phone: Status` shows the battery, the free storage, and the monorepo commit and configuration that ran. It has no Profile: run it from the Tasks tab, or from a Tasker shortcut on the home screen. |

Each Project takes its own block of Profile and Task ids, because
`build_config` refuses an id that two Projects use.

## Add a Task

1. When the Task needs code, add a module with tests to the monorepo's
   `packages/tasker/`, and open a PR there. The module can import
   `packages.common`.
2. Add a launcher to `dot_termux/tasker/`, such as `executable_phone-status`.
   It changes to the worktree and runs `python3 -m packages.tasker.<module>`.
3. Add the Task to a project file in `tasker/projects/`: a Termux:Tasker
   action that runs the launcher and waits for the result, then actions that
   use `%stdout`. Copy the action formats from a project file that has them.
   Write `@@CONFIG_VERSION@@` where the Task needs the configuration's
   version.
4. Check the build, and let Map-Tasker read it:

   ```sh
   cd ~/workspace/jack06215/monorepo
   python3 -m packages.tasker.build_config --output "${TMPDIR}/config.xml" \
     ~/workspace/jack06215/dotfiles/tasker/projects/*.prj.xml
   maptasker -healthcheck -file "${TMPDIR}/config.xml"
   ```

5. Merge the monorepo PR first, because the worktree follows its `master`.
   Then merge the PR here, close the Tasker app, and run `chezmoi apply`.

## How a load works

1. `chezmoi apply` builds `~/.local/state/tasker/config.xml`. Its version is
   the start of the file's SHA-256, and the build writes it into every
   `@@CONFIG_VERSION@@`.
2. The script posts a notification titled `dotfiles.tasker.PING` through
   Termux:API. The `Dotfiles: Ping` Profile runs `Dotfiles: Report Loaded`,
   which writes the version that the live configuration carries to
   `~/.local/state/tasker/loaded-version`. When that is the new version, the
   apply ends here. The script asks every time, because the configuration
   can go back to an older one with no change in this repo.
3. Otherwise, the script posts `dotfiles.tasker.APPLY`.
4. The `Dotfiles: Apply` Profile runs `Dotfiles: Apply Config`. It saves the
   current configuration to `Tasker/dotfiles/before-apply.xml`, reads the new
   one from `~/.termux/tasker/tasker-config`, and loads it with Import Data.
   It loads nothing when the text does not end with `</TaskerData>`, because
   Termux:Tasker cuts off output that is too large.
5. The script posts `dotfiles.tasker.PING` until the new configuration
   answers with its version.

A load replaces all Projects, Profiles, Tasks and Scenes, and it does not ask
for confirmation. It keeps Tasker's preferences and global variables: to
remove a global variable, delete it in the Tasker app's VARS tab.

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
4. Close the Tasker app, and run `chezmoi apply` again.

## Undo a load

In Tasker, open the menu, choose Data, then Restore, and pick
`Tasker/dotfiles/before-apply.xml`.

`before-apply.xml` also holds Tasker's global variables. When one of them
holds a key, delete the file once you no longer need it.
