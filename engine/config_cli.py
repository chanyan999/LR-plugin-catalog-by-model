#!/usr/bin/env python3
import os
import sys
import json
import glob

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG_PATH = os.path.join(ROOT_DIR, "config.json")
MODELS_DIR = os.path.join(ROOT_DIR, "models")


def lua_escape(s):
    return str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def load_cfg():
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        return json.load(f)


def save_cfg(cfg):
    with open(CONFIG_PATH, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2, ensure_ascii=False)
        f.write("\n")


def parse_typed(val_str):
    low = val_str.lower()
    if low == "true":
        return True
    if low == "false":
        return False
    try:
        if "." in val_str:
            return float(val_str)
        return int(val_str)
    except ValueError:
        return val_str


def cmd_read(out_lua):
    cfg = load_cfg()
    at = cfg.get("auto_tagger", {})
    sr = cfg.get("skin_retouch", {})
    fg = cfg.get("face_grouper", {})
    onnx_files = sorted(os.path.basename(p) for p in glob.glob(os.path.join(MODELS_DIR, "*.onnx")))

    def b(v):
        return "true" if v else "false"

    models_lua = ", ".join(f'"{lua_escape(m)}"' for m in onnx_files)
    lines = [
        "return {",
        f'    device = "{lua_escape(cfg.get("device", "coreml"))}",',
        f"    availableModels = {{ {models_lua} }},",
        "    auto_tagger = {",
        f'        similarity_threshold = {float(at.get("similarity_threshold", 0.90)):.3f},',
        f'        eye_closed_percent = {int(round(float(at.get("eye_closed_percent", 60))))},',
        f'        enable_no_face = {b(at.get("enable_no_face", True))},',
        f'        enable_eyes_closed = {b(at.get("enable_eyes_closed", True))},',
        f'        enable_not_looking = {b(at.get("enable_not_looking", True))},',
        f'        enable_similar = {b(at.get("enable_similar", True))},',
        f'        color_no_face = "{lua_escape(at.get("color_no_face", "red"))}",',
        f'        color_eyes_closed = "{lua_escape(at.get("color_eyes_closed", "yellow"))}",',
        f'        color_not_looking = "{lua_escape(at.get("color_not_looking", "blue"))}",',
        f'        color_similar = "{lua_escape(at.get("color_similar", "purple"))}",',
        f'        gaze_max_yaw = {float(at.get("gaze_max_yaw", 60.0)):.1f},',
        f'        gaze_max_pitch = {float(at.get("gaze_max_pitch", 30.0)):.1f},',
        f'        gaze_max_pupil_x = {float(at.get("gaze_max_pupil_x", 16.5)):.2f},',
        f'        gaze_max_pupil_y = {float(at.get("gaze_max_pupil_y", 24.0)):.2f},',
        f'        gaze_combo_yaw = {float(at.get("gaze_combo_yaw", 44.0)):.1f},',
        f'        gaze_combo_pupil_x = {float(at.get("gaze_combo_pupil_x", 13.5)):.2f},',
        f'        gaze_subject_only = {b(at.get("gaze_subject_only", False))},',
        "    },",
        "    skin_retouch = {",
        f'        backend = "{lua_escape(sr.get("backend", "onnx_semantic"))}",',
        f'        body_parsing_model = "{lua_escape(sr.get("body_parsing_model", "models/segformer_b2_clothes.onnx"))}",',
        f'        face_parsing_model = "{lua_escape(sr.get("face_parsing_model", "models/face_parsing.onnx"))}",',
        f'        face_detector_model = "{lua_escape(sr.get("face_detector_model", "models/det_10g.onnx"))}",',
        f'        brush_precision = "{lua_escape(sr.get("brush_precision", "standard"))}",',
        f'        use_apple_person_mask = {b(sr.get("use_apple_person_mask", True))},',
        f'        correction_amount = {float(sr.get("correction_amount", 1.0)):.3f},',
        f'        local_texture = {float(sr.get("local_texture", -0.38)):.3f},',
        f'        local_clarity = {float(sr.get("local_clarity", -0.15)):.3f},',
        f'        local_noise = {float(sr.get("local_noise", 0.22)):.3f},',
        f'        local_sharpness = {float(sr.get("local_sharpness", 0.0)):.3f},',
        f'        blemish_threshold = {float(sr.get("blemish_threshold", 8.5)):.2f},',
        f'        ring_contrast_min = {float(sr.get("ring_contrast_min", 4.5)):.2f},',
        f'        max_spots = {int(sr.get("max_spots", 35))},',
        "    },",
        "    face_grouper = {",
        f'        backend = "{lua_escape(fg.get("backend", "insightface"))}",',
        f'        detector_model = "{lua_escape(fg.get("detector_model", "models/det_10g.onnx"))}",',
        f'        recognition_model = "{lua_escape(fg.get("recognition_model", "models/w600k_r50.onnx"))}",',
        f'        det_score_threshold = {float(fg.get("det_score_threshold", 0.62)):.3f},',
        f'        similarity_threshold = {float(fg.get("similarity_threshold", 0.38)):.3f},',
        f'        use_tta = {b(fg.get("use_tta", True))},',
        f'        sharpness_filter_enabled = {b(fg.get("sharpness_filter_enabled", False))},',
        f'        face_sharpness_threshold = {float(fg.get("face_sharpness_threshold", 45.0)):.1f},',
        "    },",
        "}",
    ]
    with open(out_lua, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def cmd_set(pairs):
    cfg = load_cfg()
    for kv in pairs:
        if "=" not in kv:
            continue
        k, v = kv.split("=", 1)
        parts = k.split(".")
        cur = cfg
        for p in parts[:-1]:
            if p not in cur or not isinstance(cur[p], dict):
                cur[p] = {}
            cur = cur[p]
        cur[parts[-1]] = parse_typed(v)
    save_cfg(cfg)


def main():
    if len(sys.argv) < 3:
        sys.stderr.write("Usage: config_cli.py read <out_lua> | set <key=val> ...\n")
        sys.exit(1)
    action = sys.argv[1]
    if action == "read":
        cmd_read(sys.argv[2])
    elif action == "set":
        cmd_set(sys.argv[2:])
    else:
        sys.stderr.write(f"Unknown action: {action}\n")
        sys.exit(1)


if __name__ == "__main__":
    main()
