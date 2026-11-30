#!/usr/bin/env bash

# ============================
# 서비스 중지 및 데이터 보존 
# ============================

source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
require podman
[[ $# -le 1 && ( $# == 0 || ${1:-} == --remove ) ]] || die 'Usage: stop.sh [--remove]'
check_containers
for name in nginx fastapi serving mlflow mysql; do
    if podman container exists "$name"; then
        podman stop "$name" >/dev/null
        if [[ ${1:-} == --remove ]]; then podman rm "$name" >/dev/null; fi
        info "$name stopped"
    fi
done
info 'Data volumes, images, and credentials preserved.'
