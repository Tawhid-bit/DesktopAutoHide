<#
.SYNOPSIS
    Automatically hide Windows desktop icons outside a left-edge interaction zone.
.DESCRIPTION
    Run with -Mode Install to register a hidden per-user logon task.
    Run with -Mode Uninstall to remove the task and restore desktop icons.
    Requires Windows PowerShell 5.1. No external dependencies.
#>
[CmdletBinding()]
param(
    [ValidateSet('Install','Run','Restore','Uninstall')]
    [string]$Mode = 'Install'
)
$ErrorActionPreference = 'Stop'

# Configuration (milliseconds and pixels)
$RevealDelay = 150
$HideDelay = 500
$EdgeWidth = 5
$IconZone = 320
$PollInterval = 100

$TaskName = 'DesktopAutoHide'
$Folder = Join-Path $env:LOCALAPPDATA $TaskName
$Path = Join-Path $Folder 'DesktopAutoHide.ps1'
$Launcher = Join-Path $Folder 'LaunchHidden.vbs'
$PowerShell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'

function Stop-Utility {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    }
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*-File `"$Path`"*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    $startup = [Environment]::GetFolderPath('Startup')
    foreach ($name in @('DesktopAutoHide.lnk','DesktopAutoHide.vbs','DesktopAutoHide.cmd','DesktopAutoHide.ps1')) {
        $old = Join-Path $startup $name
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
    }
}

if ($Mode -eq 'Install') {
    Stop-Utility
    New-Item -ItemType Directory -Path $Folder -Force | Out-Null
    if ($PSCommandPath -ne $Path) { Copy-Item -LiteralPath $PSCommandPath -Destination $Path -Force }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'Installed script is missing.' }
    $command = '"{0}" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "{1}" -Mode Run' -f $PowerShell,$Path
    $escaped = $command.Replace('"','""')
    @"
Set shell = CreateObject("WScript.Shell")
WScript.Quit shell.Run("$escaped", 0, True)
"@ | Set-Content -LiteralPath $Launcher -Encoding Unicode
    if (-not (Test-Path -LiteralPath $Launcher -PathType Leaf)) { throw 'Hidden launcher is missing.' }
    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    $action = New-ScheduledTaskAction -Execute "$env:WINDIR\System32\wscript.exe" -Argument "`"$Launcher`"" -WorkingDirectory $Folder
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
    Start-ScheduledTask -TaskName $TaskName
    $running = $false
    for ($i = 0; $i -lt 15; $i++) {
        Start-Sleep -Seconds 1
        $task = Get-ScheduledTask -TaskName $TaskName
        $worker = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
            Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like "*-File `"$Path`"*" -and $_.CommandLine -like '*-Mode Run*' }
        if ($task.State -eq 'Running' -and $worker) { $running = $true; break }
    }
    if (-not $running) { throw 'Startup verification failed. Check Get-ScheduledTaskInfo -TaskName DesktopAutoHide.' }
    $task | Select-Object TaskName,State
    Write-Host "Installed to $Folder. Automatic startup registered. Restart Windows to verify sign-in startup."
    return
}

if ($Mode -eq 'Uninstall') { Stop-Utility }

Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DesktopNative {
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string n);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    public static IntPtr Icons() {
        IntPtr p = FindWindow("Progman", null);
        IntPtr d = p == IntPtr.Zero ? IntPtr.Zero : FindWindowEx(p, IntPtr.Zero, "SHELLDLL_DefView", null);
        if (d == IntPtr.Zero) {
            IntPtr w = IntPtr.Zero;
            while ((w = FindWindowEx(IntPtr.Zero, w, "WorkerW", null)) != IntPtr.Zero) {
                d = FindWindowEx(w, IntPtr.Zero, "SHELLDLL_DefView", null);
                if (d != IntPtr.Zero) break;
            }
        }
        return d == IntPtr.Zero ? IntPtr.Zero : FindWindowEx(d, IntPtr.Zero, "SysListView32", null);
    }
    public static bool DesktopAt(int x, int y, IntPtr icons) {
        POINT p = new POINT(); p.X = x; p.Y = y;
        IntPtr root = GetAncestor(icons, 2);
        return root != IntPtr.Zero && GetAncestor(WindowFromPoint(p), 2) == root;
    }
}
'@
function Restore-Icons {
    $h = [DesktopNative]::Icons()
    if ($h -ne [IntPtr]::Zero) { [void][DesktopNative]::ShowWindow($h, 5) }
}
if ($Mode -in @('Restore','Uninstall')) {
    Restore-Icons
    if ($Mode -eq 'Uninstall') {
        foreach ($file in @($Path,$Launcher)) {
            if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
        }
        if ((Test-Path -LiteralPath $Folder) -and -not (Get-ChildItem -LiteralPath $Folder -Force)) { Remove-Item -LiteralPath $Folder }
        Write-Host 'Desktop Auto Hide uninstalled.'
    }
    return
}

$mutex = New-Object System.Threading.Mutex($false, 'Local\DesktopAutoHideUtility')
try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) { $mutex.Dispose(); return }
$edgeSince = $null
$outsideSince = $null
try {
    while ($true) {
        $h = [DesktopNative]::Icons()
        if ($h -ne [IntPtr]::Zero) {
            $now = [DateTime]::UtcNow
            $p = [System.Windows.Forms.Cursor]::Position
            $bounds = [System.Windows.Forms.Screen]::FromPoint($p).Bounds
            $desktop = [DesktopNative]::DesktopAt($p.X, $p.Y, $h)
            $visible = [DesktopNative]::IsWindowVisible($h)
            $edge = $desktop -and ($p.X -le ($bounds.Left + $EdgeWidth))
            $inside = $desktop -and ($p.X -le ($bounds.Left + $IconZone))
            if (-not $visible) {
                $outsideSince = $null
                if ($edge) {
                    if ($null -eq $edgeSince) { $edgeSince = $now }
                    if (($now - $edgeSince).TotalMilliseconds -ge $RevealDelay) {
                        [void][DesktopNative]::ShowWindow($h, 5)
                        $edgeSince = $null
                    }
                } else { $edgeSince = $null }
            } else {
                $edgeSince = $null
                if ($inside) { $outsideSince = $null }
                else {
                    if ($null -eq $outsideSince) { $outsideSince = $now }
                    if (($now - $outsideSince).TotalMilliseconds -ge $HideDelay) {
                        [void][DesktopNative]::ShowWindow($h, 0)
                        $outsideSince = $null
                    }
                }
            }
        } else { $edgeSince = $null; $outsideSince = $null }
        Start-Sleep -Milliseconds $PollInterval
    }
} finally {
    Restore-Icons
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
