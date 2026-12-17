---
name: fullstack-code-quality
description: Clean architecture, security hygiene, testing, and Git workflow standards for software projects.
---

# Full-Stack & Software Architecture Skill

- Keep secrets in `.env` (never committed); provide `.env.example`.
- Isolate each project in its own directory under `projects/<name>` with its own Git repo and `AGENTS.md`.
- Write modular, testable functions; verify changes by running actual unit/integration tests before reporting success.
- Prefer existing open-source libraries over custom reimplementations.
