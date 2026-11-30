#!/usr/bin/env bash

# ============================
# 모델 자동 등록 과정
# ============================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
load_config
require curl
require flock
mkdir -p .local
exec 9>.local/model-registration.lock
flock -x 9
wait_for mlflow mlflow_check
args=(--tracking-uri "$MLFLOW_TRACKING_URI" --model-name "$MODEL_NAME" --alias "$MODEL_ALIAS" --checkpoint /checkpoints/model.pth)
mount_args=()
if [[ $AUTO_REGISTER_MODEL == 1 ]]; then
    [[ -f $MODEL_CHECKPOINT && -s $MODEL_CHECKPOINT ]] || die "Missing bundled model: $MODEL_CHECKPOINT"
    checkpoint=$(realpath -- "$MODEL_CHECKPOINT")
    mount_args=(-v "$checkpoint:/checkpoints/model.pth:ro,Z")
else
    args+=(--check-only)
fi
podman run --rm --network "$NETWORK_NAME" "${mount_args[@]}" \
    "$(image serving)" python bootstrap_model.py "${args[@]}"
