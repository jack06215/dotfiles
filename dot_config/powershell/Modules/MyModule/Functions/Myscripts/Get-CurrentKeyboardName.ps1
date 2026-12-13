function Get-CurrentKeyboardName {
    <#
        .SYNOPSIS
        Print the keyboard language of the foreground window, as the monorepo's get_keyboard_lang.py reports it.

        .EXAMPLE
        Get-CurrentKeyboardName
    #>
    Invoke-Win32Script get_keyboard_lang
}
