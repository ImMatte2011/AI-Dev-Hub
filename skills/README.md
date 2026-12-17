# Shared Skills Directory

Skills are stored separately from AI models so switching providers or models never requires reinstalling Skills.

## Included Multi-Disciplinary Skills (`skills/shared/`)
| Skill | Location | Purpose |
|---|---|---|
| `cad-3d-2d` | `skills/shared/cad-3d-2d/SKILL.md` | Parametric 3D/2D CAD (CadQuery, OpenSCAD, ezdxf, FreeCAD, Blender MCP) |
| `physics-simulation` | `skills/shared/physics-simulation/SKILL.md` | Rigid-body, robotics, and circuit physics (PyBullet, SciPy, ngspice) |
| `electronics-hardware` | `skills/shared/electronics-hardware/SKILL.md` | Firmware & PCB workflows (PlatformIO, KiCad CLI, ngspice) |
| `fullstack-code-quality` | `skills/shared/fullstack-code-quality/SKILL.md` | Software architecture, security, Git, and testing standards |

## Adding Vercel & Anthropic Skills (`vercel-labs/skills`)
Run `npx skills` (no global install needed) targeting OpenCode:
```powershell
npx skills find
npx skills add vercel-labs/agent-skills --skill web-design-guidelines -a opencode
npx skills add anthropics/skills --skill frontend-design -a opencode
npx skills list
npx skills update
```
