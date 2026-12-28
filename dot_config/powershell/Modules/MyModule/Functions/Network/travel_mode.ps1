# The Windows version of travel_mode.zsh. Keep the two in step.

# Holds the power settings that `travel_mode on` replaced. The file exists only
# while travel mode is on.
$TravelModeState = Join-Path $env:LOCALAPPDATA 'travel_mode/power.json'

# The settings that let the PC sleep: the power source, then powercfg's aliases
# for the group and the setting. In all of them, 0 means "never" or "do nothing".
# The battery (dc) counts too, because a laptop that falls asleep in a power cut
# can stay asleep after the power returns.
$TravelModePower = @(
    @('ac', 'SUB_SLEEP', 'STANDBYIDLE'),
    @('ac', 'SUB_SLEEP', 'HIBERNATEIDLE'),
    @('ac', 'SUB_BUTTONS', 'LIDACTION'),
    @('dc', 'SUB_SLEEP', 'STANDBYIDLE'),
    @('dc', 'SUB_SLEEP', 'HIBERNATEIDLE'),
    @('dc', 'SUB_BUTTONS', 'LIDACTION')
)

# Calls the full path because a shell that was open before the install does not
# have Tailscale on its PATH.
function Invoke-TravelModeTailscale {
    & (Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe') @args
}

function Test-TravelModeAdmin {
    $user = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-TravelModeTailscale {
    try {
        $json = Invoke-TravelModeTailscale status --json 2>$null | Out-String
        if ($LASTEXITCODE -eq 0) { return $json | ConvertFrom-Json }
    }
    catch {
        Write-Verbose "tailscale status: $_"
    }
}

function Install-TravelModeTailscale {
    if (-not (Get-Service Tailscale -ErrorAction Ignore)) {
        choco install tailscale --yes --no-progress
        # 3010: installed, and Windows asks for a restart.
        if ($LASTEXITCODE -notin 0, 3010) { throw "choco install tailscale failed (exit $LASTEXITCODE)" }
    }
    Start-Service Tailscale -ErrorAction Stop

    foreach ($try in 1..30) {
        if (Get-TravelModeTailscale) { return }
        Start-Sleep -Seconds 1
    }
    throw 'The Tailscale service does not answer.'
}

# Reads the values of $TravelModePower from the active power plan.
function Get-TravelModePower {
    # powercfg translates its labels, so this matches only the numbers.
    $scheme = [regex]::Match((powercfg /getactivescheme | Out-String), '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}').Value
    if (-not $scheme) { throw 'Cannot read the active power plan from powercfg.' }

    $values = foreach ($setting in $TravelModePower) {
        $source, $group, $name = $setting
        # The last two numbers are the AC value and the battery value.
        $numbers = [regex]::Matches((powercfg /qh $scheme $group $name | Out-String), '0x([0-9a-f]{8})')
        if ($numbers.Count -lt 2) { throw "Cannot read $setting from powercfg." }
        $fromEnd = $source -eq 'ac' ? 2 : 1
        [Convert]::ToInt64($numbers[$numbers.Count - $fromEnd].Groups[1].Value, 16)
    }
    return [pscustomobject]@{ Scheme = $scheme; Values = @($values) }
}

function Set-TravelModePower {
    param([string]$Scheme, [long[]]$Values)

    for ($i = 0; $i -lt $Values.Count; $i++) {
        $source, $group, $name = $TravelModePower[$i]
        powercfg "/set${source}valueindex" $Scheme $group $name $Values[$i]
        if ($LASTEXITCODE -ne 0) { throw "powercfg could not set $source $name (exit $LASTEXITCODE)" }
    }
    # Windows applies a changed value when its plan becomes active, also if the
    # plan is active already.
    powercfg /setactive $Scheme
    if ($LASTEXITCODE -ne 0) { throw "powercfg could not activate $Scheme (exit $LASTEXITCODE)" }
}

function Enable-TravelMode {
    Install-TravelModeTailscale
    # Unattended keeps Tailscale connected after a restart, before anyone signs
    # in to Windows.
    Invoke-TravelModeTailscale set --advertise-exit-node --unattended
    if ($LASTEXITCODE -ne 0) { throw "tailscale set failed (exit $LASTEXITCODE)" }
    Invoke-TravelModeTailscale up
    if ($LASTEXITCODE -ne 0) { throw "tailscale up failed (exit $LASTEXITCODE)" }

    # Only the first `on` saves the values. A second one would save the zeros
    # that the first one set.
    if (-not (Test-Path -LiteralPath $TravelModeState)) {
        $power = Get-TravelModePower
        New-Item -ItemType Directory -Force -Path (Split-Path $TravelModeState) | Out-Null
        $power | ConvertTo-Json | Set-Content -LiteralPath $TravelModeState -ErrorAction Stop
    }
    $saved = Get-Content -LiteralPath $TravelModeState -Raw | ConvertFrom-Json
    Set-TravelModePower -Scheme $saved.Scheme -Values (@(0) * $TravelModePower.Count)

    # The control server needs a moment to confirm the exit node.
    Start-Sleep -Seconds 3
    Show-TravelMode
    'Keep this PC plugged in.'
}

function Disable-TravelMode {
    # The power settings come first, so that they are restored even if Tailscale
    # fails or is no longer installed.
    if (Test-Path -LiteralPath $TravelModeState) {
        $saved = Get-Content -LiteralPath $TravelModeState -Raw | ConvertFrom-Json
        Set-TravelModePower -Scheme $saved.Scheme -Values $saved.Values
        Remove-Item -LiteralPath $TravelModeState
    }
    Invoke-TravelModeTailscale set --advertise-exit-node=false --unattended=false
    if ($LASTEXITCODE -ne 0) { throw "tailscale set failed (exit $LASTEXITCODE)" }
    Show-TravelMode
}

function Show-TravelMode {
    $on = Test-Path -LiteralPath $TravelModeState
    "Travel mode: $($on ? 'on' : 'off')"

    $status = Get-TravelModeTailscale
    if (-not $status) {
        'Tailscale:   not running'
        return
    }
    "Tailscale:   $($status.BackendState) as $($status.Self.HostName)"
    if ($status.Self.ExitNodeOption) { 'Exit node:   approved' }
    elseif ($on) { 'Exit node:   NOT APPROVED. Approve it on the page below.' }
    else { 'Exit node:   off' }
    if ($status.Self.KeyExpiry) {
        "Key expiry:  $('{0:yyyy-MM-dd}' -f $status.Self.KeyExpiry). Disable it on the page below."
    }
    else { 'Key expiry:  never' }
    'Admin page:  https://login.tailscale.com/admin/machines'
}

function travel_mode {
    <#
        .SYNOPSIS
        Turn this PC into a Tailscale exit node while you are away from home.

        .DESCRIPTION
        Your other devices then reach the internet through your home
        connection.

        on      Installs Tailscale if it is missing, offers this PC as an exit
                node, keeps Tailscale running when nobody is signed in, and
                stops the PC from sleeping, also on battery and with the lid
                closed.
        off     Withdraws the exit node and restores the power settings.
                Tailscale stays installed.
        status  Shows whether the exit node is ready. This is the default.

        on and off need administrator rights. In a normal shell, they open an
        elevated Windows Terminal, which raises a UAC prompt.

        .EXAMPLE
        travel_mode on

        .EXAMPLE
        travel_mode
    #>
    param(
        [ValidateSet('on', 'off', 'status')]
        [string]$Action = 'status'
    )

    if ($Action -eq 'status') { return Show-TravelMode }
    if (-not (Test-TravelModeAdmin)) { return admin travel_mode $Action }
    if ($Action -eq 'on') { Enable-TravelMode } else { Disable-TravelMode }
}
