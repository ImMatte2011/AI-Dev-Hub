# AI-DEV-HUB

Personal, 100% free-first, multi-disciplinary AI Development Hub for **Windows 11 (16 GB RAM, integrated graphics)**.

## Architecture
- **Provider Fallback Proxy (`providers/fallback_proxy.py`, port `8082`)**: OpenAI-compatible router prioritizing **free online APIs** (Groq -> NVIDIA NIM -> OpenRouter `:free` -> Google AI Studio / Gemini) with automatic fallback to **local Ollama** (`qwen2.5-coder:3b`) when rate-limited or offline. Paid models are **disabled by default** and never used silently.
- **Web Control Center (`dashboard/`, port `8090`)**: Localhost-only browser UI for service health, provider testing, models, skills, projects, fallback logs, and Thermal Guard controls.
- **Coding Agent (`OpenCode` + optional `Alishahryar1/free-claude-code`)**: Terminal TUI (`opencode`) and optional Web Server (`opencode serve --port 4096`), pre-configured in `opencode/config/opencode.json`.
- **PC Thermal Guard (`scripts/thermal-guard.ps1`)**: Monitors Windows CPU temperature/load and pops up an interactive alert asking whether to **Throttle** heavy processes, **Stop All** containers, or **Snooze** alerts.
- **Multi-Disciplinary Engineering Lab (`toolkits/engineering-lab`, on-demand `lab` profile)**: Isolated 2 GB RAM container with CadQuery, OpenSCAD, `ezdxf`, PyBullet, `ngspice`, PySpice, and PlatformIO.

### Storage & Project Isolation
- **Projects live OUTSIDE Docker** in `projects/` and are explicitly bind-mounted into containers when needed. They are never lost when containers are rebuilt, and you can open them simultaneously with VS Code, FreeCAD, KiCad, or Blender on Windows.
- Everything is installed on `C:\` (internal SSD) for fast Docker/WSL2 I/O.

## Quick Start
1. Run the prerequisite installer (installs Git, Ollama, OpenCode, clones `free-claude-code`, registers `aihub` in PowerShell, and pulls `qwen2.5-coder:3b`):
   ```powershell
   .\scripts\install.ps1
   ```
2. Copy `.env.example` to `.env` (done automatically by `install.ps1` or `aihub start`) and add your **free** API keys (Groq, NVIDIA NIM, OpenRouter, Gemini).
3. Start the hub:
   ```powershell
   aihub start
   ```
4. Open the Web Control Center: **http://127.0.0.1:8090**

## Terminal Commands (`aihub`)
| Command | Action |
|---|---|
| `aihub start` | Start `provider-proxy`, `dashboard`, and Thermal Guard |
| `aihub stop` | Stop all containers (including `lab`) and Thermal Guard |
| `aihub status` | Show container status, proxy health, and Ollama models |
| `aihub providers` | List configured free providers, masked keys, and fallback order |
| `aihub models` | List available online free + local models |
| `aihub project <name>` | Create/open `projects/<name>` and launch OpenCode |
| `aihub code [serve]` | Launch OpenCode TUI (or Web Server on `:4096`) |
| `aihub lab` | Start & attach to the 3D/2D/Physics/Electronics lab container |
| `aihub skills [list\|update\|add <repo>]` | Manage shared Skills via `vercel-labs/skills` |
| `aihub logs [service\|fallback]` | Tail Docker logs or `fallback.jsonl` |
| `aihub backup` / `aihub restore <zip>` | Backup or restore configs, skills, and logs |
| `aihub update` | Rebuild containers and pull updates |

## Honest Performance & Security Notes
- **Local Models on 16 GB RAM + iGPU**: `qwen2.5-coder:3b` (~2 GB) runs comfortably on CPU as an emergency offline fallback, though slower and less capable than 32B/70B cloud models. Keep free online providers as primary.
- **Security**: All services bind strictly to `127.0.0.1`, `.env` is excluded from Git, no full API keys are ever logged or displayed, and OpenRouter models without `:free` are blocked by policy.
