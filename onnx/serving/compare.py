import json
from pathlib import Path
from time import perf_counter

import numpy as np
import torch
from PIL import Image

import inference as pytorch
import inference_onnx as onnx

ROOT = Path(__file__).resolve().parent.parent

MODEL_DIR = ROOT / "models"
IMAGE_PATH = ROOT / "testfiles/01.jpg"
SENSOR_PATH = ROOT / "testfiles/01.csv"

BATCH_SIZE = 32
REPEAT = 5

torch.set_num_threads(2)
torch.set_num_interop_threads(1)

with Image.open(IMAGE_PATH) as image:
    crop = (
        (0, 0, 600, 400)
        if image.size == (600, 400)
        else (1150, 670, 1750, 1070)
    )

# PyTorch 모델 로드
pt_model, checkpoint = pytorch.load_model(
    MODEL_DIR / "model.pth", "cpu"
)

# ONNX 모델 로드
image_session, sensor_session, metadata = onnx.load_model(
    MODEL_DIR
)


def predict_pytorch():
    return pytorch.predict_record(
        pt_model,
        checkpoint,
        IMAGE_PATH,
        SENSOR_PATH,
        crop,
        BATCH_SIZE,
    )


def predict_onnx():
    return onnx.predict_record(
        image_session,
        sensor_session,
        metadata,
        IMAGE_PATH,
        SENSOR_PATH,
        crop,
        BATCH_SIZE,
    )


def benchmark(predict):
    # Warm-up
    predict()

    times = []

    for _ in range(REPEAT):
        start = perf_counter()
        result = predict()
        times.append(perf_counter() - start)

    return result, float(np.mean(times))


pt_result, pt_time = benchmark(predict_pytorch)
ort_result, ort_time = benchmark(predict_onnx)

wear_diff = abs(
    pt_result["predicted_wear_um"]
    - ort_result["predicted_wear_um"]
)

prob_diff = abs(
    pt_result["flank_wear_probability"]
    - ort_result["flank_wear_probability"]
)

print("\n===== PyTorch =====")
print(json.dumps(pt_result, indent=2))
print(f"Average time: {pt_time:.4f}s")

print("\n===== ONNX Runtime =====")
print(json.dumps(ort_result, indent=2))
print(f"Average time: {ort_time:.4f}s")

print("\n===== Comparison =====")
print(f"Wear difference: {wear_diff:.6f} um")
print(f"Probability difference: {prob_diff:.8f}")
print(f"Speedup: {pt_time / ort_time:.2f}x")

assert wear_diff < 0.01
assert prob_diff < 0.0001

for key in (
    "predicted_type",
    "window_count",
    "cut_start_index",
    "cut_end_index_exclusive",
):
    assert pt_result[key] == ort_result[key], key

print("PASS: PyTorch and ONNX results match.")
