# Disassembly & Mechanical Provenance (`The Way of the Exploding Fist`, 1985)

This project derives its deterministic 50 Hz PAL simulation loop, move state machines, hit-zone tables, opponent AI, scoring/judge rules, Charging Bull bonus round, and music tables directly from the reverse-engineered 1985 Beam Software / Melbourne House disassemblies:

1. **Primary Cross-Reference (ZX Spectrum Z80 SkoolKit disassembly):**
   `https://github.com/pobtastic/wayoftheexplodingfist` (`sources/wotef.skool`, `sources/facts.ref`, `sources/graphics.ref`)
2. **Authoritative C64 6502 Reference (Version II — SCC/MRZ):**
   `https://github.com/henols/c64_games` (`exploding_fist/v2/src/`, `exploding_fist/v2/docs/`)

## Verified Core Parameters

- **Tick Rate:** 50 Hz PAL (`dt = 1/50 s`, wait raster `$FD`).
- **Start Coordinates:** Fighter 0 (White, player 1) at `x = $3E (62)`, facing right (`0`); Fighter 1 (Red, CPU / player 2) at `x = $5A (90)`, facing left (`1`); ground `y = $50 (80)`.
- **X Bounds by Facing (`anim_check_x_limits`):**
  - Facing right (`0`): `0x0C ... 0x95` (`12 ... 149`)
  - Facing left (`1`): `0x00 ... 0x89` (`0 ... 137`)
  - Values wrapping negative (`0xC8 ... 0xFF`) clamp to `fighter_x_min`.
- **18 Classic Moves + Internal Reaction/Transition States (`0x01 ... 0x18`):**
  - `0x01` Stance (return flag `1`), `0x02` Walk Forward (`$80`), `0x03` Walk Back (`$80`, becomes `0x13` low block or `0x14` high block via `move_fix_input` when opponent attack in range), `0x04` Crouch (`0`), `0x05` Jump (`1`), `0x06` High Punch (`0`, hit frame `$07`, 800/400), `0x07` Low Punch from Crouch (`0`, hit frame `$0D`, 800/400), `0x08` Backwards Somersault (`1`), `0x09` Forward Somersault (`1`), `0x0A` Foot Sweep (`0`, hit frame `$10`, 400/200), `0x0B` Low Kick (`0`, hit frame `$08`, 200/100), `0x0C` Mid Kick (`0`, hit frame `$05`, 200/100), `0x0D` High Kick (`0`, hit frame `$0B`, 800/400), `0x0E` Flying Kick (`1`, hit frame `$0A`, 1000/500), `0x0F` Roundhouse Behind (`0`, hit frame `$12`, 800/400, reach type `1`), `0x10` Back Sweep (`0`, hit frame `$39`, 800/400, reach type `1`), `0x11` Back Kick (`0`, hit frame `$24`, 1000/500 — follows `0x12` About Turn; releasing mid-move reverses via `$15` and flips facing!), `0x12` About Turn (`0`), `0x13` Low Block (`0`), `0x14` High Block (`0`), `0x15` Back Kick Return (`0`), `0x16 / 0x1A / 0x1B` Hit Reactions (freeze `knockdown_delay = 8` frames before fall script), `0x17` Bow (`1`), `0x18` Stepping Low Punch (`0`, hit frame `$13`, 600/300).
- **Bout Scoring (`shobu nihon kumite`):**
  - 30-second bout timer (paused during hit reactions and start bow).
  - Full-point *Ippon* (`2` half points) / Half-point *Waza-ari* (`1` half point); first to `4` half points wins bout, receiving `+100` points per remaining second (`time_bonus_count`).
  - Double hit in same pass yields no point.
  - Time-up decision compares half points, then `bout_hit_value`, with judge raising winner's flag.
- **1P Career Progression:**
  - Ranks `0...10`: `NOVICE`, `1ST DAN` ... `10TH DAN`.
  - Clear = 2 won bouts on a stage; loss ends run and enters Top-10 High Score table (classic Top-5 extended cleanly with 6-char uppercase initials).
  - After clearing Stage 3 (scene `stageCounter & 3 == 3`, Great Buddha Temple), triggers the **Charging Bull Bonus Round** (`bull_x = 176`, 24-frame run cycle, `-22` units/run, `frame $0D` new step at distance `25...29` stops bull for `+3000` pts; clean dodge to exit yields `+500` pts).
  - 4 classic 1985 stages (`scene = stageCounter & 3`): `0` Dojo / Courtyard Courtyard Vista, `1` Pagoda & Torii Bridge, `2` Mount Fuji Peak, `3` Great Buddha Temple.
- **Audio & Music:**
  - *Dance of the Yao People* (arranged by Neil Brennan): Tunes `1` (Demo/Title), `2` (1P Combat), `3` (2P Versus), `4` (High Score Name Entry jingle).
  - 4 classic digitized/PCM SFX events: `0` knockdown, `1` heavy hit, `2` attack swish, `3` floor thud / bull hooves.
