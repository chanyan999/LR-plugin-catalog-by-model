# Third-Party Licenses & Model Notices

This repository's source code (Lua plugins, Python inference wrappers, Swift helpers, and shell scripts) is licensed under the **MIT License** (see [LICENSE](./LICENSE)).

**Pretrained ONNX model weights are NOT distributed in this repository.** When you run `./download_models.sh`, each model is downloaded directly from its upstream source and remains subject to its respective upstream license:

| Component / Model | Upstream Source | License / Usage Terms |
| :--- | :--- | :--- |
| **InsightFace Models** (`det_500m.onnx`, `det_10g.onnx`, `w600k_mbf.onnx`, `w600k_r50.onnx`, `glintr100.onnx`) | [deepinsight/insightface](https://github.com/deepinsight/insightface) (`buffalo_s`, `buffalo_l`, `antelopev2`) | **Non-commercial research purposes only** for pretrained models (please review InsightFace official license terms before any commercial use). |
| **SegFormer-B2 Clothes** (`segformer_b2_clothes.onnx`) | [mattmdjaga/segformer_b2_clothes](https://huggingface.co/mattmdjaga/segformer_b2_clothes) | MIT License (based on NVIDIA SegFormer / ATR dataset). |
| **SegFormer-B5 Face Parsing** (`face_parsing.onnx`) | [jonathandinu/face-parsing](https://huggingface.co/jonathandinu/face-parsing) | Trained on CelebAMask-HQ; **non-commercial research purposes only** per CelebAMask-HQ dataset terms. |
| **ONNX Runtime** | [microsoft/onnxruntime](https://github.com/microsoft/onnxruntime) | MIT License |
| **NumPy / SciPy** | numpy.org / scipy.org | BSD-3-Clause License |
| **Pillow (PIL)** | python-pillow.org | MIT-CMU (HPND) License |
| **Apple Vision / CoreImage / ImageIO** | Apple macOS System Frameworks | Governed by macOS / Apple SDK Terms |

Users are responsible for complying with the license terms of any pretrained models they choose to download or configure in `config.json`.
