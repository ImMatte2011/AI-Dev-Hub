"""AI-DEV-HUB Free Provider Fallback Proxy.

Routes OpenAI-compatible /v1/chat/completions requests across configured free
online providers (Groq, NVIDIA NIM, OpenRouter :free, Gemini) and falls back to
local Ollama when online providers are rate-limited or unavailable.
Never silently routes to paid models.
"""

from __future__ import annotations

import json
import os
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import httpx
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse, StreamingResponse

CONFIG_PATH = Path(os.getenv("PROVIDERS_CONFIG_PATH", "/app/config/providers.json"))
LOG_DIR = Path(os.getenv("PROXY_LOG_DIR", "/app/logs"))
FALLBACK_LOG = LOG_DIR / "fallback.jsonl"

RETRYABLE_STATUS_CODES = {408, 409, 425, 429, 500, 502, 503, 504}

app = FastAPI(title="AI-DEV-HUB Free Provider Proxy", version="1.0.0")

# Tracks currently active provider/model for dashboard visibility
RUNTIME_STATE: dict[str, Any] = {
    "active_provider": None,
    "active_model": None,
    "last_fallback_at": None,
    "manual_override_provider": None,
    "total_requests": 0,
    "total_fallbacks": 0,
}


def load_config() -> dict[str, Any]:
    """Load provider configuration from providers.json."""
    if not CONFIG_PATH.exists():
        return {"policy": {}, "fallback_order": ["ollama"], "providers": {}}
    return json.loads(CONFIG_PATH.read_text(encoding="utf-8"))


def mask_key(value: str | None) -> str | None:
    """Return a masked representation of an API key, never the full secret."""
    if not value:
        return None
    stripped = value.strip()
    if len(stripped) <= 4:
        return "****"
    return f"***{stripped[-4:]}"


def get_provider_base_url(pid: str, pdata: dict[str, Any]) -> str:
    """Resolve base URL from config or environment variable."""
    env_var = pdata.get("base_url_env")
    if env_var:
        base = os.getenv(env_var, "").strip()
        if base:
            return f"{base.rstrip('/')}/v1" if not base.rstrip("/").endswith("/v1") else base.rstrip("/")
    if pid == "ollama":
        base = os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434").rstrip("/")
        return f"{base}/v1" if not base.endswith("/v1") else base
    return str(pdata.get("base_url", "")).rstrip("/")


def get_provider_api_key(pdata: dict[str, Any]) -> str | None:
    """Read provider API key from environment variables."""
    env_name = pdata.get("enabled_by_env")
    if not env_name:
        return "ollama"
    val = os.getenv(env_name, "").strip()
    return val if val else None


def get_fallback_order(cfg: dict[str, Any]) -> list[str]:
    """Return ordered list of provider IDs from env override or config."""
    env_order = os.getenv("AIHUB_FALLBACK_ORDER", "").strip()
    if env_order:
        return [p.strip() for p in env_order.split(",") if p.strip()]
    return cfg.get("fallback_order", ["ollama"])


def log_event(event: dict[str, Any]) -> None:
    """Append a structured JSONL event without exposing secrets."""
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    record = {"ts": datetime.now(timezone.utc).isoformat(), **event}
    with FALLBACK_LOG.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False) + "\n")


def validate_free_model(pid: str, model: str, policy: dict[str, Any]) -> None:
    """Enforce free-only policy (e.g. OpenRouter models must end with :free)."""
    if pid == "openrouter_free" and policy.get("enforce_openrouter_free_suffix", True):
        if not model.endswith(":free"):
            raise HTTPException(
                status_code=403,
                detail=f"Blocked non-free OpenRouter model '{model}'. Only ':free' models are permitted.",
            )


def build_candidate_chain(cfg: dict[str, Any], requested_model: str | None) -> list[tuple[str, str]]:
    """Build ordered (provider_id, model_id) candidates for a request."""
    providers = cfg.get("providers", {})
    manual = RUNTIME_STATE.get("manual_override_provider")

    # Explicit provider/model syntax: e.g. "groq/llama-3.3-70b-versatile" or "ollama/qwen2.5-coder:3b"
    if requested_model and "/" in requested_model:
        prefix, rest = requested_model.split("/", 1)
        if prefix in providers:
            if get_provider_api_key(providers[prefix]):
                return [(prefix, rest)]

    order = get_fallback_order(cfg)
    if manual and manual in providers:
        order = [manual] + [p for p in order if p != manual]

    chain: list[tuple[str, str]] = []
    for pid in order:
        pdata = providers.get(pid)
        if not pdata:
            continue
        if pdata.get("requires_billing", False) and not cfg.get("policy", {}).get("allow_paid_by_default", False):
            continue
        if not get_provider_api_key(pdata):
            continue
        default_model = os.getenv("OLLAMA_DEFAULT_MODEL") if pid == "ollama" else None
        model_id = default_model or pdata.get("default_model", "")
        if model_id:
            chain.append((pid, model_id))
    return chain


@app.get("/health")
async def health() -> dict[str, Any]:
    """Health check endpoint."""
    return {
        "status": "ok",
        "active_provider": RUNTIME_STATE["active_provider"],
        "active_model": RUNTIME_STATE["active_model"],
        "total_requests": RUNTIME_STATE["total_requests"],
        "total_fallbacks": RUNTIME_STATE["total_fallbacks"],
    }


@app.get("/api/providers/status")
async def providers_status() -> dict[str, Any]:
    """Return configured providers, masked key status, and fallback order."""
    cfg = load_config()
    providers = cfg.get("providers", {})
    result = []
    for pid, pdata in providers.items():
        env_name = pdata.get("enabled_by_env")
        raw_key = os.getenv(env_name, "").strip() if env_name else None
        configured = True if pid == "ollama" else bool(raw_key)
        result.append(
            {
                "id": pid,
                "name": pdata.get("name", pid),
                "type": pdata.get("type", "online"),
                "free_tier": pdata.get("free_tier", True),
                "requires_billing": pdata.get("requires_billing", False),
                "configured": configured,
                "key_env": env_name,
                "key_masked": mask_key(raw_key),
                "base_url": get_provider_base_url(pid, pdata),
                "default_model": pdata.get("default_model"),
                "models": pdata.get("models", []),
            }
        )
    return {
        "fallback_order": get_fallback_order(cfg),
        "runtime": RUNTIME_STATE,
        "providers": result,
    }


@app.post("/api/providers/select")
async def select_provider(payload: dict[str, Any]) -> dict[str, Any]:
    """Set or clear manual provider override."""
    pid = payload.get("provider_id")
    cfg = load_config()
    if pid and pid not in cfg.get("providers", {}):
        raise HTTPException(status_code=404, detail=f"Unknown provider: {pid}")
    RUNTIME_STATE["manual_override_provider"] = pid or None
    log_event({"event": "manual_provider_select", "provider": pid or "auto"})
    return {"manual_override_provider": RUNTIME_STATE["manual_override_provider"]}


@app.post("/api/providers/test/{pid}")
async def test_provider(pid: str) -> dict[str, Any]:
    """Verify connectivity to a provider's /models endpoint without leaking keys."""
    cfg = load_config()
    pdata = cfg.get("providers", {}).get(pid)
    if not pdata:
        raise HTTPException(status_code=404, detail=f"Unknown provider: {pid}")

    api_key = get_provider_api_key(pdata)
    if not api_key:
        return {"provider": pid, "ok": False, "error": f"Missing {pdata.get('enabled_by_env')}"}

    base_url = get_provider_base_url(pid, pdata)
    headers = {"Authorization": f"Bearer {api_key}"} if pid != "ollama" else {}
    t0 = time.perf_counter()
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.get(f"{base_url}/models", headers=headers)
        latency_ms = round((time.perf_counter() - t0) * 1000)
        return {
            "provider": pid,
            "ok": resp.status_code < 400,
            "status_code": resp.status_code,
            "latency_ms": latency_ms,
        }
    except Exception as exc:
        return {"provider": pid, "ok": False, "error": str(exc)}


@app.get("/v1/models")
async def list_models() -> dict[str, Any]:
    """OpenAI-compatible /v1/models listing free configured models + virtual auto router."""
    cfg = load_config()
    data = [
        {"id": "aihub-auto", "object": "model", "owned_by": "ai-dev-hub"},
    ]
    for pid, pdata in cfg.get("providers", {}).items():
        if not get_provider_api_key(pdata):
            continue
        for m in pdata.get("models", []):
            data.append({"id": f"{pid}/{m['id']}", "object": "model", "owned_by": pid})
    return {"object": "list", "data": data}


@app.post("/v1/chat/completions")
async def chat_completions(request: Request) -> Any:
    """OpenAI-compatible chat completions with automatic free-provider fallback."""
    body = await request.json()
    cfg = load_config()
    policy = cfg.get("policy", {})
    providers = cfg.get("providers", {})
    requested_model = body.get("model")
    stream = bool(body.get("stream", False))

    chain = build_candidate_chain(cfg, requested_model)
    if not chain:
        raise HTTPException(
            status_code=503,
            detail="No AI providers configured or available. Set at least one free API key in .env or start Ollama.",
        )

    RUNTIME_STATE["total_requests"] += 1
    errors: list[dict[str, Any]] = []

    for idx, (pid, model_id) in enumerate(chain):
        validate_free_model(pid, model_id, policy)
        pdata = providers[pid]
        base_url = get_provider_base_url(pid, pdata)
        api_key = get_provider_api_key(pdata)

        upstream_body = dict(body)
        upstream_body["model"] = model_id
        headers = {"Content-Type": "application/json"}
        if api_key and pid != "ollama":
            headers["Authorization"] = f"Bearer {api_key}"

        if idx > 0:
            RUNTIME_STATE["total_fallbacks"] += 1
            RUNTIME_STATE["last_fallback_at"] = datetime.now(timezone.utc).isoformat()
            log_event(
                {
                    "event": "fallback_attempt",
                    "from_errors": errors[-1] if errors else None,
                    "to_provider": pid,
                    "to_model": model_id,
                }
            )

        try:
            if stream:
                client = httpx.AsyncClient(timeout=120.0)
                req = client.build_request("POST", f"{base_url}/chat/completions", json=upstream_body, headers=headers)
                resp = await client.send(req, stream=True)
                if resp.status_code in RETRYABLE_STATUS_CODES or resp.status_code >= 400:
                    err_text = (await resp.aread()).decode("utf-8", errors="replace")[:300]
                    await resp.aclose()
                    await client.aclose()
                    err_info = {"provider": pid, "model": model_id, "status": resp.status_code, "detail": err_text}
                    errors.append(err_info)
                    log_event({"event": "provider_error", **err_info})
                    continue

                RUNTIME_STATE["active_provider"] = pid
                RUNTIME_STATE["active_model"] = model_id

                async def stream_gen():
                    try:
                        async for chunk in resp.aiter_bytes():
                            yield chunk
                    finally:
                        await resp.aclose()
                        await client.aclose()

                return StreamingResponse(
                    stream_gen(),
                    media_type="text/event-stream",
                    headers={"X-AIHUB-Provider": pid, "X-AIHUB-Model": model_id},
                )

            async with httpx.AsyncClient(timeout=120.0) as client:
                resp = await client.post(f"{base_url}/chat/completions", json=upstream_body, headers=headers)

            if resp.status_code in RETRYABLE_STATUS_CODES or resp.status_code >= 400:
                err_info = {
                    "provider": pid,
                    "model": model_id,
                    "status": resp.status_code,
                    "detail": resp.text[:300],
                }
                errors.append(err_info)
                log_event({"event": "provider_error", **err_info})
                continue

            RUNTIME_STATE["active_provider"] = pid
            RUNTIME_STATE["active_model"] = model_id
            payload = resp.json()
            return JSONResponse(
                content=payload,
                headers={"X-AIHUB-Provider": pid, "X-AIHUB-Model": model_id},
            )
        except Exception as exc:
            err_info = {"provider": pid, "model": model_id, "status": "connection_error", "detail": str(exc)[:300]}
            errors.append(err_info)
            log_event({"event": "provider_error", **err_info})
            continue

    raise HTTPException(status_code=502, detail={"message": "All configured providers failed", "errors": errors})
