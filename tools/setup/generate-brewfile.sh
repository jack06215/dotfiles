#!/usr/bin/env bash
set -euo pipefail -o posix

# Resolved at runtime rather than from this file's own path, so the same file
# is the src of //tools/setup:export_brewfile_macos and
# //tools/setup:export_brewfile_linux and also runs straight from the checkout.
# `bazel run` exports BUILD_WORKSPACE_DIRECTORY as the workspace root; outside
# bazel, ask chezmoi where its source directory is.
# Either way the manifest is written into the checkout, never into a build
# sandbox or the target tree.
source_dir="${BUILD_WORKSPACE_DIRECTORY:-$(chezmoi source-path)}"

case "$(uname -s)" in
  Darwin) manifest="${source_dir}/brewfiles/darwin" ;;
  Linux) manifest="${source_dir}/brewfiles/wsl2" ;;
  *)
    echo "generate-brewfile: no Brewfile manifest for $(uname -s)." >&2
    exit 1
    ;;
esac

function require_brew() {
  if command -v brew &> /dev/null; then
    return 0
  fi

  local candidate
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew \
    /home/linuxbrew/.linuxbrew/bin/brew; do
    if [[ -x "${candidate}" ]]; then
      eval "$("${candidate}" shellenv)"
      return 0
    fi
  done

  echo 'generate-brewfile: brew not found in PATH. Run setup.sh first.' >&2
  exit 1
}

function entries_of() {
  sed -nE 's/^(tap|brew|cask) "([^"]+)".*/\1 \2/p' "$1" | sort -u
}

# mktemp gets an explicit XXXXXX template: BSD `mktemp -t prefix` appends the
# random part itself, but GNU mktemp rejects a -t template without X's.
function warn_dropped() {
  local old_file="$1" new_file="$2"
  [[ -f "${old_file}" ]] || return 0

  local old_entries new_entries dropped
  old_entries="$(mktemp "${TMPDIR:-/tmp}/Brewfile.old.XXXXXX")"
  new_entries="$(mktemp "${TMPDIR:-/tmp}/Brewfile.new.XXXXXX")"
  entries_of "${old_file}" > "${old_entries}"
  entries_of "${new_file}" > "${new_entries}"
  dropped="$(comm -23 "${old_entries}" "${new_entries}")"
  rm -f "${old_entries}" "${new_entries}"

  [[ -n "${dropped}" ]] || return 0

  printf '\nDropped (in the old Brewfile, not installed on request now):\n' >&2
  printf '%s\n' "${dropped}" | sed 's/^/  /' >&2
  printf 'Reinstall them and rerun, or restore the lines, if they are still wanted.\n' >&2
}

# asdf and mise stay out of the manifests, and Brewfile.tmpl adds the one that
# lookups.toml's versionManager picks. brewfiles/darwin serves both the work
# Mac (asdf) and a personal Mac (mise), so a dump that kept them would list the
# dumping machine's tool for the other machine too. Tailscale stays out because
# the work Mac must not get it. travel_mode installs it on a personal Mac. The
# description comment that `brew bundle dump` writes above an entry is dropped
# with it.
function drop_unshared_entries() {
  local file="$1" filtered
  filtered="$(mktemp "${TMPDIR:-/tmp}/Brewfile.filtered.XXXXXX")"
  awk '
    /^#/ { held = held $0 "\n"; next }
    /^(brew "(asdf|mise)"|cask "tailscale-app")/ { held = ""; next }
    { printf "%s", held; held = ""; print }
    END { printf "%s", held }
  ' "${file}" > "${filtered}"
  mv "${filtered}" "${file}"
}

function dump_brewfile() {
  local tmpfile
  tmpfile="$(mktemp "${TMPDIR:-/tmp}/Brewfile.XXXXXX")"
  # shellcheck disable=SC2064
  trap "rm -f '${tmpfile}'" EXIT

  # --cask on Linux too: Homebrew on Linux installs a cask that has a Linux
  # build (antigravity-cli), and without the flag the dump drops it.
  env -u TMUX brew bundle dump \
    --formula --tap --cask \
    --file="${tmpfile}" \
    --force
  drop_unshared_entries "${tmpfile}"

  warn_dropped "${manifest}" "${tmpfile}"

  mv "${tmpfile}" "${manifest}"
  trap - EXIT
}

function report() {
  local taps formulae casks
  taps="$(grep -c '^tap ' "${manifest}" || true)"
  formulae="$(grep -c '^brew ' "${manifest}" || true)"
  casks="$(grep -c '^cask ' "${manifest}" || true)"

  printf 'Wrote %s\n  %s taps, %s formulae, %s casks\n' \
    "${manifest}" "${taps}" "${formulae}" "${casks}"
}

require_brew
dump_brewfile
report
