function Invoke-Win32Script {
    <#
        .SYNOPSIS
        Run a script from the monorepo's packages/win32 with the Windows Python.

        .DESCRIPTION
        `chezmoi apply` in WSL2 copies the monorepo's packages/win32 and
        packages/common to $HOME\myscripts\packages, in the monorepo layout,
        and only on a machine that has the monorepo checked out.

        The script runs as the module packages.win32.<Name>, with
        $HOME\myscripts on PYTHONPATH, so it imports packages.common as it does
        in the monorepo. -P keeps a packages folder in the current folder from
        shadowing that copy. The Python is whichever `python` is first on PATH
        (python314 from packages.config).

        .EXAMPLE
        Invoke-Win32Script get_keyboard_lang
    #>
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(ValueFromRemainingArguments)][string[]]$Arguments
    )

    $previous = $env:PYTHONPATH
    $env:PYTHONPATH = Join-Path $HOME 'myscripts'
    try {
        python -P -m "packages.win32.$Name" @Arguments
    }
    finally {
        $env:PYTHONPATH = $previous
    }
}
