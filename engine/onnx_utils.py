import os
import json
import subprocess
import tempfile
import shutil
import numpy as np
from PIL import Image
import onnxruntime as ort
from scipy.ndimage import affine_transform

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG_PATH = os.path.join(ROOT_DIR, "config.json")

# Official InsightFace 112x112 5-point ArcFace alignment template
ARCFACE_DST = np.array([
    [38.2946, 51.6963],
    [73.5318, 51.5014],
    [56.0252, 71.7366],
    [41.5493, 92.3655],
    [70.7299, 92.2041],
], dtype=np.float32)


def load_config():
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def resolve_path(rel_or_abs):
    if os.path.isabs(rel_or_abs):
        return rel_or_abs
    return os.path.join(ROOT_DIR, rel_or_abs)


def create_session(model_path, device="coreml", intra_threads=None):
    avail = ort.get_available_providers()
    providers = []
    if device == "coreml" and "CoreMLExecutionProvider" in avail:
        providers.append(("CoreMLExecutionProvider", {"MLComputeUnits": "ALL"}))
    providers.append("CPUExecutionProvider")
    opts = ort.SessionOptions()
    opts.log_severity_level = 3
    if intra_threads is not None:
        opts.intra_op_num_threads = int(intra_threads)
        opts.inter_op_num_threads = 1
    try:
        return ort.InferenceSession(model_path, sess_options=opts, providers=providers)
    except Exception:
        return ort.InferenceSession(model_path, sess_options=opts, providers=["CPUExecutionProvider"])


def lua_escape(s):
    return str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def upright_to_sensor(u, v, exif_orient):
    if exif_orient == 2:
        return (1.0 - u, v)
    elif exif_orient == 3:
        return (1.0 - u, 1.0 - v)
    elif exif_orient == 4:
        return (u, 1.0 - v)
    elif exif_orient == 5:
        return (v, u)
    elif exif_orient == 6:
        return (v, 1.0 - u)
    elif exif_orient == 7:
        return (1.0 - v, 1.0 - u)
    elif exif_orient == 8:
        return (1.0 - v, u)
    return (u, v)


def write_progress(progress_file, fraction, caption):
    if not progress_file:
        return
    try:
        frac = max(0.0, min(1.0, float(fraction)))
        tmp = progress_file + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(f"{frac:.4f}\n{caption}\n")
        os.replace(tmp, progress_file)
    except OSError:
        pass


def decode_raws(paths_file, max_size=1600, person_mask=False, fast_preview=False, raw_sensor=False, progress_file=None, progress_range=None):
    tmp_dir = tempfile.mkdtemp(prefix="agy_raw_")
    manifest = os.path.join(tmp_dir, "manifest.json")
    helper = os.path.join(ROOT_DIR, "engine", "raw_helper")
    cmd = [helper, paths_file, tmp_dir, manifest, "--max-size", str(max_size)]
    if person_mask:
        cmd.append("--person-mask")
    if fast_preview:
        cmd.append("--fast-preview")
    if raw_sensor:
        cmd.append("--raw-sensor")
    if progress_file:
        cmd.extend(["--progress", progress_file])
        if progress_range:
            cmd.extend(["--progress-range", f"{progress_range[0]:.4f},{progress_range[1]:.4f}"])
    subprocess.run(cmd, check=True)
    with open(manifest, "r", encoding="utf-8") as f:
        items = json.load(f)
    return tmp_dir, items


class SCRFDDetector:
    """Pure ONNX Runtime implementation of InsightFace SCRFD (det_10g.onnx)."""

    def __init__(self, model_path, device="coreml", input_size=640, intra_threads=2):
        self.input_size = input_size
        self.session = create_session(model_path, device="cpu", intra_threads=intra_threads)
        self.input_name = self.session.get_inputs()[0].name
        self.strides = [8, 16, 32]
        self.num_anchors = 2
        self._center_cache = {}

    def _get_centers(self, stride):
        if stride not in self._center_cache:
            fh = self.input_size // stride
            fw = self.input_size // stride
            y, x = np.mgrid[:fh, :fw]
            centers = np.stack([x, y], axis=-1).reshape(-1, 2) * stride
            centers = np.repeat(centers, self.num_anchors, axis=0).astype(np.float32)
            self._center_cache[stride] = centers
        return self._center_cache[stride]

    @staticmethod
    def _nms(boxes, scores, iou_thresh=0.4):
        if len(boxes) == 0:
            return []
        x1, y1, x2, y2 = boxes[:, 0], boxes[:, 1], boxes[:, 2], boxes[:, 3]
        areas = np.maximum(0.0, x2 - x1 + 1.0) * np.maximum(0.0, y2 - y1 + 1.0)
        order = scores.argsort()[::-1]
        keep = []
        while order.size > 0:
            i = order[0]
            keep.append(int(i))
            xx1 = np.maximum(x1[i], x1[order[1:]])
            yy1 = np.maximum(y1[i], y1[order[1:]])
            xx2 = np.minimum(x2[i], x2[order[1:]])
            yy2 = np.minimum(y2[i], y2[order[1:]])
            w = np.maximum(0.0, xx2 - xx1 + 1.0)
            h = np.maximum(0.0, yy2 - yy1 + 1.0)
            inter = w * h
            iou = inter / (areas[i] + areas[order[1:]] - inter + 1e-6)
            inds = np.where(iou <= iou_thresh)[0]
            order = order[inds + 1]
        return keep

    def detect(self, pil_img, score_thresh=0.50, min_face_size=24):
        w, h = pil_img.size
        scale = min(self.input_size / float(w), self.input_size / float(h))
        nw, nh = int(round(w * scale)), int(round(h * scale))
        resized = pil_img.resize((nw, nh), Image.BILINEAR)
        canvas = np.zeros((self.input_size, self.input_size, 3), dtype=np.uint8)
        canvas[:nh, :nw, :] = np.asarray(resized, dtype=np.uint8)

        # SCRFD expects BGR, normalized (x - 127.5) / 128.0
        bgr = canvas[:, :, ::-1].astype(np.float32)
        blob = ((bgr - 127.5) / 128.0).transpose(2, 0, 1)[None, :, :, :]

        outs = self.session.run(None, {self.input_name: blob})
        fmc = len(self.strides)

        all_boxes = []
        all_scores = []
        all_kps = []

        for idx, stride in enumerate(self.strides):
            scores = outs[idx].reshape(-1)
            bbox_preds = outs[idx + fmc].reshape(-1, 4) * stride
            kps_preds = outs[idx + fmc * 2].reshape(-1, 10) * stride

            mask = scores >= score_thresh
            if not np.any(mask):
                continue

            centers = self._get_centers(stride)[mask]
            sc = scores[mask]
            bp = bbox_preds[mask]
            kp = kps_preds[mask]

            x1 = centers[:, 0] - bp[:, 0]
            y1 = centers[:, 1] - bp[:, 1]
            x2 = centers[:, 0] + bp[:, 2]
            y2 = centers[:, 1] + bp[:, 3]
            boxes = np.stack([x1, y1, x2, y2], axis=-1)

            kps = np.zeros((len(sc), 5, 2), dtype=np.float32)
            for k in range(5):
                kps[:, k, 0] = centers[:, 0] + kp[:, k * 2]
                kps[:, k, 1] = centers[:, 1] + kp[:, k * 2 + 1]

            all_boxes.append(boxes)
            all_scores.append(sc)
            all_kps.append(kps)

        if not all_boxes:
            return []

        boxes = np.concatenate(all_boxes, axis=0) / scale
        scores = np.concatenate(all_scores, axis=0)
        kps = np.concatenate(all_kps, axis=0) / scale

        keep = self._nms(boxes, scores, iou_thresh=0.4)
        results = []
        for i in keep:
            x1, y1, x2, y2 = boxes[i]
            x1 = max(0.0, min(float(w), float(x1)))
            y1 = max(0.0, min(float(h), float(y1)))
            x2 = max(0.0, min(float(w), float(x2)))
            y2 = max(0.0, min(float(h), float(y2)))
            if (x2 - x1) < min_face_size or (y2 - y1) < min_face_size:
                continue
            results.append({
                "bbox": [x1, y1, x2, y2],
                "score": float(scores[i]),
                "kps": kps[i],  # (5, 2) in image (x, y) coords
            })
        return results


def estimate_similarity_transform(src_pts, dst_pts):
    """Umeyama 2D similarity transform mapping src_pts (5,2) -> dst_pts (5,2)."""
    src = src_pts.astype(np.float64)
    dst = dst_pts.astype(np.float64)
    src_mean = src.mean(axis=0)
    dst_mean = dst.mean(axis=0)
    src_demean = src - src_mean
    dst_demean = dst - dst_mean

    cov = (dst_demean.T @ src_demean) / len(src)
    U, S, Vt = np.linalg.svd(cov)
    d = np.ones(2)
    if np.linalg.det(U) * np.linalg.det(Vt) < 0:
        d[1] = -1.0
    R = U @ np.diag(d) @ Vt
    var_src = np.sum(src_demean ** 2) / len(src)
    scale = np.sum(S * d) / (var_src + 1e-12)
    t = dst_mean - scale * (R @ src_mean)

    M = np.eye(3, dtype=np.float64)
    M[:2, :2] = scale * R
    M[:2, 2] = t
    return M


def align_face_112_pil(pil_img, kps):
    """Fast C-level Pillow affine warp from PIL RGB image into aligned 112x112 RGB float32 numpy array (~10x faster than scipy)."""
    M = estimate_similarity_transform(kps, ARCFACE_DST)
    M_inv = np.linalg.inv(M)
    coeffs = (
        float(M_inv[0, 0]), float(M_inv[0, 1]), float(M_inv[0, 2]),
        float(M_inv[1, 0]), float(M_inv[1, 1]), float(M_inv[1, 2]),
    )
    warped = pil_img.transform((112, 112), Image.AFFINE, coeffs, resample=Image.BILINEAR)
    return np.asarray(warped, dtype=np.float32)


class ArcFaceRecognizer:
    """Pure ONNX Runtime implementation of InsightFace ArcFace (glintr100 / w600k_r50 / w600k_mbf)."""

    def __init__(self, model_path, device="coreml"):
        # For dynamic batching, CPUExecutionProvider with Apple Silicon Accelerate/NEON handles arbitrary batch sizes
        # without triggering CoreML graph recompilation per batch size!
        self.session = create_session(model_path, device="cpu")
        self.input_name = self.session.get_inputs()[0].name

    def get_embedding(self, aligned_rgb_112):
        return self.get_embeddings_batch([aligned_rgb_112], batch_size=1)[0]

    def get_embeddings_batch(self, aligned_list, batch_size=32, on_batch=None):
        if not aligned_list:
            return np.zeros((0, 512), dtype=np.float32)
        out_embs = []
        n = len(aligned_list)
        for start in range(0, n, batch_size):
            chunk = np.stack(aligned_list[start:start + batch_size], axis=0)  # (B, 112, 112, 3)
            blob = ((chunk - 127.5) / 127.5).transpose(0, 3, 1, 2).astype(np.float32)
            embs = self.session.run(None, {self.input_name: blob})[0].astype(np.float32)
            norms = np.linalg.norm(embs, axis=1, keepdims=True)
            embs = embs / np.maximum(norms, 1e-12)
            out_embs.append(embs)
            if on_batch is not None:
                on_batch(min(start + batch_size, n), n)
        return np.concatenate(out_embs, axis=0)
