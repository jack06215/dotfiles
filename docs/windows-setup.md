# Windows setup

How to bring a brand-new Windows 11 machine up to this repo's configuration.

`chezmoi init` cannot be the first step: it needs git, and `setup.ps1` needs
chezmoi. So the bootstrap is manual, and everything after it is one script.

Everything below assumes **PowerShell 7**, not the Windows PowerShell 5.1 that
ships with Windows. They are different programs with different profile
directories, and `setup.ps1` refuses to run on 5.1.

## What Windows gets, and what it does not

| Area | Windows | Where it comes from |
| --- | --- | --- |
| GUI apps, CLI utilities | yes | Chocolatey, `dot_config/powershell/chocolatey/packages.config` |
| Tools Chocolatey lacks | yes | winget, `dot_config/powershell/winget/packages.json` |
| Pinned toolchain | yes, 11 of 13 | mise, reading the same `~/.tool-versions` asdf reads elsewhere |
| PowerShell profile, `MyModule` | yes | `dot_config/powershell/`, copied into `Documents\PowerShell` |
| Neovim, VS Code, language servers | no | development happens in WSL2 |
| tmux, zsh, lynx, colordiff, ncdu | no | no native Windows build exists |
| Java, MySQL | no | see [Known gaps](#known-gaps) |

## Bootstrap on a brand-new machine

### 1. WSL2

```powershell
wsl --install
```

Reboot when it asks. This machine's distro is `ubuntu_default2404`. Nothing
spells that name out: `chezmoi init` inside WSL2 records it as `.wsl.distro`
(from `WSL_DISTRO_NAME`), and the WezTerm config, `Scripts\start_wsl.ps1`,
MyModule's `zsh` and the Windows Terminal profile are templates rendered from
it. A native-Windows apply cannot see the distro, so there the scripts fall back
to WSL's default one.

### 2. PowerShell 7

winget ships with Windows 11 (as part of App Installer), so it is the one
package manager already present:

```powershell
winget install --id Microsoft.PowerShell --exact --accept-package-agreements
```

Close the window and **open a new PowerShell 7 terminal** (`pwsh`) for
everything that follows.

### 3. Execution policy

The profile and `setup.ps1` are local scripts, so they need more than the
default `Restricted`:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

### 4. Git

```powershell
winget install --id Git.Git --exact --accept-package-agreements
```

### 5. Chocolatey, then chezmoi

Chocolatey installs machine-wide and needs an **elevated** shell. Start one with
`Start-Process pwsh -Verb RunAs`, then:

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
Invoke-Expression ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
choco install chezmoi --yes
```

`setup.ps1` will install Chocolatey itself if it is missing, so this step exists
only to get `chezmoi` — the thing that renders `setup.ps1` in the first place.

Open a new elevated shell afterwards so `choco` and `chezmoi` are on `PATH`.

### 6. Clone and apply

```powershell
git clone https://github.com/jack06215/dotfiles $HOME\workspace\jack06215\dotfiles
chezmoi init --apply --source $HOME\workspace\jack06215\dotfiles
```

This writes `~/setup.ps1`, `~/.tool-versions`, `~/.config/powershell/` and the
rest, and runs `run_onchange_after_link-powershell-profile.ps1`, which copies the
profile and `MyModule` into `Documents\PowerShell`.

### 7. Run setup

From an **elevated** PowerShell 7 (`setup.ps1` checks, and stops if not):

```powershell
pwsh -File $HOME\setup.ps1
```

Expect 20-40 minutes on a fresh machine, most of it Chocolatey. The script does
not stop at the first failure: anything that fails is listed at the end and the
exit code is non-zero.

Useful switches:

| Switch | Effect |
| --- | --- |
| `-IncludeMinGW` | also installs the winlibs GCC toolchain into `C:\tools\mingw64`. Off by default; nothing here needs it. |
| `-IgnoreChecksums` | passes `--ignore-checksums` to Chocolatey, for packages published without one. Scoped to the single run, unlike the global `allowEmptyChecksums` the old installer menu used to enable. |

### 8. Reopen the terminal

Open a **normal, non-elevated** PowerShell 7. starship, zoxide and mise should
all be active. `fman` picks any command - MyModule's included - with fzf and
shows its help.

## Re-running

`setup.ps1` is idempotent and is the normal way to update the machine:

```powershell
pwsh -File $HOME\setup.ps1
```

Per section: Chocolatey installs what is missing then `choco upgrade all`; winget
checks each package and skips the installed ones; mise installs the pinned
versions; PowerShell modules are updated with `Update-Module`; the font is
skipped if the family is already registered.

To apply only the Chocolatey manifest, for example after adding a package, run
the script that `setup.ps1` uses for that section. It also needs an elevated
PowerShell 7, and takes `-IgnoreChecksums` like `setup.ps1`:

```powershell
pwsh -File $HOME\.config\powershell\chocolatey\install.ps1
```

It installs Chocolatey if it is missing, stops the Git for Windows daemons that
would block a `git` upgrade, then runs `choco install` on the manifest and
`choco upgrade all`. It reads `packages.config` from its own directory. On a
host that applies from WSL2 (below), the same command works once `chezmoi apply`
has run in WSL, because the WSL side writes that directory too.

## Hosts that apply from WSL2

On a machine whose dotfiles are applied from inside WSL2, `chezmoi apply` on the
Windows side is switched off. `run_onchange_after_push-windows-configs.sh` in
WSL already writes every Windows-app config into `C:\Users\<user>`, and a
second, native-Windows apply overwrites those copies with its own rendering —
which, being outside WSL, cannot know the distro. `machine.lua` then comes out
with empty `wsl_*` fields, and every alternating apply leaves another
`.chezmoi-backup-<timestamp>` file behind.

The same script also writes what `setup.ps1` needs: `~\setup.ps1` itself,
`~\.tool-versions`, and the Chocolatey and winget manifests under
`~\.config\powershell`. Without that, `setup.ps1` on such a host would install
from whatever copies the last native-Windows apply left there. `setup.ps1` is a
plain file rather than a template for this reason: rendered in WSL, a template
would get Linux paths. It finds its inputs from `$HOME` when it runs.

`setup.ps1` ends with `chezmoi apply`, which the switch below stops, so on such
a host that last step reports a failure. Everything before it still runs.

The switch is one hostname row in `.chezmoidata/lookups.toml`:

```toml
[lookups.deferToWSL.table]
  "windows/MSI" = "true"
```

`run_before_defer-to-wsl.ps1` then stops `chezmoi apply` and `chezmoi update`
with an explanation, before any file is written. `chezmoi cd`, `chezmoi edit`,
`chezmoi status`, `chezmoi diff` and git all still work, so editing the source
from Windows stays fine: commit and push there, then pull and apply on the WSL
side. Two things to know:

- `chezmoi apply <path>` scoped to a single target skips `run_before_` scripts,
  so it is not blocked. Apply from WSL for that too.
- The flag is read straight from `.chezmoidata` rather than from
  `.myComputer`, so adding a host needs no `chezmoi init` — and no other
  machine breaks on a `chezmoi.toml` that predates the key, which
  `missingkey=error` would otherwise turn into a hard failure.

## Manual steps `setup.ps1` deliberately does not take

### Windows Terminal settings

`dot_config/windows-terminal/settings.json.tmpl` is only pushed from WSL2, by
`run_onchange_after_push-windows-configs.sh`, which renders the WSL profile's
name from `.wsl.distro`. A native-Windows apply does not place it. If you are
not provisioning from WSL2, copy it by hand and replace `{{ .wsl.distro }}` with
the distro's name:

```powershell
$ws = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState"
$src = Join-Path (chezmoi source-path) 'dot_config\windows-terminal\settings.json.tmpl'
(Get-Content $src -Raw) -replace '\{\{ \.wsl\.distro \}\}', 'ubuntu_default2404' |
    Set-Content $ws\settings.json
```

`settings.jsonnet` is the source; regenerate `settings.json.tmpl` with
`jsonnet` (which is not packaged for Windows — do it in WSL2). It emits the
`{{ .wsl.distro }}` placeholder as it is.

### Scheduled tasks

`Scripts\sleep.ps1`, `Scripts\wakeup.ps1` and `Scripts\start_wsl.ps1` are driven
by scheduled tasks. Registering them is a machine-state change, so it is left to
you:

```powershell
Get-ScheduledTask | Where-Object TaskName -in 'Run on Sleep','Run on Wake up','Start WSL'
```

On this machine `Run on Sleep` and `Run on Wake up` exist but are **Disabled**,
and `Start WSL` is `Ready`.

### The old %APPDATA%\yazi\config

yazi's default config directory on Windows is `%APPDATA%\yazi\config`, not
`~/.config/yazi` (on Unix the latter is yazi's own default, which is why nothing
in `dot_zshenv` sets this). `YAZI_CONFIG_HOME` now points at the chezmoi-managed
directory, set in three places because each covers a different scope:

- the PowerShell profile, for interactive shells;
- `setup.ps1`, persisted at User scope, for a yazi started from Explorer or a
  non-pwsh terminal;
- `run_onchange_after_install-yazi-packages.ps1`, which chezmoi runs with
  `-NoProfile` and so inherits neither.

That leaves whatever is already in `%APPDATA%\yazi\config` unread - on this
machine `keymaps.toml`, `theme.toml` and `yazi.toml`, an older hand-maintained
set (note `keymaps.toml`, where this repo has `keymap.toml`). Nothing deletes it;
remove it by hand once you are satisfied the managed config is the one in use:

```powershell
ya pkg list   # should list 6 plugins and 1 flavor
```

`package.toml` is `.chezmoiignore`'d on Windows. `ya pkg install` rewrites every
`hash` in it from the deployed files, and those come out different on Windows
than on macOS/WSL2 at identical `rev`s, so a managed copy would make every later
apply stop on `has changed since chezmoi last wrote it` - which would also block
`setup.ps1`'s final apply. The run_onchange script seeds the file on a fresh
machine and `ya` owns it afterwards; those hashes are ya's integrity record, and
overwriting them makes it refuse to redeploy (`You have modified the contents of
the ... plugin`). If the repo's pins and the on-disk ones diverge, the script
says so and leaves them alone — reconcile with `ya pkg upgrade`.

### Retiring the Chocolatey copies of mise-managed tools

mise now owns node, python, jq, kubectl and helm. Chocolatey's copies of those
are no longer in the manifest, but an existing machine still has them installed,
and their shims in `C:\ProgramData\chocolatey\bin` stay on `PATH`.
`mise activate` prepends its own shims so mise wins in an interactive shell, but
a `-NoProfile` script or a GUI-launched tool will still find the Chocolatey one.

To clean up, from an elevated shell:

```powershell
choco uninstall nodejs python jq kubernetes-cli kubernetes-helm openjdk volta --yes
```

`volta` is in that list because it is a second Node version manager and would
compete with mise for `node`.

## Known gaps

### Java

`.tool-versions` pins `java oracle-graalvm-21.0.8`. mise's Java registry has **no
21.0.8 build at all** — not for Windows, not for any platform. 21.0.7 and 21.0.9
both exist. Chocolatey's `graalvm-java21` is stuck at 21.0.2 from January 2024
and is a community OpenJDK-based build rather than Oracle's.

Java is therefore skipped on Windows (`$MISE_SKIP_TOOLS` in `setup.ps1`), and
`.tool-versions` is left untouched so asdf on macOS and WSL2 keeps its pin. To
check whether the gap has closed:

```powershell
(Invoke-RestMethod 'https://mise-java.jdx.dev/jvm/ga/windows/x86_64.json' |
  Where-Object vendor -eq 'oracle-graalvm' |
  Where-Object version -like '21.0.8*').Count
```

### MySQL

Also skipped. mise's `vfox-mysql` plugin checks for `libncurses.so.6`,
`libaio.so.1` and `libnuma.so.1` through apt/dnf/pacman and calls `uname`; the
asdf fallback is a bash plugin. Neither works on native Windows. Use the WSL2
MySQL, which is what `src/mysql.zsh` targets anyway.

### Version drift on first run

On an existing machine, mise takes over tools Chocolatey had installed at
different versions, so the first run moves each of them to the pinned version:

| Tool | Chocolatey had | `.tool-versions` pins |
| --- | --- | --- |
| nodejs | 24.2.0 | 24.22.1 |
| python | 3.13.5 | 3.13.13 |
| jq | 1.7.1 | 1.8.2 |
| kubectl | 1.33.2 | 1.36.2 |
| helm | 3.18.2 | 4.2.2 |

This is the point of the change: `.tool-versions` becomes the single source of
truth. Every pin is newer than the version Chocolatey had, so each tool moves
up.

## Package manifests

### Chocolatey

`dot_config/powershell/chocolatey/packages.config`, fed to `choco install` by
`install.ps1` in the same directory (see [Re-running](#re-running)).
Regenerate from what the machine has installed:

```powershell
pwsh -File (Join-Path (chezmoi source-path) tools/setup/generate-chocofile.ps1)
```

This is the counterpart of `generate-brewfile.sh`. Chocolatey has no
`brew leaves`, so the script derives one: any installed package that appears as
a `<dependency>` in another installed package's `.nuspec` is a dependency rather
than something asked for. That drops the `*.install` shims, `vcredist*`, the
`KB*` hotfixes, `chocolatey-*.extension` and `webview2-runtime`.

Like `brew bundle dump`, it rewrites the file wholesale, so re-apply the
curation from the diff afterwards — the header comment in the manifest lists the
rules. There is no Bazel target, unlike the Brewfile exporters: `BUILD.bazel`
drives those through `sh_binary`, which cannot wrap a `.ps1`.

### winget

`dot_config/powershell/winget/packages.json`, for tools Chocolatey has no
package for. JSON allows no comments, so the reasons live here:

| Package | Why winget |
| --- | --- |
| `jdx.mise` | not on Chocolatey |
| `Atuinsh.Atuin` | not on Chocolatey |
| `rsteube.Carapace` | not on Chocolatey |
| `charmbracelet.gum` | not on Chocolatey |
| `fullstorydev.grpcurl` | not on Chocolatey |
| `Zellij.Zellij` | not on Chocolatey; this is the official package, not the `arndawg` community fork |
| `aristocratos.btop4win` | btop itself is Unix-only; this is the same author's Windows port |
| `chmln.sd` | **Chocolatey's `sd` is an HF contest logger for ham radio**, not the sed alternative |
| `FilesCommunity.Files` | Chocolatey's `files` fails on every install: its script passes the bundled `.msixbundle` to `Add-AppxPackage -AppInstallerFile`, which accepts only `.appinstaller` files |

`setup.ps1` does **not** use `winget import`. Passing `--no-upgrade` to it still
reinstalls an already-installed package in place, so the script checks each id
with `winget list` and installs only what is missing — which is what makes a
rerun a genuine no-op.

`win32yank` stays on Chocolatey even though winget has a newer 0.1.1:
`.chezmoi.toml.tmpl` locates it under `C:\ProgramData\chocolatey\lib`, and
WSL2's `pbcopy`/`pbpaste` break if it moves.

## How the profile reaches `$PROFILE`

pwsh reads `$PROFILE` from `Documents\PowerShell`, and that directory is also the
only per-user entry on `$env:PSModulePath` — so `Modules\MyModule` has to be
there, not under `.config`. Two paths put it there:

- **Native Windows**: `chezmoi apply` writes `~/.config/powershell/`, then
  `run_onchange_after_link-powershell-profile.ps1` copies the tree into
  `Documents\PowerShell`. It resolves the folder with
  `[Environment]::GetFolderPath('MyDocuments')`, so a OneDrive-redirected
  Documents still works. It copies rather than symlinks, because symlinks on
  Windows need admin rights or Developer Mode. It deletes nothing, so the
  gallery modules and the `Help\` tree survive.
- **From WSL2**: `run_onchange_after_push-windows-configs.sh` writes the same
  files into `%USERPROFILE%\Documents\PowerShell` alongside the WezTerm, GlazeWM,
  Zebar, VS Code and Firefox configs. This path assumes Documents is not
  OneDrive-redirected, since `GetFolderPath` is not reachable from WSL.

Both scripts rerun whenever any file under `dot_config/powershell/` changes: the
rendered script carries a hash taken over the whole tree, so adding a file needs
no edit to either script.

The profile itself is deliberately **not** a chezmoi template. The same file is
pushed to Windows from WSL2, where `.xdg.configHome` is a Linux path, so baking
paths in at render time would produce a profile full of `/home/<user>/...`.
`$env:STARSHIP_CONFIG` and friends are resolved at runtime instead.

## MyModule's network data files

`Invoke-IPv4PortScan` and `Invoke-IPv4NetworkScan` can label ports with service
names and MAC addresses with vendor names, from two upstream registries:

| File | Source |
| --- | --- |
| `IANA_ServiceName_and_TransportProtocolPortNumber_Registry.xml` | iana.org, 3.4 MB |
| `IEEE_Standards_Registration_Authority.csv` | standards-oui.ieee.org, 1.8 MB |

**Neither is in this repo.** They are third-party data rather than
configuration, they go stale, and together they are 5.2 MB that every clone
would carry - the same reasoning that keeps the nvim dictionary, the SKK jisyo
and the yazi plugin checkouts out. `Resources/.gitkeep` is what makes chezmoi
create the directory for them to land in.

Both functions work without them and say so - *"This warning does not affect the
scanning procedure"* - you just get numbers instead of names. Each fetches its
own, writing a `.bak` first and restoring it if the download fails:

```powershell
Invoke-IPv4NetworkScan -IPv4Address 192.168.1.0 -Mask 255.255.255.0 -EnableMACResolving -UpdateList
Invoke-IPv4PortScan -ComputerName localhost -UpdateList
```

Run either once; the file persists, and the link script never deletes it.

`.chezmoiremove` drops the copies under `~/.config` that a machine received while
these were still tracked, so they stop being copied onward. It deliberately does
not touch `Documents\PowerShell`, since that is where `-UpdateList` writes - so a
machine set up before this change still has the old snapshots there. They are
valid, just frozen at whatever date they were committed; delete them or refresh
them with `-UpdateList`.

## Troubleshooting

**The profile warns that a module is not installed.** `setup.ps1` has not run, or
its PowerShell-modules section failed. Rerun it.

**`mise` is not found, so no pinned tools are on `PATH`.** mise comes from the
winget manifest. Check `winget list --id jdx.mise`, then reopen the terminal —
`mise activate` runs from the profile.

**`mise activate pwsh` errors.** It needs PowerShell 7.2 or newer, and it breaks
if mise's install path contains spaces.

**Starship shows the wrong theme.** The profile used to point
`$env:STARSHIP_CONFIG` at `~/.starship/starship.toml`, an unmanaged copy. It now
points at `~/.config/starship/starship.toml`. Delete the stale `~/.starship`
directory if it is still there.

**`choco install` fails on a checksum.** Rerun with `-IgnoreChecksums`.

**`setup.ps1` says it must run as Administrator.** Chocolatey installs
machine-wide. `Start-Process pwsh -Verb RunAs`, then rerun.

**A `.bak-<timestamp>` file appeared next to the profile.** The link script found
a `Microsoft.PowerShell_profile.ps1` it had not written and backed it up once
before taking over. It only does this when no backup exists yet, so it will not
accumulate.
