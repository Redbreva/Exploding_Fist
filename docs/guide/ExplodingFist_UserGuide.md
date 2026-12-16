---
title: The Way of the Exploding Fist
subtitle: macOS Native Edition, version 0.5
cover: ../00_zx_loading_screen.png
cover_alt: Authentic 1985 ZX Spectrum loading screen for The Way of the Exploding Fist
palette: 000000 00D7D7 F7F5E8
---

A native macOS recreation of Melbourne House's 1985 martial arts classic **The Way of the Exploding Fist** — built in pure Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics, with zero external dependencies.

Enter the tournament as a Novice black belt across four traditional East Asian arenas, master all 18 classic moves, score decisive Yin-Yang *ippon* and *waza-ari* strikes, survive the Charging Bull bonus round, and ascend to 10th Dan to the tune of Neil Brennan's *Dance of the Yao People*.

# Background

## The 1985 Classic & Disassembly Fidelity

Released in 1985 by Melbourne House and developed by Beam Software, **The Way of the Exploding Fist** was the UK's best-selling home computer game of 1985 and winner of the Golden Joystick Game of the Year award. Replacing arbitrary health bars with *shobu nihon kumite* tournament scoring, realistic karate stances, tactical sweeps, and the unforgettable Charging Bull bonus stage, it defined 8-bit martial arts gaming.

This **Milestone 1** (v0.5) edition reproduces the deterministic 50 Hz PAL engine, animation step scripts, hit-zone offset tables, skill-scaled AI, judge decisions, bull reach table, and *Dance of the Yao People* music scores directly from open-source Z80 (`pobtastic/wayoftheexplodingfist`) and 6502 (`henols/c64_games`) disassemblies.

\pagebreak

# Gallery

| ![1985 Loading Screen](../00_zx_loading_screen.png) | ![Great Buddha Temple](../01_zx_bg1_buddha_combat.png) | ![Mount Fuji & Red Torii](../02_zx_bg2_fuji_torii_combat.png) |
|---|---|---|

| ![Indoor Dojo](../03_zx_bg3_dojo_combat.png) | ![Charging Bull Bonus](../04_zx_bull_bonus.png) | ![Hall of Masters](../05_zx_high_scores.png) |
|---|---|---|

# Getting Started

## Installing

1. Download **ExplodingFist-v0.5-macOS-arm64.dmg** (or the **.zip**) from the GitHub Releases page.
2. Open the `.dmg` and drag **Exploding Fist** onto **Applications**.
3. The app is ad-hoc signed rather than notarised. On first launch, **right-click Exploding Fist and choose Open**, then confirm in **System Settings › Privacy & Security**.

Exploding Fist requires macOS 14 (Sonoma) or later on an Apple Silicon Mac.

## Display & BBC Function-Key Strip

The window maintains a strict 4:3 picture above the clickable **12-key crimson BBC function-key strip** (`1024 × 832` locked aspect ratio, black-letterboxed in full screen). Active toggles light up in blue; unavailable keys dim automatically.

- **Authentic 1985 ZX Spectrum ULA Graphics**: Bit-exact `256 × 192` bitmap + `32 × 24` attribute rendering extracted from `wotef.skool` — including the Melbourne House loading screen, all three classic arenas (*Great Buddha Temple*, *Mount Fuji & Red Torii Pagoda*, *Indoor Dojo*), Player 2 cross-hatched gi shading, and Sinclair 48K ROM typography. Press `F9` to toggle between **ZX COLOR** and **ZX B&W** (vintage UK black-and-white portable TV mode).
- **Exact 4× Nearest-Neighbor Scaling**: All `256 × 192` pixels stay razor-sharp inside the `1024 × 768` picture viewport at any window size.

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
| `F9` | DISPLAY | Switch `ZX COLOR` (Sinclair ULA) vs. `ZX B&W` monochrome |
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
