#!/usr/bin/env bash
# Installs what Flutter needs for iOS beside Xcode: the iOS Simulator runtime
# and CocoaPods. The zsh function setup_ios_dev_tool runs this script. Run it
# again after an update of Xcode, because each version of Xcode needs its own
# runtime.
#
# ~/setup.sh does not run it, because the runtime is a large download and Xcode
# comes from the App Store.
set -euo pipefail

function die() {
  echo "setup_ios_dev_tool: $1" >&2
  exit 1
}

function check_requirements() {
  [[ "$(uname -s)" == 'Darwin' ]] || die 'supports only macOS.'

  local tool
  for tool in brew chezmoi fvm; do
    command -v "${tool}" &> /dev/null \
      || die "${tool} not found. Run ~/setup.sh first."
  done

  xcodebuild -version > /dev/null \
    || die 'needs Xcode from the App Store, selected with xcode-select.'
  # Left to the user, because -runFirstLaunch accepts the licence of Xcode.
  xcodebuild -checkFirstLaunchStatus \
    || die 'Xcode is not set up. Run: sudo xcodebuild -runFirstLaunch'
}

# A new runtime comes with a default set of simulators, which macOS creates in
# the background. The set includes the foldable iPhone Duo, so this script
# creates none: a check for one right after the download can run too early and
# add a duplicate.
function install_simulator_runtime() {
  local version runtimes
  version="$(xcrun --sdk iphonesimulator --show-sdk-platform-version)"
  runtimes="$(xcrun simctl list runtimes available)"
  if grep -qF "iOS ${version} (" <<< "${runtimes}"; then
    echo "The iOS ${version} Simulator runtime is installed; skipping."
    return 0
  fi
  xcodebuild -downloadPlatform iOS
}

# fvm needs a project to know which Flutter to run.
function check_flutter() {
  local monorepo
  monorepo="$(chezmoi execute-template '{{ includeTemplate "monorepoDir" . }}')"
  cd "${monorepo}/src/main/dart"
  fvm flutter doctor
}

function main() {
  check_requirements
  install_simulator_runtime

  # Flutter uses Swift Package Manager by default. Plugins that do not support
  # it need CocoaPods, and flutter doctor reports a problem without it.
  brew install cocoapods
  check_flutter

  echo 'Done. Start the foldable iPhone simulator with:'
  echo "xcrun simctl boot 'iPhone Duo'; open -a DeviceHub"
}

main "$@"
