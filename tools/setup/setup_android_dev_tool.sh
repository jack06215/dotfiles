#!/usr/bin/env bash
# Installs the Android SDK and emulators for the common screen sizes with
# Homebrew, without Android Studio, and points Flutter at them. The zsh function
# setup_android_dev_tool runs this script. A rerun installs what is missing and
# keeps the emulators and their data.
#
# ~/setup.sh does not run it, because the SDK is large and its installation
# accepts Google's licence terms.
set -euo pipefail

# compileSdkVersion in FlutterExtension.kt, in the Flutter SDK that the
# monorepo's src/main/dart/.fvmrc pins.
readonly ANDROID_API='36'
readonly AVD_IMAGE="system-images;android-${ANDROID_API};google_apis;arm64-v8a"
readonly SDK_PACKAGES=(
  'platform-tools'
  'emulator'
  "platforms;android-${ANDROID_API}"
  "build-tools;${ANDROID_API}.0.0"
  "${AVD_IMAGE}"
)

# Each emulator as name=device. `avdmanager list device` shows the devices. The
# monorepo's src/main/dart/device.sh starts fold by default.
readonly EMULATORS=(
  'small_phone=small_phone'
  'medium_phone=medium_phone'
  'large_phone=pixel_10_pro_xl'
  'fold=pixel_9_pro_fold'
  'small_tablet=small_tablet'
  'large_tablet=medium_tablet'
)

function die() {
  echo "setup_android_dev_tool: $1" >&2
  exit 1
}

function check_requirements() {
  [[ "$(uname -sm)" == 'Darwin arm64' ]] \
    || die 'supports only macOS on Apple silicon.'

  local tool
  for tool in brew chezmoi fvm; do
    command -v "${tool}" &> /dev/null \
      || die "${tool} not found. Run ~/setup.sh first."
  done
}

# Asks before the first installation, because `android sdk install` accepts the
# licences of the packages without a prompt.
# Arguments: the root of the Android SDK.
# Returns: non-zero if the answer is not yes.
function confirm_licences() {
  local sdk_root="$1" reply
  [[ -d "${sdk_root}/licenses" ]] && return 0

  echo 'This installs the Android SDK and accepts its licence terms:'
  echo 'https://developer.android.com/studio/terms'
  read -r -p 'Accept them and continue? [y/N] ' reply
  [[ "${reply}" == [yY]* ]]
}

# `android emulator create` cannot choose the name or the system image of an
# emulator, so avdmanager creates them although Google deprecates that tool.
# Arguments: the root of the Android SDK, the folder of its command-line tools.
function create_emulators() {
  local sdk_root="$1" tools="$2" avds emulator name
  avds="$("${tools}/android" --sdk="${sdk_root}" emulator list)"
  for emulator in "${EMULATORS[@]}"; do
    name="${emulator%%=*}"
    if grep -qxF "${name}" <<< "${avds}"; then
      echo "The emulator ${name} exists; skipping."
      continue
    fi
    "${tools}/avdmanager" create avd \
      -n "${name}" -k "${AVD_IMAGE}" -d "${emulator#*=}"
  done
}

# Flutter keeps these settings for the user, not for one project. fvm still
# needs a project to know which Flutter to run.
# Arguments: the root of the Android SDK.
function configure_flutter() {
  local sdk_root="$1" monorepo
  monorepo="$(chezmoi execute-template '{{ includeTemplate "monorepoDir" . }}')"
  cd "${monorepo}/src/main/dart"
  fvm flutter config --android-sdk "${sdk_root}" --jdk-dir "${JAVA_HOME}"
  fvm flutter doctor
}

function main() {
  check_requirements

  local sdk_root tools
  sdk_root="$(brew --prefix)/share/android-commandlinetools"
  tools="${sdk_root}/cmdline-tools/latest/bin"
  confirm_licences "${sdk_root}" || die 'stopped; nothing was installed.'

  # Not the JDK of .tool-versions: Flutter stores the path of the JDK, and a
  # path under mise contains the version, so it breaks when the pin changes.
  brew install openjdk@21
  brew install --cask android-commandlinetools
  JAVA_HOME="$(brew --prefix openjdk@21)/libexec/openjdk.jdk/Contents/Home"
  export JAVA_HOME

  "${tools}/android" --sdk="${sdk_root}" sdk install "${SDK_PACKAGES[@]}"
  create_emulators "${sdk_root}" "${tools}"
  configure_flutter "${sdk_root}"

  echo 'Done. Start an emulator with: emulator -avd <name>'
  echo "The names are: ${EMULATORS[*]%%=*}"
}

main "$@"
