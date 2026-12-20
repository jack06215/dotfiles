# Tasker

The whole Tasker configuration of the Android phone, kept as code. Each
`chezmoi apply` on the phone builds it and checks which configuration Tasker
runs. When Tasker runs an older one, you load the new one with Tasker's
Restore, which replaces the whole configuration. Tasker then holds only what
is in this folder.

**Make changes here, not in the Tasker app.** The next Restore removes a
Profile or Task that you make in the app, and `chezmoi apply` cannot see a
change made there.

## Where things are

| Path | What it holds |
| --- | --- |
| `tasker/projects/*.prj.xml` | One Tasker project export per Project, with its Profiles, Tasks and Scenes. |
| `dot_termux/tasker/` | The scripts that Tasker runs through Termux:Tasker, installed to `~/.termux/tasker/`. Termux:Tasker runs only scripts in that folder. |
| `.chezmoiscripts/run_after_sync-tasker.sh.tmpl` | Builds the configuration, and checks which configuration Tasker runs. |
| monorepo `packages/tasker/` | The Python code. `build_config` merges the projects, `record_loaded` records which configuration Tasker runs, and the other modules do the work of Tasks. |

Tasker keeps triggers, dialogs and prompts. Logic goes in scripts, which the
Tasker Task calls. A script in `~/.termux/tasker/` that runs Python runs it
from a worktree of the monorepo at `~/.local/share/tasker/monorepo`, which
each apply moves to the newest `master`. So a change to the Python code only
needs `chezmoi apply`, with no Restore.

Most launchers run Termux's `python3`. A module that needs a package from
PyPI, such as `ask_claude` with the Claude Agent SDK, runs with the
worktree's `.venv` instead. Each apply syncs that venv with the monorepo's
`tasker` dependency group, on the patched glibc Python that the monorepo's
`tools/termux/setup.sh` makes. A failed sync is not an error: the apply goes
on, and only the launchers that use the venv can fail.

Keys and other secrets never go in this folder, because the repo is public
and the configuration goes to shared storage. Keep them in Termux's private
storage, and let the script that needs them read them. `build_config`
refuses global variables and email addresses.

## Projects

| Project | Ids | What it does |
| --- | --- | --- |
| Dotfiles | 9001-9099 | `Dotfiles: Ping` reports which configuration Tasker runs, for `chezmoi apply`. |
| Phone | 9101-9199 | `Phone: Status` shows the battery, the free storage, and the monorepo commit and configuration that ran. It has no Profile: run it from the Tasks tab, or from a Tasker shortcut on the home screen. |
| Claude | 9201-9299 | `Claude: Ask`, a sample of the Claude Agent SDK, asks for a question in an Input Dialog and sends it to Claude on the stdin of its Termux:Tasker action. The `ask-claude` launcher posts the answer, or the reason it failed, in a notification with a Copy button. Claude answers in one turn, with no tools. Claude signs in with the account of Claude Code in Termux. It has no Profile. |
| Music | 9301-9399 | `Music: Track Changed` fires each time Tasker sees a different song play in any app, and runs `Music: Record Track`, which does not wait for its launcher. The Profile has no app filter, because with YouTube Music and Spotify picked in it, it never fired. Tasker's Notification event did not fire either when the apps changed the song in their notification. The `record-track` launcher adds the song that each app plays to `~/.local/share/listening/YYYY-MM-DD.csv` when it changed, for Dagster to ingest. It writes errors to `~/.local/state/listening/errors.log`. |
| Dagster | 9401-9499 | `Dagster: Charging` is active while the phone charges, from any power source. When it becomes active it runs `Dagster: Start`, and when it ends it runs `Dagster: Stop`. Neither waits for its launcher. The `dagster-dev` launcher starts or stops the `dagster dev` of the monorepo's phone media catalog, with `packages/termux/dagster/job/dagster_dev.sh`, so that its UI is at <http://127.0.0.1:3000> only while the phone charges. It runs the monorepo's main clone and not the worktree, because only the main clone's `.venv` has Dagster. It appends its output to `~/.local/state/phone-media/dagster-dev.log`. |
| DuckDB | 9501-9599 | `DuckDB: Plugged In` is active while the phone is plugged in, from any power source, also when the battery is full. When it becomes active it runs `DuckDB: Start`, and when it ends it runs `DuckDB: Stop`. Neither waits for its launcher. The `duckdb-ui-server` launcher starts or stops the web server of the DuckDB UI, with `duckdb-ui --server`, so that the UI is at <http://localhost:4213> only while the phone is plugged in. The server opens no database: attach the phone media catalog in a cell with `ATTACH '~/.local/share/phone-media/catalog.duckdb' AS catalog (READ_ONLY);`, and run `DETACH catalog;` when you are done, because dbt cannot write the catalog while it is attached. `stop` ends the CLI with `.quit`, which also detaches the catalog. While the server runs, a `duckdb-ui` in a terminal cannot use port 4213. The launcher appends its output and the server's to `~/.local/state/duckdb-ui/server.log`. |

Each Project takes its own block of Profile and Task ids, because
`build_config` refuses an id that two Projects use.

## Add a Task

1. When the Task needs code, add a module with tests to the monorepo's
   `packages/tasker/`, and open a PR there. The module can import
   `packages.common`. A package from PyPI goes in the `tasker` dependency
   group of the monorepo's `pyproject.toml`.
2. Add a launcher to `dot_termux/tasker/`, such as `executable_phone-status`.
   It changes to the worktree and runs `python3 -m packages.tasker.<module>`,
   or `.venv/bin/python` in place of `python3` when the module needs the
   `tasker` group, as `executable_ask-claude` does.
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
   Then merge the PR here, run `chezmoi apply`, and do the Restore that it
   asks for.

## How a change reaches Tasker

1. `chezmoi apply` builds `Tasker/dotfiles/config.xml` in shared storage. Its
   version is the start of the file's SHA-256, and the build writes it into
   every `@@CONFIG_VERSION@@`.
2. The script posts a notification titled `dotfiles.tasker.PING` through
   Termux:API. The `Dotfiles: Ping` Profile runs `Dotfiles: Report Loaded`,
   which writes the version that the running configuration carries to
   `~/.local/state/tasker/loaded-version`. When that is the new version, the
   apply ends here.
3. Otherwise, the script asks you to open Tasker, choose Menu > Data >
   Restore, and pick `Tasker/dotfiles/config.xml`. Run `chezmoi apply` again
   to check.

A Restore keeps Tasker's settings, because `config.xml` holds none.

The script does not load the configuration itself. Tasker's Import Data
action changes only the configuration that runs: Tasker does not save it, so
a restart of Tasker loses it, and the Tasker app keeps showing the saved
one. Tasker saves a configuration that you load with Restore.

## First time

The phone needs the Termux:Tasker and Termux:API apps, and the `termux-api`
package. Then:

1. Give Tasker the "Run commands in Termux environment" permission, in
   Android's settings for Tasker, under Permissions.
2. Give Tasker notification access, and let Termux:API post notifications.
   The Music project also needs notification access for Termux:API, so that
   `termux-notification-list` can read the music apps' notifications.
3. Run `chezmoi apply`, and do the Restore that it asks for.
4. Run `chezmoi apply` again. It prints nothing for Tasker when Tasker runs
   the new configuration.

## Undo a change

Revert the change here, run `chezmoi apply`, and do the Restore that it asks
for. Tasker also writes an automatic backup to `Tasker/configs/auto/` each
time you leave the app, and Restore can load one of those.
