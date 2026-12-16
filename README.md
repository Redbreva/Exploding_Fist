# The Way of the Exploding Fist (macOS Native Edition) — v0.5

A faithful, standalone native macOS recreation of the 1985 martial arts classic **The Way of the Exploding Fist** (Melbourne House / Beam Software) — built in pure Swift with **AppKit**, **Metal**, **AVFoundation**, **GameController**, and **CoreHaptics** with zero external dependencies.

**Milestone 1 (`v0.5`)** delivers a deterministic **50 Hz PAL** recreation of the 1985 simulation driven directly from open-source reverse-engineered disassemblies ([`pobtastic/wayoftheexplodingfist`](https://github.com/pobtastic/wayoftheexplodingfist) and [`henols/c64_games`](https://github.com/henols/c64_games)), wrapped in the standardized **4:3 picture + clickable BBC `F1`–`F12` function-key strip**, strict aspect-locked resizing, crisp nearest-neighbor scaling, and Neil Brennan's *Dance of the Yao People* 3-voice chiptune synthesizer.

*(Milestone 2 — `v1.0` — will unlock the instant `F12` toggle into a 2027 PS5-caliber Metal HDR remaster.)*

## Gallery

| 1985 ZX Spectrum Loading Screen | Great Buddha Temple (BG 1) | Mount Fuji & Red Torii (BG 2) |
|---|---|---|
| ![Loading Screen](docs/00_zx_loading_screen.png) | ![Buddha Temple](docs/01_zx_bg1_buddha_combat.png) | ![Mt Fuji](docs/02_zx_bg2_fuji_torii_combat.png) |

| Indoor Dojo (BG 3) | Charging Bull Bonus Round | Hall of Masters (`F5`) |
|---|---|---|
| ![Indoor Dojo](docs/03_zx_bg3_dojo_combat.png) | ![Bull Bonus](docs/04_zx_bull_bonus.png) | ![High Scores](docs/05_zx_high_scores.png) |

| 18-Move Controls (`F6`) |
|---|
| ![Controls](docs/06_zx_controls.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v0.5** | Period-Accurate 1985 macOS App + User Guide | `ExplodingFist-v0.5-macOS-arm64.dmg` / `.zip` |

Downloads are attached to the [Releases](../../releases) page (requires macOS 14 or later on Apple Silicon). The app is ad-hoc signed rather than notarised: on first launch, right-click **Exploding Fist.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## Key Features (`v0.5`)

- **Authoritative 50 Hz PAL Simulation**: Ported from Beam Software's v2 tables (`hit_zone_tables`, `anim_scripts`, `ai_tables`, `bull_round`) with exact move return flags, facing-mirrored X limits, hit-freeze frames, and clash priority.
- **All 18 Classic Martial Arts Moves**: High/Mid/Low punches and kicks, forward & back foot sweeps, flying jump kick, roundhouse behind, back kick (`About Turn -> Back Kick` plus mid-spin 180° face-flip cancel), somersaults, crouch low punch, and automatic directional high/low guard.
- **Authentic *Shobu Nihon Kumite* Scoring**: Seated robed referee with White/Red decision flags, half (*waza-ari*) and full (*ippon*) Yin-Yang tally, 30-second bout timer (+100 pts/sec time bonus), **Novice → 10th Dan** career ladder, **Charging Bull** bonus round (`+3000` stop / `+500` clean dodge), and **2-Player Local Versus** across 4 classic stages (*Dojo Courtyard*, *Pagoda Bridge*, *Mount Fuji Vista*, *Great Buddha Temple*).
- **Authentic 1985 ZX Spectrum `256 × 192` ULA Graphics & Audio**: Extracted directly from the `wotef.skool` Z80 disassembly (`tools/extract_zx_assets.py`), featuring the iconic Melbourne House loading screen, all 3 classic ZX Spectrum backdrops (*Great Buddha Temple*, *Mount Fuji & Red Torii Pagoda*, *Indoor Dojo*), all 59 original fighter animation frames with authentic Player 2 cross-hatch gi shading, Sinclair 48K ROM typography, Yin-Yang icons, and Beam Software's Charging Bull frames rendered with exact 4× nearest-neighbor scaling (`ZX COLOR` / `ZX B&W` toggle via `F9`) — paired with a lock-free 3-voice synthesizer playing Tunes 1–4 of *Dance of the Yao People* and 1985 combat SFX.
- **BBC Frame & Plug-and-Play Controllers**: Strictly aspect-locked `1024 × 832` window (`min 640 × 520`), black-letterboxed Full Screen (`F10`), crimson-red bevelled `F1`–`F12` strip, 1P/2P keyboard, and automatic Xbox/DualSense glyph detection with 8-way analog stick hysteresis and `CoreHaptics` rumble.

## Controls

See [`CONTROLS.md`](CONTROLS.md) for the complete 18-move matrix, 1P/2P keyboard bindings, function-key strip, and Xbox/DualSense mappings.

## User Guide

The illustrated A4 PDF guide, `ExplodingFist_UserGuide.pdf`, is included inside the release downloads. Edit `docs/guide/ExplodingFist_UserGuide.md` and run `python3 docs/guide/build_guide.py` locally (`wordcraft-cli`) or `python3 docs/guide/build_ci_pdf.py` (used by GitHub Actions CI). `./package_release.sh 0.5` rebuilds it automatically.

## Building, Testing & CI

```zsh
./run_tests.sh
./bundle_app.sh
open ~/Developer/Builds/ExplodingFist/Exploding\ Fist.app
```

Everything compiles outside iCloud Drive in `~/Developer/Builds/ExplodingFist/` (override with `EXPLODING_FIST_BUILD_DIR`). `./package_release.sh 0.5` produces `.dmg`, `.zip`, and `SHA256SUMS-v0.5.txt`. `ExplodingFistApp --trace` runs a deterministic 480-tick bout + bull bonus verification trace, and `ExplodingFistApp --snapshot <dir>` renders gallery PNGs headlessly.

GitHub Actions workflows in `.github/workflows/` automatically run `swift test`, release bundling, and `--trace` determinism verification on every push/PR (`ci.yml`) and build + publish release archives and the PDF guide on version tags (`release.yml`).

## Project Structure

| Path | What |
|---|---|
| `Sources/ExplodingFistCore/` | Pure Swift 50 Hz PAL core & ZX Spectrum ULA rasterizer: `Constants.swift`, `MoveTable.swift`, `Fighter.swift`, `CombatResolver.swift`, `ScoringAndJudge.swift`, `OpponentAI.swift`, `BullBonusRound.swift`, `StageCatalog.swift`, `ZXSpectrumAssets.swift`, `ClassicArtData.swift`, `MusicScoreData.swift`, `HighScores.swift`, `MatchSession.swift`, `Trace.swift` |
| `Sources/ExplodingFistApp/` | Native macOS host: `main.swift`, `BBCFrame.swift`, `Atlas.swift`, `Batch.swift`, `GameScene.swift`, `InputManager.swift`, `Renderer.swift`, `Retro1985Renderer.swift`, `Shaders.metal` (`Shaders.swift`), `AudioEngine.swift`, `ClassicAudioSynth.swift`, `IconRenderer.swift`, `Snapshot.swift` |
| `Tests/ExplodingFistCoreTests/` | XCTest suite covering all 18 moves, 8-way analog quantizer, hitboxes/blocks, rank progression, Bull bonus, and deterministic checksums |
| `REFERENCE/PROVENANCE.md` | Disassembly table provenance mapping Z80 & 6502 addresses to Swift modules |
| `.github/workflows/` | Automated macOS `ci.yml` and tag-triggered `release.yml` workflows |
| `docs/` | 1024-px gallery screenshots & `guide/` (`ExplodingFist_UserGuide.md`, `build_guide.py`, `build_ci_pdf.py`) |
