import os
import shutil
import tempfile
from pathlib import Path
from importlib.metadata import version

import mlflow
import pandas as pd
from mlflow import MlflowClient
from mlflow.models import infer_signature

from mlflow_model_onnx import CncWearPointONNXModel


BASE_DIR = Path(__file__).resolve().parent
MODEL_DIR = BASE_DIR.parent / "models"

MODEL_NAME = "cnc-wearpoint-multitask"
EXPERIMENT_NAME = "CNC-wearpoint-onnx"
MODEL_ALIAS = "onnx-candidate"

PACKAGES = [
    "mlflow",
    "onnxruntime",
    "numpy",
    "pandas",
    "scipy",
    "Pillow",
    "fastapi",
    "uvicorn",
    "python-multipart",
]

# 등록 환경과 실제 Serving 환경의 의존성 버전 통일
requirements = [
    f"{package}=={version(package)}"
    for package in PACKAGES
]

requirements_path = BASE_DIR / "requirements_onnx.txt"

requirements_path.write_text(
    "\n".join(requirements) + "\n"
)

mlflow.set_tracking_uri(
    os.environ["MLFLOW_TRACKING_URI"]
)
mlflow.set_experiment(EXPERIMENT_NAME)

input_example = pd.DataFrame([{
    "image_path": "image.jpg",
    "sensor_path": "sensor.csv",
    "crop_left": 0,
    "crop_top": 0,
    "crop_right": 600,
    "crop_bottom": 400,
}])

output_example = pd.DataFrame([{
    "epoch": 10,
    "predicted_wear_um": 97.367689,
    "flank_wear_probability": 1.0,
    "predicted_type": "flank_wear",
    "threshold": 0.5,
    "window_count": 127,
    "sampling_hz": 1635.734919,
    "cut_start_index": 29895,
    "cut_end_index_exclusive": 95070,
}])

signature = infer_signature(
    input_example,
    output_example,
)

with tempfile.TemporaryDirectory() as temp_dir:

    bundle = Path(temp_dir) / "onnx_bundle"
    bundle.mkdir()

    for filename in (
        "image_encoder.onnx",
        "sensor_fusion.onnx",
        "metadata.json",
    ):
        shutil.copy2(
            MODEL_DIR / filename,
            bundle / filename,
        )

    with mlflow.start_run(
        run_name="epoch10-onnx"
    ):

        mlflow.set_tags({
            "runtime": "onnxruntime",
            "checkpoint_epoch": "10",
            "device": "cpu",
        })

        model_info = mlflow.pyfunc.log_model(
            name="model",
            python_model=CncWearPointONNXModel(
                batch_size=32
            ),
            artifacts={
                "onnx_bundle": str(bundle),
            },
            code_paths=[
                str(BASE_DIR / "mlflow_model_onnx.py"),
                str(BASE_DIR / "inference_onnx.py"),
                str(BASE_DIR / "preprocessing_onnx.py"),
            ],
            registered_model_name=MODEL_NAME,
            signature=signature,
            pip_requirements=requirements,
        )

        model_version = str(
            model_info.registered_model_version
        )

        client = MlflowClient()

        client.set_registered_model_alias(
            MODEL_NAME,
            MODEL_ALIAS,
            model_version,
        )

        print("ONNX registration complete")
        print(f"Model: {MODEL_NAME}")
        print(f"Version: {model_version}")
        print(f"Alias: {MODEL_ALIAS}")
