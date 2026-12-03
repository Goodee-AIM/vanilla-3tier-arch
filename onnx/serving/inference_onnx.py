import json
from pathlib import Path

import numpy as np
import onnxruntime as ort
from scipy.special import expit

from preprocessing_onnx import (
    preprocess_image,
    preprocess_sensor,
)


def load_model(model_dir):
    model_dir = Path(model_dir)

    with open(model_dir / "metadata.json") as f:
        metadata = json.load(f)

    options = ort.SessionOptions()
    options.graph_optimization_level = (
        ort.GraphOptimizationLevel.ORT_ENABLE_ALL
    )
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1

    image_session = ort.InferenceSession(
        str(model_dir / "image_encoder.onnx"),
        sess_options=options,
        providers=["CPUExecutionProvider"],
    )

    sensor_session = ort.InferenceSession(
        str(model_dir / "sensor_fusion.onnx"),
        sess_options=options,
        providers=["CPUExecutionProvider"],
    )

    return image_session, sensor_session, metadata


def predict_record(
    image_session,
    sensor_session,
    metadata,
    image_path,
    sensor_path,
    crop,
    batch_size=32,
):
    if batch_size < 1:
        raise ValueError("batch_size must be positive.")

    image = preprocess_image(
        image_path, crop, metadata
    )

    windows, (start, end), fs_hz = preprocess_sensor(
        sensor_path, metadata
    )

    # 이미지 특징은 요청당 한 번만 추출
    image_feature = image_session.run(
        ["image_feature"],
        {"image": image[None, ...]},
    )[0]

    wear_sum = 0.0
    probability_sum = 0.0

    # 센서 윈도우 단위 추론
    for offset in range(0, len(windows), batch_size):
        batch = windows[offset:offset + batch_size]

        wear, logits = sensor_session.run(
            ["wear", "logits"],
            {
                "image_feature": image_feature,
                "sensor": batch,
            },
        )

        wear_sum += wear.sum(
            dtype=np.float64
        ).item()

        probability_sum += expit(logits).sum(
            dtype=np.float64
        ).item()

    probability = probability_sum / len(windows)
    threshold = float(metadata["cls_threshold"])

    return {
        "epoch": int(metadata["epoch"]),
        "predicted_wear_um": wear_sum / len(windows),
        "flank_wear_probability": probability,
        "predicted_type": (
            "flank_wear"
            if probability >= threshold
            else "other_wear"
        ),
        "threshold": threshold,
        "window_count": len(windows),
        "sampling_hz": fs_hz,
        "cut_start_index": start,
        "cut_end_index_exclusive": end,
    }
