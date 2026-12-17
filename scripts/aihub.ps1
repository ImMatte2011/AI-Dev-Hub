<#
.SYNOPSIS
    AI-DEV-HUB PowerShell CLI Dispatcher (aihub)
.EXAMPLE
    .\scripts\aihub.ps1 start
    .\scripts\aihub.ps1 status
    .\scripts\aihub.ps1 project my-robot
#>
param(
    [Parameter(Position = 0)]
    [string]$Command = "help",
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$ArgsRest
)

$ErrorActionPreference = "Stop"
$HubRoot = Split-Path -Parent $PSScriptRoot
$EnvFile = Join-Path $HubRoot ".env"
$EnvExample = Join-Path $HubRoot ".env.example"

function Ensure-Env {
    if (-not (Test-Path $EnvFile)) {
        Copy-Item $EnvExample $EnvFile
        Write-Host "[aihub] Created .env from .env.example. Add your free API keys in .env." -ForegroundColor Yellow
    }
}

function Show-Help {
    Write-Host @"
AI-DEV-HUB Terminal CLI
Usage: aihub <command> [args]

Commands:
  start              Start Docker services (provider-proxy + dashboard) and Thermal Guard
  stop               Stop all AI-DEV-HUB containers and Thermal Guard
  status             Show container health, Ollama status, and thermal state
  logs [service]     Tail Docker Compose logs (or fallback.jsonl)
  models             List configured models and local Ollama models
  providers          Show configured free providers and fallback order
  skills [action]    List, add, or update shared Skills (via npx skills)
  project <name>     Create/open a project in projects/<name> and launch OpenCode
  code [project]     Launch OpenCode TUI (or 'serve' for web mode)
  lab                Start & attach to the Multi-Disciplinary Engineering Lab container
  thermal            Run Thermal Guard interactively in this terminal
  backup             Create timestamped backup of configs, skills, and data
  restore <zip>      Restore from a backup archive
  update             Pull/rebuild containers and update Skills
"@
}

switch ($Command.ToLower()) {
    "start" {
        Ensure-Env
        # Verify Docker Engine is running before compose up
        docker info *> $null
        if ($LASTEXITCODE -ne 0) {
            $ddExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
            if (Test-Path $ddExe) {
                Write-Host "[aihub] Docker Engine not running. Launching Docker Desktop..." -ForegroundColor Yellow
                Start-Process $ddExe
                $ready = $false
                for ($i = 0; $i -lt 30; $i++) {
                    Start-Sleep -Seconds 2
                    docker info *> $null
                    if ($LASTEXITCODE -eq 0) { $ready = $true; break }
                }
                if (-not $ready) {
                    Write-Host "[aihub] Docker Desktop is still starting. Wait until it says 'Engine running', then run 'aihub start' again." -ForegroundColor Red
                    exit 1
                }
            } else {
                Write-Host "[aihub] Docker Engine is not running. Start Docker Desktop first." -ForegroundColor Red
                exit 1
            }
        }
        Push-Location $HubRoot
        try {
            docker compose up -d --build
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[aihub] docker compose up failed. Check Docker Desktop status and errors above." -ForegroundColor Red
                exit $LASTEXITCODE
            }
            $tgScript = Join-Path $PSScriptRoot "thermal-guard.ps1"
            Start-Process powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$tgScript`""
            Write-Host "[aihub] Dashboard: http://127.0.0.1:8090 | Proxy: http://127.0.0.1:8082" -ForegroundColor Green
            Write-Host "[aihub] Thermal Guard started in background." -ForegroundColor Green
        } finally { Pop-Location }
    }
    "stop" {
        Push-Location $HubRoot
        try {
            docker compose --profile lab down
            Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
                Where-Object { $_.CommandLine -like "*thermal-guard.ps1*" } |
                ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
            Write-Host "[aihub] All AI-DEV-HUB services stopped." -ForegroundColor Yellow
        } finally { Pop-Location }
    }
    "status" {
        Push-Location $HubRoot
        try {
            docker compose ps
            Write-Host "`n--- Provider Proxy Health ---" -ForegroundColor Cyan
            try { Invoke-RestMethod http://127.0.0.1:8082/health | ConvertTo-Json -Compress } catch { Write-Host "Offline" -ForegroundColor Red }
            Write-Host "`n--- Local Ollama ---" -ForegroundColor Cyan
            try { Invoke-RestMethod http://127.0.0.1:11434/api/tags | ConvertTo-Json -Depth 2 } catch { Write-Host "Offline" -ForegroundColor Yellow }
        } finally { Pop-Location }
    }
    "logs" {
        Push-Location $HubRoot
        try {
            if ($ArgsRest -and $ArgsRest[0] -eq "fallback") {
                $f = Join-Path $HubRoot "data\logs\fallback.jsonl"
                if (Test-Path $f) { Get-Content $f -Tail 40 -Wait } else { Write-Host "No fallback logs yet." }
            } elseif ($ArgsRest) {
                docker compose logs -f $ArgsRest[0]
            } else {
                docker compose logs -f --tail=50
            }
        } finally { Pop-Location }
    }
    "providers" {
        try {
            $res = Invoke-RestMethod http://127.0.0.1:8082/api/providers/status
            Write-Host "Fallback Order: $($res.fallback_order -join ' -> ')" -ForegroundColor Cyan
            $res.providers | Select-Object id, name, type, free_tier, configured, key_masked, default_model | Format-Table -AutoSize
        } catch {
            Write-Host "[aihub] Provider proxy is not running. Run 'aihub start' first." -ForegroundColor Red
        }
    }
    "models" {
        try {
            $res = Invoke-RestMethod http://127.0.0.1:8082/v1/models
            $res.data | Select-Object id, owned_by | Format-Table -AutoSize
        } catch {
            Write-Host "[aihub] Proxy offline. Showing providers.json:" -ForegroundColor Yellow
            Get-Content (Join-Path $HubRoot "providers\config\providers.json")
        }
    }
    "skills" {
        $sub = if ($ArgsRest) { $ArgsRest[0] } else { "list" }
        $sharedSkills = Join-Path $HubRoot "skills\shared"
        if ($sub -eq "list") {
            Get-ChildItem -Path (Join-Path $HubRoot "skills") -Filter "SKILL.md" -Recurse |
                ForEach-Object { $_.Directory.Name + " -> " + $_.FullName }
        } elseif ($sub -eq "update") {
            npx skills update
        } elseif ($sub -eq "add" -and $ArgsRest.Count -ge 2) {
            npx skills add $ArgsRest[1] -a opencode
        } else {
            Write-Host "Usage: aihub skills [list | update | add <repo>]"
        }
    }
    "project" {
        if (-not $ArgsRest) {
            Write-Host "Available projects:" -ForegroundColor Cyan
            Get-ChildItem -Path (Join-Path $HubRoot "projects") -Directory | Select-Object -ExpandProperty Name
            return
        }
        $pName = $ArgsRest[0]
        $pDir = Join-Path $HubRoot "projects\$pName"
        if (-not (Test-Path $pDir)) {
            New-Item -ItemType Directory -Path $pDir -Force | Out-Null
            Copy-Item (Join-Path $HubRoot "opencode\config\opencode.json") (Join-Path $pDir "opencode.json")
            Write-Host "[aihub] Created project at $pDir" -ForegroundColor Green
        }
        Push-Location $pDir
        try {
            if (Get-Command opencode -ErrorAction SilentlyContinue) {
                opencode
            } else {
                Write-Host "[aihub] OpenCode CLI not installed yet. Run scripts\install.ps1 or open $pDir in your terminal." -ForegroundColor Yellow
            }
        } finally { Pop-Location }
    }
    "code" {
        if ($ArgsRest -and $ArgsRest[0] -eq "serve") {
            opencode serve --port 4096
        } else {
            opencode
        }
    }
    "lab" {
        Push-Location $HubRoot
        try {
            docker compose --profile lab up -d engineering-lab
            docker exec -it aihub-engineering-lab bash
        } finally { Pop-Location }
    }
    "thermal" {
        & (Join-Path $PSScriptRoot "thermal-guard.ps1")
    }
    "backup" {
        & (Join-Path $PSScriptRoot "backup.ps1")
    }
    "restore" {
        if (-not $ArgsRest) { Write-Host "Usage: aihub restore <backup.zip>"; return }
        & (Join-Path $PSScriptRoot "restore.ps1") -ArchivePath $ArgsRest[0]
    }
    "update" {
        Push-Location $HubRoot
        try {
            docker compose pull
            docker compose up -d --build
            Write-Host "[aihub] Containers updated." -ForegroundColor Green
        } finally { Pop-Location }
    }
    default { Show-Help }
}
