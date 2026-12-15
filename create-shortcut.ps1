$ErrorActionPreference = "Stop"

$projectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$batPath = Join-Path $projectDir "start-companion.bat"
$desktopDir = [Environment]::GetFolderPath("Desktop")
$startMenuDir = Join-Path ([Environment]::GetFolderPath("StartMenu")) "Programs"

$wsh = New-Object -ComObject WScript.Shell

foreach ($dir in @($desktopDir, $startMenuDir)) {
    $lnkPath = Join-Path $dir "VoxPilot (Suzy).lnk"
    $sc = $wsh.CreateShortcut($lnkPath)
    $sc.TargetPath = $batPath
    $sc.WorkingDirectory = $projectDir
    $sc.WindowStyle = 7
    $sc.Description = "Launch VoxPilot (Suzy) Voice Companion"
    $sc.Hotkey = "CTRL+ALT+V"
    $sc.Save()
    Write-Output "Created shortcut: $lnkPath (Hotkey: Ctrl+Alt+V)"
}
