export TERMUX_ROOT="/data/data/com.termux/files"
export TERMUX_DOT_TERMUX="/data/data/com.termux/files/home/.termux"

# ssh-agent runs as a termux-services service, which setup.sh enables; this is
# the socket its run script ($PREFIX/var/service/ssh-agent/run) listens on.
export SSH_AUTH_SOCK="${XDG_RUNTIME_DIR:-$PREFIX/var/run}/ssh-agent.socket"

# Android denies hard links to apps, even within one filesystem, so uv's
# default link mode always fails here and warns before falling back to a copy.
export UV_LINK_MODE=copy

# Python's webbrowser module registers no browser on Android, so a Python tool
# that opens a URL does nothing unless $BROWSER names one. gh reads it too.
export BROWSER=termux-open-url

# Playwright for Python cannot start its driver with Termux's node, which
# reports the platform "android". playwright-node runs the package's own glibc
# Node.js instead.
export PLAYWRIGHT_NODEJS_PATH="${XDG_BIN_HOME:-$HOME/.local/bin}/playwright-node"
