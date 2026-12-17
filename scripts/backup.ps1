<#
.SYNOPSIS
    Backup AI-DEV-HUB configs, skills, and runtime logs (excludes large project repos by default).
#>
$HubRoot = Split-Path -Parent $PSScriptRoot
$BackupDir = Join-Path $HubRoot "backups"
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$Dest = Join-Path $BackupDir "aihub-backup-$Stamp.zip"

Push-Location $HubRoot
try {
    $RelItems = @("docker-compose.yml", ".env.example", "providers", "opencode", "skills", "scripts", "data") |
        Where-Object { Test-Path $_ }
    tar.exe -a -c -f $Dest @RelItems
    if ($LASTEXITCODE -ne 0) { throw "tar.exe failed with exit code $LASTEXITCODE" }
    Write-Host "[backup] Created $Dest" -ForegroundColor Green
} finally {
    Pop-Location
}
