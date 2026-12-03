import argparse
import os
import shutil
import tempfile
from pathlib import Path

import mlflow
import pandas as pd
from mlflow import MlflowClient
from mlflow.models import infer_signature

from mlflow_model_onnx import CncWearPointONNXModel


BASE_DIR = Path(__file__).resolve().parent

MODEL_FILES = (
    "image_encoder.onnx",
    "sensor_fusion.onnx",
    "metadata.json",
)


def register_model(
    tracking_uri,
    model_dir,
    model_name,
    experiment,
    batch_size=32,
):
    model_dir = Path(model_dir)

    for filename in MODEL_FILES:
        path = model_dir / filename

        if not path.is_file() or path.stat().st_size == 0:
            raise FileNotFoundError(path)

    mlflow.set_tracking_uri(tracking_uri)
    mlflow.set_experiment(experiment)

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

        for filename in MODEL_FILES:
            shutil.copy2(
                model_dir / filename,
                bundle / filename,
            )

        with mlflow.start_run(
            run_name="register-onnx"
        ):

            mlflow.set_tags({
                "runtime": "onnxruntime",
                "device": "cpu",
            })

            model_info = mlflow.pyfunc.log_model(
                name="model",
                python_model=CncWearPointONNXModel(
                    batch_size=batch_size
                ),
                artifacts={
                    "onnx_bundle": str(bundle),
                },
                code_paths=[
                    str(BASE_DIR / "mlflow_model_onnx.py"),
                    str(BASE_DIR / "inference_onnx.py"),
                    str(BASE_DIR / "preprocessing_onnx.py"),
                ],
                registered_model_name=model_name,
                signature=signature,
                pip_requirements=str(
                    BASE_DIR / "requirements.txt"
                ),
            )

            if model_info.registered_model_version is None:
                raise RuntimeError("Model registration failed.")

            return str(model_info.registered_model_version)


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--tracking-uri",
        default=os.getenv("MLFLOW_TRACKING_URI"),
    )
    parser.add_argument("--model-dir", required=True)
    parser.add_argument(
        "--model-name",
        default="cnc-wearpoint-multitask",
    )
    parser.add_argument(
        "--experiment",
        default="CNC-wearpoint-onnx",
    )
    parser.add_argument(
        "--batch-size", type=int, default=32
    )

    args = parser.parse_args()

    if not args.tracking_uri:
        parser.error("MLFLOW_TRACKING_URI is required.")

    version = register_model(
        tracking_uri=args.tracking_uri,
        model_dir=args.model_dir,
        model_name=args.model_name,
        experiment=args.experiment,
        batch_size=args.batch_size,
    )

    print(f"Registered: {args.model_name} v{version}")


if __name__ == "__main__":
    main()
