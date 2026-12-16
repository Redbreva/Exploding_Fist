#!/usr/bin/env python3
"""
Builds all Hi-Res (v1.0) assets in Sources/ExplodingFistApp/Resources/HiRes/
from the verified Nano Banana generated images + frame_anchors.json:
  - bg1_buddha.jpg, bg2_fuji.jpg, bg3_dojo.jpg, title_hires.jpg (1024x768)
  - p1_atlas.png, p2_atlas.png (1792x2240 RGBA = 8x8 cells of 224x280)
  - bull_atlas.png (840x448 RGBA = 3x2 cells of 280x224)
Plus writes verification contact sheets & composite previews to /tmp/ef_hires_check/.
"""

import json
import os
from collections import deque

import numpy as np
from PIL import Image, ImageOps

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BRAIN_DIR = "/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8"
OUT_DIR = os.path.join(REPO_ROOT, "Sources", "ExplodingFistApp", "Resources", "HiRes")
VERIFY_DIR = "/tmp/ef_hires_check"
ANCHORS_PATH = "/tmp/ef_guides/frame_anchors.json"

CELL_W, CELL_H = 224, 280
ATLAS_COLS, ATLAS_ROWS = 8, 8

BULL_CELL_W, BULL_CELL_H = 280, 224

BACKDROPS = {
    "bg1_buddha.jpg": "courtyard_without_fighters_1797422020386.jpg",
    "bg2_fuji.jpg": "courtyard_no_fighter_1797422018908.jpg",
    "bg3_dojo.jpg": "dojo_empty_floor_1797422019539.jpg",
    "title_hires.jpg": "exploding_fist_title_4x3_1797422027957.jpg",
}

P1_SHEETS = {
    0: "fighter_left_walk_sheet_0_1797422074545.jpg",
    1: "fighter_sheet_1_1797422076151.jpg",
    2: "black_gi_fighter_sheet_2_v2_1797422105991.jpg",
    3: "black_gi_fighter_sheet_3_1797422076969.jpg",
    4: "left_fighter_sheet_4_1797422081403.jpg",
    # Optional future drop-ins when Nano Banana quota resets:
    # 5: "black_gi_fighter_sheet_5.jpg",
    6: "black_gi_fighter_sheet_6_1797422131285.jpg",
    # 7: "black_gi_fighter_sheet_7.jpg",
    8: "black_gi_fighter_sheet_8_v2_1797422164018.jpg",
    # 9: "black_gi_fighter_sheet_9.jpg",
}

BULL_SHEET = "bull_sprite_sheet_1797422064248.jpg"


def chroma_key_cell(rgb: np.ndarray) -> Image.Image:
    """Extracts a clean RGBA cutout from a #00FF00 green-screen cell with edge despill & despeckle."""
    r = rgb[:, :, 0].astype(np.int16)
    g = rgb[:, :, 1].astype(np.int16)
    b = rgb[:, :, 2].astype(np.int16)

    max_rb = np.maximum(r, b)
    greenness = g - max_rb

    # Smooth alpha matte
    alpha = np.ones_like(greenness, dtype=np.float32)
    bg_mask = (greenness >= 42) & (g >= 110)
    alpha[bg_mask] = 0.0
    ramp = (greenness > 12) & (~bg_mask) & (g >= 95)
    alpha[ramp] = np.clip((42.0 - greenness[ramp]) / 30.0, 0.0, 1.0)

    # Border-connected flood fill ensures interior areas never punch through
    h, w = alpha.shape
    non_fg = alpha < 0.85
    visited = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        if non_fg[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if non_fg[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if non_fg[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if non_fg[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and non_fg[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    # Any enclosed hole inside opaque body restores full alpha=1
    alpha[~visited] = 1.0

    # Despeckle small disconnected alpha islands (< 70 px)
    opaque = alpha > 0.12
    comp_vis = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(w):
            if opaque[y, x] and not comp_vis[y, x]:
                pts = [(y, x)]
                comp_vis[y, x] = True
                idx = 0
                while idx < len(pts):
                    cy, cx = pts[idx]
                    idx += 1
                    for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                        if 0 <= ny < h and 0 <= nx < w and opaque[ny, nx] and not comp_vis[ny, nx]:
                            comp_vis[ny, nx] = True
                            pts.append((ny, nx))
                if len(pts) < 70:
                    for py, px_i in pts:
                        alpha[py, px_i] = 0.0

    # Green spill suppression on semi-transparent / green-tinted edge pixels
    spill = (greenness > 2) & (alpha > 0)
    g_clean = g.copy()
    g_clean[spill] = np.minimum(g[spill], max_rb[spill] + 3)

    # Darken fringe slightly where alpha < 0.7 so JPEG green compression doesn't glow
    edge = (alpha > 0.0) & (alpha < 0.72)
    r_out = r.astype(np.float32)
    g_out = g_clean.astype(np.float32)
    b_out = b.astype(np.float32)
    r_out[edge] *= 0.85
    g_out[edge] *= 0.85
    b_out[edge] *= 0.85

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[:, :, 0] = np.clip(r_out, 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip(g_out, 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip(b_out, 0, 255).astype(np.uint8)
    out[:, :, 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def crop_to_content(im: Image.Image) -> Image.Image:
    bbox = im.getbbox()
    if bbox is None:
        return im
    return im.crop(bbox)


def fit_sprite_to_cell(im: Image.Image, anchor: dict, global_scale: float) -> Image.Image:
    """
    Scales the isolated sprite uniformly by `global_scale` (clamped to fit 224x280)
    and anchors its center-X and foot/body baseline to the ZX Spectrum frame bounds.
    """
    cropped = crop_to_content(im)
    sw, sh = cropped.size
    if sw <= 1 or sh <= 1:
        return Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))

    max_fit = min((CELL_W - 8) / sw, (CELL_H - 8) / sh)
    scale = min(global_scale, max_fit)
    nw = max(1, int(round(sw * scale)))
    nh = max(1, int(round(sh * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)

    # ZX anchor (56x70 scaled 4x -> 224x280)
    zx_cx = (anchor["minX"] + anchor["maxX"] + 1) * 2.0
    dx = max(4, min(CELL_W - nw - 4, int(round(zx_cx - nw * 0.5))))

    if anchor["airborne"]:
        zx_cy = (anchor["minY"] + anchor["maxY"] + 1) * 2.0
        dy = max(4, min(CELL_H - nh - 4, int(round(zx_cy - nh * 0.5))))
    else:
        # Grounded baseline fixed inside cell so stance/walk/crouch/sweep stay planted on floor!
        floor_y = 270
        dy = max(4, min(CELL_H - nh - 2, floor_y - nh))

    canvas = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    canvas.paste(resized, (dx, dy), resized)
    return canvas


def to_p2_cream_gi(im: Image.Image) -> Image.Image:
    """
    Converts Player 1's charcoal-black gi fabric cleanly into Player 2's warm
    hand-illustrated ivory/cream gi while preserving black ink outlines,
    black belt + gold stripes, warm skin tones, and hair!
    """
    arr = np.array(im).astype(np.float32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    alpha_mask = a > 10

    max_c = np.maximum(r, np.maximum(g, b))
    min_c = np.minimum(r, np.minimum(g, b))
    chroma = max_c - min_c
    lum = 0.299 * r + 0.587 * g + 0.114 * b

    # Protect warm skin & gold belt bars (warm hue) + deep charcoal outlines/hair/belt (low lum)
    is_warm = (r - b > 14.0) & (r >= g - 2.0)
    neutral_weight = np.clip((20.0 - chroma) / 10.0, 0.0, 1.0)
    neutral_weight[is_warm] = 0.0

    # Smooth lift starting above deep ink/hair/belt threshold (`lum >= 33`)
    gi_weight = np.clip((lum - 32.0) / 14.0, 0.0, 1.0) * neutral_weight
    gi_weight[~alpha_mask] = 0.0

    # Lift P1 charcoal range (~32..112) -> bright hand-shaded warm ivory/cream gi (~176..246)
    t = np.clip((lum - 32.0) / 76.0, 0.0, 1.0)
    cream_v = 176.0 + (t ** 0.58) * 70.0
    nr = cream_v * 1.02
    ng = cream_v * 0.98
    nb = cream_v * 0.89

    r_out = r * (1.0 - gi_weight) + nr * gi_weight
    g_out = g * (1.0 - gi_weight) + ng * gi_weight
    b_out = b * (1.0 - gi_weight) + nb * gi_weight

    out = np.stack([
        np.clip(r_out, 0, 255),
        np.clip(g_out, 0, 255),
        np.clip(b_out, 0, 255),
        a,
    ], axis=-1).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(VERIFY_DIR, exist_ok=True)

    with open(ANCHORS_PATH, "r") as fp:
        meta = json.load(fp)
    groups = meta["groups"]
    frames_meta = meta["frames"]

    # 1. Process 1024x768 4:3 Backdrops & Title
    for out_name, src_name in BACKDROPS.items():
        im = Image.open(os.path.join(BRAIN_DIR, src_name)).convert("RGB")
        fitted = ImageOps.fit(im, (1024, 768), method=Image.Resampling.LANCZOS)
        out_path = os.path.join(OUT_DIR, out_name)
        fitted.save(out_path, "JPEG", quality=92, optimize=True)
        print("wrote", out_path)

    # 2. Slice & chroma-key all generated P1 sheets
    raw_cutouts = {}
    for s_idx, src_name in P1_SHEETS.items():
        sheet_im = Image.open(os.path.join(BRAIN_DIR, src_name)).convert("RGB")
        sw, sh = sheet_im.size
        cw, ch = sw // 3, sh // 2
        arr = np.array(sheet_im)
        for ci, frame_id in enumerate(groups[s_idx]):
            col, row = ci % 3, ci // 3
            cell_rgb = arr[row * ch : (row + 1) * ch, col * cw : (col + 1) * cw]
            cutout = chroma_key_cell(cell_rgb)
            if frame_id not in raw_cutouts:
                raw_cutouts[frame_id] = cutout

    # Compute consistent global character scale from standing Frame 0 (~210 px tall inside 280 px cell)
    ref_crop = crop_to_content(raw_cutouts[0x00])
    global_scale = 208.0 / max(1, ref_crop.size[1])
    print(f"Reference stance cutout size={ref_crop.size}, global_scale={global_scale:.4f}")

    # 3. Synthesize fallbacks for any missing frames (from un-generated sheets 5, 7, 9)
    def derived(src_id: int, mirror_x: bool = False, rotate_deg: float = 0.0):
        im = crop_to_content(raw_cutouts[src_id])
        if mirror_x:
            im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if rotate_deg != 0.0:
            im = im.rotate(rotate_deg, resample=Image.Resampling.BICUBIC, expand=True)
        return im

    fallbacks = {
        # Sheet 5: Roundhouse Behind (mirrored High Side Kick) & Back Spin Kick (mirrored kicks)
        0x12: lambda: derived(0x0B, mirror_x=True),
        0x1B: lambda: derived(0x02, mirror_x=True),
        0x1C: lambda: derived(0x04, mirror_x=True),
        0x1D: lambda: derived(0x18, mirror_x=True),
        0x1F: lambda: derived(0x1E, mirror_x=True),
        0x24: lambda: derived(0x05, mirror_x=True),
        # Sheet 7: Knockback fall sequence & kneel collapse
        0x29: lambda: derived(0x2D, mirror_x=False),
        0x2A: lambda: derived(0x16, mirror_x=False),
        0x2B: lambda: derived(0x28, mirror_x=True, rotate_deg=-12.0),
        0x2C: lambda: derived(0x28, mirror_x=True),
        0x25: lambda: derived(0x2D, mirror_x=False),
        0x26: lambda: derived(0x2E, mirror_x=False),
        # Sheet 9: Bows & ceremony
        0x21: lambda: derived(0x2E, mirror_x=False),
        0x35: lambda: derived(0x1A, mirror_x=False),
        0x36: lambda: derived(0x1A, mirror_x=False),
        0x37: lambda: derived(0x2F, mirror_x=False),
        0x38: lambda: derived(0x2F, mirror_x=False),
    }

    p1_cells = {}
    p2_cells = {}
    for f in range(59):
        src = raw_cutouts[f] if f in raw_cutouts else fallbacks[f]()
        fitted_p1 = fit_sprite_to_cell(src, frames_meta[str(f)], global_scale)
        p1_cells[f] = fitted_p1
        p2_cells[f] = to_p2_cream_gi(fitted_p1)

    p1_atlas = Image.new("RGBA", (ATLAS_COLS * CELL_W, ATLAS_ROWS * CELL_H), (0, 0, 0, 0))
    p2_atlas = Image.new("RGBA", (ATLAS_COLS * CELL_W, ATLAS_ROWS * CELL_H), (0, 0, 0, 0))
    for f in range(59):
        cx, cy = (f % ATLAS_COLS) * CELL_W, (f // ATLAS_COLS) * CELL_H
        p1_atlas.paste(p1_cells[f], (cx, cy))
        p2_atlas.paste(p2_cells[f], (cx, cy))

    p1_out = os.path.join(OUT_DIR, "p1_atlas.png")
    p2_out = os.path.join(OUT_DIR, "p2_atlas.png")
    p1_atlas.save(p1_out, "PNG", optimize=True)
    p2_atlas.save(p2_out, "PNG", optimize=True)
    print("wrote", p1_out, p2_out)

    # 4. Slice, chroma-key, and pack Charging Bull atlas (3x2 cells of 280x224)
    bull_im = Image.open(os.path.join(BRAIN_DIR, BULL_SHEET)).convert("RGB")
    bw, bh = bull_im.size
    bcw, bch = bw // 3, bh // 2
    b_arr = np.array(bull_im)
    bull_atlas = Image.new("RGBA", (3 * BULL_CELL_W, 2 * BULL_CELL_H), (0, 0, 0, 0))
    bull_scale = None
    for idx in range(6):
        col, row = idx % 3, idx // 3
        cell_rgb = b_arr[row * bch : (row + 1) * bch, col * bcw : (col + 1) * bcw]
        cut = crop_to_content(chroma_key_cell(cell_rgb))
        if bull_scale is None:
            bull_scale = 232.0 / max(1, cut.size[0])
        s = min(bull_scale, (BULL_CELL_W - 8) / cut.size[0], (BULL_CELL_H - 8) / cut.size[1])
        nw, nh = max(1, int(round(cut.size[0] * s))), max(1, int(round(cut.size[1] * s)))
        res = cut.resize((nw, nh), Image.Resampling.LANCZOS)
        dx = (BULL_CELL_W - nw) // 2
        dy = BULL_CELL_H - 6 - nh
        bull_atlas.paste(res, (col * BULL_CELL_W + dx, row * BULL_CELL_H + dy), res)

    bull_out = os.path.join(OUT_DIR, "bull_atlas.png")
    bull_atlas.save(bull_out, "PNG", optimize=True)
    print("wrote", bull_out)

    # 5. Write visual verification composites
    p1_atlas.resize((896, 1120), Image.Resampling.LANCZOS).save(os.path.join(VERIFY_DIR, "p1_verify.png"))
    p2_atlas.resize((896, 1120), Image.Resampling.LANCZOS).save(os.path.join(VERIFY_DIR, "p2_verify.png"))
    bull_atlas.save(os.path.join(VERIFY_DIR, "bull_verify.png"))

    # Composite test: BG2 with P1 Flying Kick (0x0A) vs P2 Stance (0x00 flipped left),
    # and BG1 with P1 Crouch Punch (0x0D) vs Charging Bull!
    bg2 = Image.open(os.path.join(OUT_DIR, "bg2_fuji.jpg")).convert("RGBA")
    f_p1 = p1_cells[0x0A]
    f_p2 = p2_cells[0x00].transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    bg2.alpha_composite(f_p1, (310, 445))
    bg2.alpha_composite(f_p2, (520, 465))
    bg2.save(os.path.join(VERIFY_DIR, "composite_bg2.png"))

    bg1 = Image.open(os.path.join(OUT_DIR, "bg1_buddha.jpg")).convert("RGBA")
    f_p1_cp = p1_cells[0x0D]
    b0 = bull_atlas.crop((0, 0, BULL_CELL_W, BULL_CELL_H))
    bg1.alpha_composite(f_p1_cp, (250, 465))
    bg1.alpha_composite(b0, (480, 515))
    bg1.save(os.path.join(VERIFY_DIR, "composite_bg1_bull.png"))
    print("Wrote verification images to", VERIFY_DIR)


if __name__ == "__main__":
    main()
