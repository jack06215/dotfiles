#!/usr/bin/env pwsh
# Windows counterpart of generate-brewfile.sh: rewrites the Chocolatey manifest
# from what this machine currently has installed.
#
#     pwsh tools/setup/generate-chocofile.ps1
#
# There is no Bazel target for this one: no rule in the workspace can wrap a
# .ps1 - not sh_binary, and not the py_binary that
# //tools/setup:copy_untrap_settings runs on - and rewriting this in Python
# just to get one has not been worth it.
# `pwsh tools/setup/generate-chocofile.ps1`, from the repo root, is the entry
# point.
#
# Chocolatey has no `brew leaves`, so this derives one: every installed package
# that appears as a <dependency> of another installed package is a dependency,
# not something asked for. That drops the `*.install` shim packages, vcredist*,
# the KB* hotfixes, chocolatey-*.extension and webview2-runtime - on a machine
# with 122 packages installed it leaves 87.
#
# Like `brew bundle dump`, this replaces the manifest wholesale. Two kinds of
# hand-curation in the existing file are therefore lost and have to be
# reapplied from the diff:
#   - packages deliberately absent come back if they are still installed: the
#     CLI developer tools and runtimes that the header's curation rules leave
#     to WSL2;
#   - packages listed but not installed here (git from the official installer,
#     anything added for a future machine) are dropped, and reported as such.
# Read the diff before committing.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Resolved at runtime rather than from this file's own path, the same way as
# generate-brewfile.sh, so it works whatever the current directory is.
$sourceDir = if ($env:BUILD_WORKSPACE_DIRECTORY) {
    $env:BUILD_WORKSPACE_DIRECTORY
}
else {
    (chezmoi source-path)
}
$manifest = Join-Path $sourceDir 'dot_config/powershell/chocolatey/packages.config'

function Assert-Choco {
    if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
        Write-Error 'generate-chocofile: choco not found in PATH. Run setup.ps1 first.'
        exit 1
    }
}

# Every package id named as a dependency by any installed package's nuspec.
function Get-DependencyIds {
    $deps = @{}
    $lib = Join-Path $env:ChocolateyInstall 'lib'
    if (-not (Test-Path -LiteralPath $lib)) {
        return $deps
    }

    foreach ($dir in Get-ChildItem -LiteralPath $lib -Directory) {
        $nuspec = Join-Path $dir.FullName "$($dir.Name).nuspec"
        if (-not (Test-Path -LiteralPath $nuspec)) { continue }
        try {
            $xml = [xml](Get-Content -LiteralPath $nuspec -Raw)
        }
        catch {
            Write-Warning "generate-chocofile: could not parse $nuspec, ignoring"
            continue
        }
        # XPath rather than dotted property access: a nuspec with no
        # dependencies has no such node at all, which Set-StrictMode turns into
        # an error, and local-name() sidesteps the nuspec XML namespace.
        foreach ($d in $xml.SelectNodes('//*[local-name()="dependency"]')) {
            $id = $d.GetAttribute('id')
            if ($id) { $deps[$id.ToLowerInvariant()] = $true }
        }
    }
    return $deps
}

function Get-LeafPackages {
    $deps = Get-DependencyIds

    # `choco list -r` is id|version, one per line.
    $installed = choco list --limit-output | Where-Object { $_ } | ForEach-Object {
        $parts = $_ -split '\|'
        [pscustomobject]@{ Id = $parts[0]; Version = $parts[1] }
    }

    # chocolatey itself is the package manager, not a package it manages.
    $installed |
        Where-Object { -not $deps.ContainsKey($_.Id.ToLowerInvariant()) } |
        Where-Object { $_.Id -ne 'chocolatey' } |
        Sort-Object { $_.Id.ToLowerInvariant() }
}

function Get-ManifestIds {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    try {
        ([xml](Get-Content -LiteralPath $Path -Raw)).SelectNodes('//package[@id]') |
            ForEach-Object { $_.GetAttribute('id') }
    }
    catch {
        Write-Warning "generate-chocofile: could not parse the existing $Path"
        @()
    }
}

function Write-Manifest {
    param($Leaves)

    $header = @'
<?xml version="1.0" encoding="utf-8"?>
<!--
  Chocolatey package manifest, the Windows counterpart of brewfiles/.
  install.ps1, next to this file, feeds it to `choco install`, then follows
  with `choco upgrade all`. setup.ps1 runs install.ps1 as its Chocolatey
  section; run install.ps1 alone after editing this file.

  Regenerate with generate-chocofile.ps1, which lists the packages this machine
  has installed that nothing else depends on - Chocolatey's equivalent of
  `brew leaves`. It replaces this file wholesale, so re-apply the curation
  below from the diff afterwards.

  Curation rules:
  - Development happens in WSL2, which installs its tools from
    brewfiles/wsl2 and its runtimes from .tool-versions, and reaches Windows
    files under /mnt/c. A Windows copy of a CLI developer tool (a language
    toolchain or runtime, linter, cloud CLI or Unix utility) is therefore a
    duplicate, and is not here. Nothing else installs the .tool-versions
    runtimes on Windows either. These stay:
    - Windows apps, GUI developer apps included. docker-desktop also supplies
      the docker engine that WSL2 uses, because brewfiles/wsl2 installs only
      the docker clients.
    - The tools that this repo configures on Windows: wezterm, glazewm,
      kanata, autohotkey, powertoys and win32yank. The keyboard.ahk Startup
      shortcut that setup.ps1 makes runs the AutoHotkey.exe of
      autohotkey.portable, which only locale-emulator brings in, as a
      dependency. Removing locale-emulator breaks that shortcut.
    - The tools that the PowerShell profile calls (starship, fzf, neovim,
      yazi and zoxide), and chezmoi, which setup.ps1 and
      generate-chocofile.ps1 run.
    - Terminal tools that report on Windows itself (bottom, winfetch). Their
      WSL2 counterparts see only the Linux VM.
    - python314, for scripts that must run on Windows itself, such as
      Get-CurrentKeyboardName in MyModule, which calls `python`. Python for
      development comes from .tool-versions in WSL2.
    - The Flutter toolchain: fvm, git, vscode, claude-code and openjdk.
      Flutter mobile development stays on Windows, where the Android emulator
      and USB-connected phones are available. Without Android Studio, Flutter
      builds Android apps with the JDK that JAVA_HOME names, and openjdk sets
      the machine-wide JAVA_HOME.
  - Tools Chocolatey does not carry are in ../winget/packages.json instead,
    under the same rules: atuin and carapace, which the PowerShell profile
    starts, gum, which setup.ps1 uses, btop4win and Files.
  - `sd` is deliberately absent: Chocolatey's `sd` is an HF contest logger for
    ham radio, not the sed alternative of the same name.
  - `files` (the Files file manager) is deliberately absent: its install script
    passes the bundled .msixbundle to `Add-AppxPackage -AppInstallerFile`,
    which takes only .appinstaller files, so it fails on every install. winget
    has the same build as FilesCommunity.Files and installs the msix itself.
  - win32yank stays on Chocolatey even though winget has a newer 0.1.1:
    .chezmoi.toml.tmpl locates it under C:\ProgramData\chocolatey\lib, and
    WSL2's pbcopy/pbpaste break if it moves.
  - git is listed although it is absent from `choco list` on this machine - it
    was installed from the official installer. A fresh machine needs it, and
    so does fvm, which installs each Flutter SDK as a git clone.
-->
<packages>
'@

    $lines = foreach ($p in $Leaves) {
        '  <package id="{0}" />' -f $p.Id
    }

    $body = $header + "`n" + ($lines -join "`n") + "`n</packages>`n"

    $dir = Split-Path -Parent $manifest
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    # UTF-8 without BOM: the XML declaration says utf-8 and choco's parser is
    # happier without the mark.
    [System.IO.File]::WriteAllText($manifest, $body, [System.Text.UTF8Encoding]::new($false))
}

function Write-DroppedReport {
    param([string[]]$Before, $Leaves)

    $after = $Leaves | ForEach-Object { $_.Id.ToLowerInvariant() }
    $dropped = $Before | Where-Object { $after -notcontains $_.ToLowerInvariant() }
    if (-not $dropped) { return }

    Write-Host ''
    Write-Warning 'Dropped (in the old manifest, not installed on request now):'
    $dropped | Sort-Object | ForEach-Object { Write-Host "  $_" }
    Write-Host 'Reinstall them and rerun, or restore the lines, if they are still wanted.'
}

Assert-Choco
$before = @(Get-ManifestIds -Path $manifest)
$leaves = @(Get-LeafPackages)
Write-Manifest -Leaves $leaves
Write-DroppedReport -Before $before -Leaves $leaves

Write-Host ''
Write-Host "Wrote $manifest"
Write-Host "  $($leaves.Count) packages"
