<#
.SYNOPSIS
    Remove Desktop Auto Hide and restore desktop icons.
.DESCRIPTION
    Run from the repository folder alongside DesktopAutoHide.ps1.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'DesktopAutoHide.ps1'
if (-not (Test-Path -LiteralPath $script -PathType Leaf)) {
    throw 'DesktopAutoHide.ps1 must be in the same folder as Uninstall.ps1.'
}
& $script -Mode Uninstall
