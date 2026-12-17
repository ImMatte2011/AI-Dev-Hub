---
name: electronics-hardware
description: Electronics schematic/PCB automation (KiCad CLI), circuit simulation (ngspice), and embedded firmware (PlatformIO / Arduino CLI).
---

# Electronics & Hardware Integration Skill

Use this skill for PCB design, microcontroller firmware (ESP32, STM32, Arduino, RP2040), and hardware-software co-design.

## Toolchain
1. **Firmware**: Use **PlatformIO** (`pio run`, `pio test`) inside `engineering-lab` or locally on Windows for reproducible builds without IDE lock-in.
2. **Circuit Simulation**: Verify analog/power stages with **ngspice** before PCB layout.
3. **PCB / Schematics**: Use **KiCad** on Windows + `kicad-cli` for automated ERC/DRC checks, Gerber export, and BOM generation.
4. **Co-Design**: Export PCB 3D STEP/bounding-box dimensions to the `cad-3d-2d` workflow to design matching enclosures with exact mounting holes.
