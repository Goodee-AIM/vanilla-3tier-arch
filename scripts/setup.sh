#!/usr/bin/env bash

# =================
# 전체 설치 흐름
# =================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
for tool in podman openssl curl python3 flock realpath; do require "$tool"; done
[[ $# == 0 ]] || die 'Usage: setup.sh (existing manually deployed services: see BUILD.md)'
check_containers
bash scripts/init.sh
load_config
if [[ $AUTO_REGISTER_MODEL == 1 ]]; then
    [[ -s $MODEL_CHECKPOINT ]] || die "Missing bundled model: $MODEL_CHECKPOINT"
fi
bash scripts/build.sh
bash scripts/start.sh
bash scripts/healthcheck.sh
