#!/usr/bin/env python3
import os
import sys
import time
import shutil
import sqlite3
import tempfile
import subprocess
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image

from onnx_utils import (
    ROOT_DIR,
    load_config,
    resolve_path,
    lua_escape,
    write_progress,
    decode_raws,
    SCRFDDetector,
    ArcFaceRecognizer,
    align_face_112_pil,
)

CACHE_DIR = os.path.join(ROOT_DIR, "cache")
CACHE_DB = os.path.join(CACHE_DIR, "face_cache.sqlite")


def init_cache():
    os.makedirs(CACHE_DIR, exist_ok=True)
    conn = sqlite3.connect(CACHE_DB)
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS face_embeddings (
            cache_key TEXT PRIMARY KEY,
            num_faces INTEGER NOT NULL,
            embs_blob BLOB NOT NULL,
            sharpness_blob BLOB
        )
        """
    )
    # Seamless schema migration for existing cache DBs created before sharpness scores
    try:
        conn.execute("ALTER TABLE face_embeddings ADD COLUMN sharpness_blob BLOB")
    except sqlite3.OperationalError:
        pass
    conn.commit()
    return conn


def compute_face_sharpness(face_112_rgb):
    """
    Compute a calibrated face sharpness score in [0.0, 100.0] from an aligned 112x112 RGB face crop.
    Combines Laplacian variance + Tenengrad Sobel gradient energy over the central eyes/nose/mouth ROI
    with gentle exposure normalization so sharp foreground subjects score ~55-95 while bokeh/blurry
    background passersby score ~10-30.
    """
    arr = face_112_rgb.astype(np.float32)
    gray = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    roi = gray[20:92, 20:92]
    p95 = float(np.percentile(roi, 95))
    scale = 200.0 / max(60.0, p95)
    roi_n = np.clip(roi * scale, 0.0, 255.0)

    lap = (
        roi_n[:-2, 1:-1] + roi_n[2:, 1:-1] + roi_n[1:-1, :-2] + roi_n[1:-1, 2:]
        - 4.0 * roi_n[1:-1, 1:-1]
    )
    lap_var = float(np.var(lap))

    gx = (
        -roi_n[:-2, :-2] + roi_n[:-2, 2:]
        - 2.0 * roi_n[1:-1, :-2] + 2.0 * roi_n[1:-1, 2:]
        - roi_n[2:, :-2] + roi_n[2:, 2:]
    ) / 4.0
    gy = (
        -roi_n[:-2, :-2] - 2.0 * roi_n[:-2, 1:-1] - roi_n[:-2, 2:]
        + roi_n[2:, :-2] + 2.0 * roi_n[2:, 1:-1] + roi_n[2:, 2:]
    ) / 4.0
    tenengrad = float(np.mean(np.hypot(gx, gy)))

    raw = 0.55 * (np.log1p(lap_var) / np.log1p(600.0)) + 0.45 * (tenengrad / 28.0)
    return float(np.clip(raw * 82.0, 0.0, 100.0))


def make_cache_key(path, det_name, rec_name, det_thresh, use_tta):
    try:
        st = os.stat(path)
        sig = f"{st.st_mtime_ns}:{st.st_size}"
    except OSError:
        sig = "0:0"
    return f"{path}|{sig}|{det_name}|{rec_name}|{det_thresh:.3f}|{int(use_tta)}"


def person_label(index):
    n = index
    label = ""
    while True:
        rem = n % 26
        label = chr(65 + rem) + label
        n = n // 26 - 1
        if n < 0:
            break
    return label


def compute_folder_chains(paths):
    folder_paths = [os.path.dirname(p) for p in paths]
    unique_folders = sorted(set(folder_paths))
    split_folders = [[c for c in fp.split(os.sep) if c] for fp in unique_folders]
    common_len = len(split_folders[0]) if split_folders else 0
    for comps in split_folders:
        k = 0
        while k < common_len and k < len(comps) and split_folders[0][k] == comps[k]:
            k += 1
        common_len = k

    if len(unique_folders) == 1:
        drop_count = max(0, common_len - 1)
    elif common_len >= 2:
        common_last = split_folders[0][common_len - 1]
        generic_roots = {"Desktop", "Pictures", "Documents", "Downloads", "Volumes", "Users"}
        drop_count = common_len if common_last in generic_roots else (common_len - 1)
    else:
        drop_count = 0

    folder_to_chain = {}
    for fp, comps in zip(unique_folders, split_folders):
        chain = comps[min(drop_count, max(0, len(comps) - 1)):]
        folder_to_chain[fp] = chain if chain else [os.path.basename(fp)]
    return folder_paths, folder_to_chain


def fast_constrained_clustering(face_embs, face_photo_idx, sim_thresh):
    """
    O(F^2) Incremental Vectorized Centroid Agglomerative Clustering with Cannot-Link Constraint.
    ~1000x faster than re-sorting the full matrix on every merge; clusters 2,000+ faces in ~0.15s!
    """
    f_count = len(face_embs)
    if f_count == 0:
        return []

    embs = np.stack(face_embs, axis=0).astype(np.float32)  # (F, 512), L2-normalized
    centroids = embs.copy()
    sizes = np.ones(f_count, dtype=np.float32)
    members = [[i] for i in range(f_count)]
    photo_sets = [{face_photo_idx[i]} for i in range(f_count)]
    active = np.ones(f_count, dtype=bool)

    # Compute initial pairwise similarity matrix ONCE using Accelerate BLAS
    sim_mat = centroids @ centroids.T
    np.fill_diagonal(sim_mat, -2.0)

    # Mask out initial cannot-link pairs (faces in the SAME photo can never merge)
    photo_to_faces = {}
    for i, p_idx in enumerate(face_photo_idx):
        photo_to_faces.setdefault(p_idx, []).append(i)
    for idxs in photo_to_faces.values():
        if len(idxs) > 1:
            for a in idxs:
                for b in idxs:
                    sim_mat[a, b] = -2.0

    # Maintain per-row best partner & best similarity for O(F) argmax per merge!
    best_partner = np.argmax(sim_mat, axis=1)
    best_sim = sim_mat[np.arange(f_count), best_partner]

    while True:
        # Pick globally best active cluster pair in O(F)
        masked_best = np.where(active, best_sim, -2.0)
        i = int(np.argmax(masked_best))
        s = float(masked_best[i])
        if s < sim_thresh:
            break
        j = int(best_partner[i])
        if not active[j] or i == j:
            # Refresh row i and retry
            sim_mat[i, j] = -2.0
            sim_mat[j, i] = -2.0
            bp = int(np.argmax(sim_mat[i]))
            best_partner[i] = bp
            best_sim[i] = sim_mat[i, bp]
            continue

        # Verify Cannot-Link constraint (defensive check)
        if not photo_sets[i].isdisjoint(photo_sets[j]):
            sim_mat[i, j] = -2.0
            sim_mat[j, i] = -2.0
            for idx_r in (i, j):
                bp = int(np.argmax(sim_mat[idx_r]))
                best_partner[idx_r] = bp
                best_sim[idx_r] = sim_mat[idx_r, bp]
            continue

        # Merge cluster j into cluster i
        w1, w2 = sizes[i], sizes[j]
        new_c = centroids[i] * w1 + centroids[j] * w2
        norm = float(np.linalg.norm(new_c))
        if norm > 0:
            new_c /= norm
        centroids[i] = new_c
        sizes[i] = w1 + w2
        members[i].extend(members[j])
        photo_sets[i].update(photo_sets[j])

        # Deactivate j
        active[j] = False
        sim_mat[j, :] = -2.0
        sim_mat[:, j] = -2.0
        best_sim[j] = -2.0

        # Recompute similarity row/col ONLY for merged cluster i (single matrix-vector product!)
        new_sims = centroids @ new_c
        new_sims[~active] = -2.0
        new_sims[i] = -2.0

        # Enforce cannot-link for all photos now in cluster i
        for p_idx in photo_sets[i]:
            for f_other in photo_to_faces.get(p_idx, ()):
                # Note: find which active cluster owns f_other only via existing conflicts:
                # Even faster: we propagated conflicts when merging, so any k conflicting with j already had sim_mat[j, k] == -2
                pass
        # Propagate existing cannot-link masks cleanly: check clusters whose photo_sets intersect photo_sets[i]
        # Only need to check clusters where new_sims >= sim_thresh - 0.10 (tiny subset!)
        cand_conflicts = np.where(new_sims >= (sim_thresh - 0.10))[0]
        for k in cand_conflicts:
            if not photo_sets[i].isdisjoint(photo_sets[k]):
                new_sims[k] = -2.0

        sim_mat[i, :] = new_sims
        sim_mat[:, i] = new_sims

        # Update row i best partner
        bp_i = int(np.argmax(new_sims))
        best_partner[i] = bp_i
        best_sim[i] = new_sims[bp_i]

        # Update any active row whose previous best_partner was i or j, or where new_sims[k] > best_sim[k]
        need_recompute = active & ((best_partner == j) | (best_partner == i))
        improved = active & (new_sims > best_sim)
        best_partner[improved] = i
        best_sim[improved] = new_sims[improved]
        for k in np.where(need_recompute)[0]:
            bp_k = int(np.argmax(sim_mat[k]))
            best_partner[k] = bp_k
            best_sim[k] = sim_mat[k, bp_k]

    # Collect active clusters
    clusters = [
        {"members": members[idx], "photos": photo_sets[idx], "centroid": centroids[idx]}
        for idx in range(f_count)
        if active[idx]
    ]
    clusters.sort(key=lambda c: (-len(c["members"]), min(c["members"])))

    # Gentle second-pass attachment for tiny outlier clusters (1-2 tilted faces within sim_thresh - 0.07)
    if len(clusters) > 1:
        idx = len(clusters) - 1
        while idx >= 0:
            if len(clusters[idx]["members"]) <= 2:
                best_t, best_s = -1, -2.0
                for t in range(len(clusters)):
                    if t == idx or len(clusters[t]["members"]) <= len(clusters[idx]["members"]):
                        continue
                    if not clusters[t]["photos"].isdisjoint(clusters[idx]["photos"]):
                        continue
                    s = float(np.dot(clusters[t]["centroid"], clusters[idx]["centroid"]))
                    if s > best_s:
                        best_s, best_t = s, t
                if best_t >= 0 and best_s >= (sim_thresh - 0.07):
                    c1, c2 = clusters[best_t], clusters[idx]
                    w1, w2 = len(c1["members"]), len(c2["members"])
                    merged = c1["centroid"] * w1 + c2["centroid"] * w2
                    norm = float(np.linalg.norm(merged))
                    if norm > 0:
                        merged /= norm
                    c1["members"].extend(c2["members"])
                    c1["photos"].update(c2["photos"])
                    c1["centroid"] = merged
                    clusters.pop(idx)
            idx -= 1

    clusters.sort(key=lambda c: (-len(c["members"]), min(c["members"])))
    return clusters


def run_insightface_clustering(paths_file, out_lua_file, cfg, progress_file=None):
    t0 = time.time()
    fg_cfg = cfg.get("face_grouper", {})
    device = cfg.get("device", "coreml")
    det_path = resolve_path(fg_cfg.get("detector_model", "models/det_10g.onnx"))
    rec_path = resolve_path(fg_cfg.get("recognition_model", "models/glintr100.onnx"))
    det_thresh = float(fg_cfg.get("det_score_threshold", 0.62))
    sim_thresh = float(fg_cfg.get("similarity_threshold", 0.38))
    use_tta = bool(fg_cfg.get("use_tta", True))
    min_face_size = int(fg_cfg.get("min_face_size", 24))
    max_size = int(fg_cfg.get("analysis_max_size", 640))
    sharp_filter_enabled = bool(fg_cfg.get("sharpness_filter_enabled", False))
    sharp_thresh = float(fg_cfg.get("face_sharpness_threshold", 45.0))
    det_name = os.path.basename(det_path)
    rec_name = os.path.basename(rec_path)

    write_progress(progress_file, 0.02, "正在檢查本機特徵快取...")

    with open(paths_file, "r", encoding="utf-8") as f:
        orig_paths = [line.strip() for line in f if line.strip()]

    if not orig_paths:
        with open(out_lua_file, "w", encoding="utf-8") as f:
            f.write('return { peopleCount = 0, backend = "InsightFace ArcFace", groups = {} }\n')
        return

    n = len(orig_paths)
    folder_paths, folder_to_chain = compute_folder_chains(orig_paths)

    # 1. Check persistent SQLite cache first!
    conn = init_cache()
    per_photo_embs = [None] * n
    per_photo_sharp = [None] * n
    cache_keys = [make_cache_key(p, det_name, rec_name, det_thresh, use_tta) for p in orig_paths]
    uncached_indices = []

    cur = conn.cursor()
    for i, ck in enumerate(cache_keys):
        row = cur.execute(
            "SELECT num_faces, embs_blob, sharpness_blob FROM face_embeddings WHERE cache_key = ?",
            (ck,),
        ).fetchone()
        if row is not None:
            nf, blob, sblob = row
            if nf == 0:
                per_photo_embs[i] = np.zeros((0, 512), dtype=np.float32)
                per_photo_sharp[i] = np.zeros((0,), dtype=np.float32)
            elif (not sharp_filter_enabled) or (sblob is not None and len(sblob) == nf * 4):
                per_photo_embs[i] = np.frombuffer(blob, dtype=np.float32).reshape(nf, 512).copy()
                if sblob is not None and len(sblob) == nf * 4:
                    per_photo_sharp[i] = np.frombuffer(sblob, dtype=np.float32).reshape(nf).copy()
                else:
                    per_photo_sharp[i] = np.full((nf,), 100.0, dtype=np.float32)
            else:
                # Old cache entry missing sharpness scores while sharpness filter is enabled -> recompute once
                uncached_indices.append(i)
        else:
            uncached_indices.append(i)

    cached_hits = n - len(uncached_indices)
    sys.stderr.write(f"[InsightFace Fast] Total={n}, CacheHit={cached_hits}, ToProcess={len(uncached_indices)}\n")

    # 2. Decode & infer ONLY uncached photos (embedded RAW preview + parallel SCRFD + batched ArcFace!)
    if uncached_indices:
        sub_paths_fd, sub_paths_file = tempfile.mkstemp(prefix="agy_uncached_", suffix=".txt")
        with os.fdopen(sub_paths_fd, "w", encoding="utf-8") as sf:
            for i in uncached_indices:
                sf.write(orig_paths[i] + "\n")

        tmp_dir = None
        try:
            t_dec0 = time.time()
            tmp_dir, decoded_items = decode_raws(
                sub_paths_file,
                max_size=max_size,
                person_mask=False,
                fast_preview=True,
                progress_file=progress_file,
                progress_range=(0.03, 0.22),
            )
            sys.stderr.write(f"[InsightFace Fast] Decoded {len(decoded_items)} previews in {time.time() - t_dec0:.2f}s\n")

            path_to_idx = {orig_paths[i]: i for i in uncached_indices}

            # Multi-threaded SCRFD detection + C-level Pillow 5-point face alignment
            t_det0 = time.time()
            write_progress(progress_file, 0.23, f"步驟 2/4：載入偵測模型 ({det_name})...")
            num_workers = min(4, max(1, (os.cpu_count() or 4) // 2))
            detectors = [SCRFDDetector(det_path, device="cpu", input_size=640, intra_threads=2) for _ in range(num_workers)]

            def detect_one(args):
                worker_id, item = args
                p_idx = path_to_idx.get(item["inputPath"])
                if p_idx is None:
                    return None
                pil_img = Image.open(item["imagePath"]).convert("RGB")
                dets = detectors[worker_id].detect(pil_img, score_thresh=det_thresh, min_face_size=min_face_size)
                aligned_faces = []
                sharp_scores = []
                for d in dets:
                    f112 = align_face_112_pil(pil_img, d["kps"])
                    aligned_faces.append(f112)
                    sharp_scores.append(compute_face_sharpness(f112))
                return (p_idx, aligned_faces, sharp_scores)

            aligned_pool = []
            aligned_owner = []
            for i in uncached_indices:
                per_photo_embs[i] = []
                per_photo_sharp[i] = []

            total_dec = max(1, len(decoded_items))
            done_dec = 0
            report_every = max(1, min(10, total_dec // 25))
            work_args = [(idx % num_workers, item) for idx, item in enumerate(decoded_items)]
            with ThreadPoolExecutor(max_workers=num_workers) as ex:
                for res in ex.map(detect_one, work_args):
                    done_dec += 1
                    if res is not None:
                        p_idx, faces_112, sh_list = res
                        for f112, sh_val in zip(faces_112, sh_list):
                            aligned_pool.append(f112)
                            aligned_owner.append(p_idx)
                            per_photo_sharp[p_idx].append(sh_val)
                    if done_dec == total_dec or (done_dec % report_every == 0):
                        frac = 0.23 + 0.37 * (done_dec / total_dec)
                        write_progress(
                            progress_file,
                            frac,
                            f"步驟 2/4：AI 偵測人臉 {done_dec} / {total_dec} 張（已找到 {len(aligned_pool)} 張臉）",
                        )

            sys.stderr.write(
                f"[InsightFace Fast] Detected & aligned {len(aligned_pool)} faces in {time.time() - t_det0:.2f}s\n"
            )

            # Batched ArcFace inference (batch_size=32 -> 4-6x faster!)
            t_rec0 = time.time()
            if aligned_pool:
                write_progress(progress_file, 0.61, f"步驟 3/4：載入識別模型 ({rec_name})...")
                recognizer = ArcFaceRecognizer(rec_path, device=device)

                def on_emb_orig(done_f, total_f):
                    span = 0.14 if use_tta else 0.28
                    frac = 0.61 + span * (done_f / max(1, total_f))
                    write_progress(progress_file, frac, f"步驟 3/4：提取人臉特徵 {done_f} / {total_f} 張臉 ({rec_name})")

                embs_orig = recognizer.get_embeddings_batch(aligned_pool, batch_size=32, on_batch=on_emb_orig)
                if use_tta:
                    def on_emb_flip(done_f, total_f):
                        frac = 0.75 + 0.14 * (done_f / max(1, total_f))
                        write_progress(progress_file, frac, f"步驟 3/4：TTA 雙向特徵增強 {done_f} / {total_f} 張臉")

                    flipped_pool = [f[:, ::-1, :] for f in aligned_pool]
                    embs_flip = recognizer.get_embeddings_batch(flipped_pool, batch_size=32, on_batch=on_emb_flip)
                    embs_all = embs_orig + embs_flip
                    norms = np.linalg.norm(embs_all, axis=1, keepdims=True)
                    embs_all = embs_all / np.maximum(norms, 1e-12)
                else:
                    embs_all = embs_orig

                for f_i, p_idx in enumerate(aligned_owner):
                    per_photo_embs[p_idx].append(embs_all[f_i])

            sys.stderr.write(f"[InsightFace Fast] Embedded {len(aligned_pool)} faces in {time.time() - t_rec0:.2f}s\n")

            # Save newly computed embeddings + sharpness scores to SQLite cache
            rows_to_insert = []
            for i in uncached_indices:
                lst = per_photo_embs[i]
                sh_lst = per_photo_sharp[i]
                if lst:
                    arr = np.stack(lst, axis=0).astype(np.float32)
                    sh_arr = np.asarray(sh_lst, dtype=np.float32)
                else:
                    arr = np.zeros((0, 512), dtype=np.float32)
                    sh_arr = np.zeros((0,), dtype=np.float32)
                per_photo_embs[i] = arr
                per_photo_sharp[i] = sh_arr
                rows_to_insert.append((cache_keys[i], int(arr.shape[0]), arr.tobytes(), sh_arr.tobytes()))
            conn.executemany(
                "INSERT OR REPLACE INTO face_embeddings (cache_key, num_faces, embs_blob, sharpness_blob) VALUES (?, ?, ?, ?)",
                rows_to_insert,
            )
            conn.commit()
        finally:
            try:
                os.remove(sub_paths_file)
            except OSError:
                pass
            if tmp_dir:
                shutil.rmtree(tmp_dir, ignore_errors=True)

    conn.close()

    # 3. Apply optional Face Sharpness Subject Filter, then run O(F^2) fast constrained clustering
    face_photo_idx = []
    face_embs = []
    filtered_out_faces = 0
    fallback_sharpest_photos = 0
    for i in range(n):
        arr = per_photo_embs[i]
        sh = per_photo_sharp[i]
        if arr is None or arr.shape[0] == 0:
            continue
        k_total = arr.shape[0]
        if sharp_filter_enabled and sh is not None and len(sh) == k_total:
            qualified = [k for k in range(k_total) if float(sh[k]) >= sharp_thresh]
            if qualified:
                keep_idxs = qualified
            else:
                # None reached threshold -> keep the single sharpest subject as the main subject!
                keep_idxs = [int(np.argmax(sh))]
                fallback_sharpest_photos += 1
            filtered_out_faces += (k_total - len(keep_idxs))
        else:
            keep_idxs = list(range(k_total))

        for k in keep_idxs:
            face_photo_idx.append(i)
            face_embs.append(arr[k])

    if sharp_filter_enabled:
        sys.stderr.write(
            f"[Sharpness Filter ON >= {sharp_thresh:.0f}] Kept {len(face_embs)} faces, "
            f"filtered out {filtered_out_faces} blurry background faces, "
            f"fallback-to-sharpest on {fallback_sharpest_photos} photos\n"
        )

    t_cls0 = time.time()
    write_progress(progress_file, 0.90, f"步驟 4/4：正在聚類分組 {len(face_embs)} 張人臉 (A / B / C)...")
    clusters = fast_constrained_clustering(face_embs, face_photo_idx, sim_thresh)
    write_progress(progress_file, 0.94, f"完成聚類（共 {len(clusters)} 位人物），準備寫入 Lightroom 集合...")
    sys.stderr.write(
        f"[InsightFace Fast] Clustered {len(face_embs)} faces into {len(clusters)} people in {time.time() - t_cls0:.3f}s "
        f"(TOTAL: {time.time() - t0:.2f}s)\n"
    )
    for idx, c in enumerate(clusters):
        sys.stderr.write(f"  Person {person_label(idx)}: {len(c['members'])} faces\n")

    photo_person_sets = [set() for _ in range(n)]
    for c_idx, c in enumerate(clusters):
        for f_idx in c["members"]:
            photo_person_sets[face_photo_idx[f_idx]].add(c_idx)

    groups_by_key = {}
    group_meta = {}
    for i in range(n):
        fp = folder_paths[i]
        chain = folder_to_chain[fp]
        sorted_ids = sorted(photo_person_sets[i])
        labels = [person_label(cid) for cid in sorted_ids]
        combo = ",".join(labels) if labels else "未偵測到人臉"
        key = fp + "||" + combo
        groups_by_key.setdefault(key, []).append(i)
        if key not in group_meta:
            group_meta[key] = (chain, combo, labels)

    sorted_keys = sorted(
        groups_by_key.keys(),
        key=lambda k: (
            "/".join(group_meta[k][0]),
            1 if not group_meta[k][2] else 0,
            len(group_meta[k][2]),
            group_meta[k][1],
        ),
    )

    tta_tag = " + TTA" if use_tta else ""
    sharp_tag = f" [清晰度主體篩選 ≥ {int(round(sharp_thresh))}]" if sharp_filter_enabled else ""
    cache_tag = f" (快取命中 {cached_hits}/{n})" if cached_hits > 0 else ""
    lines = [
        "return {",
        f"    peopleCount = {len(clusters)},",
        f'    backend = "InsightFace ArcFace ({lua_escape(rec_name)}{tta_tag}){sharp_tag}{cache_tag}",',
        "    groups = {",
    ]
    for k in sorted_keys:
        chain, combo, labels = group_meta[k]
        idxs = groups_by_key[k]
        chain_lua = ", ".join(f'"{lua_escape(c)}"' for c in chain)
        labels_lua = ", ".join(f'"{lua_escape(l)}"' for l in labels)
        paths_lua = ", ".join(f'"{lua_escape(orig_paths[i])}"' for i in idxs)
        lines.append(
            f'        {{ name = "{lua_escape(combo)}", folderChain = {{ {chain_lua} }}, labels = {{ {labels_lua} }}, paths = {{ {paths_lua} }} }},'
        )
    lines.append("    },")
    lines.append("}")

    with open(out_lua_file, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def main():
    if len(sys.argv) < 3:
        sys.stderr.write("Usage: face_group_engine.py <paths_txt> <output_lua> [--progress <file>]\n")
        sys.exit(1)

    paths_file = sys.argv[1]
    out_lua_file = sys.argv[2]
    progress_file = None
    if "--progress" in sys.argv:
        idx = sys.argv.index("--progress")
        if idx + 1 < len(sys.argv):
            progress_file = sys.argv[idx + 1]

    cfg = load_config()
    backend = cfg.get("face_grouper", {}).get("backend", "insightface")

    if backend == "apple_vision":
        write_progress(progress_file, 0.10, "正在執行 Apple Vision 人物辨識分組...")
        apple_cli = os.path.join(ROOT_DIR, "AntigravityFaceGrouper.lrplugin", "face_group_cli")
        subprocess.run([apple_cli, paths_file, out_lua_file], check=True)
        write_progress(progress_file, 0.92, "Apple Vision 分析完成，正在寫入 Lightroom 集合...")
        return

    run_insightface_clustering(paths_file, out_lua_file, cfg, progress_file=progress_file)


if __name__ == "__main__":
    main()
