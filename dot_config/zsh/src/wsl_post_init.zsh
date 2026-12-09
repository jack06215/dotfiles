#!/usr/bin/env zsh
# shellcheck shell=bash

alias firefox='$C_DRIVE/Program\ Files/Mozilla\ Firefox/firefox.exe'
function firefox_version() {
  pwsh -NoProfile -Command \
    "(Get-Item 'C:\Program Files\Mozilla Firefox\firefox.exe').VersionInfo.ProductVersion"
}
alias chrome='$C_DRIVE/Program\ Files/Google/Chrome/Application/chrome.exe'
function chrome_version() {
  pwsh -NoProfile -Command \
    "(Get-Item 'C:\Program Files\Google\Chrome\Application\chrome.exe').VersionInfo.ProductVersion"
}

# asdf.zsh or mise.zsh (sourced earlier) already puts the runtimes on PATH.
# Re-prepending asdf's shims here would put them ahead of ~/.local/bin (the
# pinned shfmt) and override ZSH_RUBY_MANAGER=rbenv - the same reason
# darwin_post_init.zsh dropped it.
