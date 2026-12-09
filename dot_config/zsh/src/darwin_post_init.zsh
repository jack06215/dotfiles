#!/usr/bin/env zsh
# shellcheck shell=bash

# Login-only shells get the same value from .zlogin; keep the two in sync.
export DOCKER_HOST="unix://$COLIMA_HOME/default/docker.sock"

alias firefox='/Applications/Firefox.app/Contents/MacOS/firefox'
alias firefox_version='/Applications/Firefox.app/Contents/MacOS/firefox --version'
alias chrome='/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome'
alias chrome_version='/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome --version'

# asdf.zsh or mise.zsh (sourced earlier) already puts the runtimes on PATH.
# Re-prepending asdf's shims here unconditionally would override an explicit
# ZSH_RUBY_MANAGER=rbenv choice made earlier in init.zsh, so it's removed.
