# shellcheck shell=bash
#
# The Android SDK from Homebrew's android-commandlinetools, for Flutter.

# Exports ANDROID_HOME and puts adb and emulator on PATH, if the SDK is
# installed. Homebrew itself links android, sdkmanager and avdmanager.
function _android_sdk_env() {
  local sdk="${HOMEBREW_PREFIX:-/opt/homebrew}/share/android-commandlinetools"
  [[ -d "$sdk/platform-tools" ]] || return 0
  export ANDROID_HOME="$sdk"
  add_path_back "$sdk/platform-tools"
  add_path_back "$sdk/emulator"
}
_android_sdk_env

# setup_android_dev_tool
#
# Installs or updates the Android SDK, the foldable emulator and Flutter's
# settings for them, then loads the SDK into this shell. The versions are at
# the top of the script that it runs.
function setup_android_dev_tool() {
  "$(chezmoi source-path)/tools/setup/setup_android_dev_tool.sh" || return
  _android_sdk_env
}
