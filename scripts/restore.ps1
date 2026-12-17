<#
.SYNOPSIS
    Restore AI-DEV-HUB configs and data from a backup zip archive.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$ArchivePath
)
$ProgressPreference = "SilentlyContinue"
$HubRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $ArchivePath)) {
    throw "Backup file not found: $ArchivePath"
}
Expand-Archive -Path $ArchivePath -DestinationPath $HubRoot -Force
Write-Host "[restore] Restored archive into $HubRoot" -ForegroundColor Green
