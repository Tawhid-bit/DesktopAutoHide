# Desktop Auto Hide

A lightweight, headless PowerShell utility that keeps the Windows desktop clean by automatically hiding desktop icons and folders, inspired by the auto-hide taskbar.

## Features

- Reveal desktop icons by hovering at the left edge of the desktop.
- Hide icons automatically when the cursor leaves the interaction zone, even while the mouse is moving.
- Start automatically at Windows sign-in using Task Scheduler.
- Run without a visible console, taskbar entry or system tray icon.
- No third-party dependencies or administrator privileges normally required.
- No files are moved, deleted or modified by the icon-hiding logic.

## Requirements

Windows with Explorer, Windows PowerShell 5.1, Task Scheduler and Windows Script Host enabled. The utility uses Windows desktop window APIs; compatibility may vary with Explorer versions, display scaling and multi-monitor layouts.

## Installation

1. On GitHub, select **Code > Download ZIP** (or download the release ZIP).
2. Extract the ZIP. Keep all three files together.
3. Right-click inside the extracted folder and select **Open in Terminal**.
4. Run the following command as your normal Windows user:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\DesktopAutoHide.ps1 -Mode Install
```

The installer copies the script to `%LOCALAPPDATA%\DesktopAutoHide`, creates a small hidden-launch helper, registers a per-user scheduled task and starts it immediately. The execution-policy override applies only to the launched process; it does not change system policy. Review scripts before running them.

Check the task:

```powershell
Get-ScheduledTask -TaskName DesktopAutoHide
```

The installer checks that both installed files exist and that the scheduled task and worker process are running. If verification fails, it reports an error instead of reporting success. The expected task state is `Running`. Close PowerShell and test the desktop. Restart or shut down and turn the PC back on, then sign in to verify automatic startup. Once installed, the downloaded folder is not required for startup; retain it for convenient uninstallation. The task runs after sign-in, not before the desktop session exists.

## Usage

Hover at the left edge to reveal icons. Move outside the left-side interaction zone to hide them. There is no animation or graphical interface.

## Configuration

Edit the settings near the top of the repository script, then repeat installation to apply changes.

| Setting | Default | Description |
| --- | ---: | --- |
| `RevealDelay` | 150 ms | Edge hover duration |
| `HideDelay` | 500 ms | Time outside the interaction zone |
| `EdgeWidth` | 5 px | Activation area |
| `IconZone` | 320 px | Area that keeps icons visible |
| `PollInterval` | 100 ms | Cursor polling interval |

Actual response time is quantized by polling. Increase the interaction width if your icons occupy additional columns. The utility controls the entire Explorer desktop icon layer, not individual icons.

## Uninstallation

Keep `Uninstall.ps1` and `DesktopAutoHide.ps1` in the same downloaded repository folder. Open PowerShell there and run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1
```

Alternatively, run the main script directly with `-Mode Uninstall`. The separate uninstaller delegates to the same removal logic.

This stops the utility, removes its scheduled task and installed script and launcher, and restores icons. Unrelated files and old backups are preserved.

## Troubleshooting

If icons do not reappear, stop the task and restore them:

```powershell
Stop-ScheduledTask -TaskName DesktopAutoHide
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\DesktopAutoHide\DesktopAutoHide.ps1" -Mode Restore
```

Restart the task with `Start-ScheduledTask -TaskName DesktopAutoHide`. If Explorer changes its internal desktop window layout, the utility may need updating. If startup fails, run these checks:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\DesktopAutoHide"
Get-ScheduledTask -TaskName DesktopAutoHide
Get-ScheduledTaskInfo -TaskName DesktopAutoHide
```

If files or the task are missing, repeat the installation command from the extracted repository folder. Check Task Scheduler history and whether Windows Script Host is enabled. The launcher explicitly uses `-Mode Run` so it does not reinstall at every sign-in.

## Implementation

PowerShell manages installation and cursor polling. Embedded C# calls Win32 APIs to locate the Explorer icon window and toggle its visibility. A mutex prevents duplicate workers. A generated VBScript launcher starts PowerShell without a visible console. No animation, network access or telemetry is included.

## Validation

The original headless implementation was reported working on Windows PowerShell 5.1. Version 1.0.1 adds installation checks, a startup working directory, failure retries and worker verification. A manual startup repair was reported running; this revised package and its reboot and uninstall behavior still require Windows runtime validation. No CPU or memory benchmarks are claimed.
