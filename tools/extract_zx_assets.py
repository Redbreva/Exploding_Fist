#!/usr/bin/env python3
"""
Deterministic extractor of authentic 1985 ZX Spectrum & Beam Software artwork
from:
  - REFERENCE/wayoftheexplodingfist/sources/wotef.skool
  - REFERENCE/c64_games/exploding_fist/v2/src/

Generates Sources/ExplodingFistCore/ZXSpectrumAssets.swift and optional
visual verification PNGs via `--preview <dir>`.
"""

import argparse
import base64
import os
import re
import struct
import zlib

# Standard Sinclair ZX Spectrum 48K ROM 8x8 Character Set ($3D00-$3FFF, 0x20..0x7F)
ZX_ROM_FONT = {
    0x20: [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], # space
    0x21: [0x00, 0x10, 0x10, 0x10, 0x10, 0x00, 0x10, 0x00], # !
    0x22: [0x00, 0x24, 0x24, 0x00, 0x00, 0x00, 0x00, 0x00], # "
    0x23: [0x00, 0x24, 0x7E, 0x24, 0x24, 0x7E, 0x24, 0x00], # #
    0x24: [0x00, 0x08, 0x3E, 0x28, 0x3E, 0x0A, 0x3E, 0x08], # $
    0x25: [0x00, 0x62, 0x64, 0x08, 0x10, 0x26, 0x46, 0x00], # %
    0x26: [0x00, 0x10, 0x28, 0x10, 0x2A, 0x44, 0x3A, 0x00], # &
    0x27: [0x00, 0x08, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00], # '
    0x28: [0x00, 0x04, 0x08, 0x08, 0x08, 0x08, 0x04, 0x00], # (
    0x29: [0x00, 0x20, 0x10, 0x10, 0x10, 0x10, 0x20, 0x00], # )
    0x2A: [0x00, 0x00, 0x14, 0x08, 0x3E, 0x08, 0x14, 0x00], # *
    0x2B: [0x00, 0x00, 0x08, 0x08, 0x3E, 0x08, 0x08, 0x00], # +
    0x2C: [0x00, 0x00, 0x00, 0x00, 0x00, 0x08, 0x08, 0x10], # ,
    0x2D: [0x00, 0x00, 0x00, 0x00, 0x3E, 0x00, 0x00, 0x00], # -
    0x2E: [0x00, 0x00, 0x00, 0x00, 0x00, 0x18, 0x18, 0x00], # .
    0x2F: [0x00, 0x00, 0x02, 0x04, 0x08, 0x10, 0x20, 0x00], # /
    0x30: [0x00, 0x3C, 0x46, 0x4A, 0x52, 0x62, 0x3C, 0x00], # 0
    0x31: [0x00, 0x18, 0x28, 0x08, 0x08, 0x08, 0x3E, 0x00], # 1
    0x32: [0x00, 0x3C, 0x42, 0x02, 0x3C, 0x40, 0x7E, 0x00], # 2
    0x33: [0x00, 0x3C, 0x42, 0x0C, 0x02, 0x42, 0x3C, 0x00], # 3
    0x34: [0x00, 0x08, 0x18, 0x28, 0x48, 0x7E, 0x08, 0x00], # 4
    0x35: [0x00, 0x7E, 0x40, 0x7C, 0x02, 0x42, 0x3C, 0x00], # 5
    0x36: [0x00, 0x3C, 0x40, 0x7C, 0x42, 0x42, 0x3C, 0x00], # 6
    0x37: [0x00, 0x7E, 0x02, 0x04, 0x08, 0x10, 0x10, 0x00], # 7
    0x38: [0x00, 0x3C, 0x42, 0x3C, 0x42, 0x42, 0x3C, 0x00], # 8
    0x39: [0x00, 0x3C, 0x42, 0x42, 0x3E, 0x02, 0x3C, 0x00], # 9
    0x3A: [0x00, 0x00, 0x10, 0x00, 0x00, 0x10, 0x00, 0x00], # :
    0x3B: [0x00, 0x00, 0x10, 0x00, 0x00, 0x10, 0x10, 0x20], # ;
    0x3C: [0x00, 0x00, 0x04, 0x08, 0x10, 0x08, 0x04, 0x00], # <
    0x3D: [0x00, 0x00, 0x00, 0x3E, 0x00, 0x3E, 0x00, 0x00], # =
    0x3E: [0x00, 0x00, 0x10, 0x08, 0x04, 0x08, 0x10, 0x00], # >
    0x3F: [0x00, 0x3C, 0x42, 0x04, 0x08, 0x00, 0x08, 0x00], # ?
    0x40: [0x00, 0x3C, 0x4A, 0x56, 0x5E, 0x40, 0x3C, 0x00], # @
    0x41: [0x00, 0x3C, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x00], # A
    0x42: [0x00, 0x7C, 0x42, 0x7C, 0x42, 0x42, 0x7C, 0x00], # B
    0x43: [0x00, 0x3C, 0x42, 0x40, 0x40, 0x42, 0x3C, 0x00], # C
    0x44: [0x00, 0x78, 0x44, 0x42, 0x42, 0x44, 0x78, 0x00], # D
    0x45: [0x00, 0x7E, 0x40, 0x7C, 0x40, 0x40, 0x7E, 0x00], # E
    0x46: [0x00, 0x7E, 0x40, 0x7C, 0x40, 0x40, 0x40, 0x00], # F
    0x47: [0x00, 0x3C, 0x42, 0x40, 0x4E, 0x42, 0x3C, 0x00], # G
    0x48: [0x00, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x42, 0x00], # H
    0x49: [0x00, 0x3E, 0x08, 0x08, 0x08, 0x08, 0x3E, 0x00], # I
    0x4A: [0x00, 0x02, 0x02, 0x02, 0x42, 0x42, 0x3C, 0x00], # J
    0x4B: [0x00, 0x44, 0x48, 0x70, 0x48, 0x44, 0x42, 0x00], # K
    0x4C: [0x00, 0x40, 0x40, 0x40, 0x40, 0x40, 0x7E, 0x00], # L
    0x4D: [0x00, 0x42, 0x66, 0x5A, 0x42, 0x42, 0x42, 0x00], # M
    0x4E: [0x00, 0x42, 0x62, 0x52, 0x4A, 0x46, 0x42, 0x00], # N
    0x4F: [0x00, 0x3C, 0x42, 0x42, 0x42, 0x42, 0x3C, 0x00], # O
    0x50: [0x00, 0x7C, 0x42, 0x42, 0x7C, 0x40, 0x40, 0x00], # P
    0x51: [0x00, 0x3C, 0x42, 0x42, 0x52, 0x4A, 0x3C, 0x00], # Q
    0x52: [0x00, 0x7C, 0x42, 0x42, 0x7C, 0x44, 0x42, 0x00], # R
    0x53: [0x00, 0x3C, 0x40, 0x3C, 0x02, 0x42, 0x3C, 0x00], # S
    0x54: [0x00, 0xFE, 0x10, 0x10, 0x10, 0x10, 0x10, 0x00], # T
    0x55: [0x00, 0x42, 0x42, 0x42, 0x42, 0x42, 0x3C, 0x00], # U
    0x56: [0x00, 0x42, 0x42, 0x42, 0x42, 0x24, 0x18, 0x00], # V
    0x57: [0x00, 0x42, 0x42, 0x42, 0x42, 0x5A, 0x24, 0x00], # W
    0x58: [0x00, 0x42, 0x24, 0x18, 0x18, 0x24, 0x42, 0x00], # X
    0x59: [0x00, 0x82, 0x44, 0x28, 0x10, 0x10, 0x10, 0x00], # Y
    0x5A: [0x00, 0x7E, 0x04, 0x08, 0x10, 0x20, 0x7E, 0x00], # Z
    0x5B: [0x00, 0x0E, 0x08, 0x08, 0x08, 0x08, 0x0E, 0x00], # [
    0x5C: [0x00, 0x00, 0x40, 0x20, 0x10, 0x08, 0x04, 0x00], # backslash
    0x5D: [0x00, 0x70, 0x10, 0x10, 0x10, 0x10, 0x70, 0x00], # ]
    0x5E: [0x00, 0x10, 0x38, 0x54, 0x10, 0x10, 0x10, 0x00], # ^ (up arrow in ZX)
    0x5F: [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF], # _
    0x60: [0x00, 0x1C, 0x22, 0x78, 0x20, 0x20, 0x7E, 0x00], # pound in ZX (`)
    0x61: [0x00, 0x00, 0x38, 0x04, 0x3C, 0x44, 0x3C, 0x00], # a
    0x62: [0x00, 0x20, 0x20, 0x3C, 0x22, 0x22, 0x3C, 0x00], # b
    0x63: [0x00, 0x00, 0x1C, 0x20, 0x20, 0x20, 0x1C, 0x00], # c
    0x64: [0x00, 0x04, 0x04, 0x3C, 0x44, 0x44, 0x3C, 0x00], # d
    0x65: [0x00, 0x00, 0x38, 0x44, 0x78, 0x40, 0x3C, 0x00], # e
    0x66: [0x00, 0x0C, 0x10, 0x18, 0x10, 0x10, 0x10, 0x00], # f
    0x67: [0x00, 0x00, 0x3C, 0x44, 0x44, 0x3C, 0x04, 0x38], # g
    0x68: [0x00, 0x40, 0x40, 0x78, 0x44, 0x44, 0x44, 0x00], # h
    0x69: [0x00, 0x10, 0x00, 0x30, 0x10, 0x10, 0x38, 0x00], # i
    0x6A: [0x00, 0x04, 0x00, 0x04, 0x04, 0x04, 0x24, 0x18], # j
    0x6B: [0x00, 0x20, 0x28, 0x30, 0x30, 0x28, 0x24, 0x00], # k
    0x6C: [0x00, 0x10, 0x10, 0x10, 0x10, 0x10, 0x0C, 0x00], # l
    0x6D: [0x00, 0x00, 0x68, 0x54, 0x54, 0x54, 0x54, 0x00], # m
    0x6E: [0x00, 0x00, 0x78, 0x44, 0x44, 0x44, 0x44, 0x00], # n
    0x6F: [0x00, 0x00, 0x38, 0x44, 0x44, 0x44, 0x38, 0x00], # o
    0x70: [0x00, 0x00, 0x78, 0x44, 0x44, 0x78, 0x40, 0x40], # p
    0x71: [0x00, 0x00, 0x3C, 0x44, 0x44, 0x3C, 0x04, 0x06], # q
    0x72: [0x00, 0x00, 0x1C, 0x20, 0x20, 0x20, 0x20, 0x00], # r
    0x73: [0x00, 0x00, 0x38, 0x40, 0x38, 0x04, 0x78, 0x00], # s
    0x74: [0x00, 0x10, 0x38, 0x10, 0x10, 0x10, 0x0C, 0x00], # t
    0x75: [0x00, 0x00, 0x44, 0x44, 0x44, 0x44, 0x38, 0x00], # u
    0x76: [0x00, 0x00, 0x44, 0x44, 0x28, 0x28, 0x10, 0x00], # v
    0x77: [0x00, 0x00, 0x44, 0x54, 0x54, 0x54, 0x28, 0x00], # w
    0x78: [0x00, 0x00, 0x44, 0x28, 0x10, 0x28, 0x44, 0x00], # x
    0x79: [0x00, 0x00, 0x44, 0x44, 0x44, 0x3C, 0x04, 0x38], # y
    0x7A: [0x00, 0x00, 0x7C, 0x08, 0x10, 0x20, 0x7C, 0x00], # z
    0x7B: [0x00, 0x0E, 0x08, 0x30, 0x08, 0x08, 0x0E, 0x00], # {
    0x7C: [0x00, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x00], # |
    0x7D: [0x00, 0x70, 0x10, 0x0C, 0x10, 0x10, 0x70, 0x00], # }
    0x7E: [0x00, 0x14, 0x28, 0x00, 0x00, 0x00, 0x00, 0x00], # ~
    0x7F: [0x3C, 0x42, 0x99, 0xA1, 0xA1, 0x99, 0x42, 0x3C], # (c)
}

ZX_PALETTE_NORMAL = [
    (0, 0, 0),
    (0, 0, 0xD7),
    (0xD7, 0, 0),
    (0xD7, 0, 0xD7),
    (0, 0xD7, 0),
    (0, 0xD7, 0xD7),
    (0xD7, 0xD7, 0),
    (0xD7, 0xD7, 0xD7),
]
ZX_PALETTE_BRIGHT = [
    (0, 0, 0),
    (0, 0, 0xFF),
    (0xFF, 0, 0),
    (0xFF, 0, 0xFF),
    (0, 0xFF, 0),
    (0, 0xFF, 0xFF),
    (0xFF, 0xFF, 0),
    (0xFF, 0xFF, 0xFF),
]


def zx_attr_rgb(attr: int):
    bright = (attr & 0x40) != 0
    pal = ZX_PALETTE_BRIGHT if bright else ZX_PALETTE_NORMAL
    ink = pal[attr & 0x07]
    paper = pal[(attr >> 3) & 0x07]
    return ink, paper


def load_skool_memory(skool_path: str):
    mem = bytearray(65536)
    filled = bytearray(65536)
    with open(skool_path, "r", encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^[a-z* ]\$([0-9A-Fa-f]{4})\s+(DEFB|DEFW|DEFS|DEFM)\s+(.*)", line)
            if not m:
                continue
            addr = int(m.group(1), 16)
            op = m.group(2)
            rest = m.group(3).split(";")[0].strip()
            if op == "DEFB":
                for tok in rest.split(","):
                    t = tok.strip()
                    if t.startswith("$"):
                        mem[addr] = int(t[1:], 16)
                    elif t.startswith("%"):
                        mem[addr] = int(t[1:], 2)
                    elif t.isdigit():
                        mem[addr] = int(t)
                    else:
                        continue
                    filled[addr] = 1
                    addr += 1
            elif op == "DEFW":
                for tok in rest.split(","):
                    t = tok.strip()
                    if t.startswith("$"):
                        v = int(t[1:], 16)
                        mem[addr] = v & 0xFF
                        mem[addr + 1] = (v >> 8) & 0xFF
                        filled[addr] = filled[addr + 1] = 1
                        addr += 2
    return mem, filled


def unpack_zx_rle(mem: bytearray, addr: int):
    out = []
    while True:
        fetch = mem[addr]
        addr += 1
        if fetch == 0 and fetch == mem[addr]:
            break
        if fetch & 0x80:
            val = fetch & 0x7F
            cnt = mem[addr]
            addr += 1
            out.extend([val] * cnt)
        else:
            out.append(fetch)
    return out


def extract_loading_screen(mem: bytearray):
    bitmap = bytearray(6144)
    for y in range(192):
        # ZX Spectrum video RAM interleave: 010 b7b6 y2y1y0 y5y4y3 col(5)
        hi = 0x40 | ((y & 0xC0) >> 3) | (y & 0x07)
        lo = ((y & 0x38) << 2)
        src = ((hi << 8) | lo)
        dst = y * 32
        bitmap[dst:dst + 32] = mem[src:src + 32]
    attrs = bytes(mem[0x5800:0x5B00])
    return bytes(bitmap), attrs


def extract_background(mem: bytearray, filled: bytearray, bg_index: int):
    # bg_index in (1, 2, 3)
    base = 0x602B + (bg_index - 1) * 0x12
    udgs = [bytes(8)] * 128  # top 4 rows (HUD header)
    for band in range(4):
        udg_addr = mem[base + band * 4] + mem[base + band * 4 + 1] * 256
        pos_addr = mem[base + band * 4 + 2] + mem[base + band * 4 + 3] * 256
        tiles = unpack_zx_rle(mem, pos_addr)
        assert len(tiles) == 128, f"BG {bg_index} band {band} len={len(tiles)}"
        for t in tiles:
            a = udg_addr + t * 8
            assert all(filled[a + k] for k in range(8)), f"Missing tile {t} at ${a:04X}"
            udgs.append(bytes(mem[a:a + 8]))
    while len(udgs) < 768:
        udgs.append(bytes(8))
    attr_addr = mem[base + 0x10] + mem[base + 0x11] * 256
    attrs = bytes(unpack_zx_rle(mem, attr_addr))
    assert len(attrs) == 768, f"BG {bg_index} attrs len={len(attrs)}"

    bitmap = bytearray(6144)
    for row in range(24):
        for col in range(32):
            tile = udgs[row * 32 + col]
            for py in range(8):
                bitmap[(row * 8 + py) * 32 + col] = tile[py]
    return bytes(bitmap), attrs


def extract_fighter_frames(mem: bytearray):
    """
    Pack all 59 ZX Spectrum fighter frames into a compact binary blob.
    Wait: for each frame (0..58), record piece list matching Frame_0..Frame_58:
    Header per frame: [pieceCount (u8), frameWidth (u8), frameHeight (u8)]
    Per piece: [pieceX (u8), pieceY (u8), byteWidth (u8), scanlineCount (u8)]
    Per scanline: [indent (u8), byteCount (u8), bytes...]
    Also maintain a 59 x u32 offset table at the start of the blob!
    """
    table_offsets = []
    payload = bytearray()
    for f in range(0x3B):
        table_offsets.append(len(payload))
        ptr = mem[0xC440 + f * 2] + mem[0xC440 + f * 2 + 1] * 256
        addr = (0x44CC + ptr) & 0xFFFF
        cnt = mem[addr]
        fw = mem[addr + 1]
        fh = mem[addr + 2]
        payload.extend((cnt, fw, fh))
        cur = addr + 3
        for _ in range(cnt):
            px = mem[cur]
            py = mem[cur + 1]
            skip = mem[cur + 2] + mem[cur + 3] * 256
            bw = mem[cur + 4]
            sc = cur + 5
            scanlines = []
            while mem[sc] != 0:
                ctrl = mem[sc]
                bc = ctrl & 0x07
                indent = ((ctrl >> 3) & 0x07) if (ctrl & 0x40) else 0
                sc += 1
                data = bytes(mem[sc:sc + bc])
                sc += bc
                scanlines.append((indent, data))
            assert len(scanlines) < 256
            payload.extend((px, py, bw, len(scanlines)))
            for indent, data in scanlines:
                payload.append(indent)
                payload.append(len(data))
                payload.extend(data)
            cur += 4 + skip
    blob = bytearray()
    for off in table_offsets:
        blob.extend(struct.pack("<I", off + 59 * 4))
    blob.extend(payload)
    return bytes(blob)


def extract_c64_bull_frames(c64_src_dir: str):
    """
    Extract authentic 1985 Beam Software C64 Bull frames ($3B..$4C -> 18 slots)
    and convert each 72x42 C64 multicolor bull graphic into a 56x42 (7 bytes x 42 rows)
    1-bit ZX Spectrum ink+mask sprite pair!
    Output format: 18 frames, each 7*42 (ink) + 7*42 (mask, 1=keep bg, 0=clear) = 588 bytes.
    """
    def parse_asm_bytes(path: str):
        data = []
        with open(path, "r", encoding="utf-8") as f:
            for line in f:
                s = line.split(";")[0].strip()
                if s.startswith("!byte"):
                    for tok in s[5:].split(","):
                        t = tok.strip()
                        if t.startswith("$"):
                            data.append(int(t[1:], 16))
                        elif t.startswith("%"):
                            data.append(int(t[1:], 2))
                        elif t.isdigit():
                            data.append(int(t))
                elif s.startswith("!fill"):
                    c_s, v_s = [x.strip() for x in s[5:].split(",")]
                    c = int(c_s[1:], 16) if c_s.startswith("$") else int(c_s)
                    v = int(v_s[1:], 16) if v_s.startswith("$") else int(v_s)
                    data.extend([v] * c)
        return bytes(data)

    vic_blocks = {}
    def load_vic(fn, start_ptr):
        raw = parse_asm_bytes(os.path.join(c64_src_dir, "graphics", fn))
        for i in range(len(raw) // 64):
            vic_blocks[start_ptr + i] = raw[i * 64 : i * 64 + 63]

    load_vic("bull_sprites_c900.asm", 0x24)
    load_vic("bull_sprites_dc40.asm", 0x71)
    load_vic("bull_sprites_dc40_df00.asm", 0x7C)
    load_vic("bull_sprites_e000.asm", 0x80)
    load_vic("bull_sprites_e300.asm", 0x8C)

    # Parse frame_part_tables.asm
    rows = []
    cur = []
    with open(os.path.join(c64_src_dir, "shapes", "frame_part_tables.asm"), "r", encoding="utf-8") as f:
        for line in f:
            s = line.split(";")[0].strip()
            if s.startswith("frame_parts_") and cur:
                rows.append(cur)
                cur = []
            elif s.startswith("!byte"):
                for tok in s[5:].split(","):
                    t = tok.strip()
                    cur.append(int(t[1:], 16) if t.startswith("$") else int(t))
            elif s.startswith("!fill"):
                c_s, v_s = [x.strip() for x in s[5:].split(",")]
                c = int(c_s[1:], 16) if c_s.startswith("$") else int(c_s)
                v = int(v_s[1:], 16) if v_s.startswith("$") else int(v_s)
                cur.extend([v] * c)
    if cur:
        rows.append(cur)
    assert len(rows) == 9

    out = bytearray()
    for f in range(0x3B, 0x4D):
        # Decode C64 multicolor 36x42 pixels (each block is 12 mc-pixels x 21 scanlines; 3 cols x 2 lower rows)
        mc_grid = [[0] * 36 for _ in range(42)]
        for sr in range(2):
            for sc in range(3):
                ptr = rows[(sr + 1) * 3 + sc][f]
                blk = vic_blocks.get(ptr)
                if blk is None:
                    continue
                for y in range(21):
                    for bx in range(3):
                        b = blk[y * 3 + bx]
                        for k in range(4):
                            pair = (b >> (6 - k * 2)) & 0x03
                            mc_grid[sr * 21 + y][sc * 12 + bx * 4 + k] = pair

        # Expand 36 mc-pixels horizontally (56 ZX pixels from 72 hires pixels via x * 72 // 56)
        ink_bytes = bytearray(7 * 42)
        mask_bytes = bytearray([0xFF] * (7 * 42))
        for y in range(42):
            # Track alpha and ink across 56 px
            alpha = [0] * 56
            ink = [0] * 56
            for x in range(56):
                # Map 0..55 -> mc col 0..35 (note exit 1-col has body in cols 0..11)
                hires_x = min(71, int(round(x * 71.0 / 55.0)))
                mc_x = hires_x // 2
                pair = mc_grid[y][mc_x]
                alpha[x] = 1 if pair != 0 else 0
                if pair != 0:
                    # 10 (brown/main), 11 (white/horns/highlights), 01 (dark/shadow)
                    if pair == 1:
                        ink[x] = 1
                    elif pair == 3:
                        ink[x] = 0
                    else:
                        # pair == 2: bull body shading -> checkerboard / dark cross-hatch
                        ink[x] = 1 if ((x + y) & 1) else 0
            # Ensure strong 1-bit ZX outline on silhouette edges & horn/eye interior
            for x in range(56):
                if alpha[x]:
                    left_out = (x == 0 or alpha[x - 1] == 0)
                    right_out = (x == 55 or alpha[x + 1] == 0)
                    top_out = (y == 0)
                    bot_out = (y == 41)
                    if not top_out:
                        px_up = min(71, int(round(x * 71.0 / 55.0))) // 2
                        top_out = (mc_grid[y - 1][px_up] == 0)
                    if not bot_out:
                        px_dn = min(71, int(round(x * 71.0 / 55.0))) // 2
                        bot_out = (mc_grid[y + 1][px_dn] == 0)
                    if left_out or right_out or top_out or bot_out:
                        ink[x] = 1
            for byte_col in range(7):
                ib = 0
                mb = 0
                for bit in range(8):
                    px = byte_col * 8 + bit
                    if ink[px]:
                        ib |= (0x80 >> bit)
                    if not alpha[px]:
                        mb |= (0x80 >> bit)
                ink_bytes[y * 7 + byte_col] = ib
                mask_bytes[y * 7 + byte_col] = mb
        out.extend(ink_bytes)
        out.extend(mask_bytes)
    return bytes(out)


def write_png(path: str, w: int, h: int, rgba_bytes: bytes):
    raw = bytearray()
    stride = w * 4
    for y in range(h):
        raw.append(0)
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])
    comp = zlib.compress(bytes(raw), 6)
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", comp))
        f.write(chunk(b"IEND", b""))


def ula_to_rgba(bitmap: bytearray, attrs: bytearray, scale: int = 1):
    w = 256 * scale
    h = 192 * scale
    out = bytearray(w * h * 4)
    for y in range(192):
        cell_row = (y // 8) * 32
        row_off = y * 32
        for col in range(32):
            ink, paper = zx_attr_rgb(attrs[cell_row + col])
            b = bitmap[row_off + col]
            for bit in range(8):
                r, g, bl = ink if (b & (0x80 >> bit)) else paper
                px = col * 8 + bit
                for sy in range(scale):
                    yy = y * scale + sy
                    for sx in range(scale):
                        xx = px * scale + sx
                        idx = (yy * w + xx) * 4
                        out[idx] = r
                        out[idx + 1] = g
                        out[idx + 2] = bl
                        out[idx + 3] = 255
    return bytes(out)


def stamp_fighter_preview(bitmap: bytearray, mem: bytearray, frame_idx: int, x_px: int, y_px: int, facing_left: bool, is_p2: bool):
    """Exact port of ZX Spectrum $C36E / $8803 / $B500-$B900 fighter stamping for preview check."""
    ptr = mem[0xC440 + frame_idx * 2] + mem[0xC440 + frame_idx * 2 + 1] * 256
    addr = (0x44CC + ptr) & 0xFFFF
    cnt = mem[addr]
    cur = addr + 3
    for _ in range(cnt):
        py = mem[cur + 1]
        skip = mem[cur + 2] + mem[cur + 3] * 256
        sc = cur + 5
        scanlines = []
        while mem[sc] != 0:
            ctrl = mem[sc]
            bc = ctrl & 0x07
            indent = ((ctrl >> 3) & 0x07) if (ctrl & 0x40) else 0
            sc += 1
            scanlines.append((indent, list(mem[sc:sc + bc])))
            sc += bc
        # Build canonical 7-byte wide scanline buffer, applying P2 transform BEFORE mirror
        start_y = (190 - len(scanlines)) if py == 0xFF else (y_px + py)
        for li, (indent, data) in enumerate(scanlines):
            sy = start_y + li
            if not (0 <= sy < 192):
                continue
            buf = [0] * 7
            tx_base = 0xB800 if (li % 2 == 0) else 0xB900
            for idx_b, raw_b in enumerate(data):
                col_b = indent + idx_b
                if 0 <= col_b < 7:
                    b = mem[tx_base + raw_b] if is_p2 else raw_b
                    buf[col_b] = b
            # Compute mask on unshifted canonical row bytes just like plot_fighter_run
            # or reverse bits if facing_left
            row_bytes = [0] * 7
            if facing_left:
                src_start = indent
                src_end = indent + len(data)
                if len(data) == 1:
                    c_idx = 6 - src_start
                    rb = mem[0xB700 + buf[src_start]]
                    mask = mem[0xB500 + rb] | mem[0xB600 + rb]
                    row_bytes[c_idx] = rb
                    row_mask = [0xFF] * 7
                    row_mask[c_idx] = mask
                else:
                    row_mask = [0xFF] * 7
                    rev = [mem[0xB700 + buf[c]] for c in range(src_start, src_end)]
                    rev.reverse()
                    new_indent = 7 - src_start - len(data)
                    for k, rb in enumerate(rev):
                        c_idx = new_indent + k
                        if not (0 <= c_idx < 7):
                            continue
                        row_bytes[c_idx] = rb
                        if k == 0 and k == len(rev) - 1:
                            row_mask[c_idx] = mem[0xB500 + rb] | mem[0xB600 + rb]
                        elif k == 0:
                            row_mask[c_idx] = mem[0xB500 + rb]
                        elif k == len(rev) - 1:
                            row_mask[c_idx] = mem[0xB600 + rb]
                        else:
                            row_mask[c_idx] = 0x00
            else:
                row_mask = [0xFF] * 7
                if len(data) == 1:
                    c_idx = indent
                    if 0 <= c_idx < 7:
                        rb = buf[c_idx]
                        row_bytes[c_idx] = rb
                        row_mask[c_idx] = mem[0xB500 + rb] | mem[0xB600 + rb]
                else:
                    for k in range(len(data)):
                        c_idx = indent + k
                        if not (0 <= c_idx < 7):
                            continue
                        rb = buf[c_idx]
                        row_bytes[c_idx] = rb
                        if k == 0:
                            row_mask[c_idx] = mem[0xB500 + rb]
                        elif k == len(data) - 1:
                            row_mask[c_idx] = mem[0xB600 + rb]
                        else:
                            row_mask[c_idx] = 0x00
            # Shift sub-byte by x_px & 7 cleanly across 8 bytes
            shift = x_px & 7
            byte_x = x_px >> 3
            s_data = [0] * 8
            s_mask = [0xFF] * 8
            for c_idx in range(7):
                d = row_bytes[c_idx]
                m = row_mask[c_idx]
                s_data[c_idx] |= (d >> shift)
                # Shift mask cleanly preserving 1s outside sprite silhouette
                m_hi = (m >> shift) | (0xFF00 >> shift & 0xFF) if shift > 0 else m
                if shift == 0:
                    s_mask[c_idx] &= m
                else:
                    m16 = ((m << 8) | 0xFF) >> shift
                    hi_m = (m16 >> 8) | ((0xFF << (8 - shift)) & 0xFF)
                    lo_m = (m16 & 0xFF) | ((0xFF >> shift) & 0xFF)
                    s_mask[c_idx] &= hi_m
                    s_mask[c_idx + 1] &= lo_m
                    s_data[c_idx + 1] |= ((d << (8 - shift)) & 0xFF)
            for k in range(8):
                cx = byte_x + k
                if 0 <= cx < 32:
                    pos = sy * 32 + cx
                    bitmap[pos] = (bitmap[pos] & s_mask[k]) | s_data[k]
        cur += 4 + skip


def print_text_preview(bitmap: bytearray, text: str, col: int, y_px: int):
    for i, ch in enumerate(text):
        code = ord(ch)
        glyph = ZX_ROM_FONT.get(code, ZX_ROM_FONT[0x20])
        c = col + i
        if not (0 <= c < 32):
            continue
        for r in range(8):
            sy = y_px + r
            if 0 <= sy < 192:
                bitmap[sy * 32 + c] = (bitmap[sy * 32 + c] & ~0xFF) | glyph[r]


def b64_swift_chunks(raw: bytes, indent: str = "        "):
    s = base64.b64encode(raw).decode("ascii")
    lines = [s[i:i + 96] for i in range(0, len(s), 96)]
    return "\n".join(f'{indent}"{ln}"' + (" +" if i < len(lines) - 1 else "") for i, ln in enumerate(lines))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", help="Optional directory to write 4x PNG visual verification sheets")
    args = parser.parse_args()

    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    skool_path = os.path.join(repo_root, "REFERENCE", "wayoftheexplodingfist", "sources", "wotef.skool")
    c64_src = os.path.join(repo_root, "REFERENCE", "c64_games", "exploding_fist", "v2", "src")
    out_swift = os.path.join(repo_root, "Sources", "ExplodingFistCore", "ZXSpectrumAssets.swift")

    mem, filled = load_skool_memory(skool_path)
    assert sum(filled[0x4000:0x5B00]) == 6912, "Missing loading screen bytes!"

    loading_bm, loading_attr = extract_loading_screen(mem)
    bg1_bm, bg1_attr = extract_background(mem, filled, 1)
    bg2_bm, bg2_attr = extract_background(mem, filled, 2)
    bg3_bm, bg3_attr = extract_background(mem, filled, 3)

    left_mask = bytes(mem[0xB500:0xB600])
    right_mask = bytes(mem[0xB600:0xB700])
    bit_reverse = bytes(mem[0xB700:0xB800])
    first_tx = bytes(mem[0xB800:0xB900])
    second_tx = bytes(mem[0xB900:0xBA00])

    yin_full = bytes(mem[0x928A:0x92AA])
    yin_half = bytes(mem[0x92AA:0x92CA])

    frames_blob = extract_fighter_frames(mem)
    bull_blob = extract_c64_bull_frames(c64_src)

    font_blob = bytearray()
    for code in range(0x20, 0x80):
        font_blob.extend(ZX_ROM_FONT[code])

    swift_src = f'''import Foundation

/// Authentic 1985 ZX Spectrum & Beam Software binary artwork extracted deterministically
/// via `tools/extract_zx_assets.py` from `wotef.skool` and `bull_sprites_*.asm`.
public enum ZXSpectrumAssets {{
    /// Native Sinclair 16-colour ULA palette (`0..7` normal, `8..15` bright).
    public static let paletteRGBA: [(UInt8, UInt8, UInt8)] = [
        (0x00, 0x00, 0x00), (0x00, 0x00, 0xD7), (0xD7, 0x00, 0x00), (0xD7, 0x00, 0xD7),
        (0x00, 0xD7, 0x00), (0x00, 0xD7, 0xD7), (0xD7, 0xD7, 0x00), (0xD7, 0xD7, 0xD7),
        (0x00, 0x00, 0x00), (0x00, 0x00, 0xFF), (0xFF, 0x00, 0x00), (0xFF, 0x00, 0xFF),
        (0x00, 0xFF, 0x00), (0x00, 0xFF, 0xFF), (0xFF, 0xFF, 0x00), (0xFF, 0xFF, 0xFF)
    ]

    public struct ScreenAsset: Sendable {{
        public let bitmap: [UInt8]     // 6144 bytes (32 * 192)
        public let attributes: [UInt8] // 768 bytes (32 * 24)
    }}

    public struct LookupTables: Sendable {{
        public let leftMask: [UInt8]         // $B500 (256)
        public let rightMask: [UInt8]        // $B600 (256)
        public let bitReverse: [UInt8]       // $B700 (256)
        public let firstTransform: [UInt8]   // $B800 (256)
        public let secondTransform: [UInt8]  // $B900 (256)
    }}

    public struct PieceScanline: Sendable {{
        public let indent: Int
        public let bytes: [UInt8]
    }}

    public struct FighterPiece: Sendable {{
        public let pieceX: Int
        public let pieceY: Int
        public let byteWidth: Int
        public let scanlines: [PieceScanline]
    }}

    public struct FighterFrame: Sendable {{
        public let widthUnits: Int
        public let height: Int
        public let pieces: [FighterPiece]
    }}

    public struct BullFrame: Sendable {{
        /// 7 bytes * 42 rows = 294 bytes
        public let ink: [UInt8]
        /// 7 bytes * 42 rows = 294 bytes (1 = preserve background, 0 = mask)
        public let mask: [UInt8]
    }}

    public static let loadingScreen: ScreenAsset = {{
        let bm = Array(Data(base64Encoded: loadingBitmapB64)!)
        let at = Array(Data(base64Encoded: loadingAttrB64)!)
        return ScreenAsset(bitmap: bm, attributes: at)
    }}()

    /// 3 authentic ZX Spectrum backgrounds: [0] = Great Buddha, [1] = Mt Fuji & Torii, [2] = Indoor Dojo.
    public static let backgrounds: [ScreenAsset] = [
        ScreenAsset(bitmap: Array(Data(base64Encoded: bg1BitmapB64)!), attributes: Array(Data(base64Encoded: bg1AttrB64)!)),
        ScreenAsset(bitmap: Array(Data(base64Encoded: bg2BitmapB64)!), attributes: Array(Data(base64Encoded: bg2AttrB64)!)),
        ScreenAsset(bitmap: Array(Data(base64Encoded: bg3BitmapB64)!), attributes: Array(Data(base64Encoded: bg3AttrB64)!))
    ]

    public static let tables: LookupTables = {{
        let raw = Array(Data(base64Encoded: tablesB64)!)
        return LookupTables(
            leftMask: Array(raw[0..<256]),
            rightMask: Array(raw[256..<512]),
            bitReverse: Array(raw[512..<768]),
            firstTransform: Array(raw[768..<1024]),
            secondTransform: Array(raw[1024..<1280])
        )
    }}()

    /// All 59 ZX Spectrum fighter frames (`0x00...0x3A`).
    public static let fighterFrames: [FighterFrame] = {{
        let blob = Array(Data(base64Encoded: fighterFramesB64)!)
        var result: [FighterFrame] = []
        result.reserveCapacity(59)
        for f in 0..<59 {{
            let offIdx = f * 4
            var c = Int(blob[offIdx]) | (Int(blob[offIdx + 1]) << 8) | (Int(blob[offIdx + 2]) << 16) | (Int(blob[offIdx + 3]) << 24)
            let pCount = Int(blob[c]); c += 1
            let fw = Int(blob[c]); c += 1
            let fh = Int(blob[c]); c += 1
            var pieces: [FighterPiece] = []
            pieces.reserveCapacity(pCount)
            for _ in 0..<pCount {{
                let px = Int(blob[c]); c += 1
                let py = Int(blob[c]); c += 1
                let bw = Int(blob[c]); c += 1
                let scCount = Int(blob[c]); c += 1
                var lines: [PieceScanline] = []
                lines.reserveCapacity(scCount)
                for _ in 0..<scCount {{
                    let ind = Int(blob[c]); c += 1
                    let len = Int(blob[c]); c += 1
                    let bs = Array(blob[c..<(c + len)])
                    c += len
                    lines.append(PieceScanline(indent: ind, bytes: bs))
                }}
                pieces.append(FighterPiece(pieceX: px, pieceY: py, byteWidth: bw, scanlines: lines))
            }}
            result.append(FighterFrame(widthUnits: fw, height: fh, pieces: pieces))
        }}
        return result
    }}()

    /// 18 Charging Bull frames covering frame indices `0x3B...0x4C`.
    public static let bullFrames: [BullFrame] = {{
        let blob = Array(Data(base64Encoded: bullFramesB64)!)
        var out: [BullFrame] = []
        out.reserveCapacity(18)
        for i in 0..<18 {{
            let base = i * 588
            out.append(BullFrame(
                ink: Array(blob[base..<(base + 294)]),
                mask: Array(blob[(base + 294)..<(base + 588)])
            ))
        }}
        return out
    }}()

    /// 16x16 ZX Spectrum Yin-Yang UDGs (`$928A` full, `$92AA` half), 32 bytes each (row-major 2x2 of 8x8 chars: TL, TR, BL, BR).
    public static let yinYangFull: [UInt8] = Array(Data(base64Encoded: yinFullB64)!)
    public static let yinYangHalf: [UInt8] = Array(Data(base64Encoded: yinHalfB64)!)

    /// Sinclair ZX Spectrum 48K ROM font (`0x20...0x7F`, 96 chars * 8 bytes).
    public static let romFont: [UInt8] = Array(Data(base64Encoded: romFontB64)!)

    private static let loadingBitmapB64: String =
{b64_swift_chunks(loading_bm)}

    private static let loadingAttrB64: String =
{b64_swift_chunks(loading_attr)}

    private static let bg1BitmapB64: String =
{b64_swift_chunks(bg1_bm)}

    private static let bg1AttrB64: String =
{b64_swift_chunks(bg1_attr)}

    private static let bg2BitmapB64: String =
{b64_swift_chunks(bg2_bm)}

    private static let bg2AttrB64: String =
{b64_swift_chunks(bg2_attr)}

    private static let bg3BitmapB64: String =
{b64_swift_chunks(bg3_bm)}

    private static let bg3AttrB64: String =
{b64_swift_chunks(bg3_attr)}

    private static let tablesB64: String =
{b64_swift_chunks(left_mask + right_mask + bit_reverse + first_tx + second_tx)}

    private static let fighterFramesB64: String =
{b64_swift_chunks(frames_blob)}

    private static let bullFramesB64: String =
{b64_swift_chunks(bull_blob)}

    private static let yinFullB64: String = "{base64.b64encode(yin_full).decode("ascii")}"
    private static let yinHalfB64: String = "{base64.b64encode(yin_half).decode("ascii")}"

    private static let romFontB64: String =
{b64_swift_chunks(bytes(font_blob))}
}}
'''
    with open(out_swift, "w", encoding="utf-8") as f:
        f.write(swift_src)
    print(f"Wrote {out_swift} ({len(swift_src)} chars)")

    if args.preview:
        os.makedirs(args.preview, exist_ok=True)
        # 1. Loading screen
        write_png(os.path.join(args.preview, "00_loading.png"), 1024, 768,
                  ula_to_rgba(bytearray(loading_bm), bytearray(loading_attr), scale=4))
        # 2. BG1 + HUD + YinYangs + P1 stance & P2 punch
        for idx, (bm, at, name, f1_frame) in enumerate([
            (bg1_bm, bg1_attr, "01_bg1_buddha.png", 6),
            (bg2_bm, bg2_attr, "02_bg2_fuji.png", 10),
            (bg3_bm, bg3_attr, "03_bg3_dojo.png", 5),
        ]):
            screen_bm = bytearray(bm)
            screen_at = bytearray(at)
            # Authentic HUD
            print_text_preview(screen_bm, "  1200", 1, 0)
            print_text_preview(screen_bm, "   28", 11, 0)
            print_text_preview(screen_bm, "   800", 22, 0)
            print_text_preview(screen_bm, "1 PLAYER", 1, 25)
            print_text_preview(screen_bm, " 18500", 10, 25)
            print_text_preview(screen_bm, "2ND DAN", 1, 34)
            # Yin-Yang test: col 4 y=8 (full) + col 26 y=8 (half), row-major TL, TR, BL, BR
            for cell_i, (cx, cy) in enumerate([(4, 8), (5, 8), (4, 16), (5, 16)]):
                for r in range(8):
                    screen_bm[(cy + r) * 32 + cx] = yin_full[cell_i * 8 + r]
            for cell_i, (cx, cy) in enumerate([(26, 8), (27, 8), (26, 16), (27, 16)]):
                for r in range(8):
                    screen_bm[(cy + r) * 32 + cx] = yin_half[cell_i * 8 + r]
            stamp_fighter_preview(screen_bm, mem, 0, 64, 120, facing_left=False, is_p2=False)
            stamp_fighter_preview(screen_bm, mem, f1_frame, 120, 114 if f1_frame == 10 else 120, facing_left=True, is_p2=True)
            write_png(os.path.join(args.preview, name), 1024, 768, ula_to_rgba(screen_bm, screen_at, scale=4))

        # 3. Bull bonus preview on BG1
        screen_bm = bytearray(bg1_bm)
        stamp_fighter_preview(screen_bm, mem, 0x0D, 64, 120, facing_left=False, is_p2=False)
        bull0 = bull_blob[0:588]  # frame 0x3B
        bull_ink, bull_mask = bull0[:294], bull0[294:]
        bx = 148
        by = 146
        byte_x = bx >> 3
        sh = bx & 7
        for y in range(42):
            sy = by + y
            for c in range(7):
                d = bull_ink[y * 7 + c]
                m = bull_mask[y * 7 + c]
                if byte_x + c < 32:
                    screen_bm[sy * 32 + byte_x + c] = (screen_bm[sy * 32 + byte_x + c] & (m >> sh | (0xFF00 >> sh & 0xFF if sh else 0))) | (d >> sh)
                if sh and byte_x + c + 1 < 32:
                    m2 = ((m << (8 - sh)) & 0xFF) | (0xFF >> sh)
                    screen_bm[sy * 32 + byte_x + c + 1] = (screen_bm[sy * 32 + byte_x + c + 1] & m2) | ((d << (8 - sh)) & 0xFF)
        write_png(os.path.join(args.preview, "04_bull.png"), 1024, 768, ula_to_rgba(screen_bm, bytearray(bg1_attr), scale=4))

        # 4. Font sheet preview
        fbm = bytearray(6144)
        fat = bytearray([0x47] * 768)
        for row_i in range(6):
            txt = "".join(chr(0x20 + row_i * 16 + j) for j in range(16))
            print_text_preview(fbm, txt, 4, 24 + row_i * 16)
        write_png(os.path.join(args.preview, "05_font_sheet.png"), 512, 384, ula_to_rgba(fbm, fat, scale=2))
        print(f"Wrote previews to {args.preview}")


if __name__ == "__main__":
    main()
