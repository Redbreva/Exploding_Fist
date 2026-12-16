# Controls & 18-Move Reference — The Way of the Exploding Fist (`v1.0`)

All 18 moves preserve the exact frame tables, startup/active/recovery windows, and hitboxes of the 1985 PAL release. Directions below use **Forward** (toward opponent) and **Back** (away from opponent).

---

## Input Bindings

### 1-Player Mode (`KEYS` or `JOY`)
- **Move / Aim:** Arrow keys or `W` `A` `S` `D` (Keyboard), or Left Stick / D-Pad (Controller)
- **Attack (`Fire`):** `Space`, `F`, or `Left Shift` (Keyboard), or **A / Cross** / **R2 / RT** (Controller)
- **180° Spin-Turn (`About Face`):** `Q` or `E` (Keyboard), or **B / Circle** / **L1 / LB** (Controller)
- **Onset Chord Stabilizer:** Fresh keyboard multi-key transitions (`Up + Right + Fire`, etc.) are coalesced across a **40 ms (`~2 PAL tick`)** window so diagonal attacks trigger cleanly without delaying held inputs.

### 2-Player Local Mode (`KEYS` or `2P PAD`)
- **Player 1 (Charcoal-Black Gi):** `W` `A` `S` `D` (`Q` `E` `Z` `C` diagonals) + `Space` / `F` / `Left Shift`, or Controller 1 (`E` = Spin-Turn)
- **Player 2 (Cream-White Gi):** Arrow keys or `I` `J` `K` `L` + `Return` / `/` / `Right Shift`, or Controller 2

---

## Moves Without Fire Held

| Input | Move | Notes |
|---|---|---|
| Forward / Back | Walk / Auto-Block | Holding **Back** blocks incoming high & low strikes |
| `Up` | Vertical Jump | Evades low foot sweeps and crouch attacks |
| `Up + Forward` | High Overhead Punch | Advancing aerial overhead strike |
| `Down` | Crouch Duck | Avoids high punches and flying kicks |
| `Down + Forward` *(Standing)* | Stepping Low Punch | Advancing low strike from upright stance |
| `Down + Forward` *(Crouching)* | Crouch Low Punch | Classic fast stopper for the **Charging Bull** |
| `Up + Back` | Forward Somersault | Agile flip over an advancing opponent |
| `Down + Back` | Backward Somersault | Quick evasive retreat flip |

---

## Moves With Fire Held (`Space` / `F` / `Left Shift` / Pad Action)

| Input | Move | Score | Notes |
|---|---|---|---|
| `Fire + Up` | Flying Jump Kick | **1000** | Iconic long-range leaping *ippon* finisher |
| `Fire + Up + Forward` | High Kick | **800** | High chest/head extension |
| `Fire + Forward` | Mid Thrust Kick | **200** | Quick mid-range kick (`waza-ari` half-point) |
| `Fire + Down + Forward` | Short Low Kick | **200** | Fast low poke (`waza-ari` half-point) |
| `Fire + Down` | Forward Foot Sweep | **400** | Sweeps standing opponents off their feet |
| `Fire + Down + Back` | Backward Foot Sweep | **800** | Low spinning sweep behind you |
| `Fire + Up + Back` | Roundhouse Kick Behind | **800** | Turns and strikes opponent behind you |
| `Fire + Back` | Turn & Back Kick | **1000** | Spin strike against flanking attacks |
| Release Fire Early | 180° Spin Cancel | — | Cancels back kick into quick facing reversal |

---

## BBC Micro Function Strip (`F1`–`F12`)

- `F1` Play / Resume · `F2` Pause · `F3` Sound · `F4` Music · `F5` Hall of Fame · `F6` Controls Scroll
- `F7` 1P Career / 2P Versus (Title) · `F8` Control Scheme · `F9` Hi-Res FX (`FULL`/`CLEAN`) or Classic Palette (`ZX COLOR`/`ZX B&W`)
- `F10` Full Screen · `F11` Return to Title · `F12` Toggle Graphics Mode (`HI-RES` ↔ `1985 ZX`)
