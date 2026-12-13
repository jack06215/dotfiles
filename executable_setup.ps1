#!/usr/bin/env pwsh
# Windows counterpart of setup.sh. chezmoi writes this to ~/setup.ps1;
# .chezmoiignore keeps it off macOS and Linux, and setup.sh off Windows.
#
# The mapping from setup.sh is one-for-one:
#   brew bundle install  ->  choco install <packages.config>   (+ winget for the gaps)
#   brew upgrade         ->  choco upgrade all
#   asdf/mise install    ->  nothing; development happens in WSL2, which
#                            installs the runtimes in ~/.tool-versions itself
#   apt-get install      ->  nothing; no building from source happens here
#
# Rerunnable: every section either skips what is already present or performs an
# in-place upgrade, and a failing section is recorded and reported at the end
# rather than aborting the run.
#
#   pwsh -File ~/setup.ps1              # the normal run
#   pwsh -File ~/setup.ps1 -IncludeMinGW    # also install the winlibs GCC toolchain
#   pwsh -File ~/setup.ps1 -IgnoreChecksums # for packages published without one

[CmdletBinding()]
param(
    # C++ toolchain, off by default: nothing in this repo needs it, and native
    # development happens in WSL2. This is the old profile's Install-WinGW.
    [switch]$IncludeMinGW,

    # Chocolatey refuses packages whose published checksum is missing. The old
    # installer menu turned allowEmptyChecksums on globally, which weakens every
    # later install too; this keeps the relaxation to a single run.
    [switch]$IgnoreChecksums
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$PLEMOL_FONT_NAME = 'PlemolJP_NF'
$PLEMOL_FONT_DISPLAY_NAME = 'PlemolJP Console NF Medium'
$PLEMOL_FONT_VERSION = '2.0.4'

# Installed with Install-Module -Scope CurrentUser. Unpinned on purpose, so a
# rerun updates them the way `choco upgrade all` does the manifest.
$POWERSHELL_MODULES = @(
    'BurntToast'          # notify.zsh sends WSL2 notifications through this
    'PSFzf'               # Ctrl+R / Ctrl+T / Alt+C in the profile
    'PSScriptAnalyzer'    # also what the powershell_es LSP lints with
    'Terminal-Icons'
    'WifiTools'
)

# Persisted at User scope so a program started outside pwsh still sees them -
# Explorer, a non-pwsh Windows Terminal profile, or WezTerm spawning a tool
# directly. The profile sets the same values for its own session; this is the
# fallback for everything that never reads $PROFILE.
#
# These paths are resolved when the script runs, not by a chezmoi template. On a
# host that defers to WSL2, the WSL side pushes this file into the Windows home
# (run_onchange_after_push-windows-configs.sh), and chezmoi's data there holds
# Linux paths. Both chezmoi and that push write dot_config to ~\.config whatever
# XDG_CONFIG_HOME says, so this does not read XDG_CONFIG_HOME either.
$CONFIG_HOME = Join-Path $HOME '.config'

# On Unix these are either XDG defaults or set by dot_zshenv, so this table is
# the Windows-only half.
$USER_ENVIRONMENT = @{
    # yazi looks in %APPDATA%\yazi\config on Windows, not ~/.config/yazi.
    YAZI_CONFIG_HOME = Join-Path $CONFIG_HOME 'yazi'
}

$INPUT_HOTKEYS_KEY = 'HKCU:\Control Panel\Input Method\Hot Keys'
# Ctrl + Shift + a digit selects one input language. Target is the HKL that
# Windows loads for the language (GetKeyboardLayoutList), little-endian.
$INPUT_LANGUAGE_HOTKEYS = @(
    # keyboard.ahk and Kanata's Left Alt tap send Ctrl + Shift + 1. Windows
    # takes the keys only if they are an input language hotkey. Otherwise the
    # app gets them, and WezTerm types "!".
    [pscustomobject]@{ Language = 'English (United States)'; Digit = '1'; Target = [byte[]](0x09, 0x04, 0x09, 0x04) }
    [pscustomobject]@{ Language = 'Japanese'; Digit = '0'; Target = [byte[]](0x11, 0x04, 0x11, 0x04) }
)

# winget packages, for tools Chocolatey has no package for. Kept in the same
# order as dot_config/powershell/winget/packages.json.
$WINGET_MANIFEST = Join-Path $CONFIG_HOME 'powershell\winget\packages.json'
# winget refuses to install a portable package (a bare .exe such as carapace or
# gum, not an installer) in the user scope from an elevated process, and exits
# with 0x8A15007D. setup.ps1 is always elevated because Chocolatey requires it.
# A machine-scope install of the same package goes under %ProgramFiles%\WinGet
# and works from an elevated process.
$WINGET_ELEVATED_USER_SCOPE = -1978335107
$CHOCO_INSTALL = Join-Path $CONFIG_HOME 'powershell\chocolatey\install.ps1'

# Steps that failed but did not stop the run; reported at the end.
$script:Failures = [System.Collections.Generic.List[string]]::new()

function Add-Failure {
    param([Parameter(Mandatory)][string]$What)
    $script:Failures.Add($What)
    Write-Warning "$What failed; continuing"
}

function Test-CommandExists {
    param([Parameter(Mandatory)][string]$Name)
    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

# gum when it is on PATH and output goes to a terminal, the plain path when it
# is not. The fallback is not optional here: gum comes from the winget
# manifest, so on a fresh machine every section up to and including that one
# runs before it exists. This is checked at each call rather than once, so the
# sections after winget pick it up within that same first run.
function Test-Gum {
    return (Test-CommandExists gum) -and -not [Console]::IsOutputRedirected
}

function Write-Section {
    param([Parameter(Mandatory)][string]$Message)

    if ((Test-Gum) -and -not $env:NO_COLOR) {
        & gum style --foreground=39 --bold --border=rounded '--padding=0 2' '--margin=1 0' $Message
        return
    }

    Write-Host ''
    if ($Host.UI.SupportsVirtualTerminal -and -not $env:NO_COLOR) {
        Write-Host "$($PSStyle.Bold)$($PSStyle.Foreground.BrightBlue)==>$($PSStyle.Reset) $Message"
    }
    else {
        Write-Host "==> $Message"
    }
}

# Run a native command under a spinner when gum is available, announcing it and
# running it plainly when it is not. $LASTEXITCODE is the command's own either
# way - gum spin exits with it - so callers keep testing it directly. The
# counterpart of setup.sh's run_step.
#
# --show-error is what makes the spinner safe to wrap slow network commands in:
# silent while they succeed, full output the moment one fails.
#
# gum probes the terminal on startup (ESC[?2026$p ESC[?2027$p, on Windows as on
# Unix) and spin never reads the replies, so each step would leave one queued,
# to be typed at the prompt once the script ends. They are cleared after every
# step; the 100ms wait stands in for run_step's `stty time 1`, so a reply still
# in flight lands before the flush rather than after it.
function Invoke-Step {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string[]]$Command
    )

    if (-not (Test-Gum)) {
        Write-Host $Title
        $exe, $rest = $Command
        & $exe @rest
        return
    }

    & gum spin --spinner=dot --show-error "--title=$Title" '--' @Command
    try {
        Start-Sleep -Milliseconds 100
        $Host.UI.RawUI.FlushInputBuffer()
    }
    catch {
        # A host with no console input buffer, which has nothing queued either.
        Write-Verbose "could not flush console input: $_"
    }
}

# Chocolatey and several installers put their binaries on the machine PATH,
# which this already-running process does not see. Re-reading both scopes is
# what lets a later section use what an earlier one installed.
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Assert-Preflight {
    if (-not $IsWindows) {
        throw 'setup.ps1 is the Windows setup script. Use setup.sh on macOS and Linux.'
    }

    # Write-Section reads $PSStyle, which PowerShell 7.2 added. Set-StrictMode
    # makes an undefined variable an error, so 7.0 and 7.1 stop there.
    $v = $PSVersionTable.PSVersion
    if ($v.Major -lt 7 -or ($v.Major -eq 7 -and $v.Minor -lt 2)) {
        throw "PowerShell 7.2 or newer is required (running $v). Install it with: winget install Microsoft.PowerShell"
    }

    if (-not [Environment]::Is64BitOperatingSystem) {
        throw 'Only 64-bit Windows is supported.'
    }

    # Chocolatey installs into the machine-wide C:\ProgramData\chocolatey and
    # needs an elevated shell for essentially every operation. Failing here
    # beats failing 90 packages in.
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw @'
setup.ps1 must run as Administrator (Chocolatey requires it).

Start an elevated PowerShell 7 and rerun:
    Start-Process pwsh -Verb RunAs
    pwsh -File ~/setup.ps1
'@
    }
}

# install.ps1 owns the whole Chocolatey section: bootstrapping choco, stopping
# Git's daemons, `choco install` and `choco upgrade all`. That keeps one copy of
# those steps and lets the script also run alone. It is called with & and not
# as a new pwsh process, so its $env:Path refresh reaches the later sections.
#
# It does not go through Invoke-Step, as brew bundle does not in setup.sh: one
# pass over the whole manifest can take the better part of an hour, and choco's
# per-package lines are the only sign of which installer it is on.
function Install-ChocolateyPackages {
    if (-not (Test-Path -LiteralPath $CHOCO_INSTALL)) {
        Add-Failure "chocolatey ($CHOCO_INSTALL missing; run 'chezmoi apply' first)"
        return
    }

    try {
        & $CHOCO_INSTALL -IgnoreChecksums:$IgnoreChecksums
    }
    catch {
        Add-Failure "chocolatey ($_)"
        return
    }
    # install.ps1 has already printed which of its two choco runs failed.
    if ($LASTEXITCODE -ne 0) {
        Add-Failure "chocolatey ($CHOCO_INSTALL exit $LASTEXITCODE)"
    }
}

function Get-WingetPackageIds {
    if (-not (Test-Path -LiteralPath $WINGET_MANIFEST)) {
        return @()
    }
    try {
        $json = Get-Content -LiteralPath $WINGET_MANIFEST -Raw | ConvertFrom-Json
    }
    catch {
        Add-Failure "winget manifest ($WINGET_MANIFEST is not valid JSON)"
        return @()
    }
    return @($json.Sources | ForEach-Object { $_.Packages } | ForEach-Object { $_.PackageIdentifier })
}

function Install-WingetPackages {
    if (-not (Test-CommandExists winget)) {
        Add-Failure 'winget packages (winget is not installed; it ships with App Installer from the Microsoft Store)'
        return
    }

    $ids = Get-WingetPackageIds
    if (-not $ids) { return }

    # `winget import` is not used, and neither is --no-upgrade: passing it for an
    # already-installed package still reinstalls that package in place. An
    # explicit presence check per id is what makes a rerun a genuine no-op.
    foreach ($id in $ids) {
        & winget list --id $id --exact --disable-interactivity > $null 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Host "winget: $id is already installed; skipping."
            continue
        }

        $install = @(
            'winget', 'install', '--id', $id, '--exact', '--silent',
            '--accept-source-agreements', '--accept-package-agreements', '--disable-interactivity'
        )
        Invoke-Step -Title "winget: installing $id" -Command $install
        if ($LASTEXITCODE -eq $WINGET_ELEVATED_USER_SCOPE) {
            Invoke-Step -Title "winget: installing $id for all users" -Command ($install + @('--scope', 'machine'))
        }
        if ($LASTEXITCODE -ne 0) {
            Add-Failure "winget install $id (exit $LASTEXITCODE)"
        }
    }

    Update-SessionPath
}

function Set-UserEnvironment {
    foreach ($name in $USER_ENVIRONMENT.Keys | Sort-Object) {
        $want = $USER_ENVIRONMENT[$name]
        $have = [Environment]::GetEnvironmentVariable($name, 'User')
        if ($have -eq $want) {
            Write-Host "$name is already set; skipping."
            continue
        }
        try {
            [Environment]::SetEnvironmentVariable($name, $want, 'User')
            # Also for this process, so a later section sees it.
            Set-Item -LiteralPath "env:$name" -Value $want
            Write-Host "$name = $want"
        }
        catch {
            Add-Failure "user environment variable $name ($_)"
        }
    }
}

function Set-InputLanguageHotkey {
    param(
        [Parameter(Mandatory)][pscustomobject]$Hotkey,
        [string]$Key = $INPUT_HOTKEYS_KEY
    )

    $values = [ordered]@{
        'Virtual Key'   = [byte[]]([byte][char]$Hotkey.Digit, 0, 0, 0)
        # MOD_CONTROL | MOD_SHIFT, left or right, as Settings writes it.
        'Key Modifiers' = [byte[]](0x06, 0xC0, 0, 0)
        'Target IME'    = $Hotkey.Target
    }
    $label = "Ctrl + Shift + $($Hotkey.Digit) for $($Hotkey.Language)"
    $isSame = { param($item, $name) ($item.GetValue($name) -join ',') -eq ($values[$name] -join ',') }

    # Slots 0x100 to 0x11F (IME_HOTKEY_DSWITCH_FIRST to _LAST) each select one
    # input language. Use the slot that already selects this language, so a
    # rerun adds no second hotkey. Else take over a slot with the same keys,
    # such as one for the legacy Japanese IME (HKL E0010411), so the keys
    # select one language only.
    $slot = $null
    $sameKeys = $null
    $free = $null
    foreach ($id in 0x100..0x11F) {
        $path = Join-Path $Key ('{0:X8}' -f $id)
        $item = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
        if (-not $item) {
            if (-not $free) { $free = $path }
            continue
        }
        if (& $isSame $item 'Target IME') {
            $slot = $path
            break
        }
        if (-not $sameKeys -and (& $isSame $item 'Virtual Key') -and (& $isSame $item 'Key Modifiers')) {
            $sameKeys = $path
        }
    }

    if ($slot) {
        $item = Get-Item -LiteralPath $slot
        if (-not @($values.Keys | Where-Object { -not (& $isSame $item $_) })) {
            Write-Host "$label is already set; skipping."
            return
        }
    }
    elseif ($sameKeys) {
        $slot = $sameKeys
    }
    elseif ($free) {
        $slot = $free
    }
    else {
        Add-Failure "$label (no free slot under $Key)"
        return
    }

    try {
        if (-not (Test-Path -LiteralPath $slot)) {
            New-Item -Path $slot -Force | Out-Null
        }
        foreach ($name in $values.Keys) {
            New-ItemProperty -LiteralPath $slot -Name $name -PropertyType Binary `
                -Value $values[$name] -Force | Out-Null
        }
        # Windows reads these keys when you sign in.
        Write-Host "$label is set. It works after the next sign-in."
    }
    catch {
        Add-Failure "$label ($_)"
    }
}

# keyboard.ahk starts and stops Kanata, so it has to run from sign-in.
function Install-KeyboardStartupShortcut {
    param(
        [string]$Path = (Join-Path ([Environment]::GetFolderPath('Startup')) 'keyboard_ahk.lnk')
    )

    $chocoRoot = if ($env:ChocolateyInstall) { $env:ChocolateyInstall } else { 'C:\ProgramData\chocolatey' }
    # The portable package registers no .ahk file type, so the shortcut runs the exe.
    $exe = Join-Path $chocoRoot 'lib\autohotkey.portable\tools\AutoHotkey.exe'
    if (-not (Test-Path -LiteralPath $exe)) {
        Add-Failure "keyboard.ahk Startup shortcut ($exe missing; it comes from the Chocolatey manifest)"
        return
    }

    $script = Join-Path $CONFIG_HOME 'autohotkey\keyboard.ahk'
    # A full path: Windows does not expand %USERPROFILE% in a shortcut's arguments.
    $arguments = '"' + $script + '"'

    try {
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
        if ($link.TargetPath -eq $exe -and $link.Arguments -eq $arguments) {
            Write-Host 'The keyboard.ahk Startup shortcut is already there; skipping.'
        }
        else {
            $link.TargetPath = $exe
            $link.Arguments = $arguments
            $link.Save()
            Write-Host "keyboard.ahk starts at sign-in: $Path"
        }
    }
    catch {
        Add-Failure "keyboard.ahk Startup shortcut ($_)"
        return
    }

    if (-not (Test-Path -LiteralPath $script)) {
        Write-Warning "$script does not exist yet. Run 'chezmoi apply' (from WSL2 on a host that applies from there)."
    }
}

function Install-PowerShellModules {
    # PSGallery is Untrusted by default, which makes Install-Module prompt -
    # fatal in a non-interactive run.
    try {
        if ((Get-PSRepository -Name PSGallery).InstallationPolicy -ne 'Trusted') {
            Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
        }
    }
    catch {
        Write-Warning "could not mark PSGallery trusted: $_"
    }

    foreach ($module in $POWERSHELL_MODULES) {
        try {
            # Get-InstalledModule, not Get-Module -ListAvailable: the latter also
            # finds modules that arrived by some other route - PSScriptAnalyzer
            # ships bundled inside PowerShellEditorServices - and Update-Module
            # rejects those with "was not installed by using Install-Module",
            # every run, forever. Only a PowerShellGet install can be updated.
            if (Get-InstalledModule -Name $module -ErrorAction SilentlyContinue) {
                try {
                    Update-Module -Name $module -ErrorAction Stop
                    Write-Host "$module is already installed; updated."
                }
                catch {
                    # Still reachable when the module's source repository is gone.
                    Write-Warning "could not update $module ($_); reinstalling"
                    Install-Module -Name $module -Scope CurrentUser -Force -SkipPublisherCheck -ErrorAction Stop
                    Write-Host "$module reinstalled."
                }
            }
            else {
                Install-Module -Name $module -Scope CurrentUser -Force -SkipPublisherCheck -ErrorAction Stop
                Write-Host "$module installed."
            }
        }
        catch {
            Add-Failure "PowerShell module $module ($_)"
        }
    }
}

function Install-NerdFont {
    try {
        Add-Type -AssemblyName System.Drawing
        $installed = [System.Drawing.Text.InstalledFontCollection]::new().Families.Name
        if ($installed -contains $PLEMOL_FONT_DISPLAY_NAME) {
            Write-Host "$PLEMOL_FONT_DISPLAY_NAME is already installed; skipping."
            return
        }

        $url = "https://github.com/yuru7/PlemolJP/releases/download/v$PLEMOL_FONT_VERSION/${PLEMOL_FONT_NAME}_v$PLEMOL_FONT_VERSION.zip"
        $zip = Join-Path $env:TEMP "$PLEMOL_FONT_NAME.zip"
        $extract = Join-Path $env:TEMP $PLEMOL_FONT_NAME

        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force

        # Shell.Application's Fonts folder (0x14) both copies the file and
        # registers the font, which a plain Copy-Item into C:\Windows\Fonts
        # does not. 0x10 answers "yes" to the overwrite prompt.
        $fonts = (New-Object -ComObject Shell.Application).Namespace(0x14)
        foreach ($ttf in Get-ChildItem -LiteralPath $extract -Recurse -Filter '*.ttf') {
            if (-not (Test-Path -LiteralPath (Join-Path $env:SystemRoot "Fonts/$($ttf.Name)"))) {
                $fonts.CopyHere($ttf.FullName, 0x10)
            }
        }

        Remove-Item -LiteralPath $extract -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
        Write-Host "$PLEMOL_FONT_DISPLAY_NAME installed."
    }
    catch {
        Add-Failure "PlemolJP Nerd Font ($_)"
    }
}

# The old profile's Install-WinGW, kept for -IncludeMinGW. winlibs publishes no
# installer, so this is a download-and-unpack into C:\tools.
function Install-MinGW {
    $gccVersion = '15.1.0'
    $mingwVersion = '13.0.0'
    $revision = 'r2'
    $destination = 'C:\tools\mingw64'

    if (Test-CommandExists gcc) {
        Write-Host 'A C++ compiler is already on PATH; skipping.'
        return
    }

    try {
        $url = "https://github.com/brechtsanders/winlibs_mingw/releases/download/${gccVersion}posix-${mingwVersion}-ucrt-${revision}/winlibs-x86_64-posix-seh-gcc-${gccVersion}-mingw-w64ucrt-${mingwVersion}-${revision}.zip"
        $zip = Join-Path $env:TEMP "mingw-$mingwVersion.zip"
        $extract = Join-Path $env:TEMP 'mingw'

        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force

        New-Item -ItemType Directory -Force -Path 'C:\tools' | Out-Null
        Copy-Item -Path (Join-Path $extract 'mingw64') -Destination 'C:\tools' -Recurse -Force

        Remove-Item -LiteralPath $extract -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue

        $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        $binDir = Join-Path $destination 'bin'
        if ($machinePath -notlike "*$binDir*") {
            [Environment]::SetEnvironmentVariable('Path', "$machinePath;$binDir", 'Machine')
            Update-SessionPath
        }
        Write-Host "MinGW GCC $gccVersion installed to $destination"
    }
    catch {
        Add-Failure "MinGW GCC $gccVersion ($_)"
    }
}

# On a host in lookups.deferToWSL (.chezmoidata/lookups.toml), the WSL side
# applies the dotfiles, and a native apply stops in the defer-to-wsl script with
# exit 1. This asks chezmoi the same lookup that script makes, so the two agree.
# The template goes through stdin because PowerShell 7.2 strips the embedded
# double quotes from a native command argument.
function Test-DefersToWSL {
    $lookup = '{{ includeTemplate "lookup" (dict "chezmoi" .chezmoi "table" .lookups.deferToWSL.table "default" .lookups.deferToWSL.default) }}'
    $answer = $lookup | & chezmoi execute-template 2>$null
    return $LASTEXITCODE -eq 0 -and "$answer".Trim() -eq 'true'
}

# run_onchange_ scripts that found a tool missing on the first apply render
# differently once it is installed, so a second apply is what runs them. This is
# also what copies dot_config/powershell into Documents\PowerShell.
function Invoke-ChezmoiApply {
    if (-not (Test-CommandExists chezmoi)) {
        Add-Failure 'chezmoi apply (chezmoi is not installed; it comes from the Chocolatey manifest)'
        return
    }
    if (Test-DefersToWSL) {
        Write-Host 'chezmoi: this machine is applied from inside WSL2; skipping. Run "chezmoi apply" in WSL.'
        return
    }
    & chezmoi apply
    if ($LASTEXITCODE -ne 0) {
        Add-Failure 'chezmoi apply'
    }
}

Assert-Preflight

Write-Section 'Installing Chocolatey and its packages'
Install-ChocolateyPackages

Write-Section 'Installing winget packages'
Install-WingetPackages

Write-Section 'Setting user environment variables'
Set-UserEnvironment

Write-Section 'Setting up the keyboard'
foreach ($hotkey in $INPUT_LANGUAGE_HOTKEYS) {
    Set-InputLanguageHotkey -Hotkey $hotkey
}
Install-KeyboardStartupShortcut

Write-Section 'Installing PowerShell modules'
Install-PowerShellModules

Write-Section 'Installing PlemolJP Nerd Font'
Install-NerdFont

if ($IncludeMinGW) {
    Write-Section 'Installing MinGW GCC'
    Install-MinGW
}

Write-Section 'Re-applying dotfiles'
Invoke-ChezmoiApply

Write-Host ''
if ($script:Failures.Count -gt 0) {
    Write-Warning 'Finished, but these steps failed:'
    foreach ($failure in $script:Failures) {
        Write-Host "  - $failure"
    }
    exit 1
}
Write-Host 'Successfully completed! Open a new terminal session to apply the changes.'
