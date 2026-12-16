---
title: The Way of the Exploding Fist
subtitle: macOS Native Edition, version 0.5
cover: ../03_combat_c64_flying_kick.png
cover_alt: Flying jump kick in the Dojo Courtyard (C64 palette)
palette: 2B1D52 6C5EB5 EEEBF8
---

A native macOS recreation of Melbourne House's 1985 martial arts classic **The Way of the Exploding Fist** — built in pure Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics, with zero external dependencies.

Enter the tournament as a Novice black belt across four traditional East Asian arenas, master all 18 classic moves, score decisive Yin-Yang *ippon* and *waza-ari* strikes, survive the Charging Bull bonus round, and ascend to 10th Dan to the tune of Neil Brennan's *Dance of the Yao People*.

# Background

## The 1985 Classic & Disassembly Fidelity

Released in 1985 by Melbourne House and developed by Beam Software, **The Way of the Exploding Fist** was the UK's best-selling home computer game of 1985 and winner of the Golden Joystick Game of the Year award. Replacing arbitrary health bars with *shobu nihon kumite* tournament scoring, realistic karate stances, tactical sweeps, and the unforgettable Charging Bull bonus stage, it defined 8-bit martial arts gaming.

This **Milestone 1** (v0.5) edition reproduces the deterministic 50 Hz PAL engine, animation step scripts, hit-zone offset tables, skill-scaled AI, judge decisions, bull reach table, and *Dance of the Yao People* music scores directly from open-source Z80 (`pobtastic/wayoftheexplodingfist`) and 6502 (`henols/c64_games`) disassemblies.

\pagebreak

# Gallery

| ![Title Screen (C64)](../00_title_c64.png) | ![Hall of Masters](../01_high_scores.png) | ![Controls Reference](../02_controls.png) |
|---|---|---|

| ![Flying Kick (C64)](../03_combat_c64_flying_kick.png) | ![ZX Spectrum Palette](../04_combat_spectrum.png) | ![Charging Bull Bonus](../05_bull_bonus.png) |
|---|---|---|

# Getting Started

## Installing

1. Download **ExplodingFist-v0.5-macOS-arm64.dmg** (or the **.zip**) from the GitHub Releases page.
2. Open the `.dmg` and drag **Exploding Fist** onto **Applications**.
3. The app is ad-hoc signed rather than notarised. On first launch, **right-click Exploding Fist and choose Open**, then confirm in **System Settings › Privacy & Security**.

Exploding Fist requires macOS 14 (Sonoma) or later on an Apple Silicon Mac.

## Display & BBC Function-Key Strip

The window maintains a strict 4:3 picture above the clickable **12-key crimson BBC function-key strip** (`1024 × 832` locked aspect ratio, black-letterboxed in full screen). Active toggles light up in blue; unavailable keys dim automatically.

- **Classic C64 & ZX Spectrum Palettes**: Press `F9` at any time to switch between authentic C64 pastel colors and high-contrast ZX Spectrum colors.
- **Instant Nearest-Neighbor Scaling**: All `320 × 200` pixels stay razor-sharp at any window size.

# Tournament Rules & Progression

## Shobu Nihon Kumite Scoring

- **Half Point (Waza-ari)**: Solid but glancing/distant contact awards a half Yin-Yang symbol and half the move's point value.
- **Full Point (Ippon)**: Clean contact within full reach knocks the opponent down immediately, awarding a full Yin-Yang symbol and full points (up to `1000` for a Flying Jump Kick or Back Kick).
- **Winning a Bout**: First fighter to reach **2 Full Yin-Yang points** (4 half points) wins the bout and receives a `+100` pts/sec time bonus for any remaining seconds on the 30-second clock.
- **Time-Up Decision**: If the 30-second clock expires, the seated grey-robed judge raises the White or Red flag for the higher scorer.

## Ranks & The Charging Bull

1. **Novice to 10th Dan**: Win **two bouts** in a stage to earn promotion and advance to the next arena (*Dojo Courtyard*, *Pagoda Bridge*, *Mount Fuji Vista*, *Great Buddha Temple*).
2. **Charging Bull Bonus Round**: After clearing **Great Buddha Temple** (`3rd Dan`, `7th Dan`, and every fourth clear thereafter), face the Charging Bull alone. Crouch (`Down`), wait for the exact strike distance, and press `Down + Forward` to land a **Crouch Low Punch** for `+3000` points — or vault cleanly past with a Somersault for `+500` points.

# Controls

## Function Keys (`F1`–`F12`)

| Key | Button | Action |
|---|---|---|
| `F1` | PLAY / RESUME | Start 1P or 2P bout, or resume from pause |
| `F2` | PAUSE | Pause / resume active bout |
| `F3` | SOUND | Toggle 1985 combat sound effects (`ON` / `OFF`) |
| `F4` | MUSIC | Toggle *Dance of the Yao People* soundtrack (`ON` / `OFF`) |
| `F5` | SCORES | View Hall of Masters Top-10 High Scores |
| `F6` | CONTROLS | View the 18-Move Guide and controller prompt reference |
| `F7` | PLAYERS | Toggle `1P CAREER` vs. `2P VERSUS` on Title screen |
| `F8` | CONTROL | Cycle `KEYS` / `JOY` / `2P PAD` |
| `F9` | PALETTE | Switch `C64` pastel vs. `SPECTRUM` palette |
| `F10` | FULL SCRN | Toggle macOS Full Screen (`Ctrl+Cmd+F`) |
| `F11` | TITLE | Return to Title / Attract Demo |
| `F12` | REMASTER | Reserved for Milestone 2 (`v1.0` Next-Gen Remaster) |

\pagebreak

## Keyboard & Controllers (All 18 Classic Moves)

- **1P Keyboard**: `Arrows` or `WASD` to move/jump/crouch, `Space` / `F` / `Left Shift` for Fire, `E` for quick About-Face.
- **2P Versus Keyboard**: Player 1 uses `WASD` + `Q E Z C` + `Space`/`F`/`Left Shift`; Player 2 uses `Arrows` or `IJKL` + `Return`, Slash (`/`), or `Right Shift`.
- **Xbox & DualSense**: Connect via Bluetooth or USB and switch `F8` to `JOY` (1P) or `2P PAD` (2P). Left stick or D-pad controls 8-way moves with clean diagonal hysteresis; `A`/`Cross`, `X`/`Square`, or `RB`/`R1` acts as Fire; `Y`/`Triangle` or `LB`/`L1` performs an instant About-Face in stance.

| Direction | Without Fire | With Fire Held |
|---|---|---|
| `Up` | Jump Straight Up | Flying Jump Kick (`1000` pts) |
| `Up + Forward` | High Punch (`800` pts) | High Kick (`800` pts) |
| `Forward` | Walk Forward | Mid Kick (`200` pts) |
| `Down + Forward` | Stepping Punch / Crouch Low Punch | Short Jab Kick (`200` pts) |
| `Down` | Crouch | Forward Foot Sweep (`400` pts) |
| `Down + Back` | Backward Somersault | Backwards Foot Sweep (`800` pts) |
| `Back` | Walk Back / Auto-Block | About Turn -> Back Kick (`1000` pts; release early to spin 180°) |
| `Up + Back` | Forward Somersault | Roundhouse Kick Behind (`800` pts) |
