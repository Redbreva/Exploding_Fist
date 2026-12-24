---
title: The Way of the Exploding Fist
subtitle: macOS Native Edition — Version 1.3
cover: ../00_hires_title.png
cover_alt: The Way of the Exploding Fist Hi-Res Title Screen
palette: 5C1814 A83226 F8F3EA
---

Master all 18 martial arts techniques, conquer the Charging Bull bonus challenge, rise from Novice to 10th Dan, and switch at any instant (**F12**) between the hand-illustrated **Colored-Pencil Hi-Res Remaster** and the authentic **1985 ZX Spectrum** classic.

# Background

*The Way of the Exploding Fist* (1985) is one of the defining 8-bit martial arts games, remembered for its fluid karate bouts, Yin-Yang scoring, sweeping music, and nerve-racking Charging Bull bonus round.

This native macOS edition runs both a **Hand-Illustrated Colored-Pencil Hi-Res Remaster** (arenas, 59 combat frames per fighter, sakura petals, drifting dojo light, and an orchestrated *Dance of the Yao People* score) and the pixel-accurate **1985 ZX Spectrum** edition side by side on the same deterministic combat simulation. Hit **F12** at any moment without breaking stride — hitboxes, timing, AI, and Yin-Yang scoring remain identical.

# Gallery

| ![Great Buddha Temple (Hi-Res)](../01_hires_bg1_buddha.png) | ![Pagoda Bridge & Mt. Fuji (Hi-Res)](../02_hires_bg2_fuji.png) |
|---|---|
| ![Indoor Dojo Courtyard (Hi-Res)](../03_hires_bg3_dojo.png) | ![Classic 1985 ZX Mode via F12](../07_classic_1985_f12.png) |

| ![Charging Bull Bonus Round](../04_hires_bull_bonus.png) | ![Grand Master Hall of Fame](../05_hires_high_scores.png) |
|---|---|

# How to Play

Each bout lasts **30 seconds**. Landing decisive strikes awards either a **Half-Point** (*waza-ari*) or a **Full-Point** (*ippon*), shown by the Yin-Yang emblems in the upper corner cards.

- **Winning a Bout:** Two Full-Points (**4 Half-Points**) win immediately; otherwise the fighter ahead when time expires claims victory.
- **Tournament Ranks:** Defeating opponents promotes you through all 11 ranks from **NOVICE** through **1ST DAN** up to **10TH DAN** across rotating outdoor and indoor dojos (*Great Buddha Temple*, *Pagoda Bridge / Mount Fuji*, and *Indoor Dojo*).
- **Charging Bull Bonus Round:** Every fourth stage challenges you with a charging bull — time a crisp **Crouch Low Punch** (**Down + Forward**) or sweeping kick to stop the bull for **3,000 bonus points**.

\pagebreak

## Complete 18-Move Table

Directions are relative to your opponent (**Forward** = toward opponent, **Back** = away).

| Stance / Combo | Move Name | Score | Tactical Role |
|---|---|---|---|
| Forward / Back | Walk / Auto-Block | — | Advancing step or high/low directional guard |
| Up | Vertical Jump | — | Hop straight up to evade sweeps |
| Up + Forward | High Overhead Punch | 400 | Advancing overhead strike |
| Down | Crouch Duck | — | Duck under high kicks and punches |
| Down + Forward (Standing) | Stepping Low Punch | 200 | Quick stepping body punch |
| Down + Forward (Crouching) | Crouch Low Punch | 200 | Fastest stopper vs the Charging Bull |
| Up + Back / Down + Back | Forward / Back Somersault | — | Acrobatics to clear corners or escape pressure |
| Fire + Up | Flying Jump Kick | **1000** | Iconic airborne *ippon* finisher |
| Fire + Up + Forward | High Kick | **800** | Long-reach upper chest/head kick |
| Fire + Forward | Mid Thrust Kick | **200** | Fast mid-line poke |
| Fire + Down + Forward | Short Low Kick | **200** | Crisp shin/knee check |
| Fire + Down | Forward Foot Sweep | **400** | Trips standing opponents |
| Fire + Down + Back | Backward Foot Sweep | **800** | Spinning low sweep behind you |
| Fire + Up + Back | Roundhouse Behind | **800** | High spinning kick behind you |
| Fire + Back (Release Early) | Back Kick (Spin Cancel) | **1000** | Heavy reverse kick or quick 180° turn cancel |

\pagebreak

# The Screen & Function Keys

The game runs in a fixed **4:3 picture** above the signature **12-key red BBC function-key strip**, inside an aspect-locked window that scales cleanly in full screen. Click any button directly or press its key.

## Function Keys

| Key | Label | Action |
|---|---|---|
| F1 | PLAY / RESUME | Begin 1P Career or 2P Versus, or resume from pause |
| F2 | PAUSE | Pause or unpause the current bout |
| F3 | SOUND | Toggle combat Foley sound effects |
| F4 | MUSIC | Toggle *Dance of the Yao People* score |
| F5 | SCORES | Toggle the Grand Master Hall of Fame (Top 10) |
| F6 | CONTROLS | Toggle the 18-Move Martial Arts Scroll |
| F7 | PLAYERS | Switch 1P CAREER ↔ 2P VERSUS on the title screen |
| F8 | CONTROL | Cycle KEYS ↔ JOY ↔ 2P PAD |
| F9 | FX / DISPLAY | Hi-Res: FX FULL / CLEAN · Classic: ZX COLOR / ZX B&W |
| F10 | FULL SCREEN | Toggle macOS full-screen presentation |
| F11 | TITLE | Return to the title attract sequence |
| F12 | GRAPHICS | Instant toggle between HI-RES and 1985 ZX modes |

# Controls & Game Controllers

![18-Move Martial Arts Scroll](../06_hires_controls.png)

- **1-Player Keyboard:** Arrow keys or **W A S D** to move; **Space**, **F**, or **Left Shift** for **Fire**; **Q** or **E** for **180° Spin-Turn**. A responsive chord buffer aligns staggered diagonal + fire keypresses smoothly.
- **2-Player Local Keyboard:** P1 uses **W A S D** (**Q E Z C** diagonals) + **Space** / **F** / **Left Shift**; P2 uses Arrow keys or **I J K L** + **Return** / **/** / **Right Shift**.
- **Xbox & DualSense / DualShock Controllers:** Use the **Left Stick** or **D-Pad**, **A / Cross** or **R2 / RT** for Fire, and **B / Circle** or **L1 / LB** for 180° Spin-Turn, with tuned impact haptics. If a controller disconnects mid-bout, the game pauses: reconnect it, or press **Space** or **F1** to carry on with the keyboard.

# Display, Audio & Saves

- **Display Modes (F12):** Switch instantaneously between the **Colored-Pencil Hi-Res Remaster** (with full atmospheric effects toggle via **F9**) and the authentic **1985 ZX Spectrum** display (**ZX COLOR** / **ZX B&W** via **F9**). The first time you play, the game starts in the 1985 ZX Spectrum picture; after that it starts in whichever you used last.
- **Audio:** Orchestrated *Dance of the Yao People* (bamboo flute, guzheng, cello, taiko, and room reverb) plus stereo-panned strikes, *kiai* shouts, and temple gong (**F3** SFX, **F4** Music).
- **Saved Progress & High Scores:** Top-10 Grand Master Hall of Fame and display preferences save automatically to `~/Library/Application Support/ExplodingFist/records.json`.

# Credits

- **Original game:** *The Way of the Exploding Fist* (1985), published by **Melbourne House** / **Beam Software**.
- **macOS Edition:** Native Swift, AppKit, AVFoundation, GameController, and CoreHaptics build with zero external dependencies.
