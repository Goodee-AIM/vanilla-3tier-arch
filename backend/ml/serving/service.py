
import logging
import os
import tempfile
from contextlib import asynccontextmanager
from pathlib import Path

import mlflow
import pandas as pd
from fastapi import FastAPI, File, HTTPException, UploadFile
from PIL import Image


# =========================================================
# 1. Configuration
# =========================================================

MODEL_NAME = os.getenv(
    "MODEL_NAME",
    "cnc-wearpoint-multitask",
)

MODEL_VERSION = os.getenv("MODEL_VERSION", "1")

MLFLOW_TRACKING_URI = os.getenv(
    "MLFLOW_TRACKING_URI",
    "http://mlflow:5000",
)

MODEL_URI = os.getenv(
    "MODEL_URI",
    f"models:/{MODEL_NAME}/{MODEL_VERSION}",
)

WARNING_THRESHOLD = 150.0
DANGER_THRESHOLD = 200.0

FIXED_CROP = (1150, 670, 1750, 1070)
CROPPED_SIZE = (600, 400)

INFERENCE_BATCH_SIZE = int(
    os.getenv("INFERENCE_BATCH_SIZE", "32")
)

logger = logging.getLogger("uvicorn.error")

model = None


# =========================================================
# 2. Image preprocessing configuration
# =========================================================

def determine_crop(image_path: Path) -> tuple[int, int, int, int]:
    with Image.open(image_path) as image:
        width, height = image.size

    if (width, height) == CROPPED_SIZE:
        return 0, 0, width, height

    left, top, right, bottom = FIXED_CROP

    if right > width or bottom > height:
        raise ValueError(
            f"입력 이미지 크기 {width}x{height}에서 "
            f"ROI {FIXED_CROP}를 적용할 수 없습니다."
        )

    return FIXED_CROP


# =========================================================
# 3. Prediction status
# =========================================================

def determine_status(wear: float) -> str:
    if wear >= DANGER_THRESHOLD:
        return "danger"

    if wear >= WARNING_THRESHOLD:
        return "warning"

    return "normal"


# =========================================================
# 4. MLflow Model Loading
# =========================================================

@asynccontextmanager
async def lifespan(app: FastAPI):
    global model

    mlflow.set_tracking_uri(MLFLOW_TRACKING_URI)

    logger.info("MLflow Tracking URI: %s", MLFLOW_TRACKING_URI)
    logger.info("Loading model from Registry: %s", MODEL_URI)

    model = mlflow.pyfunc.load_model(MODEL_URI)

    logger.info(
        "MLflow model loaded successfully: %s",
        MODEL_URI,
    )

    yield

    model = None


# =========================================================
# 5. FastAPI Application
# =========================================================

app = FastAPI(
    title="CNC WearPoint Inference Service",
    lifespan=lifespan,
)


# =========================================================
# 6. Health Check
# =========================================================

@app.get("/health")
def get_health():
    return {
        "status": "ok",
        "model_name": MODEL_NAME,
        "model_version": MODEL_VERSION,
        "model_uri": MODEL_URI,
        "mlflow_tracking_uri": MLFLOW_TRACKING_URI,
        "model_loaded": model is not None,
    }


# =========================================================
# 7. Prediction API
# =========================================================

@app.post("/predictions")
async def create_prediction(
    image: UploadFile = File(...),
    sensor_csv: UploadFile = File(...),
):
    if model is None:
        raise HTTPException(
            status_code=503,
            detail="Model is not loaded.",
        )

    image_suffix = Path(
        image.filename or ""
    ).suffix.lower()

    if image_suffix not in {".jpg", ".jpeg", ".png"}:
        raise HTTPException(
            status_code=400,
            detail="JPG, JPEG, PNG 이미지만 사용할 수 있습니다.",
        )

    sensor_filename = (
        sensor_csv.filename or ""
    ).lower()

    if not sensor_filename.endswith(".csv"):
        raise HTTPException(
            status_code=400,
            detail="Sensor 파일은 CSV 형식이어야 합니다.",
        )

    with tempfile.TemporaryDirectory(
        prefix="cnc-wearpoint-"
    ) as temp_dir:

        temp_dir = Path(temp_dir)

        image_path = temp_dir / f"image{image_suffix}"
        sensor_path = temp_dir / "sensor.csv"

        image_path.write_bytes(await image.read())
        sensor_path.write_bytes(await sensor_csv.read())

        try:
            crop = determine_crop(image_path)

            model_input = pd.DataFrame([
                {
                    "image_path": str(image_path),
                    "sensor_path": str(sensor_path),
                    "crop_left": crop[0],
                    "crop_top": crop[1],
                    "crop_right": crop[2],
                    "crop_bottom": crop[3],
                }
            ])

            prediction_df = model.predict(model_input)

            result = prediction_df.iloc[0]

            predicted_wear = float(
                result["predicted_wear_um"]
            )

            return {
                "predicted_wear_um": predicted_wear,
                "predicted_type": str(
                    result["predicted_type"]
                ),
                "flank_wear_probability": float(
                    result["flank_wear_probability"]
                ),
                "status": determine_status(predicted_wear),
                "model_name": MODEL_NAME,
                "model_version": MODEL_VERSION,
                "model_epoch": int(result["epoch"]),
                "window_count": int(result["window_count"]),
                "sampling_hz": float(result["sampling_hz"]),
            }

        except ValueError as exc:
            raise HTTPException(
                status_code=400,
                detail=str(exc),
            ) from exc

