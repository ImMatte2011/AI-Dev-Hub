<#
.SYNOPSIS
    AI-DEV-HUB PC Thermal Guard for Windows 11.
    Monitors CPU temperature (ACPI thermal zones) and CPU load.
    Alerts the user via a native Windows dialog + Dashboard state when overheating,
    offering: Throttle Processes, Stop All AI Hub services, or Snooze.
#>
param(
    [int]$WarnCelsius = 80,
    [int]$CritCelsius = 88,
    [int]$CpuFallbackLoadPct = 90,
    [int]$IntervalSec = 15,
    [int]$DefaultSnoozeMin = 30
)

Add-Type -AssemblyName System.Windows.Forms
$HubRoot = Split-Path -Parent $PSScriptRoot
$DataDir = Join-Path $HubRoot "data"
$StateFile = Join-Path $DataDir "thermal_state.json"
$CmdFile = Join-Path $DataDir "thermal_command.json"
New-Item -ItemType Directory -Path $DataDir -Force | Out-Null

$SnoozeUntil = [DateTime]::MinValue

function Get-ThermalReading {
    $tempC = $null
    try {
        $zones = Get-CimInstance -Namespace "root/WMI" -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop
        $maxK = ($zones | Measure-Object -Property CurrentTemperature -Maximum).Maximum
        if ($maxK) {
            $tempC = [math]::Round(($maxK / 10.0) - 273.15, 1)
        }
    } catch {
        $tempC = $null
    }

    $cpuPct = 0
    try {
        $cpuPct = (Get-CimInstance Win32_Processor -ErrorAction Stop | Measure-Object -Property LoadPercentage -Average).Average
    } catch {
        $cpuPct = 0
    }
    return @{ temp_c = $tempC; cpu_pct = [math]::Round($cpuPct, 1) }
}

function Invoke-Throttle {
    Write-Host "[ThermalGuard] Throttling heavy AI processes..." -ForegroundColor Yellow
    # Stop local Ollama runner if active and pause engineering-lab container
    Get-Process -Name "ollama*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    docker pause aihub-engineering-lab 2>$null | Out-Null
}

function Invoke-StopAll {
    Write-Host "[ThermalGuard] Stopping all AI-DEV-HUB containers and Ollama..." -ForegroundColor Red
    Get-Process -Name "ollama*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Push-Location $HubRoot
    try { docker compose --profile lab down } finally { Pop-Location }
}

while ($true) {
    # Check if dashboard queued a manual thermal action
    if (Test-Path $CmdFile) {
        try {
            $cmd = Get-Content $CmdFile -Raw | ConvertFrom-Json
            Remove-Item $CmdFile -Force
            if ($cmd.action -eq "throttle") { Invoke-Throttle }
            elseif ($cmd.action -eq "stop_all") { Invoke-StopAll; break }
            elseif ($cmd.action -eq "snooze") {
                $mins = if ($cmd.snooze_minutes) { [int]$cmd.snooze_minutes } else { $DefaultSnoozeMin }
                $SnoozeUntil = (Get-Date).AddMinutes($mins)
            }
        } catch {}
    }

    $reading = Get-ThermalReading
    $temp = $reading.temp_c
    $cpu = $reading.cpu_pct

    $status = "ok"
    $msg = "System temperature normal"
    if ($null -ne $temp) {
        if ($temp -ge $CritCelsius) {
            $status = "critical"
            $msg = "PC temperature critical ($temp °C >= $CritCelsius °C)"
        } elseif ($temp -ge $WarnCelsius) {
            $status = "warning"
            $msg = "PC temperature high ($temp °C >= $WarnCelsius °C)"
        }
    } elseif ($cpu -ge $CpuFallbackLoadPct) {
        $status = "warning"
        $msg = "Thermal sensor unavailable; sustained CPU load high ($cpu%)"
    }

    $stateObj = @{
        ts = (Get-Date).ToString("o")
        status = $status
        temp_c = $temp
        cpu_pct = $cpu
        message = $msg
        snoozed = ((Get-Date) -lt $SnoozeUntil)
    }
    $stateObj | ConvertTo-Json | Set-Content -Path $StateFile -Encoding UTF8

    if (($status -eq "warning" -or $status -eq "critical") -and ((Get-Date) -ge $SnoozeUntil)) {
        $prompt = "$msg (CPU: $cpu%).`n`n" +
                  "YES = Diminuisci processi (ferma Ollama e metti in pausa il lab)`n" +
                  "NO = Chiudi tutto (ferma tutti i container AI-DEV-HUB)`n" +
                  "CANCEL = Ignora avvisi per $DefaultSnoozeMin minuti"
        $choice = [System.Windows.Forms.MessageBox]::Show(
            $prompt,
            "AI-DEV-HUB Thermal Guard",
            [System.Windows.Forms.MessageBoxButtons]::YesNoCancel,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        if ($choice -eq [System.Windows.Forms.DialogResult]::Yes) {
            Invoke-Throttle
            $SnoozeUntil = (Get-Date).AddMinutes(10)
        } elseif ($choice -eq [System.Windows.Forms.DialogResult]::No) {
            Invoke-StopAll
            break
        } else {
            $SnoozeUntil = (Get-Date).AddMinutes($DefaultSnoozeMin)
        }
    }

    Start-Sleep -Seconds $IntervalSec
}
