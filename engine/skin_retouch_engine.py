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
    binary_dilation,
    binary_erosion,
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


def pack_adaptive_dabs(skin_mask, exif_orient, r_large_ratio=0.011, r_fine_ratio=0.0040, r_ultra_ratio=None):
    """
    Pack a pixel-exact boolean skin mask into 2 or 3 adaptive brush sizes (large interior + fine edge [+ ultra edge])
    so Lightroom renders a near-pixel-exact skin mask inside ONE SINGLE Mask/Paint!
    """
    h, w = skin_mask.shape
    max_dim = float(max(w, h))
    dist = distance_transform_edt(skin_mask)

    r_large_px = max(8.0, r_large_ratio * max_dim)
    r_fine_px = max(3.0, r_fine_ratio * max_dim)

    covered = np.zeros((h, w), dtype=bool)
    strokes = []

    def stamp_covered(cx, cy, rad_px):
        r_int = int(math.ceil(rad_px))
        y0 = max(0, cy - r_int)
        y1 = min(h, cy + r_int + 1)
        x0 = max(0, cx - r_int)
        x1 = min(w, cx + r_int + 1)
        yy, xx = np.ogrid[y0:y1, x0:x1]
        covered[y0:y1, x0:x1] |= ((xx - cx) ** 2 + (yy - cy) ** 2) <= (rad_px * rad_px)

    # Tier 1: Large interior dabs (stay safely inside edge by 1.25 * r_large_px so zero bleed!)
    step_l = max(8, int(round(r_large_px * 1.15)))
    large_pts = []
    for y in range(step_l // 2, h - step_l // 2, step_l):
        for x in range(step_l // 2, w - step_l // 2, step_l):
            if dist[y, x] >= r_large_px * 1.25:
                u, v = x / float(w), y / float(h)
                sx, sy = upright_to_sensor(u, v, exif_orient)
                large_pts.append((sx, sy))
                stamp_covered(x, y, r_large_px * 0.95)
    if large_pts:
        strokes.append({"r": r_large_ratio, "points": large_pts})

    # Tier 2: Fine precision dabs covering remaining uncovered skin & crisp boundaries!
    step_f = max(4, int(round(r_fine_px * 1.10)))
    fine_pts = []
    for y in range(step_f // 2, h - step_f // 2, step_f):
        for x in range(step_f // 2, w - step_f // 2, step_f):
            if skin_mask[y, x] and (not covered[y, x]) and dist[y, x] >= r_fine_px * 0.95:
                u, v = x / float(w), y / float(h)
                sx, sy = upright_to_sensor(u, v, exif_orient)
                fine_pts.append((sx, sy))
                stamp_covered(x, y, r_fine_px * 0.90)
    if fine_pts:
        strokes.append({"r": r_fine_ratio, "points": fine_pts})

    # Optional Tier 3: Ultra-fine contour dabs hugging fingers, eyes, lips & straps tightly!
    if r_ultra_ratio is not None and r_ultra_ratio > 0:
        r_ultra_px = max(2.0, r_ultra_ratio * max_dim)
        step_u = max(3, int(round(r_ultra_px * 1.15)))
        ultra_pts = []
        for y in range(step_u // 2, h - step_u // 2, step_u):
            for x in range(step_u // 2, w - step_u // 2, step_u):
                if skin_mask[y, x] and (not covered[y, x]) and dist[y, x] >= r_ultra_px * 0.80:
                    u, v = x / float(w), y / float(h)
                    sx, sy = upright_to_sensor(u, v, exif_orient)
                    ultra_pts.append((sx, sy))
                    stamp_covered(x, y, r_ultra_px * 0.85)
        if ultra_pts:
            strokes.append({"r": r_ultra_ratio, "points": ultra_pts})

    return strokes


def detect_skin_blemishes(rgb_arr, skin_mask, face_mask, face_protect_mask, exif_orient, st_cfg):
    """Detect localized skin blemishes strictly inside pixel-exact AI semantic skin mask."""
    h, w, _ = rgb_arr.shape
    min_dim = float(min(w, h))
    max_dim = float(max(w, h))

    r = rgb_arr[:, :, 0].astype(np.float32)
    g = rgb_arr[:, :, 1].astype(np.float32)
    b = rgb_arr[:, :, 2].astype(np.float32)
    luma = 0.299 * r + 0.587 * g + 0.114 * b
    redness = 0.5 * r - 0.418688 * g - 0.081312 * b + 128.0

    # Strict interior distance from skin boundary & protected facial features
    dist_skin = distance_transform_edt(skin_mask)
    safe_margin = max(6.0, min_dim * 0.0045)
    interior_skin = (dist_skin >= safe_margin) & (~binary_dilation(face_protect_mask, iterations=max(4, int(min_dim * 0.004))))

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

    valid_cand = interior_skin & (smooth_grad < 3.2) & (local_std < 12.0) & (score_map > blemish_thresh)
    labeled, num_comp = cc_label(valid_cand)

    min_area = 3
    max_area = max(85, int(min_dim * min_dim * 0.00014))
    min_r_px = max(4.0, min_dim * 0.0030)
    max_r_px = max(10.0, min_dim * 0.0085)

    raw_spots = []
    if num_comp > 0:
        # Fast bounding box slices for each connected component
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

            raw_r = math.sqrt(area / math.pi)
            r_px = max(min_r_px, min(max_r_px, raw_r * 1.9 + 2.5))

            cxi, cyi = int(round(cx)), int(round(cy))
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

    # Find matching clean skin donor patch for each blemish + transform to RAW sensor space!
    final_spots = []
    for cx, cy, r_px, _ in kept:
        bx, by = int(round(cx)), int(round(cy))
        target_l = float(smooth_l[by, bx])
        r_int = max(2, int(math.ceil(r_px)))
        best_sx, best_sy, best_cost = -1.0, -1.0, 1e9

        for mult in (2.5, 3.5, 4.6):
            dist_d = r_px * mult
            for a_idx in range(12):
                ang = a_idx * (2.0 * math.pi / 12.0)
                sx = int(round(cx + math.cos(ang) * dist_d))
                sy = int(round(cy + math.sin(ang) * dist_d))
                if sx < r_int + 2 or sx >= w - r_int - 2 or sy < r_int + 2 or sy >= h - r_int - 2:
                    continue
                if not interior_skin[sy, sx] or valid_cand[sy, sx] or local_std[sy, sx] > 10.0:
                    continue
                # Check perimeter of donor patch
                if not (
                    interior_skin[sy, sx - r_int]
                    and interior_skin[sy, sx + r_int]
                    and interior_skin[sy - r_int, sx]
                    and interior_skin[sy + r_int, sx]
                ):
                    continue
                l_diff = abs(float(smooth_l[sy, sx]) - target_l)
                if l_diff > 16.0:
                    continue
                cost = l_diff + float(local_std[sy, sx]) * 1.2 + float(smooth_grad[sy, sx]) * 1.5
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
    st_cfg = sr_cfg.get("strengths", {}).get(strength, {"blemish_threshold": 8.5, "ring_contrast_min": 4.5, "max_spots": 35})

    tmp_dir, decoded_items = decode_raws(
        paths_file,
        max_size=max_size,
        person_mask=use_apple_person,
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
                f_prot = np.isin(fcls, list(FACE_PROTECT_CLASSES))
                f_region = f_skin | f_prot

                sub_skin = skin_mask[cy1:cy2, cx1:cx2]
                sub_skin[f_region] = f_skin[f_region] & (~f_prot[f_region])
                skin_mask[cy1:cy2, cx1:cx2] = sub_skin

                face_mask[cy1:cy2, cx1:cx2] |= f_skin
                face_protect_mask[cy1:cy2, cx1:cx2] |= f_prot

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

            # 3. Adaptive 2-tier or 3-tier brush packing + skin-only blemish detection
            write_progress(progress_file, base_f + step_f * 0.72, f"({idx_i + 1}/{total_items}) {fname}：皮膚瑕疵偵測與單一 Mask 生成...")
            skin_strokes = pack_adaptive_dabs(skin_mask, exif_orient, r_large_ratio, r_fine_ratio, r_ultra_ratio)
            spots = detect_skin_blemishes(rgb_arr, skin_mask, face_mask, face_protect_mask, exif_orient, st_cfg)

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

    # Write Lua table
    lines = ["return {"]
    for r in results:
        lines.append("    {")
        lines.append(f'        inputPath = "{lua_escape(r["inputPath"])}",')
        lines.append(f'        backend = "{lua_escape(backend_label)}",')
        lines.append(f'        exifOrientation = {r["exifOrientation"]},')
        lines.append(f'        faceCount = {r["faceCount"]},')
        lines.append(f'        blemishCount = {len(r["spots"])},')
        lines.append("        spots = {")
        for sp in r["spots"]:
            lines.append(
                f"            {{ x = {sp['x']:.6f}, y = {sp['y']:.6f}, r = {sp['r']:.6f}, sx = {sp['sx']:.6f}, sy = {sp['sy']:.6f} }},"
            )
        lines.append("        },")
        lines.append("        skinStrokes = {")
        for st in r["skinStrokes"]:
            pts_lua = ", ".join(f"{{ {p[0]:.6f}, {p[1]:.6f} }}" for p in st["points"])
            lines.append(f"            {{ r = {st['r']:.6f}, points = {{ {pts_lua} }} }},")
        lines.append("        },")
        lines.append("    },")
    lines.append("}")

    with open(out_lua_file, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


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
        apple_cli = os.path.join(ROOT_DIR, "AntigravitySkinRetouch.lrplugin", "skin_retouch_cli")
        subprocess.run([apple_cli, paths_file, out_lua_file, "--mode", "develop", "--strength", strength], check=True)
        write_progress(progress_file, 0.92, "分析完成，正在套用至原 RAW...")
        return

    run_onnx_skin_retouch(paths_file, out_lua_file, strength, cfg, progress_file=progress_file)
    write_progress(progress_file, 0.94, "AI 分析完成，正在套用至 Lightroom RAW...")


if __name__ == "__main__":
    main()
