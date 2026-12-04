# Tiny Tapeout VGA Multiplayer Maze Game

A hardware-accelerated 640×480 @ 60 Hz VGA maze racing game designed for a single **1×1 SKY130 Tiny Tapeout tile** ($161.0~\mu\text{m} \times 111.52~\mu\text{m}$), developed for the University of Cambridge **5B2 Integrated Electronic Devices** coursework.

Two chips can be linked over a lightweight unidirectional **SPI** interface to race head-to-head in a shared maze, with each chip handling its own movement and wall collision locally while streaming player coordinates to the opposing chip for rendering.

---

## Features

* **640×480 @ 60 Hz VGA Output:** 6-bit RGB (`RGB222`) rendering of a 20×15 tile maze, player sprite with directional nose indicator, trophy objective, and score bar.
* **Tank-Style Controls:** Smooth 64-step rotation using a quarter-wave pre-scaled sine/cosine lookup table with zero hardware multipliers.
* **Wall-Sliding Collision:** Independent X and Y axis collision checks allow the player to slide smoothly along walls at an angle.
* **Inter-Chip Multiplayer (SPI):** Unidirectional SPI TX/RX (`spi_tx.v`, `spi_rx.v`) exchanges compact 16-bit coordinate packets between chips during each VGA frame.
* **Clean Physical Sign-Off:** Fits within a single 1×1 tile at **86.89% core utilisation** with **0 DRC, 0 LVS, and 0 Antenna violations** across all PVT corners.

---

## Controls & Pinout

### Inputs (`ui_in`)

| Pin | Function | Emulator / Keyboard Mapping |
| :--- | :--- | :--- |
| `ui_in[0]` | Turn left (anti-clockwise) | Left Arrow, `A`, or `1` |
| `ui_in[1]` | Turn right (clockwise) | Right Arrow, `D`, or `2` |
| `ui_in[2]` | Drive forward | Up Arrow, `W`, or `3` |
| `ui_in[3]` | Drive backward | Down Arrow, `S`, or `4` |
| `ui_in[7:4]` | Unused | — |

### Outputs (`uo_out` — Tiny Tapeout VGA PMOD)

| Pin | Signal |
| :--- | :--- |
| `uo_out[0]` / `uo_out[4]` | `R[1]` / `R[0]` |
| `uo_out[1]` / `uo_out[5]` | `G[1]` / `G[0]` |
| `uo_out[2]` / `uo_out[6]` | `B[1]` / `B[0]` |
| `uo_out[3]` | `vsync` |
| `uo_out[7]` | `hsync` |

### Bidirectional I/O (`uio`)

Used for unidirectional inter-chip **SPI TX / RX** lines to share Player 2 coordinates between two connected chips (or looped back with swapped coordinates for single-chip multiplayer verification).

---

## Hardware Architecture & Optimisations

Fitting a VGA controller, tank-control trigonometry, maze ROM, collision detection, and SPI multiplayer into $16,493.3~\mu\text{m}^2$ of core area required several RTL-level ASIC optimisations:

1. **Multiplier-Free Trigonometry:** Replaced an 8-bit 65-entry sine LUT + 18-bit hardware multiplier (`facing * PLAYER_STEP`) and rounding shifter with a pre-scaled 17-entry, signed 4-bit quarter-wave lookup table. This eliminated the critical partial-product adder tree, cutting combinational area and clearing setup violations.
2. **Collision ROM Reduction:** Simplified 4-corner, 4-direction bounding-box collision (which synthesized 17 copies of the maze combinational logic) down to a directional player-centre check, reducing maze ROM instantiations to 3 (X-check, Y-check, and VGA renderer).
3. **Bit-Slicing & Boolean Simplification:** Replaced multi-bit maze-wrap comparators with direct LSB indexing (`wire current_maze = score[0]`) and removed dead template logic (LFSR, miss timer).
4. **Compact Multiplayer Protocol:** Chose unidirectional SPI over I2C/UART to minimise state-machine and baud-rate generator overhead, and compressed Player 2's transmitted state to 16 bits (omitting Player 2's nose/heading rendering).

---

## Final Sign-Off Metrics (SKY130)

| Metric | Final Multiplayer Build |
| :--- | :--- |
| **Die / Core Area** | $17,954.7~\mu\text{m}^2$ / $16,493.3~\mu\text{m}^2$ |
| **Core Utilisation (Stdcell)** | **86.89%** |
| **Standard Cell Count** | 1,623 (1,011 multi-input comb., 131 flip-flops) |
| **Worst Setup Slack (`max_ss_100C_1v60`)** | **+1.251 ns** (0 violations across all corners) |
| **Worst Hold Slack (`min_ff_n40C_1v95`)** | **+0.133 ns** (0 violations across all corners) |
| **Total Power (`nom_tt_025C_1v80`)** | $620.13~\mu\text{W}$ (vectorless estimate) |
| **Worst IR Drop (`VPWR` / `VGND`)** | $59.7~\mu\text{V}$ / $64.4~\mu\text{V}$ (0 grid violations) |
| **Routed Wirelength / Vias** | $53,614~\mu\text{m}$ / 12,074 vias |
| **Sign-Off (Magic DRC / LVS / Antenna)** | **0 / 0 / 0 (Clean)** |

---

## Verification

* **RTL Testbench (`testbench.txt`):** Verifies reset behaviour, forward/backward movement, clockwise/anti-clockwise rotation, trophy capture, and maze progression.
* **VGA Emulator:** Interactive playtesting in Vulkos at 60 fps to validate movement speed, turn rate, and wall-sliding feel.
* **SPI Loopback Test:** Coordinates from `spi_tx` are swapped and routed directly back into `spi_rx` to verify end-to-end multiplayer packet framing and Player 2 rendering on a single chip.

---

## Repository Branches

The iterative PPA optimisation study documented in the project logbook is preserved across the following branches:

* `Prototype_Un-optimised` — Baseline single-player prototype (79.4% util, `-0.795 ns` setup slack).
* `Prototype_Collision-Optimisation` — Player-centre collision optimisation (76.1% util).
* `Prototype_Trig-Optimization` — Pre-scaled 4-bit quarter-wave sine LUT (62.3% util).
* `Prototype_Both-Optimisations` — Combined single-player optimisations (57.2% util, `+2.431 ns` setup slack).
* `main` — Final SPI multiplayer implementation (86.89% util, `+1.251 ns` setup slack, DRC/LVS clean).


(entirely AI generated readme!!!)
