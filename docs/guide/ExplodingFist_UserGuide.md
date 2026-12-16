---
title: The Way of the Exploding Fist
subtitle: macOS Hi-Res Remaster & 1985 Classic — Version 1.0
cover: ../00_hires_title.png
cover_alt: The Way of the Exploding Fist v1.0 Hi-Res Title Screen
palette: 5C1814 A83226 F8F3EA
---

Master all 18 martial arts techniques, conquer the Charging Bull bonus challenge, rise from Novice to 10th Dan, and switch at any instant between the hand-illustrated Colored-Pencil Hi-Res Remaster (`v1.0`) and the authentic 1985 ZX Spectrum edition (`v0.5`).

\pagebreak

# Two Editions in One Native App

**The Way of the Exploding Fist (v1.0)** pairs a **Hand-Illustrated Colored-Pencil Hi-Res Remaster** with the pixel-accurate **1985 ZX Spectrum (v0.5)** engine running side by side on a deterministic 50 Hz PAL combat simulation.

Press **F12** at any moment during title attract, combat, or the Charging Bull bonus round to switch graphics and audio instantly without breaking stride — hitboxes, timing frames, AI opponent logic, and Yin-Yang scoring remain identical.

| ![Great Buddha Temple (Hi-Res)](../01_hires_bg1_buddha.png) | ![Pagoda Bridge & Mt. Fuji (Hi-Res)](../02_hires_bg2_fuji.png) |
| --- | --- |
| ![Indoor Dojo Courtyard (Hi-Res)](../03_hires_bg3_dojo.png) | ![Classic 1985 ZX Mode via F12](../07_classic_1985_f12.png) |

## Key Visual & Audio Highlights

- **Illustrated Arenas & Fighters:** Colored-pencil backdrops (`Great Buddha Temple`, `Pagoda Bridge / Mount Fuji`, `Indoor Dojo`) with 59 **P1 Charcoal-Black Gi** and **P2 Cream-White Gi** combat frames plus the **Charging Bull**.
- **Real-Time Stage Atmosphere (F9):** Ground contact shadows, drifting sakura petals, lake ripples, glowing dojo lantern and sunbeams, plus brush-ink strike bursts (`FX FULL` / `FX CLEAN`).
- **Orchestrated Score & Spatial Foley:** *Dance of the Yao People* arranged for bamboo flute, guzheng, cello/taiko, and room reverb with stereo-panned strikes, *kiai* shouts, and temple gong (`50 ms` fade on `F12`).

\pagebreak

# Playing the Tournament

## Scoring & Progression

Each bout lasts **30 seconds** (`1,500` PAL ticks). Landing decisive strikes awards either a **Half-Point** (*waza-ari*) or a **Full-Point** (*ippon*) shown by the Yin-Yang emblems in the upper corner cards.

- Two Full-Points (**4 Half-Points**) win the bout immediately, or the fighter ahead on Yin-Yang points when time expires claims victory.
- Defeating opponents advances you through all 11 ranks from **NOVICE** through **1ST DAN** up to **10TH DAN** across rotating outdoor and indoor dojos.
- Every fourth stage triggers the **Charging Bull Bonus Round**, where timing a crisp **Crouch Low Punch** (`Down + Forward`) or sweeping kick stops the bull for **3,000 bonus points**.

| ![Charging Bull Bonus Round](../04_hires_bull_bonus.png) | ![Grand Master Hall of Fame](../05_hires_high_scores.png) |
| --- | --- |

## Signature BBC Micro Function Strip (`F1`–`F12`)

| Key | Label | Action |
|---|---|---|
| `F1` | `PLAY` / `RESUME` | Begin 1P Career or 2P Versus, or resume from pause |
| `F2` | `PAUSE` | Pause or unpause the current bout |
| `F3` | `SOUND` | Toggle combat Foley sound effects |
| `F4` | `MUSIC` | Toggle *Dance of the Yao People* score |
| `F5` | `SCORES` | Toggle the Grand Master Hall of Fame (`Top 10`) |
| `F6` | `CONTROLS` | Toggle the 18-Move Martial Arts Scroll |
| `F7` | `PLAYERS` | Switch `1P CARE` ↔ `2P VS` on the title screen |
| `F8` | `CONTROL` | Cycle `KEYS` ↔ `JOY` ↔ `2P PAD` |
| `F9` | `FX` / `DISPLAY` | Hi-Res: `FX FULL` / `CLEAN` · Classic: `ZX COLOR` / `ZX B&W` |
| `F10` | `FULL SCREEN` | Toggle macOS full-screen presentation (locked 4:3 picture) |
| `F11` | `TITLE` | Return to the title attract sequence |
| `F12` | `GRAPHICS` | Instant toggle between `HI-RES` (`v1.0`) and `1985 ZX` (`v0.5`) |

# Controls & 18 Martial Arts Moves

![18-Move Martial Arts Scroll](../06_hires_controls.png)

## Keyboard & Controller Bindings

- **1-Player Keyboard:** Arrow keys or `W A S D` to move; `Space`, `F`, or `Left Shift` for **Fire**; `Q` or `E` for **180° Spin-Turn**. A **40 ms onset chord buffer** automatically aligns staggered diagonal + fire keypresses without slowing held moves.
- **2-Player Local Keyboard:** P1 uses `W A S D` (`Q E Z C` diagonals) + `Space` / `F` / `Left Shift`; P2 uses Arrow keys or `I J K L` + `Return` / `/` / `Right Shift`.
- **Xbox & DualSense / DualShock Controllers:** Left Stick or D-Pad (`0.30` deadzone, `6°` 8-way sector hysteresis), **A / Cross** or **R2 / RT** for Fire, **B / Circle** or **L1 / LB** for 180° Spin-Turn, plus tuned impact haptics.

## Complete 18-Move Table

Directions are relative to your opponent (**Forward** = toward opponent, **Back** = away).

| Stance / Combo | Move Name | Score | Tactical Role |
|---|---|---|---|
| `Forward` / `Back` | Walk / Auto-Block | — | Advancing step or high/low directional guard |
| `Up` | Vertical Jump | — | Hop straight up to evade sweeps |
| `Up + Forward` | High Overhead Punch | 400 | Advancing overhead strike |
| `Down` | Crouch Duck | — | Duck under high kicks and punches |
| `Down + Forward` *(Standing)* | Stepping Low Punch | 200 | Quick stepping body punch |
| `Down + Forward` *(Crouching)* | Crouch Low Punch | 200 | Fastest stopper vs the Charging Bull |
| `Up + Back` / `Down + Back` | Forward / Back Somersault | — | Acrobatics to clear corners or escape pressure |
| `Fire + Up` | Flying Jump Kick | **1000** | Iconic airborne *ippon* finisher |
| `Fire + Up + Forward` | High Kick | **800** | Long-reach upper chest/head kick |
| `Fire + Forward` | Mid Thrust Kick | **200** | Fast mid-line poke |
| `Fire + Down + Forward` | Short Low Kick | **200** | Crisp shin/knee check |
| `Fire + Down` | Forward Foot Sweep | **400** | Trips standing opponents |
| `Fire + Down + Back` | Backward Foot Sweep | **800** | Spinning low sweep behind you |
| `Fire + Up + Back` | Roundhouse Behind | **800** | High spinning kick behind you |
| `Fire + Back` *(Release Early)* | Back Kick (`Spin Cancel`) | **1000** | Heavy reverse kick or quick 180° turn cancel |
