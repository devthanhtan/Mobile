#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Script sinh toàn bộ 33 Sprite & Sprite Sheet PNG chuẩn Pixel Art 16 màu đồng bộ
cho dự án "Sinh Viên HUIT Đánh Quái Deadline" (Deadline Hunter - Flutter + Flame).

Phong cách đồng nhất (docs/art/style_guide.md):
- Bảng màu giới hạn đúng 16 màu (hex), viền tối 1px (#141526), nền trong suốt RGBA.
- Nét vẽ pixel đơn giản, gọn, dễ thương, tối đa 2-3 tông sáng/tối mỗi mảng màu.
- Sprite 64x64 (lưới logic 32x32 phóng 2x NEAREST); Boss 96x96 (lưới 48x48 phóng 2x NEAREST).
- Chuẩn giảm frame gọn nhẹ:
  * 3 Nhân vật (10f = 640x64): idle 0..1 (2f), walk 2..5 (4f), dash 6 (1f), hit 7 (1f), death 8..9 (2f)
  * 3 Quái thường (5f = 320x64): move 0..1 (2f), hit 2 (1f), death 3..4 (2f)
  * 4 Boss riêng biệt (10f = 960x96): idle 0..1 (2f), attack 2..3 (2f), phase2 4..5 (2f), death 6..8 (3f), hit 9 (1f)
  * 4 Vật phẩm (2f = 128x64): bob_sparkle 0..1 (2f)
  * 5 Vũ khí (64x64): ảnh đơn sắc nét

Cách chạy:
    pip install pillow
    python tools/generate_sprites.py
"""

from __future__ import annotations

import math
from pathlib import Path
from PIL import Image

# ==============================================================================
# 1. BẢNG MÀU 16 MÀU PIXEL ART CHUẨN (docs/art/style_guide.md)
# ==============================================================================
PALETTE: dict[str, tuple[int, int, int, int]] = {
    "ink": (0x14, 0x15, 0x26, 255),          # #1  #141526 Viền tối 1px chung
    "panel_dark": (0x1E, 0x21, 0x3A, 255),   # #2  #1E213A Xanh đen đậm
    "slate_border": (0x4A, 0x55, 0x80, 255), # #3  #4A5580 Xám xanh trung gian
    "steel": (0x7A, 0x86, 0xB6, 255),        # #4  #7A86B6 Thép sáng / kim loại
    "white": (0xF8, 0xFA, 0xFF, 255),        # #5  #F8FAFF Trắng sáng / hit-flash
    "cream": (0xFF, 0xE8, 0xC8, 255),        # #6  #FFE8C8 Da chibi / giấy sách
    "tan": (0xD4, 0x9A, 0x6A, 255),          # #7  #D49A6A Bóng da / trà sữa / gỗ
    "huit_blue": (0x00, 0x5B, 0xAC, 255),    # #8  #005BAC Xanh thương hiệu HUIT
    "cyan": (0x29, 0xE7, 0xFF, 255),         # #9  #29E7FF Cyan kính IT / laser
    "emerald": (0x38, 0xD9, 0x73, 255),      # #10 #38D973 Xanh lá SV Thực Phẩm
    "gold": (0xFF, 0xD5, 0x4F, 255),         # #11 #FFD54F Vàng mũ Kinh tế / xu
    "orange": (0xFF, 0x98, 0x00, 255),       # #12 #FF9800 Cam năng lượng / mì
    "red": (0xFF, 0x3B, 0x5C, 255),          # #13 #FF3B5C Đỏ Deadline / huy hiệu
    "crimson": (0x8E, 0x1B, 0x3A, 255),      # #14 #8E1B3A Đỏ sẫm bóng Boss
    "violet": (0x8F, 0x6B, 0xFF, 255),       # #15 #8F6BFF Tím quái Quiz / Golem
    "shadow": (0x09, 0x0A, 0x14, 255),       # #16 #090A14 Đen bóng sâu
}

ROOT_DIR = Path(__file__).resolve().parent.parent
IMAGES_DIR = ROOT_DIR / "assets" / "images"
Grid = list[list[str | None]]


# ==============================================================================
# 2. TIỆN ÍCH LƯỚI PIXEL CHUNG (BO VIỀN 1PX, HIT-FLASH, PHÓNG 2X NEAREST)
# ==============================================================================
def new_grid(size: int = 32) -> Grid:
    return [[None for _ in range(size)] for _ in range(size)]


def set_px(g: Grid, x: int, y: int, col: str) -> None:
    size = len(g)
    if 0 <= x < size and 0 <= y < size:
        g[y][x] = col


def fill_rect(g: Grid, x1: int, y1: int, x2: int, y2: int, col: str) -> None:
    a, b = min(x1, x2), max(x1, x2)
    d, e = min(y1, y2), max(y1, y2)
    for y in range(d, e + 1):
        for x in range(a, b + 1):
            set_px(g, x, y, col)


def fill_round_rect(g: Grid, x1: int, y1: int, x2: int, y2: int, col: str) -> None:
    fill_rect(g, x1 + 1, y1, x2 - 1, y2, col)
    fill_rect(g, x1, y1 + 1, x2, y2 - 1, col)


def fill_circle(
    g: Grid, cx: float, cy: float, rx: float, ry: float, col: str
) -> None:
    size = len(g)
    min_x = max(0, math.floor(cx - rx))
    max_x = min(size - 1, math.ceil(cx + rx))
    min_y = max(0, math.floor(cy - ry))
    max_y = min(size - 1, math.ceil(cy + ry))
    for y in range(min_y, max_y + 1):
        for x in range(min_x, max_x + 1):
            dx = (x - cx) / rx
            dy = (y - cy) / ry
            if dx * dx + dy * dy <= 1.0:
                set_px(g, x, y, col)


def draw_line(g: Grid, x0: int, y0: int, x1: int, y1: int, col: str) -> None:
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    while True:
        set_px(g, x0, y0, col)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def fill_poly(g: Grid, pts: list[tuple[int, int]], col: str) -> None:
    """Tô đa giác scanline sắc nét không anti-aliasing (sừng, cánh dơi, răng nanh, giáp góc cạnh)."""
    size = len(g)
    n = len(pts)
    if n < 3:
        return
    min_y = max(1, min(p[1] for p in pts))
    max_y = min(size - 2, max(p[1] for p in pts))
    for y in range(min_y, max_y + 1):
        nodes: list[float] = []
        j = n - 1
        sy = y + 0.5
        for i in range(n):
            xi, yi = float(pts[i][0]), float(pts[i][1])
            xj, yj = float(pts[j][0]), float(pts[j][1])
            if (yi < sy <= yj) or (yj < sy <= yi):
                nodes.append(xi + (sy - yi) / (yj - yi) * (xj - xi))
            j = i
        nodes.sort()
        for k in range(0, len(nodes) - 1, 2):
            x_start = max(1, math.floor(nodes[k] + 0.5))
            x_end = min(size - 2, math.floor(nodes[k + 1]))
            for x in range(x_start, x_end + 1):
                set_px(g, x, y, col)
    for i in range(n):
        p1 = pts[i]
        p2 = pts[(i + 1) % n]
        draw_line(
            g,
            max(1, min(size - 2, p1[0])),
            max(1, min(size - 2, p1[1])),
            max(1, min(size - 2, p2[0])),
            max(1, min(size - 2, p2[1])),
            col,
        )


def apply_outline(g: Grid) -> Grid:
    """Bo viền 1px màu #141526 theo 4 hướng quanh mọi pixel không trong suốt."""
    size = len(g)
    out = [row[:] for row in g]
    for y in range(size):
        for x in range(size):
            if g[y][x] is not None:
                continue
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < size and 0 <= ny < size and g[ny][nx] is not None:
                    out[y][x] = "ink"
                    break
    return out


def make_hit_flash(outlined: Grid, shift_x: int = -1) -> Grid:
    """Tạo frame hit-flash 100% trắng (#F8FAFF) giữ viền tối 1px (#141526)."""
    size = len(outlined)
    out = new_grid(size)
    for y in range(size):
        for x in range(size):
            col = outlined[y][x]
            if col is None:
                continue
            nx = max(0, min(size - 1, x + shift_x))
            out[y][nx] = "ink" if col == "ink" else "white"
    return out


def make_burst_grid(size: int, c1: str, c2: str, spread: int = 0) -> Grid:
    """Tạo frame vỡ hạt pixel gọn gàng khi bị hạ gục."""
    raw = new_grid(size)
    cx, cy = size // 2, size // 2 + 1
    r = int(size * (0.20 + spread * 0.12))
    r2, r3 = r // 2, r // 3
    sz = (3 if spread == 0 else 2) if size >= 48 else (2 if spread == 0 else 1)
    pts = [
        (-r, -r2, c1), (r, -r2, c2),
        (-r2, r2, c2), (r2, r2, c1),
        (0, -r, "white"), (0, r, "cream"),
        (-r3, 0, "white"), (r3, -r3, c1),
    ]
    for ox, oy, col in pts:
        fill_rect(raw, cx + ox, cy + oy, cx + ox + sz - 1, cy + oy + sz - 1, col)
    return apply_outline(raw)


def grid_to_image_2x(g: Grid) -> Image.Image:
    size = len(g)
    logical = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = logical.load()
    for y in range(size):
        for x in range(size):
            key = g[y][x]
            if key is not None:
                px[x, y] = PALETTE[key]
    return logical.resize((size * 2, size * 2), resample=Image.Resampling.NEAREST)


def save_strip_and_single(
    frames: list[Grid],
    out_sheet_path: Path | None,
    out_single_path: Path | None,
) -> None:
    upscaled = [grid_to_image_2x(f) for f in frames]
    cell = upscaled[0].width
    if out_sheet_path is not None:
        out_sheet_path.parent.mkdir(parents=True, exist_ok=True)
        sheet = Image.new("RGBA", (cell * len(upscaled), cell), (0, 0, 0, 0))
        for idx, frame in enumerate(upscaled):
            sheet.paste(frame, (idx * cell, 0))
        sheet.save(out_sheet_path, "PNG")
    if out_single_path is not None:
        out_single_path.parent.mkdir(parents=True, exist_ok=True)
        upscaled[0].save(out_single_path, "PNG")


# ==============================================================================
# 3. A. 3 NHÂN VẬT NGƯỜI CHƠI (64x64, 10 FRAME = 640x64)
#    idle 0..1 (2f) | walk 2..5 (4f) | dash 6 (1f) | hit 7 (1f) | death 8..9 (2f)
# ==============================================================================
def draw_player_frame(
    class_id: str,
    bob_y: int = 0,
    dx: int = 0,
    pose: str = "idle",
    gleam: bool = False,
) -> Grid:
    c = new_grid(32)
    if class_id == "it":
        coat, coat_sh, accent, shoe = "huit_blue", "slate_border", "cyan", "huit_blue"
    elif class_id == "food":
        coat, coat_sh, accent, shoe = "emerald", "huit_blue", "white", "white"
    else:
        coat, coat_sh, accent, shoe = "panel_dark", "shadow", "gold", "crimson"

    tx = dx
    ty = 18 + bob_y
    hy = 6 + bob_y
    hx = dx + (2 if pose == "dash" else 0)

    # Tia tốc độ khi Dash
    if pose == "dash":
        fill_rect(c, 2, ty, 6, ty, "cyan")
        set_px(c, 5, ty, "white")
        fill_rect(c, 1, ty + 4, 5, ty + 4, "white")
        fill_rect(c, 3, ty + 7, 6, ty + 7, "cyan")

    # Ba lô gọn sau lưng (bên trái)
    bx = 7 + tx - (1 if pose == "dash" else 0)
    if class_id == "it":
        fill_round_rect(c, bx, ty, bx + 3, ty + 5, "panel_dark")
        fill_rect(c, bx + 1, ty + 1, bx + 1, ty + 3, "cyan")
    elif class_id == "food":
        fill_round_rect(c, bx, ty, bx + 3, ty + 5, "emerald")
        fill_rect(c, bx + 1, ty, bx + 2, ty + 1, "white")
        set_px(c, bx + 1, ty + 3, "gold")
    else:
        fill_round_rect(c, bx, ty, bx + 3, ty + 5, "tan")
        fill_rect(c, bx + 1, ty, bx + 2, ty + 1, "orange")
        set_px(c, bx + 1, ty + 3, "gold")

    # Chân & tay theo từng pose (4 bước đi rõ ràng)
    pose_map = {
        "idle": (12, 27, 17, 27, 0, 0),
        "dizzy": (12, 27, 17, 27, 0, 0),
        "w0": (10, 26, 19, 27, -2, 2),
        "w1": (13, 27, 16, 26, 0, 0),
        "w2": (19, 27, 10, 26, 2, -2),
        "w3": (16, 26, 13, 27, 0, 0),
        "dash": (8, 26, 19, 27, -3, -2),
    }
    lf_x, lf_y, rf_x, rf_y, arm_l, arm_r = pose_map[pose]
    lf_x += tx
    rf_x += tx

    # Chân xa & chân gần
    fill_rect(c, rf_x, 23, rf_x + 2, rf_y, "panel_dark")
    fill_rect(c, rf_x, rf_y, rf_x + 3, rf_y + 1, "panel_dark")
    set_px(c, rf_x + 3, rf_y, accent)

    fill_rect(c, lf_x, 23, lf_x + 2, lf_y, "slate_border")
    fill_rect(c, lf_x, lf_y, lf_x + 3, lf_y + 1, shoe)
    fill_rect(c, lf_x, lf_y + 1, lf_x + 3, lf_y + 1, "white")

    # Tay xa
    fill_rect(c, 20 + tx + arm_r, ty + 1, 22 + tx + arm_r, ty + 4, coat_sh)
    set_px(c, 21 + tx + arm_r, ty + 5, "cream")

    # Thân áo chibi đơn giản, gọn nét
    if class_id == "it":
        fill_round_rect(c, 10 + tx, ty, 21 + tx, ty + 6, "huit_blue")
        fill_rect(c, 19 + tx, ty + 1, 21 + tx, ty + 5, "slate_border")
        fill_rect(c, 11 + tx, ty + 6, 20 + tx, ty + 6, "panel_dark")
        set_px(c, 14 + tx, ty + 1, "white")
        set_px(c, 14 + tx, ty + 2, "white")
        set_px(c, 18 + tx, ty + 1, "white")
        set_px(c, 18 + tx, ty + 2, "white")
        fill_rect(c, 15 + tx, ty + 2, 17 + tx, ty + 3, "white")
        set_px(c, 16 + tx, ty + 1, "gold")
        set_px(c, 16 + tx, ty + 3, "cyan")
    elif class_id == "food":
        fill_round_rect(c, 10 + tx, ty, 21 + tx, ty + 6, "white")
        fill_rect(c, 20 + tx, ty + 2, 21 + tx, ty + 6, "steel")
        fill_rect(c, 12 + tx, ty + 1, 18 + tx, ty + 6, "emerald")
        fill_rect(c, 18 + tx, ty + 2, 18 + tx, ty + 6, "huit_blue")
        fill_rect(c, 14 + tx, ty + 2, 16 + tx, ty + 3, "gold")
        fill_rect(c, 13 + tx, ty + 4, 16 + tx, ty + 5, "white")
    else:
        fill_round_rect(c, 10 + tx, ty, 21 + tx, ty + 6, "panel_dark")
        fill_rect(c, 12 + tx, ty, 14 + tx, ty + 3, "slate_border")
        fill_rect(c, 19 + tx, ty, 20 + tx, ty + 3, "slate_border")
        fill_rect(c, 15 + tx, ty, 18 + tx, ty + 2, "white")
        fill_rect(c, 16 + tx, ty + 1, 17 + tx, ty + 4, "red")
        set_px(c, 16 + tx, ty + 2, "gold")
        set_px(c, 16 + tx, ty + 5, "gold")
        fill_rect(c, 13 + tx, ty + 3, 14 + tx, ty + 4, "white")

    # Tay gần
    ax = 9 + tx + arm_l
    fill_rect(c, ax, ty + 1, ax + 2, ty + 4, "white" if class_id == "food" else coat)
    set_px(c, ax + 1, ty + 4, accent)
    fill_rect(c, ax, ty + 5, ax + 1, ty + 5, "cream")

    # Đầu chibi tròn + mặt + má hồng
    fill_rect(c, 12 + hx, hy + 11, 20 + hx, hy + 11, "ink")
    fill_round_rect(c, 10 + hx, hy + 2, 22 + hx, hy + 10, "cream")
    fill_rect(c, 21 + hx, hy + 6, 22 + hx, hy + 9, "tan")
    set_px(c, 9 + hx, hy + 6, "cream")
    set_px(c, 9 + hx, hy + 7, "tan")
    set_px(c, 12 + hx, hy + 9, "red")
    set_px(c, 21 + hx, hy + 9, "red")
    fill_rect(c, 16 + hx, hy + 9, 17 + hx, hy + 9, "tan")

    # Mắt có hồn hoặc mắt X khi choáng
    if pose == "dizzy":
        for ox in (14, 19):
            set_px(c, ox + hx, hy + 5, "ink")
            set_px(c, ox + 2 + hx, hy + 5, "ink")
            set_px(c, ox + 1 + hx, hy + 6, "ink")
            set_px(c, ox + hx, hy + 7, "ink")
            set_px(c, ox + 2 + hx, hy + 7, "ink")
        set_px(c, 11 + hx, hy - 2, "gold")
        set_px(c, 21 + hx, hy - 2, "gold")
    else:
        for ex in (14, 19):
            fill_rect(c, ex + hx, hy + 5, ex + 1 + hx, hy + 7, "ink")
            set_px(c, ex + hx, hy + 5, "white")

    # Tóc & phụ kiện đặc trưng đầu từng khoa
    if class_id == "it":
        fill_round_rect(c, 9 + hx, hy - 1, 22 + hx, hy + 3, "panel_dark")
        fill_rect(c, 8 + hx, hy + 2, 10 + hx, hy + 7, "panel_dark")
        fill_rect(c, 13 + hx, hy, 18 + hx, hy + 1, "slate_border")
        fill_rect(c, 14 + hx, hy, 16 + hx, hy, "steel")
        fill_rect(c, 8 + hx, hy + 4, 10 + hx, hy + 7, "panel_dark")
        set_px(c, 8 + hx, hy + 5, "steel")
        fill_rect(c, 9 + hx, hy + 5, 9 + hx, hy + 6, "cyan")
        for gx in (13, 18):
            fill_rect(c, gx + hx, hy + 4, gx + 3 + hx, hy + 4, "cyan")
            fill_rect(c, gx + hx, hy + 8, gx + 3 + hx, hy + 8, "huit_blue")
            fill_rect(c, gx + hx, hy + 4, gx + hx, hy + 8, "cyan")
            fill_rect(c, gx + 3 + hx, hy + 4, gx + 3 + hx, hy + 8, "cyan")
            set_px(c, gx + hx, hy + 4, "white")
        set_px(c, 17 + hx, hy + 5, "cyan")
        if gleam:
            for gx in (14, 19):
                set_px(c, gx + hx, hy + 5, "white")
                set_px(c, gx + 1 + hx, hy + 6, "white")
    elif class_id == "food":
        fill_rect(c, 8 + hx, hy + 2, 10 + hx, hy + 8, "crimson")
        fill_rect(c, 9 + hx, hy + 3, 10 + hx, hy + 6, "tan")
        fill_rect(c, 10 + hx, hy + 3, 22 + hx, hy + 3, "tan")
        fill_round_rect(c, 9 + hx, hy - 1, 22 + hx, hy + 2, "white")
        fill_rect(c, 20 + hx, hy, 22 + hx, hy + 2, "steel")
        fill_rect(c, 9 + hx, hy + 1, 22 + hx, hy + 1, "emerald")
        fill_rect(c, 12 + hx, hy, 23 + hx, hy + 3, "steel")
        fill_rect(c, 12 + hx, hy, 22 + hx, hy, "white")
        for gx in (13, 19):
            fill_rect(c, gx + hx, hy + 1, gx + 3 + hx, hy + 2, "cyan")
            set_px(c, gx + hx, hy + 1, "white")
            set_px(c, gx + 3 + hx, hy + 2, "emerald")
        if gleam:
            set_px(c, 15 + hx, hy + 1, "white")
            set_px(c, 21 + hx, hy + 1, "white")
    else:
        fill_rect(c, 8 + hx, hy + 2, 10 + hx, hy + 7, "panel_dark")
        fill_rect(c, 10 + hx, hy + 3, 21 + hx, hy + 3, "panel_dark")
        fill_round_rect(c, 9 + hx, hy - 1, 22 + hx, hy + 2, "gold")
        fill_rect(c, 15 + hx, hy - 2, 16 + hx, hy - 2, "orange")
        fill_rect(c, 12 + hx, hy - 1, 15 + hx, hy - 1, "white")
        fill_rect(c, 10 + hx, hy + 2, 22 + hx, hy + 2, "orange")
        set_px(c, 18 + hx, hy, "huit_blue")
        fill_rect(c, 19 + hx, hy + 1, 25 + hx, hy + 1, "gold")
        fill_rect(c, 20 + hx, hy + 2, 25 + hx, hy + 2, "orange")
        if gleam:
            set_px(c, 22 + hx, hy + 1, "white")

    return apply_outline(c)


def generate_players() -> None:
    for cid in ("it", "food", "eco"):
        c1 = "cyan" if cid == "it" else ("emerald" if cid == "food" else "gold")
        c2 = "huit_blue" if cid == "it" else ("white" if cid == "food" else "red")
        i0 = draw_player_frame(cid, bob_y=0, pose="idle")
        frames = [
            i0,
            draw_player_frame(cid, bob_y=1, pose="idle", gleam=True),
            draw_player_frame(cid, bob_y=-1, pose="w0"),
            draw_player_frame(cid, bob_y=0, pose="w1"),
            draw_player_frame(cid, bob_y=-1, pose="w2"),
            draw_player_frame(cid, bob_y=0, pose="w3"),
            draw_player_frame(cid, bob_y=1, dx=1, pose="dash", gleam=True),
            make_hit_flash(i0, -1),
            draw_player_frame(cid, bob_y=1, dx=-1, pose="dizzy"),
            make_burst_grid(32, c1, c2, 0),
        ]
        save_strip_and_single(
            frames,
            IMAGES_DIR / "player" / f"player_{cid}_sheet.png",
            IMAGES_DIR / "player" / f"player_{cid}.png",
        )


# ==============================================================================
# 4. B. 3 QUÁI THƯỜNG (64x64, 5 FRAME = 320x64)
#    move 0..1 (2f) | hit 2 (1f) | death 3..4 (2f)
# ==============================================================================
def draw_enemy_frame(kind: str, f: int, dizzy: bool = False) -> Grid:
    c = new_grid(32)
    bob = -2 if f == 1 else 0

    if kind == "deadline":
        sh = -1 if f == 0 else 1
        fill_rect(c, 10 + sh, 26, 13 + sh, 28, "panel_dark")
        fill_rect(c, 18 - sh, 26, 21 - sh, 28, "panel_dark")
        fill_round_rect(c, 6 + sh, 5 + bob, 12 + sh, 9 + bob, "gold")
        set_px(c, 8 + sh, 6 + bob, "white")
        fill_rect(c, 6 + sh, 9 + bob, 12 + sh, 9 + bob, "orange")
        fill_round_rect(c, 19 - sh, 5 + bob, 25 - sh, 9 + bob, "gold")
        set_px(c, 21 - sh, 6 + bob, "white")
        fill_rect(c, 19 - sh, 9 + bob, 25 - sh, 9 + bob, "orange")
        fill_rect(c, 15, 5 + bob, 16, 9 + bob, "steel")
        if f == 1:
            set_px(c, 4, 5 + bob, "gold")
            set_px(c, 27, 5 + bob, "gold")

        fill_circle(c, 15.5, 17.5 + bob, 9.0, 8.5, "red")
        fill_circle(c, 17.5, 19.5 + bob, 7.2, 6.8, "crimson")
        fill_circle(c, 15.5, 17.5 + bob, 6.5, 6.0, "cream")
        set_px(c, 11, 13 + bob, "white")
        draw_line(c, 16, 17 + bob, 16, 12 + bob, "ink")
        draw_line(c, 16, 17 + bob, 20 - f, 17 + bob, "red")
        if dizzy:
            for ox in (12, 18):
                set_px(c, ox, 15 + bob, "ink")
                set_px(c, ox + 2, 17 + bob, "ink")
                set_px(c, ox + 2, 15 + bob, "ink")
                set_px(c, ox, 17 + bob, "ink")
        else:
            fill_rect(c, 12, 15 + bob, 13, 17 + bob, "ink")
            set_px(c, 12, 15 + bob, "white")
            fill_rect(c, 18, 15 + bob, 19, 17 + bob, "ink")
            set_px(c, 18, 15 + bob, "white")
            draw_line(c, 11, 13 + bob, 14, 14 + bob, "crimson")
            draw_line(c, 20, 13 + bob, 17, 14 + bob, "crimson")
            fill_rect(c, 14, 20 + bob, 17, 20 + bob, "crimson")

    elif kind == "email":
        wing_y = 9 if f == 0 else 15
        fill_round_rect(c, 2, wing_y, 7, wing_y + 5, "cyan")
        fill_rect(c, 3, wing_y + 1, 6, wing_y + 2, "white")
        fill_rect(c, 5, wing_y + 4, 7, wing_y + 5, "huit_blue")
        fill_round_rect(c, 24, wing_y, 29, wing_y + 5, "cyan")
        fill_rect(c, 25, wing_y + 1, 28, wing_y + 2, "white")
        fill_rect(c, 24, wing_y + 4, 26, wing_y + 5, "huit_blue")

        fill_round_rect(c, 7, 10 + bob, 24, 23 + bob, "cream")
        fill_rect(c, 8, 11 + bob, 23, 12 + bob, "white")
        fill_rect(c, 8, 22 + bob, 23, 23 + bob, "tan")
        draw_line(c, 8, 11 + bob, 15, 17 + bob, "slate_border")
        draw_line(c, 23, 11 + bob, 16, 17 + bob, "slate_border")

        if dizzy:
            for ox in (11, 18):
                set_px(c, ox, 17 + bob, "ink")
                set_px(c, ox + 2, 19 + bob, "ink")
                set_px(c, ox + 2, 17 + bob, "ink")
                set_px(c, ox, 19 + bob, "ink")
        else:
            fill_rect(c, 12, 17 + bob, 13, 19 + bob, "ink")
            set_px(c, 12, 17 + bob, "white")
            fill_rect(c, 19, 17 + bob, 20, 19 + bob, "ink")
            set_px(c, 19, 17 + bob, "white")

        r_badge = 3.5 if f == 1 else 3.0
        fill_circle(c, 23.0, 10.0 + bob, r_badge, r_badge, "red")
        set_px(c, 22, 9 + bob, "white")
        fill_rect(c, 23, 9 + bob, 23, 11 + bob, "white")

    else:  # quiz
        lean = 1 if f == 1 else 0
        fill_round_rect(c, 8 + lean, 5 + bob, 23 + lean, 26 + bob, "violet")
        fill_rect(c, 20 + lean, 5 + bob, 23 + lean, 8 + bob, "white")
        fill_rect(c, 10 + lean, 8 + bob, 21 + lean, 24 + bob, "panel_dark")
        fill_rect(c, 9 + lean, 26 + bob, 13 + lean, 27 + bob, "violet")
        fill_rect(c, 18 + lean, 26 + bob, 22 + lean, 27 + bob, "violet")

        if dizzy:
            set_px(c, 12 + lean, 10 + bob, "white")
            set_px(c, 19 + lean, 10 + bob, "white")
        else:
            fill_rect(c, 12 + lean, 9 + bob, 13 + lean, 10 + bob, "white")
            set_px(c, 13 + lean, 10 + bob, "ink")
            fill_rect(c, 18 + lean, 9 + bob, 19 + lean, 10 + bob, "white")
            set_px(c, 19 + lean, 10 + bob, "ink")

        ex_col = "gold" if f == 0 else "red"
        fill_rect(c, 15 + lean, 12 + bob, 17 + lean, 18 + bob, ex_col)
        set_px(c, 15 + lean, 12 + bob, "white")
        fill_rect(c, 15 + lean, 20 + bob, 17 + lean, 22 + bob, ex_col)
        set_px(c, 15 + lean, 20 + bob, "white")

    return apply_outline(c)


# ==============================================================================
# 5. C. 4 BOSS HẦM HỐ & ĐÁNG SỢ (48x48 -> 96x96, 10 FRAME = 960x96)
#    idle 0..1 (2f) | attack 2..3 (2f) | phase2 4..5 (2f) | death 6..8 (3f) | hit 9 (1f)
# ==============================================================================
def _bpx(g: Grid, x: int, y: int, col: str) -> None:
    if 1 <= x <= 46 and 1 <= y <= 46:
        g[y][x] = col


def _brect(g: Grid, x1: int, y1: int, x2: int, y2: int, col: str) -> None:
    for y in range(max(1, min(y1, y2)), min(46, max(y1, y2)) + 1):
        for x in range(max(1, min(x1, x2)), min(46, max(x1, x2)) + 1):
            g[y][x] = col


def _bline(g: Grid, x0: int, y0: int, x1: int, y1: int, col: str) -> None:
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    while True:
        _bpx(g, x0, y0, col)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


def _bcircle(g: Grid, cx: float, cy: float, rx: float, ry: float, col: str) -> None:
    for y in range(max(1, math.floor(cy - ry)), min(46, math.ceil(cy + ry)) + 1):
        for x in range(max(1, math.floor(cx - rx)), min(46, math.ceil(cx + rx)) + 1):
            dx = (x - cx) / rx
            dy = (y - cy) / ry
            if dx * dx + dy * dy <= 1.0:
                g[y][x] = col


def make_boss_death_explosion(base_outlined: Grid, c1: str, c2: str) -> Grid:
    """Frame death 1 (F7): Chớp trắng nổ toác 4 mảnh kèm tia năng lượng trung tâm."""
    f7 = new_grid(48)
    for y in range(48):
        for x in range(48):
            col = base_outlined[y][x]
            if col is None or col == "ink":
                continue
            dx = -2 if x < 24 else 2
            dy = -2 if y < 24 else 2
            _bpx(f7, x + dx, y + dy, "white")
    _bline(f7, 8, 8, 40, 40, c1)
    _bline(f7, 40, 8, 8, 40, c2)
    _bcircle(f7, 23.5, 23.5, 6.0, 6.0, "white")
    _bcircle(f7, 23.5, 23.5, 3.5, 3.5, "gold")
    return apply_outline(f7)


def make_boss_death_debris(c1: str, c2: str, c3: str) -> Grid:
    """Frame death 2 (F8): Mảnh vỡ giáp sắc cạnh & tàn lửa tan biến."""
    raw = new_grid(48)
    shards = [
        ([(8, 8), (13, 6), (11, 12)], c1),
        ([(35, 7), (41, 10), (36, 13)], c2),
        ([(5, 26), (11, 24), (9, 30)], c3),
        ([(37, 25), (43, 28), (38, 32)], c1),
        ([(14, 36), (20, 38), (16, 42)], c2),
        ([(29, 36), (34, 40), (28, 42)], c3),
    ]
    for pts, col in shards:
        fill_poly(raw, pts, col)
    sparks = [
        (22, 12, "white"), (26, 16, "gold"), (19, 24, c1), (28, 23, "white"),
        (23, 31, "gold"), (14, 19, "orange"), (33, 18, "orange"), (24, 6, "white"),
    ]
    for sx, sy, col in sparks:
        _brect(raw, sx, sy, sx + 1, sy + 1, col)
    return apply_outline(raw)


def draw_boss_frame(boss_id: str, state: str, f: int) -> Grid:
    c = new_grid(48)
    rage = state == "phase2"
    atk = state == "attack"
    dizzy = state == "dizzy"

    if boss_id == "final_exam":
        # 1-1: Ma Thư Đề Thi Đóng Dấu F (2 sừng ác quỷ cong, góc bọc sắt gai, xích sắt, hàm răng giấy)
        bob = (-2 if f == 0 else 2) if atk else (-2 if f == 1 else 0)
        jaw_open = (5 if f == 1 else 3) if atk else (3 if rage else (2 if f == 1 else 1))
        cover_main = "crimson" if rage else "panel_dark"
        cover_hi = "red" if rage else "slate_border"
        horn_base = "red" if rage else "crimson"
        horn_tip = "white" if rage else "gold"
        iron_col = "orange" if rage else "steel"

        p_wave = -2 if f == 1 else 1
        fill_poly(c, [(8, 15 + bob), (2, 12 + bob + p_wave), (4, 20 + bob), (1, 26 + bob - p_wave), (9, 29 + bob)], "cream")
        fill_poly(c, [(8, 20 + bob), (3, 18 + bob + p_wave), (7, 25 + bob)], "tan")
        fill_poly(c, [(39, 15 + bob), (45, 12 + bob + p_wave), (43, 20 + bob), (46, 26 + bob - p_wave), (38, 29 + bob)], "cream")
        fill_poly(c, [(39, 20 + bob), (44, 18 + bob + p_wave), (40, 25 + bob)], "tan")

        fill_poly(c, [(10, 12 + bob), (4, 9 + bob), (2, 2 + bob), (7, 5 + bob), (15, 9 + bob)], horn_base)
        fill_poly(c, [(4, 6 + bob), (2, 2 + bob), (7, 5 + bob)], horn_tip)
        fill_poly(c, [(37, 12 + bob), (43, 9 + bob), (45, 2 + bob), (40, 5 + bob), (32, 9 + bob)], horn_base)
        fill_poly(c, [(43, 6 + bob), (45, 2 + bob), (40, 5 + bob)], horn_tip)
        _bline(c, 8, 10 + bob, 13, 11 + bob, "steel")
        _bline(c, 39, 10 + bob, 34, 11 + bob, "steel")

        fill_poly(c, [(8, 10 + bob), (39, 10 + bob), (42, 14 + bob), (41, 32 + bob), (6, 32 + bob), (5, 14 + bob)], cover_main)
        _brect(c, 8, 11 + bob, 39, 13 + bob, cover_hi)
        _brect(c, 7, 14 + bob, 9, 31 + bob, "shadow")
        _brect(c, 38, 14 + bob, 40, 31 + bob, "shadow")

        fill_poly(c, [(5, 10 + bob), (13, 9 + bob), (9, 16 + bob), (4, 14 + bob)], iron_col)
        fill_poly(c, [(42, 10 + bob), (34, 9 + bob), (38, 16 + bob), (43, 14 + bob)], iron_col)
        _bpx(c, 5, 10 + bob, "white")
        _bpx(c, 42, 10 + bob, "white")

        _brect(c, 11, 13 + bob, 36, 30 + bob, "cream")
        _brect(c, 11, 13 + bob, 36, 15 + bob, "tan")
        if rage:
            _bline(c, 11, 14 + bob, 15, 20 + bob, "red")
            _bline(c, 36, 14 + bob, 32, 20 + bob, "red")
            _bline(c, 12, 28 + bob, 17, 25 + bob, "orange")
            _bline(c, 35, 28 + bob, 30, 25 + bob, "orange")

        eye_glow = "white" if (rage or atk) else "gold"
        if dizzy:
            _bline(c, 13, 15 + bob, 18, 19 + bob, "ink")
            _bline(c, 18, 15 + bob, 13, 19 + bob, "ink")
            _bline(c, 29, 15 + bob, 34, 19 + bob, "ink")
            _bline(c, 34, 15 + bob, 29, 19 + bob, "ink")
        else:
            fill_poly(c, [(12, 14 + bob), (21, 17 + bob), (20, 20 + bob), (13, 18 + bob)], "ink")
            fill_poly(c, [(35, 14 + bob), (26, 17 + bob), (27, 20 + bob), (34, 18 + bob)], "ink")
            _bline(c, 14, 16 + bob, 19, 18 + bob, "red")
            _bline(c, 14, 17 + bob, 19, 19 + bob, "red")
            _bpx(c, 18, 18 + bob, eye_glow)
            _bline(c, 33, 16 + bob, 28, 18 + bob, "red")
            _bline(c, 33, 17 + bob, 28, 19 + bob, "red")
            _bpx(c, 29, 18 + bob, eye_glow)
            _bline(c, 11, 13 + bob, 22, 17 + bob, cover_main)
            _bline(c, 36, 13 + bob, 25, 17 + bob, cover_main)

        seal_outer = "orange" if (atk and f == 1) else "crimson"
        seal_inner = "gold" if (atk and f == 1) else "red"
        fill_poly(c, [(18, 21 + bob), (29, 21 + bob), (31, 23 + bob), (31, 29 + bob), (29, 31 + bob), (18, 31 + bob), (16, 29 + bob), (16, 23 + bob)], seal_outer)
        _brect(c, 18, 22 + bob, 29, 30 + bob, seal_inner)
        _brect(c, 20, 23 + bob, 22, 29 + bob, "white")
        _brect(c, 20, 23 + bob, 27, 24 + bob, "white")
        _brect(c, 20, 26 + bob, 25, 27 + bob, "white")

        ch_off = 1 if f == 1 else 0
        for i in range(5):
            cx1, cy1 = 7 + i * 2, 22 + bob + i * 2 + ch_off
            _brect(c, cx1, cy1, cx1 + 2, cy1 + 1, "steel")
            _bpx(c, cx1, cy1, "white")
            cx2, cy2 = 38 - i * 2, 22 + bob + i * 2 + ch_off
            _brect(c, cx2, cy2, cx2 + 2, cy2 + 1, "steel")
            _bpx(c, cx2 + 2, cy2, "white")

        jaw_bot = min(45, 39 + bob + jaw_open)
        fill_poly(c, [(8, 31 + bob), (39, 31 + bob), (41, jaw_bot), (6, jaw_bot)], "shadow")
        _brect(c, 11, 33 + bob, 36, jaw_bot - 3, "orange" if (atk and f == 1) else "crimson")
        if atk and f == 1:
            _brect(c, 16, 35 + bob, 31, jaw_bot - 4, "gold")
        _brect(c, 6, jaw_bot - 2, 41, jaw_bot, cover_main)
        fill_poly(c, [(5, jaw_bot - 3), (11, jaw_bot), (4, jaw_bot)], iron_col)
        fill_poly(c, [(42, jaw_bot - 3), (36, jaw_bot), (43, jaw_bot)], iron_col)

        for tx in (10, 16, 22, 28, 34):
            fill_poly(c, [(tx, 31 + bob), (tx + 4, 31 + bob), (tx + 2, 35 + bob)], "white")
        for tx in (12, 18, 25, 31):
            fill_poly(c, [(tx, jaw_bot - 2), (tx + 4, jaw_bot - 2), (tx + 2, jaw_bot - 6)], "cream")

        if rage or (atk and f == 1):
            sp_col = "red" if f == 0 else "gold"
            fill_poly(c, [(2, 34 + bob), (5, 32 + bob), (4, 37 + bob)], sp_col)
            fill_poly(c, [(45, 34 + bob), (42, 32 + bob), (43, 37 + bob)], sp_col)
            _bpx(c, 23, 6 + bob, "white")
            _bpx(c, 24, 5 + bob, sp_col)

    elif boss_id == "dragon_dean":
        # 1-2: Hắc Long Giám Thị Tối Cao (cánh dơi gai rộng, sừng dài, giáp gai, răng nanh, kính nghiêm khắc)
        bob = (-1 if f == 0 else 2) if atk else (-2 if f == 1 else 0)
        w_lift = (-4 if f == 0 else 3) if atk else (-3 if f == 1 else 1)
        scale_dark = "crimson" if rage else "panel_dark"
        scale_mid = "red" if rage else "slate_border"
        wing_mem = "red" if rage else "crimson"
        wing_bone = "orange" if rage else "panel_dark"
        horn_col = "red" if rage else "gold"
        horn_tip = "white" if rage else "cream"
        armor_hi = "gold" if rage else "steel"

        fill_poly(c, [(16, 21 + bob), (3, 9 + bob + w_lift), (1, 19 + bob + w_lift), (4, 28 + bob + w_lift), (8, 25 + bob + w_lift), (11, 31 + bob), (16, 28 + bob)], wing_mem)
        fill_poly(c, [(31, 21 + bob), (44, 9 + bob + w_lift), (46, 19 + bob + w_lift), (43, 28 + bob + w_lift), (39, 25 + bob + w_lift), (36, 31 + bob), (31, 28 + bob)], wing_mem)
        _bline(c, 15, 20 + bob, 3, 9 + bob + w_lift, wing_bone)
        _bline(c, 15, 21 + bob, 3, 10 + bob + w_lift, wing_bone)
        _bline(c, 14, 22 + bob, 2, 19 + bob + w_lift, wing_bone)
        _bline(c, 14, 24 + bob, 5, 27 + bob + w_lift, wing_bone)
        _bline(c, 32, 20 + bob, 44, 9 + bob + w_lift, wing_bone)
        _bline(c, 32, 21 + bob, 44, 10 + bob + w_lift, wing_bone)
        _bline(c, 33, 22 + bob, 45, 19 + bob + w_lift, wing_bone)
        _bline(c, 33, 24 + bob, 42, 27 + bob + w_lift, wing_bone)
        _bpx(c, 2, 8 + bob + w_lift, "white")
        _bpx(c, 45, 8 + bob + w_lift, "white")
        _bpx(c, 1, 18 + bob + w_lift, horn_tip)
        _bpx(c, 46, 18 + bob + w_lift, horn_tip)

        t_sway = -2 if f == 1 else 1
        fill_poly(c, [(16, 36 + bob), (8, 39 + bob), (3, 35 + bob + t_sway), (6, 43 + bob), (16, 41 + bob)], scale_dark)
        fill_poly(c, [(4, 35 + bob + t_sway), (1, 31 + bob + t_sway), (7, 32 + bob + t_sway)], horn_col)
        _bpx(c, 2, 32 + bob + t_sway, "white")

        fill_poly(c, [(14, 37 + bob), (20, 37 + bob), (19, 44 + bob), (12, 44 + bob)], scale_dark)
        fill_poly(c, [(27, 37 + bob), (33, 37 + bob), (35, 44 + bob), (28, 44 + bob)], scale_dark)
        for cx in (12, 15, 18, 29, 32, 35):
            _bpx(c, cx, 45 + bob, "cream")

        fill_poly(c, [(14, 23 + bob), (33, 23 + bob), (35, 38 + bob), (12, 38 + bob)], scale_dark)
        fill_poly(c, [(18, 25 + bob), (29, 25 + bob), (28, 37 + bob), (19, 37 + bob)], "tan")
        _brect(c, 20, 26 + bob, 27, 35 + bob, "cream")
        _bline(c, 19, 29 + bob, 28, 29 + bob, "crimson")
        _bline(c, 19, 33 + bob, 28, 33 + bob, "crimson")
        fill_poly(c, [(22, 25 + bob), (25, 25 + bob), (26, 33 + bob), (23, 36 + bob), (21, 33 + bob)], "red")
        _bpx(c, 23, 28 + bob, "gold")
        _bpx(c, 24, 28 + bob, "gold")

        fill_poly(c, [(10, 24 + bob), (18, 22 + bob), (17, 29 + bob), (11, 29 + bob)], scale_mid)
        fill_poly(c, [(11, 24 + bob), (7, 20 + bob), (14, 22 + bob)], armor_hi)
        fill_poly(c, [(37, 24 + bob), (29, 22 + bob), (30, 29 + bob), (36, 29 + bob)], scale_mid)
        fill_poly(c, [(36, 24 + bob), (40, 20 + bob), (33, 22 + bob)], armor_hi)

        fill_poly(c, [(15, 11 + bob), (11, 7 + bob), (9, 2 + bob), (15, 5 + bob), (19, 10 + bob)], horn_col)
        fill_poly(c, [(32, 11 + bob), (36, 7 + bob), (38, 2 + bob), (32, 5 + bob), (28, 10 + bob)], horn_col)
        _bpx(c, 9, 2 + bob, horn_tip)
        _bpx(c, 10, 3 + bob, horn_tip)
        _bpx(c, 38, 2 + bob, horn_tip)
        _bpx(c, 37, 3 + bob, horn_tip)
        fill_poly(c, [(12, 16 + bob), (8, 15 + bob), (13, 20 + bob)], scale_mid)
        fill_poly(c, [(35, 16 + bob), (39, 15 + bob), (34, 20 + bob)], scale_mid)

        fill_poly(c, [(14, 9 + bob), (33, 9 + bob), (36, 15 + bob), (34, 23 + bob), (13, 23 + bob), (11, 15 + bob)], scale_dark)
        fill_poly(c, [(16, 9 + bob), (31, 9 + bob), (28, 12 + bob), (19, 12 + bob)], scale_mid)

        eye_col = "red" if (rage or atk) else "gold"
        _brect(c, 13, 13 + bob, 22, 18 + bob, "shadow")
        _brect(c, 25, 13 + bob, 34, 18 + bob, "shadow")
        _bline(c, 13, 13 + bob, 22, 14 + bob, "white")
        _bline(c, 13, 18 + bob, 22, 18 + bob, "steel")
        _bline(c, 13, 13 + bob, 13, 18 + bob, "steel")
        _bline(c, 22, 14 + bob, 22, 18 + bob, "steel")
        _bline(c, 34, 13 + bob, 25, 14 + bob, "white")
        _bline(c, 25, 18 + bob, 34, 18 + bob, "steel")
        _bline(c, 34, 13 + bob, 34, 18 + bob, "steel")
        _bline(c, 25, 14 + bob, 25, 18 + bob, "steel")
        _brect(c, 23, 15 + bob, 24, 16 + bob, "gold")

        if dizzy:
            _bline(c, 15, 14 + bob, 20, 17 + bob, "white")
            _bline(c, 20, 14 + bob, 15, 17 + bob, "white")
            _bline(c, 27, 14 + bob, 32, 17 + bob, "white")
            _bline(c, 32, 14 + bob, 27, 17 + bob, "white")
        else:
            _bline(c, 15, 15 + bob, 20, 16 + bob, eye_col)
            _bline(c, 16, 16 + bob, 20, 17 + bob, "red")
            _bpx(c, 19, 16 + bob, "white")
            _bline(c, 32, 15 + bob, 27, 16 + bob, eye_col)
            _bline(c, 31, 16 + bob, 27, 17 + bob, "red")
            _bpx(c, 28, 16 + bob, "white")

        mouth_h = 5 if (atk and f == 1) else (3 if (atk or rage) else 2)
        _brect(c, 15, 20 + bob, 32, 20 + bob + mouth_h, "shadow")
        if atk and f == 1:
            _brect(c, 17, 21 + bob, 30, 24 + bob, "orange")
            _brect(c, 20, 22 + bob, 27, 23 + bob, "white")
        elif rage:
            _brect(c, 17, 21 + bob, 30, 22 + bob, "red")
        fill_poly(c, [(16, 20 + bob), (19, 20 + bob), (17, 23 + bob)], "white")
        fill_poly(c, [(28, 20 + bob), (31, 20 + bob), (30, 23 + bob)], "white")
        _bpx(c, 21, 21 + bob, "cream")
        _bpx(c, 26, 21 + bob, "cream")
        if rage:
            sp = "gold" if f == 0 else "red"
            _bpx(c, 7, 6 + bob, sp)
            _bpx(c, 40, 6 + bob, sp)
            _bpx(c, 23, 5 + bob, "white")
            _bpx(c, 24, 6 + bob, sp)

    elif boss_id == "blueprint":
        # 1-3: Chiến Giáp Cơ Khí Hạng Nặng (2 pháo vai, tay kìm vuốt nhọn, mặt nạ V laser, lõi phản ứng nứt)
        bob = (-1 if f == 0 else 1) if atk else (-1 if f == 1 else 0)
        claw_dy = (-3 if f == 0 else 2) if atk else (-1 if f == 1 else 0)
        hull_main = "crimson" if rage else "huit_blue"
        hull_dark = "shadow" if rage else "panel_dark"
        hull_hi = "red" if rage else "steel"
        energy = "red" if rage else "cyan"
        energy_hi = "gold" if rage else "white"
        recoil = 2 if (atk and f == 1) else 0

        fill_poly(c, [(5, 6 + bob + recoil), (13, 4 + bob + recoil), (15, 14 + bob), (6, 15 + bob)], "panel_dark")
        _brect(c, 7, 5 + bob + recoil, 12, 8 + bob + recoil, "steel")
        _brect(c, 8, 9 + bob + recoil, 11, 12 + bob, energy)
        _brect(c, 6, 2 + bob + recoil, 9, 5 + bob + recoil, "slate_border")
        _brect(c, 10, 3 + bob + recoil, 12, 5 + bob + recoil, "slate_border")

        fill_poly(c, [(42, 6 + bob + recoil), (34, 4 + bob + recoil), (32, 14 + bob), (41, 15 + bob)], "panel_dark")
        _brect(c, 35, 5 + bob + recoil, 40, 8 + bob + recoil, "steel")
        _brect(c, 36, 9 + bob + recoil, 39, 12 + bob, energy)
        _brect(c, 38, 2 + bob + recoil, 41, 5 + bob + recoil, "slate_border")
        _brect(c, 35, 3 + bob + recoil, 37, 5 + bob + recoil, "slate_border")

        if atk or rage:
            m_col = "white" if (atk and f == 1) else energy
            _bcircle(c, 8.0, 3.0 + bob, 2.2, 2.2, m_col)
            _bcircle(c, 39.0, 3.0 + bob, 2.2, 2.2, m_col)
            if atk and f == 1:
                _bpx(c, 8, 1 + bob, "gold")
                _bpx(c, 39, 1 + bob, "gold")

        fill_poly(c, [(13, 34 + bob), (21, 34 + bob), (20, 43 + bob), (11, 43 + bob)], hull_dark)
        fill_poly(c, [(26, 34 + bob), (34, 34 + bob), (36, 43 + bob), (27, 43 + bob)], hull_dark)
        _brect(c, 13, 36 + bob, 19, 38 + bob, "steel")
        _brect(c, 28, 36 + bob, 34, 38 + bob, "steel")
        jet_len = 46 if f == 1 else 44
        jet_col = "red" if rage else "orange"
        fill_poly(c, [(13, 43 + bob), (18, 43 + bob), (15, jet_len)], jet_col)
        fill_poly(c, [(29, 43 + bob), (34, 43 + bob), (32, jet_len)], jet_col)
        _bpx(c, 15, 43 + bob, "white")
        _bpx(c, 32, 43 + bob, "white")

        fill_poly(c, [(4, 17 + bob + claw_dy), (12, 15 + bob), (12, 27 + bob), (3, 27 + bob + claw_dy)], "slate_border")
        _brect(c, 5, 18 + bob + claw_dy, 10, 21 + bob + claw_dy, hull_hi)
        fill_poly(c, [(3, 27 + bob + claw_dy), (6, 27 + bob + claw_dy), (1, 36 + bob + claw_dy), (4, 34 + bob + claw_dy)], "steel")
        fill_poly(c, [(7, 27 + bob + claw_dy), (11, 27 + bob + claw_dy), (9, 36 + bob + claw_dy), (7, 33 + bob + claw_dy)], "steel")
        _bpx(c, 1, 36 + bob + claw_dy, "white")
        _bpx(c, 9, 36 + bob + claw_dy, "white")
        _bline(c, 4, 32 + bob + claw_dy, 8, 32 + bob + claw_dy, energy)

        fill_poly(c, [(43, 17 + bob + claw_dy), (35, 15 + bob), (35, 27 + bob), (44, 27 + bob + claw_dy)], "slate_border")
        _brect(c, 37, 18 + bob + claw_dy, 42, 21 + bob + claw_dy, hull_hi)
        fill_poly(c, [(44, 27 + bob + claw_dy), (41, 27 + bob + claw_dy), (46, 36 + bob + claw_dy), (43, 34 + bob + claw_dy)], "steel")
        fill_poly(c, [(40, 27 + bob + claw_dy), (36, 27 + bob + claw_dy), (38, 36 + bob + claw_dy), (40, 33 + bob + claw_dy)], "steel")
        _bpx(c, 46, 36 + bob + claw_dy, "white")
        _bpx(c, 38, 36 + bob + claw_dy, "white")
        _bline(c, 43, 32 + bob + claw_dy, 39, 32 + bob + claw_dy, energy)

        fill_poly(c, [(9, 13 + bob), (38, 13 + bob), (40, 21 + bob), (34, 35 + bob), (13, 35 + bob), (7, 21 + bob)], hull_main)
        fill_poly(c, [(8, 13 + bob), (18, 11 + bob), (16, 18 + bob), (7, 19 + bob)], hull_hi)
        fill_poly(c, [(39, 13 + bob), (29, 11 + bob), (31, 18 + bob), (40, 19 + bob)], hull_hi)
        _brect(c, 13, 32 + bob, 34, 35 + bob, hull_dark)

        fill_poly(c, [(16, 8 + bob), (31, 8 + bob), (34, 14 + bob), (30, 20 + bob), (24, 22 + bob), (17, 20 + bob), (13, 14 + bob)], hull_dark)
        fill_poly(c, [(23, 10 + bob), (17, 6 + bob), (20, 11 + bob)], hull_hi)
        fill_poly(c, [(24, 10 + bob), (30, 6 + bob), (27, 11 + bob)], hull_hi)
        fill_poly(c, [(15, 14 + bob), (24, 17 + bob), (32, 14 + bob), (30, 18 + bob), (24, 20 + bob), (17, 18 + bob)], "shadow")
        if dizzy:
            _bline(c, 18, 14 + bob, 22, 18 + bob, "white")
            _bline(c, 22, 14 + bob, 18, 18 + bob, "white")
            _bline(c, 25, 14 + bob, 29, 18 + bob, "white")
            _bline(c, 29, 14 + bob, 25, 18 + bob, "white")
        else:
            _bline(c, 16, 15 + bob, 23, 18 + bob, energy)
            _bline(c, 17, 15 + bob, 23, 17 + bob, energy)
            _bline(c, 31, 15 + bob, 24, 18 + bob, energy)
            _bline(c, 30, 15 + bob, 24, 17 + bob, energy)
            scan_x = 21 if f == 0 else 26
            _brect(c, scan_x, 16 + bob, scan_x + 1, 17 + bob, "white")

        fill_poly(c, [(20, 23 + bob), (27, 23 + bob), (30, 27 + bob), (27, 31 + bob), (20, 31 + bob), (17, 27 + bob)], hull_dark)
        _bcircle(c, 23.5, 27.0 + bob, 4.2, 3.8, energy)
        _bcircle(c, 23.5, 27.0 + bob, 3.2 if (atk and f == 1) else 2.2, 2.2, energy_hi)
        _bline(c, 18, 25 + bob, 13, 22 + bob, energy)
        _bline(c, 29, 25 + bob, 34, 22 + bob, energy)
        _bline(c, 18, 29 + bob, 14, 31 + bob, energy_hi)
        _bline(c, 29, 29 + bob, 33, 31 + bob, energy_hi)

    else:
        # 1-4: Golem Đồng Hồ Deadline Khổng Lồ (vai u thịt bắp, 2 chuông gai vương miện, giáp tối nứt lộ lõi đồng hồ, 2 nắm đấm gai)
        bob = (-1 if f == 0 else 2) if atk else (-1 if f == 1 else 0)
        fist_dy = (-9 if f == 0 else 6) if atk else (-2 if f == 1 else 1)
        stone_dark = "shadow" if rage else "panel_dark"
        stone_mid = "crimson" if rage else "slate_border"
        rune_col = "red" if rage else "violet"
        bell_gold = "red" if rage else "gold"
        bell_shade = "crimson" if rage else "orange"
        spike_glow = "gold" if rage else "violet"

        b_shake = 1 if f == 1 else -1
        fill_poly(c, [(6 + b_shake, 12 + bob), (8 + b_shake, 5 + bob), (15 + b_shake, 4 + bob), (18 + b_shake, 11 + bob)], bell_gold)
        _brect(c, 8 + b_shake, 10 + bob, 17 + b_shake, 11 + bob, bell_shade)
        fill_poly(c, [(7 + b_shake, 6 + bob), (4 + b_shake, 2 + bob), (10 + b_shake, 5 + bob)], "steel")
        fill_poly(c, [(11 + b_shake, 5 + bob), (12 + b_shake, 1 + bob), (14 + b_shake, 5 + bob)], "white")

        fill_poly(c, [(41 - b_shake, 12 + bob), (39 - b_shake, 5 + bob), (32 - b_shake, 4 + bob), (29 - b_shake, 11 + bob)], bell_gold)
        _brect(c, 30 - b_shake, 10 + bob, 39 - b_shake, 11 + bob, bell_shade)
        fill_poly(c, [(40 - b_shake, 6 + bob), (43 - b_shake, 2 + bob), (37 - b_shake, 5 + bob)], "steel")
        fill_poly(c, [(36 - b_shake, 5 + bob), (35 - b_shake, 1 + bob), (33 - b_shake, 5 + bob)], "white")

        fill_poly(c, [(22, 10 + bob), (25, 10 + bob), (26, 5 + bob), (23, 2 + bob), (21, 5 + bob)], "steel")
        _bpx(c, 23, 3 + bob, bell_gold)

        fill_poly(c, [(13, 35 + bob), (22, 35 + bob), (21, 45 + bob), (11, 45 + bob)], stone_dark)
        fill_poly(c, [(25, 35 + bob), (34, 35 + bob), (36, 45 + bob), (26, 45 + bob)], stone_dark)
        _brect(c, 13, 39 + bob, 20, 41 + bob, stone_mid)
        _brect(c, 27, 39 + bob, 34, 41 + bob, stone_mid)
        _bline(c, 15, 37 + bob, 18, 43 + bob, rune_col)
        _bline(c, 32, 37 + bob, 29, 43 + bob, rune_col)

        fill_poly(c, [(7, 12 + bob), (40, 12 + bob), (42, 22 + bob), (36, 37 + bob), (11, 37 + bob), (5, 22 + bob)], stone_dark)
        fill_poly(c, [(6, 12 + bob), (18, 11 + bob), (16, 21 + bob), (6, 22 + bob)], stone_mid)
        fill_poly(c, [(41, 12 + bob), (29, 11 + bob), (31, 21 + bob), (41, 22 + bob)], stone_mid)
        _bline(c, 9, 14 + bob, 14, 20 + bob, rune_col)
        _bline(c, 38, 14 + bob, 33, 20 + bob, rune_col)
        _bline(c, 11, 31 + bob, 16, 35 + bob, bell_gold)
        _bline(c, 36, 31 + bob, 31, 35 + bob, bell_gold)

        fill_poly(c, [(16, 9 + bob), (31, 9 + bob), (33, 17 + bob), (24, 19 + bob), (14, 17 + bob)], "shadow")
        _bline(c, 17, 10 + bob, 30, 10 + bob, stone_mid)
        eye_col = "red" if (rage or atk) else "gold"
        if dizzy:
            _bline(c, 17, 12 + bob, 21, 16 + bob, "white")
            _bline(c, 21, 12 + bob, 17, 16 + bob, "white")
            _bline(c, 26, 12 + bob, 30, 16 + bob, "white")
            _bline(c, 30, 12 + bob, 26, 16 + bob, "white")
        else:
            fill_poly(c, [(16, 12 + bob), (22, 14 + bob), (21, 16 + bob), (17, 15 + bob)], eye_col)
            fill_poly(c, [(31, 12 + bob), (25, 14 + bob), (26, 16 + bob), (30, 15 + bob)], eye_col)
            _bpx(c, 20, 14 + bob, "white")
            _bpx(c, 27, 14 + bob, "white")

        _bcircle(c, 23.5, 27.5 + bob, 9.0, 8.5, bell_gold)
        _bcircle(c, 23.5, 27.5 + bob, 7.5, 7.0, bell_shade)
        _bcircle(c, 23.5, 27.5 + bob, 6.5, 6.0, "gold" if rage else "cream")
        if atk and f == 1:
            _bcircle(c, 23.5, 27.5 + bob, 5.5, 5.0, "white")
        _bpx(c, 23, 22 + bob, "ink")
        _bpx(c, 24, 22 + bob, "ink")
        _bpx(c, 29, 27 + bob, "ink")
        _bpx(c, 18, 27 + bob, "ink")
        _bpx(c, 23, 33 + bob, "ink")
        hdx = 4 if f == 1 else 5
        hdy = -2 if f == 1 else 1
        _bline(c, 23, 27 + bob, 23, 21 + bob, "ink")
        _bline(c, 24, 27 + bob, 24, 22 + bob, "ink")
        _bline(c, 23, 27 + bob, 23 + hdx, 27 + bob + hdy, "red")
        _bline(c, 23, 28 + bob, 23 + hdx, 28 + bob + hdy, "crimson")
        _brect(c, 23, 27 + bob, 24, 28 + bob, "white")

        ly = max(9, min(31, 23 + bob + fist_dy))
        fill_poly(c, [(2, ly), (11, ly - 1), (12, ly + 11), (3, ly + 12), (1, ly + 6)], stone_dark)
        _brect(c, 3, ly + 1, 10, ly + 4, stone_mid)
        _brect(c, 2, ly + 7, 11, ly + 10, bell_gold)
        fill_poly(c, [(2, ly + 2), (1, ly - 2), (5, ly + 1)], spike_glow)
        fill_poly(c, [(3, ly + 10), (1, ly + 14), (6, ly + 11)], spike_glow)
        fill_poly(c, [(7, ly + 11), (8, ly + 15), (10, ly + 11)], "white")

        fill_poly(c, [(45, ly), (36, ly - 1), (35, ly + 11), (44, ly + 12), (46, ly + 6)], stone_dark)
        _brect(c, 37, ly + 1, 44, ly + 4, stone_mid)
        _brect(c, 36, ly + 7, 45, ly + 10, bell_gold)
        fill_poly(c, [(45, ly + 2), (46, ly - 2), (42, ly + 1)], spike_glow)
        fill_poly(c, [(44, ly + 10), (46, ly + 14), (41, ly + 11)], spike_glow)
        fill_poly(c, [(40, ly + 11), (39, ly + 15), (37, ly + 11)], "white")

    return apply_outline(c)


def generate_enemies_and_bosses() -> None:
    enemy_burst = {
        "deadline": ("red", "gold"),
        "email": ("cyan", "cream"),
        "quiz": ("violet", "gold"),
    }
    for kind, (c1, c2) in enemy_burst.items():
        m0 = draw_enemy_frame(kind, 0, False)
        frames = [
            m0,
            draw_enemy_frame(kind, 1, False),
            make_hit_flash(m0, -1),
            draw_enemy_frame(kind, 0, True),
            make_burst_grid(32, c1, c2, 0),
        ]
        save_strip_and_single(
            frames,
            IMAGES_DIR / "enemy" / f"enemy_{kind}_sheet.png",
            IMAGES_DIR / "enemy" / f"enemy_{kind}.png",
        )

    boss_burst = {
        "final_exam": ("red", "cream", "gold"),
        "dragon_dean": ("crimson", "gold", "orange"),
        "blueprint": ("cyan", "steel", "orange"),
        "golem": ("violet", "gold", "red"),
    }
    for bid, (c1, c2, c3) in boss_burst.items():
        i0 = draw_boss_frame(bid, "idle", 0)
        d0 = draw_boss_frame(bid, "dizzy", 0)
        frames = [
            i0,
            draw_boss_frame(bid, "idle", 1),
            draw_boss_frame(bid, "attack", 0),
            draw_boss_frame(bid, "attack", 1),
            draw_boss_frame(bid, "phase2", 0),
            draw_boss_frame(bid, "phase2", 1),
            d0,
            make_boss_death_explosion(d0, c1, c2),
            make_boss_death_debris(c1, c2, c3),
            make_hit_flash(i0, -1),
        ]
        save_strip_and_single(
            frames,
            IMAGES_DIR / "enemy" / f"boss_{bid}_sheet.png",
            IMAGES_DIR / "enemy" / f"boss_{bid}.png",
        )


# ==============================================================================
# 6. D. 4 VẬT PHẨM RƠI (64x64, 2 FRAME = 128x64 NHẤP NHÔ + LẤP LÁNH)
# ==============================================================================
def draw_item_frame(kind: str, f: int) -> Grid:
    c = new_grid(32)
    bob = -2 if f == 1 else 0

    if kind == "coffee":
        fill_round_rect(c, 10, 12 + bob, 21, 25 + bob, "tan")
        fill_rect(c, 19, 13 + bob, 21, 24 + bob, "crimson")
        fill_rect(c, 10, 16 + bob, 21, 20 + bob, "cream")
        fill_rect(c, 14, 17 + bob, 17, 19 + bob, "panel_dark")
        fill_round_rect(c, 9, 9 + bob, 22, 12 + bob, "white")
        fill_rect(c, 10, 11 + bob, 21, 11 + bob, "steel")
        sx = 14 + f
        set_px(c, sx, 6 + bob, "white")
        set_px(c, sx + 1, 5 + bob, "cream")
    elif kind == "noodle":
        fill_round_rect(c, 9, 12 + bob, 22, 25 + bob, "red")
        fill_rect(c, 20, 13 + bob, 22, 24 + bob, "crimson")
        fill_rect(c, 9, 16 + bob, 22, 19 + bob, "gold")
        fill_rect(c, 11, 17 + bob, 15, 18 + bob, "white")
        fill_rect(c, 10, 10 + bob, 21, 12 + bob, "cream")
        fill_rect(c, 12, 9 + bob, 19, 10 + bob, "gold")
        set_px(c, 16, 9 + bob, "emerald")
    elif kind == "shield":
        fill_round_rect(c, 9, 8 + bob, 22, 18 + bob, "huit_blue")
        fill_rect(c, 10, 18 + bob, 21, 21 + bob, "huit_blue")
        fill_rect(c, 12, 21 + bob, 19, 23 + bob, "huit_blue")
        fill_rect(c, 14, 23 + bob, 17, 25 + bob, "huit_blue")
        fill_rect(c, 11, 10 + bob, 20, 18 + bob, "cyan")
        fill_rect(c, 13, 18 + bob, 18, 21 + bob, "cyan")
        fill_rect(c, 14, 21 + bob, 17, 22 + bob, "cyan")
        draw_line(c, 12, 11 + bob, 15, 14 + bob, "white")
        fill_rect(c, 15, 8 + bob, 16, 9 + bob, "gold")
    else:  # coin
        fill_circle(c, 15.5, 16.5 + bob, 7.5, 7.5, "gold")
        fill_circle(c, 16.5, 17.5 + bob, 6.0, 6.0, "orange")
        fill_circle(c, 15.5, 16.5 + bob, 5.2, 5.2, "gold")
        fill_rect(c, 13, 14 + bob, 14, 19 + bob, "white")
        fill_rect(c, 17, 14 + bob, 18, 19 + bob, "white")
        fill_rect(c, 14, 16 + bob, 17, 17 + bob, "white")

    sp_x, sp_y = (6, 7) if f == 0 else (25, 23)
    set_px(c, sp_x, sp_y, "white")
    set_px(c, sp_x - 1, sp_y, "gold")
    set_px(c, sp_x + 1, sp_y, "gold")
    set_px(c, sp_x, sp_y - 1, "gold")
    set_px(c, sp_x, sp_y + 1, "gold")
    return apply_outline(c)


def generate_items() -> None:
    for kind in ("coffee", "noodle", "shield", "coin"):
        frames = [draw_item_frame(kind, 0), draw_item_frame(kind, 1)]
        save_strip_and_single(
            frames,
            IMAGES_DIR / "item" / f"item_{kind}_sheet.png",
            IMAGES_DIR / "item" / f"item_{kind}.png",
        )


# ==============================================================================
# 7. E. 5 VŨ KHÍ ĐỒNG BỘ (64x64)
# ==============================================================================
def draw_weapon_grid(kind: str) -> Grid:
    c = new_grid(32)
    if kind == "pen":
        fill_round_rect(c, 4, 13, 21, 18, "huit_blue")
        fill_rect(c, 6, 13, 19, 14, "cyan")
        fill_rect(c, 6, 17, 19, 18, "panel_dark")
        fill_rect(c, 3, 14, 4, 17, "steel")
        fill_rect(c, 7, 11, 14, 12, "gold")
        fill_rect(c, 22, 14, 25, 17, "white")
        fill_rect(c, 26, 15, 28, 16, "cyan")
    elif kind == "laptop":
        fill_round_rect(c, 7, 7, 24, 19, "panel_dark")
        fill_rect(c, 9, 9, 22, 17, "cyan")
        fill_rect(c, 10, 10, 15, 11, "white")
        fill_rect(c, 10, 13, 18, 14, "huit_blue")
        fill_rect(c, 10, 15, 14, 16, "white")
        fill_round_rect(c, 4, 20, 27, 24, "steel")
        fill_rect(c, 6, 21, 25, 22, "slate_border")
        fill_rect(c, 13, 23, 18, 23, "cyan")
    elif kind == "usb":
        fill_round_rect(c, 5, 11, 19, 20, "gold")
        fill_rect(c, 6, 11, 18, 12, "white")
        fill_rect(c, 6, 19, 18, 20, "orange")
        fill_rect(c, 9, 13, 12, 18, "huit_blue")
        set_px(c, 10, 15, "cyan")
        fill_rect(c, 20, 12, 27, 19, "steel")
        fill_rect(c, 20, 12, 26, 13, "white")
        fill_rect(c, 23, 14, 25, 15, "ink")
        fill_rect(c, 23, 17, 25, 18, "ink")
    elif kind == "boba":
        fill_rect(c, 15, 4, 18, 10, "emerald")
        set_px(c, 15, 5, "white")
        fill_round_rect(c, 8, 10, 23, 13, "white")
        fill_rect(c, 9, 12, 22, 12, "steel")
        fill_round_rect(c, 9, 13, 22, 26, "tan")
        fill_rect(c, 10, 14, 12, 22, "cream")
        fill_rect(c, 20, 14, 22, 25, "orange")
        fill_rect(c, 11, 22, 13, 24, "panel_dark")
        fill_rect(c, 15, 23, 17, 25, "panel_dark")
        fill_rect(c, 18, 21, 20, 23, "panel_dark")
        set_px(c, 11, 22, "steel")
        set_px(c, 15, 23, "steel")
    else:  # textbook
        fill_round_rect(c, 7, 6, 24, 25, "huit_blue")
        fill_rect(c, 7, 6, 11, 25, "gold")
        fill_rect(c, 8, 7, 9, 23, "white")
        fill_rect(c, 22, 7, 25, 24, "cream")
        fill_rect(c, 11, 23, 24, 25, "cream")
        fill_rect(c, 23, 9, 24, 22, "tan")
        fill_rect(c, 13, 10, 20, 15, "cream")
        fill_rect(c, 14, 11, 19, 12, "cyan")
        fill_rect(c, 15, 25, 17, 28, "red")
    return apply_outline(c)


def generate_weapons() -> None:
    w_dir = IMAGES_DIR / "weapon"
    w_dir.mkdir(parents=True, exist_ok=True)
    for kind in ("pen", "laptop", "usb", "boba", "textbook"):
        grid_to_image_2x(draw_weapon_grid(kind)).save(w_dir / f"weapon_{kind}.png", "PNG")


def main() -> None:
    print("Đang sinh toàn bộ 33 PNG pixel art 16 màu đồng bộ (10f / 5f / 10f / 2f)...")
    generate_players()
    generate_enemies_and_bosses()
    generate_items()
    generate_weapons()
    print("Hoàn tất! Toàn bộ 33 file PNG đã được cập nhật trong assets/images/.")


if __name__ == "__main__":
    main()
