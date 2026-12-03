"""Register or reuse the bundled ONNX model."""

import argparse

import mlflow
from mlflow import MlflowClient
from mlflow.exceptions import MlflowException

from register_onnx import register_model


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument("--tracking-uri", required=True)
    parser.add_argument("--model-name", required=True)
    parser.add_argument("--alias", required=True)
    parser.add_argument("--model-dir", required=True)
    parser.add_argument("--check-only", action="store_true")

    args = parser.parse_args()

    mlflow.set_tracking_uri(args.tracking_uri)

    client = MlflowClient()

    try:
        registered = client.get_registered_model(
            args.model_name
        )

    except MlflowException as exc:
        if exc.error_code != "RESOURCE_DOES_NOT_EXIST":
            raise

        registered = None

    # 기존 Alias가 존재하면 모델 재사용
    if registered is not None and args.alias in (
        registered.aliases or {}
    ):
        version = client.get_model_version_by_alias(
            args.model_name,
            args.alias,
        )

        if version.status != "READY":
            raise RuntimeError("Model is not READY.")

        print(
            f"Reusing {args.model_name}"
            f"@{args.alias} (v{version.version})"
        )

        return

    if args.check_only:
        raise RuntimeError(
            "Model alias missing. Register the model first."
        )

    # 모델이 없는 경우 신규 등록
    version = register_model(
        tracking_uri=args.tracking_uri,
        model_dir=args.model_dir,
        model_name=args.model_name,
        experiment="CNC-wearpoint-onnx",
        batch_size=32,
    )

    registered_version = client.get_model_version(
        args.model_name,
        version,
    )

    if registered_version.status != "READY":
        raise RuntimeError("Registered model is not READY.")

    client.set_registered_model_alias(
        args.model_name,
        args.alias,
        version,
    )

    print(
        f"Available: {args.model_name}"
        f"@{args.alias} (v{version})"
    )


if __name__ == "__main__":
    main()
