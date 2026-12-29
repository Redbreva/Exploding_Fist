# The Way of the Exploding Fist (for macOS and the web) — `v1.3`

There are two versions, made from the same source:

- **macOS:** a native app. [Download it](https://github.com/Redbreva/Exploding_Fist/releases/latest) (Apple silicon), or build it yourself.
- **Web:** the same game in a browser, on a Mac, Windows or Linux computer. You build it yourself: see [Web/README.md](Web/README.md).

A Swift + Metal recreation and hand-illustrated **Hi-Res Remaster** of Beam Software's 1985 martial arts classic **The Way of the Exploding Fist**, sharing a deterministic 50 Hz PAL combat simulation with instant runtime switching (`F12`) between **Hi-Res (`v1.0`)** and **Classic 1985 ZX Spectrum (`v0.5`)** modes.

[![macOS arm64](https://img.shields.io/badge/macOS-Apple%20Silicon-black?logo=apple)](https://github.com/Redbreva/Exploding_Fist)
[![Swift 5.10 / Metal](https://img.shields.io/badge/Swift%205.10-Metal-orange)](#architecture)
[![Releases](https://img.shields.io/github/v/release/Redbreva/Exploding_Fist?include_prereleases)](https://github.com/Redbreva/Exploding_Fist/releases)

| | |
|---|---|
| ![Hi-Res Title Screen](docs/00_hires_title.png) | ![Great Buddha Temple](docs/01_hires_bg1_buddha.png) |
| ![Mt. Fuji & Pagoda Bridge](docs/02_hires_bg2_fuji.png) | ![Dojo Courtyard](docs/03_hires_bg3_dojo.png) |

---

## What's New in v1.3

- **The best three scores are on the title page**, beside how to start, and the title picture stays up for longer.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.2

- **The game starts in the 1985 ZX Spectrum picture the first time** you play, in place of Hi-Res. After that it starts in whichever you last chose with `F12`, as before; a choice you have already saved is kept.

The game is unchanged.

## What Was New in v1.1

- **Losing the controller pauses the bout**, and a message says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **Clearer app icon**, with a softer background.

## Key Features (`v1.0`)

- **Hand-Illustrated Colored-Pencil Hi-Res Remaster:**
  - Dedicated illustrated backdrops (`Great Buddha Temple`, `Pagoda Bridge / Mount Fuji`, `Indoor Dojo`), painted title artwork, and green-screen-isolated **59-pose P1 Charcoal-Black Gi** and **P2 Cream-White Gi** fighter atlases plus the **Charging Bull** bonus sprites.
  - Real-time Metal stage atmosphere (`F9` toggle `FX FULL` / `FX CLEAN`): dynamic contact shadows, drifting sakura blossoms, animated pond ripples, dojo paper-lantern glow & sunbeams, brush-ink strike shockwaves, and cached Japanese-parchment HUD & overlays.
- **Instant Runtime Mode Toggle (`F12`):**
  - Switch seamlessly mid-bout between **Hi-Res (`v1.0`)** and **Classic 1985 ZX Spectrum (`v0.5`)** (`ZX COLOR` / `ZX B&W` via `F9`) with a smooth **50 ms audio crossfade** and **zero simulation drift** — hitboxes, frame timings, AI, and Yin-Yang scoring are 100% shared.
- **Cinema-Grade Orchestrated Audio & Spatial Foley:**
  - Stereo acoustic arrangement of Neil Brennan's *Dance of the Yao People* (bamboo flute/erhu lead, plucked guzheng/koto counter-melody, low strings & taiko pulse, hall early reflections) driven directly by the authentic 50 Hz PAL `MusicScoreData` score.
  - Stereo-panned Foley synced to fighter world X: attack swishes, heavy *ippon* impacts, forearm blocks, vocal *kiai* shouts, tatami footsteps, bronze temple gong, judge clapper chimes, and charging bull hoofbeats.
- **Responsive Dual Input + Keyboard Chord Stabilization:**
  - All **18 classic martial arts moves**, directional auto-blocking, `Q`/`E` 180° spin-turn in 1P, and the Charging Bull bonus round.
  - **40 ms (`~2 PAL tick`) keyboard onset coalescing** (`KeyboardChordStabilizer`) so staggered diagonal + fire presses register reliably without lagging held inputs.
  - Plug-and-play **Xbox & PlayStation DualSense/DualShock** support with 8-way analog sector quantization (`0.30` deadzone + `6°` hysteresis), automatic controller glyph switching, and impact haptics.
- **Signature BBC Micro `F1`–`F12` Strip & Locked 4:3 Window:**
  - Aspect-locked `1024×832` frame (`1024×768` combat arena + 12-key BBC Micro function bar) plus full-screen mode (`F10`).

| | |
|---|---|
| ![Charging Bull Bonus](docs/04_hires_bull_bonus.png) | ![Classic 1985 ZX Mode via F12](docs/07_classic_1985_f12.png) |
| ![Grand Master Hall of Fame](docs/05_hires_high_scores.png) | ![18-Move Controls Scroll](docs/06_hires_controls.png) |

---

## Function Key Bar (`F1`–`F12`)

| Key | Label | Behaviour |
|---|---|---|
| `F1` | `PLAY` / `RESUME` | Start 1P Career / 2P Versus match, or resume from pause |
| `F2` | `PAUSE` | Pause / unpause current bout |
| `F3` | `SOUND` | Toggle Foley sound effects on / off |
| `F4` | `MUSIC` | Toggle music playback on / off |
| `F5` | `SCORES` | Show / hide the Top 10 Hall of Fame overlay |
| `F6` | `CONTROLS` | Show / hide the 18-Move Martial Arts Scroll overlay |
| `F7` | `PLAYERS` | Cycle `1P CARE` (Career) ↔ `2P VS` on the title screen |
| `F8` | `CONTROL` | Cycle `KEYS` ↔ `JOY` ↔ `2P PAD` |
| `F9` | `FX` / `DISPLAY` | In Hi-Res: toggle `FX FULL` / `CLEAN`; in Classic: toggle `ZX COLOR` / `ZX B&W` |
| `F10` | `FULL SCREEN` | Enter / exit macOS full-screen mode |
| `F11` | `TITLE` | Return to the title attract loop |
| `F12` | `GRAPHICS` | Instant runtime toggle: `HI-RES` (`v1.0`) ↔ `1985 ZX` (`v0.5`) |

See [CONTROLS.md](CONTROLS.md) for the complete 18-move keyboard and gamepad reference.

---

## Building & Testing

```bash
# Run full deterministic simulation, collision, bull bonus & toggle unit tests
./run_tests.sh

# Build native macOS Release app bundle at ~/Developer/Builds/ExplodingFist/Exploding Fist.app
./bundle_app.sh

# Package release .dmg, .zip, SHA256SUMS, and PDF user guide
./package_release.sh 1.3
```

CLI diagnostic flags supported by `ExplodingFistApp`:
- `--trace` — Runs deterministic simulation checksum verification (`TRACE OK`).
- `--snapshot <dir>` — Renders 8 gallery PNGs at `2048×1664` and prints a 120-frame Hi-Res GPU timing benchmark.
- `--icon <path>` — Renders the `1024×1024` macOS app icon PNG.
