<#
.SYNOPSIS
    Interactive installer for AI-DEV-HUB prerequisites on Windows 11.
    Checks Git, Ollama, OpenCode, Free Claude Code, and registers the 'aihub' PowerShell function.
#>
$ErrorActionPreference = "Continue"
$HubRoot = Split-Path -Parent $PSScriptRoot

Write-Host "=== AI-DEV-HUB Installer ===" -ForegroundColor Cyan

# 1. Create .env if missing
if (-not (Test-Path (Join-Path $HubRoot ".env"))) {
    Copy-Item (Join-Path $HubRoot ".env.example") (Join-Path $HubRoot ".env")
    Write-Host "[ok] Created .env from .env.example" -ForegroundColor Green
}

# 2. Check Git
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "[missing] Git not found. Installing via winget..." -ForegroundColor Yellow
        winget install --id Git.Git -e --source winget
    } else {
        Write-Host "[missing] Git not found and winget unavailable. Install from https://git-scm.com/download/win" -ForegroundColor Red
    }
} else {
    Write-Host "[ok] Git already installed" -ForegroundColor Green
}

# 3. Check Ollama (native Windows recommended for 16GB RAM + iGPU)
function Find-OllamaExe {
    $cmd = Get-Command ollama -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Ollama\ollama.exe"),
        (Join-Path $env:ProgramFiles "Ollama\ollama.exe")
    )
    foreach ($p in $candidates) {
        if (Test-Path $p) { return $p }
    }
    return $null
}

$OllamaExe = Find-OllamaExe
if (-not $OllamaExe) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "[missing] Ollama not found. Installing via winget..." -ForegroundColor Yellow
        winget install --id Ollama.Ollama -e --source winget
    } else {
        Write-Host "[missing] Ollama not found and winget unavailable. Downloading OllamaSetup.exe..." -ForegroundColor Yellow
        $installer = Join-Path $env:TEMP "OllamaSetup.exe"
        Invoke-WebRequest -Uri "https://ollama.com/download/OllamaSetup.exe" -OutFile $installer
        Write-Host "[install] Running OllamaSetup.exe (silent)..." -ForegroundColor Cyan
        Start-Process -FilePath $installer -ArgumentList "/SILENT", "/NORESTART" -Wait
    }
    $OllamaExe = Find-OllamaExe
} else {
    Write-Host "[ok] Ollama already installed ($OllamaExe)" -ForegroundColor Green
}

if ($OllamaExe) {
    $ollamaDir = Split-Path -Parent $OllamaExe
    if ($env:PATH -notlike "*$ollamaDir*") { $env:PATH = "$ollamaDir;$env:PATH" }
}

# 4. Check OpenCode CLI
if (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
    Write-Host "[missing] OpenCode not found. Installing via npm..." -ForegroundColor Yellow
    npm install -g opencode-ai
} else {
    Write-Host "[ok] OpenCode already installed" -ForegroundColor Green
}

# 5. Optional: Clone Alishahryar1/free-claude-code for Claude Code compatibility
$FccDir = Join-Path $HubRoot "providers\free-claude-code"
if (-not (Test-Path $FccDir)) {
    if (Get-Command git -ErrorAction SilentlyContinue) {
        Write-Host "[setup] Cloning Alishahryar1/free-claude-code..." -ForegroundColor Cyan
        git clone https://github.com/Alishahryar1/free-claude-code.git $FccDir
    }
}

# 6. Register 'aihub' function in PowerShell $PROFILE (idempotent)
$ProfileDir = Split-Path -Parent $PROFILE
if (-not (Test-Path $ProfileDir)) { New-Item -ItemType Directory -Path $ProfileDir -Force | Out-Null }
if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Path $PROFILE -Force | Out-Null }

$AihubScript = Join-Path $HubRoot "scripts\aihub.ps1"
$ProfileMarker = "# AI-DEV-HUB CLI"
$CurrentProfile = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
if ($CurrentProfile -notlike "*$ProfileMarker*") {
    Add-Content -Path $PROFILE -Value "`n$ProfileMarker`nfunction aihub { & `"$AihubScript`" @args }`n"
    Write-Host "[ok] Registered 'aihub' command in $PROFILE (restart terminal to use)" -ForegroundColor Green
} else {
    Write-Host "[ok] 'aihub' already registered in PowerShell profile" -ForegroundColor Green
}

# 7. Pull lightweight local fallback model if Ollama is available
if ($OllamaExe) {
    Write-Host "[ollama] Pulling lightweight emergency fallback model qwen2.5-coder:3b (~2GB)..." -ForegroundColor Cyan
    & $OllamaExe pull qwen2.5-coder:3b
}

Write-Host "`nSetup complete! Next steps:" -ForegroundColor Green
Write-Host "  1. Edit .env and add at least one free API key (Groq, NVIDIA NIM, OpenRouter, or Gemini)."
Write-Host "  2. Run: aihub start"
Write-Host "  3. Open http://127.0.0.1:8090 in your browser."
