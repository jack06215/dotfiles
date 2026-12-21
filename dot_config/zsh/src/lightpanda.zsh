# shellcheck shell=bash
#
# Utilities on top of Lightpanda, the headless browser. Homebrew installs it on
# macOS and WSL2. On Termux, ~/.local/bin/lightpanda runs its Linux build.

# lp_md [-r] <url> [<lightpanda fetch option>...]
#
# Prints the page at <url> as Markdown. Lightpanda runs the scripts of the page
# first, so a page that makes its text with JavaScript gives the text that a
# browser shows. It cannot open a local file, because it does not support
# file:// URLs. -r keeps only the main text, without images, as the reader
# mode of a browser does. Other options go to `lightpanda fetch`, for example
# `--wait-until networkidle` for a page that loads its text late.
#
# On a failure, Lightpanda writes a "Navigation failed" page, or the page of
# an HTTP error such as a 404, to stdout and exits non-zero. So the output is
# held back until the exit status is known: `lp_md URL >page.md` leaves
# page.md empty instead of saving an error page as the page. Lightpanda logs
# the cause to stderr.
function lp_md() {
  local -a strip=()
  if [[ "$1" == -r ]]; then
    strip=(--strip-mode clutter --strip-mode ui)
    shift
  fi
  if (($# < 1)); then
    print -ru2 -- 'usage: lp_md [-r] <url> [<lightpanda fetch option>...]'
    return 2
  fi

  local url="$1" md rc
  shift
  md=$(lightpanda fetch "$url" --dump markdown --fail-on-http-error \
    --log-level error "${strip[@]}" "$@")
  rc=$?
  if ((rc != 0)); then
    print -ru2 -- "lp_md: Lightpanda could not load ${url} (exit status ${rc})."
    return "$rc"
  fi
  print -r -- "$md"
}
