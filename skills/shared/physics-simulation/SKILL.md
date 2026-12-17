---
name: physics-simulation
description: Rigid-body mechanics, robotics, and circuit physics simulations using PyBullet, MuJoCo, SciPy, and ngspice.
---

# Physics & Engineering Simulation Skill

Use this skill to test mechanical designs, kinematics, dynamics, or electrical circuits before building hardware.

## Supported Engines (100% Free & Open-Source)
1. **Rigid-Body & Robotics**: **PyBullet** (or **MuJoCo**) in Python — load `.urdf` or `.stl` exported from CadQuery to test gravity, collisions, joints, and torque.
2. **Numerical / Control Systems**: **NumPy / SciPy** for ODEs, PID tuning, and frequency response.
3. **Circuit Physics**: **ngspice / PySpice** for transient, AC, and DC circuit verification.

## Workflow
- Keep simulation scripts inside `<project>/sim/` and output plots/CSV metrics to `<project>/sim/results/`.
- Run simulations in headless mode inside `engineering-lab` to avoid GUI dependencies and respect the 2 GB container memory limit.
