#!/usr/bin/env python3
"""
Generates 10 crisp 3x2 (1536x1024) ZX Spectrum silhouette pose-guide sheets
plus 1 bull_sheet.png and frame_anchors.json for Nano Banana sprite generation.
"""

import json
import os
import sys

from PIL import Image

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(REPO_ROOT, "tools"))
import extract_zx_assets as ex

FIGHTER_GROUPS = [
    [0x00, 0x01, 0x02, 0x03, 0x30, 0x31],  # Sheet 0: Stance & Walk A
    [0x32, 0x33, 0x0C, 0x0D, 0x0E, 0x23],  # Sheet 1: Walk B, Crouch, Crouch Punch, Blocks
    [0x06, 0x07, 0x13, 0x04, 0x18, 0x1E],  # Sheet 2: Punches & Kick Wind-Ups
    [0x08, 0x05, 0x0B, 0x19, 0x09, 0x0A],  # Sheet 3: Forward Kicks & Flying Kick
    [0x0F, 0x10, 0x34, 0x39, 0x11, 0x22],  # Sheet 4: Foot Sweeps & Roundhouse Wind-Ups
    [0x12, 0x1B, 0x1C, 0x1D, 0x1F, 0x24],  # Sheet 5: Roundhouse Behind, About Turn, Spin Back Kick
    [0x14, 0x15, 0x16, 0x17, 0x20, 0x3A],  # Sheet 6: Somersault Aerial Cycle & Flying Kick Peak
    [0x29, 0x2A, 0x2B, 0x2C, 0x25, 0x26],  # Sheet 7: Knockback Fall & Collapse A
    [0x27, 0x28, 0x2D, 0x2E, 0x2F, 0x1A],  # Sheet 8: Face-Down Collapse, Gut Recoil, Attention
    [0x21, 0x35, 0x36, 0x37, 0x38, 0x00],  # Sheet 9: Bows, Ceremony, Spare
]

BULL_GROUP = [0x3B, 0x3C, 0x3D, 0x3E, 0x42, 0x40]


def decode_fighter_no_shadow(mem, frame_idx: int):
    """Decodes non-shadow fighter pieces (`piece_y != 0xFF`) onto a 56x70 boolean silhouette."""
    ptr = mem[0xC440 + frame_idx * 2] + mem[0xC440 + frame_idx * 2 + 1] * 256
    addr = (0x44CC + ptr) & 0xFFFF
    cnt = mem[addr]
    cur = addr + 3
    grid = [[False] * 56 for _ in range(70)]
    min_x, min_y, max_x, max_y = 56, 70, -1, -1
    has_shadow = False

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
            scanlines.append((indent, list(mem[sc : sc + bc])))
            sc += bc
        cur += 4 + skip

        if py == 0xFF:
            has_shadow = True
            continue

        # Build scanline mask: fill interior between leftMask & rightMask + black ink pixels
        for li, (indent, data) in enumerate(scanlines):
            y = py + li
            if not (0 <= y < 70) or not data:
                continue
            for k, b in enumerate(data):
                cx_byte = indent + k
                if not (0 <= cx_byte < 7):
                    continue
                if len(data) == 1:
                    m = mem[0xB500 + b] | mem[0xB600 + b]
                elif k == 0:
                    m = mem[0xB500 + b]
                elif k == len(data) - 1:
                    m = mem[0xB600 + b]
                else:
                    m = 0x00
                # Silhouette = ink bit OR mask-cleared bit (~m)
                sil = (b | (~m & 0xFF)) & 0xFF
                for bit in range(8):
                    if sil & (0x80 >> bit):
                        px = cx_byte * 8 + bit
                        grid[y][px] = True
                        min_x = min(min_x, px)
                        max_x = max(max_x, px)
                        min_y = min(min_y, y)
                        max_y = max(max_y, y)
    return grid, (min_x, min_y, max_x, max_y), has_shadow


def main():
    out_dir = "/tmp/ef_guides"
    os.makedirs(out_dir, exist_ok=True)
    skool = os.path.join(REPO_ROOT, "REFERENCE", "wayoftheexplodingfist", "sources", "wotef.skool")
    c64_src = os.path.join(REPO_ROOT, "REFERENCE", "c64_games", "exploding_fist", "v2", "src")
    mem, _ = ex.load_skool_memory(skool)

    anchors = {}
    for f in range(59):
        grid, bbox, has_shadow = decode_fighter_no_shadow(mem, f)
        anchors[str(f)] = {
            "hex": f"0x{f:02X}",
            "minX": bbox[0],
            "minY": bbox[1],
            "maxX": bbox[2],
            "maxY": bbox[3],
            "hasShadow": has_shadow,
            "airborne": bool(has_shadow or bbox[3] < 58),
        }

    with open(os.path.join(out_dir, "frame_anchors.json"), "w") as fp:
        json.dump({"groups": FIGHTER_GROUPS, "bull_group": BULL_GROUP, "frames": anchors}, fp, indent=2)

    cw, ch = 512, 512
    scale = 6  # 56*6 = 336, 70*6 = 420 -> generous green border around every sprite
    ox = (cw - 56 * scale) // 2
    oy = (ch - 70 * scale) // 2

    for s_idx, group in enumerate(FIGHTER_GROUPS):
        img = Image.new("RGB", (cw * 3, ch * 2), (0, 255, 0))
        px = img.load()
        for ci, f in enumerate(group):
            gx, gy = (ci % 3) * cw, (ci // 3) * ch
            grid, _, _ = decode_fighter_no_shadow(mem, f)
            for y in range(70):
                for x in range(56):
                    if grid[y][x]:
                        for dy in range(scale):
                            for dx in range(scale):
                                px[gx + ox + x * scale + dx, gy + oy + y * scale + dy] = (16, 16, 20)
        out_p = os.path.join(out_dir, f"sheet_{s_idx}.png")
        img.save(out_p)
        print("wrote", out_p)

    # Generate bull_sheet.png
    bull_blob = ex.extract_c64_bull_frames(c64_src)
    b_scale = 7  # 56*7 = 392, 42*7 = 294
    box_x = (cw - 56 * b_scale) // 2
    box_y = (ch - 42 * b_scale) // 2
    b_img = Image.new("RGB", (cw * 3, ch * 2), (0, 255, 0))
    b_px = b_img.load()
    for ci, bf in enumerate(BULL_GROUP):
        gx, gy = (ci % 3) * cw, (ci // 3) * ch
        b_idx = bf - 0x3B
        data = bull_blob[b_idx * 588 : (b_idx + 1) * 588]
        ink = data[:294]
        mask = data[294:]
        for y in range(42):
            for byte_col in range(7):
                m = mask[y * 7 + byte_col]
                ib = ink[y * 7 + byte_col]
                for bit in range(8):
                    # Draw black silhouette where opaque (`mask` bit == 0 or ink bit == 1)
                    if ((m & (0x80 >> bit)) == 0) or (ib & (0x80 >> bit)):
                        x = byte_col * 8 + bit
                        col = (16, 12, 10) if (ib & (0x80 >> bit)) else (75, 48, 34)
                        for dy in range(b_scale):
                            for dx in range(b_scale):
                                b_px[gx + box_x + x * b_scale + dx, gy + box_y + y * b_scale + dy] = col
    b_out = os.path.join(out_dir, "bull_sheet.png")
    b_img.save(b_out)
    print("wrote", b_out)


if __name__ == "__main__":
    main()
