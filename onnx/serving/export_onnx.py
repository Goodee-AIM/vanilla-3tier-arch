import json
from pathlib import Path

import onnx
import torch
from torch import nn

from inference import load_model


ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "models"

CHECKPOINT = MODEL_DIR / "model.pth"
OPSET_VERSION = 17


class SensorFusionModel(nn.Module):
    def __init__(self, model):
        super().__init__()

        self.fy_encoder = model.fy_encoder
        self.fusion_embedding = model.fusion_embedding
        self.regressor = model.regressor
        self.classifier = model.classifier

    def forward(self, image_feature, sensor):
        sensor_feature = self.fy_encoder(sensor).flatten(1)

        image_features = image_feature.expand(
            sensor.shape[0], -1
        )

        features = torch.cat(
            (image_features, sensor_feature),
            dim=1,
        )

        embedding = self.fusion_embedding(features)

        wear = self.regressor(embedding)
        logits = self.classifier(embedding)

        return wear, logits


def main():
    model, checkpoint = load_model(CHECKPOINT, "cpu")

    height, width = map(int, checkpoint["image_size"])
    window_size = int(checkpoint["window_size"])

    image = torch.randn(1, 3, height, width)
    image_feature = torch.randn(1, 512)
    sensor = torch.randn(2, 1, window_size)

    image_output = MODEL_DIR / "image_encoder.onnx"
    sensor_output = MODEL_DIR / "sensor_fusion.onnx"

    # Image Encoder
    torch.onnx.export(
        model.image_encoder,
        (image,),
        str(image_output),
        input_names=["image"],
        output_names=["image_feature"],
        opset_version=OPSET_VERSION,
        dynamo=False,
    )

    # Sensor Encoder + Fusion + Heads
    fusion_model = SensorFusionModel(model).eval()

    torch.onnx.export(
        fusion_model,
        (image_feature, sensor),
        str(sensor_output),
        input_names=["image_feature", "sensor"],
        output_names=["wear", "logits"],
        dynamic_axes={
            "sensor": {0: "batch_size"},
            "wear": {0: "batch_size"},
            "logits": {0: "batch_size"},
        },
        opset_version=OPSET_VERSION,
        dynamo=False,
    )

    # Save preprocessing configuration
    metadata = {
        "epoch": int(checkpoint["epoch"]),
        "image_size": [height, width],
        "window_size": window_size,
        "sensor_channel": str(checkpoint["sensor_channel"]),
        "use_hampel": bool(checkpoint["use_hampel"]),
        "hampel_window_size": int(checkpoint["hampel_window_size"]),
        "hampel_n_sigmas": float(checkpoint["hampel_n_sigmas"]),
        "rms_window_ms": float(checkpoint["rms_window_ms"]),
        "fy_mean": float(checkpoint["fy_mean"]),
        "fy_std": float(checkpoint["fy_std"]),
        "cls_threshold": float(checkpoint["cls_threshold"]),
    }

    with open(MODEL_DIR / "metadata.json", "w") as f:
        json.dump(metadata, f, indent=4)

    # Validate exported ONNX models
    onnx.checker.check_model(str(image_output))
    onnx.checker.check_model(str(sensor_output))

    print("ONNX export completed.")
    print(f"Image encoder: {image_output}")
    print(f"Sensor fusion: {sensor_output}")


if __name__ == "__main__":
    main()
