#!/usr/bin/env bash

# ============================
# ONNX 모델 자동 등록 과정
# ============================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

load_config
require curl
require flock
require realpath

mkdir -p .local

exec 9>.local/model-registration.lock
flock -x 9

wait_for mlflow mlflow_check

args=(
    --tracking-uri "$MLFLOW_TRACKING_URI"
    --model-name "$MODEL_NAME"
    --alias "$MODEL_ALIAS"
    --model-dir /models
)

mount_args=()

if [[ $AUTO_REGISTER_MODEL == 1 ]]; then

    check_model_bundle

    model_dir=$(realpath -- "$MODEL_BUNDLE_DIR")

    mount_args=(
        -v "$model_dir:/models:ro,Z"
    )

else

    args+=(--check-only)

fi

podman run --rm \
    --network "$NETWORK_NAME" \
    "${mount_args[@]}" \
    "$(image serving)" \
    python bootstrap_model.py "${args[@]}"
