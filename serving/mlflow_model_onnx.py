import os
from pathlib import Path

import mlflow.pyfunc
import pandas as pd


class CncWearPointONNXModel(mlflow.pyfunc.PythonModel):

    def __init__(self, batch_size=32):
        self.batch_size = batch_size

    def load_context(self, context):
        from inference_onnx import load_model

        (
            self.image_session,
            self.sensor_session,
            self.metadata,
        ) = load_model(
            context.artifacts["onnx_bundle"]
        )

    def predict(self, context, model_input, params=None):
        from inference_onnx import predict_record

        if not isinstance(model_input, pd.DataFrame):
            model_input = pd.DataFrame(model_input)

        batch_size = int(
            os.getenv(
                "INFERENCE_BATCH_SIZE",
                str(self.batch_size),
            )
        )

        results = []

        for row in model_input.to_dict(orient="records"):
            crop = (
                int(row["crop_left"]),
                int(row["crop_top"]),
                int(row["crop_right"]),
                int(row["crop_bottom"]),
            )

            result = predict_record(
                image_session=self.image_session,
                sensor_session=self.sensor_session,
                metadata=self.metadata,
                image_path=Path(row["image_path"]),
                sensor_path=Path(row["sensor_path"]),
                crop=crop,
                batch_size=batch_size,
            )

            results.append(result)

        return pd.DataFrame(results)
