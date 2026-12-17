"""AI-DEV-HUB Web Control Center Backend."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any

import httpx
from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

STATIC_DIR = Path(__file__).parent / "static"
DATA_DIR = Path(os.getenv("DASHBOARD_DATA_DIR", "/app/data"))
SKILLS_DIR = Path(os.getenv("DASHBOARD_SKILLS_DIR", "/app/skills"))
PROJECTS_DIR = Path(os.getenv("DASHBOARD_PROJECTS_DIR", "/app/projects"))

PROXY_URL = os.getenv("PROXY_BASE_URL", "http://127.0.0.1:8082").rstrip("/")
OLLAMA_URL = os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434").rstrip("/")
OPENCODE_URL = os.getenv("OPENCODE_BASE_URL", "http://127.0.0.1:4096").rstrip("/")

app = FastAPI(title="AI-DEV-HUB Control Center", version="1.0.0")
app.mount("/static", StaticFiles(directory=str(STATIC_DIR)), name="static")


async def probe_http(url: str, timeout: float = 2.0) -> dict[str, Any]:
    """Check if a local service responds."""
    try:
        async with httpx.AsyncClient(timeout=timeout) as client:
            resp = await client.get(url)
        return {"online": resp.status_code < 500, "status_code": resp.status_code}
    except Exception as exc:
        return {"online": False, "error": str(exc)[:120]}


@app.get("/")
async def index() -> FileResponse:
    """Serve dashboard UI."""
    return FileResponse(STATIC_DIR / "index.html")


@app.get("/api/health")
async def health() -> dict[str, str]:
    """Dashboard self-health endpoint."""
    return {"status": "ok"}


@app.get("/api/overview")
async def overview() -> dict[str, Any]:
    """Aggregate service health, proxy status, Ollama models, and thermal state."""
    proxy_health = await probe_http(f"{PROXY_URL}/health")
    ollama_health = await probe_http(f"{OLLAMA_URL}/api/tags")
    opencode_health = await probe_http(f"{OPENCODE_URL}/global/health")

    proxy_status: dict[str, Any] = {}
    if proxy_health["online"]:
        try:
            async with httpx.AsyncClient(timeout=3.0) as client:
                r = await client.get(f"{PROXY_URL}/api/providers/status")
                if r.status_code == 200:
                    proxy_status = r.json()
        except Exception:
            pass

    ollama_models: list[dict[str, Any]] = []
    if ollama_health["online"]:
        try:
            async with httpx.AsyncClient(timeout=3.0) as client:
                r = await client.get(f"{OLLAMA_URL}/api/tags")
                if r.status_code == 200:
                    ollama_models = r.json().get("models", [])
        except Exception:
            pass

    thermal_file = DATA_DIR / "thermal_state.json"
    thermal: dict[str, Any] = {"status": "not_running", "message": "Thermal Guard not active yet"}
    if thermal_file.exists():
        try:
            thermal = json.loads(thermal_file.read_text(encoding="utf-8"))
        except Exception:
            pass

    return {
        "services": {
            "provider_proxy": proxy_health,
            "ollama": ollama_health,
            "opencode_server": opencode_health,
        },
        "proxy": proxy_status,
        "ollama_models": ollama_models,
        "thermal": thermal,
        "settings": {
            "opencode_port": os.getenv("AIHUB_OPENCODE_PORT", "4096"),
            "proxy_port": os.getenv("AIHUB_PROXY_PORT", "8082"),
            "dashboard_port": os.getenv("AIHUB_DASHBOARD_PORT", "8090"),
            "warn_celsius": os.getenv("THERMAL_WARN_CELSIUS", "80"),
            "crit_celsius": os.getenv("THERMAL_CRIT_CELSIUS", "88"),
        },
    }


@app.post("/api/providers/test/{pid}")
async def proxy_test_provider(pid: str) -> dict[str, Any]:
    """Forward provider connectivity test to provider-proxy."""
    async with httpx.AsyncClient(timeout=12.0) as client:
        r = await client.post(f"{PROXY_URL}/api/providers/test/{pid}")
    if r.status_code >= 400:
        raise HTTPException(status_code=r.status_code, detail=r.text)
    return r.json()


@app.post("/api/providers/select")
async def proxy_select_provider(payload: dict[str, Any]) -> dict[str, Any]:
    """Forward manual provider selection to provider-proxy."""
    async with httpx.AsyncClient(timeout=5.0) as client:
        r = await client.post(f"{PROXY_URL}/api/providers/select", json=payload)
    if r.status_code >= 400:
        raise HTTPException(status_code=r.status_code, detail=r.text)
    return r.json()


@app.post("/api/thermal/action")
async def thermal_action(payload: dict[str, Any]) -> dict[str, Any]:
    """Record a requested thermal action (throttle, stop_all, snooze) for the host Thermal Guard."""
    action = payload.get("action")
    if action not in {"throttle", "stop_all", "snooze"}:
        raise HTTPException(status_code=400, detail="Invalid thermal action")
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    cmd_file = DATA_DIR / "thermal_command.json"
    cmd_file.write_text(json.dumps(payload), encoding="utf-8")
    return {"queued": True, "action": action}


@app.get("/api/projects")
async def list_projects() -> dict[str, Any]:
    """List projects stored outside Docker in projects/."""
    items = []
    if PROJECTS_DIR.exists():
        for entry in sorted(PROJECTS_DIR.iterdir()):
            if entry.is_dir() and not entry.name.startswith("."):
                items.append(
                    {
                        "name": entry.name,
                        "has_git": (entry / ".git").exists(),
                        "has_agents_md": (entry / "AGENTS.md").exists(),
                        "has_readme": (entry / "README.md").exists(),
                    }
                )
    return {"projects": items}


@app.get("/api/skills")
async def list_skills() -> dict[str, Any]:
    """List installed shared skills from skills/."""
    items = []
    if SKILLS_DIR.exists():
        for skill_md in sorted(SKILLS_DIR.rglob("SKILL.md")):
            rel = skill_md.relative_to(SKILLS_DIR)
            text = skill_md.read_text(encoding="utf-8", errors="replace")
            name = skill_md.parent.name
            desc = ""
            for line in text.splitlines():
                if line.lower().startswith("description:"):
                    desc = line.split(":", 1)[1].strip().strip('"').strip("'")
                    break
            items.append({"name": name, "path": str(rel).replace("\\", "/"), "description": desc})
    return {"skills": items}


@app.get("/api/logs")
async def get_logs() -> dict[str, Any]:
    """Return last 50 fallback/provider events."""
    log_file = DATA_DIR / "logs" / "fallback.jsonl"
    events: list[dict[str, Any]] = []
    if log_file.exists():
        lines = log_file.read_text(encoding="utf-8", errors="replace").splitlines()
        for line in lines[-50:]:
            try:
                events.append(json.loads(line))
            except Exception:
                pass
    events.reverse()
    return {"events": events}
