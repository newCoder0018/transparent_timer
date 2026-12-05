Param(
    [string]$ExePath = ""
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not $ExePath) {
    $candidates = @(
        Join-Path $scriptDir "bin\Debug\net7.0-windows\OverlayHelper.exe",
        Join-Path $scriptDir "bin\Debug\net7.0-windows\win-x64\OverlayHelper.exe",
        Join-Path $scriptDir "bin\Release\net7.0-windows\OverlayHelper.exe",
        Join-Path $scriptDir "bin\Release\net7.0-windows\win-x64\OverlayHelper.exe"
    )
    foreach ($p in $candidates) { if (Test-Path $p) { $ExePath = $p; break } }
}

if (-not (Test-Path $ExePath)) {
    Write-Error "Executable not found. Provide -ExePath or build the project first."
    exit 1
}

$wsh = New-Object -ComObject WScript.Shell
$startup = [Environment]::GetFolderPath("Startup")
$lnk = Join-Path $startup "HatirlaticiKedi.lnk"
$shortcut = $wsh.CreateShortcut($lnk)
$shortcut.TargetPath = $ExePath
$shortcut.WorkingDirectory = Split-Path $ExePath
$shortcut.WindowStyle = 1
$shortcut.Description = "Hatirlatici Kedi - Başlangıçta çalıştır"
$shortcut.Save()

Write-Output "Kısayol oluşturuldu: $lnk"
