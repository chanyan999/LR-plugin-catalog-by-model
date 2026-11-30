#!/usr/bin/env python3
import os
import sys
import math
import shutil
import subprocess
import numpy as np
from PIL import Image
from scipy.ndimage import (
    gaussian_filter,
    gaussian_filter1d,
    binary_dilation,
    binary_erosion,
    binary_fill_holes,
    distance_transform_edt,
    label as cc_label,
)

from onnx_utils import (
    ROOT_DIR,
    load_config,
    resolve_path,
    create_session,
    lua_escape,
    write_progress,
    upright_to_sensor,
    decode_raws,
    SCRFDDetector,
)

IMAGENET_MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32).reshape(1, 3, 1, 1)
IMAGENET_STD = np.array([0.229, 0.224, 0.225], dtype=np.float32).reshape(1, 3, 1, 1)

# segformer_b2_clothes (ATR 18 classes):
# 0:Bg, 1:Hat, 2:Hair, 3:Sunglasses, 4:Upper-clothes, 5:Skirt, 6:Pants, 7:Dress,
# 8:Belt, 9:Left-shoe, 10:Right-shoe, 11:Face, 12:Left-leg, 13:Right-leg,
# 14:Left-arm, 15:Right-arm, 16:Bag, 17:Scarf
BODY_SKIN_CLASSES = {11, 12, 13, 14, 15}
BODY_NON_SKIN_CLASSES = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 16, 17}

# jonathandinu/face-parsing (CelebAMask-HQ 19 classes):
# 0:background, 1:skin, 2:nose, 3:eye_g, 4:l_eye, 5:r_eye, 6:l_brow, 7:r_brow,
# 8:l_ear, 9:r_ear, 10:mouth, 11:u_lip, 12:l_lip, 13:hair, 14:hat, 15:ear_r,
# 16:neck_l, 17:neck, 18:cloth
FACE_SKIN_CLASSES = {1, 2, 17}
FACE_PROTECT_CLASSES = {3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16, 18}


class SegFormerParser:
    def __init__(self, model_path, device="cpu", size=512):
        self.size = size
        self.model_path = model_path
        # SegFormer ONNX graphs have dynamic transformer shapes that can fail CoreML plan compilation;
        # CPUExecutionProvider with Apple Silicon NEON SIMD is fast (~0.6-1.2s) and 100% reliable.
        self.session = create_session(model_path, device="cpu")
        self.input_name = self.session.get_inputs()[0].name

    def parse(self, pil_img, target_w, target_h):
        resized = pil_img.resize((self.size, self.size), Image.BILINEAR)
        arr = np.asarray(resized, dtype=np.float32) / 255.0
        blob = arr.transpose(2, 0, 1)[None, :, :, :]
        blob = (blob - IMAGENET_MEAN) / IMAGENET_STD
        logits = self.session.run(None, {self.input_name: blob})[0][0]  # (C, H_out, W_out)
        c, lh, lw = logits.shape
        up_logits = np.empty((c, target_h, target_w), dtype=np.float32)
        for ch in range(c):
            ch_img = Image.fromarray(logits[ch]).resize((target_w, target_h), Image.BILINEAR)
            up_logits[ch] = np.asarray(ch_img, dtype=np.float32)
        return np.argmax(up_logits, axis=0).astype(np.uint8)


def _make_dab_kernel(r_px, hardness=0.25):
    """Precompute a radial soft-feathered brush kernel matching Lightroom Mask/Paint (Flow=1.0, h=hardness)."""
    r_int = int(math.ceil(r_px))
    yy, xx = np.mgrid[-r_int:r_int + 1, -r_int:r_int + 1]
    d = np.hypot(xx, yy) / max(1e-6, float(r_px))
    kern = np.zeros_like(d, dtype=np.float32)
    kern[d <= hardness] = 1.0
    trans = (d > hardness) & (d < 1.0)
    if np.any(trans):
        t = (d[trans] - hardness) / max(1e-6, (1.0 - hardness))
        # Smoothstep falloff (matches Lightroom radial feather closely)
        kern[trans] = 1.0 - (3.0 * t * t - 2.0 * t * t * t)
    return r_int, kern


def _trace_ordered_contours(border_mask):
    """Order 1-pixel binary boundary pixels into smooth connected chains for continuous contour strokes."""
    ys, xs = np.where(border_mask)
    if len(xs) == 0:
        return []
    unvisited = set(zip(xs.tolist(), ys.tolist()))
    # Prefer cardinal 4-neighbors before diagonals to avoid zigzag steps
    nbrs = [
        (1, 0), (0, 1), (-1, 0), (0, -1),
        (1, 1), (-1, 1), (-1, -1), (1, -1),
    ]

    def walk(start):
        chain = [start]
        cur = start
        while True:
            cx, cy = cur
            nxt = None
            for dx, dy in nbrs:
                cand = (cx + dx, cy + dy)
                if cand in unvisited:
                    nxt = cand
                    break
            if nxt is None:
                break
            unvisited.remove(nxt)
            chain.append(nxt)
            cur = nxt
        return chain

    chains = []
    while unvisited:
        seed = next(iter(unvisited))
        unvisited.remove(seed)
        fwd = walk(seed)
        # Also extend backward from seed in case we started in the middle of an open arc
        bwd = []
        cur = seed
        while True:
            cx, cy = cur
            nxt = None
            for dx, dy in nbrs:
                cand = (cx + dx, cy + dy)
                if cand in unvisited:
                    nxt = cand
                    break
            if nxt is None:
                break
            unvisited.remove(nxt)
            bwd.append(nxt)
            cur = nxt
        if bwd:
            bwd.reverse()
            full = bwd + fwd
        else:
            full = fwd
        chains.append(full)
    return chains


def pack_adaptive_dabs(skin_mask, exif_orient, r_large_ratio=0.011, r_fine_ratio=0.0040, r_ultra_ratio=None, face_mask=None):
    """
    Pack a pixel-exact boolean skin mask into a SILKY-SMOOTH, contour-safe single Lightroom Mask/Paint:
      1. Smooths binary mask curves and filters tiny detached specks.
      2. Keeps ALL interior tiers strictly inside the skin silhouette (dist >= 1.04*r -> zero contour bleed!).
      3. Progressively subdivides the near-contour zone down to micro-brushes (r_c1=0.0024 -> r_c2=0.0014/0.0011)
         strictly tucked inside dist >= 1.00*r so the sharp silhouette of jawline, eyelids, lips, hair & clothes
         is NEVER softened or distorted — while merging all tiers into ONE single Mask/Paint area!
    """
    h, w = skin_mask.shape
    max_dim = float(max(w, h))

    # 1. Smooth binary mask silhouette so pixel stairs become organic smooth curves,
    #    and drop tiny detached specks (e.g. 2-4px gaps between hair strands / eyelashes)
    smooth_sigma = max(1.8, max_dim * 0.0012)
    smooth_mask = gaussian_filter(skin_mask.astype(np.float32), sigma=smooth_sigma) >= 0.50
    labeled_s, num_s = cc_label(smooth_mask)
    if num_s > 1:
        min_skin_area = max(80, int(max_dim * max_dim * 0.00004))
        counts_s = np.bincount(labeled_s.ravel())
        keep_s = counts_s >= min_skin_area
        keep_s[0] = False
        smooth_mask = keep_s[labeled_s]
    dist = distance_transform_edt(smooth_mask)

    face_zone = binary_dilation(face_mask, iterations=max(6, int(max_dim * 0.004))) if face_mask is not None else None

    r_xl_ratio = max(0.030, r_large_ratio * 2.6)
    r_xl_px = max(28.0, r_xl_ratio * max_dim)
    r_large_eff = max(0.014, r_large_ratio * 1.25)
    r_large_px = max(14.0, r_large_eff * max_dim)
    r_med_ratio = (r_large_eff + r_fine_ratio) * 0.46
    r_med_px = max(8.0, r_med_ratio * max_dim)
    r_fine_px = max(5.0, r_fine_ratio * max_dim)

    # Contour micro-subdivision tiers (strictly tucked inside contour so edges are NEVER affected!)
    r_c1_ratio = 0.0024
    r_c1_px = max(4.2, r_c1_ratio * max_dim)
    if r_ultra_ratio is not None and r_ultra_ratio > 0:
        r_c2_ratio = min(0.0012, float(r_ultra_ratio) * 0.55)
    else:
        r_c2_ratio = 0.0015
    r_c2_px = max(2.6, r_c2_ratio * max_dim)

    alpha_map = np.zeros((h, w), dtype=np.float32)
    kernel_cache = {}

    def stamp_alpha(cx, cy, r_px):
        key = round(r_px, 2)
        if key not in kernel_cache:
            kernel_cache[key] = _make_dab_kernel(r_px, hardness=0.25)
        r_int, kern = kernel_cache[key]
        ix, iy = int(round(cx)), int(round(cy))
        y0 = max(0, iy - r_int)
        y1 = min(h, iy + r_int + 1)
        x0 = max(0, ix - r_int)
        x1 = min(w, ix + r_int + 1)
        if y0 >= y1 or x0 >= x1:
            return
        ky0 = y0 - (iy - r_int)
        ky1 = ky0 + (y1 - y0)
        kx0 = x0 - (ix - r_int)
        kx1 = kx0 + (x1 - x0)
        k_sl = kern[ky0:ky1, kx0:kx1]
        a_sl = alpha_map[y0:y1, x0:x1]
        # Exact Flow=1.0 alpha-over compositing
        alpha_map[y0:y1, x0:x1] = 1.0 - (1.0 - a_sl) * (1.0 - k_sl)

    def make_clean_eroded(min_d_px, min_area_mult=1.5):
        er = dist >= min_d_px
        lbl, n_c = cc_label(er)
        if n_c > 1:
            min_px = max(18, int(math.pi * min_d_px * min_d_px * min_area_mult))
            cnt = np.bincount(lbl.ravel())
            keep = cnt >= min_px
            keep[0] = False
            er = keep[lbl]
        return er

    # Valid core masks: c2 micro-contour ONLY refines real skin regions already in valid_c1
    # (prevents tiny hair-gap slivers from ever spawning floating specks!)
    valid_c1 = make_clean_eroded(r_c1_px * 1.02, min_area_mult=1.8)
    valid_c2_raw = dist >= (r_c2_px * 1.00)
    lbl_c2, n_c2 = cc_label(valid_c2_raw)
    if n_c2 > 0:
        # Keep only c2 connected components that overlap with a real valid_c1 skin region
        touched_ids = np.unique(lbl_c2[valid_c1])
        keep_c2 = np.zeros(n_c2 + 1, dtype=bool)
        keep_c2[touched_ids] = True
        keep_c2[0] = False
        valid_c2 = keep_c2[lbl_c2]
    else:
        valid_c2 = valid_c2_raw

    def place_hex_tier(r_ratio, r_px, min_dist_mult, step_mult, alpha_thresh, valid_mask=None):
        """Place dabs on a staggered hexagonal lattice wherever accumulated alpha < alpha_thresh."""
        step_x = max(2.0, r_px * step_mult)
        step_y = max(2.0, step_x * 0.8660254)
        pts = []
        row_idx = 0
        y_f = step_y * 0.5
        min_d = r_px * min_dist_mult
        vmask = valid_mask if valid_mask is not None else valid_c1
        while y_f < h - 1:
            y = int(round(y_f))
            x_off = (step_x * 0.5) if (row_idx % 2 == 1) else 0.0
            x_f = step_x * 0.5 + x_off
            while x_f < w - 1:
                x = int(round(x_f))
                if vmask[y, x] and dist[y, x] >= min_d and (alpha_thresh is None or alpha_map[y, x] < alpha_thresh):
                    sx, sy = upright_to_sensor(x / float(w), y / float(h), exif_orient)
                    pts.append((sx, sy))
                    stamp_alpha(x, y, r_px)
                x_f += step_x
            y_f += step_y
            row_idx += 1
        return pts

    def trace_contour_ribbon(r_ratio, r_px, eroded_mask, min_safe_dist, arc_mult=0.44, alpha_cap=None, face_alpha_cap=None):
        """Trace smoothed boundary curves strictly inside skin silhouette -> razor-clean contour, zero bleed!"""
        if not np.any(eroded_mask):
            return []
        border = eroded_mask & (~binary_erosion(eroded_mask, structure=np.ones((3, 3), dtype=bool)))
        chains = _trace_ordered_contours(border)
        pts = []
        step_arc = max(1.4, r_px * arc_mult)
        min_chain_len = max(8, int(round(r_px * 1.6)))
        for ch in chains:
            n = len(ch)
            if n < min_chain_len:
                continue
            arr = np.asarray(ch, dtype=np.float32)
            xs_c, ys_c = arr[:, 0], arr[:, 1]
            if n >= 6:
                closed = (abs(xs_c[0] - xs_c[-1]) <= 2.0 and abs(ys_c[0] - ys_c[-1]) <= 2.0)
                mode = "wrap" if closed else "nearest"
                sig = min(2.2, max(1.2, r_px * 0.35))
                xs_s = gaussian_filter1d(xs_c, sigma=sig, mode=mode)
                ys_s = gaussian_filter1d(ys_c, sigma=sig, mode=mode)
                if closed:
                    xs_s = np.append(xs_s, xs_s[0])
                    ys_s = np.append(ys_s, ys_s[0])
            else:
                xs_s, ys_s = xs_c, ys_c

            dx = np.diff(xs_s)
            dy = np.diff(ys_s)
            seg_len = np.hypot(dx, dy)
            cum = np.concatenate(([0.0], np.cumsum(seg_len)))
            total_len = float(cum[-1])
            if total_len < 1e-3:
                sample_x = [float(xs_s[0])]
                sample_y = [float(ys_s[0])]
            else:
                n_steps = max(1, int(round(total_len / step_arc)))
                s_vals = np.linspace(0.0, total_len, n_steps, endpoint=False)
                sample_x = np.interp(s_vals, cum, xs_s)
                sample_y = np.interp(s_vals, cum, ys_s)

            for px_f, py_f in zip(sample_x, sample_y):
                px_c = max(0.0, min(w - 1.0, float(px_f)))
                py_c = max(0.0, min(h - 1.0, float(py_f)))
                ix, iy = int(round(px_c)), int(round(py_c))
                # Strictly keep dab outer radius inside skin silhouette (never bleed over contour!)
                if dist[iy, ix] < min_safe_dist:
                    continue
                if alpha_cap is not None:
                    cap = face_alpha_cap if (face_alpha_cap is not None and face_zone is not None and face_zone[iy, ix]) else alpha_cap
                    if alpha_map[iy, ix] >= cap:
                        continue
                sx, sy = upright_to_sensor(px_c / float(w), py_c / float(h), exif_orient)
                pts.append((sx, sy))
                stamp_alpha(px_c, py_c, r_px)
        return pts

    # Step 1: Large -> Medium -> Fine interior hex fill (ALL >= 1.04*r from boundary -> 0% contour touch!)
    xl_pts = place_hex_tier(r_xl_ratio, r_xl_px, min_dist_mult=1.06, step_mult=0.65, alpha_thresh=0.98)
    large_pts = place_hex_tier(r_large_eff, r_large_px, min_dist_mult=1.05, step_mult=0.60, alpha_thresh=0.975)
    med_pts = place_hex_tier(r_med_ratio, r_med_px, min_dist_mult=1.05, step_mult=0.56, alpha_thresh=0.97)
    fine_pts = place_hex_tier(r_fine_ratio, r_fine_px, min_dist_mult=1.04, step_mult=0.54, alpha_thresh=0.96)

    # Step 2: Primary fine contour ribbon (r_c1=0.0024) strictly tucked inside dist >= 1.02*r_c1
    c1_pts = trace_contour_ribbon(
        r_c1_ratio, r_c1_px, valid_c1,
        min_safe_dist=r_c1_px * 1.00,
        arc_mult=0.44,
        alpha_cap=None,
    )
    # Fill only genuine interior seam gaps between fine tier and c1 contour ribbon
    c1_pts.extend(place_hex_tier(r_c1_ratio, r_c1_px, min_dist_mult=1.06, step_mult=0.56, alpha_thresh=0.93, valid_mask=valid_c1))

    # Step 3: Continuous micro-contour ribbon (r_c2=0.0015 / 0.0012) strictly tucked inside dist >= 1.00*r_c2
    #         Continuous on face contours (zero lip/eye scallops!) + adaptive on tight body corners
    if face_zone is not None:
        valid_c2_face = valid_c2 & face_zone
        c2_pts = trace_contour_ribbon(
            r_c2_ratio, r_c2_px, valid_c2_face,
            min_safe_dist=r_c2_px * 1.00,
            arc_mult=0.38,
            alpha_cap=None,
        )
        # Also refine tight non-face body corners (fingers, straps) where c1 left alpha < 0.72
        valid_c2_body = valid_c2 & (~face_zone)
        c2_pts.extend(trace_contour_ribbon(
            r_c2_ratio, r_c2_px, valid_c2_body,
            min_safe_dist=r_c2_px * 1.00,
            arc_mult=0.42,
            alpha_cap=0.72,
        ))
    else:
        c2_pts = trace_contour_ribbon(
            r_c2_ratio, r_c2_px, valid_c2,
            min_safe_dist=r_c2_px * 1.00,
            arc_mult=0.40,
            alpha_cap=None,
        )
    c2_pts.extend(place_hex_tier(r_c2_ratio, r_c2_px, min_dist_mult=1.05, step_mult=0.55, alpha_thresh=0.88, valid_mask=valid_c2))

    # Merge all tiers cleanly by radius (largest -> smallest) for ONE single Lightroom Mask/Paint area!
    strokes = []
    for r_val, pts in (
        (r_xl_ratio, xl_pts),
        (r_large_eff, large_pts),
        (r_med_ratio, med_pts),
        (r_fine_ratio, fine_pts),
        (r_c1_ratio, c1_pts),
        (r_c2_ratio, c2_pts),
    ):
        if pts:
            strokes.append({"r": r_val, "points": pts})

    return strokes


def detect_skin_blemishes(rgb_arr, skin_mask, face_mask, face_protect_mask, body_non_skin, exif_orient, st_cfg):
    """
    Detect localized skin blemishes with:
      1. STRICT skin-only donor sampling (100% inside pure skin + feather margin, same skin component,
         never sampling from clothes, hair, eyes, lips, or background!).
      2. Contour-adaptive spot radius clamping near edges so heal spots never distort contours.
    """
    h, w, _ = rgb_arr.shape
    min_dim = float(min(w, h))
    max_dim = float(max(w, h))

    r = rgb_arr[:, :, 0].astype(np.float32)
    g = rgb_arr[:, :, 1].astype(np.float32)
    b = rgb_arr[:, :, 2].astype(np.float32)
    luma = 0.299 * r + 0.587 * g + 0.114 * b
    redness = 0.5 * r - 0.418688 * g - 0.081312 * b + 128.0

    # Strict pure-skin mask excluding clothes/hair/accessories + dilated eyes/brows/lips/mouth
    non_skin_buf = binary_dilation(body_non_skin, iterations=max(4, int(min_dim * 0.004))) if body_non_skin is not None else np.zeros((h, w), dtype=bool)
    face_prot_buf = binary_dilation(face_protect_mask, iterations=max(6, int(min_dim * 0.0055)))
    strict_skin = skin_mask & (~non_skin_buf) & (~face_prot_buf)

    # Exact Euclidean distance from EVERY non-skin / contour pixel
    dist_strict = distance_transform_edt(strict_skin)
    skin_cc, _ = cc_label(strict_skin)

    safe_margin = max(6.0, min_dim * 0.0045)
    interior_skin = dist_strict >= safe_margin

    # Local roughness (rejects textured edges / stray strands)
    tex_m = gaussian_filter(luma, sigma=2.5)
    tex_m2 = gaussian_filter(luma * luma, sigma=2.5)
    local_std = np.sqrt(np.maximum(0.0, tex_m2 - tex_m * tex_m))

    blur_sigma = max(4.0, min(11.0, min_dim * 0.0045))
    smooth_l = gaussian_filter(luma, sigma=blur_sigma)
    smooth_r = gaussian_filter(redness, sigma=blur_sigma)

    gy, gx = np.gradient(smooth_l)
    smooth_grad = gaussian_filter(np.hypot(gx, gy), sigma=2.0)

    blemish_thresh = float(st_cfg.get("blemish_threshold", 8.5))
    ring_min = float(st_cfg.get("ring_contrast_min", 4.5))
    max_spots = int(st_cfg.get("max_spots", 35))

    dark_diff = np.maximum(0.0, smooth_l - luma)
    bright_diff = np.maximum(0.0, luma - smooth_l)
    red_diff = np.maximum(0.0, redness - smooth_r)
    score_map = np.maximum(dark_diff * 0.95 + red_diff * 2.20, bright_diff * 0.85)

    valid_cand = interior_skin & (smooth_grad < 3.0) & (local_std < 12.0) & (score_map > blemish_thresh)
    labeled, num_comp = cc_label(valid_cand)

    min_area = 3
    max_area = max(85, int(min_dim * min_dim * 0.00014))
    min_r_px = max(3.5, min_dim * 0.0026)
    max_r_px = max(10.0, min_dim * 0.0085)

    raw_spots = []
    if num_comp > 0:
        from scipy.ndimage import find_objects
        slices = find_objects(labeled)
        for comp_id, sl in enumerate(slices, start=1):
            if sl is None:
                continue
            ys, xs = sl
            sub = labeled[ys, xs] == comp_id
            area = int(np.sum(sub))
            if area < min_area or area > max_area:
                continue
            bh = ys.stop - ys.start
            bw = xs.stop - xs.start
            aspect = max(bw, bh) / max(1.0, float(min(bw, bh)))
            if aspect > 2.1:
                continue

            sub_scores = score_map[ys, xs][sub]
            yy_rel, xx_rel = np.where(sub)
            w_sum = float(np.sum(sub_scores)) + 1e-6
            cy = float(ys.start + np.sum(yy_rel * sub_scores) / w_sum)
            cx = float(xs.start + np.sum(xx_rel * sub_scores) / w_sum)
            peak = float(np.max(sub_scores))

            cxi, cyi = int(round(cx)), int(round(cy))
            d_edge = float(dist_strict[cyi, cxi])
            if d_edge < min_r_px * 1.55:
                continue

            raw_r = math.sqrt(area / math.pi)
            r_px = max(min_r_px, min(max_r_px, raw_r * 1.85 + 2.2))
            # Clamp target radius near contours so heal circle + feather NEVER crosses silhouette!
            r_px = min(r_px, d_edge * 0.62)
            if r_px < max(3.0, min_dim * 0.0022):
                continue

            center_l = float(luma[cyi, cxi])
            center_r = float(redness[cyi, cxi])
            if (float(smooth_l[cyi, cxi]) - center_l) > 50.0:
                continue

            is_bright = (center_l - float(smooth_l[cyi, cxi])) > (float(smooth_l[cyi, cxi]) - center_l)
            ring_dist = max(4.5, raw_r * 2.1 + 3.0)

            surround_ok = 0
            contrast_ok = 0
            for k in range(8):
                ang = k * (math.pi / 4.0)
                rx = int(round(cx + math.cos(ang) * ring_dist))
                ry = int(round(cy + math.sin(ang) * ring_dist))
                if rx < 2 or rx >= w - 2 or ry < 2 or ry >= h - 2:
                    continue
                if interior_skin[ry, rx] and local_std[ry, rx] < 11.0:
                    surround_ok += 1
                    if is_bright:
                        c_val = max(0.0, center_l - float(luma[ry, rx])) * 0.85
                    else:
                        d_l = max(0.0, float(luma[ry, rx]) - center_l)
                        d_r = max(0.0, center_r - float(redness[ry, rx]))
                        c_val = d_l * 0.95 + d_r * 2.20
                    if c_val >= ring_min:
                        contrast_ok += 1

            if surround_ok >= 7 and contrast_ok >= 6:
                bonus = 1.35 if face_mask[cyi, cxi] else 1.0
                raw_spots.append((cx, cy, r_px, peak * bonus))

    raw_spots.sort(key=lambda t: -t[3])
    kept = []
    for sp in raw_spots:
        if any(math.hypot(sp[0] - k[0], sp[1] - k[1]) < (sp[2] + k[2]) * 0.9 for k in kept):
            continue
        kept.append(sp)
        if len(kept) >= max_spots:
            break

    # Find matching 100%-pure-skin donor patch for each blemish + transform to RAW sensor space!
    final_spots = []
    for cx, cy, r_px, _ in kept:
        bx, by = int(round(cx)), int(round(cy))
        target_l = float(smooth_l[by, bx])
        target_r = float(smooth_r[by, bx])
        target_cc = int(skin_cc[by, bx])
        target_is_face = bool(face_mask[by, bx])
        if target_cc == 0:
            continue

        # Full donor circle + Lightroom Feather=0.55 blend halo must stay 100% strictly inside pure skin!
        min_donor_edge_dist = r_px * 1.80 + 4.0
        r_chk = max(3, int(math.ceil(r_px * 1.45)))
        best_sx, best_sy, best_cost = -1.0, -1.0, 1e9

        for mult in (2.2, 2.8, 3.6, 4.6, 5.8):
            dist_d = r_px * mult
            for a_idx in range(24):
                ang = a_idx * (2.0 * math.pi / 24.0)
                sx = int(round(cx + math.cos(ang) * dist_d))
                sy = int(round(cy + math.sin(ang) * dist_d))
                if sx < r_chk + 2 or sx >= w - r_chk - 2 or sy < r_chk + 2 or sy >= h - r_chk - 2:
                    continue
                # Hard rule 1: Donor center + entire feathered radius strictly inside pure skin
                if float(dist_strict[sy, sx]) < min_donor_edge_dist:
                    continue
                # Hard rule 2: Same connected skin region & same face/body domain (never cross gaps/clothes!)
                if int(skin_cc[sy, sx]) != target_cc or bool(face_mask[sy, sx]) != target_is_face:
                    continue
                if valid_cand[sy, sx] or float(local_std[sy, sx]) > 9.5 or float(smooth_grad[sy, sx]) > 2.5:
                    continue

                # Hard rule 3: Full patch verification (0 non-skin pixels, 0 blemish pixels, smooth skin only)
                y0, y1 = sy - r_chk, sy + r_chk + 1
                x0, x1 = sx - r_chk, sx + r_chk + 1
                if not np.all(strict_skin[y0:y1, x0:x1]):
                    continue
                if np.any(valid_cand[y0:y1, x0:x1]):
                    continue
                if float(np.max(local_std[y0:y1, x0:x1])) > 11.0 or float(np.max(smooth_grad[y0:y1, x0:x1])) > 3.0:
                    continue

                l_diff = abs(float(smooth_l[sy, sx]) - target_l)
                r_diff = abs(float(smooth_r[sy, sx]) - target_r)
                if l_diff > 14.0 or r_diff > 6.5:
                    continue

                # Prefer closest tone + smoothest texture + deeper inside skin (away from contour!)
                depth_bonus = min(40.0, float(dist_strict[sy, sx])) * 0.08
                cost = l_diff + r_diff * 1.4 + float(local_std[sy, sx]) * 1.2 + float(smooth_grad[sy, sx]) * 1.8 - depth_bonus
                if cost < best_cost:
                    best_cost = cost
                    best_sx, best_sy = float(sx), float(sy)

        if best_sx >= 0:
            xs, ys = upright_to_sensor(cx / w, cy / h, exif_orient)
            sxs, sys_c = upright_to_sensor(best_sx / w, best_sy / h, exif_orient)
            final_spots.append({
                "x": xs,
                "y": ys,
                "r": r_px / max_dim,
                "sx": sxs,
                "sy": sys_c,
            })

    return final_spots


def run_onnx_skin_retouch(paths_file, out_lua_file, strength, cfg, progress_file=None):
    sr_cfg = cfg.get("skin_retouch", {})
    device = cfg.get("device", "coreml")
    body_model_path = resolve_path(sr_cfg.get("body_parsing_model", "models/segformer_b2_clothes.onnx"))
    face_model_path = resolve_path(sr_cfg.get("face_parsing_model", "models/face_parsing.onnx"))
    det_model_path = resolve_path(sr_cfg.get("face_detector_model", "models/det_10g.onnx"))
    use_apple_person = bool(sr_cfg.get("use_apple_person_mask", True))
    max_size = int(sr_cfg.get("analysis_max_size", 2048))
    r_large_ratio = float(sr_cfg.get("brush_large_ratio", 0.011))
    r_fine_ratio = float(sr_cfg.get("brush_fine_ratio", 0.0040))
    brush_precision = sr_cfg.get("brush_precision", "standard")
    r_ultra_ratio = float(sr_cfg.get("brush_ultra_ratio", 0.0022)) if brush_precision == "ultra" else None
    backend_label = f"{os.path.basename(body_model_path)} + {os.path.basename(face_model_path)}" + (
        " [極細3層筆刷]" if brush_precision == "ultra" else " [標準2層筆刷]"
    )
    # Read custom skin blemish parameters directly from config.json (fallback to legacy strengths table if present)
    legacy_st = sr_cfg.get("strengths", {}).get(strength, {})
    blemish_thresh = float(sr_cfg.get("blemish_threshold", legacy_st.get("blemish_threshold", 8.5)))
    ring_min = float(sr_cfg.get("ring_contrast_min", max(1.2, blemish_thresh * 0.52)))
    max_spots = int(sr_cfg.get("max_spots", legacy_st.get("max_spots", 35)))
    st_cfg = {
        "blemish_threshold": blemish_thresh,
        "ring_contrast_min": ring_min,
        "max_spots": max_spots,
    }

    tmp_dir, decoded_items = decode_raws(
        paths_file,
        max_size=max_size,
        person_mask=use_apple_person,
        raw_sensor=True,
        progress_file=progress_file,
        progress_range=(0.02, 0.20),
    )
    results = []
    try:
        write_progress(progress_file, 0.22, "正在載入 SegFormer 全身與臉部 19 類分割模型...")
        body_parser = SegFormerParser(body_model_path, device=device, size=512)
        face_parser = SegFormerParser(face_model_path, device=device, size=512)
        face_detector = SCRFDDetector(det_model_path, device=device)

        total_items = max(1, len(decoded_items))
        for idx_i, item in enumerate(decoded_items):
            base_f = 0.24 + 0.68 * (idx_i / total_items)
            step_f = 0.68 / total_items
            fname = os.path.basename(item["inputPath"])
            write_progress(progress_file, base_f, f"({idx_i + 1}/{total_items}) {fname}：全身語義分割中...")

            pil_img = Image.open(item["imagePath"]).convert("RGB")
            w, h = pil_img.size
            rgb_arr = np.asarray(pil_img, dtype=np.uint8)
            exif_orient = int(item["exifOrientation"])

            # Load Apple Neural Engine Person Segmentation mask
            if item.get("maskPath") and os.path.exists(item["maskPath"]):
                pm_img = Image.open(item["maskPath"]).convert("L").resize((w, h), Image.BILINEAR)
                person_mask = (np.asarray(pm_img, dtype=np.float32) / 255.0) > 0.55
            else:
                person_mask = np.ones((h, w), dtype=bool)

            # 1. Full-body semantic parsing (SegFormer-B2 Clothes 18 classes)
            body_cls = body_parser.parse(pil_img, w, h)
            body_limbs = np.isin(body_cls, list(BODY_SKIN_CLASSES))
            body_non_skin = np.isin(body_cls, list(BODY_NON_SKIN_CLASSES))

            rf = rgb_arr[:, :, 0].astype(np.float32)
            gf = rgb_arr[:, :, 1].astype(np.float32)
            bf = rgb_arr[:, :, 2].astype(np.float32)
            yy_all = 0.299 * rf + 0.587 * gf + 0.114 * bf
            cr_all = 0.5 * rf - 0.418688 * gf - 0.081312 * bf + 128.0
            max_c = np.maximum(np.maximum(rf, gf), bf)
            min_c = np.minimum(np.minimum(rf, gf), bf)
            sat_all = (max_c - min_c) / np.maximum(1.0, max_c)
            bright_white_cloth = (yy_all > 212.0) & (sat_all < 0.10) & (cr_all < 131.0)

            clothes_dilated = binary_dilation(body_non_skin, iterations=1)
            exposed_torso = person_mask & (body_cls == 0) & (~clothes_dilated) & (~bright_white_cloth)
            skin_mask = (body_limbs | exposed_torso) & person_mask & (~body_non_skin) & (~bright_white_cloth)

            # 2. High-resolution 19-class Face Parsing on every detected face
            write_progress(progress_file, base_f + step_f * 0.40, f"({idx_i + 1}/{total_items}) {fname}：臉部 19 類五官精細分割中...")
            dets = face_detector.detect(pil_img, score_thresh=0.45, min_face_size=24)
            face_mask = np.zeros((h, w), dtype=bool)
            face_protect_mask = np.zeros((h, w), dtype=bool)
            spot_protect_mask = np.zeros((h, w), dtype=bool)

            for d in dets:
                x1, y1, x2, y2 = d["bbox"]
                fw, fh = x2 - x1, y2 - y1
                cx1 = max(0, int(round(x1 - fw * 0.45)))
                cy1 = max(0, int(round(y1 - fh * 0.50)))
                cx2 = min(w, int(round(x2 + fw * 0.45)))
                cy2 = min(h, int(round(y2 + fh * 0.45)))
                cw, ch = cx2 - cx1, cy2 - cy1
                if cw < 24 or ch < 24:
                    continue

                face_crop = pil_img.crop((cx1, cy1, cx2, cy2))
                fcls = face_parser.parse(face_crop, cw, ch)

                f_skin = np.isin(fcls, list(FACE_SKIN_CLASSES))
                # Non-mouth/non-eye facial protection (hair, hat, earrings, necklace, clothes)
                f_other_prot = np.isin(fcls, [13, 14, 15, 16, 18])

                # 1. Eyes (3:glasses, 4:l_eye, 5:r_eye): fill pupil holes + snug eyelash padding
                f_eyes = binary_fill_holes(np.isin(fcls, [3, 4, 5]))
                eye_pad = max(3, int(round(min(cw, ch) * 0.011)))
                f_eyes_prot = binary_dilation(f_eyes, iterations=eye_pad)

                # 2. Eyebrows (6:l_brow, 7:r_brow): minimal padding so forehead/upper-eyelid skin stays covered
                f_brows = np.isin(fcls, [6, 7])
                brow_pad = max(1, int(round(min(cw, ch) * 0.003)))
                f_brows_prot = binary_dilation(f_brows, iterations=brow_pad)

                # 3. Mouth & Lips (10:mouth/teeth/tongue, 11:u_lip, 12:l_lip):
                #    Sample the full mouth+lips region, keep inner mouth (10) 100% protected + keep the
                #    main core (~75-80%) of the lips protected, and reclaim the thin outer lip rim (plus
                #    eliminate outward lip dilation!) so the soft feathered skin mask covers ALL upper-lip,
                #    philtrum, mouth-corner, and chin skin seamlessly without a pale halo around the lips!
                f_inner_mouth = binary_fill_holes(fcls == 10)
                f_lips_full = binary_fill_holes(np.isin(fcls, [10, 11, 12]))
                if np.any(f_lips_full):
                    dist_lips = distance_transform_edt(f_lips_full)
                    max_lip_r = float(np.max(dist_lips))
                    # Trim only the outer ~22% rim (capped 2..5px) so main lip body + teeth/tongue stay protected
                    lip_trim = max(2.0, min(5.5, max_lip_r * 0.24))
                    f_mouth_core = f_inner_mouth | (dist_lips >= lip_trim)
                else:
                    f_mouth_core = f_inner_mouth

                # Reclaim thin outer lip rim into face skin for smooth mask transition right up to lip edge
                f_lip_rim = f_lips_full & (~f_mouth_core) & (~f_other_prot)
                f_skin_mask = f_skin | f_lip_rim

                f_prot_for_mask = f_other_prot | f_eyes_prot | f_brows_prot | f_mouth_core
                f_region = f_skin_mask | f_prot_for_mask

                sub_skin = skin_mask[cy1:cy2, cx1:cx2]
                sub_skin[f_region] = f_skin_mask[f_region] & (~f_prot_for_mask[f_region])
                skin_mask[cy1:cy2, cx1:cx2] = sub_skin

                face_mask[cy1:cy2, cx1:cx2] |= (f_skin & (~f_prot_for_mask))
                face_protect_mask[cy1:cy2, cx1:cx2] |= f_prot_for_mask

                # For Heal spots (RetouchAreas), ALWAYS protect 100% of full lips + buffer (never heal/sample on lips!)
                f_lips_spot_prot = binary_dilation(f_lips_full, iterations=max(2, int(round(min(cw, ch) * 0.008))))
                spot_protect_mask[cy1:cy2, cx1:cx2] |= (f_other_prot | f_eyes_prot | f_brows_prot | f_lips_spot_prot)

            skin_mask = binary_dilation(binary_erosion(skin_mask, iterations=2), iterations=2)
            skin_mask &= ~face_protect_mask

            if len(dets) == 0 and not np.any(skin_mask):
                results.append({
                    "inputPath": item["inputPath"],
                    "exifOrientation": exif_orient,
                    "faceCount": 0,
                    "spots": [],
                    "skinStrokes": [],
                })
                continue

            # 3. Contour-subdivided single-mask packing + strict pure-skin blemish detection
            write_progress(progress_file, base_f + step_f * 0.72, f"({idx_i + 1}/{total_items}) {fname}：皮膚瑕疵偵測與輪廓細分單一 Mask 生成...")
            skin_strokes = pack_adaptive_dabs(skin_mask, exif_orient, r_large_ratio, r_fine_ratio, r_ultra_ratio, face_mask=face_mask)
            spots = detect_skin_blemishes(rgb_arr, skin_mask, face_mask, spot_protect_mask, body_non_skin, exif_orient, st_cfg)

            sys.stderr.write(
                f"[ONNX Semantic Skin] {os.path.basename(item['inputPath'])}: "
                f"faces={len(dets)}, blemishes={len(spots)}, "
                f"dabs={sum(len(s['points']) for s in skin_strokes)}\n"
            )
            results.append({
                "inputPath": item["inputPath"],
                "exifOrientation": exif_orient,
                "faceCount": max(1, len(dets)) if np.any(skin_mask) else 0,
                "spots": spots,
                "skinStrokes": skin_strokes,
            })
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)

    # Write streaming AGY_SKIN_V2 format (zero Lua dofile / zero Lua 5.1 constant table limit -> scales to 10,000+ photos!)
    clean_backend = backend_label.replace("\t", " ").replace("\r", " ").replace("\n", " ")
    tmp_out = out_lua_file + ".tmp"
    with open(tmp_out, "w", encoding="utf-8") as f:
        f.write("AGY_SKIN_V2\n")
        for r in results:
            in_path = r["inputPath"].replace("\r", "").replace("\n", "")
            f.write(
                f"P\t{r['exifOrientation']}\t{r['faceCount']}\t{len(r['spots'])}\t{clean_backend}\t{in_path}\n"
            )
            for sp in r["spots"]:
                f.write(
                    f"S\t{sp['x']:.6f}\t{sp['y']:.6f}\t{sp['r']:.6f}\t{sp['sx']:.6f}\t{sp['sy']:.6f}\n"
                )
            for st in r["skinStrokes"]:
                pts = st["points"]
                if not pts:
                    continue
                r_str = f"{st['r']:.6f}"
                # Chunk up to 150 points per line so Lua line buffers stay small and fast
                for k in range(0, len(pts), 150):
                    chunk = pts[k : k + 150]
                    pts_str = " ".join(f"{p[0]:.6f} {p[1]:.6f}" for p in chunk)
                    f.write(f"D\t{r_str}\t{pts_str}\n")
            f.write("E\n")
    os.replace(tmp_out, out_lua_file)


def main():
    if len(sys.argv) < 3:
        sys.stderr.write("Usage: skin_retouch_engine.py <paths_txt> <output_lua> [--strength light|medium|strong] [--progress <file>]\n")
        sys.exit(1)

    paths_file = sys.argv[1]
    out_lua_file = sys.argv[2]
    strength = "medium"
    if "--strength" in sys.argv:
        idx = sys.argv.index("--strength")
        if idx + 1 < len(sys.argv):
            strength = sys.argv[idx + 1]
    progress_file = None
    if "--progress" in sys.argv:
        idx = sys.argv.index("--progress")
        if idx + 1 < len(sys.argv):
            progress_file = sys.argv[idx + 1]

    cfg = load_config()
    backend = cfg.get("skin_retouch", {}).get("backend", "onnx_semantic")

    if backend == "apple_vision":
        write_progress(progress_file, 0.15, "正在執行 Apple Vision 皮膚分析與瑕疵偵測...")
        sr_cfg = cfg.get("skin_retouch", {})
        b_thresh = float(sr_cfg.get("blemish_threshold", 8.5))
        m_spots = int(sr_cfg.get("max_spots", 35))
        apple_cli = os.path.join(ROOT_DIR, "AntigravitySkinRetouch.lrplugin", "skin_retouch_cli")
        subprocess.run(
            [
                apple_cli, paths_file, out_lua_file,
                "--mode", "develop",
                "--strength", strength,
                "--blemish-threshold", f"{b_thresh:.2f}",
                "--max-spots", str(m_spots),
            ],
            check=True,
        )
        write_progress(progress_file, 0.92, "分析完成，正在套用至原 RAW...")
        return

    run_onnx_skin_retouch(paths_file, out_lua_file, strength, cfg, progress_file=progress_file)
    write_progress(progress_file, 0.94, "AI 分析完成，正在套用至 Lightroom RAW...")


if __name__ == "__main__":
    main()
