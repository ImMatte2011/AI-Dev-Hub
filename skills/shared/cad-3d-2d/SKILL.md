---
name: cad-3d-2d
description: Parametric 3D CAD and 2D technical drawing workflow using CadQuery, OpenSCAD, ezdxf, and optional Blender/FreeCAD integration.
---

# 3D & 2D CAD Engineering Skill

Use this skill when designing mechanical parts, enclosures, brackets, laser-cut 2D profiles, or 3D meshes.

## Preferred Open-Source Tools
1. **Parametric 3D (Code-First)**: Use **CadQuery** (`python`) or **OpenSCAD** (`.scad`) so every dimension is parameterized, version-controlled in Git, and reproducible.
   - Export manufacturing files: `.step` (CNC/CAD), `.stl` (3D printing), `.svg` / `.dxf` (2D laser/CNC).
2. **2D Technical Drawings**: Use `ezdxf` or `svgwrite` in Python for precise 2D layouts, panels, and DXF exports.
3. **Artistic / Rendering / Mesh**: Integrate **Blender** via `blender-mcp` when visual rendering or organic sculpting is needed.
4. **Desktop CAD**: Use **FreeCAD** on Windows for GUI inspection of generated `.step` files.

## Execution Rule
- Run CadQuery/ezdxf/OpenSCAD scripts inside `aihub-engineering-lab` (`docker compose --profile lab run --rm engineering-lab python ...`) so Windows stays clean.
- Always validate geometry (manifold check, bounding box dimensions in mm) before reporting completion.
