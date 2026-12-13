#!/usr/bin/env pwsh
#Requires -Version 7.0
#Requires -RunAsAdministrator
# Installs packages.config, the manifest next to this file, with Chocolatey,
# then runs `choco upgrade all`. ~/setup.ps1 calls this script for its
# Chocolatey section. Run it alone to apply a manifest edit without the
# winget, keyboard, module and font sections:
#
#   pwsh -File ~/.config/powershell/chocolatey/install.ps1
#   pwsh -File ~/.config/powershell/chocolatey/install.ps1 -IgnoreChecksums
#
# On a host that defers to WSL2, the same path works: the WSL-side apply puts
# this directory there (run_onchange_after_push-windows-configs.sh). Run
# `chezmoi apply` in WSL first, because a Windows-side clone of the source can
# be behind the one WSL applies from.
#
# A failed `choco install` does not stop the upgrade. The exit code is 1 when
# either of the two failed.

[CmdletBinding()]
param(
    # Chocolatey refuses packages whose published checksum is missing. The old
    # installer menu turned allowEmptyChecksums on globally, which weakens every
    # later install too; this keeps the relaxation to a single run.
    [switch]$IgnoreChecksums
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Resolved from this script's location and not through chezmoi, so the same
# file works in ~/.config/powershell/chocolatey and in the source tree.
$manifest = Join-Path $PSScriptRoot 'packages.config'

# Chocolatey and several installers put their binaries on the machine PATH,
# which this already-running process does not see. ~/setup.ps1 calls this
# script in its own process, so this refresh also reaches its later sections.
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Install-Chocolatey {
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Host 'Chocolatey is already installed; skipping.'
        return
    }

    Set-ExecutionPolicy Bypass -Scope Process -Force
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.ServicePointManager]::SecurityProtocol -bor 3072
    Invoke-Expression ((New-Object Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
    Update-SessionPath
}

# Git for Windows' installer will not overwrite files a running process holds
# open. It asks to have those processes terminated, but choco passes
# /SUPPRESSMSGBOXES, so it answers its own prompt with Cancel and exits 1 -
# taking git.install and then git down with it, mid-manifest.
#
# Everything it catches is a daemon that respawns on demand: the GnuPG helpers
# under usr\lib\gnupg (keyboxd, gpg-agent, dirmngr) and the fsmonitor daemon
# that dot_config/git/config keeps alive with core.fsmonitor. bash.exe is
# deliberately left running - this script may itself have been launched from a
# shell Git provides.
function Stop-GitDaemons {
    $uninstallKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Git_is1'
    $entry = Get-ItemProperty -Path $uninstallKey -Name InstallLocation -ErrorAction SilentlyContinue
    if (-not $entry) {
        # No Git yet, so nothing can be holding its files - a fresh machine.
        return
    }

    $gitRoot = $entry.InstallLocation
    $holding = @(
        Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -ne 'bash.exe' -and
                $_.ExecutablePath -and
                $_.ExecutablePath.StartsWith($gitRoot, 'OrdinalIgnoreCase')
            }
    )
    foreach ($proc in $holding) {
        Write-Host "Stopping $($proc.Name) ($($proc.ProcessId)); it holds files under $gitRoot"
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
    }
}

if (-not $IsWindows) {
    throw 'install.ps1 installs Chocolatey packages and runs only on Windows.'
}
if (-not (Test-Path -LiteralPath $manifest)) {
    throw "$manifest is missing; keep install.ps1 in the same directory as packages.config."
}

Install-Chocolatey

# Before both the install and the upgrade below: either can be the one that
# moves git, and nothing in between starts those daemons up again.
Stop-GitDaemons

$failures = [System.Collections.Generic.List[string]]::new()

# Without --ignore-package-exit-codes, choco exits with the exit code of a
# package's own installer. A package that only asks for a restart (3010) then
# reads as a failure, and the same 3010 can come back when other packages
# failed. With it, choco exits 1 only when a package failed. choco still lists
# the packages that need a restart in its own output.
$commonArgs = @('--yes', '--no-progress', '--ignore-package-exit-codes')

$installArgs = @('install', $manifest) + $commonArgs
if ($IgnoreChecksums) { $installArgs += '--ignore-checksums' }

# choco exits non-zero when any single package fails, so this is recorded
# rather than thrown - the rest of the manifest still installed.
& choco @installArgs
if ($LASTEXITCODE -ne 0) {
    $failures.Add("choco install $manifest (exit $LASTEXITCODE)")
}

# Packages that `choco upgrade all` skips. They are still installed from the
# manifest, and choco still upgrades one when a package that depends on it
# needs a newer version.
#   dart-sdk: the fvm package compiles fvm.exe with dart-sdk when it installs,
#   and requires the exact dart-sdk version that it compiles with. An upgrade
#   of dart-sdk alone conflicts with that requirement, so it fails on every run.
#   The rest: apps that update themselves. choco compares only its own package
#   version, not the version of the app, so an upgrade downloads and runs the
#   full installer again for an app that is already current. 1password, discord
#   and vscode are wrappers that pin one exact version of the package that runs
#   the installer (1password8, discord.install, vscode.install). Both names are
#   here, because `upgrade all` upgrades each one on its own.
$upgradeExceptions = @(
    'dart-sdk'
    '1password', '1password8'
    'claude'
    'discord', 'discord.install'
    'docker-desktop'
    'Firefox'
    'slack'
    'spotify'
    'steam'
    'vscode', 'vscode.install'
)

# The equivalent of `brew upgrade`: the manifest pins nothing, so this is
# what actually moves installed packages forward on a rerun.
$upgradeArgs = @('upgrade', 'all', "--except=$($upgradeExceptions -join ',')") + $commonArgs
& choco @upgradeArgs
if ($LASTEXITCODE -ne 0) {
    $failures.Add("choco upgrade all (exit $LASTEXITCODE)")
}

Update-SessionPath

if ($failures.Count -gt 0) {
    foreach ($failure in $failures) {
        Write-Warning "$failure failed"
    }
    exit 1
}
exit 0
