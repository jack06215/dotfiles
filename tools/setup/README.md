# Setup tools (repo only)

These tools maintain this repository. Most of them read a live machine and
write its state back into the checkout, such as a package manifest. chezmoi
does not install this folder.

The VS Code extension and PowerToys settings exporters are in the monorepo, in
`packages/config_export_tool`. They still write into this checkout:
[`.chezmoidata/vscode.toml`](../../.chezmoidata/vscode.toml) and
[`dot_config/powertoys/`](../../dot_config/powertoys/).

| Command | Run on | What it does |
| --- | --- | --- |
| `bazel run //tools/setup:export_brewfile_macos` | macOS | Writes [`brewfiles/darwin`](../../brewfiles/darwin) from the installed Homebrew packages. |
| `bazel run //tools/setup:export_brewfile_linux` | Linux, WSL2 | Writes [`brewfiles/wsl2`](../../brewfiles/wsl2) from the installed Homebrew packages. |
| `bazel run //tools/setup:copy_untrap_settings` | any | Copies the Untrap for YouTube settings to the clipboard, base64-encoded, for the import box of the extension. |
| `pwsh tools/setup/generate-chocofile.ps1` | Windows | Writes the Chocolatey manifest from the installed packages. |
| `"$(chezmoi source-path)/tools/setup/generate-termux-packages.sh"` | Termux | Writes [`pkgfiles/termux`](../../pkgfiles/termux). See the Termux steps in the [quick start](../../README.md#quick-start). |
| `setup_android_dev_tool` | macOS | Installs the [Android SDK](#android-sdk) and emulators with [`setup_android_dev_tool.sh`](setup_android_dev_tool.sh). |
| `setup_ios_dev_tool` | macOS | Installs the [iOS Simulator](#ios-simulator) and CocoaPods with [`setup_ios_dev_tool.sh`](setup_ios_dev_tool.sh). |
| [`termux_install_claude_code.sh`](termux_install_claude_code.sh) | Termux | Installs Claude Code. `~/setup.sh` runs it. It comes from claude-code-android. |

## Android SDK

`setup_android_dev_tool` is a zsh function. It runs
[`setup_android_dev_tool.sh`](setup_android_dev_tool.sh), which does these steps
without Android Studio:

1. Asks you to accept Google's licence terms, on the first run only.
2. Installs `openjdk@21` and `android-commandlinetools` with Homebrew.
3. Installs the SDK packages.
4. Creates the emulators in the table below that do not exist.
5. Points Flutter at the SDK and the JDK, and runs `flutter doctor`.

| Emulator | Screen (dp) |
| --- | --- |
| `small_phone` | 360 x 640 |
| `medium_phone` | 411 x 914 |
| `large_phone` | 448 x 997 |
| `small_tablet` | 960 x 600 |
| `fold` | 851 x 882, unfolded |
| `large_tablet` | 1280 x 800 |

An emulator needs almost no disk space until its first start, and then about 1
to 8 GB.

`~/setup.sh` does not run it. To change the Android version, the packages or the
emulators, edit the constants at the top of the script and run the function
again. A changed emulator needs a new name in `EMULATORS`, because the script
keeps an emulator that exists. If you change a name, also change it in
`src/main/dart` of the monorepo: `device.sh` starts `fold` by default, and the
README lists them all.

## iOS Simulator

`setup_ios_dev_tool` is a zsh function. It runs
[`setup_ios_dev_tool.sh`](setup_ios_dev_tool.sh), which needs Xcode from the App
Store and does these steps:

1. Downloads the iOS Simulator runtime for the installed Xcode, if it is
   missing. macOS then creates the default simulators, with the foldable
   `iPhone Duo` among them.
2. Installs CocoaPods with Homebrew.
3. Runs `flutter doctor`.

`~/setup.sh` does not run it. Run it again after an update of Xcode, because
each version of Xcode needs its own runtime.

## Bazel

[`BUILD.bazel`](BUILD.bazel) defines only `bazel run` targets. Bazel builds
nothing in this folder. Four scripts have no target:

- `generate-chocofile.ps1`, because no Bazel rule in this workspace can run a
  `.ps1` file.
- `generate-termux-packages.sh`, because Bazel is not installed on the phone.
- `setup_android_dev_tool.sh` and `setup_ios_dev_tool.sh`, because zsh functions
  run them.

[`generate-brewfile.sh`](generate-brewfile.sh) also runs without Bazel. Outside
Bazel, it asks `chezmoi source-path` where the checkout is.

[`.bazelrc`](../../.bazelrc) sets `--symlink_prefix=/`. Without it, Bazel puts
`bazel-*` symlinks in the repository root, and chezmoi would install them in
`$HOME`.

Bazel in this repository is only for tasks that maintain the repository. A tool
that needs its own Python packages or a build belongs in the monorepo.
